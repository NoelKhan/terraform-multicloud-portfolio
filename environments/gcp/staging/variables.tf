variable "project_id" {
  description = "GCP project ID"
  type        = string
}

variable "region" {
  description = "GCP region"
  type        = string
  default     = "us-central1"
}

variable "project_name" {
  description = "Project name prefix"
  type        = string
  default     = "tf-portfolio"
}

variable "environment" {
  description = "Environment name"
  type        = string
  default     = "staging"
}

variable "kubernetes_version" {
  description = "GKE Kubernetes version (latest-release or specific)"
  type        = string
  default     = "latest"
}

variable "admin_cidr_block" {
  description = "CIDR block permitted to access the GKE control plane"
  type        = string
  default     = "0.0.0.0/0"   # Override with corp IP in production-like deploys
}

variable "alert_email" {
  description = "Email for Cloud Monitoring alerts"
  type        = string
  default     = ""
}

variable "api_hostname" {
  description = "Hostname for the uptime check (e.g. staging-api.example.com)"
  type        = string
  default     = "staging-api.example.com"
}
