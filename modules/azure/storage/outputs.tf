output "storage_account_id" {
  description = "Azure Storage account resource ID"
  value       = azurerm_storage_account.this.id
}

output "storage_account_name" {
  description = "Storage account name"
  value       = azurerm_storage_account.this.name
}

output "primary_blob_endpoint" {
  description = "Primary blob service endpoint URL"
  value       = azurerm_storage_account.this.primary_blob_endpoint
}

output "primary_connection_string" {
  description = "Primary connection string (sensitive)"
  value       = azurerm_storage_account.this.primary_connection_string
  sensitive   = true
}

output "container_names" {
  description = "Names of created storage containers"
  value       = [for c in azurerm_storage_container.this : c.name]
}

output "private_endpoint_ip" {
  description = "Private IP of the blob private endpoint (null if not created)"
  value       = var.private_endpoint_subnet_id != "" ? azurerm_private_endpoint.blob[0].private_service_connection[0].private_ip_address : null
}
