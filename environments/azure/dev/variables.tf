variable "project_name" {
  description = "Project name prefix for all resources"
  type        = string
  default     = "portfolio"
}

variable "location" {
  description = "Azure region"
  type        = string
  default     = "eastus2"
}

variable "subscription_id" {
  description = "Azure subscription ID"
  type        = string
}

variable "kubernetes_version" {
  description = "AKS Kubernetes version"
  type        = string
  default     = "1.28"
}

variable "aks_admin_group_ids" {
  description = "Azure AD group object IDs that get cluster-admin access"
  type        = list(string)
  default     = []
}
