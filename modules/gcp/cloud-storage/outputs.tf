output "bucket_name" {
  description = "GCS bucket name"
  value       = google_storage_bucket.this.name
}

output "bucket_url" {
  description = "GCS bucket URL (gs://...)"
  value       = google_storage_bucket.this.url
}

output "self_link" {
  description = "Bucket self-link URI"
  value       = google_storage_bucket.this.self_link
}

output "location" {
  description = "Bucket location"
  value       = google_storage_bucket.this.location
}

output "storage_class" {
  description = "Default storage class"
  value       = google_storage_bucket.this.storage_class
}

output "versioning_enabled" {
  description = "Whether versioning is enabled"
  value       = var.enable_versioning
}
