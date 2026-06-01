variable "project_name" {
  description = "Project name (used to derive ACR name when registry_name is not set)"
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
  description = "Name of the Azure resource group"
  type        = string
}

variable "location" {
  description = "Azure region for the registry"
  type        = string
}

variable "registry_name" {
  description = "Explicit ACR name (alphanumeric, 5–50 chars). Auto-derived from project_name+environment when empty."
  type        = string
  default     = ""
}

variable "sku" {
  description = "ACR SKU tier (Basic | Standard | Premium)"
  type        = string
  default     = "Premium"
  validation {
    condition     = contains(["Basic", "Standard", "Premium"], var.sku)
    error_message = "sku must be Basic, Standard, or Premium"
  }
}

variable "untagged_retention_days" {
  description = "Days to retain untagged manifests before deletion (Premium feature)"
  type        = number
  default     = 7
}

variable "enable_content_trust" {
  description = "Enable Notary content trust (requires Premium SKU)"
  type        = bool
  default     = false
}

variable "allowed_ip_ranges" {
  description = "List of IP CIDRs allowed to access the registry (when public access is enabled)"
  type        = list(string)
  default     = []
}

variable "replication_location" {
  description = "Secondary Azure region for geo-replication (Premium, leave empty to skip)"
  type        = string
  default     = ""
}

variable "private_endpoint_subnet_id" {
  description = "Subnet ID for the private endpoint (leave empty to skip)"
  type        = string
  default     = ""
}

variable "pull_principal_ids" {
  description = "List of Entra object IDs (service principals, managed identities) granted AcrPull"
  type        = list(string)
  default     = []
}

variable "push_principal_ids" {
  description = "List of Entra object IDs (CI/CD service principals) granted AcrPush"
  type        = list(string)
  default     = []
}

variable "log_analytics_workspace_id" {
  description = "Log Analytics workspace ID for diagnostic logs (leave empty to skip)"
  type        = string
  default     = ""
}

variable "create_alarms" {
  description = "Create Azure Monitor metric alerts"
  type        = bool
  default     = true
}

variable "alert_action_group_id" {
  description = "Azure Monitor Action Group ID for alerts (leave empty to create alerts without actions)"
  type        = string
  default     = ""
}

variable "storage_alert_threshold_gb" {
  description = "Storage usage alert threshold in GB"
  type        = number
  default     = 100
}

variable "failed_run_alarm_threshold" {
  description = "Number of failed runs in 15 min to trigger alert"
  type        = number
  default     = 5
}

variable "tags" {
  description = "Additional tags"
  type        = map(string)
  default     = {}
}
