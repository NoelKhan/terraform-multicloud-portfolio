# AWS EC2 Module Variables

# ============================================================================
# General Settings
# ============================================================================

variable "name" {
  description = "Base name for EC2 resources"
  type        = string

  validation {
    condition     = length(var.name) >= 3 && length(var.name) <= 40
    error_message = "Name must be between 3 and 40 characters."
  }
}

variable "environment" {
  description = "Environment name"
  type        = string

  validation {
    condition     = contains(["dev", "staging", "prod", "development", "production"], var.environment)
    error_message = "Environment must be one of: dev, staging, prod, development, production."
  }
}

variable "tags" {
  description = "Additional tags to apply to resources"
  type        = map(string)
  default     = {}
}

# ============================================================================
# Network Configuration
# ============================================================================

variable "vpc_id" {
  description = "VPC ID where EC2 instances will be deployed"
  type        = string
}

variable "subnet_ids" {
  description = "List of subnet IDs for EC2 instances"
  type        = list(string)

  validation {
    condition     = length(var.subnet_ids) >= 1
    error_message = "At least one subnet ID is required."
  }
}

variable "alb_subnet_ids" {
  description = "List of subnet IDs for ALB (typically public subnets)"
  type        = list(string)
  default     = []
}

# ============================================================================
# Instance Configuration
# ============================================================================

variable "instance_type" {
  description = "EC2 instance type"
  type        = string
  default     = "t3.medium"

  validation {
    condition     = can(regex("^[a-z][a-z0-9]+\\.[a-z0-9]+$", var.instance_type))
    error_message = "Instance type must be a valid AWS instance type format."
  }
}

variable "ami_id" {
  description = "Custom AMI ID (if empty, uses ami_type to select)"
  type        = string
  default     = ""
}

variable "ami_type" {
  description = "AMI type to use if ami_id is not provided"
  type        = string
  default     = "amazon_linux_2023"

  validation {
    condition     = contains(["amazon_linux_2023", "ubuntu_22_04"], var.ami_type)
    error_message = "AMI type must be amazon_linux_2023 or ubuntu_22_04."
  }
}

variable "key_name" {
  description = "Existing SSH key pair name"
  type        = string
  default     = ""
}

variable "create_key_pair" {
  description = "Create a new SSH key pair"
  type        = bool
  default     = false
}

variable "public_key" {
  description = "Public key for SSH key pair (if create_key_pair is true)"
  type        = string
  default     = ""
}

variable "user_data" {
  description = "User data script for instance initialization"
  type        = string
  default     = ""
}

variable "enable_detailed_monitoring" {
  description = "Enable detailed CloudWatch monitoring"
  type        = bool
  default     = true
}

variable "associate_public_ip" {
  description = "Associate public IP with standalone instance"
  type        = bool
  default     = false
}

# ============================================================================
# Storage Configuration
# ============================================================================

variable "root_volume_size" {
  description = "Size of root EBS volume in GB"
  type        = number
  default     = 30

  validation {
    condition     = var.root_volume_size >= 8 && var.root_volume_size <= 16384
    error_message = "Root volume size must be between 8 and 16384 GB."
  }
}

variable "root_volume_type" {
  description = "Type of root EBS volume"
  type        = string
  default     = "gp3"

  validation {
    condition     = contains(["gp2", "gp3", "io1", "io2", "st1", "sc1"], var.root_volume_type)
    error_message = "Volume type must be gp2, gp3, io1, io2, st1, or sc1."
  }
}

variable "root_volume_iops" {
  description = "IOPS for root EBS volume (gp3, io1, io2)"
  type        = number
  default     = 3000
}

variable "root_volume_throughput" {
  description = "Throughput for gp3 root volume in MB/s"
  type        = number
  default     = 125
}

variable "additional_volumes" {
  description = "Additional EBS volumes to attach"
  type = list(object({
    device_name           = string
    size                  = number
    type                  = string
    delete_on_termination = bool
  }))
  default = []
}

# ============================================================================
# Security Configuration
# ============================================================================

variable "ingress_rules" {
  description = "List of ingress rules for security group"
  type = list(object({
    from_port   = number
    to_port     = number
    protocol    = string
    cidr_blocks = list(string)
    description = string
  }))
  default = [
    {
      from_port   = 22
      to_port     = 22
      protocol    = "tcp"
      cidr_blocks = ["10.0.0.0/8"]
      description = "SSH from internal network"
    }
  ]
}

variable "custom_iam_policy" {
  description = "Custom IAM policy JSON for EC2 role"
  type        = string
  default     = ""
}

# ============================================================================
# Auto Scaling Configuration
# ============================================================================

variable "create_asg" {
  description = "Create Auto Scaling Group instead of standalone instance"
  type        = bool
  default     = true
}

variable "asg_min_size" {
  description = "Minimum size of Auto Scaling Group"
  type        = number
  default     = 1
}

variable "asg_max_size" {
  description = "Maximum size of Auto Scaling Group"
  type        = number
  default     = 5
}

variable "asg_desired_capacity" {
  description = "Desired capacity of Auto Scaling Group"
  type        = number
  default     = 2
}

variable "health_check_type" {
  description = "Health check type for ASG (EC2 or ELB)"
  type        = string
  default     = "EC2"

  validation {
    condition     = contains(["EC2", "ELB"], var.health_check_type)
    error_message = "Health check type must be EC2 or ELB."
  }
}

variable "health_check_grace_period" {
  description = "Health check grace period in seconds"
  type        = number
  default     = 300
}

variable "target_group_arns" {
  description = "List of target group ARNs for ASG"
  type        = list(string)
  default     = []
}

# ============================================================================
# Auto Scaling Policies
# ============================================================================

variable "enable_autoscaling_policies" {
  description = "Enable CPU-based auto scaling policies"
  type        = bool
  default     = true
}

variable "cpu_high_threshold" {
  description = "CPU threshold for scale-up action"
  type        = number
  default     = 80
}

variable "cpu_low_threshold" {
  description = "CPU threshold for scale-down action"
  type        = number
  default     = 20
}

variable "scale_up_adjustment" {
  description = "Number of instances to add on scale-up"
  type        = number
  default     = 1
}

variable "scale_down_adjustment" {
  description = "Number of instances to remove on scale-down"
  type        = number
  default     = -1
}

variable "scale_up_cooldown" {
  description = "Cooldown period after scale-up in seconds"
  type        = number
  default     = 300
}

variable "scale_down_cooldown" {
  description = "Cooldown period after scale-down in seconds"
  type        = number
  default     = 300
}

# ============================================================================
# Load Balancer Configuration
# ============================================================================

variable "create_alb" {
  description = "Create Application Load Balancer"
  type        = bool
  default     = false
}

variable "alb_internal" {
  description = "Make ALB internal (not internet-facing)"
  type        = bool
  default     = false
}

variable "app_port" {
  description = "Application port for target group"
  type        = number
  default     = 80
}

variable "health_check_path" {
  description = "Health check path for target group"
  type        = string
  default     = "/health"
}

variable "alb_certificate_arn" {
  description = "ACM certificate ARN for HTTPS listener"
  type        = string
  default     = ""
}

variable "alb_access_logs_bucket" {
  description = "S3 bucket for ALB access logs"
  type        = string
  default     = ""
}
