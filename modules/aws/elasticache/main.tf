# AWS ElastiCache Module
# Production-ready Redis/Memcached cluster with Multi-AZ, encryption, and failover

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
  name = "${var.project_name}-${var.name}-${var.environment}"

  common_tags = merge(var.tags, {
    Module      = "elasticache"
    ManagedBy   = "terraform"
    Environment = var.environment
  })
}

# ============================================================================
# Subnet Group
# ============================================================================

resource "aws_elasticache_subnet_group" "this" {
  name       = "${local.name}-subnet-group"
  subnet_ids = var.subnet_ids
  tags       = local.common_tags
}

# ============================================================================
# Security Group
# ============================================================================

resource "aws_security_group" "elasticache" {
  name        = "${local.name}-sg"
  description = "ElastiCache security group for ${local.name}"
  vpc_id      = var.vpc_id

  ingress {
    from_port       = var.engine == "redis" ? 6379 : 11211
    to_port         = var.engine == "redis" ? 6379 : 11211
    protocol        = "tcp"
    security_groups = var.allowed_security_group_ids
    description     = "Allow ${var.engine} from application security groups"
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
    description = "Allow all outbound"
  }

  tags = merge(local.common_tags, { Name = "${local.name}-sg" })
}

# ============================================================================
# Parameter Group  (tune for production workloads)
# ============================================================================

resource "aws_elasticache_parameter_group" "this" {
  name   = "${local.name}-params"
  family = var.parameter_group_family

  dynamic "parameter" {
    for_each = var.engine == "redis" ? {
      # Redis production tuning
      maxmemory-policy          = var.maxmemory_policy       # eviction policy
      lazyfree-lazy-eviction    = "yes"                      # async eviction
      lazyfree-lazy-expire      = "yes"                      # async key expiry
      lazyfree-lazy-server-del  = "yes"                      # async deletes
      activerehashing           = "yes"                      # incremental rehash
      no-appendfsync-on-rewrite = "yes"                      # safer rewrites
    } : {}
    content {
      name  = parameter.key
      value = parameter.value
    }
  }

  tags = local.common_tags

  lifecycle {
    create_before_destroy = true
  }
}

# ============================================================================
# Redis Replication Group (Multi-AZ, cluster mode optional)
# ============================================================================

resource "aws_elasticache_replication_group" "redis" {
  count = var.engine == "redis" ? 1 : 0

  replication_group_id = local.name
  description          = "Redis cluster for ${local.name}"

  engine               = "redis"
  engine_version       = var.engine_version
  node_type            = var.node_type
  port                 = 6379
  parameter_group_name = aws_elasticache_parameter_group.this.name
  subnet_group_name    = aws_elasticache_subnet_group.this.name
  security_group_ids   = [aws_security_group.elasticache.id]

  # High availability
  num_cache_clusters         = var.num_cache_nodes
  automatic_failover_enabled = var.num_cache_nodes > 1 ? true : false
  multi_az_enabled           = var.num_cache_nodes > 1 ? var.multi_az : false

  # Cluster mode (sharding) — set num_node_groups > 1 for horizontal scaling
  num_node_groups         = var.cluster_mode_enabled ? var.num_node_groups : null
  replicas_per_node_group = var.cluster_mode_enabled ? var.replicas_per_node_group : null

  # Security – encryption mandatory in production
  at_rest_encryption_enabled = true
  transit_encryption_enabled = true
  auth_token                 = var.auth_token # must be set when transit_encryption_enabled = true
  kms_key_id                 = var.kms_key_arn

  # Maintenance and backups
  maintenance_window       = var.maintenance_window
  snapshot_window          = var.snapshot_window
  snapshot_retention_limit = var.snapshot_retention_days
  final_snapshot_identifier = var.environment == "prod" ? "${local.name}-final" : null

  # Auto minor version upgrades
  auto_minor_version_upgrade = true
  apply_immediately          = var.environment != "prod"

  log_delivery_configuration {
    destination      = aws_cloudwatch_log_group.redis_slow[0].name
    destination_type = "cloudwatch-logs"
    log_format       = "json"
    log_type         = "slow-log"
  }

  log_delivery_configuration {
    destination      = aws_cloudwatch_log_group.redis_engine[0].name
    destination_type = "cloudwatch-logs"
    log_format       = "json"
    log_type         = "engine-log"
  }

  tags = local.common_tags
}

# ============================================================================
# Memcached Cluster
# ============================================================================

resource "aws_elasticache_cluster" "memcached" {
  count = var.engine == "memcached" ? 1 : 0

  cluster_id           = local.name
  engine               = "memcached"
  engine_version       = var.engine_version
  node_type            = var.node_type
  num_cache_nodes      = var.num_cache_nodes
  port                 = 11211
  parameter_group_name = aws_elasticache_parameter_group.this.name
  subnet_group_name    = aws_elasticache_subnet_group.this.name
  security_group_ids   = [aws_security_group.elasticache.id]
  az_mode              = var.num_cache_nodes > 1 ? "cross-az" : "single-az"
  maintenance_window   = var.maintenance_window
  apply_immediately    = var.environment != "prod"

  tags = local.common_tags
}

# ============================================================================
# CloudWatch Log Groups for Redis
# ============================================================================

resource "aws_cloudwatch_log_group" "redis_slow" {
  count             = var.engine == "redis" ? 1 : 0
  name              = "/aws/elasticache/${local.name}/slow-log"
  retention_in_days = 14
  tags              = local.common_tags
}

resource "aws_cloudwatch_log_group" "redis_engine" {
  count             = var.engine == "redis" ? 1 : 0
  name              = "/aws/elasticache/${local.name}/engine-log"
  retention_in_days = 14
  tags              = local.common_tags
}

# ============================================================================
# CloudWatch Alarms
# ============================================================================

resource "aws_cloudwatch_metric_alarm" "cpu_utilization" {
  count = var.create_alarms ? 1 : 0

  alarm_name          = "${local.name}-cpu-high"
  alarm_description   = "ElastiCache CPU utilization > ${var.alarm_cpu_threshold}%"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 3
  metric_name         = "CPUUtilization"
  namespace           = "AWS/ElastiCache"
  period              = 300
  statistic           = "Average"
  threshold           = var.alarm_cpu_threshold
  treat_missing_data  = "notBreaching"

  dimensions = { ReplicationGroupId = var.engine == "redis" ? aws_elasticache_replication_group.redis[0].id : "" }

  alarm_actions = var.alarm_sns_arn != null ? [var.alarm_sns_arn] : []
  tags          = local.common_tags
}

resource "aws_cloudwatch_metric_alarm" "memory_utilization" {
  count = var.create_alarms && var.engine == "redis" ? 1 : 0

  alarm_name          = "${local.name}-memory-high"
  alarm_description   = "ElastiCache memory database memory usage > ${var.alarm_memory_threshold}%"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 2
  metric_name         = "DatabaseMemoryUsagePercentage"
  namespace           = "AWS/ElastiCache"
  period              = 300
  statistic           = "Average"
  threshold           = var.alarm_memory_threshold
  treat_missing_data  = "notBreaching"

  dimensions = { ReplicationGroupId = aws_elasticache_replication_group.redis[0].id }

  alarm_actions = var.alarm_sns_arn != null ? [var.alarm_sns_arn] : []
  tags          = local.common_tags
}

resource "aws_cloudwatch_metric_alarm" "evictions" {
  count = var.create_alarms && var.engine == "redis" ? 1 : 0

  alarm_name          = "${local.name}-evictions"
  alarm_description   = "Redis key evictions detected – cache may be undersized"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 1
  metric_name         = "Evictions"
  namespace           = "AWS/ElastiCache"
  period              = 300
  statistic           = "Sum"
  threshold           = var.alarm_evictions_threshold
  treat_missing_data  = "notBreaching"

  dimensions = { ReplicationGroupId = aws_elasticache_replication_group.redis[0].id }

  alarm_actions = var.alarm_sns_arn != null ? [var.alarm_sns_arn] : []
  tags          = local.common_tags
}
