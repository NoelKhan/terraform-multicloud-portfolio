variable "project_name"  { type = string }
variable "environment"   { type = string }
variable "name"          { type = string; default = "alb" }
variable "vpc_id"        { type = string }
variable "subnet_ids"    { type = list(string) }
variable "internal"      { type = bool; default = false }
variable "load_balancer_type" { type = string; default = "application" }
variable "idle_timeout"  { type = number; default = 60 }

variable "allowed_cidr_blocks" {
  type    = list(string)
  default = ["0.0.0.0/0"]
}

variable "certificate_arn" {
  type    = string
  default = null
}

variable "additional_certificate_arns" {
  type    = list(string)
  default = []
}

variable "ssl_policy" {
  description = "Security policy for HTTPS. ELBSecurityPolicy-TLS13-1-2-2021-06 is recommended."
  type        = string
  default     = "ELBSecurityPolicy-TLS13-1-2-2021-06"
}

variable "default_target_group" {
  description = "Key from target_groups map to use as the default action"
  type        = string
  default     = "default"
}

variable "target_groups" {
  description = "Map of target group configurations"
  type = map(object({
    port                 = number
    protocol             = string
    target_type          = string
    deregistration_delay = number
    stickiness_enabled   = bool
    health_check = object({
      path                = string
      protocol            = string
      matcher             = string
      interval            = number
      timeout             = number
      healthy_threshold   = number
      unhealthy_threshold = number
    })
  }))
  default = {
    default = {
      port                 = 8080
      protocol             = "HTTP"
      target_type          = "ip"
      deregistration_delay = 30
      stickiness_enabled   = false
      health_check = {
        path                = "/health"
        protocol            = "HTTP"
        matcher             = "200"
        interval            = 30
        timeout             = 5
        healthy_threshold   = 2
        unhealthy_threshold = 3
      }
    }
  }
}

variable "listener_rules" {
  description = "Map of path-based/host-based listener rules"
  type = map(object({
    priority      = number
    target_group  = string
    path_patterns = optional(list(string))
    host_headers  = optional(list(string))
  }))
  default = {}
}

variable "enable_access_logs" {
  type    = bool
  default = true
}

variable "access_log_retention_days" {
  type    = number
  default = 90
}

variable "create_alarms"               { type = bool;   default = true }
variable "alarm_5xx_threshold"         { type = number; default = 10 }
variable "alarm_response_time_threshold" { type = number; default = 2 }
variable "alarm_sns_arn"               { type = string; default = null }

variable "tags" {
  type    = map(string)
  default = {}
}
