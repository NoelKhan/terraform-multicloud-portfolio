# AWS S3 Module
# Production-ready S3 bucket with encryption, versioning, and lifecycle

terraform {
  required_version = ">= 1.6.0"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

data "aws_caller_identity" "current" {}
data "aws_region" "current" {}

locals {
  bucket_name = var.bucket_name != "" ? var.bucket_name : "${var.name}-${data.aws_caller_identity.current.account_id}-${data.aws_region.current.name}"

  common_tags = merge(var.tags, {
    Module      = "s3"
    ManagedBy   = "terraform"
    Environment = var.environment
  })
}

# ============================================================================
# S3 Bucket
# ============================================================================

resource "aws_s3_bucket" "main" {
  bucket        = local.bucket_name
  force_destroy = var.force_destroy

  tags = merge(local.common_tags, {
    Name = local.bucket_name
  })
}

# ============================================================================
# Bucket Versioning
# ============================================================================

resource "aws_s3_bucket_versioning" "main" {
  bucket = aws_s3_bucket.main.id

  versioning_configuration {
    status = var.versioning_enabled ? "Enabled" : "Suspended"
  }
}

# ============================================================================
# Server-Side Encryption
# ============================================================================

resource "aws_kms_key" "s3" {
  count = var.encryption_type == "aws:kms" && var.kms_key_id == "" ? 1 : 0

  description             = "S3 bucket encryption key for ${local.bucket_name}"
  deletion_window_in_days = 7
  enable_key_rotation     = true

  tags = merge(local.common_tags, {
    Name = "${local.bucket_name}-kms-key"
  })
}

resource "aws_kms_alias" "s3" {
  count = var.encryption_type == "aws:kms" && var.kms_key_id == "" ? 1 : 0

  name          = "alias/${local.bucket_name}"
  target_key_id = aws_kms_key.s3[0].key_id
}

resource "aws_s3_bucket_server_side_encryption_configuration" "main" {
  bucket = aws_s3_bucket.main.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm     = var.encryption_type
      kms_master_key_id = var.encryption_type == "aws:kms" ? (var.kms_key_id != "" ? var.kms_key_id : aws_kms_key.s3[0].arn) : null
    }
    bucket_key_enabled = var.encryption_type == "aws:kms"
  }
}

# ============================================================================
# Public Access Block
# ============================================================================

resource "aws_s3_bucket_public_access_block" "main" {
  bucket = aws_s3_bucket.main.id

  block_public_acls       = var.block_public_access
  block_public_policy     = var.block_public_access
  ignore_public_acls      = var.block_public_access
  restrict_public_buckets = var.block_public_access
}

# ============================================================================
# Bucket Policy
# ============================================================================

resource "aws_s3_bucket_policy" "main" {
  count = var.bucket_policy != "" || var.enforce_ssl ? 1 : 0

  bucket = aws_s3_bucket.main.id
  policy = var.bucket_policy != "" ? var.bucket_policy : data.aws_iam_policy_document.ssl_only[0].json

  depends_on = [aws_s3_bucket_public_access_block.main]
}

data "aws_iam_policy_document" "ssl_only" {
  count = var.bucket_policy == "" && var.enforce_ssl ? 1 : 0

  statement {
    sid     = "EnforceSSL"
    effect  = "Deny"
    actions = ["s3:*"]
    resources = [
      aws_s3_bucket.main.arn,
      "${aws_s3_bucket.main.arn}/*"
    ]
    principals {
      type        = "*"
      identifiers = ["*"]
    }
    condition {
      test     = "Bool"
      variable = "aws:SecureTransport"
      values   = ["false"]
    }
  }
}

# ============================================================================
# Lifecycle Rules
# ============================================================================

resource "aws_s3_bucket_lifecycle_configuration" "main" {
  count = length(var.lifecycle_rules) > 0 ? 1 : 0

  bucket = aws_s3_bucket.main.id

  dynamic "rule" {
    for_each = var.lifecycle_rules

    content {
      id     = rule.value.id
      status = rule.value.enabled ? "Enabled" : "Disabled"

      filter {
        prefix = lookup(rule.value, "prefix", "")
      }

      dynamic "transition" {
        for_each = lookup(rule.value, "transitions", [])

        content {
          days          = transition.value.days
          storage_class = transition.value.storage_class
        }
      }

      dynamic "expiration" {
        for_each = lookup(rule.value, "expiration_days", null) != null ? [1] : []

        content {
          days = rule.value.expiration_days
        }
      }

      dynamic "noncurrent_version_transition" {
        for_each = lookup(rule.value, "noncurrent_transitions", [])

        content {
          noncurrent_days = noncurrent_version_transition.value.days
          storage_class   = noncurrent_version_transition.value.storage_class
        }
      }

      dynamic "noncurrent_version_expiration" {
        for_each = lookup(rule.value, "noncurrent_expiration_days", null) != null ? [1] : []

        content {
          noncurrent_days = rule.value.noncurrent_expiration_days
        }
      }
    }
  }

  depends_on = [aws_s3_bucket_versioning.main]
}

# ============================================================================
# CORS Configuration
# ============================================================================

resource "aws_s3_bucket_cors_configuration" "main" {
  count = length(var.cors_rules) > 0 ? 1 : 0

  bucket = aws_s3_bucket.main.id

  dynamic "cors_rule" {
    for_each = var.cors_rules

    content {
      allowed_headers = lookup(cors_rule.value, "allowed_headers", ["*"])
      allowed_methods = cors_rule.value.allowed_methods
      allowed_origins = cors_rule.value.allowed_origins
      expose_headers  = lookup(cors_rule.value, "expose_headers", [])
      max_age_seconds = lookup(cors_rule.value, "max_age_seconds", 3600)
    }
  }
}

# ============================================================================
# Logging Configuration
# ============================================================================

resource "aws_s3_bucket_logging" "main" {
  count = var.logging_bucket != "" ? 1 : 0

  bucket        = aws_s3_bucket.main.id
  target_bucket = var.logging_bucket
  target_prefix = var.logging_prefix != "" ? var.logging_prefix : "${local.bucket_name}/"
}

# ============================================================================
# Replication Configuration
# ============================================================================

resource "aws_iam_role" "replication" {
  count = var.replication_configuration != null ? 1 : 0

  name = "${local.bucket_name}-replication-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Principal = {
          Service = "s3.amazonaws.com"
        }
        Action = "sts:AssumeRole"
      }
    ]
  })

  tags = local.common_tags
}

resource "aws_iam_role_policy" "replication" {
  count = var.replication_configuration != null ? 1 : 0

  name = "${local.bucket_name}-replication-policy"
  role = aws_iam_role.replication[0].id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "s3:GetReplicationConfiguration",
          "s3:ListBucket"
        ]
        Resource = aws_s3_bucket.main.arn
      },
      {
        Effect = "Allow"
        Action = [
          "s3:GetObjectVersionForReplication",
          "s3:GetObjectVersionAcl",
          "s3:GetObjectVersionTagging"
        ]
        Resource = "${aws_s3_bucket.main.arn}/*"
      },
      {
        Effect = "Allow"
        Action = [
          "s3:ReplicateObject",
          "s3:ReplicateDelete",
          "s3:ReplicateTags"
        ]
        Resource = "${var.replication_configuration.destination_bucket_arn}/*"
      }
    ]
  })
}

resource "aws_s3_bucket_replication_configuration" "main" {
  count = var.replication_configuration != null ? 1 : 0

  bucket = aws_s3_bucket.main.id
  role   = aws_iam_role.replication[0].arn

  rule {
    id     = "replication-rule"
    status = "Enabled"

    destination {
      bucket        = var.replication_configuration.destination_bucket_arn
      storage_class = lookup(var.replication_configuration, "storage_class", "STANDARD")
    }
  }

  depends_on = [aws_s3_bucket_versioning.main]
}

# ============================================================================
# Static Website Hosting
# ============================================================================

resource "aws_s3_bucket_website_configuration" "main" {
  count = var.website_configuration != null ? 1 : 0

  bucket = aws_s3_bucket.main.id

  index_document {
    suffix = lookup(var.website_configuration, "index_document", "index.html")
  }

  dynamic "error_document" {
    for_each = lookup(var.website_configuration, "error_document", null) != null ? [1] : []

    content {
      key = var.website_configuration.error_document
    }
  }

  dynamic "routing_rule" {
    for_each = lookup(var.website_configuration, "routing_rules", [])

    content {
      condition {
        key_prefix_equals = lookup(routing_rule.value.condition, "key_prefix_equals", null)
      }
      redirect {
        replace_key_prefix_with = lookup(routing_rule.value.redirect, "replace_key_prefix_with", null)
        host_name               = lookup(routing_rule.value.redirect, "host_name", null)
        protocol                = lookup(routing_rule.value.redirect, "protocol", null)
      }
    }
  }
}

# ============================================================================
# Object Ownership
# ============================================================================

resource "aws_s3_bucket_ownership_controls" "main" {
  bucket = aws_s3_bucket.main.id

  rule {
    object_ownership = var.object_ownership
  }
}

# ============================================================================
# Intelligent Tiering
# ============================================================================

resource "aws_s3_bucket_intelligent_tiering_configuration" "main" {
  count = var.enable_intelligent_tiering ? 1 : 0

  bucket = aws_s3_bucket.main.id
  name   = "entire-bucket"

  tiering {
    access_tier = "ARCHIVE_ACCESS"
    days        = 90
  }

  tiering {
    access_tier = "DEEP_ARCHIVE_ACCESS"
    days        = 180
  }
}
