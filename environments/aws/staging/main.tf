# AWS Staging Environment
# Mirrors prod topology at ~60% scale – validates IaC changes before prod promotion

terraform {
  required_version = ">= 1.6.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }

  backend "s3" {
    bucket         = "terraform-state-staging"
    key            = "aws/staging/terraform.tfstate"
    region         = "us-east-1"
    encrypt        = true
    dynamodb_table = "terraform-locks-staging"
  }
}

provider "aws" {
  region = var.aws_region

  default_tags {
    tags = {
      Environment = "staging"
      Project     = "terraform-portfolio"
      ManagedBy   = "terraform"
      Owner       = "platform-team"
      CostCentre  = "staging"
    }
  }
}

# ─────────────────────────────────────────────────────────────
# VPC – 2 AZs, dual NAT (unlike dev single-NAT, unlike prod 3-AZ)
# ─────────────────────────────────────────────────────────────
module "vpc" {
  source = "../../../modules/aws/vpc"

  name                    = "${var.project_name}-staging"
  environment             = "staging"
  vpc_cidr                = "10.1.0.0/16"   # non-overlapping with dev (10.0) and prod (10.2)
  az_count                = 2
  single_nat_gateway      = false            # HA NAT – same as prod, unlike dev
  create_database_subnets = true
  enable_flow_logs        = true

  tags = { Environment = "staging" }
}

# ─────────────────────────────────────────────────────────────
# EKS – managed nodes (no SPOT; parity with prod behaviour)
# ─────────────────────────────────────────────────────────────
module "eks" {
  source = "../../../modules/aws/eks"

  name               = "${var.project_name}-staging"
  environment        = "staging"
  kubernetes_version = "1.30"

  vpc_id             = module.vpc.vpc_id
  private_subnet_ids = module.vpc.private_subnet_ids

  endpoint_public_access  = false  # Private endpoint like prod
  endpoint_private_access = true

  node_groups = {
    general = {
      desired_size   = 3
      min_size       = 2
      max_size       = 8
      instance_types = ["t3.large"]    # one tier below prod (m5.large)
      capacity_type  = "ON_DEMAND"     # no SPOT – parity with prod behaviour
      disk_size      = 80

      labels = {
        Environment = "staging"
        NodeType    = "general"
      }
    }
    # Separate node group for data workloads (mirrors prod pattern)
    data = {
      desired_size   = 2
      min_size       = 1
      max_size       = 4
      instance_types = ["r6i.large"]
      capacity_type  = "ON_DEMAND"
      disk_size      = 100

      labels = {
        Environment = "staging"
        NodeType    = "data"
      }
    }
  }

  tags = { Environment = "staging" }
}

# ─────────────────────────────────────────────────────────────
# RDS – Multi-AZ (mirrors prod; validates failover behaviour)
# ─────────────────────────────────────────────────────────────
module "rds" {
  source = "../../../modules/aws/rds"

  name           = "${var.project_name}-staging"
  environment    = "staging"
  engine         = "postgres"
  engine_version = "15.7"

  instance_class    = "db.t3.medium"   # scaled-down vs prod db.r6g.large
  allocated_storage = 50
  max_allocated_storage = 200          # autoscaling enabled

  database_name = "appdb"

  vpc_id              = module.vpc.vpc_id
  subnet_ids          = module.vpc.database_subnet_ids
  allowed_cidr_blocks = module.vpc.private_subnet_cidrs

  # Staging mirrors prod configuration for HA testing
  multi_az                     = true
  deletion_protection          = true
  skip_final_snapshot          = false
  final_snapshot_identifier    = "${var.project_name}-staging-final"
  backup_retention_period      = 14
  performance_insights_enabled = true

  tags = { Environment = "staging" }
}

# ─────────────────────────────────────────────────────────────
# ElastiCache Redis – 2-node cluster for session/cache testing
# ─────────────────────────────────────────────────────────────
module "elasticache" {
  source = "../../../modules/aws/elasticache"

  project_name = var.project_name
  environment  = "staging"
  vpc_id       = module.vpc.vpc_id
  subnet_ids   = module.vpc.private_subnet_ids

  engine       = "redis"
  node_type    = "cache.t4g.medium"
  num_cache_nodes = 2
  multi_az     = true
  engine_version = "7.1"

  create_alarms  = true
  alarm_sns_arn  = module.alerting_topic.topic_arns["ops-alerts"]

  tags = { Environment = "staging" }
}

# ─────────────────────────────────────────────────────────────
# ALB – HTTPS with path-based routing
# ─────────────────────────────────────────────────────────────
module "alb" {
  source = "../../../modules/aws/alb"

  project_name    = var.project_name
  environment     = "staging"
  name            = "web"
  vpc_id          = module.vpc.vpc_id
  public_subnets  = module.vpc.public_subnet_ids

  certificate_arn = var.acm_certificate_arn

  target_groups = {
    frontend = {
      port             = 3000
      protocol         = "HTTP"
      health_check_path = "/health"
      deregistration_delay = 30
    }
    api = {
      port             = 8080
      protocol         = "HTTP"
      health_check_path = "/api/health"
      deregistration_delay = 60
    }
  }

  listener_rules = [
    { path_pattern = "/api/*", target_group = "api",      priority = 10 },
    { path_pattern = "/*",     target_group = "frontend", priority = 100 },
  ]

  create_alarms = true
  alarm_sns_arn = module.alerting_topic.topic_arns["ops-alerts"]

  tags = { Environment = "staging" }
}

# ─────────────────────────────────────────────────────────────
# SNS/SQS – event-driven messaging (same topology as prod)
# ─────────────────────────────────────────────────────────────
module "alerting_topic" {
  source = "../../../modules/aws/sqs-sns"

  project_name = var.project_name
  environment  = "staging"

  topics = {
    "ops-alerts" = {
      fifo    = false
      publisher_arns = []
    }
    "app-events" = {
      fifo    = false
      publisher_arns = []
    }
  }

  queues = {
    "app-events-worker" = {
      fifo                        = false
      visibility_timeout_seconds  = 60
      message_retention_seconds   = 86400
      long_polling                = true
      max_receive_count           = 5
      depth_alarm_threshold       = 500
      age_alarm_threshold_seconds = 1800
    }
  }

  subscriptions = [
    {
      topic_key = "app-events"
      queue_key = "app-events-worker"
      protocol  = "sqs"
    }
  ]

  create_alarms = true
  alarm_sns_arn = null   # bootstrapping – no circular dependency

  tags = { Environment = "staging" }
}

# ─────────────────────────────────────────────────────────────
# S3 – Application assets + Terraform state replica
# ─────────────────────────────────────────────────────────────
module "s3" {
  source = "../../../modules/aws/s3"

  name        = "${var.project_name}-staging"
  environment = "staging"
  bucket_name = "${var.project_name}-staging-${data.aws_caller_identity.current.account_id}"

  versioning_enabled = true

  tags = { Environment = "staging" }
}

# ─────────────────────────────────────────────────────────────
# Data Sources
# ─────────────────────────────────────────────────────────────
data "aws_caller_identity" "current" {}
data "aws_region" "current" {}

# ─────────────────────────────────────────────────────────────
# Outputs
# ─────────────────────────────────────────────────────────────
output "vpc_id"           { value = module.vpc.vpc_id }
output "eks_cluster_name" { value = module.eks.cluster_name }
output "eks_cluster_endpoint" { value = module.eks.cluster_endpoint }
output "rds_endpoint"     { value = module.rds.db_instance_endpoint }
output "alb_dns_name"     { value = module.alb.alb_dns_name }
output "redis_primary_endpoint" { value = module.elasticache.redis_primary_endpoint }
output "app_events_topic_arn"   { value = module.alerting_topic.topic_arns["app-events"] }
output "app_events_queue_url"   { value = module.alerting_topic.queue_urls["app-events-worker"] }
