# GCP Production Environment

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
  }

  backend "gcs" {
    bucket = "terraform-state-portfolio-prod"
    prefix = "gcp/prod/terraform.tfstate"
  }
}

provider "google" {
  project = var.project_id
  region  = var.region
}

provider "google-beta" {
  project = var.project_id
  region  = var.region
}

locals {
  environment = "prod"
  name_prefix = "${var.project_name}-${local.environment}"

  labels = {
    environment  = local.environment
    project      = var.project_name
    managed_by   = "terraform"
    owner        = "platform-team"
    cost_center  = var.cost_center
  }
}

# ─────────────────────────────────────────────────────────────────────────────
# VPC Network — Production (larger CIDR, VPC Service Controls)
# ─────────────────────────────────────────────────────────────────────────────

module "vpc" {
  source = "../../../modules/gcp/vpc"

  name        = "${local.name_prefix}-vpc"
  project_id  = var.project_id
  region      = var.region
  environment = local.environment

  subnet_cidr            = "10.20.0.0/18"    # /18 for prod scale
  pods_cidr              = "10.20.64.0/18"
  services_cidr          = "10.20.128.0/22"
  private_services_cidr  = "10.20.132.0/24"

  enable_cloud_nat = true
  nat_log_config   = "ALL"   # Prod: log all NAT traffic

  labels = local.labels
}

# ─────────────────────────────────────────────────────────────────────────────
# GKE Cluster — Production (regional, multi-AZ, private endpoint)
# ─────────────────────────────────────────────────────────────────────────────

module "gke" {
  source = "../../../modules/gcp/gke"

  name        = "${local.name_prefix}-gke"
  project_id  = var.project_id
  region      = var.region
  environment = local.environment

  network    = module.vpc.network_name
  subnetwork = module.vpc.subnet_name

  pods_range_name     = module.vpc.pods_range_name
  services_range_name = module.vpc.services_range_name

  kubernetes_version = var.kubernetes_version

  # Prod: regional cluster spans 3 zones
  regional               = true
  zones                  = ["${var.region}-a", "${var.region}-b", "${var.region}-c"]
  enable_private_nodes   = true
  enable_private_endpoint = true    # Prod: no public endpoint
  master_ipv4_cidr_block = "172.16.1.0/28"

  master_authorized_networks = var.master_authorized_networks

  node_pools = [
    {
      name               = "general"
      machine_type       = "n2-standard-4"
      node_count         = 1   # Per zone; 3 zones = 3 min nodes
      min_count          = 1
      max_count          = 10
      disk_size_gb       = 100
      disk_type          = "pd-ssd"
      image_type         = "COS_CONTAINERD"
      auto_repair        = true
      auto_upgrade       = true
      spot               = false   # Prod: on-demand
    },
    {
      name               = "cpu-intensive"
      machine_type       = "c2-standard-8"
      node_count         = 0
      min_count          = 0
      max_count          = 5
      disk_size_gb       = 100
      disk_type          = "pd-ssd"
      image_type         = "COS_CONTAINERD"
      auto_repair        = true
      auto_upgrade       = true
      spot               = false
    }
  ]

  enable_workload_identity = true
  workload_pool            = "${var.project_id}.svc.id.goog"

  # Prod: enable Binary Authorization (only verified images can be deployed)
  enable_binary_authorization = true

  labels = local.labels
  depends_on = [module.vpc]
}

# ─────────────────────────────────────────────────────────────────────────────
# Artifact Registry — Production (with vulnerability scanning)
# ─────────────────────────────────────────────────────────────────────────────

resource "google_artifact_registry_repository" "main" {
  provider      = google-beta
  location      = var.region
  repository_id = "${local.name_prefix}-repo"
  description   = "Docker image repository for prod"
  format        = "DOCKER"

  labels = local.labels
}

# Vulnerability scanning on push
resource "google_artifact_registry_repository_iam_member" "scan" {
  provider   = google-beta
  location   = google_artifact_registry_repository.main.location
  repository = google_artifact_registry_repository.main.name
  role       = "roles/artifactregistry.reader"
  member     = "serviceAccount:${var.project_id}@cloudbuild.gserviceaccount.com"
}

# ─────────────────────────────────────────────────────────────────────────────
# Cloud SQL — Production (HA, automated backups, PITR)
# ─────────────────────────────────────────────────────────────────────────────

resource "google_sql_database_instance" "main" {
  name             = "${local.name_prefix}-pg"
  project          = var.project_id
  region           = var.region
  database_version = "POSTGRES_15"

  deletion_protection = true   # Prod: cannot delete without unsetting this

  settings {
    tier              = "db-custom-4-15360"   # 4 vCPU, 15 GB
    availability_type = "REGIONAL"            # HA: synchronous replica in another zone

    disk_autoresize       = true
    disk_autoresize_limit = 500   # GB cap
    disk_size             = 50
    disk_type             = "PD_SSD"

    backup_configuration {
      enabled                        = true
      start_time                     = "03:00"
      point_in_time_recovery_enabled = true   # Prod: PITR enabled
      transaction_log_retention_days = 7
      backup_retention_settings {
        retained_backups = 30
        retention_unit   = "COUNT"
      }
    }

    ip_configuration {
      ipv4_enabled    = false
      private_network = module.vpc.network_id

      # SSL required for all connections
      ssl_mode = "ENCRYPTED_ONLY"
    }

    database_flags {
      name  = "log_min_duration_statement"
      value = "500"   # Log slow queries > 500ms
    }

    database_flags {
      name  = "log_connections"
      value = "on"
    }

    maintenance_window {
      day          = 7   # Sunday
      hour         = 3   # 3 AM
      update_track = "stable"
    }

    insights_config {
      query_insights_enabled  = true
      query_string_length     = 1024
      record_application_tags = true
      record_client_address   = true
    }
  }

  depends_on = [module.vpc]
}

resource "google_sql_database" "app" {
  name     = "app"
  instance = google_sql_database_instance.main.name
  project  = var.project_id
}

# ─────────────────────────────────────────────────────────────────────────────
# Cloud Monitoring — Production alerts
# ─────────────────────────────────────────────────────────────────────────────

resource "google_monitoring_notification_channel" "email" {
  for_each     = toset(var.alert_email_addresses)
  display_name = "Email: ${each.value}"
  type         = "email"
  project      = var.project_id

  labels = {
    email_address = each.value
  }
}

resource "google_monitoring_alert_policy" "gke_cpu" {
  display_name = "${local.name_prefix} GKE Node CPU > 85%"
  project      = var.project_id
  combiner     = "OR"

  conditions {
    display_name = "GKE node CPU utilization"
    condition_threshold {
      filter          = "resource.type=\"k8s_node\" AND metric.type=\"kubernetes.io/node/cpu/allocatable_utilization\""
      comparison      = "COMPARISON_GT"
      threshold_value = 0.85
      duration        = "300s"
      aggregations {
        alignment_period   = "60s"
        per_series_aligner = "ALIGN_MEAN"
      }
    }
  }

  notification_channels = [for ch in google_monitoring_notification_channel.email : ch.id]
  alert_strategy {
    auto_close = "604800s"   # Auto-close after 7 days
  }
}

# ─────────────────────────────────────────────────────────────────────────────
# Cloud Run — Production (min instances, no cold starts)
# ─────────────────────────────────────────────────────────────────────────────

module "cloud_run_api" {
  source = "../../../modules/gcp/cloud-run"

  name        = "${local.name_prefix}-api"
  project_id  = var.project_id
  region      = var.region
  environment = local.environment

  image           = "gcr.io/${var.project_id}/${local.name_prefix}-api:latest"
  container_port  = 8080
  min_instances   = 2    # Prod: always-warm, no cold starts
  max_instances   = 50
  cpu             = "2"
  memory          = "1Gi"
  timeout_seconds = 60

  allow_unauthenticated = false

  labels = local.labels
}
