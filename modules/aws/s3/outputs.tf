# AWS S3 Module Outputs

output "bucket_id" {
  description = "Bucket name"
  value       = aws_s3_bucket.main.id
}

output "bucket_arn" {
  description = "Bucket ARN"
  value       = aws_s3_bucket.main.arn
}

output "bucket_domain_name" {
  description = "Bucket domain name"
  value       = aws_s3_bucket.main.bucket_domain_name
}

output "bucket_regional_domain_name" {
  description = "Regional bucket domain name"
  value       = aws_s3_bucket.main.bucket_regional_domain_name
}

output "website_endpoint" {
  description = "Website endpoint"
  value       = var.website_configuration != null ? aws_s3_bucket_website_configuration.main[0].website_endpoint : null
}

output "website_domain" {
  description = "Website domain"
  value       = var.website_configuration != null ? aws_s3_bucket_website_configuration.main[0].website_domain : null
}

output "kms_key_arn" {
  description = "KMS key ARN"
  value       = var.encryption_type == "aws:kms" && var.kms_key_id == "" ? aws_kms_key.s3[0].arn : var.kms_key_id
}

output "region" {
  description = "Bucket region"
  value       = data.aws_region.current.name
}
