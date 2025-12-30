# Azure AKS Module Variables

variable "name" {
  description = "Base name for resources"
  type        = string
}

variable "environment" {
  description = "Environment name"
  type        = string
}

variable "location" {
  description = "Azure region"
  type        = string
}

variable "resource_group_name" {
  description = "Resource group name"
  type        = string
}

variable "tags" {
  description = "Resource tags"
  type        = map(string)
  default     = {}
}

variable "dns_prefix" {
  description = "DNS prefix"
  type        = string
  default     = ""
}

variable "kubernetes_version" {
  description = "Kubernetes version"
  type        = string
  default     = "1.28"
}

variable "subnet_id" {
  description = "Subnet ID for AKS nodes"
  type        = string
}

variable "user_assigned_identity_id" {
  description = "User assigned identity ID"
  type        = string
  default     = ""
}

# Default node pool
variable "default_node_pool_vm_size" {
  description = "VM size for default node pool"
  type        = string
  default     = "Standard_D4s_v3"
}

variable "default_node_pool_node_count" {
  description = "Initial node count"
  type        = number
  default     = 3
}

variable "default_node_pool_enable_autoscaling" {
  description = "Enable autoscaling"
  type        = bool
  default     = true
}

variable "default_node_pool_min_count" {
  description = "Minimum node count"
  type        = number
  default     = 2
}

variable "default_node_pool_max_count" {
  description = "Maximum node count"
  type        = number
  default     = 10
}

variable "default_node_pool_os_disk_size" {
  description = "OS disk size in GB"
  type        = number
  default     = 128
}

variable "default_node_pool_os_disk_type" {
  description = "OS disk type"
  type        = string
  default     = "Managed"
}

variable "default_node_pool_labels" {
  description = "Node labels"
  type        = map(string)
  default     = {}
}

variable "default_node_pool_taints" {
  description = "Node taints"
  type        = list(string)
  default     = []
}

variable "max_pods_per_node" {
  description = "Maximum pods per node"
  type        = number
  default     = 110
}

variable "availability_zones" {
  description = "Availability zones"
  type        = list(string)
  default     = ["1", "2", "3"]
}

# Network
variable "network_plugin" {
  description = "Network plugin (azure, kubenet)"
  type        = string
  default     = "azure"
}

variable "network_policy" {
  description = "Network policy (azure, calico)"
  type        = string
  default     = "azure"
}

variable "dns_service_ip" {
  description = "DNS service IP"
  type        = string
  default     = "10.2.0.10"
}

variable "service_cidr" {
  description = "Service CIDR"
  type        = string
  default     = "10.2.0.0/16"
}

variable "outbound_type" {
  description = "Outbound type"
  type        = string
  default     = "loadBalancer"
}

# Azure AD
variable "enable_azure_rbac" {
  description = "Enable Azure RBAC"
  type        = bool
  default     = true
}

variable "admin_group_object_ids" {
  description = "Admin group object IDs"
  type        = list(string)
  default     = []
}

# Addons
variable "enable_azure_policy" {
  description = "Enable Azure Policy"
  type        = bool
  default     = true
}

variable "enable_workload_identity" {
  description = "Enable Workload Identity"
  type        = bool
  default     = true
}

variable "enable_secrets_store_csi_driver" {
  description = "Enable Secrets Store CSI Driver"
  type        = bool
  default     = true
}

variable "log_analytics_workspace_id" {
  description = "Log Analytics workspace ID"
  type        = string
  default     = ""
}

# Private cluster
variable "private_cluster_enabled" {
  description = "Enable private cluster"
  type        = bool
  default     = false
}

variable "private_cluster_public_fqdn_enabled" {
  description = "Enable public FQDN for private cluster"
  type        = bool
  default     = false
}

variable "private_dns_zone_id" {
  description = "Private DNS zone ID"
  type        = string
  default     = null
}

# Encryption
variable "disk_encryption_set_id" {
  description = "Disk encryption set ID"
  type        = string
  default     = null
}

variable "sku_tier" {
  description = "SKU tier (Free, Standard)"
  type        = string
  default     = "Standard"
}

# Maintenance
variable "maintenance_window" {
  description = "Maintenance window"
  type = object({
    day   = string
    hours = list(number)
  })
  default = null
}

# Integrations
variable "container_registry_id" {
  description = "Container Registry ID for ACR pull"
  type        = string
  default     = ""
}

variable "key_vault_id" {
  description = "Key Vault ID for secrets"
  type        = string
  default     = ""
}

# Additional node pools
variable "additional_node_pools" {
  description = "Additional node pools"
  type = map(object({
    vm_size            = string
    node_count         = number
    enable_autoscaling = bool
    min_count          = optional(number, 1)
    max_count          = optional(number, 10)
    os_disk_size_gb    = optional(number, 128)
    os_disk_type       = optional(string, "Managed")
    mode               = optional(string, "User")
    priority           = optional(string, "Regular")
    eviction_policy    = optional(string, "Delete")
    spot_max_price     = optional(number, -1)
    labels             = optional(map(string), {})
    taints             = optional(list(string), [])
  }))
  default = {}
}
