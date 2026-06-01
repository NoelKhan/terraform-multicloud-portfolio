variable "project_name"        { type = string }
variable "environment"         { type = string }
variable "resource_group_name" { type = string }

variable "sku_name" {
  type    = string
  default = "standard"
  validation {
    condition     = contains(["standard", "premium"], var.sku_name)
    error_message = "sku_name must be 'standard' or 'premium'."
  }
}

variable "soft_delete_retention_days" { type = number; default = 90 }
variable "purge_protection"           { type = bool;   default = true }
variable "enable_rbac_authorization"  { type = bool;   default = true }

variable "enabled_for_deployment"          { type = bool; default = false }
variable "enabled_for_disk_encryption"     { type = bool; default = false }
variable "enabled_for_template_deployment" { type = bool; default = false }

variable "allowed_ip_cidrs"         { type = list(string); default = [] }
variable "allowed_subnet_ids"       { type = list(string); default = [] }
variable "private_endpoint_subnet_id" { type = string;     default = null }
variable "private_dns_zone_id"      { type = string;       default = null }

# RBAC principals
variable "secrets_user_principal_ids"  { type = list(string); default = [] }
variable "crypto_officer_principal_ids" { type = list(string); default = [] }

# Access policies (used when enable_rbac_authorization = false)
variable "access_policies" {
  type = map(object({
    object_id               = string
    key_permissions         = list(string)
    secret_permissions      = list(string)
    certificate_permissions = list(string)
  }))
  default = {}
}

# Keys
variable "keys" {
  type = map(object({
    key_type             = string
    key_size             = optional(number)
    curve                = optional(string)
    key_opts             = list(string)
    rotation_days        = optional(number)
    rotation_notify_days = optional(number, 30)
  }))
  default = {}
}

# Secrets (initial seeding – rotate out-of-band after first apply)
variable "initial_secrets" {
  type = map(object({
    value        = string
    content_type = optional(string, "text/plain")
    expiry_date  = optional(string)
  }))
  default   = {}
  sensitive = true
}

# Certificates
variable "certificates" {
  type = map(object({
    issuer          = string
    exportable      = bool
    subject         = string
    validity_months = number
    san_dns         = optional(list(string), [])
  }))
  default = {}
}

variable "log_analytics_workspace_id" { type = string; default = null }
variable "create_alerts"              { type = bool;   default = true }
variable "alert_action_group_id"      { type = string; default = null }
variable "api_hit_alert_threshold"    { type = number; default = 10000 }

variable "tags" { type = map(string); default = {} }
