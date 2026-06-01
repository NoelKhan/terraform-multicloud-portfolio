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
  description = "GKE Kubernetes release channel or version"
  type        = string
  default     = "STABLE"
}
