output "public_zone_id" {
  description = "Public hosted zone ID"
  value       = var.create_public_zone ? aws_route53_zone.public[0].zone_id : var.existing_public_zone_id
}

output "public_zone_name_servers" {
  description = "Name servers for the public hosted zone (add to registrar)"
  value       = var.create_public_zone ? aws_route53_zone.public[0].name_servers : []
}

output "private_zone_id" {
  description = "Private hosted zone ID"
  value       = var.create_private_zone ? aws_route53_zone.private[0].zone_id : var.existing_private_zone_id
}

output "health_check_ids" {
  description = "Map of health check name → Route 53 health check ID"
  value       = { for k, v in aws_route53_health_check.endpoint : k => v.id }
}

output "dnssec_key_signing_key_name" {
  description = "DNSSEC key-signing key name (empty if DNSSEC not enabled)"
  value       = var.enable_dnssec && var.create_public_zone ? aws_route53_key_signing_key.main[0].name : ""
}
