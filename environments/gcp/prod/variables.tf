variable "project_id" {
  description = "GCP project ID"
  type        = string
}

variable "project_name" {
  description = "Short project name used as resource prefix"
  type        = string
  default     = "portfolio"
}

variable "region" {
  description = "GCP region"
  type        = string
  default     = "us-central1"
}

variable "kubernetes_version" {
  description = "GKE release channel (STABLE / REGULAR / RAPID) or pinned version"
  type        = string
  default     = "STABLE"
}

variable "master_authorized_networks" {
  description = "CIDR ranges allowed to reach the GKE master endpoint"
  type = list(object({
    cidr_block   = string
    display_name = string
  }))
  # Restrict to corporate VPN / jump host IPs in production
  default = []
}

variable "alert_email_addresses" {
  description = "Email addresses to receive Cloud Monitoring alerts"
  type        = list(string)
  default     = []
}

variable "cost_center" {
  description = "Cost center label for billing reports"
  type        = string
  default     = "engineering"
}
