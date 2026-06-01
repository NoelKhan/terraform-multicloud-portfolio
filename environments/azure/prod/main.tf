# Azure Production Environment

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

  backend "azurerm" {
    resource_group_name  = "terraform-state-rg"
    storage_account_name = "tfstateportfolioprod"
    container_name       = "tfstate"
    key                  = "azure/prod/terraform.tfstate"
  }
}

provider "azurerm" {
  features {
    key_vault {
      purge_soft_delete_on_destroy    = false
      recover_soft_deleted_key_vaults = true
    }
    resource_group {
      prevent_deletion_if_contains_resources = true  # Prod: block accidental RG delete
    }
  }

  subscription_id = var.subscription_id
}

provider "azuread" {}

locals {
  environment = "prod"
  location    = var.location
  name_prefix = "${var.project_name}-${local.environment}"

  common_tags = {
    Environment = local.environment
    Project     = var.project_name
    ManagedBy   = "terraform"
    Owner       = "platform-team"
    CostCenter  = var.cost_center
  }
}

# ─────────────────────────────────────────────────────────────────────────────
# Resource Group
# ─────────────────────────────────────────────────────────────────────────────

resource "azurerm_resource_group" "main" {
  name     = "${local.name_prefix}-rg"
  location = local.location
  tags     = local.common_tags
}

resource "azurerm_resource_group" "dr" {
  name     = "${local.name_prefix}-dr-rg"
  location = var.dr_location   # Separate region for DR
  tags     = local.common_tags
}

# ─────────────────────────────────────────────────────────────────────────────
# Virtual Network — Production (larger CIDRs for scale)
# ─────────────────────────────────────────────────────────────────────────────

module "vnet" {
  source = "../../../modules/azure/vnet"

  name                = local.name_prefix
  environment         = local.environment
  location            = local.location
  resource_group_name = azurerm_resource_group.main.name

  vnet_cidr           = "10.2.0.0/14"     # /14 = 262k IPs total
  aks_subnet_cidr     = "10.2.0.0/20"     # /20 = 4094 IPs for pods
  appgw_subnet_cidr   = "10.2.16.0/24"
  private_subnet_cidr = "10.2.17.0/24"

  enable_ddos_protection = true   # Production: DDoS Standard enabled

  tags = local.common_tags
}

# ─────────────────────────────────────────────────────────────────────────────
# AKS Cluster — Production (HA, multi-AZ)
# ─────────────────────────────────────────────────────────────────────────────

module "aks" {
  source = "../../../modules/azure/aks"

  name                = "${local.name_prefix}-aks"
  environment         = local.environment
  location            = local.location
  resource_group_name = azurerm_resource_group.main.name
  dns_prefix          = "${local.name_prefix}-aks"

  kubernetes_version = var.kubernetes_version
  subnet_id          = module.vnet.aks_subnet_id

  # Production node pool — multi-AZ, auto-scaling
  default_node_pool_vm_size             = "Standard_D4s_v3"
  default_node_pool_node_count          = 3
  default_node_pool_enable_autoscaling  = true
  default_node_pool_min_count           = 3    # Always 3 nodes min for HA
  default_node_pool_max_count           = 20
  default_node_pool_os_disk_size        = 128
  default_node_pool_os_disk_type        = "Managed"   # Premium SSD
  availability_zones                    = ["1", "2", "3"]

  network_plugin = "azure"
  network_policy = "calico"

  enable_azure_rbac      = true
  admin_group_object_ids = var.aks_admin_group_ids

  tags = local.common_tags

  depends_on = [module.vnet]
}

# ─────────────────────────────────────────────────────────────────────────────
# Key Vault — Production (private endpoint, no public access)
# ─────────────────────────────────────────────────────────────────────────────

data "azurerm_client_config" "current" {}

resource "azurerm_key_vault" "main" {
  name                        = "${local.name_prefix}-kv"
  location                    = local.location
  resource_group_name         = azurerm_resource_group.main.name
  tenant_id                   = data.azurerm_client_config.current.tenant_id
  sku_name                    = "premium"   # Prod: HSM-backed keys
  soft_delete_retention_days  = 90
  purge_protection_enabled    = true        # Cannot be disabled once enabled

  network_acls {
    default_action = "Deny"        # Prod: deny by default
    bypass         = "AzureServices"
    # Add specific IP ranges or virtual network rules as needed
  }

  tags = local.common_tags
}

resource "azurerm_key_vault_access_policy" "terraform" {
  key_vault_id = azurerm_key_vault.main.id
  tenant_id    = data.azurerm_client_config.current.tenant_id
  object_id    = data.azurerm_client_config.current.object_id

  secret_permissions = ["Get", "List", "Set", "Delete", "Recover", "Backup", "Restore"]
  key_permissions    = ["Get", "List", "Create", "Delete", "Update", "Import", "Encrypt", "Decrypt", "WrapKey", "UnwrapKey"]
}

# ─────────────────────────────────────────────────────────────────────────────
# Container Registry — Production (Premium with geo-replication)
# ─────────────────────────────────────────────────────────────────────────────

resource "azurerm_container_registry" "main" {
  name                     = replace("${local.name_prefix}acr", "-", "")
  resource_group_name      = azurerm_resource_group.main.name
  location                 = local.location
  sku                      = "Premium"
  admin_enabled            = false
  zone_redundancy_enabled  = true   # Prod: zone-redundant

  georeplications {
    location                  = var.dr_location
    zone_redundancy_enabled   = true
    regional_endpoint_enabled = true
  }

  network_rule_set {
    default_action = "Deny"
    ip_rule {
      action   = "Allow"
      ip_range = "0.0.0.0/0"   # Replace with corporate IP ranges
    }
  }

  tags = local.common_tags
}

resource "azurerm_role_assignment" "aks_acr_pull" {
  principal_id                     = module.aks.kubelet_identity_object_id
  role_definition_name             = "AcrPull"
  scope                            = azurerm_container_registry.main.id
  skip_service_principal_aad_check = true
}

# ─────────────────────────────────────────────────────────────────────────────
# Azure Monitor — Production (longer retention, alerts)
# ─────────────────────────────────────────────────────────────────────────────

resource "azurerm_log_analytics_workspace" "main" {
  name                = "${local.name_prefix}-logs"
  location            = local.location
  resource_group_name = azurerm_resource_group.main.name
  sku                 = "PerGB2018"
  retention_in_days   = 90   # Prod: 90-day retention

  tags = local.common_tags
}

resource "azurerm_monitor_action_group" "critical" {
  name                = "${local.name_prefix}-critical-ag"
  resource_group_name = azurerm_resource_group.main.name
  short_name          = "critical"

  dynamic "email_receiver" {
    for_each = var.alert_email_addresses
    content {
      name          = "email-${email_receiver.key}"
      email_address = email_receiver.value
    }
  }

  tags = local.common_tags
}

resource "azurerm_monitor_metric_alert" "aks_cpu" {
  name                = "${local.name_prefix}-aks-cpu-alert"
  resource_group_name = azurerm_resource_group.main.name
  scopes              = [module.aks.cluster_id]
  description         = "AKS node CPU usage > 85%"
  severity            = 2   # Warning
  frequency           = "PT5M"
  window_size         = "PT15M"

  criteria {
    metric_namespace = "Microsoft.ContainerService/managedClusters"
    metric_name      = "node_cpu_usage_percentage"
    aggregation      = "Average"
    operator         = "GreaterThan"
    threshold        = 85
  }

  action {
    action_group_id = azurerm_monitor_action_group.critical.id
  }
}
