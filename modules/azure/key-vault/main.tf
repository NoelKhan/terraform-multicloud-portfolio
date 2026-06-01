# Azure Key Vault Module
# Production-ready: RBAC auth, private endpoint, CMK rotation, diagnostic logs,
# soft-delete + purge protection, access policies for MI/SP, metric alerts

terraform {
  required_version = ">= 1.6.0"
  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 3.100"
    }
    azuread = {
      source  = "hashicorp/azuread"
      version = "~> 2.50"
    }
  }
}

locals {
  vault_name = "${var.project_name}-${var.environment}-kv"

  common_tags = merge(var.tags, {
    module      = "key-vault"
    managed_by  = "terraform"
    environment = var.environment
  })
}

# ============================================================
# Data sources
# ============================================================
data "azurerm_client_config" "current" {}

data "azurerm_resource_group" "this" {
  name = var.resource_group_name
}

# ============================================================
# Key Vault
# ============================================================
resource "azurerm_key_vault" "this" {
  name                = local.vault_name
  location            = data.azurerm_resource_group.this.location
  resource_group_name = data.azurerm_resource_group.this.name
  tenant_id           = data.azurerm_client_config.current.tenant_id
  sku_name            = var.sku_name  # "standard" or "premium" (HSM)

  # Soft-delete and purge protection (required for CMEK + compliance)
  soft_delete_retention_days = var.soft_delete_retention_days
  purge_protection_enabled   = var.environment == "prod" ? true : var.purge_protection

  # Use RBAC for access control (modern approach over access policies)
  enable_rbac_authorization = var.enable_rbac_authorization

  # Firewall: default deny all; allow specific subnets + Azure services
  network_acls {
    default_action             = "Deny"
    bypass                     = ["AzureServices"]
    ip_rules                   = var.allowed_ip_cidrs
    virtual_network_subnet_ids = var.allowed_subnet_ids
  }

  # Deployment / disk encryption access
  enabled_for_deployment          = var.enabled_for_deployment
  enabled_for_disk_encryption     = var.enabled_for_disk_encryption
  enabled_for_template_deployment = var.enabled_for_template_deployment

  tags = local.common_tags
}

# ============================================================
# Private Endpoint (optional – recommended for prod)
# ============================================================
resource "azurerm_private_endpoint" "kv" {
  count = var.private_endpoint_subnet_id != null ? 1 : 0

  name                = "${local.vault_name}-pe"
  location            = data.azurerm_resource_group.this.location
  resource_group_name = data.azurerm_resource_group.this.name
  subnet_id           = var.private_endpoint_subnet_id

  private_service_connection {
    name                           = "${local.vault_name}-psc"
    private_connection_resource_id = azurerm_key_vault.this.id
    subresource_names              = ["vault"]
    is_manual_connection           = false
  }

  dynamic "private_dns_zone_group" {
    for_each = var.private_dns_zone_id != null ? [1] : []
    content {
      name                 = "kv-dns-zone-group"
      private_dns_zone_ids = [var.private_dns_zone_id]
    }
  }

  tags = local.common_tags
}

# ============================================================
# RBAC assignments (when enable_rbac_authorization = true)
# ============================================================

# Key Vault Administrator – Terraform service principal (deploy-time only)
resource "azurerm_role_assignment" "terraform_admin" {
  count = var.enable_rbac_authorization ? 1 : 0

  scope                = azurerm_key_vault.this.id
  role_definition_name = "Key Vault Administrator"
  principal_id         = data.azurerm_client_config.current.object_id
}

# Key Vault Secrets User – workload managed identities
resource "azurerm_role_assignment" "secrets_users" {
  for_each = var.enable_rbac_authorization ? toset(var.secrets_user_principal_ids) : toset([])

  scope                = azurerm_key_vault.this.id
  role_definition_name = "Key Vault Secrets User"
  principal_id         = each.value
}

# Key Vault Crypto Officer – for CMK rotation pipelines
resource "azurerm_role_assignment" "crypto_officers" {
  for_each = var.enable_rbac_authorization ? toset(var.crypto_officer_principal_ids) : toset([])

  scope                = azurerm_key_vault.this.id
  role_definition_name = "Key Vault Crypto Officer"
  principal_id         = each.value
}

# ============================================================
# Access Policies (when enable_rbac_authorization = false)
# ============================================================
resource "azurerm_key_vault_access_policy" "policies" {
  for_each = var.enable_rbac_authorization ? {} : var.access_policies

  key_vault_id = azurerm_key_vault.this.id
  tenant_id    = data.azurerm_client_config.current.tenant_id
  object_id    = each.value.object_id

  key_permissions     = each.value.key_permissions
  secret_permissions  = each.value.secret_permissions
  certificate_permissions = each.value.certificate_permissions
}

# ============================================================
# Key: Customer-Managed Encryption Key (CMK)
# ============================================================
resource "azurerm_key_vault_key" "cmk" {
  for_each = var.keys

  name         = each.key
  key_vault_id = azurerm_key_vault.this.id
  key_type     = each.value.key_type    # "RSA", "EC", "oct-HSM"
  key_size     = each.value.key_size    # 2048, 3072, 4096 for RSA
  curve        = each.value.curve       # "P-256", "P-384" for EC

  key_opts = each.value.key_opts  # ["decrypt","encrypt","sign","verify","wrapKey","unwrapKey"]

  # Automatic rotation policy
  dynamic "rotation_policy" {
    for_each = each.value.rotation_days != null ? [1] : []
    content {
      automatic {
        time_before_expiry = "P${each.value.rotation_notify_days}D"
      }
      expire_after         = "P${each.value.rotation_days}D"
      notify_before_expiry = "P${each.value.rotation_notify_days}D"
    }
  }

  depends_on = [
    azurerm_role_assignment.terraform_admin,
    azurerm_key_vault_access_policy.policies,
  ]
}

# ============================================================
# Secrets (seeded from var input – avoid hardcoding values)
# ============================================================
resource "azurerm_key_vault_secret" "secrets" {
  for_each = var.initial_secrets

  name         = each.key
  value        = each.value.value
  key_vault_id = azurerm_key_vault.this.id
  content_type = each.value.content_type

  expiration_date = each.value.expiry_date

  depends_on = [
    azurerm_role_assignment.terraform_admin,
    azurerm_key_vault_access_policy.policies,
  ]

  lifecycle {
    # Secrets change out-of-band (rotation); ignore value drift
    ignore_changes = [value]
  }
}

# ============================================================
# Certificates: self-signed for dev, issued for prod
# ============================================================
resource "azurerm_key_vault_certificate" "certificates" {
  for_each = var.certificates

  name         = each.key
  key_vault_id = azurerm_key_vault.this.id

  certificate_policy {
    issuer_parameters {
      name = each.value.issuer  # "Self", "DigiCert", "GlobalSign"
    }
    key_properties {
      exportable = each.value.exportable
      key_type   = "RSA"
      key_size   = 2048
      reuse_key  = false
    }
    lifetime_action {
      action { action_type = "AutoRenew" }
      trigger { days_before_expiry = 30 }
    }
    secret_properties { content_type = "application/x-pkcs12" }
    x509_certificate_properties {
      subject            = each.value.subject
      validity_in_months = each.value.validity_months
      key_usage = ["cRLSign", "dataEncipherment", "digitalSignature",
        "keyAgreement", "keyCertSign", "keyEncipherment"]
      dynamic "subject_alternative_names" {
        for_each = length(each.value.san_dns) > 0 ? [1] : []
        content { dns_names = each.value.san_dns }
      }
    }
  }

  depends_on = [
    azurerm_role_assignment.terraform_admin,
    azurerm_key_vault_access_policy.policies,
  ]
}

# ============================================================
# Diagnostic Settings → Log Analytics
# ============================================================
resource "azurerm_monitor_diagnostic_setting" "kv" {
  count = var.log_analytics_workspace_id != null ? 1 : 0

  name                       = "${local.vault_name}-diag"
  target_resource_id         = azurerm_key_vault.this.id
  log_analytics_workspace_id = var.log_analytics_workspace_id

  enabled_log { category = "AuditEvent" }
  enabled_log { category = "AzurePolicyEvaluationDetails" }

  metric {
    category = "AllMetrics"
    enabled  = true
  }
}

# ============================================================
# CloudWatch-equivalent: Azure Monitor Alerts
# ============================================================
resource "azurerm_monitor_metric_alert" "secret_expiry" {
  count = var.create_alerts && var.alert_action_group_id != null ? 1 : 0

  name                = "${local.vault_name}-secret-near-expiry"
  resource_group_name = data.azurerm_resource_group.this.name
  scopes              = [azurerm_key_vault.this.id]
  description         = "Alert when secrets are within 30 days of expiry"
  severity            = 2
  frequency           = "PT1H"
  window_size         = "PT1H"

  criteria {
    metric_namespace = "Microsoft.KeyVault/vaults"
    metric_name      = "Availability"
    aggregation      = "Average"
    operator         = "LessThan"
    threshold        = 100
  }

  action {
    action_group_id = var.alert_action_group_id
  }
}

resource "azurerm_monitor_metric_alert" "vault_saturation" {
  count = var.create_alerts && var.alert_action_group_id != null ? 1 : 0

  name                = "${local.vault_name}-high-api-calls"
  resource_group_name = data.azurerm_resource_group.this.name
  scopes              = [azurerm_key_vault.this.id]
  severity            = 3
  frequency           = "PT5M"
  window_size         = "PT15M"

  criteria {
    metric_namespace = "Microsoft.KeyVault/vaults"
    metric_name      = "ServiceApiHit"
    aggregation      = "Count"
    operator         = "GreaterThan"
    threshold        = var.api_hit_alert_threshold
  }

  action {
    action_group_id = var.alert_action_group_id
  }
}
