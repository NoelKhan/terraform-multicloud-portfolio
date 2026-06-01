variable "project_name" { type = string }
variable "environment"  { type = string }

variable "default_kms_key_id" {
  description = "Default KMS key for SQS/SNS encryption (uses AWS-managed key if null)"
  type        = string
  default     = null
}

# Topics
variable "topics" {
  type = map(object({
    fifo                  = bool
    content_based_dedup   = optional(bool, false)
    kms_key_id            = optional(string)
    publisher_arns        = optional(list(string), [])
  }))
  default = {}
}

# Queues
variable "queues" {
  type = map(object({
    fifo                       = bool
    content_based_dedup        = optional(bool, false)
    visibility_timeout_seconds = optional(number, 30)
    message_retention_seconds  = optional(number, 345600)  # 4 days
    max_message_size           = optional(number, 262144)  # 256 KB
    delay_seconds              = optional(number, 0)
    long_polling               = optional(bool, true)
    max_receive_count          = optional(number, 3)
    consumer_arns              = optional(list(string), [])
    depth_alarm_threshold      = optional(number, 1000)
    age_alarm_threshold_seconds = optional(number, 3600)  # 1 hour
  }))
  default = {}
}

# Subscriptions (SNS → SQS fan-out)
variable "subscriptions" {
  type = list(object({
    topic_key            = string
    queue_key            = string
    protocol             = optional(string, "sqs")
    filter_policy        = optional(map(list(string)))
    raw_message_delivery = optional(bool, false)
  }))
  default = []
}

variable "create_alarms" { type = bool;   default = true }
variable "alarm_sns_arn" { type = string; default = null }

variable "tags" { type = map(string); default = {} }
