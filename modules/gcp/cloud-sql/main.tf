# GCP Cloud SQL (PostgreSQL) – Production-Ready Module
#
# Features:
#   • Private IP via VPC Service Controls (no public IP)
#   • Point-in-time recovery (PITR) with binary logging
#   • Read replicas with independent disk autogrow
#   • IAM database authentication (OAuth2 token login)
#   • Mandatory SSL – deny plaintext connections
#   • Automated backups with configurable retention window
#   • Maintenance window (low-traffic slot)
#   • Cloud Monitoring alerts: CPU, disk, connections, replication lag

terraform {
  required_version = ">= 1.6.0"
  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 5.0"
    }
    google-beta = {
      source  = "hashicorp/google-beta"
      version = "~> 5.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
    }
  }
}

locals {
  common_labels = merge(var.labels, {
    module      = "cloud-sql"
    environment = var.environment
    managed_by  = "terraform"
  })

  # Suffix so instance names are unique (Cloud SQL instance names must be globally unique for 7 days after deletion)
  instance_name = "${var.project_id}-${var.name}-${var.environment}-${random_id.suffix.hex}"
}

resource "random_id" "suffix" {
  byte_length = 4
}

# ─────────────────────────────────────────────────────────────
# Private IP (VPC peering to Cloud SQL service producer)
# ─────────────────────────────────────────────────────────────
resource "google_compute_global_address" "private_ip_range" {
  name          = "${var.name}-sql-private-ip-${var.environment}"
  purpose       = "VPC_PEERING"
  address_type  = "INTERNAL"
  prefix_length = 16
  network       = var.vpc_network_id
  project       = var.project_id
}

resource "google_service_networking_connection" "private_vpc_connection" {
  network                 = var.vpc_network_id
  service                 = "servicenetworking.googleapis.com"
  reserved_peering_ranges = [google_compute_global_address.private_ip_range.name]

  depends_on = [google_compute_global_address.private_ip_range]
}

# ─────────────────────────────────────────────────────────────
# Primary Cloud SQL Instance
# ─────────────────────────────────────────────────────────────
resource "google_sql_database_instance" "primary" {
  name             = local.instance_name
  project          = var.project_id
  region           = var.region
  database_version = var.postgres_version

  # Prevent accidental deletion in all environments by default
  deletion_protection = var.deletion_protection

  settings {
    tier              = var.tier
    availability_type = var.environment == "prod" ? "REGIONAL" : "ZONAL"
    disk_autoresize   = true
    disk_size         = var.disk_size_gb
    disk_type         = "PD_SSD"

    user_labels = local.common_labels

    # Private IP only – no public IP
    ip_configuration {
      ipv4_enabled                                  = false
      private_network                               = var.vpc_network_id
      enable_private_path_for_google_cloud_services = true
      ssl_mode                                      = "ENCRYPTED_ONLY"   # deny plaintext
      allocated_ip_range                            = google_compute_global_address.private_ip_range.name

      dynamic "authorized_networks" {
        for_each = var.authorized_networks
        content {
          name  = authorized_networks.value.name
          value = authorized_networks.value.cidr
        }
      }
    }

    backup_configuration {
      enabled                        = true
      start_time                     = var.backup_start_time      # "02:00"
      location                       = var.backup_region
      point_in_time_recovery_enabled = true        # PITR requires binary log
      transaction_log_retention_days = var.transaction_log_retention_days
      backup_retention_settings {
        retained_backups = var.retained_backups
        retention_unit   = "COUNT"
      }
    }

    # IAM database authentication – login via GCP identity token
    database_flags {
      name  = "cloudsql.iam_authentication"
      value = "on"
    }

    # Connection pooling tuning for the selected tier
    database_flags {
      name  = "max_connections"
      value = tostring(var.max_connections)
    }

    # Log slow queries (durations > 1000ms)
    database_flags {
      name  = "log_min_duration_statement"
      value = "1000"
    }

    database_flags {
      name  = "log_checkpoints"
      value = "on"
    }

    maintenance_window {
      day          = var.maintenance_window_day   # 1=Monday … 7=Sunday
      hour         = var.maintenance_window_hour  # 0–23 UTC
      update_track = "stable"
    }

    insights_config {
      query_insights_enabled  = true
      query_string_length     = 1024
      record_application_tags = true
      record_client_address   = false  # privacy – do not log client IPs
    }
  }

  depends_on = [google_service_networking_connection.private_vpc_connection]
}

# ─────────────────────────────────────────────────────────────
# Databases
# ─────────────────────────────────────────────────────────────
resource "google_sql_database" "databases" {
  for_each = toset(var.databases)

  name     = each.value
  instance = google_sql_database_instance.primary.name
  project  = var.project_id
  charset  = "UTF8"
  collation = "en_US.UTF8"
}

# ─────────────────────────────────────────────────────────────
# Native (non-IAM) users – password managed externally
# ─────────────────────────────────────────────────────────────
resource "google_sql_user" "users" {
  for_each = var.sql_users

  name     = each.key
  instance = google_sql_database_instance.primary.name
  project  = var.project_id
  password = each.value.password   # inject via Secret Manager / Vault at deploy time
  type     = "BUILT_IN"

  lifecycle {
    ignore_changes = [password]    # rotated externally via secrets manager
  }
}

# ─────────────────────────────────────────────────────────────
# IAM database users (login with GCP service account token)
# ─────────────────────────────────────────────────────────────
resource "google_sql_user" "iam_users" {
  for_each = toset(var.iam_database_users)

  name     = each.value             # must be service account email
  instance = google_sql_database_instance.primary.name
  project  = var.project_id
  type     = "CLOUD_IAM_SERVICE_ACCOUNT"
}

# ─────────────────────────────────────────────────────────────
# Read Replicas
# ─────────────────────────────────────────────────────────────
resource "google_sql_database_instance" "replicas" {
  for_each = var.read_replicas

  name             = "${local.instance_name}-replica-${each.key}"
  project          = var.project_id
  region           = coalesce(each.value.region, var.region)
  database_version = var.postgres_version
  master_instance_name = google_sql_database_instance.primary.name

  deletion_protection = var.deletion_protection

  replica_configuration {
    failover_target = false
  }

  settings {
    tier              = coalesce(each.value.tier, var.tier)
    availability_type = "ZONAL"   # replicas are always zonal
    disk_autoresize   = true
    disk_size         = coalesce(each.value.disk_size_gb, var.disk_size_gb)
    disk_type         = "PD_SSD"

    user_labels = merge(local.common_labels, { replica = each.key })

    ip_configuration {
      ipv4_enabled    = false
      private_network = var.vpc_network_id
      ssl_mode        = "ENCRYPTED_ONLY"
    }

    database_flags {
      name  = "cloudsql.iam_authentication"
      value = "on"
    }
  }

  depends_on = [google_sql_database_instance.primary]
}

# ─────────────────────────────────────────────────────────────
# Cloud Monitoring Alert Policies
# ─────────────────────────────────────────────────────────────
resource "google_monitoring_notification_channel" "email" {
  count        = var.create_alarms && var.alert_email != "" ? 1 : 0
  project      = var.project_id
  display_name = "Cloud SQL Alerts – ${var.name}-${var.environment}"
  type         = "email"
  labels       = { email_address = var.alert_email }
}

locals {
  notification_channels = var.create_alarms && var.alert_email != "" ? [
    google_monitoring_notification_channel.email[0].name
  ] : []
}

# CPU utilisation alert
resource "google_monitoring_alert_policy" "cpu" {
  count        = var.create_alarms ? 1 : 0
  project      = var.project_id
  display_name = "Cloud SQL High CPU – ${var.name}-${var.environment}"

  combiner = "OR"
  conditions {
    display_name = "CPU utilisation > ${var.cpu_alarm_threshold}%"
    condition_threshold {
      filter          = "resource.type = \"cloudsql_database\" AND resource.labels.database_id = \"${var.project_id}:${google_sql_database_instance.primary.name}\" AND metric.type = \"cloudsql.googleapis.com/database/cpu/utilization\""
      duration        = "300s"
      comparison      = "COMPARISON_GT"
      threshold_value = var.cpu_alarm_threshold / 100
      aggregations {
        alignment_period   = "60s"
        per_series_aligner = "ALIGN_MEAN"
      }
    }
  }

  notification_channels = local.notification_channels
  user_labels           = local.common_labels
}

# Disk utilisation alert
resource "google_monitoring_alert_policy" "disk" {
  count        = var.create_alarms ? 1 : 0
  project      = var.project_id
  display_name = "Cloud SQL High Disk – ${var.name}-${var.environment}"

  combiner = "OR"
  conditions {
    display_name = "Disk utilisation > ${var.disk_alarm_threshold}%"
    condition_threshold {
      filter          = "resource.type = \"cloudsql_database\" AND resource.labels.database_id = \"${var.project_id}:${google_sql_database_instance.primary.name}\" AND metric.type = \"cloudsql.googleapis.com/database/disk/utilization\""
      duration        = "300s"
      comparison      = "COMPARISON_GT"
      threshold_value = var.disk_alarm_threshold / 100
      aggregations {
        alignment_period   = "60s"
        per_series_aligner = "ALIGN_MEAN"
      }
    }
  }

  notification_channels = local.notification_channels
  user_labels           = local.common_labels
}

# Active connections alert
resource "google_monitoring_alert_policy" "connections" {
  count        = var.create_alarms ? 1 : 0
  project      = var.project_id
  display_name = "Cloud SQL High Connections – ${var.name}-${var.environment}"

  combiner = "OR"
  conditions {
    display_name = "Active connections > ${var.connection_alarm_threshold}"
    condition_threshold {
      filter          = "resource.type = \"cloudsql_database\" AND resource.labels.database_id = \"${var.project_id}:${google_sql_database_instance.primary.name}\" AND metric.type = \"cloudsql.googleapis.com/database/postgresql/num_backends\""
      duration        = "300s"
      comparison      = "COMPARISON_GT"
      threshold_value = var.connection_alarm_threshold
      aggregations {
        alignment_period   = "60s"
        per_series_aligner = "ALIGN_MAX"
      }
    }
  }

  notification_channels = local.notification_channels
  user_labels           = local.common_labels
}

# Replica lag alert
resource "google_monitoring_alert_policy" "replication_lag" {
  count        = var.create_alarms && length(var.read_replicas) > 0 ? 1 : 0
  project      = var.project_id
  display_name = "Cloud SQL Replica Lag – ${var.name}-${var.environment}"

  combiner = "OR"
  conditions {
    display_name = "Replication lag > ${var.replication_lag_alarm_seconds}s"
    condition_threshold {
      filter          = "resource.type = \"cloudsql_database\" AND metric.type = \"cloudsql.googleapis.com/database/replication/replica_lag\""
      duration        = "300s"
      comparison      = "COMPARISON_GT"
      threshold_value = var.replication_lag_alarm_seconds
      aggregations {
        alignment_period   = "60s"
        per_series_aligner = "ALIGN_MAX"
      }
    }
  }

  notification_channels = local.notification_channels
  user_labels           = local.common_labels
}
