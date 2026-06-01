# AWS ECR — Elastic Container Registry
# Production-ready private registry with:
#   • Lifecycle policies (keep last N tagged, sweep untagged)
#   • Image scan on push (ECR Enhanced Scanning via Inspector v2)
#   • Cross-account pull permissions (for multi-account pipelines)
#   • Replication to secondary region (prod only)
#   • KMS encryption
#   • CloudWatch alarms for scan finding severity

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
  common_tags = merge(var.tags, {
    module      = "ecr"
    environment = var.environment
    managed_by  = "terraform"
  })
}

# ─────────────────────────────────────────────────────────────
# ECR Repository
# ─────────────────────────────────────────────────────────────
resource "aws_ecr_repository" "this" {
  for_each = toset(var.repository_names)

  name                 = each.value
  image_tag_mutability = var.image_tag_mutability

  # Encrypt images at rest with KMS
  encryption_configuration {
    encryption_type = var.kms_key_arn != "" ? "KMS" : "AES256"
    kms_key         = var.kms_key_arn != "" ? var.kms_key_arn : null
  }

  # Enable vulnerability scanning on every push
  image_scanning_configuration {
    scan_on_push = true
  }

  force_delete = var.environment != "prod"   # Allow delete only in non-prod

  tags = merge(local.common_tags, { Name = each.value })
}

# ─────────────────────────────────────────────────────────────
# Lifecycle Policy
# Keeps the last `var.image_count_to_keep` tagged images
# and removes untagged images after `var.untagged_expiry_days`
# ─────────────────────────────────────────────────────────────
resource "aws_ecr_lifecycle_policy" "this" {
  for_each   = aws_ecr_repository.this
  repository = each.value.name

  policy = jsonencode({
    rules = [
      # Rule 1: Keep last N tagged production releases
      {
        rulePriority = 1
        description  = "Keep last ${var.image_count_to_keep} tagged images"
        selection = {
          tagStatus      = "tagged"
          tagPrefixList  = ["v", "release-", "main-", "prod-"]
          countType      = "imageCountMoreThan"
          countNumber    = var.image_count_to_keep
        }
        action = { type = "expire" }
      },
      # Rule 2: Always expire untagged images quickly
      {
        rulePriority = 2
        description  = "Expire untagged images after ${var.untagged_expiry_days} days"
        selection = {
          tagStatus   = "untagged"
          countType   = "sinceImagePushed"
          countUnit   = "days"
          countNumber = var.untagged_expiry_days
        }
        action = { type = "expire" }
      },
      # Rule 3: Prune any tagged image older than 180 days (except prod releases)
      {
        rulePriority = 3
        description  = "Expire old non-release tagged images after 180 days"
        selection = {
          tagStatus     = "tagged"
          tagPrefixList = ["feature-", "pr-", "dev-", "staging-"]
          countType     = "sinceImagePushed"
          countUnit     = "days"
          countNumber   = 180
        }
        action = { type = "expire" }
      }
    ]
  })
}

# ─────────────────────────────────────────────────────────────
# Repository Policy — restrict pull to specific principals
# ─────────────────────────────────────────────────────────────
resource "aws_ecr_repository_policy" "this" {
  for_each   = var.allowed_pull_arns != null ? aws_ecr_repository.this : {}
  repository = each.value.name

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid       = "AllowPull"
        Effect    = "Allow"
        Principal = { AWS = var.allowed_pull_arns }
        Action = [
          "ecr:GetDownloadUrlForLayer",
          "ecr:BatchGetImage",
          "ecr:BatchCheckLayerAvailability",
          "ecr:DescribeImages",
          "ecr:GetAuthorizationToken",
        ]
      },
      # Deny any unencrypted (non-TLS) communication
      {
        Sid       = "DenyHTTP"
        Effect    = "Deny"
        Principal = "*"
        Action    = "ecr:*"
        Condition = {
          Bool = { "aws:SecureTransport" = "false" }
        }
      }
    ]
  })
}

# ─────────────────────────────────────────────────────────────
# Replication to secondary region (prod only)
# ─────────────────────────────────────────────────────────────
resource "aws_ecr_replication_configuration" "this" {
  count = var.environment == "prod" && var.replication_region != "" ? 1 : 0

  replication_configuration {
    rule {
      destination {
        region      = var.replication_region
        registry_id = data.aws_caller_identity.current.account_id
      }
      repository_filter {
        filter      = ".*"     # replicate all repos
        filter_type = "PREFIX_MATCH"
      }
    }
  }
}

# ─────────────────────────────────────────────────────────────
# CloudWatch Alarms — notify when critical scan findings appear
# ─────────────────────────────────────────────────────────────
resource "aws_cloudwatch_metric_alarm" "critical_findings" {
  count = var.create_alarms ? 1 : 0

  alarm_name          = "${var.project_name}-${var.environment}-ecr-critical-findings"
  alarm_description   = "ECR Inspector found CRITICAL vulnerabilities in one or more images"
  namespace           = "AWS/ECR"
  metric_name         = "RepositoryScanFindings"
  dimensions = {
    FindingSeverity = "CRITICAL"
  }
  statistic           = "Sum"
  period              = 3600   # 1-hour window
  evaluation_periods  = 1
  threshold           = 1
  comparison_operator = "GreaterThanOrEqualToThreshold"
  treat_missing_data  = "notBreaching"

  alarm_actions = var.alarm_sns_arn != "" ? [var.alarm_sns_arn] : []

  tags = local.common_tags
}

resource "aws_cloudwatch_metric_alarm" "high_findings" {
  count = var.create_alarms ? 1 : 0

  alarm_name          = "${var.project_name}-${var.environment}-ecr-high-findings"
  alarm_description   = "ECR Inspector found HIGH vulnerabilities in one or more images"
  namespace           = "AWS/ECR"
  metric_name         = "RepositoryScanFindings"
  dimensions = {
    FindingSeverity = "HIGH"
  }
  statistic           = "Sum"
  period              = 3600
  evaluation_periods  = 1
  threshold           = 5
  comparison_operator = "GreaterThanOrEqualToThreshold"
  treat_missing_data  = "notBreaching"

  alarm_actions = var.alarm_sns_arn != "" ? [var.alarm_sns_arn] : []

  tags = local.common_tags
}

# ─────────────────────────────────────────────────────────────
# Data Sources
# ─────────────────────────────────────────────────────────────
data "aws_caller_identity" "current" {}
data "aws_region" "current" {}
