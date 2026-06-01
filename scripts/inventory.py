"""
Multi-Cloud Resource Inventory
================================
Simulates boto3 / azure-mgmt / google-cloud SDK calls against mock data,
producing a unified inventory across AWS, Azure, and GCP.

Features:
  • Resource discovery: EC2/AKS/GKE nodes, RDS/Cloud SQL, S3/Blob/GCS, Lambda
  • Tag compliance check (required: environment, team, project)
  • Rich table output to terminal
  • JSON export: inventory.json

Usage:
  python inventory.py               # rich table output
  python inventory.py --json        # also write inventory.json
  python inventory.py --cloud aws   # filter by cloud provider
"""

from __future__ import annotations

import argparse
import json
import sys
from dataclasses import asdict, dataclass, field
from datetime import datetime, timezone
from typing import Any

try:
    from rich.console import Console
    from rich.table import Table
    from rich import box
    _RICH = True
except ImportError:
    _RICH = False

REQUIRED_TAGS = {"environment", "team", "project"}

console = Console() if _RICH else None


# ─────────────────────────────────────────────────────────────
# Data model
# ─────────────────────────────────────────────────────────────

@dataclass
class Resource:
    cloud:         str
    region:        str
    resource_type: str
    resource_id:   str
    name:          str
    state:         str
    tags:          dict[str, str] = field(default_factory=dict)
    extra:         dict[str, Any] = field(default_factory=dict)

    @property
    def tag_compliant(self) -> bool:
        return REQUIRED_TAGS.issubset(self.tags.keys())

    @property
    def missing_tags(self) -> list[str]:
        return sorted(REQUIRED_TAGS - set(self.tags.keys()))


# ─────────────────────────────────────────────────────────────
# Mock cloud SDK responses
# ─────────────────────────────────────────────────────────────

def _aws_ec2_instances() -> list[Resource]:
    """Simulates boto3 ec2.describe_instances()."""
    raw = [
        {"id": "i-0abc123def456",  "name": "web-prod-01",    "type": "t3.medium", "state": "running",
         "tags": {"environment": "prod", "team": "platform", "project": "web-app"}},
        {"id": "i-0abc123def789",  "name": "api-prod-01",    "type": "c5.large",  "state": "running",
         "tags": {"environment": "prod", "team": "backend",  "project": "api"}},
        {"id": "i-0abc123abc001",  "name": "bastion-dev",    "type": "t3.nano",   "state": "stopped",
         "tags": {"environment": "dev",  "team": "platform"}},   # missing: project
        {"id": "i-0dead0000dead",  "name": "orphan-01",      "type": "t3.small",  "state": "stopped",
         "tags": {}},   # no tags — compliance violation
    ]
    return [
        Resource("aws", "us-east-1", "EC2 Instance",
                 r["id"], r["name"], r["state"],
                 tags=r["tags"], extra={"instance_type": r["type"]})
        for r in raw
    ]


def _aws_rds_instances() -> list[Resource]:
    """Simulates boto3 rds.describe_db_instances()."""
    raw = [
        {"id": "db-prod-postgres",  "engine": "postgres", "class": "db.r5.large",  "state": "available",
         "tags": {"environment": "prod", "team": "data",     "project": "analytics"}},
        {"id": "db-dev-mysql",      "engine": "mysql",    "class": "db.t3.medium", "state": "available",
         "tags": {"environment": "dev",  "team": "backend"}},
    ]
    return [
        Resource("aws", "us-east-1", "RDS Instance",
                 r["id"], r["id"], r["state"],
                 tags=r["tags"], extra={"engine": r["engine"], "class": r["class"]})
        for r in raw
    ]


def _aws_s3_buckets() -> list[Resource]:
    """Simulates boto3 s3.list_buckets() + get_bucket_tagging()."""
    raw = [
        {"name": "acme-prod-assets",    "region": "us-east-1",
         "tags": {"environment": "prod", "team": "frontend", "project": "web-app"}},
        {"name": "acme-prod-backups",   "region": "us-west-2",
         "tags": {"environment": "prod", "team": "data",     "project": "backup"}},
        {"name": "acme-dev-scratch",    "region": "us-east-1",
         "tags": {}},
        {"name": "acme-terraform-state","region": "us-east-1",
         "tags": {"environment": "prod", "team": "platform", "project": "infra"}},
    ]
    return [
        Resource("aws", r["region"], "S3 Bucket",
                 r["name"], r["name"], "active", tags=r["tags"])
        for r in raw
    ]


def _aws_lambda_functions() -> list[Resource]:
    """Simulates boto3 lambda.list_functions()."""
    raw = [
        {"name": "process-orders",   "runtime": "python3.12", "memory": 512,
         "tags": {"environment": "prod", "team": "backend", "project": "orders"}},
        {"name": "resize-images",    "runtime": "nodejs20.x", "memory": 1024,
         "tags": {"environment": "prod", "team": "frontend", "project": "media"}},
        {"name": "cleanup-expired",  "runtime": "python3.12", "memory": 128,
         "tags": {"environment": "prod"}},   # missing team, project
    ]
    return [
        Resource("aws", "us-east-1", "Lambda Function",
                 r["name"], r["name"], "active",
                 tags=r["tags"], extra={"runtime": r["runtime"], "memory_mb": r["memory"]})
        for r in raw
    ]


def _azure_vms() -> list[Resource]:
    """Simulates azure-mgmt ComputeManagementClient.virtual_machines.list_all()."""
    raw = [
        {"id": "/subscriptions/xxx/resourceGroups/prod-rg/providers/Microsoft.Compute/virtualMachines/vm-prod-01",
         "name": "vm-prod-01",  "size": "Standard_D4s_v3", "state": "running",
         "tags": {"environment": "prod", "team": "platform", "project": "web-app"}},
        {"id": "/subscriptions/xxx/resourceGroups/dev-rg/providers/Microsoft.Compute/virtualMachines/vm-dev-01",
         "name": "vm-dev-01",   "size": "Standard_B2s",    "state": "deallocated",
         "tags": {"environment": "dev",  "team": "backend"}},
    ]
    return [
        Resource("azure", "eastus", "Virtual Machine",
                 r["id"], r["name"], r["state"],
                 tags=r["tags"], extra={"size": r["size"]})
        for r in raw
    ]


def _azure_storage_accounts() -> list[Resource]:
    """Simulates azure-mgmt StorageManagementClient.storage_accounts.list()."""
    raw = [
        {"name": "acmeprodstg001", "kind": "StorageV2", "sku": "Standard_LRS",
         "tags": {"environment": "prod", "team": "data",     "project": "datalake"}},
        {"name": "acmedevstg001",  "kind": "StorageV2", "sku": "Standard_LRS",
         "tags": {}},
    ]
    return [
        Resource("azure", "eastus", "Storage Account",
                 r["name"], r["name"], "active",
                 tags=r["tags"], extra={"sku": r["sku"]})
        for r in raw
    ]


def _gcp_gke_nodes() -> list[Resource]:
    """Simulates google-cloud container_v1.ClusterManagerClient.list_clusters()."""
    raw = [
        {"name": "gke-prod-cluster", "node_count": 5, "machine_type": "e2-standard-4",
         "labels": {"environment": "prod", "team": "platform", "project": "api"}},
        {"name": "gke-dev-cluster",  "node_count": 1, "machine_type": "e2-medium",
         "labels": {"environment": "dev", "team": "platform"}},
    ]
    return [
        Resource("gcp", "us-central1", "GKE Cluster",
                 r["name"], r["name"], "RUNNING",
                 tags=r["labels"], extra={"node_count": r["node_count"]})
        for r in raw
    ]


def _gcp_cloud_sql() -> list[Resource]:
    """Simulates google-cloud sqladmin.instances().list()."""
    raw = [
        {"name": "sql-prod-pg",  "database_version": "POSTGRES_15", "tier": "db-n1-standard-2",
         "labels": {"environment": "prod", "team": "data", "project": "analytics"}},
        {"name": "sql-dev-pg",   "database_version": "POSTGRES_15", "tier": "db-f1-micro",
         "labels": {}},
    ]
    return [
        Resource("gcp", "us-central1", "Cloud SQL",
                 r["name"], r["name"], "RUNNABLE",
                 tags=r["labels"], extra={"version": r["database_version"]})
        for r in raw
    ]


def _gcp_gcs_buckets() -> list[Resource]:
    """Simulates google-cloud storage_v1.list_buckets()."""
    raw = [
        {"name": "acme-prod-ml-data",   "location": "US",
         "labels": {"environment": "prod", "team": "data",    "project": "ml"}},
        {"name": "acme-prod-artifacts", "location": "US",
         "labels": {"environment": "prod", "team": "platform","project": "ci-cd"}},
        {"name": "acme-dev-scratch",    "location": "US-CENTRAL1",
         "labels": {}},
    ]
    return [
        Resource("gcp", r["location"], "GCS Bucket",
                 r["name"], r["name"], "active", tags=r["labels"])
        for r in raw
    ]


# ─────────────────────────────────────────────────────────────
# Discovery
# ─────────────────────────────────────────────────────────────

def discover_all(cloud_filter: str | None = None) -> list[Resource]:
    """
    Fetch resources from all clouds (or filtered by cloud name).
    In production, replace each mock function with real SDK calls.
    """
    collectors = {
        "aws": [
            _aws_ec2_instances,
            _aws_rds_instances,
            _aws_s3_buckets,
            _aws_lambda_functions,
        ],
        "azure": [
            _azure_vms,
            _azure_storage_accounts,
        ],
        "gcp": [
            _gcp_gke_nodes,
            _gcp_cloud_sql,
            _gcp_gcs_buckets,
        ],
    }

    resources: list[Resource] = []
    for cloud, fns in collectors.items():
        if cloud_filter and cloud != cloud_filter:
            continue
        for fn in fns:
            resources.extend(fn())

    return resources


# ─────────────────────────────────────────────────────────────
# Reporting
# ─────────────────────────────────────────────────────────────

def print_table(resources: list[Resource]) -> None:
    """Render inventory to terminal using rich (or plain text fallback)."""
    if _RICH and console:
        tbl = Table(title="Multi-Cloud Resource Inventory", box=box.ROUNDED,
                    show_lines=False, header_style="bold cyan")
        tbl.add_column("Cloud",         style="bold", min_width=6)
        tbl.add_column("Region",        min_width=12)
        tbl.add_column("Type",          min_width=20)
        tbl.add_column("Name",          min_width=22)
        tbl.add_column("State",         min_width=12)
        tbl.add_column("Tag Compliant", justify="center", min_width=14)
        tbl.add_column("Missing Tags",  min_width=20)

        for r in resources:
            state_style = "green" if r.state in ("running", "active", "available", "RUNNING", "RUNNABLE") else "yellow"
            compliant   = "[green]✓[/green]" if r.tag_compliant else "[red]✗[/red]"
            missing     = ", ".join(r.missing_tags) if r.missing_tags else ""
            tbl.add_row(
                r.cloud.upper(), r.region, r.resource_type, r.name,
                f"[{state_style}]{r.state}[/{state_style}]",
                compliant, missing
            )

        console.print(tbl)

        # Summary
        total      = len(resources)
        compliant  = sum(1 for r in resources if r.tag_compliant)
        violations = total - compliant
        console.print(f"\n[bold]Summary:[/bold] {total} resources | "
                      f"[green]{compliant} compliant[/green] | "
                      f"[red]{violations} missing required tags[/red]")
    else:
        header = f"{'Cloud':<8}{'Region':<16}{'Type':<22}{'Name':<24}{'State':<14}{'Compliant':<10}{'Missing'}"
        print(header)
        print("-" * len(header))
        for r in resources:
            missing = ", ".join(r.missing_tags) if r.missing_tags else ""
            compliant = "YES" if r.tag_compliant else "NO"
            print(f"{r.cloud.upper():<8}{r.region:<16}{r.resource_type:<22}{r.name:<24}{r.state:<14}{compliant:<10}{missing}")

        total     = len(resources)
        compliant = sum(1 for r in resources if r.tag_compliant)
        print(f"\nSummary: {total} resources | {compliant} compliant | {total - compliant} non-compliant")


def write_json(resources: list[Resource], path: str = "inventory.json") -> None:
    """Export inventory to JSON (suitable for CMDB ingestion or auditing)."""
    payload = {
        "generated_at": datetime.now(tz=timezone.utc).isoformat(),
        "total":        len(resources),
        "compliant":    sum(1 for r in resources if r.tag_compliant),
        "resources":    [asdict(r) for r in resources],
    }
    with open(path, "w", encoding="utf-8") as fh:
        json.dump(payload, fh, indent=2)
    print(f"Inventory written to {path}")


# ─────────────────────────────────────────────────────────────
# CLI
# ─────────────────────────────────────────────────────────────

def main(argv: list[str] | None = None) -> None:
    parser = argparse.ArgumentParser(
        description="Multi-cloud resource inventory (simulated)"
    )
    parser.add_argument("--cloud", choices=["aws", "azure", "gcp"],
                        help="Filter by cloud provider")
    parser.add_argument("--json", dest="export_json", action="store_true",
                        help="Export inventory to inventory.json")
    args = parser.parse_args(argv)

    resources = discover_all(cloud_filter=args.cloud)
    print_table(resources)

    if args.export_json:
        write_json(resources)


if __name__ == "__main__":
    main()
