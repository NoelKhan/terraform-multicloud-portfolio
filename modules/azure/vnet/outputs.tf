# Azure VNet Module Outputs

output "vnet_id" {
  description = "Virtual Network ID"
  value       = azurerm_virtual_network.main.id
}

output "vnet_name" {
  description = "Virtual Network name"
  value       = azurerm_virtual_network.main.name
}

output "vnet_address_space" {
  description = "VNet address space"
  value       = azurerm_virtual_network.main.address_space
}

output "resource_group_name" {
  description = "Resource group name"
  value       = local.resource_group_name
}

output "public_subnet_ids" {
  description = "Public subnet IDs"
  value       = azurerm_subnet.public[*].id
}

output "private_subnet_ids" {
  description = "Private subnet IDs"
  value       = azurerm_subnet.private[*].id
}

output "aks_subnet_id" {
  description = "AKS subnet ID"
  value       = var.create_aks_subnet ? azurerm_subnet.aks[0].id : null
}

output "database_subnet_id" {
  description = "Database subnet ID"
  value       = var.create_database_subnet ? azurerm_subnet.database[0].id : null
}

output "nat_gateway_id" {
  description = "NAT Gateway ID"
  value       = var.enable_nat_gateway ? azurerm_nat_gateway.main[0].id : null
}

output "nat_public_ip" {
  description = "NAT Gateway public IP"
  value       = var.enable_nat_gateway ? azurerm_public_ip.nat[0].ip_address : null
}

output "public_nsg_id" {
  description = "Public NSG ID"
  value       = azurerm_network_security_group.public.id
}

output "private_nsg_id" {
  description = "Private NSG ID"
  value       = azurerm_network_security_group.private.id
}

output "private_dns_zone_ids" {
  description = "Private DNS zone IDs"
  value       = { for k, v in azurerm_private_dns_zone.main : k => v.id }
}
