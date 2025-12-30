# AWS RDS Module
# Production-ready RDS with Multi-AZ, encryption, and automated backups

terraform {
  required_version = ">= 1.6.0"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.5"
    }
  }
}

# ============================================================================
# Data Sources
# ============================================================================

data "aws_caller_identity" "current" {}
data "aws_region" "current" {}

# ============================================================================
# Local Variables
# ============================================================================

locals {
  name = "${var.name}-rds"

  common_tags = merge(var.tags, {
    Module      = "rds"
    ManagedBy   = "terraform"
    Environment = var.environment
  })

  # Engine-specific defaults
  engine_configs = {
    postgres = {
      port                   = 5432
      family                 = "postgres${split(".", var.engine_version)[0]}"
      parameter_group_family = "postgres${split(".", var.engine_version)[0]}"
    }
    mysql = {
      port                   = 3306
      family                 = "mysql${var.engine_version}"
      parameter_group_family = "mysql${var.engine_version}"
    }
    mariadb = {
      port                   = 3306
      family                 = "mariadb${var.engine_version}"
      parameter_group_family = "mariadb${var.engine_version}"
    }
  }

  engine_config = local.engine_configs[var.engine]
  port          = var.port != 0 ? var.port : local.engine_config.port
}

# ============================================================================
# Random Password for Master User
# ============================================================================

resource "random_password" "master" {
  count = var.master_password == "" ? 1 : 0

  length           = 32
  special          = true
  override_special = "!#$%&*()-_=+[]{}<>:?"
}

# ============================================================================
# KMS Key for Encryption
# ============================================================================

resource "aws_kms_key" "rds" {
  count = var.storage_encrypted && var.kms_key_id == "" ? 1 : 0

  description             = "KMS key for RDS encryption - ${local.name}"
  deletion_window_in_days = 7
  enable_key_rotation     = true

  tags = merge(local.common_tags, {
    Name = "${local.name}-kms-key"
  })
}

resource "aws_kms_alias" "rds" {
  count = var.storage_encrypted && var.kms_key_id == "" ? 1 : 0

  name          = "alias/${local.name}"
  target_key_id = aws_kms_key.rds[0].key_id
}

# ============================================================================
# Secrets Manager for Credentials
# ============================================================================

resource "aws_secretsmanager_secret" "rds" {
  count = var.store_credentials_in_secrets_manager ? 1 : 0

  name                    = "${local.name}-credentials"
  description             = "RDS credentials for ${local.name}"
  recovery_window_in_days = var.environment == "prod" ? 30 : 0

  tags = local.common_tags
}

resource "aws_secretsmanager_secret_version" "rds" {
  count = var.store_credentials_in_secrets_manager ? 1 : 0

  secret_id = aws_secretsmanager_secret.rds[0].id
  secret_string = jsonencode({
    username = var.master_username
    password = var.master_password != "" ? var.master_password : random_password.master[0].result
    host     = aws_db_instance.main.address
    port     = local.port
    database = var.database_name
    engine   = var.engine
  })
}

# ============================================================================
# DB Subnet Group
# ============================================================================

resource "aws_db_subnet_group" "main" {
  name        = "${local.name}-subnet-group"
  description = "Subnet group for ${local.name}"
  subnet_ids  = var.subnet_ids

  tags = merge(local.common_tags, {
    Name = "${local.name}-subnet-group"
  })
}

# ============================================================================
# Security Group
# ============================================================================

resource "aws_security_group" "rds" {
  name        = "${local.name}-sg"
  description = "Security group for ${local.name}"
  vpc_id      = var.vpc_id

  tags = merge(local.common_tags, {
    Name = "${local.name}-sg"
  })
}

resource "aws_security_group_rule" "ingress" {
  type              = "ingress"
  from_port         = local.port
  to_port           = local.port
  protocol          = "tcp"
  cidr_blocks       = var.allowed_cidr_blocks
  security_group_id = aws_security_group.rds.id
  description       = "Allow database access from specified CIDRs"
}

resource "aws_security_group_rule" "ingress_security_groups" {
  for_each = toset(var.allowed_security_group_ids)

  type                     = "ingress"
  from_port                = local.port
  to_port                  = local.port
  protocol                 = "tcp"
  source_security_group_id = each.value
  security_group_id        = aws_security_group.rds.id
  description              = "Allow database access from security group ${each.value}"
}

resource "aws_security_group_rule" "egress" {
  type              = "egress"
  from_port         = 0
  to_port           = 0
  protocol          = "-1"
  cidr_blocks       = ["0.0.0.0/0"]
  security_group_id = aws_security_group.rds.id
  description       = "Allow all outbound traffic"
}

# ============================================================================
# Parameter Group
# ============================================================================

resource "aws_db_parameter_group" "main" {
  name        = "${local.name}-params"
  family      = local.engine_config.family
  description = "Parameter group for ${local.name}"

  dynamic "parameter" {
    for_each = var.parameters

    content {
      name         = parameter.value.name
      value        = parameter.value.value
      apply_method = lookup(parameter.value, "apply_method", "immediate")
    }
  }

  tags = local.common_tags

  lifecycle {
    create_before_destroy = true
  }
}

# ============================================================================
# Option Group (for MySQL/MariaDB)
# ============================================================================

resource "aws_db_option_group" "main" {
  count = var.engine != "postgres" && length(var.options) > 0 ? 1 : 0

  name                     = "${local.name}-options"
  engine_name              = var.engine
  major_engine_version     = split(".", var.engine_version)[0]
  option_group_description = "Option group for ${local.name}"

  dynamic "option" {
    for_each = var.options

    content {
      option_name = option.value.name

      dynamic "option_settings" {
        for_each = lookup(option.value, "settings", [])

        content {
          name  = option_settings.value.name
          value = option_settings.value.value
        }
      }
    }
  }

  tags = local.common_tags

  lifecycle {
    create_before_destroy = true
  }
}

# ============================================================================
# RDS Instance
# ============================================================================

resource "aws_db_instance" "main" {
  identifier = local.name

  # Engine
  engine         = var.engine
  engine_version = var.engine_version
  port           = local.port

  # Instance
  instance_class        = var.instance_class
  db_name               = var.database_name
  username              = var.master_username
  password              = var.master_password != "" ? var.master_password : random_password.master[0].result
  parameter_group_name  = aws_db_parameter_group.main.name
  option_group_name     = var.engine != "postgres" && length(var.options) > 0 ? aws_db_option_group.main[0].name : null

  # Storage
  allocated_storage     = var.allocated_storage
  max_allocated_storage = var.max_allocated_storage
  storage_type          = var.storage_type
  iops                  = var.storage_type == "io1" ? var.iops : null
  storage_encrypted     = var.storage_encrypted
  kms_key_id            = var.storage_encrypted ? (var.kms_key_id != "" ? var.kms_key_id : aws_kms_key.rds[0].arn) : null

  # Network
  db_subnet_group_name   = aws_db_subnet_group.main.name
  vpc_security_group_ids = [aws_security_group.rds.id]
  publicly_accessible    = var.publicly_accessible
  multi_az               = var.multi_az

  # Backup
  backup_retention_period   = var.backup_retention_period
  backup_window             = var.backup_window
  copy_tags_to_snapshot     = true
  delete_automated_backups  = var.environment != "prod"
  final_snapshot_identifier = var.skip_final_snapshot ? null : "${local.name}-final-snapshot"
  skip_final_snapshot       = var.skip_final_snapshot

  # Maintenance
  maintenance_window         = var.maintenance_window
  auto_minor_version_upgrade = var.auto_minor_version_upgrade
  allow_major_version_upgrade = var.allow_major_version_upgrade

  # Monitoring
  performance_insights_enabled          = var.performance_insights_enabled
  performance_insights_retention_period = var.performance_insights_enabled ? var.performance_insights_retention : null
  performance_insights_kms_key_id       = var.performance_insights_enabled && var.storage_encrypted ? (var.kms_key_id != "" ? var.kms_key_id : aws_kms_key.rds[0].arn) : null
  monitoring_interval                   = var.enhanced_monitoring_interval
  monitoring_role_arn                   = var.enhanced_monitoring_interval > 0 ? aws_iam_role.monitoring[0].arn : null
  enabled_cloudwatch_logs_exports       = var.enabled_cloudwatch_logs_exports

  # Security
  iam_database_authentication_enabled = var.iam_database_authentication_enabled
  deletion_protection                 = var.deletion_protection

  tags = merge(local.common_tags, {
    Name = local.name
  })

  depends_on = [aws_db_parameter_group.main]
}

# ============================================================================
# Enhanced Monitoring IAM Role
# ============================================================================

data "aws_iam_policy_document" "monitoring_assume" {
  count = var.enhanced_monitoring_interval > 0 ? 1 : 0

  statement {
    effect = "Allow"
    principals {
      type        = "Service"
      identifiers = ["monitoring.rds.amazonaws.com"]
    }
    actions = ["sts:AssumeRole"]
  }
}

resource "aws_iam_role" "monitoring" {
  count = var.enhanced_monitoring_interval > 0 ? 1 : 0

  name               = "${local.name}-monitoring-role"
  assume_role_policy = data.aws_iam_policy_document.monitoring_assume[0].json

  tags = local.common_tags
}

resource "aws_iam_role_policy_attachment" "monitoring" {
  count = var.enhanced_monitoring_interval > 0 ? 1 : 0

  role       = aws_iam_role.monitoring[0].name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonRDSEnhancedMonitoringRole"
}

# ============================================================================
# Read Replica (optional)
# ============================================================================

resource "aws_db_instance" "replica" {
  count = var.create_read_replica ? 1 : 0

  identifier          = "${local.name}-replica"
  replicate_source_db = aws_db_instance.main.identifier

  instance_class    = var.replica_instance_class != "" ? var.replica_instance_class : var.instance_class
  publicly_accessible = false
  multi_az           = false

  # Storage
  storage_encrypted = var.storage_encrypted
  kms_key_id        = var.storage_encrypted ? (var.kms_key_id != "" ? var.kms_key_id : aws_kms_key.rds[0].arn) : null

  # Monitoring
  performance_insights_enabled          = var.performance_insights_enabled
  performance_insights_retention_period = var.performance_insights_enabled ? var.performance_insights_retention : null
  monitoring_interval                   = var.enhanced_monitoring_interval
  monitoring_role_arn                   = var.enhanced_monitoring_interval > 0 ? aws_iam_role.monitoring[0].arn : null

  # Maintenance
  auto_minor_version_upgrade = var.auto_minor_version_upgrade

  skip_final_snapshot = true

  tags = merge(local.common_tags, {
    Name = "${local.name}-replica"
    Type = "read-replica"
  })
}

# ============================================================================
# CloudWatch Alarms
# ============================================================================

resource "aws_cloudwatch_metric_alarm" "cpu" {
  count = var.create_cloudwatch_alarms ? 1 : 0

  alarm_name          = "${local.name}-cpu-utilization"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 2
  metric_name         = "CPUUtilization"
  namespace           = "AWS/RDS"
  period              = 300
  statistic           = "Average"
  threshold           = var.cpu_alarm_threshold
  alarm_description   = "RDS CPU utilization is high"

  dimensions = {
    DBInstanceIdentifier = aws_db_instance.main.identifier
  }

  alarm_actions = var.alarm_actions
  ok_actions    = var.ok_actions

  tags = local.common_tags
}

resource "aws_cloudwatch_metric_alarm" "storage" {
  count = var.create_cloudwatch_alarms ? 1 : 0

  alarm_name          = "${local.name}-free-storage"
  comparison_operator = "LessThanThreshold"
  evaluation_periods  = 2
  metric_name         = "FreeStorageSpace"
  namespace           = "AWS/RDS"
  period              = 300
  statistic           = "Average"
  threshold           = var.storage_alarm_threshold * 1024 * 1024 * 1024 # Convert GB to bytes
  alarm_description   = "RDS free storage space is low"

  dimensions = {
    DBInstanceIdentifier = aws_db_instance.main.identifier
  }

  alarm_actions = var.alarm_actions
  ok_actions    = var.ok_actions

  tags = local.common_tags
}

resource "aws_cloudwatch_metric_alarm" "connections" {
  count = var.create_cloudwatch_alarms ? 1 : 0

  alarm_name          = "${local.name}-connections"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 2
  metric_name         = "DatabaseConnections"
  namespace           = "AWS/RDS"
  period              = 300
  statistic           = "Average"
  threshold           = var.connections_alarm_threshold
  alarm_description   = "RDS database connections are high"

  dimensions = {
    DBInstanceIdentifier = aws_db_instance.main.identifier
  }

  alarm_actions = var.alarm_actions
  ok_actions    = var.ok_actions

  tags = local.common_tags
}
