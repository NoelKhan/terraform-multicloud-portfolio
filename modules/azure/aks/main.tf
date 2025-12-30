# Azure AKS Module
# Production-ready Kubernetes with Azure CNI and AAD integration

terraform {
  required_version = ">= 1.6.0"
  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 3.80"
    }
    azuread = {
      source  = "hashicorp/azuread"
      version = "~> 2.45"
    }
  }
}

locals {
  cluster_name = "${var.name}-aks"
  common_tags = merge(var.tags, {
    Module      = "aks"
    ManagedBy   = "terraform"
    Environment = var.environment
  })
}

# ============================================================================
# AKS Cluster
# ============================================================================

resource "azurerm_kubernetes_cluster" "main" {
  name                = local.cluster_name
  location            = var.location
  resource_group_name = var.resource_group_name
  dns_prefix          = var.dns_prefix != "" ? var.dns_prefix : local.cluster_name
  kubernetes_version  = var.kubernetes_version

  # Identity
  identity {
    type         = var.user_assigned_identity_id != "" ? "UserAssigned" : "SystemAssigned"
    identity_ids = var.user_assigned_identity_id != "" ? [var.user_assigned_identity_id] : null
  }

  # Default node pool
  default_node_pool {
    name                 = "system"
    vm_size              = var.default_node_pool_vm_size
    node_count           = var.default_node_pool_node_count
    min_count            = var.default_node_pool_enable_autoscaling ? var.default_node_pool_min_count : null
    max_count            = var.default_node_pool_enable_autoscaling ? var.default_node_pool_max_count : null
    auto_scaling_enabled = var.default_node_pool_enable_autoscaling
    vnet_subnet_id       = var.subnet_id
    orchestrator_version = var.kubernetes_version
    os_disk_size_gb      = var.default_node_pool_os_disk_size
    os_disk_type         = var.default_node_pool_os_disk_type
    max_pods             = var.max_pods_per_node
    zones                = var.availability_zones

    node_labels = var.default_node_pool_labels

    upgrade_settings {
      max_surge = "25%"
    }
  }

  # Network configuration
  network_profile {
    network_plugin     = var.network_plugin
    network_policy     = var.network_policy
    dns_service_ip     = var.dns_service_ip
    service_cidr       = var.service_cidr
    load_balancer_sku  = "standard"
    outbound_type      = var.outbound_type
  }

  # Azure AD integration
  dynamic "azure_active_directory_role_based_access_control" {
    for_each = var.enable_azure_rbac ? [1] : []

    content {
      azure_rbac_enabled     = true
      admin_group_object_ids = var.admin_group_object_ids
    }
  }

  # Auto-scaler profile
  dynamic "auto_scaler_profile" {
    for_each = var.default_node_pool_enable_autoscaling ? [1] : []

    content {
      balance_similar_node_groups      = true
      expander                         = "random"
      max_graceful_termination_sec     = 600
      max_node_provisioning_time       = "15m"
      max_unready_nodes                = 3
      max_unready_percentage           = 45
      new_pod_scale_up_delay           = "10s"
      scale_down_delay_after_add       = "10m"
      scale_down_delay_after_delete    = "10s"
      scale_down_delay_after_failure   = "3m"
      scan_interval                    = "10s"
      scale_down_unneeded              = "10m"
      scale_down_unready               = "20m"
      scale_down_utilization_threshold = "0.5"
      skip_nodes_with_local_storage    = false
      skip_nodes_with_system_pods      = true
    }
  }

  # Addons
  azure_policy_enabled             = var.enable_azure_policy
  http_application_routing_enabled = false
  oidc_issuer_enabled              = var.enable_workload_identity
  workload_identity_enabled        = var.enable_workload_identity

  dynamic "oms_agent" {
    for_each = var.log_analytics_workspace_id != "" ? [1] : []

    content {
      log_analytics_workspace_id = var.log_analytics_workspace_id
    }
  }

  dynamic "key_vault_secrets_provider" {
    for_each = var.enable_secrets_store_csi_driver ? [1] : []

    content {
      secret_rotation_enabled  = true
      secret_rotation_interval = "2m"
    }
  }

  # Maintenance window
  dynamic "maintenance_window" {
    for_each = var.maintenance_window != null ? [var.maintenance_window] : []

    content {
      allowed {
        day   = maintenance_window.value.day
        hours = maintenance_window.value.hours
      }
    }
  }

  # Encryption
  disk_encryption_set_id = var.disk_encryption_set_id

  # SKU
  sku_tier = var.sku_tier

  # Private cluster
  private_cluster_enabled             = var.private_cluster_enabled
  private_cluster_public_fqdn_enabled = var.private_cluster_public_fqdn_enabled
  private_dns_zone_id                 = var.private_dns_zone_id

  tags = local.common_tags

  lifecycle {
    ignore_changes = [
      default_node_pool[0].node_count
    ]
  }
}

# ============================================================================
# Additional Node Pools
# ============================================================================

resource "azurerm_kubernetes_cluster_node_pool" "additional" {
  for_each = var.additional_node_pools

  name                  = each.key
  kubernetes_cluster_id = azurerm_kubernetes_cluster.main.id
  vm_size               = each.value.vm_size
  node_count            = each.value.node_count
  min_count             = each.value.enable_autoscaling ? each.value.min_count : null
  max_count             = each.value.enable_autoscaling ? each.value.max_count : null
  auto_scaling_enabled  = each.value.enable_autoscaling
  vnet_subnet_id        = var.subnet_id
  orchestrator_version  = var.kubernetes_version
  os_disk_size_gb       = each.value.os_disk_size_gb
  os_disk_type          = each.value.os_disk_type
  max_pods              = var.max_pods_per_node
  zones                 = var.availability_zones
  mode                  = each.value.mode
  priority              = each.value.priority
  eviction_policy       = each.value.priority == "Spot" ? each.value.eviction_policy : null
  spot_max_price        = each.value.priority == "Spot" ? each.value.spot_max_price : null

  node_labels = each.value.labels
  node_taints = each.value.taints

  upgrade_settings {
    max_surge = "25%"
  }

  tags = local.common_tags

  lifecycle {
    ignore_changes = [node_count]
  }
}

# ============================================================================
# Container Registry Integration
# ============================================================================

resource "azurerm_role_assignment" "acr_pull" {
  count = var.container_registry_id != "" ? 1 : 0

  scope                = var.container_registry_id
  role_definition_name = "AcrPull"
  principal_id         = azurerm_kubernetes_cluster.main.kubelet_identity[0].object_id
}

# ============================================================================
# Key Vault Integration
# ============================================================================

resource "azurerm_role_assignment" "key_vault_secrets" {
  count = var.key_vault_id != "" && var.enable_secrets_store_csi_driver ? 1 : 0

  scope                = var.key_vault_id
  role_definition_name = "Key Vault Secrets User"
  principal_id         = azurerm_kubernetes_cluster.main.key_vault_secrets_provider[0].secret_identity[0].object_id
}

# ============================================================================
# Diagnostic Settings
# ============================================================================

resource "azurerm_monitor_diagnostic_setting" "aks" {
  count = var.log_analytics_workspace_id != "" ? 1 : 0

  name                       = "${local.cluster_name}-diagnostics"
  target_resource_id         = azurerm_kubernetes_cluster.main.id
  log_analytics_workspace_id = var.log_analytics_workspace_id

  enabled_log {
    category = "kube-apiserver"
  }

  enabled_log {
    category = "kube-controller-manager"
  }

  enabled_log {
    category = "kube-scheduler"
  }

  enabled_log {
    category = "kube-audit"
  }

  enabled_log {
    category = "cluster-autoscaler"
  }
}
