output "service_name"          { value = google_cloud_run_v2_service.this.name }
output "service_uri"           { value = google_cloud_run_v2_service.this.uri }
output "service_id"            { value = google_cloud_run_v2_service.this.id }
output "service_account_email" { value = google_service_account.cloudrun.email }
output "vpc_connector_id"      { value = local.vpc_connector_id }
output "latest_ready_revision" { value = google_cloud_run_v2_service.this.latest_ready_revision }
