# Azure VNet Module Variables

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
  default     = "eastus2"
}

variable "tags" {
  description = "Resource tags"
  type        = map(string)
  default     = {}
}

variable "create_resource_group" {
  description = "Create a new resource group"
  type        = bool
  default     = true
}

variable "resource_group_name" {
  description = "Resource group name"
  type        = string
}

variable "address_space" {
  description = "VNet address space"
  type        = string
  default     = "10.0.0.0/16"
}

variable "dns_servers" {
  description = "Custom DNS servers"
  type        = list(string)
  default     = []
}

variable "public_subnet_count" {
  description = "Number of public subnets"
  type        = number
  default     = 2
}

variable "private_subnet_count" {
  description = "Number of private subnets"
  type        = number
  default     = 2
}

variable "subnet_newbits" {
  description = "Subnet bits to add to address space"
  type        = number
  default     = 8
}

variable "public_service_endpoints" {
  description = "Service endpoints for public subnets"
  type        = list(string)
  default     = []
}

variable "private_service_endpoints" {
  description = "Service endpoints for private subnets"
  type        = list(string)
  default     = ["Microsoft.Sql", "Microsoft.Storage", "Microsoft.KeyVault"]
}

variable "private_subnet_delegations" {
  description = "Subnet delegations for private subnets"
  type = list(object({
    name                    = string
    service_delegation_name = string
    actions                 = list(string)
  }))
  default = []
}

variable "create_aks_subnet" {
  description = "Create AKS subnet"
  type        = bool
  default     = true
}

variable "aks_subnet_newbits" {
  description = "AKS subnet bits"
  type        = number
  default     = 4
}

variable "aks_subnet_offset" {
  description = "AKS subnet offset"
  type        = number
  default     = 4
}

variable "create_database_subnet" {
  description = "Create database subnet"
  type        = bool
  default     = true
}

variable "enable_nat_gateway" {
  description = "Enable NAT gateway"
  type        = bool
  default     = true
}

variable "vnet_peerings" {
  description = "VNet peering configurations"
  type = map(object({
    remote_vnet_id               = string
    allow_virtual_network_access = optional(bool, true)
    allow_forwarded_traffic      = optional(bool, false)
    allow_gateway_transit        = optional(bool, false)
    use_remote_gateways          = optional(bool, false)
  }))
  default = {}
}

variable "private_dns_zones" {
  description = "Private DNS zones to create"
  type        = list(string)
  default     = []
}
