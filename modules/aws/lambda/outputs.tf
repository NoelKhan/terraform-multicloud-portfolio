output "function_name" {
  description = "Name of the Lambda function"
  value       = aws_lambda_function.this.function_name
}

output "function_arn" {
  description = "ARN of the Lambda function"
  value       = aws_lambda_function.this.arn
}

output "invoke_arn" {
  description = "Invoke ARN (used in API Gateway integrations)"
  value       = aws_lambda_function.this.invoke_arn
}

output "qualified_arn" {
  description = "ARN including the function version qualifier"
  value       = aws_lambda_function.this.qualified_arn
}

output "alias_arn" {
  description = "ARN of the 'live' alias (null if create_alias = false)"
  value       = var.create_alias ? aws_lambda_alias.live[0].arn : null
}

output "role_arn" {
  description = "ARN of the Lambda execution IAM role"
  value       = aws_iam_role.lambda.arn
}

output "role_name" {
  description = "Name of the Lambda execution IAM role"
  value       = aws_iam_role.lambda.name
}

output "dlq_arn" {
  description = "ARN of the Dead Letter Queue (null if create_dlq = false)"
  value       = var.create_dlq ? aws_sqs_queue.dlq[0].arn : null
}

output "dlq_url" {
  description = "URL of the Dead Letter Queue (null if create_dlq = false)"
  value       = var.create_dlq ? aws_sqs_queue.dlq[0].id : null
}

output "log_group_name" {
  description = "CloudWatch Log Group name"
  value       = aws_cloudwatch_log_group.lambda.name
}

output "security_group_id" {
  description = "Security group ID for VPC-attached Lambda (null if not VPC-attached)"
  value       = local.vpc_config_enabled ? aws_security_group.lambda[0].id : null
}
