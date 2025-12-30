# AWS EKS Module Outputs

# ============================================================================
# Cluster Information
# ============================================================================

output "cluster_id" {
  description = "The ID of the EKS cluster"
  value       = aws_eks_cluster.main.id
}

output "cluster_name" {
  description = "The name of the EKS cluster"
  value       = aws_eks_cluster.main.name
}

output "cluster_arn" {
  description = "The ARN of the EKS cluster"
  value       = aws_eks_cluster.main.arn
}

output "cluster_version" {
  description = "The Kubernetes version of the cluster"
  value       = aws_eks_cluster.main.version
}

output "cluster_endpoint" {
  description = "The endpoint for the EKS cluster API server"
  value       = aws_eks_cluster.main.endpoint
}

output "cluster_certificate_authority_data" {
  description = "Base64 encoded certificate data for cluster authentication"
  value       = aws_eks_cluster.main.certificate_authority[0].data
  sensitive   = true
}

output "cluster_platform_version" {
  description = "Platform version for the cluster"
  value       = aws_eks_cluster.main.platform_version
}

# ============================================================================
# Security Groups
# ============================================================================

output "cluster_security_group_id" {
  description = "Security group ID of the EKS cluster"
  value       = aws_security_group.cluster.id
}

output "node_security_group_id" {
  description = "Security group ID of the EKS nodes"
  value       = aws_security_group.nodes.id
}

output "cluster_primary_security_group_id" {
  description = "Primary security group ID created by EKS"
  value       = aws_eks_cluster.main.vpc_config[0].cluster_security_group_id
}

# ============================================================================
# IAM Roles
# ============================================================================

output "cluster_role_arn" {
  description = "ARN of the EKS cluster IAM role"
  value       = aws_iam_role.cluster.arn
}

output "cluster_role_name" {
  description = "Name of the EKS cluster IAM role"
  value       = aws_iam_role.cluster.name
}

output "node_role_arn" {
  description = "ARN of the EKS node IAM role"
  value       = aws_iam_role.nodes.arn
}

output "node_role_name" {
  description = "Name of the EKS node IAM role"
  value       = aws_iam_role.nodes.name
}

# ============================================================================
# OIDC Provider (IRSA)
# ============================================================================

output "oidc_provider_arn" {
  description = "ARN of the OIDC provider for IRSA"
  value       = aws_iam_openid_connect_provider.eks.arn
}

output "oidc_provider_url" {
  description = "URL of the OIDC provider"
  value       = aws_iam_openid_connect_provider.eks.url
}

output "oidc_issuer" {
  description = "OIDC issuer URL for the cluster"
  value       = aws_eks_cluster.main.identity[0].oidc[0].issuer
}

# ============================================================================
# Node Groups
# ============================================================================

output "node_groups" {
  description = "Map of EKS node group attributes"
  value = {
    for k, v in aws_eks_node_group.main : k => {
      arn           = v.arn
      id            = v.id
      status        = v.status
      capacity_type = v.capacity_type
      scaling_config = {
        desired_size = v.scaling_config[0].desired_size
        min_size     = v.scaling_config[0].min_size
        max_size     = v.scaling_config[0].max_size
      }
    }
  }
}

output "node_group_arns" {
  description = "ARNs of the EKS node groups"
  value       = { for k, v in aws_eks_node_group.main : k => v.arn }
}

# ============================================================================
# KMS Key (if secrets encryption is enabled)
# ============================================================================

output "kms_key_arn" {
  description = "ARN of the KMS key used for secrets encryption"
  value       = var.enable_secrets_encryption ? aws_kms_key.eks[0].arn : null
}

output "kms_key_id" {
  description = "ID of the KMS key used for secrets encryption"
  value       = var.enable_secrets_encryption ? aws_kms_key.eks[0].key_id : null
}

# ============================================================================
# Addon IAM Roles
# ============================================================================

output "ebs_csi_role_arn" {
  description = "ARN of the EBS CSI driver IAM role"
  value       = var.enable_ebs_csi_driver ? aws_iam_role.ebs_csi[0].arn : null
}

output "cluster_autoscaler_role_arn" {
  description = "ARN of the Cluster Autoscaler IAM role"
  value       = var.enable_cluster_autoscaler ? aws_iam_role.cluster_autoscaler[0].arn : null
}

output "lb_controller_role_arn" {
  description = "ARN of the AWS Load Balancer Controller IAM role"
  value       = var.enable_lb_controller ? aws_iam_role.lb_controller[0].arn : null
}

# ============================================================================
# Kubeconfig Helper
# ============================================================================

output "kubeconfig_command" {
  description = "AWS CLI command to update kubeconfig"
  value       = "aws eks update-kubeconfig --region ${data.aws_region.current.name} --name ${aws_eks_cluster.main.name}"
}

output "kubectl_config" {
  description = "kubectl configuration for the cluster"
  value = {
    cluster_endpoint                   = aws_eks_cluster.main.endpoint
    cluster_certificate_authority_data = aws_eks_cluster.main.certificate_authority[0].data
    cluster_name                       = aws_eks_cluster.main.name
    region                             = data.aws_region.current.name
  }
  sensitive = true
}

# ============================================================================
# CloudWatch Log Group
# ============================================================================

output "cloudwatch_log_group_name" {
  description = "Name of the CloudWatch log group for cluster logs"
  value       = aws_cloudwatch_log_group.eks.name
}

output "cloudwatch_log_group_arn" {
  description = "ARN of the CloudWatch log group for cluster logs"
  value       = aws_cloudwatch_log_group.eks.arn
}
