# AWS CloudFront Distribution Module
# Production-grade CDN with:
#   • S3 origin (Origin Access Control — OAC, not legacy OAI)
#   • Optional custom origin (ALB / API Gateway)
#   • WAFv2 WebACL integration
#   • Custom domain + ACM certificate (us-east-1 required for CloudFront)
#   • Price class selection (PriceClass_100 = US/EU only for cost control)
#   • Cache policies: default, API (no-cache), static assets (1yr)
#   • Custom error responses (SPA routing support — 404 → 200 index.html)
#   • Security headers via CloudFront Response Headers Policy
#   • Access logging to S3
#   • CloudWatch alarms: 5xx error rate, cache hit ratio, origin latency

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
    module      = "cloudfront"
    environment = var.environment
    managed_by  = "terraform"
  })
  name_prefix = "${var.project_name}-${var.environment}"
}

# ─────────────────────────────────────────────────────────────
# Origin Access Control (OAC) — modern replacement for OAI
# ─────────────────────────────────────────────────────────────
resource "aws_cloudfront_origin_access_control" "s3" {
  count = var.s3_bucket_id != "" ? 1 : 0

  name                              = "${local.name_prefix}-oac"
  description                       = "OAC for ${var.s3_bucket_id}"
  origin_access_control_origin_type = "s3"
  signing_behavior                  = "always"
  signing_protocol                  = "sigv4"
}

# ─────────────────────────────────────────────────────────────
# Response Headers Policy — HSTS, CSP, X-Frame-Options
# ─────────────────────────────────────────────────────────────
resource "aws_cloudfront_response_headers_policy" "security" {
  name    = "${local.name_prefix}-security-headers"
  comment = "Security response headers for ${local.name_prefix}"

  security_headers_config {
    strict_transport_security {
      access_control_max_age_sec = 31_536_000   # 1 year
      include_subdomains         = true
      preload                    = true
      override                   = true
    }

    content_type_options {
      override = true
    }

    frame_options {
      frame_option = "DENY"
      override     = true
    }

    referrer_policy {
      referrer_policy = "strict-origin-when-cross-origin"
      override        = true
    }

    xss_protection {
      mode_block = true
      protection = true
      override   = true
    }
  }

  dynamic "custom_headers_config" {
    for_each = length(var.custom_response_headers) > 0 ? [1] : []
    content {
      dynamic "items" {
        for_each = var.custom_response_headers
        content {
          header   = items.key
          value    = items.value
          override = true
        }
      }
    }
  }
}

# ─────────────────────────────────────────────────────────────
# Cache Policies
# ─────────────────────────────────────────────────────────────
# Static assets: cache 1 year (hashed filenames expected)
resource "aws_cloudfront_cache_policy" "static_assets" {
  name        = "${local.name_prefix}-static-assets"
  min_ttl     = 0
  default_ttl = 86_400       # 1 day
  max_ttl     = 31_536_000   # 1 year

  parameters_in_cache_key_and_forwarded_to_origin {
    cookies_config  { cookie_behavior  = "none" }
    headers_config  { header_behavior  = "none" }
    query_strings_config { query_string_behavior = "none" }
  }
}

# API / dynamic: no caching
resource "aws_cloudfront_cache_policy" "no_cache" {
  name        = "${local.name_prefix}-no-cache"
  min_ttl     = 0
  default_ttl = 0
  max_ttl     = 0

  parameters_in_cache_key_and_forwarded_to_origin {
    cookies_config       { cookie_behavior       = "all" }
    headers_config       { header_behavior       = "allViewer" }
    query_strings_config { query_string_behavior = "all" }
    enable_accept_encoding_gzip   = false
    enable_accept_encoding_brotli = false
  }
}

# ─────────────────────────────────────────────────────────────
# CloudFront Distribution
# ─────────────────────────────────────────────────────────────
resource "aws_cloudfront_distribution" "this" {
  enabled             = true
  is_ipv6_enabled     = true
  comment             = "${local.name_prefix} CDN"
  price_class         = var.price_class
  aliases             = var.domain_aliases
  web_acl_id          = var.waf_acl_arn != "" ? var.waf_acl_arn : null
  http_version        = "http2and3"
  default_root_object = var.default_root_object

  # ── S3 origin ─────────────────────────────────────────────
  dynamic "origin" {
    for_each = var.s3_bucket_id != "" ? [1] : []
    content {
      domain_name              = var.s3_bucket_regional_domain_name
      origin_id                = "s3-${var.s3_bucket_id}"
      origin_access_control_id = aws_cloudfront_origin_access_control.s3[0].id

      dynamic "origin_shield" {
        for_each = var.enable_origin_shield ? [1] : []
        content {
          enabled              = true
          origin_shield_region = var.origin_shield_region
        }
      }
    }
  }

  # ── Custom origin (ALB / API GW) ──────────────────────────
  dynamic "origin" {
    for_each = var.custom_origin_domain != "" ? [1] : []
    content {
      domain_name = var.custom_origin_domain
      origin_id   = "custom-${var.custom_origin_domain}"

      custom_origin_config {
        http_port              = 80
        https_port             = 443
        origin_protocol_policy = "https-only"
        origin_ssl_protocols   = ["TLSv1.2"]
      }

      dynamic "custom_header" {
        for_each = var.origin_custom_headers
        content {
          name  = custom_header.key
          value = custom_header.value
        }
      }
    }
  }

  # ── Default cache behaviour (S3 or custom origin) ─────────
  default_cache_behavior {
    target_origin_id = (
      var.s3_bucket_id != ""
      ? "s3-${var.s3_bucket_id}"
      : "custom-${var.custom_origin_domain}"
    )
    viewer_protocol_policy   = "redirect-to-https"
    allowed_methods          = ["GET", "HEAD", "OPTIONS"]
    cached_methods           = ["GET", "HEAD"]
    compress                 = true
    cache_policy_id          = aws_cloudfront_cache_policy.static_assets.id
    response_headers_policy_id = aws_cloudfront_response_headers_policy.security.id
  }

  # ── API path behaviour — no caching ───────────────────────
  dynamic "ordered_cache_behavior" {
    for_each = var.api_path_patterns
    content {
      path_pattern     = ordered_cache_behavior.value
      target_origin_id = (
        var.custom_origin_domain != ""
        ? "custom-${var.custom_origin_domain}"
        : "s3-${var.s3_bucket_id}"
      )
      viewer_protocol_policy = "https-only"
      allowed_methods        = ["DELETE", "GET", "HEAD", "OPTIONS", "PATCH", "POST", "PUT"]
      cached_methods         = ["GET", "HEAD"]
      compress               = true
      cache_policy_id        = aws_cloudfront_cache_policy.no_cache.id
    }
  }

  # ── TLS / ACM certificate ─────────────────────────────────
  dynamic "viewer_certificate" {
    for_each = var.acm_certificate_arn != "" ? [1] : []
    content {
      acm_certificate_arn      = var.acm_certificate_arn
      ssl_support_method       = "sni-only"
      minimum_protocol_version = "TLSv1.2_2021"
    }
  }

  dynamic "viewer_certificate" {
    for_each = var.acm_certificate_arn == "" ? [1] : []
    content {
      cloudfront_default_certificate = true
    }
  }

  # ── Geo restriction ───────────────────────────────────────
  restrictions {
    geo_restriction {
      restriction_type = length(var.geo_blocked_countries) > 0 ? "blacklist" : "none"
      locations        = var.geo_blocked_countries
    }
  }

  # ── Custom error responses (SPA 404 → 200 index.html) ─────
  dynamic "custom_error_response" {
    for_each = var.spa_routing ? [403, 404] : []
    content {
      error_code            = custom_error_response.value
      response_code         = 200
      response_page_path    = "/${var.default_root_object}"
      error_caching_min_ttl = 10
    }
  }

  # ── Access logging ────────────────────────────────────────
  dynamic "logging_config" {
    for_each = var.log_bucket_domain_name != "" ? [1] : []
    content {
      bucket          = var.log_bucket_domain_name
      prefix          = "cloudfront/${local.name_prefix}/"
      include_cookies = false
    }
  }

  tags = local.common_tags
}

# ─────────────────────────────────────────────────────────────
# S3 bucket policy — allow OAC access
# ─────────────────────────────────────────────────────────────
data "aws_iam_policy_document" "s3_oac" {
  count = var.s3_bucket_id != "" ? 1 : 0

  statement {
    sid       = "AllowCloudFrontOAC"
    effect    = "Allow"
    actions   = ["s3:GetObject"]
    resources = ["${var.s3_bucket_arn}/*"]

    principals {
      type        = "Service"
      identifiers = ["cloudfront.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "AWS:SourceArn"
      values   = [aws_cloudfront_distribution.this.arn]
    }
  }
}

resource "aws_s3_bucket_policy" "oac" {
  count  = var.s3_bucket_id != "" ? 1 : 0
  bucket = var.s3_bucket_id
  policy = data.aws_iam_policy_document.s3_oac[0].json
}

# ─────────────────────────────────────────────────────────────
# CloudWatch Alarms
# ─────────────────────────────────────────────────────────────
resource "aws_cloudwatch_metric_alarm" "error_rate_5xx" {
  count = var.create_alarms ? 1 : 0

  alarm_name          = "${local.name_prefix}-cf-5xx-error-rate"
  alarm_description   = "CloudFront 5xx error rate > ${var.error_rate_threshold_pct}%"
  namespace           = "AWS/CloudFront"
  metric_name         = "5xxErrorRate"
  statistic           = "Average"
  period              = 300
  evaluation_periods  = 3
  threshold           = var.error_rate_threshold_pct
  comparison_operator = "GreaterThanThreshold"
  treat_missing_data  = "notBreaching"

  dimensions = {
    DistributionId = aws_cloudfront_distribution.this.id
    Region         = "Global"
  }

  alarm_actions = var.alarm_sns_arn != "" ? [var.alarm_sns_arn] : []

  tags = local.common_tags
}

resource "aws_cloudwatch_metric_alarm" "cache_hit_rate" {
  count = var.create_alarms ? 1 : 0

  alarm_name          = "${local.name_prefix}-cf-cache-hit-low"
  alarm_description   = "CloudFront cache hit ratio dropped below ${var.cache_hit_alarm_threshold_pct}%"
  namespace           = "AWS/CloudFront"
  metric_name         = "CacheHitRate"
  statistic           = "Average"
  period              = 3600
  evaluation_periods  = 2
  threshold           = var.cache_hit_alarm_threshold_pct
  comparison_operator = "LessThanThreshold"
  treat_missing_data  = "notBreaching"

  dimensions = {
    DistributionId = aws_cloudfront_distribution.this.id
    Region         = "Global"
  }

  alarm_actions = var.alarm_sns_arn != "" ? [var.alarm_sns_arn] : []

  tags = local.common_tags
}
