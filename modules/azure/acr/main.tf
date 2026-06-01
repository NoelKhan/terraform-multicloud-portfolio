# Azure Container Registry (ACR) Module
# Production-ready private registry with:
#   • Premium SKU (private link, geo-replication, content trust)
#   • Private endpoint (no public traffic in prod)
#   • Geo-replication to secondary region (prod)
#   • Retention policy for untagged images
#   • RBAC (AcrPull for workloads, AcrPush for pipelines)
#   • Azure Monitor diagnostic logs + metric alerts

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
    module      = "acr"
    environment = var.environment
    managed_by  = "terraform"
  })
  # ACR names: globally unique, alphanumeric only, 5–50 chars
  acr_name = coalesce(
    var.registry_name,
    lower(replace("${var.project_name}${var.environment}", "-", ""))
  )
}

# ─────────────────────────────────────────────────────────────
# Container Registry
# ─────────────────────────────────────────────────────────────
resource "azurerm_container_registry" "this" {
  name                = local.acr_name
  resource_group_name = var.resource_group_name
  location            = var.location
  sku                 = var.sku

  # Use Azure RBAC (Entra) – disable legacy admin credentials
  admin_enabled = false

  # Zone redundancy – only available for Premium SKU
  zone_redundancy_enabled = var.sku == "Premium" && var.environment == "prod"

  # Disable public network access in prod (use private endpoint)
  public_network_access_enabled = var.environment != "prod"
  network_rule_bypass_option    = "AzureServices"

  dynamic "network_rule_set" {
    for_each = length(var.allowed_ip_ranges) > 0 ? [1] : []
    content {
      default_action = "Deny"
      dynamic "ip_rule" {
        for_each = var.allowed_ip_ranges
        content {
          action   = "Allow"
          ip_range = ip_rule.value
        }
      }
    }
  }

  # Quarantine policy: flag suspicious images before they can be pulled
  quarantine_policy_enabled = false

  # Retain untagged manifests for N days then delete
  retention_policy {
    days    = var.untagged_retention_days
    enabled = true
  }

  # Trust policy for Notary image signing (requires Premium + Notary v2 setup)
  trust_policy {
    enabled = var.enable_content_trust
  }

  tags = local.common_tags
}

# ─────────────────────────────────────────────────────────────
# Geo-Replication (Premium, prod only)
# ─────────────────────────────────────────────────────────────
resource "azurerm_container_registry_replication" "secondary" {
  count = var.sku == "Premium" && var.replication_location != "" ? 1 : 0

  name                    = replace(lower(var.replication_location), " ", "")
  container_registry_name = azurerm_container_registry.this.name
  resource_group_name     = var.resource_group_name
  location                = var.replication_location

  zone_redundancy_enabled = var.environment == "prod"

  tags = local.common_tags
}

# ─────────────────────────────────────────────────────────────
# Private Endpoint (prod — deny public access)
# ─────────────────────────────────────────────────────────────
resource "azurerm_private_endpoint" "this" {
  count = var.private_endpoint_subnet_id != "" ? 1 : 0

  name                = "${local.acr_name}-pe"
  location            = var.location
  resource_group_name = var.resource_group_name
  subnet_id           = var.private_endpoint_subnet_id

  private_service_connection {
    name                           = "${local.acr_name}-psc"
    private_connection_resource_id = azurerm_container_registry.this.id
    is_manual_connection           = false
    subresource_names              = ["registry"]
  }

  tags = local.common_tags
}

# ─────────────────────────────────────────────────────────────
# RBAC — AcrPull for Kubernetes workloads
# ─────────────────────────────────────────────────────────────
resource "azurerm_role_assignment" "pull" {
  for_each = toset(var.pull_principal_ids)

  scope                = azurerm_container_registry.this.id
  role_definition_name = "AcrPull"
  principal_id         = each.value
}

# RBAC — AcrPush for CI/CD pipelines
resource "azurerm_role_assignment" "push" {
  for_each = toset(var.push_principal_ids)

  scope                = azurerm_container_registry.this.id
  role_definition_name = "AcrPush"
  principal_id         = each.value
}

# ─────────────────────────────────────────────────────────────
# Diagnostic Settings → Log Analytics
# ─────────────────────────────────────────────────────────────
resource "azurerm_monitor_diagnostic_setting" "this" {
  count = var.log_analytics_workspace_id != "" ? 1 : 0

  name                       = "${local.acr_name}-diag"
  target_resource_id         = azurerm_container_registry.this.id
  log_analytics_workspace_id = var.log_analytics_workspace_id

  enabled_log { category = "ContainerRegistryRepositoryEvents" }
  enabled_log { category = "ContainerRegistryLoginEvents" }

  metric {
    category = "AllMetrics"
    enabled  = true
  }
}

# ─────────────────────────────────────────────────────────────
# Metric Alerts
# ─────────────────────────────────────────────────────────────
resource "azurerm_monitor_metric_alert" "storage" {
  count               = var.create_alarms ? 1 : 0
  name                = "${local.acr_name}-storage-alert"
  resource_group_name = var.resource_group_name
  scopes              = [azurerm_container_registry.this.id]
  description         = "ACR storage usage exceeds ${var.storage_alert_threshold_gb} GB"
  severity            = 2   # Warning
  frequency           = "PT1H"
  window_size         = "PT6H"

  criteria {
    metric_namespace = "Microsoft.ContainerRegistry/registries"
    metric_name      = "StorageUsed"
    aggregation      = "Average"
    operator         = "GreaterThan"
    threshold        = var.storage_alert_threshold_gb * 1073741824   # bytes
  }

  dynamic "action" {
    for_each = var.alert_action_group_id != "" ? [1] : []
    content {
      action_group_id = var.alert_action_group_id
    }
  }

  tags = local.common_tags
}

resource "azurerm_monitor_metric_alert" "failed_pulls" {
  count               = var.create_alarms ? 1 : 0
  name                = "${local.acr_name}-failed-pulls-alert"
  resource_group_name = var.resource_group_name
  scopes              = [azurerm_container_registry.this.id]
  description         = "ACR run failures (failed pull/push/build)"
  severity            = 1   # Error
  frequency           = "PT5M"
  window_size         = "PT15M"

  criteria {
    metric_namespace = "Microsoft.ContainerRegistry/registries"
    metric_name      = "RunDuration"
    aggregation      = "Count"
    operator         = "GreaterThan"
    threshold        = var.failed_run_alarm_threshold
  }

  dynamic "action" {
    for_each = var.alert_action_group_id != "" ? [1] : []
    content {
      action_group_id = var.alert_action_group_id
    }
  }

  tags = local.common_tags
}
