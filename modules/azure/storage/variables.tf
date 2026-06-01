variable "project_name" {
  description = "Project name used to derive storage account name"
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

variable "resource_group_name" {
  description = "Azure resource group name"
  type        = string
}

variable "location" {
  description = "Azure region"
  type        = string
}

variable "account_name" {
  description = "Explicit storage account name (3–24 lowercase alphanumeric). Auto-derived when empty."
  type        = string
  default     = ""
}

variable "account_tier" {
  description = "Storage account tier (Standard | Premium)"
  type        = string
  default     = "Standard"
  validation {
    condition     = contains(["Standard", "Premium"], var.account_tier)
    error_message = "account_tier must be Standard or Premium"
  }
}

variable "replication_type" {
  description = "Replication type: LRS | ZRS | GRS | RAGRS | GZRS | RAGZRS"
  type        = string
  default     = "ZRS"
  validation {
    condition     = contains(["LRS", "ZRS", "GRS", "RAGRS", "GZRS", "RAGZRS"], var.replication_type)
    error_message = "replication_type must be one of: LRS, ZRS, GRS, RAGRS, GZRS, RAGZRS"
  }
}

variable "enable_versioning" {
  description = "Enable blob versioning"
  type        = bool
  default     = true
}

variable "soft_delete_retention_days" {
  description = "Days to retain soft-deleted blobs and containers"
  type        = number
  default     = 30
  validation {
    condition     = var.soft_delete_retention_days >= 1 && var.soft_delete_retention_days <= 365
    error_message = "soft_delete_retention_days must be between 1 and 365"
  }
}

variable "days_to_cool" {
  description = "Days since last modification before blob is tiered to Cool"
  type        = number
  default     = 30
}

variable "days_to_archive" {
  description = "Days since last modification before blob is tiered to Archive"
  type        = number
  default     = 90
}

variable "days_to_delete" {
  description = "Days since last modification before blob is deleted (0 = never)"
  type        = number
  default     = 365
}

variable "snapshot_delete_days" {
  description = "Days after snapshot creation before automatic deletion"
  type        = number
  default     = 90
}

variable "lifecycle_prefix_filters" {
  description = "Blob name prefixes for the lifecycle rule (empty = apply to all)"
  type        = list(string)
  default     = []
}

variable "containers" {
  description = <<-EOT
    Map of container configs:
      name -> {
        immutable         = bool
        immutability_days = number
      }
  EOT
  type = map(object({
    immutable         = bool
    immutability_days = number
  }))
  default = {}
}

variable "allowed_ip_ranges" {
  description = "IP addresses/ranges allowed through the storage account firewall"
  type        = list(string)
  default     = []
}

variable "allowed_subnet_ids" {
  description = "Subnet IDs allowed to access the storage account via service endpoint"
  type        = list(string)
  default     = []
}

variable "private_endpoint_subnet_id" {
  description = "Subnet ID for blob private endpoint (empty = skip)"
  type        = string
  default     = ""
}

variable "key_vault_key_id" {
  description = "Azure Key Vault key ID for CMEK encryption (empty = Microsoft-managed key)"
  type        = string
  default     = ""
}

variable "log_analytics_workspace_id" {
  description = "Log Analytics workspace ID for blob diagnostic logs (empty = skip)"
  type        = string
  default     = ""
}

variable "create_alarms" {
  description = "Create Azure Monitor metric alerts"
  type        = bool
  default     = true
}

variable "capacity_alert_threshold_gb" {
  description = "Capacity alert threshold in GB"
  type        = number
  default     = 500
}

variable "alert_action_group_id" {
  description = "Azure Monitor Action Group ID for alert notifications"
  type        = string
  default     = ""
}

variable "tags" {
  description = "Additional tags"
  type        = map(string)
  default     = {}
}
