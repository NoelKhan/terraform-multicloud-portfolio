# AWS EKS Module Variables

# ============================================================================
# General Settings
# ============================================================================

variable "name" {
  description = "Base name for EKS cluster resources"
  type        = string

  validation {
    condition     = length(var.name) >= 3 && length(var.name) <= 40
    error_message = "Name must be between 3 and 40 characters."
  }
}

variable "environment" {
  description = "Environment name (e.g., dev, staging, prod)"
  type        = string

  validation {
    condition     = contains(["dev", "staging", "prod", "development", "production"], var.environment)
    error_message = "Environment must be one of: dev, staging, prod, development, production."
  }
}

variable "tags" {
  description = "Additional tags to apply to all resources"
  type        = map(string)
  default     = {}
}

# ============================================================================
# Network Configuration
# ============================================================================

variable "vpc_id" {
  description = "VPC ID where EKS cluster will be deployed"
  type        = string

  validation {
    condition     = can(regex("^vpc-[a-z0-9]+$", var.vpc_id))
    error_message = "VPC ID must be a valid VPC identifier (vpc-xxxxx)."
  }
}

variable "private_subnet_ids" {
  description = "List of private subnet IDs for EKS cluster and nodes"
  type        = list(string)

  validation {
    condition     = length(var.private_subnet_ids) >= 2
    error_message = "At least 2 private subnets are required for EKS."
  }
}

# ============================================================================
# Cluster Configuration
# ============================================================================

variable "kubernetes_version" {
  description = "Kubernetes version for the EKS cluster"
  type        = string
  default     = "1.29"

  validation {
    condition     = contains(["1.28", "1.29"], var.kubernetes_version)
    error_message = "Kubernetes version must be 1.28 or 1.29."
  }
}

variable "endpoint_private_access" {
  description = "Enable private API server endpoint"
  type        = bool
  default     = true
}

variable "endpoint_public_access" {
  description = "Enable public API server endpoint"
  type        = bool
  default     = true
}

variable "public_access_cidrs" {
  description = "CIDR blocks that can access the public API endpoint"
  type        = list(string)
  default     = ["0.0.0.0/0"]
}

variable "enable_secrets_encryption" {
  description = "Enable envelope encryption for Kubernetes secrets using KMS"
  type        = bool
  default     = true
}

variable "enabled_cluster_log_types" {
  description = "List of control plane log types to enable"
  type        = list(string)
  default     = ["api", "audit", "authenticator", "controllerManager", "scheduler"]

  validation {
    condition = alltrue([
      for log_type in var.enabled_cluster_log_types :
      contains(["api", "audit", "authenticator", "controllerManager", "scheduler"], log_type)
    ])
    error_message = "Log types must be one of: api, audit, authenticator, controllerManager, scheduler."
  }
}

variable "log_retention_days" {
  description = "Number of days to retain cluster logs"
  type        = number
  default     = 30

  validation {
    condition     = contains([0, 1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1827, 3653], var.log_retention_days)
    error_message = "Log retention must be a valid CloudWatch Logs retention value."
  }
}

# ============================================================================
# Node Groups Configuration
# ============================================================================

variable "node_groups" {
  description = "Map of EKS managed node group configurations"
  type = map(object({
    instance_types = list(string)
    capacity_type  = string
    ami_type       = string
    disk_size      = number
    min_size       = number
    max_size       = number
    desired_size   = number
    labels         = map(string)
    taints = list(object({
      key    = string
      value  = string
      effect = string
    }))
  }))
  default = {
    general = {
      instance_types = ["t3.medium", "t3.large"]
      capacity_type  = "ON_DEMAND"
      ami_type       = "AL2_x86_64"
      disk_size      = 50
      min_size       = 2
      max_size       = 10
      desired_size   = 3
      labels         = {}
      taints         = []
    }
  }

  validation {
    condition = alltrue([
      for k, v in var.node_groups :
      v.min_size <= v.desired_size && v.desired_size <= v.max_size
    ])
    error_message = "Node group sizing must satisfy: min_size <= desired_size <= max_size."
  }

  validation {
    condition = alltrue([
      for k, v in var.node_groups :
      contains(["ON_DEMAND", "SPOT"], v.capacity_type)
    ])
    error_message = "Capacity type must be ON_DEMAND or SPOT."
  }

  validation {
    condition = alltrue([
      for k, v in var.node_groups :
      contains(["AL2_x86_64", "AL2_x86_64_GPU", "AL2_ARM_64", "BOTTLEROCKET_x86_64", "BOTTLEROCKET_ARM_64"], v.ami_type)
    ])
    error_message = "AMI type must be a valid EKS AMI type."
  }
}

# ============================================================================
# Addon Configuration
# ============================================================================

variable "enable_ebs_csi_driver" {
  description = "Enable EBS CSI driver addon for persistent volumes"
  type        = bool
  default     = true
}

variable "enable_cluster_autoscaler" {
  description = "Create IAM role for Cluster Autoscaler"
  type        = bool
  default     = true
}

variable "enable_lb_controller" {
  description = "Create IAM role for AWS Load Balancer Controller"
  type        = bool
  default     = true
}
