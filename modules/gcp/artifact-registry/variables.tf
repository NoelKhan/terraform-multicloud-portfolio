variable "project_id" {
  description = "GCP project ID"
  type        = string
}

variable "location" {
  description = "Artifact Registry region or multi-region (e.g. us-east1, us, europe)"
  type        = string
}

variable "repository_id" {
  description = "Unique repository ID (lowercase, hyphens OK, 2–63 chars)"
  type        = string
  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{1,62}$", var.repository_id))
    error_message = "repository_id must start with a letter, use only lowercase alphanumeric and hyphens (2–63 chars)"
  }
}

variable "environment" {
  description = "Deployment environment (dev | staging | prod)"
  type        = string
  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "environment must be dev, staging, or prod"
  }
}

variable "format" {
  description = "Repository format (DOCKER | MAVEN | NPM | PYTHON | APT | YUM | GENERIC)"
  type        = string
  default     = "DOCKER"
  validation {
    condition     = contains(["DOCKER", "MAVEN", "NPM", "PYTHON", "APT", "YUM", "GENERIC"], var.format)
    error_message = "format must be one of DOCKER, MAVEN, NPM, PYTHON, APT, YUM, GENERIC"
  }
}

variable "kms_key_name" {
  description = "Cloud KMS key name for CMEK encryption (empty = Google-managed key)"
  type        = string
  default     = ""
}

variable "maven_allow_snapshot_overwrites" {
  description = "Allow snapshot version overwrites (Maven repositories only)"
  type        = bool
  default     = false
}

variable "maven_version_policy" {
  description = "Maven version policy: VERSION_POLICY_UNSPECIFIED | RELEASE | SNAPSHOT"
  type        = string
  default     = "VERSION_POLICY_UNSPECIFIED"
}

variable "reader_service_accounts" {
  description = "Service account emails granted roles/artifactregistry.reader (for k8s nodes, Cloud Run)"
  type        = list(string)
  default     = []
}

variable "writer_service_accounts" {
  description = "Service account emails granted roles/artifactregistry.writer (for CI/CD)"
  type        = list(string)
  default     = []
}

variable "create_staging_cache" {
  description = "Create a secondary cache repository for layer caching"
  type        = bool
  default     = false
}

variable "create_alerts" {
  description = "Create GCP Monitoring alert policies for this repository"
  type        = bool
  default     = true
}

variable "error_rate_alert_threshold" {
  description = "Errors per second threshold to trigger the push/pull error alert"
  type        = number
  default     = 1
}

variable "notification_channels" {
  description = "List of GCP Monitoring notification channel IDs for alerts"
  type        = list(string)
  default     = []
}

variable "labels" {
  description = "Additional GCP labels to apply to all resources"
  type        = map(string)
  default     = {}
}
