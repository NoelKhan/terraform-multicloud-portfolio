output "repository_urls" {
  description = "Map of repository name → ECR repository URL"
  value       = { for k, v in aws_ecr_repository.this : k => v.repository_url }
}

output "repository_arns" {
  description = "Map of repository name → ECR repository ARN"
  value       = { for k, v in aws_ecr_repository.this : k => v.arn }
}

output "repository_names" {
  description = "List of created ECR repository names"
  value       = keys(aws_ecr_repository.this)
}

output "registry_id" {
  description = "AWS account ID (= ECR registry ID)"
  value       = data.aws_caller_identity.current.account_id
}

output "registry_url" {
  description = "Base ECR registry URL (without repository path)"
  value       = "${data.aws_caller_identity.current.account_id}.dkr.ecr.${data.aws_region.current.name}.amazonaws.com"
}
