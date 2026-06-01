output "repository_id" {
  description = "Artifact Registry repository ID"
  value       = google_artifact_registry_repository.this.repository_id
}

output "repository_name" {
  description = "Full resource name of the repository"
  value       = google_artifact_registry_repository.this.name
}

output "repository_url" {
  description = "Docker-pull URL (for DOCKER format): <location>-docker.pkg.dev/<project>/<repo>"
  value       = "${var.location}-docker.pkg.dev/${var.project_id}/${google_artifact_registry_repository.this.repository_id}"
}

output "cache_repository_url" {
  description = "URL for the layer-cache repository (null if create_staging_cache = false)"
  value       = var.create_staging_cache ? "${var.location}-docker.pkg.dev/${var.project_id}/${google_artifact_registry_repository.staging_cache[0].repository_id}" : null
}
