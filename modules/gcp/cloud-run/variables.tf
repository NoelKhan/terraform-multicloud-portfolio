variable "gcp_project_id" { type = string }
variable "region"         { type = string }
variable "project_name"   { type = string }
variable "environment"    { type = string }
variable "service_name"   { type = string }

variable "container_image" {
  description = "Full Docker image URI (e.g. us-central1-docker.pkg.dev/proj/repo/app:v1.2.3)"
  type        = string
}

variable "container_port"         { type = number; default = 8080 }
variable "cpu"                    { type = string; default = "1" }
variable "memory"                 { type = string; default = "512Mi" }
variable "min_instances"          { type = number; default = 1 }
variable "max_instances"          { type = number; default = 10 }
variable "max_concurrency"        { type = number; default = 80 }
variable "request_timeout"        { type = number; default = 60 }

variable "ingress" {
  type    = string
  default = "INGRESS_TRAFFIC_INTERNAL_LOAD_BALANCER"
  validation {
    condition     = contains(["INGRESS_TRAFFIC_ALL", "INGRESS_TRAFFIC_INTERNAL_ONLY", "INGRESS_TRAFFIC_INTERNAL_LOAD_BALANCER"], var.ingress)
    error_message = "ingress must be ALL, INTERNAL_ONLY, or INTERNAL_LOAD_BALANCER."
  }
}

variable "allow_public_access"    { type = bool; default = false }
variable "invoker_members"        { type = list(string); default = [] }
variable "service_account_roles"  { type = list(string); default = [] }

variable "vpc_network"            { type = string; default = null }
variable "vpc_connector_name"     { type = string; default = null }
variable "vpc_connector_subnet"   { type = string; default = null }
variable "vpc_connector_max_throughput" { type = number; default = 300 }
variable "vpc_egress"             { type = string; default = "PRIVATE_RANGES_ONLY" }

variable "health_check_path"      { type = string; default = "/health" }
variable "startup_probe_initial_delay" { type = number; default = 5 }

variable "environment_variables" {
  type    = map(string)
  default = {}
}

variable "secret_environment_variables" {
  description = "Map of env var name → {secret_name, version} from Secret Manager"
  type = map(object({
    secret_name = string
    version     = string
  }))
  default = {}
}

variable "create_uptime_check"    { type = bool;   default = true }
variable "create_alerts"          { type = bool;   default = true }
variable "latency_threshold_ms"   { type = number; default = 2000 }
variable "error_rate_threshold"   { type = number; default = 1 }
variable "notification_channels"  { type = list(string); default = [] }

variable "labels" { type = map(string); default = {} }
