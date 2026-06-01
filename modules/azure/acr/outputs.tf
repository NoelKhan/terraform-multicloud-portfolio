output "registry_id" {
  description = "Resource ID of the Azure Container Registry"
  value       = azurerm_container_registry.this.id
}

output "registry_name" {
  description = "Name of the Azure Container Registry"
  value       = azurerm_container_registry.this.name
}

output "login_server" {
  description = "FQDN of the registry login server (e.g. myregistry.azurecr.io)"
  value       = azurerm_container_registry.this.login_server
}

output "private_endpoint_ip" {
  description = "Private IP address of the registry private endpoint (if created)"
  value       = var.private_endpoint_subnet_id != "" ? azurerm_private_endpoint.this[0].private_service_connection[0].private_ip_address : null
}

output "replication_id" {
  description = "Resource ID of the geo-replication configuration (if created)"
  value       = var.replication_location != "" ? azurerm_container_registry_replication.secondary[0].id : null
}
