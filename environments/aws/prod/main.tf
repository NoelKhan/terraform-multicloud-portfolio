# AWS Production Environment

terraform {
  required_version = ">= 1.6.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }

  backend "s3" {
    bucket         = "terraform-state-prod"
    key            = "aws/prod/terraform.tfstate"
    region         = "us-east-1"
    encrypt        = true
    dynamodb_table = "terraform-locks-prod"
  }
}

provider "aws" {
  region = var.aws_region

  default_tags {
    tags = {
      Environment = "prod"
      Project     = "terraform-portfolio"
      ManagedBy   = "terraform"
      Owner       = "platform-team"
    }
  }
}

# -----------------------------------------------------------------------------
# VPC - Production Grade
# -----------------------------------------------------------------------------
module "vpc" {
  source = "../../../modules/aws/vpc"

  name                    = "${var.project_name}-prod"
  environment             = "prod"
  vpc_cidr                = "10.0.0.0/16"
  az_count                = 3
  create_database_subnets = true
  enable_nat_gateway      = true
  single_nat_gateway      = false  # HA for production
  enable_flow_logs        = true

  tags = {
    Environment = "prod"
  }
}

# -----------------------------------------------------------------------------
# EKS Cluster - Production Grade
# -----------------------------------------------------------------------------
module "eks" {
  source = "../../../modules/aws/eks"

  name               = "${var.project_name}-prod"
  environment        = "prod"
  kubernetes_version = "1.28"
  
  vpc_id             = module.vpc.vpc_id
  private_subnet_ids = module.vpc.private_subnet_ids

  node_groups = {
    system = {
      desired_size   = 3
      min_size       = 3
      max_size       = 5
      instance_types = ["m5.large"]
      capacity_type  = "ON_DEMAND"
      
      labels = {
        "node-type" = "system"
      }
      
      taints = [{
        key    = "CriticalAddonsOnly"
        value  = "true"
        effect = "NO_SCHEDULE"
      }]
    }
    
    application = {
      desired_size   = 5
      min_size       = 3
      max_size       = 20
      instance_types = ["m5.xlarge"]
      capacity_type  = "ON_DEMAND"
      
      labels = {
        "node-type" = "application"
      }
    }
    
    spot = {
      desired_size   = 0
      min_size       = 0
      max_size       = 10
      instance_types = ["m5.large", "m5a.large", "m5d.large"]
      capacity_type  = "SPOT"
      
      labels = {
        "node-type" = "spot"
      }
      
      taints = [{
        key    = "spot"
        value  = "true"
        effect = "NO_SCHEDULE"
      }]
    }
  }

  tags = {
    Environment = "prod"
  }
}

# -----------------------------------------------------------------------------
# RDS - Production Grade
# -----------------------------------------------------------------------------
module "rds" {
  source = "../../../modules/aws/rds"

  name           = "${var.project_name}-prod"
  environment    = "prod"
  engine         = "postgres"
  engine_version = "15.4"
  
  instance_class    = "db.r5.large"
  allocated_storage = 100
  max_allocated_storage = 500
  
  database_name = "appdb"
  
  vpc_id     = module.vpc.vpc_id
  subnet_ids = module.vpc.database_subnet_ids

  multi_az               = true
  deletion_protection    = true
  skip_final_snapshot    = false
  backup_retention_period = 30
  
  performance_insights_enabled = true

  tags = {
    Environment = "prod"
  }
}

# -----------------------------------------------------------------------------
# S3 Bucket
# -----------------------------------------------------------------------------
module "s3" {
  source = "../../../modules/aws/s3"

  name        = "${var.project_name}-prod"
  environment = "prod"
  bucket_name = "${var.project_name}-prod-${data.aws_caller_identity.current.account_id}"

  versioning_enabled = true

  tags = {
    Environment = "prod"
  }
}

# -----------------------------------------------------------------------------
# EC2 Instances (Bastion/Admin)
# -----------------------------------------------------------------------------
module "ec2" {
  source = "../../../modules/aws/ec2"

  name          = "${var.project_name}-bastion"
  environment   = "prod"
  instance_type = "t3.micro"
  
  vpc_id     = module.vpc.vpc_id
  subnet_ids = module.vpc.public_subnet_ids

  associate_public_ip = true
  
  tags = {
    Environment = "prod"
    Role        = "bastion"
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

output "bastion_public_ip" {
  value = module.ec2.public_ip
}
