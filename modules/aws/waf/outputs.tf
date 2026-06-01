output "web_acl_id" {
  description = "WAFv2 WebACL ID"
  value       = aws_wafv2_web_acl.this.id
}

output "web_acl_arn" {
  description = "WAFv2 WebACL ARN (use for CloudFront distribution or aws_alb association)"
  value       = aws_wafv2_web_acl.this.arn
}

output "web_acl_name" {
  description = "WAFv2 WebACL name"
  value       = aws_wafv2_web_acl.this.name
}

output "allowlist_ip_set_arn" {
  description = "ARN of the IP allowlist set (null if no allowlist CIDRs provided)"
  value       = length(var.allowlist_cidrs) > 0 ? aws_wafv2_ip_set.allowlist[0].arn : null
}

output "denylist_ip_set_arn" {
  description = "ARN of the IP denylist set (null if no denylist CIDRs provided)"
  value       = length(var.denylist_cidrs) > 0 ? aws_wafv2_ip_set.denylist[0].arn : null
}

output "firehose_stream_arn" {
  description = "Kinesis Firehose stream ARN for WAF logs (null if logging disabled)"
  value       = var.log_bucket_arn != "" ? aws_kinesis_firehose_delivery_stream.waf_logs[0].arn : null
}
