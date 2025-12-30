# GCP VPC Module Variables

variable "name" {
  description = "Base name for resources"
  type        = string
}

variable "environment" {
  description = "Environment name"
  type        = string
}

variable "project_id" {
  description = "GCP project ID"
  type        = string
}

variable "labels" {
  description = "Resource labels"
  type        = map(string)
  default     = {}
}

variable "routing_mode" {
  description = "Network routing mode (REGIONAL, GLOBAL)"
  type        = string
  default     = "GLOBAL"
}

variable "delete_default_routes" {
  description = "Delete default routes on create"
  type        = bool
  default     = false
}

variable "mtu" {
  description = "Network MTU"
  type        = number
  default     = 1460
}

variable "subnets" {
  description = "Subnet configurations"
  type = map(object({
    region                   = string
    ip_cidr_range            = string
    private_ip_google_access = optional(bool, true)
    flow_logs_enabled        = optional(bool, false)
    secondary_ip_ranges = optional(list(object({
      range_name    = string
      ip_cidr_range = string
    })), [])
  }))
}

variable "create_nat_gateway" {
  description = "Create Cloud NAT"
  type        = bool
  default     = true
}

variable "nat_regions" {
  description = "Regions for NAT gateways"
  type        = map(any)
  default     = {}
}

variable "internal_cidr_range" {
  description = "Internal CIDR for firewall rules"
  type        = string
  default     = "10.0.0.0/8"
}

variable "allow_ssh_from_iap" {
  description = "Allow SSH from IAP"
  type        = bool
  default     = true
}

variable "allow_http_https" {
  description = "Allow HTTP/HTTPS traffic"
  type        = bool
  default     = false
}

variable "custom_firewall_rules" {
  description = "Custom firewall rules"
  type = map(object({
    allow = list(object({
      protocol = string
      ports    = list(string)
    }))
    source_ranges = list(string)
    target_tags   = list(string)
    priority      = optional(number, 1000)
  }))
  default = {}
}

variable "enable_private_service_connection" {
  description = "Enable private service connection"
  type        = bool
  default     = true
}
