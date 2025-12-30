# AWS Development Environment

terraform {
  required_version = ">= 1.6.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }

  backend "s3" {
    bucket         = "terraform-state-dev"
    key            = "aws/dev/terraform.tfstate"
    region         = "us-east-1"
    encrypt        = true
    dynamodb_table = "terraform-locks-dev"
  }
}

provider "aws" {
  region = var.aws_region

  default_tags {
    tags = {
      Environment = "dev"
      Project     = "terraform-portfolio"
      ManagedBy   = "terraform"
      Owner       = "platform-team"
    }
  }
}

# -----------------------------------------------------------------------------
# VPC
# -----------------------------------------------------------------------------
module "vpc" {
  source = "../../../modules/aws/vpc"

  name                    = var.project_name
  environment             = "dev"
  vpc_cidr                = "10.0.0.0/16"
  az_count                = 2
  single_nat_gateway      = true  # Cost saving for dev
  create_database_subnets = true
  enable_flow_logs        = true
}

# -----------------------------------------------------------------------------
# EKS Cluster
# -----------------------------------------------------------------------------
module "eks" {
  source = "../../../modules/aws/eks"

  name               = "${var.project_name}-dev"
  environment        = "dev"
  kubernetes_version = "1.28"
  
  vpc_id             = module.vpc.vpc_id
  private_subnet_ids = module.vpc.private_subnet_ids

  # Smaller node groups for dev
  node_groups = {
    general = {
      desired_size   = 2
      min_size       = 1
      max_size       = 4
      instance_types = ["t3.medium"]
      capacity_type  = "SPOT"  # Cost saving for dev
      disk_size      = 50
      
      labels = {
        Environment = "dev"
        NodeType    = "general"
      }
    }
  }

  # Access configuration
  endpoint_public_access  = true  # For dev convenience
  endpoint_private_access = true

  tags = {
    Environment = "dev"
  }
}

# -----------------------------------------------------------------------------
# RDS Database (Smaller for Dev)
# -----------------------------------------------------------------------------
module "rds" {
  source = "../../../modules/aws/rds"

  name           = "${var.project_name}-dev"
  environment    = "dev"
  engine         = "postgres"
  engine_version = "15.4"
  
  # Smaller instance for dev
  instance_class    = "db.t3.small"
  allocated_storage = 20
  
  database_name = "appdb"
  
  vpc_id              = module.vpc.vpc_id
  subnet_ids          = module.vpc.database_subnet_ids
  allowed_cidr_blocks = module.vpc.private_subnet_cidrs

  # Dev settings
  multi_az               = false  # Single AZ for dev
  deletion_protection    = false
  skip_final_snapshot    = true
  backup_retention_period = 7
  
  # Performance Insights off for dev
  performance_insights_enabled = false

  tags = {
    Environment = "dev"
  }
}

# -----------------------------------------------------------------------------
# S3 Bucket for Application
# -----------------------------------------------------------------------------
module "s3" {
  source = "../../../modules/aws/s3"

  name        = "${var.project_name}-dev"
  environment = "dev"
  bucket_name = "${var.project_name}-dev-${data.aws_caller_identity.current.account_id}"

  versioning_enabled = true
  
  tags = {
    Environment = "dev"
  }
}

# -----------------------------------------------------------------------------
# Data Sources
# -----------------------------------------------------------------------------
data "aws_caller_identity" "current" {}
data "aws_region" "current" {}

# -----------------------------------------------------------------------------
# Outputs
# -----------------------------------------------------------------------------
output "vpc_id" {
  value = module.vpc.vpc_id
}

output "eks_cluster_endpoint" {
  value = module.eks.cluster_endpoint
}

output "eks_cluster_name" {
  value = module.eks.cluster_name
}

output "rds_endpoint" {
  value     = module.rds.endpoint
  sensitive = true
}

output "s3_bucket_name" {
  value = module.s3.bucket_name
}

output "kubeconfig_command" {
  value = "aws eks update-kubeconfig --name ${module.eks.cluster_name} --region ${var.aws_region}"
}
