# Azure Staging Environment
# Mid-tier between dev and prod: production-config, dev-scale
# Used for integration testing, performance validation, and change pre-approval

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
    storage_account_name = "tfstateportfoliostg"
    container_name       = "tfstate"
    key                  = "azure/staging/terraform.tfstate"
  }
}

provider "azurerm" {
  features {
    key_vault {
      purge_soft_delete_on_destroy    = false
      recover_soft_deleted_key_vaults = true
    }
    resource_group {
      # Staging: block accidental deletion (like prod, unlike dev)
      prevent_deletion_if_contains_resources = true
    }
  }

  subscription_id = var.subscription_id
}

provider "azuread" {}

locals {
  environment = "staging"
  location    = var.location
  name_prefix = "${var.project_name}-${local.environment}"

  common_tags = {
    Environment = local.environment
    Project     = var.project_name
    ManagedBy   = "terraform"
    Owner       = "platform-team"
    CostCentre  = "staging"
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

# ─────────────────────────────────────────────────────────────────────────────
# Virtual Network — Staging (non-overlapping with dev 10.1.x and prod 10.2.x)
# ─────────────────────────────────────────────────────────────────────────────

module "vnet" {
  source = "../../../modules/azure/vnet"

  name                = local.name_prefix
  environment         = local.environment
  location            = local.location
  resource_group_name = azurerm_resource_group.main.name

  vnet_cidr           = "10.3.0.0/16"
  aks_subnet_cidr     = "10.3.0.0/22"     # /22 = 1022 IPs
  appgw_subnet_cidr   = "10.3.4.0/24"
  private_subnet_cidr = "10.3.5.0/24"

  # Staging: DDoS Standard enabled to mirror prod behaviour
  enable_ddos_protection = true

  tags = local.common_tags
}

# ─────────────────────────────────────────────────────────────────────────────
# AKS Cluster — Staging (multi-AZ nodes, private endpoint like prod)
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

  # Staging: 3-node pool across 3 AZs (HA topology matching prod)
  default_node_pool_vm_size             = "Standard_D2s_v3"   # half of prod D4s
  default_node_pool_node_count          = 3
  default_node_pool_enable_autoscaling  = true
  default_node_pool_min_count           = 2
  default_node_pool_max_count           = 10
  default_node_pool_os_disk_size        = 80
  availability_zones                    = ["1", "2", "3"]

  network_plugin = "azure"
  network_policy = "calico"

  enable_azure_rbac      = true
  admin_group_object_ids = var.aks_admin_group_ids

  tags = local.common_tags

  depends_on = [module.vnet]
}

# ─────────────────────────────────────────────────────────────────────────────
# Key Vault — Staging (RBAC auth + soft-delete, mirrors prod posture)
# ─────────────────────────────────────────────────────────────────────────────

data "azurerm_client_config" "current" {}

resource "azurerm_key_vault" "main" {
  name                        = "${local.name_prefix}-kv"
  location                    = local.location
  resource_group_name         = azurerm_resource_group.main.name
  tenant_id                   = data.azurerm_client_config.current.tenant_id
  sku_name                    = "standard"
  soft_delete_retention_days  = 30
  purge_protection_enabled    = true   # Mirrors prod; no accidental purge

  enable_rbac_authorization = true   # Modern RBAC auth (not access policies)

  network_acls {
    default_action = "Deny"
    bypass         = "AzureServices"
  }

  tags = local.common_tags
}

# Grant deploying identity access via RBAC
resource "azurerm_role_assignment" "kv_secrets_officer" {
  scope                = azurerm_key_vault.main.id
  role_definition_name = "Key Vault Secrets Officer"
  principal_id         = data.azurerm_client_config.current.object_id
}

# ─────────────────────────────────────────────────────────────────────────────
# Azure Container Registry — Staging
# ─────────────────────────────────────────────────────────────────────────────

resource "azurerm_container_registry" "main" {
  name                = "${replace(var.project_name, "-", "")}stg"   # ACR name: alphanumeric only
  resource_group_name = azurerm_resource_group.main.name
  location            = local.location
  sku                 = "Premium"        # Premium for geo-replication + private link
  admin_enabled       = false            # Use RBAC (Entra) not admin credentials

  # Content trust – verify image signatures
  trust_policy {
    enabled = false   # Enable when Notary v2 is configured
  }

  # Quarantine suspicious images before promotion
  quarantine_policy_enabled = false

  tags = local.common_tags
}

# AKS kubelet identity → AcrPull access
resource "azurerm_role_assignment" "acr_pull" {
  scope                = azurerm_container_registry.main.id
  role_definition_name = "AcrPull"
  principal_id         = module.aks.kubelet_identity_object_id
}

# ─────────────────────────────────────────────────────────────────────────────
# Azure Monitor — Log Analytics Workspace
# ─────────────────────────────────────────────────────────────────────────────

resource "azurerm_log_analytics_workspace" "main" {
  name                = "${local.name_prefix}-law"
  location            = local.location
  resource_group_name = azurerm_resource_group.main.name
  sku                 = "PerGB2018"
  retention_in_days   = 60   # Staging: 60d (vs 90d prod, 30d dev)

  tags = local.common_tags
}

# AKS → Log Analytics integration
resource "azurerm_monitor_diagnostic_setting" "aks" {
  name                       = "aks-diagnostics"
  target_resource_id         = module.aks.cluster_id
  log_analytics_workspace_id = azurerm_log_analytics_workspace.main.id

  enabled_log { category = "kube-apiserver" }
  enabled_log { category = "kube-audit" }
  enabled_log { category = "kube-controller-manager" }
  metric {
    category = "AllMetrics"
    enabled  = true
  }
}

# ─────────────────────────────────────────────────────────────────────────────
# Outputs
# ─────────────────────────────────────────────────────────────────────────────

output "resource_group_name"  { value = azurerm_resource_group.main.name }
output "aks_cluster_name"     { value = module.aks.cluster_name }
output "aks_cluster_id"       { value = module.aks.cluster_id }
output "key_vault_uri"        { value = azurerm_key_vault.main.vault_uri }
output "acr_login_server"     { value = azurerm_container_registry.main.login_server }
output "log_analytics_id"     { value = azurerm_log_analytics_workspace.main.id }
