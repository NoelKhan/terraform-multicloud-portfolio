variable "project_name" {
  description = "Project name prefix for all resources"
  type        = string
}

variable "environment" {
  description = "Deployment environment (dev/staging/prod)"
  type        = string
}

variable "function_name" {
  description = "Short name for the Lambda function (will be prefixed with project-env)"
  type        = string
}

variable "description" {
  description = "Description of the Lambda function"
  type        = string
  default     = ""
}

# ── Runtime ───────────────────────────────────────────────────────────────────

variable "runtime" {
  description = "Lambda runtime identifier"
  type        = string
  default     = "python3.12"
}

variable "handler" {
  description = "Lambda handler (filename.function_name)"
  type        = string
  default     = "index.handler"
}

variable "architecture" {
  description = "CPU architecture: x86_64 or arm64 (arm64 is ~20% cheaper)"
  type        = string
  default     = "arm64"
  validation {
    condition     = contains(["x86_64", "arm64"], var.architecture)
    error_message = "architecture must be x86_64 or arm64."
  }
}

# ── Deployment Package ────────────────────────────────────────────────────────

variable "filename" {
  description = "Local path to a .zip deployment package (mutually exclusive with s3_*)"
  type        = string
  default     = null
}

variable "s3_bucket" {
  description = "S3 bucket containing the deployment package"
  type        = string
  default     = null
}

variable "s3_key" {
  description = "S3 key of the deployment package"
  type        = string
  default     = null
}

variable "s3_object_version" {
  description = "S3 object version of the deployment package"
  type        = string
  default     = null
}

variable "source_code_hash" {
  description = "Base64-encoded SHA256 hash of the deployment package (used with s3)"
  type        = string
  default     = null
}

# ── Resources ─────────────────────────────────────────────────────────────────

variable "memory_size" {
  description = "Lambda memory in MB (128–10240). Also determines vCPU proportion."
  type        = number
  default     = 256
}

variable "timeout" {
  description = "Lambda timeout in seconds (max 900)"
  type        = number
  default     = 30
}

variable "ephemeral_storage_size" {
  description = "Ephemeral /tmp storage in MB (512–10240)"
  type        = number
  default     = 512
}

# ── Concurrency ───────────────────────────────────────────────────────────────

variable "reserved_concurrency" {
  description = "Maximum concurrent executions (-1 = unreserved)"
  type        = number
  default     = -1
}

variable "provisioned_concurrency" {
  description = "Pre-initialised instances (reduces cold starts; incurs cost)"
  type        = number
  default     = 0
}

variable "create_alias" {
  description = "Create a 'live' alias for weighted traffic shifting and provisioned concurrency"
  type        = bool
  default     = false
}

variable "alias_function_version" {
  description = "Function version the 'live' alias points to"
  type        = string
  default     = "$LATEST"
}

# ── Networking ────────────────────────────────────────────────────────────────

variable "vpc_id" {
  description = "VPC ID for VPC-attached Lambda (required if subnet_ids is set)"
  type        = string
  default     = null
}

variable "subnet_ids" {
  description = "List of subnet IDs for VPC attachment (private subnets recommended)"
  type        = list(string)
  default     = []
}

# ── Security ──────────────────────────────────────────────────────────────────

variable "kms_key_arn" {
  description = "KMS CMK ARN for encrypting env vars, DLQ, and log group"
  type        = string
  default     = null
}

variable "additional_policy_json" {
  description = "JSON IAM policy to attach inline to the execution role"
  type        = string
  default     = null
}

# ── Dead Letter Queue ─────────────────────────────────────────────────────────

variable "create_dlq" {
  description = "Create an SQS dead-letter queue for failed invocations"
  type        = bool
  default     = true
}

# ── Observability ─────────────────────────────────────────────────────────────

variable "tracing_mode" {
  description = "X-Ray tracing mode: PassThrough or Active"
  type        = string
  default     = "Active"
}

variable "log_retention_days" {
  description = "CloudWatch log retention in days"
  type        = number
  default     = 30
}

variable "create_alarms" {
  description = "Create CloudWatch alarms for errors, throttles, and duration"
  type        = bool
  default     = true
}

variable "error_alarm_threshold" {
  description = "Number of errors per 5 min period to trigger the alarm"
  type        = number
  default     = 5
}

variable "alarm_sns_arn" {
  description = "SNS topic ARN for alarm notifications"
  type        = string
  default     = null
}

# ── EFS ───────────────────────────────────────────────────────────────────────

variable "efs_access_point_arn" {
  description = "EFS access point ARN for persistent shared storage"
  type        = string
  default     = null
}

variable "efs_mount_path" {
  description = "Mount path for EFS inside the Lambda (must start with /mnt/)"
  type        = string
  default     = "/mnt/efs"
}

# ── Environment Variables ─────────────────────────────────────────────────────

variable "environment_variables" {
  description = "Environment variables to pass to the Lambda function"
  type        = map(string)
  default     = {}
  sensitive   = false # individual sensitive values should come from Secrets Manager at runtime
}

# ── Tags ──────────────────────────────────────────────────────────────────────

variable "tags" {
  description = "Additional resource tags"
  type        = map(string)
  default     = {}
}
