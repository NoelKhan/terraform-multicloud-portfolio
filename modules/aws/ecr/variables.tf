variable "project_name" {
  description = "Project name (used as prefix for alarm names)"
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

variable "repository_names" {
  description = "List of ECR repository names to create"
  type        = list(string)
  default     = ["app"]
}

variable "image_tag_mutability" {
  description = "Mutability of image tags: MUTABLE or IMMUTABLE. IMMUTABLE prevents overwriting tags."
  type        = string
  default     = "IMMUTABLE"   # Immutable tags recommended for prod – prevent overwriting
  validation {
    condition     = contains(["MUTABLE", "IMMUTABLE"], var.image_tag_mutability)
    error_message = "image_tag_mutability must be MUTABLE or IMMUTABLE"
  }
}

variable "kms_key_arn" {
  description = "KMS key ARN for server-side encryption. Leave empty to use AES256 (AWS-managed)."
  type        = string
  default     = ""
}

variable "image_count_to_keep" {
  description = "Number of recent tagged images to retain per repository"
  type        = number
  default     = 30
}

variable "untagged_expiry_days" {
  description = "Days after which untagged images are expired"
  type        = number
  default     = 7
}

variable "allowed_pull_arns" {
  description = "List of IAM principal ARNs allowed to pull images (cross-account access). Null to skip policy."
  type        = list(string)
  default     = null
}

variable "replication_region" {
  description = "Secondary AWS region for ECR replication (prod only). Leave empty to skip."
  type        = string
  default     = ""
}

variable "create_alarms" {
  description = "Create CloudWatch alarms for ECR scan findings"
  type        = bool
  default     = true
}

variable "alarm_sns_arn" {
  description = "SNS topic ARN to send alarm notifications"
  type        = string
  default     = ""
}

variable "tags" {
  description = "Additional tags to apply to all resources"
  type        = map(string)
  default     = {}
}
