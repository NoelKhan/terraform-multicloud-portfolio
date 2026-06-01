# GCP Cloud Run Module
# Production-ready serverless container deployment with IAM, VPC connector, and autoscaling

terraform {
  required_version = ">= 1.6.0"
  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 5.0"
    }
  }
}

locals {
  service_name = "${var.project_name}-${var.service_name}-${var.environment}"

  common_labels = merge(var.labels, {
    module      = "cloud-run"
    managed_by  = "terraform"
    environment = var.environment
  })
}

# ============================================================================
# Service Account for Cloud Run
# ============================================================================

resource "google_service_account" "cloudrun" {
  project      = var.gcp_project_id
  account_id   = "${local.service_name}-sa"
  display_name = "Cloud Run SA for ${local.service_name}"
  description  = "Dedicated service account with least-privilege permissions"
}

# Bind additional IAM roles to the service account
resource "google_project_iam_member" "cloudrun_roles" {
  for_each = toset(var.service_account_roles)

  project = var.gcp_project_id
  role    = each.value
  member  = "serviceAccount:${google_service_account.cloudrun.email}"
}

# ============================================================================
# VPC Connector (for private Cloud SQL / Memorystore access)
# ============================================================================

resource "google_vpc_access_connector" "this" {
  count = var.vpc_connector_name == null && var.vpc_connector_subnet != null ? 1 : 0

  project        = var.gcp_project_id
  region         = var.region
  name           = "${local.service_name}-connector"
  network        = var.vpc_network
  ip_cidr_range  = var.vpc_connector_subnet
  min_throughput = 200
  max_throughput = var.vpc_connector_max_throughput
}

locals {
  vpc_connector_id = (
    var.vpc_connector_name != null
    ? "projects/${var.gcp_project_id}/locations/${var.region}/connectors/${var.vpc_connector_name}"
    : length(google_vpc_access_connector.this) > 0
      ? google_vpc_access_connector.this[0].id
      : null
  )
}

# ============================================================================
# Cloud Run Service
# ============================================================================

resource "google_cloud_run_v2_service" "this" {
  project  = var.gcp_project_id
  location = var.region
  name     = local.service_name

  # Ingress controls: ALL, INTERNAL, INTERNAL_AND_CLOUD_LOAD_BALANCING
  ingress = var.ingress

  template {
    service_account = google_service_account.cloudrun.email

    # Scaling
    scaling {
      min_instance_count = var.min_instances
      max_instance_count = var.max_instances
    }

    # VPC access
    dynamic "vpc_access" {
      for_each = local.vpc_connector_id != null ? [1] : []
      content {
        connector = local.vpc_connector_id
        egress    = var.vpc_egress # ALL_TRAFFIC or PRIVATE_RANGES_ONLY
      }
    }

    containers {
      image = var.container_image

      resources {
        limits = {
          cpu    = var.cpu
          memory = var.memory
        }
        # CPU is always allocated (not throttled) when min_instances > 0
        cpu_idle          = var.min_instances == 0
        startup_cpu_boost = true
      }

      # Container port
      ports {
        container_port = var.container_port
        name           = "http1"
      }

      # Environment variables (non-sensitive)
      dynamic "env" {
        for_each = var.environment_variables
        content {
          name  = env.key
          value = env.value
        }
      }

      # Secret Manager env vars (sensitive)
      dynamic "env" {
        for_each = var.secret_environment_variables
        content {
          name = env.key
          value_source {
            secret_key_ref {
              secret  = env.value.secret_name
              version = env.value.version
            }
          }
        }
      }

      # Startup probe
      startup_probe {
        http_get {
          path = var.health_check_path
          port = var.container_port
        }
        initial_delay_seconds = var.startup_probe_initial_delay
        timeout_seconds       = 5
        period_seconds        = 10
        failure_threshold     = 3
      }

      # Liveness probe
      liveness_probe {
        http_get {
          path = var.health_check_path
          port = var.container_port
        }
        initial_delay_seconds = 10
        timeout_seconds       = 5
        period_seconds        = 30
        failure_threshold     = 3
      }
    }

    # Max request concurrency per container instance
    max_instance_request_concurrency = var.max_concurrency

    # Request timeout
    timeout = "${var.request_timeout}s"
  }

  traffic {
    type    = "TRAFFIC_TARGET_ALLOCATION_TYPE_LATEST"
    percent = 100
  }

  labels = local.common_labels

  lifecycle {
    ignore_changes = [
      # Let CI/CD update the image without Terraform conflict
      template[0].containers[0].image,
    ]
  }
}

# ============================================================================
# IAM – Allow unauthenticated access (public service) or restrict to users/SA
# ============================================================================

resource "google_cloud_run_v2_service_iam_member" "public" {
  count = var.allow_public_access ? 1 : 0

  project  = var.gcp_project_id
  location = var.region
  name     = google_cloud_run_v2_service.this.name
  role     = "roles/run.invoker"
  member   = "allUsers"
}

resource "google_cloud_run_v2_service_iam_member" "invokers" {
  for_each = toset(var.invoker_members)

  project  = var.gcp_project_id
  location = var.region
  name     = google_cloud_run_v2_service.this.name
  role     = "roles/run.invoker"
  member   = each.value
}

# ============================================================================
# Cloud Monitoring – Uptime check
# ============================================================================

resource "google_monitoring_uptime_check_config" "this" {
  count = var.create_uptime_check ? 1 : 0

  project      = var.gcp_project_id
  display_name = "${local.service_name}-uptime"
  timeout      = "10s"
  period       = "60s"

  http_check {
    path         = var.health_check_path
    port         = 443
    use_ssl      = true
    validate_ssl = true
  }

  monitored_resource {
    type = "uptime_url"
    labels = {
      project_id = var.gcp_project_id
      host       = trimprefix(google_cloud_run_v2_service.this.uri, "https://")
    }
  }
}

# ============================================================================
# Cloud Monitoring – Alert policies
# ============================================================================

resource "google_monitoring_alert_policy" "request_latency" {
  count = var.create_alerts ? 1 : 0

  project      = var.gcp_project_id
  display_name = "${local.service_name}-high-latency"
  combiner     = "OR"

  conditions {
    display_name = "p99 latency > ${var.latency_threshold_ms}ms"
    condition_threshold {
      filter          = "resource.type = \"cloud_run_revision\" AND metric.type = \"run.googleapis.com/request_latencies\""
      comparison      = "COMPARISON_GT"
      threshold_value = var.latency_threshold_ms
      duration        = "300s"
      aggregations {
        alignment_period     = "300s"
        per_series_aligner   = "ALIGN_PERCENTILE_99"
        cross_series_reducer = "REDUCE_MEAN"
        group_by_fields      = ["resource.labels.service_name"]
      }
    }
  }

  notification_channels = var.notification_channels
}

resource "google_monitoring_alert_policy" "error_rate" {
  count = var.create_alerts ? 1 : 0

  project      = var.gcp_project_id
  display_name = "${local.service_name}-error-rate"
  combiner     = "OR"

  conditions {
    display_name = "5xx error rate > ${var.error_rate_threshold}%"
    condition_threshold {
      filter = join(" AND ", [
        "resource.type = \"cloud_run_revision\"",
        "metric.type = \"run.googleapis.com/request_count\"",
        "metric.labels.response_code_class = \"5xx\"",
      ])
      comparison      = "COMPARISON_GT"
      threshold_value = var.error_rate_threshold
      duration        = "120s"
      aggregations {
        alignment_period   = "120s"
        per_series_aligner = "ALIGN_RATE"
      }
    }
  }

  notification_channels = var.notification_channels
}
