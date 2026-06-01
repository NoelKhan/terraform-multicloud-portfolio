variable "domain_name" {
  description = "Root domain name (e.g. example.com)"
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

# ── Zone creation ─────────────────────────────────────────────

variable "create_public_zone" {
  description = "Create a public Route 53 hosted zone"
  type        = bool
  default     = true
}

variable "create_private_zone" {
  description = "Create a private Route 53 hosted zone"
  type        = bool
  default     = false
}

variable "private_domain_name" {
  description = "Private zone domain name (default: <environment>.<domain_name>)"
  type        = string
  default     = ""
}

variable "private_zone_vpc_ids" {
  description = "VPC IDs to associate with the private zone"
  type        = list(string)
  default     = []
}

variable "existing_public_zone_id" {
  description = "Use this zone ID instead of creating a new public zone"
  type        = string
  default     = ""
}

variable "existing_private_zone_id" {
  description = "Use this zone ID instead of creating a new private zone"
  type        = string
  default     = ""
}

# ── Health Checks ─────────────────────────────────────────────

variable "health_checks" {
  description = <<-EOT
    Map of health check definitions. Each key becomes the health check name.
    Supported fields:
      fqdn             : string  — hostname to check
      type             : string  — HTTP | HTTPS | TCP | HTTP_STR_MATCH | HTTPS_STR_MATCH
      port             : number  — port to check
      path             : string  — URL path (default /health)
      failure_threshold: number  — (default 3)
      request_interval : number  — 10 or 30 seconds (default 30)
      regions          : list    — checker regions (default us-east-1, eu-west-1, ap-southeast-1)
  EOT
  type = map(object({
    fqdn              = string
    type              = string
    port              = number
    path              = optional(string, "/health")
    failure_threshold = optional(number, 3)
    request_interval  = optional(number, 30)
    regions           = optional(list(string), ["us-east-1", "eu-west-1", "ap-southeast-1"])
  }))
  default = {}
}

# ── Records ───────────────────────────────────────────────────

variable "alias_records" {
  description = <<-EOT
    Map of alias records (A/AAAA pointing to AWS services).
    Fields: name, alias_dns_name, alias_hosted_zone_id, record_type (A|AAAA),
            evaluate_target_health (bool), private (bool)
  EOT
  type = map(object({
    name                    = string
    alias_dns_name          = string
    alias_hosted_zone_id    = string
    record_type             = optional(string, "A")
    evaluate_target_health  = optional(bool, true)
    private                 = optional(bool, false)
  }))
  default = {}
}

variable "simple_records" {
  description = <<-EOT
    Map of simple DNS records (CNAME, TXT, MX, etc.).
    Fields: name, type, values (list), ttl, private (bool)
  EOT
  type = map(object({
    name    = string
    type    = string
    values  = list(string)
    ttl     = optional(number, 300)
    private = optional(bool, false)
  }))
  default = {}
}

variable "weighted_records" {
  description = <<-EOT
    Map of weighted routing records (blue/green, canary).
    Fields: name, type, values, set_identifier, weight, ttl, private
  EOT
  type = map(object({
    name           = string
    type           = string
    values         = list(string)
    set_identifier = string
    weight         = number
    ttl            = optional(number, 60)
    private        = optional(bool, false)
  }))
  default = {}
}

variable "latency_records" {
  description = <<-EOT
    Map of latency-based routing records (active-active multi-region).
    Fields: name, type, values, set_identifier, region, ttl, health_check_key, private
  EOT
  type = map(object({
    name             = string
    type             = string
    values           = list(string)
    set_identifier   = string
    region           = string
    ttl              = optional(number, 60)
    health_check_key = optional(string, null)
    private          = optional(bool, false)
  }))
  default = {}
}

variable "failover_records" {
  description = <<-EOT
    Map of failover routing records (active/passive DR).
    Fields: name, type, values, set_identifier, failover_type (PRIMARY|SECONDARY),
            ttl, health_check_key, private
  EOT
  type = map(object({
    name             = string
    type             = string
    values           = list(string)
    set_identifier   = string
    failover_type    = string
    ttl              = optional(number, 60)
    health_check_key = optional(string, null)
    private          = optional(bool, false)
  }))
  default = {}
}

# ── DNSSEC ────────────────────────────────────────────────────

variable "enable_dnssec" {
  description = "Enable DNSSEC signing for the public hosted zone (requires KMS key in us-east-1)"
  type        = bool
  default     = false
}

variable "dnssec_kms_key_arn" {
  description = "KMS key ARN in us-east-1 for DNSSEC key-signing key"
  type        = string
  default     = ""
}

# ── Alarms ────────────────────────────────────────────────────

variable "create_alarms" {
  description = "Create CloudWatch alarms for health check failures"
  type        = bool
  default     = true
}

variable "alarm_sns_arn" {
  description = "SNS topic ARN for alarm notifications"
  type        = string
  default     = ""
}

variable "tags" {
  description = "Additional resource tags"
  type        = map(string)
  default     = {}
}
