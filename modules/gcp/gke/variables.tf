# GCP GKE Module Variables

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

variable "region" {
  description = "GCP region"
  type        = string
}

variable "zones" {
  description = "GCP zones"
  type        = list(string)
  default     = []
}

variable "regional" {
  description = "Create regional cluster"
  type        = bool
  default     = true
}

variable "labels" {
  description = "Resource labels"
  type        = map(string)
  default     = {}
}

# Network
variable "network" {
  description = "VPC network name"
  type        = string
}

variable "subnetwork" {
  description = "Subnetwork name"
  type        = string
}

variable "pods_range_name" {
  description = "Pods secondary range name"
  type        = string
}

variable "services_range_name" {
  description = "Services secondary range name"
  type        = string
}

# Private cluster
variable "enable_private_nodes" {
  description = "Enable private nodes"
  type        = bool
  default     = true
}

variable "enable_private_endpoint" {
  description = "Enable private endpoint"
  type        = bool
  default     = false
}

variable "master_ipv4_cidr_block" {
  description = "Master CIDR block"
  type        = string
  default     = "172.16.0.0/28"
}

variable "master_authorized_networks" {
  description = "Master authorized networks"
  type = list(object({
    cidr_block   = string
    display_name = string
  }))
  default = []
}

# Features
variable "enable_intranode_visibility" {
  description = "Enable intranode visibility"
  type        = bool
  default     = true
}

variable "enable_binary_authorization" {
  description = "Enable binary authorization"
  type        = bool
  default     = false
}

variable "release_channel" {
  description = "Release channel"
  type        = string
  default     = "REGULAR"
}

# Maintenance
variable "maintenance_start_time" {
  description = "Maintenance start time"
  type        = string
  default     = "2024-01-01T05:00:00Z"
}

variable "maintenance_end_time" {
  description = "Maintenance end time"
  type        = string
  default     = "2024-01-01T09:00:00Z"
}

variable "maintenance_recurrence" {
  description = "Maintenance recurrence"
  type        = string
  default     = "FREQ=WEEKLY;BYDAY=SA,SU"
}

# Addons
variable "enable_http_load_balancing" {
  description = "Enable HTTP load balancing"
  type        = bool
  default     = true
}

variable "enable_horizontal_pod_autoscaling" {
  description = "Enable HPA"
  type        = bool
  default     = true
}

variable "enable_network_policy" {
  description = "Enable network policy"
  type        = bool
  default     = true
}

variable "enable_gcs_fuse_csi_driver" {
  description = "Enable GCS Fuse CSI driver"
  type        = bool
  default     = false
}

variable "enable_gce_pd_csi_driver" {
  description = "Enable GCE PD CSI driver"
  type        = bool
  default     = true
}

variable "enable_dns_cache" {
  description = "Enable DNS cache"
  type        = bool
  default     = true
}

variable "enable_vertical_pod_autoscaling" {
  description = "Enable VPA"
  type        = bool
  default     = true
}

# Node auto-provisioning
variable "enable_node_auto_provisioning" {
  description = "Enable node auto-provisioning"
  type        = bool
  default     = false
}

variable "nap_min_cpu" {
  description = "NAP minimum CPU"
  type        = number
  default     = 0
}

variable "nap_max_cpu" {
  description = "NAP maximum CPU"
  type        = number
  default     = 100
}

variable "nap_min_memory" {
  description = "NAP minimum memory (GB)"
  type        = number
  default     = 0
}

variable "nap_max_memory" {
  description = "NAP maximum memory (GB)"
  type        = number
  default     = 1000
}

# Service account
variable "service_account" {
  description = "Node service account email"
  type        = string
  default     = ""
}

# Logging and monitoring
variable "logging_enabled_components" {
  description = "Logging components"
  type        = list(string)
  default     = ["SYSTEM_COMPONENTS", "WORKLOADS"]
}

variable "monitoring_enabled_components" {
  description = "Monitoring components"
  type        = list(string)
  default     = ["SYSTEM_COMPONENTS"]
}

variable "enable_managed_prometheus" {
  description = "Enable managed Prometheus"
  type        = bool
  default     = true
}

variable "enable_cost_allocation" {
  description = "Enable cost allocation"
  type        = bool
  default     = true
}

# Node pools
variable "node_pools" {
  description = "Node pool configurations"
  type = map(object({
    machine_type       = string
    disk_size_gb       = number
    disk_type          = optional(string, "pd-standard")
    image_type         = optional(string, "COS_CONTAINERD")
    preemptible        = optional(bool, false)
    spot               = optional(bool, false)
    initial_node_count = number
    min_count          = number
    max_count          = number
    location_policy    = optional(string, "BALANCED")
    max_surge          = optional(number, 1)
    max_unavailable    = optional(number, 0)
    labels             = optional(map(string), {})
    tags               = optional(list(string), [])
    taints = optional(list(object({
      key    = string
      value  = string
      effect = string
    })), [])
  }))
}

# Workload Identity
variable "workload_identity_bindings" {
  description = "Workload Identity bindings"
  type = map(object({
    gcp_service_account_id = string
    k8s_namespace          = string
    k8s_service_account    = string
  }))
  default = {}
}
