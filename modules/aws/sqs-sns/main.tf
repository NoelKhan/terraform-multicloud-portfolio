# AWS SQS + SNS Event-Driven Messaging Module
# Production-ready: fan-out topics, FIFO queues, DLQs, KMS encryption,
# server-side encryption, VPC endpoint, CloudWatch alarms, Lambda triggers

terraform {
  required_version = ">= 1.6.0"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

locals {
  name_prefix = "${var.project_name}-${var.environment}"

  common_tags = merge(var.tags, {
    module      = "sqs-sns"
    managed_by  = "terraform"
    environment = var.environment
  })
}

# ============================================================
# SNS Topics
# ============================================================
resource "aws_sns_topic" "topics" {
  for_each = var.topics

  name = each.value.fifo ? "${local.name_prefix}-${each.key}.fifo" : "${local.name_prefix}-${each.key}"

  # FIFO configuration
  fifo_topic                  = each.value.fifo
  content_based_deduplication = each.value.fifo ? each.value.content_based_dedup : null

  # Encryption
  kms_master_key_id = each.value.kms_key_id != null ? each.value.kms_key_id : var.default_kms_key_id

  # Message delivery policy (retry + backoff for HTTP/S endpoints)
  delivery_policy = jsonencode({
    http = {
      defaultHealthyRetryPolicy = {
        minDelayTarget     = 20
        maxDelayTarget     = 20
        numRetries         = 3
        numMaxDelayRetries = 0
        numNoDelayRetries  = 0
        numMinDelayRetries = 0
        backoffFunction    = "linear"
      }
      disableSubscriptionOverrides = false
    }
  })

  tags = merge(local.common_tags, { TopicName = each.key })
}

# SNS Topic Policy – restrict publishers to specific AWS accounts/services
resource "aws_sns_topic_policy" "topics" {
  for_each = var.topics

  arn = aws_sns_topic.topics[each.key].arn

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "AllowPublish"
        Effect = "Allow"
        Principal = {
          AWS = length(each.value.publisher_arns) > 0
            ? each.value.publisher_arns
            : ["arn:aws:iam::${data.aws_caller_identity.current.account_id}:root"]
        }
        Action   = "SNS:Publish"
        Resource = aws_sns_topic.topics[each.key].arn
      },
      {
        Sid    = "DenyNonTLS"
        Effect = "Deny"
        Principal = { AWS = "*" }
        Action    = "SNS:Publish"
        Resource  = aws_sns_topic.topics[each.key].arn
        Condition = { Bool = { "aws:SecureTransport" = "false" } }
      },
    ]
  })
}

# ============================================================
# SQS Queues (standard + FIFO)
# ============================================================

# Dead-Letter Queues first
resource "aws_sqs_queue" "dlqs" {
  for_each = var.queues

  name = each.value.fifo ? "${local.name_prefix}-${each.key}-dlq.fifo" : "${local.name_prefix}-${each.key}-dlq"

  fifo_queue                        = each.value.fifo
  content_based_deduplication       = each.value.fifo ? true : null
  message_retention_seconds         = 1209600  # 14 days max
  kms_master_key_id                 = var.default_kms_key_id
  kms_data_key_reuse_period_seconds = 300

  tags = merge(local.common_tags, { QueueType = "dlq", ForQueue = each.key })
}

# Main queues
resource "aws_sqs_queue" "queues" {
  for_each = var.queues

  name = each.value.fifo ? "${local.name_prefix}-${each.key}.fifo" : "${local.name_prefix}-${each.key}"

  # Queue type
  fifo_queue                  = each.value.fifo
  content_based_deduplication = each.value.fifo ? each.value.content_based_dedup : null

  # Message settings
  visibility_timeout_seconds = each.value.visibility_timeout_seconds  # should be 6× Lambda timeout
  message_retention_seconds  = each.value.message_retention_seconds
  max_message_size           = each.value.max_message_size
  delay_seconds              = each.value.delay_seconds
  receive_wait_time_seconds  = each.value.long_polling ? 20 : 0  # long polling saves cost

  # Dead-letter queue
  redrive_policy = jsonencode({
    deadLetterTargetArn = aws_sqs_queue.dlqs[each.key].arn
    maxReceiveCount     = each.value.max_receive_count
  })

  # Encryption
  kms_master_key_id                 = var.default_kms_key_id
  kms_data_key_reuse_period_seconds = 300

  tags = merge(local.common_tags, { QueueName = each.key })
}

# SQS Queue Policies – enforce TLS and restrict to specific principals
resource "aws_sqs_queue_policy" "queues" {
  for_each = var.queues

  queue_url = aws_sqs_queue.queues[each.key].id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = concat(
      [
        {
          Sid    = "DenyNonTLS"
          Effect = "Deny"
          Principal = { AWS = "*" }
          Action    = "SQS:*"
          Resource  = aws_sqs_queue.queues[each.key].arn
          Condition = { Bool = { "aws:SecureTransport" = "false" } }
        },
      ],
      length(each.value.consumer_arns) > 0 ? [
        {
          Sid    = "AllowConsumers"
          Effect = "Allow"
          Principal = { AWS = each.value.consumer_arns }
          Action   = ["SQS:ReceiveMessage", "SQS:DeleteMessage", "SQS:GetQueueAttributes", "SQS:ChangeMessageVisibility"]
          Resource = aws_sqs_queue.queues[each.key].arn
        }
      ] : [],
    )
  })
}

# ============================================================
# SNS → SQS Subscriptions (fan-out)
# ============================================================
resource "aws_sns_topic_subscription" "sqs" {
  for_each = {
    for sub in var.subscriptions : "${sub.topic_key}-${sub.queue_key}" => sub
    if sub.protocol == "sqs"
  }

  topic_arn = aws_sns_topic.topics[each.value.topic_key].arn
  protocol  = "sqs"
  endpoint  = aws_sqs_queue.queues[each.value.queue_key].arn

  # Filter policy – only deliver matching messages
  filter_policy        = each.value.filter_policy != null ? jsonencode(each.value.filter_policy) : null
  filter_policy_scope  = each.value.filter_policy != null ? "MessageAttributes" : null

  raw_message_delivery = each.value.raw_message_delivery
}

# Allow SNS to send messages to subscribed SQS queues
resource "aws_sqs_queue_policy" "sns_publish" {
  for_each = {
    for sub in var.subscriptions : "${sub.topic_key}-${sub.queue_key}" => sub
    if sub.protocol == "sqs"
  }

  queue_url = aws_sqs_queue.queues[each.value.queue_key].id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "AllowSNSPublish-${each.value.topic_key}"
        Effect = "Allow"
        Principal = { Service = "sns.amazonaws.com" }
        Action    = "SQS:SendMessage"
        Resource  = aws_sqs_queue.queues[each.value.queue_key].arn
        Condition = { ArnEquals = { "aws:SourceArn" = aws_sns_topic.topics[each.value.topic_key].arn } }
      },
      {
        Sid    = "DenyNonTLS"
        Effect = "Deny"
        Principal = { AWS = "*" }
        Action    = "SQS:*"
        Resource  = aws_sqs_queue.queues[each.value.queue_key].arn
        Condition = { Bool = { "aws:SecureTransport" = "false" } }
      },
    ]
  })
}

# ============================================================
# CloudWatch Alarms
# ============================================================
resource "aws_cloudwatch_metric_alarm" "dlq_depth" {
  for_each = var.create_alarms ? var.queues : {}

  alarm_name          = "${local.name_prefix}-${each.key}-dlq-messages"
  alarm_description   = "Messages arrived in DLQ for ${each.key} – investigate consumer errors"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 1
  metric_name         = "ApproximateNumberOfMessagesVisible"
  namespace           = "AWS/SQS"
  period              = 60
  statistic           = "Sum"
  threshold           = 0

  dimensions = { QueueName = aws_sqs_queue.dlqs[each.key].name }

  alarm_actions = var.alarm_sns_arn != null ? [var.alarm_sns_arn] : []
  ok_actions    = var.alarm_sns_arn != null ? [var.alarm_sns_arn] : []

  tags = local.common_tags
}

resource "aws_cloudwatch_metric_alarm" "queue_depth" {
  for_each = var.create_alarms ? var.queues : {}

  alarm_name          = "${local.name_prefix}-${each.key}-queue-depth"
  alarm_description   = "Queue depth high for ${each.key} – consumers may be lagging"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 3
  metric_name         = "ApproximateNumberOfMessagesVisible"
  namespace           = "AWS/SQS"
  period              = 300
  statistic           = "Average"
  threshold           = each.value.depth_alarm_threshold

  dimensions = { QueueName = aws_sqs_queue.queues[each.key].name }

  alarm_actions = var.alarm_sns_arn != null ? [var.alarm_sns_arn] : []

  tags = local.common_tags
}

resource "aws_cloudwatch_metric_alarm" "message_age" {
  for_each = var.create_alarms ? var.queues : {}

  alarm_name          = "${local.name_prefix}-${each.key}-message-age"
  alarm_description   = "Oldest message age too high for ${each.key} – consumers stuck"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 2
  metric_name         = "ApproximateAgeOfOldestMessage"
  namespace           = "AWS/SQS"
  period              = 300
  statistic           = "Maximum"
  threshold           = each.value.age_alarm_threshold_seconds

  dimensions = { QueueName = aws_sqs_queue.queues[each.key].name }

  alarm_actions = var.alarm_sns_arn != null ? [var.alarm_sns_arn] : []

  tags = local.common_tags
}

# ============================================================
# Data
# ============================================================
data "aws_caller_identity" "current" {}
