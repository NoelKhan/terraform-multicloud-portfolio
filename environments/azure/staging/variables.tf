variable "subscription_id" {
  description = "Azure subscription ID"
  type        = string
  default     = ""
}

variable "location" {
  description = "Azure region for primary resources"
  type        = string
  default     = "East US 2"
}

variable "project_name" {
  description = "Project name (used as name prefix)"
  type        = string
  default     = "tf-portfolio"
}

variable "environment" {
  description = "Environment name"
  type        = string
  default     = "staging"
}

variable "kubernetes_version" {
  description = "AKS Kubernetes version"
  type        = string
  default     = "1.30"
}

variable "aks_admin_group_ids" {
  description = "List of Azure AD group object IDs for AKS admin access"
  type        = list(string)
  default     = []
}
