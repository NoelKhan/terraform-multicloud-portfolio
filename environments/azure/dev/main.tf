# Azure Development Environment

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
    storage_account_name = "tfstateportfoliodev"
    container_name       = "tfstate"
    key                  = "azure/dev/terraform.tfstate"
  }
}

provider "azurerm" {
  features {
    key_vault {
      purge_soft_delete_on_destroy    = false
      recover_soft_deleted_key_vaults = true
    }
    resource_group {
      prevent_deletion_if_contains_resources = false
    }
  }

  subscription_id = var.subscription_id
}

provider "azuread" {}

locals {
  environment = "dev"
  location    = var.location
  name_prefix = "${var.project_name}-${local.environment}"

  common_tags = {
    Environment = local.environment
    Project     = var.project_name
    ManagedBy   = "terraform"
    Owner       = "platform-team"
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
# Virtual Network (VNET)
# ─────────────────────────────────────────────────────────────────────────────

module "vnet" {
  source = "../../../modules/azure/vnet"

  name                = local.name_prefix
  environment         = local.environment
  location            = local.location
  resource_group_name = azurerm_resource_group.main.name

  vnet_cidr           = "10.1.0.0/16"
  aks_subnet_cidr     = "10.1.0.0/22"   # /22 = 1022 IPs for pods
  appgw_subnet_cidr   = "10.1.4.0/24"
  private_subnet_cidr = "10.1.5.0/24"

  enable_ddos_protection = false   # Cost saving for dev

  tags = local.common_tags
}

# ─────────────────────────────────────────────────────────────────────────────
# AKS Cluster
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

  # Smaller node pool for dev
  default_node_pool_vm_size             = "Standard_D2s_v3"
  default_node_pool_node_count          = 1
  default_node_pool_enable_autoscaling  = true
  default_node_pool_min_count           = 1
  default_node_pool_max_count           = 3
  default_node_pool_os_disk_size        = 50

  network_plugin = "azure"    # Azure CNI
  network_policy = "calico"

  enable_azure_rbac      = true
  admin_group_object_ids = var.aks_admin_group_ids

  tags = local.common_tags

  depends_on = [module.vnet]
}

# ─────────────────────────────────────────────────────────────────────────────
# Key Vault (secrets management)
# ─────────────────────────────────────────────────────────────────────────────

data "azurerm_client_config" "current" {}

resource "azurerm_key_vault" "main" {
  name                       = "${local.name_prefix}-kv"
  location                   = local.location
  resource_group_name        = azurerm_resource_group.main.name
  tenant_id                  = data.azurerm_client_config.current.tenant_id
  sku_name                   = "standard"
  soft_delete_retention_days = 7
  purge_protection_enabled   = false   # Dev — allow purge without 7d wait

  network_acls {
    default_action = "Allow"   # Dev — relax network rules for team access
    bypass         = "AzureServices"
  }

  tags = local.common_tags
}

# Grant current service principal access to secrets
resource "azurerm_key_vault_access_policy" "terraform" {
  key_vault_id = azurerm_key_vault.main.id
  tenant_id    = data.azurerm_client_config.current.tenant_id
  object_id    = data.azurerm_client_config.current.object_id

  secret_permissions = ["Get", "List", "Set", "Delete", "Recover", "Backup", "Restore"]
  key_permissions    = ["Get", "List", "Create", "Delete", "Update", "Import", "Encrypt", "Decrypt"]
}

# ─────────────────────────────────────────────────────────────────────────────
# Container Registry (ACR)
# ─────────────────────────────────────────────────────────────────────────────

resource "azurerm_container_registry" "main" {
  name                = replace("${local.name_prefix}acr", "-", "")
  resource_group_name = azurerm_resource_group.main.name
  location            = local.location
  sku                 = "Basic"   # Dev tier — no geo-replication or private link
  admin_enabled       = false

  tags = local.common_tags
}

# Allow AKS kubelet identity to pull from ACR
resource "azurerm_role_assignment" "aks_acr_pull" {
  principal_id                     = module.aks.kubelet_identity_object_id
  role_definition_name             = "AcrPull"
  scope                            = azurerm_container_registry.main.id
  skip_service_principal_aad_check = true
}

# ─────────────────────────────────────────────────────────────────────────────
# Azure Monitor / Log Analytics
# ─────────────────────────────────────────────────────────────────────────────

resource "azurerm_log_analytics_workspace" "main" {
  name                = "${local.name_prefix}-logs"
  location            = local.location
  resource_group_name = azurerm_resource_group.main.name
  sku                 = "PerGB2018"
  retention_in_days   = 30   # Minimum for dev

  tags = local.common_tags
}
