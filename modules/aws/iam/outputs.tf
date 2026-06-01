output "github_oidc_provider_arn" {
  description = "GitHub Actions OIDC provider ARN (empty if not created)"
  value       = var.create_github_oidc_provider ? aws_iam_openid_connect_provider.github[0].arn : ""
}

output "eks_oidc_provider_arns" {
  description = "Map of EKS cluster name → OIDC provider ARN"
  value       = { for k, v in aws_iam_openid_connect_provider.eks : k => v.arn }
}

output "role_arns" {
  description = "Map of role key → IAM role ARN"
  value       = { for k, v in aws_iam_role.roles : k => v.arn }
}

output "role_names" {
  description = "Map of role key → IAM role name"
  value       = { for k, v in aws_iam_role.roles : k => v.name }
}

output "custom_policy_arns" {
  description = "Map of policy key → custom IAM policy ARN"
  value       = { for k, v in aws_iam_policy.custom : k => v.arn }
}

output "group_arns" {
  description = "Map of group key → IAM group ARN"
  value       = { for k, v in aws_iam_group.groups : k => v.arn }
}
