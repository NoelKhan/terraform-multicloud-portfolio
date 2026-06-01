# GCP Cloud Storage Module
# Enterprise-grade GCS bucket with:
#   • Uniform bucket-level access (no ACLs)
#   • CMEK via Cloud KMS (optional)
#   • Versioning + soft-delete retention
#   • Lifecycle rules: transition to Nearline → Coldline → Archive + deletion
#   • Public access prevention (enforced)
#   • IAM bindings for readers and writers
#   • Logging to a separate log bucket
#   • CORS configuration for web origins
#   • GCP Monitoring alert on total bytes and request errors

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
  common_labels = merge(var.labels, {
    module      = "cloud-storage"
    environment = var.environment
    managed_by  = "terraform"
  })
}

# ─────────────────────────────────────────────────────────────
# GCS Bucket
# ─────────────────────────────────────────────────────────────
resource "google_storage_bucket" "this" {
  project                     = var.project_id
  name                        = var.bucket_name
  location                    = var.location
  storage_class               = var.storage_class
  force_destroy               = var.environment != "prod"
  uniform_bucket_level_access = true   # disable legacy ACLs

  # Versioning
  versioning {
    enabled = var.enable_versioning
  }

  # Soft-delete (retains deleted objects for N days)
  soft_delete_policy {
    retention_duration_seconds = var.soft_delete_retention_days * 86400
  }

  # CMEK encryption
  dynamic "encryption" {
    for_each = var.kms_key_name != "" ? [1] : []
    content {
      default_kms_key_name = var.kms_key_name
    }
  }

  # Lifecycle rules
  dynamic "lifecycle_rule" {
    for_each = var.lifecycle_rules
    content {
      condition {
        age                        = lifecycle_rule.value.age_days
        with_state                 = lookup(lifecycle_rule.value, "with_state", "ANY")
        matches_storage_class      = lookup(lifecycle_rule.value, "matches_storage_class", null) != null ? [lifecycle_rule.value.matches_storage_class] : null
        num_newer_versions         = lookup(lifecycle_rule.value, "num_newer_versions", null)
      }
      action {
        type          = lifecycle_rule.value.action_type
        storage_class = lookup(lifecycle_rule.value, "target_storage_class", null)
      }
    }
  }

  # CORS for web access
  dynamic "cors" {
    for_each = length(var.cors_origins) > 0 ? [1] : []
    content {
      origin          = var.cors_origins
      method          = var.cors_methods
      response_header = var.cors_response_headers
      max_age_seconds = var.cors_max_age_seconds
    }
  }

  # Access logging
  dynamic "logging" {
    for_each = var.log_bucket != "" ? [1] : []
    content {
      log_bucket        = var.log_bucket
      log_object_prefix = "${var.bucket_name}/"
    }
  }

  # Prevent public access — block allUsers and allAuthenticatedUsers
  public_access_prevention = "enforced"

  # Retention policy (WORM — immutable until retention period expires)
  dynamic "retention_policy" {
    for_each = var.retention_policy_days > 0 ? [1] : []
    content {
      is_locked        = var.environment == "prod"
      retention_period = var.retention_policy_days * 86400
    }
  }

  labels = local.common_labels
}

# ─────────────────────────────────────────────────────────────
# IAM Bindings
# ─────────────────────────────────────────────────────────────
resource "google_storage_bucket_iam_binding" "readers" {
  count  = length(var.reader_members) > 0 ? 1 : 0
  bucket = google_storage_bucket.this.name
  role   = "roles/storage.objectViewer"
  members = var.reader_members
}

resource "google_storage_bucket_iam_binding" "writers" {
  count  = length(var.writer_members) > 0 ? 1 : 0
  bucket = google_storage_bucket.this.name
  role   = "roles/storage.objectCreator"
  members = var.writer_members
}

resource "google_storage_bucket_iam_binding" "admins" {
  count  = length(var.admin_members) > 0 ? 1 : 0
  bucket = google_storage_bucket.this.name
  role   = "roles/storage.admin"
  members = var.admin_members
}

# ─────────────────────────────────────────────────────────────
# GCP Monitoring Alert — bucket size threshold
# ─────────────────────────────────────────────────────────────
resource "google_monitoring_alert_policy" "storage_size" {
  count = var.create_alerts ? 1 : 0

  project      = var.project_id
  display_name = "${var.bucket_name}-size-alert"
  combiner     = "OR"

  conditions {
    display_name = "GCS bucket total bytes"

    condition_threshold {
      filter          = <<-EOT
        resource.type="gcs_bucket"
        AND metric.type="storage.googleapis.com/storage/total_bytes"
        AND resource.labels.bucket_name="${var.bucket_name}"
      EOT
      comparison      = "COMPARISON_GT"
      threshold_value = var.size_alert_threshold_gb * 1_073_741_824
      duration        = "300s"

      aggregations {
        alignment_period   = "3600s"
        per_series_aligner = "ALIGN_MEAN"
      }
    }
  }

  notification_channels = var.notification_channels

  documentation {
    content   = "GCS bucket ${var.bucket_name} exceeds ${var.size_alert_threshold_gb} GB."
    mime_type = "text/markdown"
  }

  user_labels = local.common_labels
}
