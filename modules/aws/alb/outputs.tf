output "alb_arn"          { value = aws_lb.this.arn }
output "alb_dns_name"     { value = aws_lb.this.dns_name }
output "alb_zone_id"      { value = aws_lb.this.zone_id }
output "alb_arn_suffix"   { value = aws_lb.this.arn_suffix }
output "security_group_id" { value = aws_security_group.alb.id }
output "http_listener_arn"  { value = aws_lb_listener.http.arn }
output "https_listener_arn" { value = length(aws_lb_listener.https) > 0 ? aws_lb_listener.https[0].arn : null }
output "target_group_arns"  { value = { for k, v in aws_lb_target_group.this : k => v.arn } }
output "access_logs_bucket" { value = var.enable_access_logs ? aws_s3_bucket.access_logs[0].id : null }
