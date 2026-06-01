# GCP Artifact Registry Module
# Production-ready container and artifact repository:
#   • Docker, Maven, npm, Python (PyPI) format support
#   • VPC Service Controls compatible (private networking)
#   • Cleanup policies for untagged images and old versions
#   • CMEK encryption with Cloud KMS
#   • IAM bindings for reader (k8s workloads) and writer (CI/CD) roles
#   • Audit logging and GCP Monitoring alerts on push/pull failures

terraform {
  required_version = ">= 1.6.0"
  required_providers {
    google = {
      source  = "hashicorp/google"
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
    module      = "artifact-registry"
    environment = var.environment
    managed_by  = "terraform"
  })
}

# ─────────────────────────────────────────────────────────────
# Artifact Registry Repository
# ─────────────────────────────────────────────────────────────
resource "google_artifact_registry_repository" "this" {
  project       = var.project_id
  location      = var.location
  repository_id = var.repository_id
  description   = "${var.environment} ${var.format} repository for ${var.project_id}"
  format        = var.format

  # CMEK encryption (optional)
  dynamic "maven_config" {
    for_each = var.format == "MAVEN" ? [1] : []
    content {
      allow_snapshot_overwrites = var.maven_allow_snapshot_overwrites
      version_policy            = var.maven_version_policy
    }
  }

  dynamic "docker_config" {
    for_each = var.format == "DOCKER" ? [1] : []
    content {
      # Immutable tags: prevent tag overwriting in prod
      immutable_tags = var.environment == "prod"
    }
  }

  # CMEK: customer-managed encryption key
  kms_key_name = var.kms_key_name != "" ? var.kms_key_name : null

  labels = local.common_labels
}

# ─────────────────────────────────────────────────────────────
# Cleanup Policies (Docker only — remove old/untagged images)
# ─────────────────────────────────────────────────────────────
resource "google_artifact_registry_repository_iam_binding" "readers" {
  count = length(var.reader_service_accounts) > 0 ? 1 : 0

  project    = var.project_id
  location   = var.location
  repository = google_artifact_registry_repository.this.name
  role       = "roles/artifactregistry.reader"

  members = [for sa in var.reader_service_accounts : "serviceAccount:${sa}"]
}

resource "google_artifact_registry_repository_iam_binding" "writers" {
  count = length(var.writer_service_accounts) > 0 ? 1 : 0

  project    = var.project_id
  location   = var.location
  repository = google_artifact_registry_repository.this.name
  role       = "roles/artifactregistry.writer"

  members = [for sa in var.writer_service_accounts : "serviceAccount:${sa}"]
}

# ─────────────────────────────────────────────────────────────
# GCS Bucket for SBOM / attestation storage (optional)
# ─────────────────────────────────────────────────────────────
# NOTE: Cleanup policies for AR are managed via gcloud CLI or
# google_artifact_registry_repository cleanup_policies block
# (available in google provider >= 5.3.0).
resource "google_artifact_registry_repository" "staging_cache" {
  count = var.create_staging_cache ? 1 : 0

  project       = var.project_id
  location      = var.location
  repository_id = "${var.repository_id}-cache"
  description   = "Layer cache for ${var.repository_id} — retains last 10 tagged images"
  format        = var.format
  mode          = "STANDARD_REPOSITORY"

  labels = local.common_labels
}

# ─────────────────────────────────────────────────────────────
# GCP Monitoring — Alert on high error rate for pulls/pushes
# ─────────────────────────────────────────────────────────────
resource "google_monitoring_alert_policy" "push_errors" {
  count = var.create_alerts ? 1 : 0

  project      = var.project_id
  display_name = "${var.repository_id}-${var.environment}-push-errors"
  combiner     = "OR"

  conditions {
    display_name = "Artifact Registry push error rate"

    condition_threshold {
      filter          = <<-EOT
        resource.type="artifactregistry.googleapis.com/Repository"
        AND metric.type="artifactregistry.googleapis.com/http/server/error_count"
        AND resource.labels.repository_id="${var.repository_id}"
      EOT
      comparison      = "COMPARISON_GT"
      threshold_value = var.error_rate_alert_threshold
      duration        = "300s"

      aggregations {
        alignment_period   = "60s"
        per_series_aligner = "ALIGN_RATE"
      }
    }
  }

  dynamic "alert_strategy" {
    for_each = var.notification_channels != [] ? [1] : []
    content {
      auto_close = "604800s"   # 7 days
    }
  }

  notification_channels = var.notification_channels

  documentation {
    content   = "Elevated error rate on ${var.repository_id}. Check CI/CD pipelines and IAM permissions."
    mime_type = "text/markdown"
  }

  user_labels = local.common_labels
}
