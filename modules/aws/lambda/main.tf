# AWS Lambda Module
# Production-ready Lambda function with IAM, VPC integration, DLQ, and X-Ray tracing

terraform {
  required_version = ">= 1.6.0"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

# ============================================================================
# Local Variables
# ============================================================================

locals {
  function_name = "${var.project_name}-${var.function_name}-${var.environment}"

  common_tags = merge(var.tags, {
    Module      = "lambda"
    ManagedBy   = "terraform"
    Environment = var.environment
  })

  # VPC config only if subnet IDs are provided
  vpc_config_enabled = length(var.subnet_ids) > 0
}

# ============================================================================
# IAM – Execution Role
# ============================================================================

data "aws_iam_policy_document" "assume_role" {
  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["lambda.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "lambda" {
  name               = "${local.function_name}-role"
  assume_role_policy = data.aws_iam_policy_document.assume_role.json
  tags               = local.common_tags
}

# Basic Lambda execution permissions (CloudWatch Logs)
resource "aws_iam_role_policy_attachment" "basic_execution" {
  role       = aws_iam_role.lambda.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"
}

# VPC execution permissions (ENI management) – only when VPC-attached
resource "aws_iam_role_policy_attachment" "vpc_execution" {
  count      = local.vpc_config_enabled ? 1 : 0
  role       = aws_iam_role.lambda.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaVPCAccessExecutionRole"
}

# X-Ray tracing permissions
resource "aws_iam_role_policy_attachment" "xray" {
  count      = var.tracing_mode != "PassThrough" ? 1 : 0
  role       = aws_iam_role.lambda.name
  policy_arn = "arn:aws:iam::aws:policy/AWSXRayDaemonWriteAccess"
}

# Inline policy for additional permissions (e.g. DynamoDB, SQS, Secrets Manager)
resource "aws_iam_role_policy" "additional" {
  count  = var.additional_policy_json != null ? 1 : 0
  name   = "${local.function_name}-additional"
  role   = aws_iam_role.lambda.id
  policy = var.additional_policy_json
}

# ============================================================================
# Dead Letter Queue (SQS)
# ============================================================================

resource "aws_sqs_queue" "dlq" {
  count = var.create_dlq ? 1 : 0

  name                      = "${local.function_name}-dlq"
  message_retention_seconds = 1209600 # 14 days
  kms_master_key_id         = var.kms_key_arn

  tags = local.common_tags
}

resource "aws_iam_role_policy" "dlq_send" {
  count = var.create_dlq ? 1 : 0
  name  = "${local.function_name}-dlq-send"
  role  = aws_iam_role.lambda.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = ["sqs:SendMessage"]
      Resource = aws_sqs_queue.dlq[0].arn
    }]
  })
}

# ============================================================================
# CloudWatch Log Group (explicit so retention and KMS apply)
# ============================================================================

resource "aws_cloudwatch_log_group" "lambda" {
  name              = "/aws/lambda/${local.function_name}"
  retention_in_days = var.log_retention_days
  kms_key_id        = var.kms_key_arn
  tags              = local.common_tags
}

# ============================================================================
# Lambda Security Group (VPC mode)
# ============================================================================

resource "aws_security_group" "lambda" {
  count = local.vpc_config_enabled ? 1 : 0

  name        = "${local.function_name}-sg"
  description = "Security group for Lambda function ${local.function_name}"
  vpc_id      = var.vpc_id

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
    description = "Allow all outbound"
  }

  tags = merge(local.common_tags, { Name = "${local.function_name}-sg" })
}

# ============================================================================
# Lambda Function
# ============================================================================

resource "aws_lambda_function" "this" {
  function_name = local.function_name
  description   = var.description
  role          = aws_iam_role.lambda.arn

  # Deployment package
  filename          = var.filename
  s3_bucket         = var.s3_bucket
  s3_key            = var.s3_key
  s3_object_version = var.s3_object_version
  source_code_hash  = var.filename != null ? filebase64sha256(var.filename) : var.source_code_hash

  runtime       = var.runtime
  handler       = var.handler
  architectures = [var.architecture]

  memory_size                    = var.memory_size
  timeout                        = var.timeout
  reserved_concurrent_executions = var.reserved_concurrency

  # Environment variables (stored encrypted at rest by Lambda by default; KMS for CMK)
  dynamic "environment" {
    for_each = length(var.environment_variables) > 0 ? [1] : []
    content {
      variables = var.environment_variables
    }
  }

  # VPC configuration
  dynamic "vpc_config" {
    for_each = local.vpc_config_enabled ? [1] : []
    content {
      subnet_ids         = var.subnet_ids
      security_group_ids = [aws_security_group.lambda[0].id]
    }
  }

  # Dead Letter Queue
  dynamic "dead_letter_config" {
    for_each = var.create_dlq ? [1] : []
    content {
      target_arn = aws_sqs_queue.dlq[0].arn
    }
  }

  # X-Ray Tracing
  tracing_config {
    mode = var.tracing_mode
  }

  # Encryption at rest with CMK
  dynamic "ephemeral_storage" {
    for_each = var.ephemeral_storage_size > 512 ? [1] : []
    content {
      size = var.ephemeral_storage_size
    }
  }

  dynamic "file_system_config" {
    for_each = var.efs_access_point_arn != null ? [1] : []
    content {
      arn              = var.efs_access_point_arn
      local_mount_path = var.efs_mount_path
    }
  }

  # Ensure log group created before function so first invocation is captured
  depends_on = [
    aws_cloudwatch_log_group.lambda,
    aws_iam_role_policy_attachment.basic_execution,
  ]

  tags = local.common_tags
}

# ============================================================================
# Lambda Alias + Provisioned Concurrency
# ============================================================================

resource "aws_lambda_alias" "live" {
  count = var.create_alias ? 1 : 0

  name             = "live"
  description      = "Live traffic alias"
  function_name    = aws_lambda_function.this.function_name
  function_version = var.alias_function_version
}

resource "aws_lambda_provisioned_concurrency_config" "this" {
  count = var.provisioned_concurrency > 0 && var.create_alias ? 1 : 0

  function_name                  = aws_lambda_function.this.function_name
  qualifier                      = aws_lambda_alias.live[0].name
  provisioned_concurrent_executions = var.provisioned_concurrency
}

# ============================================================================
# CloudWatch Alarms
# ============================================================================

resource "aws_cloudwatch_metric_alarm" "errors" {
  count = var.create_alarms ? 1 : 0

  alarm_name          = "${local.function_name}-errors"
  alarm_description   = "Lambda function error rate too high"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 2
  metric_name         = "Errors"
  namespace           = "AWS/Lambda"
  period              = 300
  statistic           = "Sum"
  threshold           = var.error_alarm_threshold
  treat_missing_data  = "notBreaching"

  dimensions = {
    FunctionName = aws_lambda_function.this.function_name
  }

  alarm_actions = var.alarm_sns_arn != null ? [var.alarm_sns_arn] : []
  tags          = local.common_tags
}

resource "aws_cloudwatch_metric_alarm" "throttles" {
  count = var.create_alarms ? 1 : 0

  alarm_name          = "${local.function_name}-throttles"
  alarm_description   = "Lambda function throttling detected"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 1
  metric_name         = "Throttles"
  namespace           = "AWS/Lambda"
  period              = 60
  statistic           = "Sum"
  threshold           = 5
  treat_missing_data  = "notBreaching"

  dimensions = {
    FunctionName = aws_lambda_function.this.function_name
  }

  alarm_actions = var.alarm_sns_arn != null ? [var.alarm_sns_arn] : []
  tags          = local.common_tags
}

resource "aws_cloudwatch_metric_alarm" "duration_p99" {
  count = var.create_alarms ? 1 : 0

  alarm_name          = "${local.function_name}-duration-p99"
  alarm_description   = "Lambda p99 duration near timeout limit"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 3
  extended_statistic  = "p99"
  metric_name         = "Duration"
  namespace           = "AWS/Lambda"
  period              = 300
  threshold           = var.timeout * 800 # Alert at 80% of timeout in ms
  treat_missing_data  = "notBreaching"

  dimensions = {
    FunctionName = aws_lambda_function.this.function_name
  }

  alarm_actions = var.alarm_sns_arn != null ? [var.alarm_sns_arn] : []
  tags          = local.common_tags
}
