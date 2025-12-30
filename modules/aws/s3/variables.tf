# AWS S3 Module Variables

variable "name" {
  description = "Base name for resources"
  type        = string
}

variable "environment" {
  description = "Environment name"
  type        = string
}

variable "tags" {
  description = "Additional tags"
  type        = map(string)
  default     = {}
}

variable "bucket_name" {
  description = "Custom bucket name (auto-generated if empty)"
  type        = string
  default     = ""
}

variable "force_destroy" {
  description = "Allow bucket deletion with objects"
  type        = bool
  default     = false
}

variable "versioning_enabled" {
  description = "Enable versioning"
  type        = bool
  default     = true
}

variable "encryption_type" {
  description = "Encryption type (AES256, aws:kms)"
  type        = string
  default     = "AES256"
}

variable "kms_key_id" {
  description = "KMS key ID for encryption"
  type        = string
  default     = ""
}

variable "block_public_access" {
  description = "Block all public access"
  type        = bool
  default     = true
}

variable "enforce_ssl" {
  description = "Enforce SSL/TLS only"
  type        = bool
  default     = true
}

variable "bucket_policy" {
  description = "Custom bucket policy JSON"
  type        = string
  default     = ""
}

variable "lifecycle_rules" {
  description = "Lifecycle rules"
  type = list(object({
    id                        = string
    enabled                   = bool
    prefix                    = optional(string, "")
    expiration_days           = optional(number)
    noncurrent_expiration_days = optional(number)
    transitions = optional(list(object({
      days          = number
      storage_class = string
    })), [])
    noncurrent_transitions = optional(list(object({
      days          = number
      storage_class = string
    })), [])
  }))
  default = []
}

variable "cors_rules" {
  description = "CORS rules"
  type = list(object({
    allowed_headers = optional(list(string), ["*"])
    allowed_methods = list(string)
    allowed_origins = list(string)
    expose_headers  = optional(list(string), [])
    max_age_seconds = optional(number, 3600)
  }))
  default = []
}

variable "logging_bucket" {
  description = "Bucket for access logs"
  type        = string
  default     = ""
}

variable "logging_prefix" {
  description = "Prefix for access logs"
  type        = string
  default     = ""
}

variable "replication_configuration" {
  description = "Replication configuration"
  type = object({
    destination_bucket_arn = string
    storage_class          = optional(string, "STANDARD")
  })
  default = null
}

variable "website_configuration" {
  description = "Static website hosting configuration"
  type = object({
    index_document = optional(string, "index.html")
    error_document = optional(string)
    routing_rules  = optional(list(any), [])
  })
  default = null
}

variable "object_ownership" {
  description = "Object ownership setting"
  type        = string
  default     = "BucketOwnerEnforced"
}

variable "enable_intelligent_tiering" {
  description = "Enable intelligent tiering"
  type        = bool
  default     = false
}
