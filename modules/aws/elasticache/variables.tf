variable "project_name" { type = string }
variable "environment"  { type = string }
variable "name"         { type = string; default = "cache" }
variable "vpc_id"       { type = string }
variable "subnet_ids"   { type = list(string) }

variable "engine" {
  type    = string
  default = "redis"
  validation {
    condition     = contains(["redis", "memcached"], var.engine)
    error_message = "engine must be 'redis' or 'memcached'."
  }
}

variable "engine_version"          { type = string; default = "7.1" }
variable "node_type"               { type = string; default = "cache.t4g.medium" }
variable "num_cache_nodes"         { type = number; default = 2 }
variable "parameter_group_family"  { type = string; default = "redis7" }
variable "multi_az"                { type = bool;   default = true }
variable "cluster_mode_enabled"    { type = bool;   default = false }
variable "num_node_groups"         { type = number; default = 1 }
variable "replicas_per_node_group" { type = number; default = 1 }

variable "maxmemory_policy" {
  description = "Redis eviction policy when memory is full"
  type        = string
  default     = "allkeys-lru"
}

variable "auth_token" {
  description = "AUTH token for Redis in-transit encryption (16–128 chars)"
  type        = string
  default     = null
  sensitive   = true
}

variable "kms_key_arn"             { type = string; default = null }
variable "allowed_security_group_ids" { type = list(string); default = [] }

variable "maintenance_window"      { type = string; default = "sun:05:00-sun:06:00" }
variable "snapshot_window"         { type = string; default = "03:00-04:00" }
variable "snapshot_retention_days" { type = number; default = 7 }

variable "create_alarms"              { type = bool;   default = true }
variable "alarm_cpu_threshold"        { type = number; default = 75 }
variable "alarm_memory_threshold"     { type = number; default = 80 }
variable "alarm_evictions_threshold"  { type = number; default = 100 }
variable "alarm_sns_arn"              { type = string; default = null }

variable "tags" { type = map(string); default = {} }
