variable "project_id" {
  description = "GCP project ID"
  type        = string
}

variable "bucket_name" {
  description = "Globally unique GCS bucket name"
  type        = string
}

variable "environment" {
  description = "Deployment environment (dev | staging | prod)"
  type        = string
  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "environment must be dev, staging, or prod"
  }
}

variable "location" {
  description = "GCS bucket location (e.g. US, EU, ASIA, us-central1)"
  type        = string
  default     = "US"
}

variable "storage_class" {
  description = "Default storage class (STANDARD | NEARLINE | COLDLINE | ARCHIVE)"
  type        = string
  default     = "STANDARD"
  validation {
    condition     = contains(["STANDARD", "NEARLINE", "COLDLINE", "ARCHIVE"], var.storage_class)
    error_message = "storage_class must be STANDARD, NEARLINE, COLDLINE, or ARCHIVE"
  }
}

# ── Versioning & Retention ────────────────────────────────────

variable "enable_versioning" {
  description = "Enable object versioning"
  type        = bool
  default     = true
}

variable "soft_delete_retention_days" {
  description = "Days to retain soft-deleted objects (0 to disable)"
  type        = number
  default     = 7
}

variable "retention_policy_days" {
  description = "WORM retention period in days (0 to disable). Locked in prod."
  type        = number
  default     = 0
}

# ── Lifecycle ─────────────────────────────────────────────────

variable "lifecycle_rules" {
  description = <<-EOT
    Lifecycle rules for the bucket. Each rule is an object:
      age_days            : integer  — condition: object age in days
      action_type         : string   — Delete | SetStorageClass
      with_state          : string   — LIVE | ARCHIVED | ANY (default ANY)
      target_storage_class: string   — target class for SetStorageClass
      num_newer_versions  : number   — delete when N newer versions exist
      matches_storage_class: string  — source storage class condition
  EOT
  type = list(object({
    age_days              = number
    action_type           = string
    with_state            = optional(string, "ANY")
    target_storage_class  = optional(string, null)
    num_newer_versions    = optional(number, null)
    matches_storage_class = optional(string, null)
  }))
  default = [
    { age_days = 30,  action_type = "SetStorageClass", target_storage_class = "NEARLINE" },
    { age_days = 90,  action_type = "SetStorageClass", target_storage_class = "COLDLINE" },
    { age_days = 365, action_type = "SetStorageClass", target_storage_class = "ARCHIVE" },
  ]
}

# ── Encryption ────────────────────────────────────────────────

variable "kms_key_name" {
  description = "Cloud KMS key name for CMEK (empty to use Google-managed encryption)"
  type        = string
  default     = ""
}

# ── IAM ───────────────────────────────────────────────────────

variable "reader_members" {
  description = "IAM members granted roles/storage.objectViewer (e.g. serviceAccount:...)"
  type        = list(string)
  default     = []
}

variable "writer_members" {
  description = "IAM members granted roles/storage.objectCreator"
  type        = list(string)
  default     = []
}

variable "admin_members" {
  description = "IAM members granted roles/storage.admin"
  type        = list(string)
  default     = []
}

# ── CORS ─────────────────────────────────────────────────────

variable "cors_origins" {
  description = "Allowed CORS origins (empty = no CORS config)"
  type        = list(string)
  default     = []
}

variable "cors_methods" {
  description = "Allowed CORS HTTP methods"
  type        = list(string)
  default     = ["GET", "HEAD"]
}

variable "cors_response_headers" {
  description = "Exposed response headers for CORS"
  type        = list(string)
  default     = ["Content-Type", "ETag"]
}

variable "cors_max_age_seconds" {
  description = "CORS preflight cache duration in seconds"
  type        = number
  default     = 3600
}

# ── Logging ───────────────────────────────────────────────────

variable "log_bucket" {
  description = "GCS bucket name for access logs (empty = disabled)"
  type        = string
  default     = ""
}

# ── Monitoring ────────────────────────────────────────────────

variable "create_alerts" {
  description = "Create GCP Monitoring alerts for this bucket"
  type        = bool
  default     = true
}

variable "size_alert_threshold_gb" {
  description = "Alert when bucket exceeds this size in GB"
  type        = number
  default     = 100
}

variable "notification_channels" {
  description = "GCP Monitoring notification channel IDs"
  type        = list(string)
  default     = []
}

variable "labels" {
  description = "Additional GCP resource labels"
  type        = map(string)
  default     = {}
}
