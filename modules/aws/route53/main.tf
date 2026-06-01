# AWS Route 53 DNS Module
# Production-grade DNS management:
#   • Public and/or private hosted zones
#   • A/AAAA records, CNAME, MX, TXT (SPF/DKIM/DMARC)
#   • Alias records to ALB, CloudFront, API Gateway
#   • Latency-based routing across regions
#   • Weighted routing for blue/green and canary deployments
#   • Failover routing with health checks
#   • Route 53 health checks (HTTP/S, TCP, calculated)
#   • Route 53 Resolver (inbound/outbound) for hybrid DNS
#   • CloudWatch alarms for health check failures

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
    module      = "route53"
    environment = var.environment
    managed_by  = "terraform"
  })
}

# ─────────────────────────────────────────────────────────────
# Hosted Zones
# ─────────────────────────────────────────────────────────────

resource "aws_route53_zone" "public" {
  count   = var.create_public_zone ? 1 : 0
  name    = var.domain_name
  comment = "${var.environment} public hosted zone"
  tags    = local.common_tags
}

resource "aws_route53_zone" "private" {
  count = var.create_private_zone ? 1 : 0
  name  = var.private_domain_name != "" ? var.private_domain_name : "${var.environment}.${var.domain_name}"
  comment = "${var.environment} private hosted zone"

  dynamic "vpc" {
    for_each = var.private_zone_vpc_ids
    content {
      vpc_id = vpc.value
    }
  }

  tags = local.common_tags
}

# ─────────────────────────────────────────────────────────────
# Convenience local: resolve zone IDs
# ─────────────────────────────────────────────────────────────

locals {
  public_zone_id  = var.create_public_zone  ? aws_route53_zone.public[0].zone_id  : var.existing_public_zone_id
  private_zone_id = var.create_private_zone ? aws_route53_zone.private[0].zone_id : var.existing_private_zone_id
}

# ─────────────────────────────────────────────────────────────
# Health Checks
# ─────────────────────────────────────────────────────────────

resource "aws_route53_health_check" "endpoint" {
  for_each = var.health_checks

  fqdn              = each.value.fqdn
  type              = each.value.type        # HTTP | HTTPS | TCP | HTTP_STR_MATCH | HTTPS_STR_MATCH
  port              = each.value.port
  resource_path     = lookup(each.value, "path", "/health")
  failure_threshold = lookup(each.value, "failure_threshold", 3)
  request_interval  = lookup(each.value, "request_interval", 30)
  regions           = lookup(each.value, "regions", ["us-east-1", "eu-west-1", "ap-southeast-1"])

  measure_latency             = true
  enable_sni                  = each.value.type == "HTTPS" || each.value.type == "HTTPS_STR_MATCH"
  cloudwatch_logs_region      = "us-east-1"

  tags = merge(local.common_tags, { Name = each.key })
}

# ─────────────────────────────────────────────────────────────
# A / AAAA alias records (to ALB, CloudFront, API GW, etc.)
# ─────────────────────────────────────────────────────────────

resource "aws_route53_record" "alias" {
  for_each = var.alias_records

  zone_id = each.value.private ? local.private_zone_id : local.public_zone_id
  name    = each.value.name
  type    = lookup(each.value, "record_type", "A")

  alias {
    name                   = each.value.alias_dns_name
    zone_id                = each.value.alias_hosted_zone_id
    evaluate_target_health = lookup(each.value, "evaluate_target_health", true)
  }
}

# ─────────────────────────────────────────────────────────────
# Simple records (CNAME, TXT, MX, NS)
# ─────────────────────────────────────────────────────────────

resource "aws_route53_record" "simple" {
  for_each = var.simple_records

  zone_id = each.value.private ? local.private_zone_id : local.public_zone_id
  name    = each.value.name
  type    = each.value.type
  ttl     = lookup(each.value, "ttl", 300)
  records = each.value.values
}

# ─────────────────────────────────────────────────────────────
# Weighted routing records (blue/green, canary)
# ─────────────────────────────────────────────────────────────

resource "aws_route53_record" "weighted" {
  for_each = var.weighted_records

  zone_id        = each.value.private ? local.private_zone_id : local.public_zone_id
  name           = each.value.name
  type           = each.value.type
  set_identifier = each.value.set_identifier
  ttl            = lookup(each.value, "ttl", 60)
  records        = each.value.values

  weighted_routing_policy {
    weight = each.value.weight
  }
}

# ─────────────────────────────────────────────────────────────
# Latency-based routing (multi-region active-active)
# ─────────────────────────────────────────────────────────────

resource "aws_route53_record" "latency" {
  for_each = var.latency_records

  zone_id        = each.value.private ? local.private_zone_id : local.public_zone_id
  name           = each.value.name
  type           = each.value.type
  set_identifier = each.value.set_identifier
  ttl            = lookup(each.value, "ttl", 60)
  records        = each.value.values

  latency_routing_policy {
    region = each.value.region
  }

  health_check_id = lookup(each.value, "health_check_key", null) != null ? aws_route53_health_check.endpoint[each.value.health_check_key].id : null
}

# ─────────────────────────────────────────────────────────────
# Failover routing (active/passive DR)
# ─────────────────────────────────────────────────────────────

resource "aws_route53_record" "failover" {
  for_each = var.failover_records

  zone_id        = each.value.private ? local.private_zone_id : local.public_zone_id
  name           = each.value.name
  type           = each.value.type
  set_identifier = each.value.set_identifier
  ttl            = lookup(each.value, "ttl", 60)
  records        = each.value.values

  failover_routing_policy {
    type = each.value.failover_type   # PRIMARY | SECONDARY
  }

  health_check_id = lookup(each.value, "health_check_key", null) != null ? aws_route53_health_check.endpoint[each.value.health_check_key].id : null
}

# ─────────────────────────────────────────────────────────────
# DNSSEC (production zones)
# ─────────────────────────────────────────────────────────────

resource "aws_route53_key_signing_key" "main" {
  count                      = var.enable_dnssec && var.create_public_zone ? 1 : 0
  name                       = "${var.environment}-ksk"
  hosted_zone_id             = aws_route53_zone.public[0].zone_id
  key_management_service_arn = var.dnssec_kms_key_arn
}

resource "aws_route53_hosted_zone_dnssec" "main" {
  count          = var.enable_dnssec && var.create_public_zone ? 1 : 0
  hosted_zone_id = aws_route53_zone.public[0].zone_id
  depends_on     = [aws_route53_key_signing_key.main]
}

# ─────────────────────────────────────────────────────────────
# CloudWatch alarms for health check failures
# ─────────────────────────────────────────────────────────────

resource "aws_cloudwatch_metric_alarm" "health_check" {
  for_each = var.create_alarms ? var.health_checks : {}

  alarm_name          = "${var.environment}-r53-hc-${each.key}-failure"
  alarm_description   = "Route53 health check ${each.key} is failing"
  namespace           = "AWS/Route53"
  metric_name         = "HealthCheckStatus"
  statistic           = "Minimum"
  period              = 60
  evaluation_periods  = 3
  threshold           = 1
  comparison_operator = "LessThanThreshold"
  treat_missing_data  = "breaching"

  dimensions = {
    HealthCheckId = aws_route53_health_check.endpoint[each.key].id
  }

  alarm_actions = var.alarm_sns_arn != "" ? [var.alarm_sns_arn] : []

  tags = local.common_tags
}
