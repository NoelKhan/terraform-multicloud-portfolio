output "vault_id"                { value = azurerm_key_vault.this.id }
output "vault_name"              { value = azurerm_key_vault.this.name }
output "vault_uri"               { value = azurerm_key_vault.this.vault_uri }
output "private_endpoint_ip"     { value = var.private_endpoint_subnet_id != null ? azurerm_private_endpoint.kv[0].private_service_connection[0].private_ip_address : null }
output "key_ids"                 { value = { for k, v in azurerm_key_vault_key.cmk : k => v.id } }
output "key_versions"            { value = { for k, v in azurerm_key_vault_key.cmk : k => v.version } }
output "secret_ids"              { value = { for k, v in azurerm_key_vault_secret.secrets : k => v.id } }
output "certificate_ids"         { value = { for k, v in azurerm_key_vault_certificate.certificates : k => v.id } }
output "certificate_thumbprints" { value = { for k, v in azurerm_key_vault_certificate.certificates : k => v.thumbprint } }
