variable "project_id" {
  description = "GCP project ID"
  type        = string
}

variable "name" {
  description = "Short name for the Cloud SQL instance (e.g. 'app', 'analytics')"
  type        = string
}

variable "environment" {
  description = "Deployment environment (dev | staging | prod)"
  type        = string
  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "environment must be one of: dev, staging, prod"
  }
}

variable "region" {
  description = "GCP region for the primary instance"
  type        = string
  default     = "us-central1"
}

variable "vpc_network_id" {
  description = "Self-link of the VPC network to peer for private IP"
  type        = string
}

variable "postgres_version" {
  description = "PostgreSQL version (e.g. POSTGRES_15, POSTGRES_16)"
  type        = string
  default     = "POSTGRES_15"
  validation {
    condition     = can(regex("^POSTGRES_[0-9]+$", var.postgres_version))
    error_message = "postgres_version must be in format POSTGRES_<major> e.g. POSTGRES_15"
  }
}

variable "tier" {
  description = "Cloud SQL machine type (e.g. db-custom-2-7680, db-g1-small)"
  type        = string
  default     = "db-custom-2-7680"
}

variable "disk_size_gb" {
  description = "Initial disk size in GB (auto-resize enabled)"
  type        = number
  default     = 50
  validation {
    condition     = var.disk_size_gb >= 10
    error_message = "disk_size_gb must be >= 10"
  }
}

variable "deletion_protection" {
  description = "Enable Terraform deletion protection on the instance"
  type        = bool
  default     = true
}

variable "databases" {
  description = "List of database names to create inside the instance"
  type        = list(string)
  default     = ["app"]
}

variable "sql_users" {
  description = "Map of built-in SQL users. Password is managed externally (rotated via Secret Manager)."
  type = map(object({
    password = string
  }))
  default   = {}
  sensitive = true
}

variable "iam_database_users" {
  description = "List of GCP service account emails allowed to log in via IAM auth"
  type        = list(string)
  default     = []
}

variable "read_replicas" {
  description = "Map of read replicas to create. Key becomes the replica suffix."
  type = map(object({
    region      = optional(string)
    tier        = optional(string)
    disk_size_gb = optional(number)
  }))
  default = {}
}

# ─── Backup ─────────────────────────────────────────────────
variable "backup_start_time" {
  description = "UTC time to start the daily backup window (HH:MM)"
  type        = string
  default     = "02:00"
}

variable "backup_region" {
  description = "GCP region for cross-region backup storage (leave empty = same region)"
  type        = string
  default     = "us-east1"
}

variable "retained_backups" {
  description = "Number of automated backups to retain"
  type        = number
  default     = 14
}

variable "transaction_log_retention_days" {
  description = "Days to retain transaction logs for PITR (1–7)"
  type        = number
  default     = 7
  validation {
    condition     = var.transaction_log_retention_days >= 1 && var.transaction_log_retention_days <= 7
    error_message = "transaction_log_retention_days must be between 1 and 7"
  }
}

# ─── Tuning ─────────────────────────────────────────────────
variable "max_connections" {
  description = "PostgreSQL max_connections flag value"
  type        = number
  default     = 200
}

# ─── Maintenance window ─────────────────────────────────────
variable "maintenance_window_day" {
  description = "Day of the week for maintenance (1=Monday … 7=Sunday)"
  type        = number
  default     = 7  # Sunday
  validation {
    condition     = var.maintenance_window_day >= 1 && var.maintenance_window_day <= 7
    error_message = "maintenance_window_day must be 1–7"
  }
}

variable "maintenance_window_hour" {
  description = "UTC hour for the maintenance window (0–23)"
  type        = number
  default     = 3
  validation {
    condition     = var.maintenance_window_hour >= 0 && var.maintenance_window_hour <= 23
    error_message = "maintenance_window_hour must be 0–23"
  }
}

# ─── Network ────────────────────────────────────────────────
variable "authorized_networks" {
  description = "Additional authorised network CIDRs (use sparingly; private IP preferred)"
  type = list(object({
    name = string
    cidr = string
  }))
  default = []
}

# ─── Monitoring ─────────────────────────────────────────────
variable "create_alarms" {
  description = "Create Cloud Monitoring alert policies"
  type        = bool
  default     = true
}

variable "alert_email" {
  description = "Email address for alert notifications (leave empty to skip)"
  type        = string
  default     = ""
}

variable "cpu_alarm_threshold" {
  description = "CPU utilisation threshold (0–100) to trigger alert"
  type        = number
  default     = 80
}

variable "disk_alarm_threshold" {
  description = "Disk utilisation threshold (0–100) to trigger alert"
  type        = number
  default     = 85
}

variable "connection_alarm_threshold" {
  description = "Number of active connections to trigger alert"
  type        = number
  default     = 150
}

variable "replication_lag_alarm_seconds" {
  description = "Replication lag in seconds to trigger alert"
  type        = number
  default     = 30
}

# ─── Tags / Labels ──────────────────────────────────────────
variable "labels" {
  description = "Additional resource labels to apply"
  type        = map(string)
  default     = {}
}
