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

# ── Origins ──────────────────────────────────────────────────

variable "s3_bucket_id" {
  description = "S3 bucket ID used as static origin (leave empty to use custom origin only)"
  type        = string
  default     = ""
}

variable "s3_bucket_arn" {
  description = "S3 bucket ARN — required when s3_bucket_id is set (for OAC bucket policy)"
  type        = string
  default     = ""
}

variable "s3_bucket_regional_domain_name" {
  description = "S3 bucket regional domain name (e.g. my-bucket.s3.us-east-1.amazonaws.com)"
  type        = string
  default     = ""
}

variable "custom_origin_domain" {
  description = "Custom origin domain (ALB DNS name or API Gateway invoke URL)"
  type        = string
  default     = ""
}

variable "origin_custom_headers" {
  description = "Custom headers forwarded to the custom origin (e.g. X-Origin-Verify secret)"
  type        = map(string)
  default     = {}
}

variable "enable_origin_shield" {
  description = "Enable CloudFront Origin Shield for additional caching layer"
  type        = bool
  default     = false
}

variable "origin_shield_region" {
  description = "AWS region for Origin Shield (choose region closest to origin)"
  type        = string
  default     = "us-east-1"
}

# ── Routing ───────────────────────────────────────────────────

variable "default_root_object" {
  description = "Default root object served at / (e.g. index.html)"
  type        = string
  default     = "index.html"
}

variable "api_path_patterns" {
  description = "URL path patterns routed to the custom origin without caching (e.g. [\"/api/*\"])"
  type        = list(string)
  default     = []
}

variable "spa_routing" {
  description = "Enable SPA-style routing: 403/404 responses are rewritten to 200 + index.html"
  type        = bool
  default     = false
}

variable "geo_blocked_countries" {
  description = "ISO 3166-1 alpha-2 country codes to geo-block (empty = no restriction)"
  type        = list(string)
  default     = []
}

# ── TLS / Domain ─────────────────────────────────────────────

variable "domain_aliases" {
  description = "Custom domain aliases (CNAMEs) for the distribution (e.g. [\"cdn.example.com\"])"
  type        = list(string)
  default     = []
}

variable "acm_certificate_arn" {
  description = "ACM certificate ARN (must be in us-east-1). Leave empty for CloudFront default cert."
  type        = string
  default     = ""
}

# ── Security ─────────────────────────────────────────────────

variable "waf_acl_arn" {
  description = "WAFv2 WebACL ARN (must be CLOUDFRONT scope). Leave empty to skip."
  type        = string
  default     = ""
}

variable "custom_response_headers" {
  description = "Additional response headers to add via headers policy (header_name → value)"
  type        = map(string)
  default     = {}
}

# ── Performance ───────────────────────────────────────────────

variable "price_class" {
  description = "CloudFront price class (PriceClass_100=US/EU, PriceClass_200=+Asia, PriceClass_All)"
  type        = string
  default     = "PriceClass_100"
  validation {
    condition     = contains(["PriceClass_100", "PriceClass_200", "PriceClass_All"], var.price_class)
    error_message = "price_class must be PriceClass_100, PriceClass_200, or PriceClass_All"
  }
}

# ── Logging ───────────────────────────────────────────────────

variable "log_bucket_domain_name" {
  description = "S3 bucket domain name for access logs (e.g. logs-bucket.s3.amazonaws.com)"
  type        = string
  default     = ""
}

# ── Alarms ────────────────────────────────────────────────────

variable "create_alarms" {
  description = "Create CloudWatch alarms for 5xx error rate and cache hit ratio"
  type        = bool
  default     = true
}

variable "error_rate_threshold_pct" {
  description = "5xx error rate (%) threshold to trigger alarm"
  type        = number
  default     = 1.0
}

variable "cache_hit_alarm_threshold_pct" {
  description = "Cache hit ratio (%) below which an alarm triggers"
  type        = number
  default     = 80.0
}

variable "alarm_sns_arn" {
  description = "SNS topic ARN for CloudWatch alarm notifications (empty = no notification)"
  type        = string
  default     = ""
}

variable "tags" {
  description = "Additional tags"
  type        = map(string)
  default     = {}
}
