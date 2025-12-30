# Terraform Azure Modules
# Reusable Azure infrastructure modules

# ============================================
# AZURE VNET MODULE
# ============================================
# modules/azure-vnet/main.tf

variable "vnet_name" {
  type = string
}

variable "resource_group_name" {
  type = string
}

variable "location" {
  type = string
}

variable "address_space" {
  type = list(string)
}

variable "azure_subnets" {
  type = list(object({
    name             = string
    address_prefixes = list(string)
    service_endpoints = list(string)
    delegations = list(object({
      name         = string
      service_name = string
      actions      = list(string)
    }))
  }))
  default = []
}

variable "azure_tags" {
  type    = map(string)
  default = {}
}

resource "azurerm_virtual_network" "this" {
  name                = var.vnet_name
  location            = var.location
  resource_group_name = var.resource_group_name
  address_space       = var.address_space

  tags = var.azure_tags
}

resource "azurerm_subnet" "this" {
  for_each = { for subnet in var.azure_subnets : subnet.name => subnet }

  name                 = each.value.name
  resource_group_name  = var.resource_group_name
  virtual_network_name = azurerm_virtual_network.this.name
  address_prefixes     = each.value.address_prefixes
  service_endpoints    = each.value.service_endpoints

  dynamic "delegation" {
    for_each = each.value.delegations
    content {
      name = delegation.value.name
      service_delegation {
        name    = delegation.value.service_name
        actions = delegation.value.actions
      }
    }
  }
}

resource "azurerm_network_security_group" "this" {
  name                = "${var.vnet_name}-nsg"
  location            = var.location
  resource_group_name = var.resource_group_name

  security_rule {
    name                       = "AllowSSH"
    priority                   = 100
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*"
    destination_port_range     = "22"
    source_address_prefix      = "*"
    destination_address_prefix = "*"
  }

  security_rule {
    name                       = "AllowHTTPS"
    priority                   = 110
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*"
    destination_port_range     = "443"
    source_address_prefix      = "*"
    destination_address_prefix = "*"
  }

  tags = var.azure_tags
}

resource "azurerm_nat_gateway" "this" {
  name                = "${var.vnet_name}-nat"
  location            = var.location
  resource_group_name = var.resource_group_name
  sku_name            = "Standard"

  tags = var.azure_tags
}

resource "azurerm_public_ip" "nat" {
  name                = "${var.vnet_name}-nat-ip"
  location            = var.location
  resource_group_name = var.resource_group_name
  allocation_method   = "Static"
  sku                 = "Standard"

  tags = var.azure_tags
}

resource "azurerm_nat_gateway_public_ip_association" "this" {
  nat_gateway_id       = azurerm_nat_gateway.this.id
  public_ip_address_id = azurerm_public_ip.nat.id
}

output "vnet_id" {
  value = azurerm_virtual_network.this.id
}

output "vnet_name" {
  value = azurerm_virtual_network.this.name
}

output "azure_subnet_ids" {
  value = { for k, v in azurerm_subnet.this : k => v.id }
}

# ============================================
# AKS MODULE
# ============================================
# modules/aks/main.tf

variable "aks_cluster_name" {
  type = string
}

variable "kubernetes_version" {
  type    = string
  default = "1.28"
}

variable "dns_prefix" {
  type = string
}

variable "aks_vnet_subnet_id" {
  type = string
}

variable "aks_node_pools" {
  type = map(object({
    vm_size    = string
    node_count = number
    min_count  = number
    max_count  = number
    os_disk_size_gb = number
    labels     = map(string)
    taints     = list(string)
  }))
  default = {}
}

resource "azurerm_kubernetes_cluster" "this" {
  name                = var.aks_cluster_name
  location            = var.location
  resource_group_name = var.resource_group_name
  dns_prefix          = var.dns_prefix
  kubernetes_version  = var.kubernetes_version

  default_node_pool {
    name                = "system"
    node_count          = 1
    vm_size             = "Standard_D2s_v3"
    vnet_subnet_id      = var.aks_vnet_subnet_id
    enable_auto_scaling = true
    min_count           = 1
    max_count           = 3
    os_disk_size_gb     = 50
    type                = "VirtualMachineScaleSets"
  }

  identity {
    type = "SystemAssigned"
  }

  network_profile {
    network_plugin    = "azure"
    network_policy    = "azure"
    load_balancer_sku = "standard"
    service_cidr      = "10.100.0.0/16"
    dns_service_ip    = "10.100.0.10"
  }

  oms_agent {
    log_analytics_workspace_id = azurerm_log_analytics_workspace.aks.id
  }

  azure_policy_enabled = true

  key_vault_secrets_provider {
    secret_rotation_enabled = true
  }

  tags = var.azure_tags
}

resource "azurerm_kubernetes_cluster_node_pool" "this" {
  for_each = var.aks_node_pools

  name                  = each.key
  kubernetes_cluster_id = azurerm_kubernetes_cluster.this.id
  vm_size               = each.value.vm_size
  node_count            = each.value.node_count
  enable_auto_scaling   = true
  min_count             = each.value.min_count
  max_count             = each.value.max_count
  os_disk_size_gb       = each.value.os_disk_size_gb
  vnet_subnet_id        = var.aks_vnet_subnet_id

  node_labels = each.value.labels
  node_taints = each.value.taints

  tags = var.azure_tags
}

resource "azurerm_log_analytics_workspace" "aks" {
  name                = "${var.aks_cluster_name}-logs"
  location            = var.location
  resource_group_name = var.resource_group_name
  sku                 = "PerGB2018"
  retention_in_days   = 30

  tags = var.azure_tags
}

output "kube_config" {
  value     = azurerm_kubernetes_cluster.this.kube_config_raw
  sensitive = true
}

output "aks_cluster_id" {
  value = azurerm_kubernetes_cluster.this.id
}

output "aks_cluster_identity" {
  value = azurerm_kubernetes_cluster.this.identity[0].principal_id
}

# ============================================
# AZURE SQL MODULE
# ============================================
# modules/azure-sql/main.tf

variable "sql_server_name" {
  type = string
}

variable "sql_admin_login" {
  type = string
}

variable "sql_admin_password" {
  type      = string
  sensitive = true
}

variable "azure_sql_databases" {
  type = list(object({
    name     = string
    sku_name = string
    max_size_gb = number
  }))
  default = []
}

variable "sql_firewall_rules" {
  type = list(object({
    name             = string
    start_ip_address = string
    end_ip_address   = string
  }))
  default = []
}

resource "azurerm_mssql_server" "this" {
  name                         = var.sql_server_name
  resource_group_name          = var.resource_group_name
  location                     = var.location
  version                      = "12.0"
  administrator_login          = var.sql_admin_login
  administrator_login_password = var.sql_admin_password
  minimum_tls_version          = "1.2"

  azuread_administrator {
    login_username = "AzureAD Admin"
    object_id      = data.azurerm_client_config.current.object_id
  }

  tags = var.azure_tags
}

data "azurerm_client_config" "current" {}

resource "azurerm_mssql_database" "this" {
  for_each = { for db in var.azure_sql_databases : db.name => db }

  name         = each.value.name
  server_id    = azurerm_mssql_server.this.id
  sku_name     = each.value.sku_name
  max_size_gb  = each.value.max_size_gb
  collation    = "SQL_Latin1_General_CP1_CI_AS"

  short_term_retention_policy {
    retention_days = 7
  }

  long_term_retention_policy {
    weekly_retention  = "P1W"
    monthly_retention = "P1M"
    yearly_retention  = "P1Y"
    week_of_year      = 1
  }

  tags = var.azure_tags
}

resource "azurerm_mssql_firewall_rule" "this" {
  for_each = { for rule in var.sql_firewall_rules : rule.name => rule }

  name             = each.value.name
  server_id        = azurerm_mssql_server.this.id
  start_ip_address = each.value.start_ip_address
  end_ip_address   = each.value.end_ip_address
}

resource "azurerm_mssql_server_transparent_data_encryption" "this" {
  server_id = azurerm_mssql_server.this.id
}

output "sql_server_fqdn" {
  value = azurerm_mssql_server.this.fully_qualified_domain_name
}

output "sql_server_id" {
  value = azurerm_mssql_server.this.id
}

# ============================================
# AZURE STORAGE MODULE
# ============================================
# modules/azure-storage/main.tf

variable "storage_account_name" {
  type = string
}

variable "account_tier" {
  type    = string
  default = "Standard"
}

variable "account_replication_type" {
  type    = string
  default = "LRS"
}

variable "containers" {
  type = list(object({
    name                  = string
    container_access_type = string
  }))
  default = []
}

variable "file_shares" {
  type = list(object({
    name  = string
    quota = number
  }))
  default = []
}

resource "azurerm_storage_account" "this" {
  name                     = var.storage_account_name
  resource_group_name      = var.resource_group_name
  location                 = var.location
  account_tier             = var.account_tier
  account_replication_type = var.account_replication_type

  enable_https_traffic_only       = true
  min_tls_version                 = "TLS1_2"
  allow_nested_items_to_be_public = false

  blob_properties {
    versioning_enabled = true
    delete_retention_policy {
      days = 7
    }
    container_delete_retention_policy {
      days = 7
    }
  }

  network_rules {
    default_action = "Deny"
    bypass         = ["AzureServices"]
  }

  tags = var.azure_tags
}

resource "azurerm_storage_container" "this" {
  for_each = { for container in var.containers : container.name => container }

  name                  = each.value.name
  storage_account_name  = azurerm_storage_account.this.name
  container_access_type = each.value.container_access_type
}

resource "azurerm_storage_share" "this" {
  for_each = { for share in var.file_shares : share.name => share }

  name                 = each.value.name
  storage_account_name = azurerm_storage_account.this.name
  quota                = each.value.quota
}

output "storage_account_id" {
  value = azurerm_storage_account.this.id
}

output "primary_blob_endpoint" {
  value = azurerm_storage_account.this.primary_blob_endpoint
}

output "primary_access_key" {
  value     = azurerm_storage_account.this.primary_access_key
  sensitive = true
}

# ============================================
# AZURE FUNCTION APP MODULE
# ============================================
# modules/azure-function/main.tf

variable "azure_function_name" {
  type = string
}

variable "function_storage_account_name" {
  type = string
}

variable "function_storage_account_access_key" {
  type      = string
  sensitive = true
}

variable "app_service_plan_id" {
  type = string
}

variable "azure_runtime" {
  type    = string
  default = "node"
}

variable "azure_runtime_version" {
  type    = string
  default = "18"
}

variable "app_settings" {
  type    = map(string)
  default = {}
}

resource "azurerm_linux_function_app" "this" {
  name                       = var.azure_function_name
  resource_group_name        = var.resource_group_name
  location                   = var.location
  service_plan_id            = var.app_service_plan_id
  storage_account_name       = var.function_storage_account_name
  storage_account_access_key = var.function_storage_account_access_key

  https_only = true

  site_config {
    application_stack {
      node_version = var.azure_runtime == "node" ? var.azure_runtime_version : null
    }
    cors {
      allowed_origins = ["*"]
    }
    application_insights_connection_string = azurerm_application_insights.function.connection_string
    application_insights_key               = azurerm_application_insights.function.instrumentation_key
  }

  app_settings = merge(var.app_settings, {
    "FUNCTIONS_WORKER_RUNTIME" = var.azure_runtime
  })

  identity {
    type = "SystemAssigned"
  }

  tags = var.azure_tags
}

resource "azurerm_application_insights" "function" {
  name                = "${var.azure_function_name}-insights"
  location            = var.location
  resource_group_name = var.resource_group_name
  application_type    = "web"

  tags = var.azure_tags
}

output "function_app_url" {
  value = "https://${azurerm_linux_function_app.this.default_hostname}"
}

output "function_app_identity" {
  value = azurerm_linux_function_app.this.identity[0].principal_id
}

# ============================================
# KEY VAULT MODULE
# ============================================
# modules/key-vault/main.tf

variable "key_vault_name" {
  type = string
}

variable "sku_name" {
  type    = string
  default = "standard"
}

variable "soft_delete_retention_days" {
  type    = number
  default = 7
}

variable "access_policies" {
  type = list(object({
    object_id               = string
    secret_permissions      = list(string)
    key_permissions         = list(string)
    certificate_permissions = list(string)
  }))
  default = []
}

resource "azurerm_key_vault" "this" {
  name                        = var.key_vault_name
  location                    = var.location
  resource_group_name         = var.resource_group_name
  tenant_id                   = data.azurerm_client_config.current.tenant_id
  sku_name                    = var.sku_name
  soft_delete_retention_days  = var.soft_delete_retention_days
  purge_protection_enabled    = true
  enable_rbac_authorization   = true

  network_acls {
    default_action = "Deny"
    bypass         = "AzureServices"
  }

  tags = var.azure_tags
}

resource "azurerm_key_vault_access_policy" "this" {
  for_each = { for policy in var.access_policies : policy.object_id => policy }

  key_vault_id = azurerm_key_vault.this.id
  tenant_id    = data.azurerm_client_config.current.tenant_id
  object_id    = each.value.object_id

  secret_permissions      = each.value.secret_permissions
  key_permissions         = each.value.key_permissions
  certificate_permissions = each.value.certificate_permissions
}

output "key_vault_id" {
  value = azurerm_key_vault.this.id
}

output "key_vault_uri" {
  value = azurerm_key_vault.this.vault_uri
}

# ============================================
# SERVICE BUS MODULE
# ============================================
# modules/service-bus/main.tf

variable "namespace_name" {
  type = string
}

variable "service_bus_sku" {
  type    = string
  default = "Standard"
}

variable "queues" {
  type = list(object({
    name                                    = string
    max_size_in_megabytes                   = number
    default_message_ttl                     = string
    dead_lettering_on_message_expiration    = bool
    max_delivery_count                      = number
  }))
  default = []
}

variable "topics" {
  type = list(object({
    name                = string
    max_size_in_megabytes = number
    default_message_ttl = string
    subscriptions = list(object({
      name               = string
      max_delivery_count = number
      forward_to         = string
    }))
  }))
  default = []
}

resource "azurerm_servicebus_namespace" "this" {
  name                = var.namespace_name
  location            = var.location
  resource_group_name = var.resource_group_name
  sku                 = var.service_bus_sku

  tags = var.azure_tags
}

resource "azurerm_servicebus_queue" "this" {
  for_each = { for queue in var.queues : queue.name => queue }

  name                = each.value.name
  namespace_id        = azurerm_servicebus_namespace.this.id

  max_size_in_megabytes                = each.value.max_size_in_megabytes
  default_message_ttl                  = each.value.default_message_ttl
  dead_lettering_on_message_expiration = each.value.dead_lettering_on_message_expiration
  max_delivery_count                   = each.value.max_delivery_count
}

resource "azurerm_servicebus_topic" "this" {
  for_each = { for topic in var.topics : topic.name => topic }

  name                = each.value.name
  namespace_id        = azurerm_servicebus_namespace.this.id

  max_size_in_megabytes = each.value.max_size_in_megabytes
  default_message_ttl   = each.value.default_message_ttl
}

output "namespace_id" {
  value = azurerm_servicebus_namespace.this.id
}

output "primary_connection_string" {
  value     = azurerm_servicebus_namespace.this.default_primary_connection_string
  sensitive = true
}
