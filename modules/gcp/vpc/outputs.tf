# GCP VPC Module Outputs

output "network_id" {
  description = "VPC network ID"
  value       = google_compute_network.main.id
}

output "network_name" {
  description = "VPC network name"
  value       = google_compute_network.main.name
}

output "network_self_link" {
  description = "VPC network self link"
  value       = google_compute_network.main.self_link
}

output "subnet_ids" {
  description = "Subnet IDs"
  value       = { for k, v in google_compute_subnetwork.main : k => v.id }
}

output "subnet_self_links" {
  description = "Subnet self links"
  value       = { for k, v in google_compute_subnetwork.main : k => v.self_link }
}

output "subnet_secondary_ranges" {
  description = "Subnet secondary ranges"
  value = { for k, v in google_compute_subnetwork.main : k => {
    for sr in v.secondary_ip_range : sr.range_name => sr.ip_cidr_range
  }}
}

output "router_ids" {
  description = "Cloud Router IDs"
  value       = { for k, v in google_compute_router.main : k => v.id }
}

output "nat_ips" {
  description = "Cloud NAT IPs"
  value       = { for k, v in google_compute_router_nat.main : k => v.nat_ips }
}

output "private_service_connection_id" {
  description = "Private service connection ID"
  value       = var.enable_private_service_connection ? google_service_networking_connection.private_services[0].id : null
}
