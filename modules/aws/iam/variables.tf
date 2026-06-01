variable "environment" {
  description = "Deployment environment (dev | staging | prod)"
  type        = string
  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "environment must be dev, staging, or prod"
  }
}

# ── Password policy ───────────────────────────────────────────

variable "configure_password_policy" {
  description = "Apply a CIS-compliant IAM account password policy"
  type        = bool
  default     = false   # account-level: apply only in root/security account
}

# ── OIDC providers ────────────────────────────────────────────

variable "create_github_oidc_provider" {
  description = "Create an OIDC provider for GitHub Actions (keyless CI/CD — no long-lived keys)"
  type        = bool
  default     = false
}

variable "eks_oidc_providers" {
  description = <<-EOT
    Map of EKS cluster OIDC providers to register (for IRSA — IAM Roles for Service Accounts).
    Key = cluster name. Fields:
      url         : string        — OIDC issuer URL (from aws_eks_cluster.identity[0].oidc[0].issuer)
      thumbprints : list(string)  — TLS certificate thumbprints
  EOT
  type = map(object({
    url         = string
    thumbprints = list(string)
  }))
  default = {}
}

# ── IAM Roles ─────────────────────────────────────────────────

variable "roles" {
  description = <<-EOT
    Map of IAM roles to create. Each role supports these types:
      type = "service"       — service principal trust (e.g. Lambda, ECS, EC2)
      type = "cross_account" — cross-account trust with optional MFA requirement
      type = "github_actions"— OIDC trust for GitHub Actions
      type = "custom"        — provide assume_role_policy JSON directly

    Common fields (all types):
      name                    : string       — role name
      description             : string       — (optional)
      path                    : string       — (default /)
      max_session_duration    : number       — seconds, default 3600
      permissions_boundary_arn: string       — (optional)
      managed_policy_arns     : list(string) — AWS/custom managed policies to attach

    Type-specific fields:
      service        → service_principal: string  (e.g. "lambda.amazonaws.com")
      cross_account  → trusted_account_arns: list(string), require_mfa: bool
      github_actions → subject_claim: string  (e.g. "repo:org/repo:ref:refs/heads/main")
                       oidc_provider_arn: string  (only if create_github_oidc_provider=false)
      custom         → assume_role_policy: string (JSON)
  EOT
  type    = map(any)
  default = {}
}

# ── Custom policies ───────────────────────────────────────────

variable "custom_policies" {
  description = <<-EOT
    Map of custom IAM policies to create.
    Fields: name, description, path, policy_json (JSON string)
  EOT
  type = map(object({
    name        = string
    description = optional(string, "Managed by Terraform")
    path        = optional(string, "/")
    policy_json = string
  }))
  default = {}
}

# ── IAM Groups ────────────────────────────────────────────────

variable "groups" {
  description = <<-EOT
    Map of IAM groups to create.
    Fields: name, path, managed_policy_arns (list)
  EOT
  type    = map(any)
  default = {}
}

# ── Alarms ────────────────────────────────────────────────────

variable "create_root_login_alarm" {
  description = "Create CIS-1.1 CloudWatch alarm for root account console logins"
  type        = bool
  default     = false
}

variable "cloudtrail_log_group_name" {
  description = "CloudWatch log group name receiving CloudTrail events (required for root login alarm)"
  type        = string
  default     = ""
}

variable "alarm_sns_arn" {
  description = "SNS topic ARN for alarm notifications"
  type        = string
  default     = ""
}

variable "tags" {
  description = "Additional resource tags"
  type        = map(string)
  default     = {}
}
