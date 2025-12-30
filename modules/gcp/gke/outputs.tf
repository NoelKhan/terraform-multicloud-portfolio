# GCP GKE Module Outputs

output "cluster_id" {
  description = "Cluster ID"
  value       = google_container_cluster.main.id
}

output "cluster_name" {
  description = "Cluster name"
  value       = google_container_cluster.main.name
}

output "cluster_endpoint" {
  description = "Cluster endpoint"
  value       = google_container_cluster.main.endpoint
  sensitive   = true
}

output "cluster_ca_certificate" {
  description = "Cluster CA certificate"
  value       = base64decode(google_container_cluster.main.master_auth[0].cluster_ca_certificate)
  sensitive   = true
}

output "cluster_location" {
  description = "Cluster location"
  value       = google_container_cluster.main.location
}

output "node_pools" {
  description = "Node pool IDs"
  value       = { for k, v in google_container_node_pool.main : k => v.id }
}

output "workload_identity_pool" {
  description = "Workload Identity pool"
  value       = "${var.project_id}.svc.id.goog"
}

output "kubectl_command" {
  description = "gcloud command to get credentials"
  value       = "gcloud container clusters get-credentials ${google_container_cluster.main.name} --region ${google_container_cluster.main.location} --project ${var.project_id}"
}
