# AWS IAM Module
# Opinionated, least-privilege IAM management:
#   • IAM roles with trust policies (service, cross-account, OIDC)
#   • OIDC Identity Provider for GitHub Actions (keyless CI/CD)
#   • OIDC Identity Provider for EKS workload identity (IRSA)
#   • Inline and managed policy attachments
#   • IAM groups with bulk user membership
#   • Permission boundaries to cap max effective permissions
#   • Service-linked roles
#   • IAM password policy (account-level)
#   • CloudWatch metric alarms for root account activity

terraform {
  required_version = ">= 1.6.0"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

locals {
  common_tags = merge(var.tags, {
    module      = "iam"
    environment = var.environment
    managed_by  = "terraform"
  })
}

# ─────────────────────────────────────────────────────────────
# Account password policy (applied once per account)
# ─────────────────────────────────────────────────────────────

resource "aws_iam_account_password_policy" "strict" {
  count = var.configure_password_policy ? 1 : 0

  minimum_password_length        = 14
  require_lowercase_characters   = true
  require_uppercase_characters   = true
  require_numbers                = true
  require_symbols                = true
  allow_users_to_change_password = true
  max_password_age               = 90
  password_reuse_prevention      = 24
  hard_expiry                    = false   # don't lock out — let admin reset
}

# ─────────────────────────────────────────────────────────────
# OIDC Identity Provider — GitHub Actions (keyless auth)
# ─────────────────────────────────────────────────────────────
# Replaces long-lived AWS access keys in GitHub secrets.
# Subject claim format: repo:<owner>/<repo>:ref:refs/heads/<branch>

resource "aws_iam_openid_connect_provider" "github" {
  count = var.create_github_oidc_provider ? 1 : 0

  url             = "https://token.actions.githubusercontent.com"
  client_id_list  = ["sts.amazonaws.com"]
  # GitHub's OIDC thumbprint — rotate yearly (or use wildcard via IAM)
  thumbprint_list = ["6938fd4d98bab03faadb97b34396831e3780aea1",
                     "1c58a3a8518e8759bf075b76b750d4f2df264fcd"]

  tags = merge(local.common_tags, { Name = "github-actions-oidc" })
}

# ─────────────────────────────────────────────────────────────
# OIDC Identity Provider — EKS (IRSA — IAM Roles for Service Accounts)
# ─────────────────────────────────────────────────────────────

resource "aws_iam_openid_connect_provider" "eks" {
  for_each = var.eks_oidc_providers

  url             = each.value.url
  client_id_list  = ["sts.amazonaws.com"]
  thumbprint_list = each.value.thumbprints

  tags = merge(local.common_tags, { Name = "eks-irsa-${each.key}" })
}

# ─────────────────────────────────────────────────────────────
# IAM Roles
# ─────────────────────────────────────────────────────────────

resource "aws_iam_role" "roles" {
  for_each = var.roles

  name                 = each.value.name
  description          = lookup(each.value, "description", "Managed by Terraform")
  path                 = lookup(each.value, "path", "/")
  max_session_duration = lookup(each.value, "max_session_duration", 3600)
  permissions_boundary = lookup(each.value, "permissions_boundary_arn", null)

  assume_role_policy = each.value.type == "github_actions" ? jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Federated = var.create_github_oidc_provider ? aws_iam_openid_connect_provider.github[0].arn : each.value.oidc_provider_arn }
      Action    = "sts:AssumeRoleWithWebIdentity"
      Condition = {
        StringLike = {
          "token.actions.githubusercontent.com:sub" = each.value.subject_claim
        }
        StringEquals = {
          "token.actions.githubusercontent.com:aud" = "sts.amazonaws.com"
        }
      }
    }]
  }) : each.value.type == "service" ? jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = each.value.service_principal }
      Action    = "sts:AssumeRole"
    }]
  }) : each.value.type == "cross_account" ? jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { AWS = each.value.trusted_account_arns }
      Action    = "sts:AssumeRole"
      Condition = {
        Bool = { "aws:MultiFactorAuthPresent" = tostring(lookup(each.value, "require_mfa", false)) }
      }
    }]
  }) : each.value.assume_role_policy

  tags = merge(local.common_tags, { Name = each.value.name })
}

# Attach AWS managed policies to roles
resource "aws_iam_role_policy_attachment" "managed" {
  for_each = {
    for item in flatten([
      for role_key, role in var.roles : [
        for policy_arn in lookup(role, "managed_policy_arns", []) : {
          key        = "${role_key}_${replace(basename(policy_arn), "/", "_")}"
          role_name  = role.name
          policy_arn = policy_arn
        }
      ]
    ]) : item.key => item
  }

  role       = aws_iam_role.roles[each.value.role_key].name
  policy_arn = each.value.policy_arn

  depends_on = [aws_iam_role.roles]
}

# ─────────────────────────────────────────────────────────────
# Custom IAM Policies
# ─────────────────────────────────────────────────────────────

resource "aws_iam_policy" "custom" {
  for_each = var.custom_policies

  name        = each.value.name
  description = lookup(each.value, "description", "Managed by Terraform")
  path        = lookup(each.value, "path", "/")
  policy      = each.value.policy_json

  tags = merge(local.common_tags, { Name = each.value.name })
}

# ─────────────────────────────────────────────────────────────
# IAM Groups
# ─────────────────────────────────────────────────────────────

resource "aws_iam_group" "groups" {
  for_each = var.groups
  name     = each.value.name
  path     = lookup(each.value, "path", "/")
}

resource "aws_iam_group_policy_attachment" "group_managed" {
  for_each = {
    for item in flatten([
      for group_key, group in var.groups : [
        for policy_arn in lookup(group, "managed_policy_arns", []) : {
          key        = "${group_key}_${md5(policy_arn)}"
          group_name = group.name
          policy_arn = policy_arn
        }
      ]
    ]) : item.key => item
  }

  group      = aws_iam_group.groups[each.value.group_key].name
  policy_arn = each.value.policy_arn

  depends_on = [aws_iam_group.groups]
}

# ─────────────────────────────────────────────────────────────
# CloudWatch alarm: root account console login
# ─────────────────────────────────────────────────────────────

resource "aws_cloudwatch_log_metric_filter" "root_login" {
  count          = var.create_root_login_alarm ? 1 : 0
  name           = "root-console-login"
  log_group_name = var.cloudtrail_log_group_name
  pattern        = "{ ($.userIdentity.type = \"Root\") && ($.eventType != \"AwsServiceEvent\") }"

  metric_transformation {
    name      = "RootAccountUsage"
    namespace = "CISBenchmark"
    value     = "1"
  }
}

resource "aws_cloudwatch_metric_alarm" "root_login" {
  count = var.create_root_login_alarm ? 1 : 0

  alarm_name          = "${var.environment}-root-account-usage"
  alarm_description   = "Root account used — investigate immediately (CIS 1.1)"
  namespace           = "CISBenchmark"
  metric_name         = "RootAccountUsage"
  statistic           = "Sum"
  period              = 300
  evaluation_periods  = 1
  threshold           = 1
  comparison_operator = "GreaterThanOrEqualToThreshold"
  treat_missing_data  = "notBreaching"

  alarm_actions = var.alarm_sns_arn != "" ? [var.alarm_sns_arn] : []

  tags = local.common_tags
}
