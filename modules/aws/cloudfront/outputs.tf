output "distribution_id" {
  description = "CloudFront distribution ID"
  value       = aws_cloudfront_distribution.this.id
}

output "distribution_arn" {
  description = "CloudFront distribution ARN"
  value       = aws_cloudfront_distribution.this.arn
}

output "domain_name" {
  description = "CloudFront distribution domain name (e.g. d1234.cloudfront.net)"
  value       = aws_cloudfront_distribution.this.domain_name
}

output "hosted_zone_id" {
  description = "Route53 hosted zone ID for the CloudFront distribution (use for alias records)"
  value       = aws_cloudfront_distribution.this.hosted_zone_id
}

output "oac_id" {
  description = "Origin Access Control ID (null if no S3 origin configured)"
  value       = var.s3_bucket_id != "" ? aws_cloudfront_origin_access_control.s3[0].id : null
}

output "security_headers_policy_id" {
  description = "Response headers policy ID for security headers"
  value       = aws_cloudfront_response_headers_policy.security.id
}

output "etag" {
  description = "Current entity tag (ETag) of the distribution configuration"
  value       = aws_cloudfront_distribution.this.etag
}
