variable "project_name" {
  description = "Project name used in resource naming"
  type        = string
}

variable "environment" {
  description = "Deployment environment (dev | staging | prod)"
  type        = string
  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "environment must be dev, staging, or prod"
  }
}

variable "scope" {
  description = "WAF scope: REGIONAL (ALB/API GW) or CLOUDFRONT"
  type        = string
  default     = "REGIONAL"
  validation {
    condition     = contains(["REGIONAL", "CLOUDFRONT"], var.scope)
    error_message = "scope must be REGIONAL or CLOUDFRONT"
  }
}

variable "resource_arns" {
  description = "List of resource ARNs (ALB, API Gateway stage, AppSync) to associate with this WAF"
  type        = list(string)
  default     = []
}

variable "allowlist_cidrs" {
  description = "IP CIDRs always allowed through (bypass WAF rules)"
  type        = list(string)
  default     = []
}

variable "denylist_cidrs" {
  description = "IP CIDRs always blocked (highest priority)"
  type        = list(string)
  default     = []
}

variable "blocked_countries" {
  description = "ISO 3166-1 alpha-2 country codes to block (e.g. [\"CN\", \"RU\"])"
  type        = list(string)
  default     = []
}

variable "rate_limit_requests_per_5min" {
  description = "Max requests per 5-minute window per IP before blocking"
  type        = number
  default     = 2000
  validation {
    condition     = var.rate_limit_requests_per_5min >= 100
    error_message = "AWS WAF minimum rate limit is 100"
  }
}

variable "enable_sqli_protection" {
  description = "Enable AWS Managed SQLi rule group"
  type        = bool
  default     = true
}

variable "enable_linux_protection" {
  description = "Enable AWS Managed Linux OS rule group"
  type        = bool
  default     = false
}

variable "crs_rule_overrides" {
  description = "Map of CRS rule names to override actions (e.g. { \"SizeRestrictions_BODY\" = \"count\" })"
  type        = map(string)
  default     = {}
}

variable "log_bucket_arn" {
  description = "S3 bucket ARN for WAF logs via Kinesis Firehose (empty = skip logging)"
  type        = string
  default     = ""
}

variable "redact_authorization_header" {
  description = "Redact the Authorization header from WAF logs"
  type        = bool
  default     = true
}

variable "create_alarms" {
  description = "Create CloudWatch alarms for WAF metrics"
  type        = bool
  default     = true
}

variable "blocked_requests_alarm_threshold" {
  description = "Number of blocked requests in 5 min to trigger alarm"
  type        = number
  default     = 500
}

variable "alarm_sns_arn" {
  description = "SNS topic ARN for CloudWatch alarm notifications (empty = no notification)"
  type        = string
  default     = ""
}

variable "tags" {
  description = "Additional tags to merge with module default tags"
  type        = map(string)
  default     = {}
}
