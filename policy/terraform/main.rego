# policy/terraform/main.rego
# OPA policies evaluated by Conftest against Terraform HCL files.
#
# Rules:
#   deny_missing_environment_tag   — every resource block must have an environment tag
#   deny_missing_team_tag          — every resource block must have a team tag
#   deny_unencrypted_s3            — S3 buckets must have server-side encryption
#   deny_public_s3_bucket          — S3 buckets must not have public ACL
#   deny_rds_no_deletion_protection — RDS instances must have deletion_protection = true in prod
#   warn_no_cost_centre_tag        — warn (not block) when cost-centre tag is absent

package terraform

import rego.v1

# ─── Helper: extract all resource blocks ────────────────────────────────────
resources contains resource if {
	some resource_type, resource_name
	resource := input.resource[resource_type][resource_name]
}

# ─── Deny: missing environment tag ──────────────────────────────────────────
deny contains msg if {
	some resource_type, resource_name
	resource := input.resource[resource_type][resource_name]
	not resource.tags.environment
	msg := sprintf(
		"resource '%s.%s' is missing required tag: environment",
		[resource_type, resource_name],
	)
}

# ─── Deny: missing team tag ─────────────────────────────────────────────────
deny contains msg if {
	some resource_type, resource_name
	resource := input.resource[resource_type][resource_name]
	not resource.tags.team
	msg := sprintf(
		"resource '%s.%s' is missing required tag: team",
		[resource_type, resource_name],
	)
}

# ─── Deny: S3 without server-side encryption ────────────────────────────────
deny contains msg if {
	some bucket_name
	bucket := input.resource.aws_s3_bucket[bucket_name]
	count(object.get(input.resource, "aws_s3_bucket_server_side_encryption_configuration", {})) == 0
	msg := sprintf(
		"aws_s3_bucket '%s' has no server-side encryption configuration",
		[bucket_name],
	)
}

# ─── Deny: S3 public ACL ────────────────────────────────────────────────────
deny contains msg if {
	some bucket_name
	bucket := input.resource.aws_s3_bucket[bucket_name]
	public_acl := {"public-read", "public-read-write", "authenticated-read"}
	public_acl[bucket.acl]
	msg := sprintf(
		"aws_s3_bucket '%s' has public ACL '%s' — use private ACL and bucket policies instead",
		[bucket_name, bucket.acl],
	)
}

# ─── Deny: RDS without deletion protection (prod) ───────────────────────────
deny contains msg if {
	some db_name
	db := input.resource.aws_db_instance[db_name]
	db.tags.environment == "prod"
	db.deletion_protection != true
	msg := sprintf(
		"aws_db_instance '%s' is tagged environment=prod but deletion_protection is not true",
		[db_name],
	)
}

# ─── Deny: Security group with unrestricted ingress (0.0.0.0/0) on SSH ──────
deny contains msg if {
	some sg_name
	sg   := input.resource.aws_security_group[sg_name]
	rule := sg.ingress[_]
	rule.from_port <= 22
	rule.to_port   >= 22
	cidr := rule.cidr_blocks[_]
	cidr == "0.0.0.0/0"
	msg := sprintf(
		"aws_security_group '%s' allows SSH (port 22) from 0.0.0.0/0 — restrict to known CIDRs",
		[sg_name],
	)
}

# ─── Warn: missing cost-centre tag ──────────────────────────────────────────
warn contains msg if {
	some resource_type, resource_name
	resource := input.resource[resource_type][resource_name]
	not resource.tags["cost-centre"]
	msg := sprintf(
		"resource '%s.%s' is missing recommended tag: cost-centre",
		[resource_type, resource_name],
	)
}
