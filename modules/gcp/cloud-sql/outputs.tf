output "instance_name" {
  description = "Name of the primary Cloud SQL instance"
  value       = google_sql_database_instance.primary.name
}

output "instance_self_link" {
  description = "Self-link of the primary Cloud SQL instance"
  value       = google_sql_database_instance.primary.self_link
}

output "connection_name" {
  description = "Connection name used by Cloud SQL Proxy (project:region:instance)"
  value       = google_sql_database_instance.primary.connection_name
}

output "private_ip_address" {
  description = "Private IP address of the primary instance"
  value       = google_sql_database_instance.primary.private_ip_address
}

output "database_version" {
  description = "PostgreSQL version of the instance"
  value       = google_sql_database_instance.primary.database_version
}

output "databases" {
  description = "Map of created database names to their self-links"
  value       = { for k, v in google_sql_database.databases : k => v.self_link }
}

output "sql_user_names" {
  description = "Names of the built-in SQL users (no passwords in output)"
  value       = keys(google_sql_user.users)
}

output "iam_user_names" {
  description = "Service account emails configured for IAM database auth"
  value       = [for u in google_sql_user.iam_users : u.name]
}

output "replica_connection_names" {
  description = "Map of replica key → Cloud SQL Proxy connection name"
  value       = { for k, v in google_sql_database_instance.replicas : k => v.connection_name }
}

output "replica_private_ips" {
  description = "Map of replica key → private IP address"
  value       = { for k, v in google_sql_database_instance.replicas : k => v.private_ip_address }
}

output "private_ip_range_name" {
  description = "Name of the VPC peering reserved IP range"
  value       = google_compute_global_address.private_ip_range.name
}

output "alert_policy_cpu_id" {
  description = "Cloud Monitoring alert policy ID for CPU utilisation"
  value       = var.create_alarms ? google_monitoring_alert_policy.cpu[0].id : null
}

output "alert_policy_disk_id" {
  description = "Cloud Monitoring alert policy ID for disk utilisation"
  value       = var.create_alarms ? google_monitoring_alert_policy.disk[0].id : null
}
