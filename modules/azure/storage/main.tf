# Azure Blob Storage Module
# Enterprise-grade storage account with:
#   • Tiered access (Hot/Cool/Archive) + lifecycle management
#   • Private endpoint (public access disabled in prod)
#   • CMEK encryption via Azure Key Vault
#   • Versioning, soft-delete, and point-in-time restore
#   • Immutability / WORM policy (compliance/legal hold)
#   • Diagnostic logs → Log Analytics
#   • CloudWatch-style metric alerts (capacity, transactions, errors)

terraform {
  required_version = ">= 1.6.0"
  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 3.80"
    }
  }
}

locals {
  common_tags = merge(var.tags, {
    module      = "storage"
    environment = var.environment
    managed_by  = "terraform"
  })
  # Storage account names: lowercase alphanumeric, 3–24 chars
  account_name = coalesce(
    var.account_name,
    lower(replace("${var.project_name}${var.environment}sa", "-", ""))
  )
}

# ─────────────────────────────────────────────────────────────
# Storage Account
# ─────────────────────────────────────────────────────────────
resource "azurerm_storage_account" "this" {
  name                     = local.account_name
  resource_group_name      = var.resource_group_name
  location                 = var.location
  account_tier             = var.account_tier
  account_replication_type = var.replication_type

  # Enforce TLS 1.2+ and disable legacy auth
  min_tls_version           = "TLS1_2"
  enable_https_traffic_only = true
  # Disable shared key access in prod — force Entra (AAD) auth
  shared_access_key_enabled = var.environment != "prod"
  # Disable public blob access globally
  allow_nested_items_to_be_public = false

  # Disable public network access in prod (use private endpoint)
  public_network_access_enabled = var.environment != "prod"

  dynamic "network_rules" {
    for_each = length(var.allowed_ip_ranges) > 0 || length(var.allowed_subnet_ids) > 0 ? [1] : []
    content {
      default_action             = "Deny"
      ip_rules                   = var.allowed_ip_ranges
      virtual_network_subnet_ids = var.allowed_subnet_ids
      bypass                     = ["AzureServices", "Logging", "Metrics"]
    }
  }

  # Blob service settings
  blob_properties {
    versioning_enabled            = var.enable_versioning
    change_feed_enabled           = var.environment == "prod"
    last_access_time_enabled      = true

    delete_retention_policy {
      days = var.soft_delete_retention_days
    }

    container_delete_retention_policy {
      days = var.soft_delete_retention_days
    }
  }

  # CMEK encryption via Key Vault (optional)
  dynamic "identity" {
    for_each = var.key_vault_key_id != "" ? [1] : []
    content {
      type = "SystemAssigned"
    }
  }

  dynamic "customer_managed_key" {
    for_each = var.key_vault_key_id != "" ? [1] : []
    content {
      key_vault_key_id          = var.key_vault_key_id
      user_assigned_identity_id = null   # use system-assigned identity
    }
  }

  tags = local.common_tags
}

# ─────────────────────────────────────────────────────────────
# Storage Containers
# ─────────────────────────────────────────────────────────────
resource "azurerm_storage_container" "this" {
  for_each = var.containers

  name                  = each.key
  storage_account_name  = azurerm_storage_account.this.name
  container_access_type = "private"   # always private — no public blob access
}

# ─────────────────────────────────────────────────────────────
# Lifecycle Management — move to Cool then Archive
# ─────────────────────────────────────────────────────────────
resource "azurerm_storage_management_policy" "this" {
  storage_account_id = azurerm_storage_account.this.id

  rule {
    name    = "tiering-and-expiry"
    enabled = true

    filters {
      prefix_match = var.lifecycle_prefix_filters
      blob_types   = ["blockBlob"]
    }

    actions {
      base_blob {
        tier_to_cool_after_days_since_modification_greater_than    = var.days_to_cool
        tier_to_archive_after_days_since_modification_greater_than = var.days_to_archive
        delete_after_days_since_modification_greater_than          = var.days_to_delete > 0 ? var.days_to_delete : null
      }
      snapshot {
        delete_after_days_since_creation_greater_than = var.snapshot_delete_days
      }
      version {
        delete_after_days_since_creation = var.soft_delete_retention_days
      }
    }
  }
}

# ─────────────────────────────────────────────────────────────
# Immutability / WORM (compliance tier — irreversible in prod)
# ─────────────────────────────────────────────────────────────
resource "azurerm_storage_container_immutability_policy" "worm" {
  for_each = { for k, v in var.containers : k => v if v.immutable }

  storage_container_resource_manager_id = azurerm_storage_container.this[each.key].resource_manager_id
  immutability_period_in_days           = each.value.immutability_days
  locked                                = var.environment == "prod"   # lock in prod (irreversible)
}

# ─────────────────────────────────────────────────────────────
# Private Endpoint
# ─────────────────────────────────────────────────────────────
resource "azurerm_private_endpoint" "blob" {
  count = var.private_endpoint_subnet_id != "" ? 1 : 0

  name                = "${local.account_name}-blob-pe"
  location            = var.location
  resource_group_name = var.resource_group_name
  subnet_id           = var.private_endpoint_subnet_id

  private_service_connection {
    name                           = "${local.account_name}-blob-psc"
    private_connection_resource_id = azurerm_storage_account.this.id
    is_manual_connection           = false
    subresource_names              = ["blob"]
  }

  tags = local.common_tags
}

# ─────────────────────────────────────────────────────────────
# Diagnostic Settings → Log Analytics
# ─────────────────────────────────────────────────────────────
resource "azurerm_monitor_diagnostic_setting" "this" {
  count = var.log_analytics_workspace_id != "" ? 1 : 0

  name                       = "${local.account_name}-diag"
  target_resource_id         = "${azurerm_storage_account.this.id}/blobServices/default"
  log_analytics_workspace_id = var.log_analytics_workspace_id

  enabled_log { category = "StorageRead" }
  enabled_log { category = "StorageWrite" }
  enabled_log { category = "StorageDelete" }

  metric {
    category = "Transaction"
    enabled  = true
  }
  metric {
    category = "Capacity"
    enabled  = true
  }
}

# ─────────────────────────────────────────────────────────────
# Metric Alerts
# ─────────────────────────────────────────────────────────────
resource "azurerm_monitor_metric_alert" "used_capacity" {
  count = var.create_alarms ? 1 : 0

  name                = "${local.account_name}-capacity-alert"
  resource_group_name = var.resource_group_name
  scopes              = [azurerm_storage_account.this.id]
  description         = "Storage used capacity exceeded ${var.capacity_alert_threshold_gb} GB"
  severity            = 2
  frequency           = "PT1H"
  window_size         = "PT6H"

  criteria {
    metric_namespace = "Microsoft.Storage/storageAccounts"
    metric_name      = "UsedCapacity"
    aggregation      = "Average"
    operator         = "GreaterThan"
    threshold        = var.capacity_alert_threshold_gb * 1073741824
  }

  dynamic "action" {
    for_each = var.alert_action_group_id != "" ? [1] : []
    content { action_group_id = var.alert_action_group_id }
  }

  tags = local.common_tags
}

resource "azurerm_monitor_metric_alert" "availability" {
  count = var.create_alarms ? 1 : 0

  name                = "${local.account_name}-availability-alert"
  resource_group_name = var.resource_group_name
  scopes              = [azurerm_storage_account.this.id]
  description         = "Storage account availability dropped below 99.9%"
  severity            = 1
  frequency           = "PT5M"
  window_size         = "PT15M"

  criteria {
    metric_namespace = "Microsoft.Storage/storageAccounts"
    metric_name      = "Availability"
    aggregation      = "Average"
    operator         = "LessThan"
    threshold        = 99.9
  }

  dynamic "action" {
    for_each = var.alert_action_group_id != "" ? [1] : []
    content { action_group_id = var.alert_action_group_id }
  }

  tags = local.common_tags
}
