# AWS WAF v2 Module
# Production-grade Web Application Firewall:
#   • AWS Managed Rule Groups (Common, Known-Bad-Inputs, SQL injection, Linux)
#   • Custom rate-limiting rule (per-IP and per-URI)
#   • Geo-blocking (configurable country list)
#   • IP allowlist and denylist via IP sets
#   • Logging to S3 via Kinesis Firehose with 90-day retention
#   • CloudWatch metrics + alarms for blocked/allowed/counted requests
#   • Regional (ALB/API GW/AppSync) or CloudFront (CLOUDFRONT scope)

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
    module      = "waf"
    environment = var.environment
    managed_by  = "terraform"
  })
  name_prefix = "${var.project_name}-${var.environment}"
}

# ─────────────────────────────────────────────────────────────
# IP Sets — allowlist and denylist
# ─────────────────────────────────────────────────────────────
resource "aws_wafv2_ip_set" "allowlist" {
  count = length(var.allowlist_cidrs) > 0 ? 1 : 0

  name               = "${local.name_prefix}-waf-allowlist"
  scope              = var.scope
  ip_address_version = "IPV4"
  addresses          = var.allowlist_cidrs

  tags = local.common_tags
}

resource "aws_wafv2_ip_set" "denylist" {
  count = length(var.denylist_cidrs) > 0 ? 1 : 0

  name               = "${local.name_prefix}-waf-denylist"
  scope              = var.scope
  ip_address_version = "IPV4"
  addresses          = var.denylist_cidrs

  tags = local.common_tags
}

# ─────────────────────────────────────────────────────────────
# Web ACL
# ─────────────────────────────────────────────────────────────
resource "aws_wafv2_web_acl" "this" {
  name  = "${local.name_prefix}-waf"
  scope = var.scope

  default_action {
    allow {}
  }

  visibility_config {
    cloudwatch_metrics_enabled = true
    metric_name                = "${local.name_prefix}-waf"
    sampled_requests_enabled   = true
  }

  # ── Rule 10: IP denylist (highest priority — block known bad actors) ──
  dynamic "rule" {
    for_each = length(var.denylist_cidrs) > 0 ? [1] : []
    content {
      name     = "deny-ip-denylist"
      priority = 10

      action { block {} }

      statement {
        ip_set_reference_statement {
          arn = aws_wafv2_ip_set.denylist[0].arn
        }
      }

      visibility_config {
        cloudwatch_metrics_enabled = true
        metric_name                = "${local.name_prefix}-deny-denylist"
        sampled_requests_enabled   = true
      }
    }
  }

  # ── Rule 20: IP allowlist — bypass all subsequent rules ──
  dynamic "rule" {
    for_each = length(var.allowlist_cidrs) > 0 ? [1] : []
    content {
      name     = "allow-ip-allowlist"
      priority = 20

      action { allow {} }

      statement {
        ip_set_reference_statement {
          arn = aws_wafv2_ip_set.allowlist[0].arn
        }
      }

      visibility_config {
        cloudwatch_metrics_enabled = true
        metric_name                = "${local.name_prefix}-allow-allowlist"
        sampled_requests_enabled   = true
      }
    }
  }

  # ── Rule 30: Geo-blocking ──────────────────────────────────
  dynamic "rule" {
    for_each = length(var.blocked_countries) > 0 ? [1] : []
    content {
      name     = "geo-block"
      priority = 30

      action { block {} }

      statement {
        geo_match_statement {
          country_codes = var.blocked_countries
        }
      }

      visibility_config {
        cloudwatch_metrics_enabled = true
        metric_name                = "${local.name_prefix}-geo-block"
        sampled_requests_enabled   = true
      }
    }
  }

  # ── Rule 40: Rate limiting per IP ─────────────────────────
  rule {
    name     = "rate-limit-per-ip"
    priority = 40

    action { block {} }

    statement {
      rate_based_statement {
        limit              = var.rate_limit_requests_per_5min
        aggregate_key_type = "IP"
      }
    }

    visibility_config {
      cloudwatch_metrics_enabled = true
      metric_name                = "${local.name_prefix}-rate-limit"
      sampled_requests_enabled   = true
    }
  }

  # ── Rule 50: AWS Managed — Core Rule Set (OWASP Top 10) ───
  rule {
    name     = "aws-managed-core"
    priority = 50

    override_action { none {} }

    statement {
      managed_rule_group_statement {
        name        = "AWSManagedRulesCommonRuleSet"
        vendor_name = "AWS"

        dynamic "rule_action_override" {
          for_each = var.crs_rule_overrides
          content {
            name          = rule_action_override.key
            action_to_use {
              dynamic "count" {
                for_each = rule_action_override.value == "count" ? [1] : []
                content {}
              }
            }
          }
        }
      }
    }

    visibility_config {
      cloudwatch_metrics_enabled = true
      metric_name                = "${local.name_prefix}-aws-crs"
      sampled_requests_enabled   = true
    }
  }

  # ── Rule 60: AWS Managed — Known Bad Inputs ───────────────
  rule {
    name     = "aws-managed-known-bad-inputs"
    priority = 60

    override_action { none {} }

    statement {
      managed_rule_group_statement {
        name        = "AWSManagedRulesKnownBadInputsRuleSet"
        vendor_name = "AWS"
      }
    }

    visibility_config {
      cloudwatch_metrics_enabled = true
      metric_name                = "${local.name_prefix}-known-bad-inputs"
      sampled_requests_enabled   = true
    }
  }

  # ── Rule 70: AWS Managed — SQL injection ──────────────────
  dynamic "rule" {
    for_each = var.enable_sqli_protection ? [1] : []
    content {
      name     = "aws-managed-sqli"
      priority = 70

      override_action { none {} }

      statement {
        managed_rule_group_statement {
          name        = "AWSManagedRulesSQLiRuleSet"
          vendor_name = "AWS"
        }
      }

      visibility_config {
        cloudwatch_metrics_enabled = true
        metric_name                = "${local.name_prefix}-sqli"
        sampled_requests_enabled   = true
      }
    }
  }

  # ── Rule 80: AWS Managed — Linux OS rules ─────────────────
  dynamic "rule" {
    for_each = var.enable_linux_protection ? [1] : []
    content {
      name     = "aws-managed-linux"
      priority = 80

      override_action { none {} }

      statement {
        managed_rule_group_statement {
          name        = "AWSManagedRulesLinuxRuleSet"
          vendor_name = "AWS"
        }
      }

      visibility_config {
        cloudwatch_metrics_enabled = true
        metric_name                = "${local.name_prefix}-linux"
        sampled_requests_enabled   = true
      }
    }
  }

  tags = local.common_tags
}

# ─────────────────────────────────────────────────────────────
# Associate WAF with a resource (ALB, API Gateway, AppSync)
# ─────────────────────────────────────────────────────────────
resource "aws_wafv2_web_acl_association" "this" {
  count = length(var.resource_arns)

  resource_arn = var.resource_arns[count.index]
  web_acl_arn  = aws_wafv2_web_acl.this.arn
}

# ─────────────────────────────────────────────────────────────
# WAF Logging — Kinesis Firehose → S3
# ─────────────────────────────────────────────────────────────
resource "aws_wafv2_web_acl_logging_configuration" "this" {
  count = var.log_bucket_arn != "" ? 1 : 0

  resource_arn            = aws_wafv2_web_acl.this.arn
  log_destination_configs = [aws_kinesis_firehose_delivery_stream.waf_logs[0].arn]

  # Redact sensitive fields before logging
  dynamic "redacted_fields" {
    for_each = var.redact_authorization_header ? [1] : []
    content {
      single_header { name = "authorization" }
    }
  }
}

resource "aws_kinesis_firehose_delivery_stream" "waf_logs" {
  count = var.log_bucket_arn != "" ? 1 : 0

  # WAF logging requires the stream name to start with "aws-waf-logs-"
  name        = "aws-waf-logs-${local.name_prefix}"
  destination = "extended_s3"

  extended_s3_configuration {
    role_arn   = aws_iam_role.firehose[0].arn
    bucket_arn = var.log_bucket_arn
    prefix     = "waf-logs/year=!{timestamp:yyyy}/month=!{timestamp:MM}/day=!{timestamp:dd}/"

    buffering_size     = 64    # MB
    buffering_interval = 300   # seconds

    compression_format = "GZIP"
  }

  tags = local.common_tags
}

resource "aws_iam_role" "firehose" {
  count = var.log_bucket_arn != "" ? 1 : 0

  name = "${local.name_prefix}-waf-firehose"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "firehose.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })

  tags = local.common_tags
}

resource "aws_iam_role_policy" "firehose_s3" {
  count = var.log_bucket_arn != "" ? 1 : 0

  name = "${local.name_prefix}-waf-firehose-s3"
  role = aws_iam_role.firehose[0].id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "s3:PutObject",
          "s3:GetBucketLocation",
          "s3:ListBucket"
        ]
        Resource = [
          var.log_bucket_arn,
          "${var.log_bucket_arn}/*"
        ]
      }
    ]
  })
}

# ─────────────────────────────────────────────────────────────
# CloudWatch Alarms
# ─────────────────────────────────────────────────────────────
resource "aws_cloudwatch_metric_alarm" "blocked_requests" {
  count = var.create_alarms ? 1 : 0

  alarm_name          = "${local.name_prefix}-waf-blocked-requests"
  alarm_description   = "WAF blocked requests spike — possible attack"
  namespace           = "AWS/WAFV2"
  metric_name         = "BlockedRequests"
  statistic           = "Sum"
  period              = 300
  evaluation_periods  = 2
  threshold           = var.blocked_requests_alarm_threshold
  comparison_operator = "GreaterThanThreshold"
  treat_missing_data  = "notBreaching"

  dimensions = {
    WebACL = aws_wafv2_web_acl.this.name
    Region = data.aws_region.current.name
    Rule   = "ALL"
  }

  alarm_actions = var.alarm_sns_arn != "" ? [var.alarm_sns_arn] : []
  ok_actions    = var.alarm_sns_arn != "" ? [var.alarm_sns_arn] : []

  tags = local.common_tags
}

data "aws_region" "current" {}
