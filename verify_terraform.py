#!/usr/bin/env python3
"""
Terraform Multi-Cloud Portfolio — Verification Script
======================================================
Automated checks to confirm the portfolio is structurally sound and all
expected components are present.

Run: python verify_terraform.py
"""

import os
import sys
import subprocess
import json
from pathlib import Path

ROOT = Path(__file__).parent
PASS = 0
FAIL = 0


def check(label: str, condition: bool, hint: str = "") -> bool:
    global PASS, FAIL
    if condition:
        print(f"  ✓  {label}")
        PASS += 1
    else:
        print(f"  ✗  {label}" + (f"  ← {hint}" if hint else ""))
        FAIL += 1
    return condition


def section(title: str) -> None:
    print(f"\n{'─' * 60}")
    print(f"  {title}")
    print(f"{'─' * 60}")


# ──────────────────────────────────────────────────────────────
# 1. Project structure
# ──────────────────────────────────────────────────────────────
def verify_structure():
    section("1. Project Structure")

    required_dirs = [
        "modules/aws/vpc",
        "modules/aws/eks",
        "modules/aws/rds",
        "modules/aws/lambda",
        "modules/aws/s3",
        "modules/aws/alb",
        "modules/aws/ec2",
        "modules/aws/elasticache",
        "modules/azure/aks",
        "modules/azure/vnet",
        "modules/gcp/gke",
        "modules/gcp/vpc",
        "modules/gcp/cloud-run",
        "environments/aws/dev",
        "environments/aws/prod",
        "kubernetes/helm-charts/microservice",
        "kubernetes/kustomize/base",
        "kubernetes/kustomize/overlays/production",
        "ci-cd/github-actions",
        "analysis",
        "packer/aws",
        "ansible/playbooks",
        "ansible/roles",
        "scripts",
    ]
    for d in required_dirs:
        check(f"Directory: {d}", (ROOT / d).is_dir())

    required_files = [
        "README.md",
        "Makefile",
        "requirements.txt",
        "run_demos.py",
        "docker-compose.yml",
        ".env.example",
    ]
    for f in required_files:
        check(f"File: {f}", (ROOT / f).is_file())


# ──────────────────────────────────────────────────────────────
# 2. Terraform modules — each must have main.tf, variables.tf, outputs.tf
# ──────────────────────────────────────────────────────────────
def verify_tf_modules():
    section("2. Terraform Module Completeness")

    modules = [
        # Original modules
        "modules/aws/vpc",
        "modules/aws/eks",
        "modules/aws/rds",
        "modules/aws/lambda",
        "modules/aws/s3",
        "modules/aws/alb",
        "modules/aws/ec2",
        "modules/aws/elasticache",
        "modules/azure/aks",
        "modules/azure/vnet",
        "modules/gcp/gke",
        "modules/gcp/vpc",
        "modules/gcp/cloud-run",
        # Extended modules
        "modules/aws/sqs-sns",
        "modules/aws/ecr",
        "modules/aws/waf",
        "modules/azure/key-vault",
        "modules/azure/acr",
        "modules/azure/storage",
        "modules/gcp/cloud-sql",
        "modules/gcp/artifact-registry",
        # Wave-3 modules
        "modules/aws/cloudfront",
        "modules/gcp/cloud-storage",
        # Wave-4 modules
        "modules/aws/route53",
        "modules/aws/iam",
    ]
    for mod in modules:
        mod_path = ROOT / mod
        has_main = (mod_path / "main.tf").is_file()
        has_vars = (mod_path / "variables.tf").is_file()
        has_out  = (mod_path / "outputs.tf").is_file()
        check(f"{mod} — main+vars+outputs", has_main and has_vars and has_out,
              "missing main.tf, variables.tf, or outputs.tf")

        # Size sanity check — modules should be substantive
        if has_main:
            lines = len((mod_path / "main.tf").read_text().splitlines())
            check(f"{mod} — main.tf ≥ 30 lines ({lines})", lines >= 30,
                  "module looks like a stub")


# ──────────────────────────────────────────────────────────────
# 3. Environments
# ──────────────────────────────────────────────────────────────
def verify_environments():
    section("3. Environment Configurations")

    envs = [
        "environments/aws/dev/main.tf",
        "environments/aws/staging/main.tf",
        "environments/aws/prod/main.tf",
        "environments/azure/dev/main.tf",
        "environments/azure/staging/main.tf",
        "environments/azure/prod/main.tf",
        "environments/gcp/dev/main.tf",
        "environments/gcp/staging/main.tf",
        "environments/gcp/prod/main.tf",
    ]
    for env in envs:
        check(f"Env: {env}", (ROOT / env).is_file(),
              "create environment config with backend + module calls")


# ──────────────────────────────────────────────────────────────
# 4. CI/CD pipelines
# ──────────────────────────────────────────────────────────────
def verify_cicd():
    section("4. CI/CD Pipelines")

    pipelines = [
        ("ci-cd/github-actions/terraform.yml",     "GitHub Actions — Terraform plan/apply"),
        ("ci-cd/github-actions/security-scan.yml", "GitHub Actions — Security scan"),
        ("ci-cd/github-actions/drift-check.yml",   "GitHub Actions — Drift detection"),
        ("ci-cd/github-actions/release.yml",       "GitHub Actions — Release pipeline"),
        ("ci-cd/github-actions/policy-check.yml",  "GitHub Actions — OPA policy check"),
        ("ci-cd/github-actions/cost-report.yml",    "GitHub Actions — Infracost cost report"),
        ("ci-cd/github-actions/dependency-update.yml", "GitHub Actions — Dependency updates"),
        ("ci-cd/gitlab-ci/.gitlab-ci.yml",          "GitLab CI pipeline"),
    ]
    for path, label in pipelines:
        full = ROOT / path
        check(f"{label}", full.is_file(), f"create {path}")
        if full.is_file():
            size = len(full.read_text().splitlines())
            check(f"  {path} ≥ 50 lines ({size})", size >= 50, "file looks like a stub")


# ──────────────────────────────────────────────────────────────
# 5. Kubernetes manifests
# ──────────────────────────────────────────────────────────────
def verify_kubernetes():
    section("5. Kubernetes Manifests")

    k8s_files = [
        "kubernetes/helm-charts/microservice/Chart.yaml",
        "kubernetes/helm-charts/microservice/values.yaml",
        "kubernetes/kustomize/base/deployment.yaml",
        "kubernetes/kustomize/base/service.yaml",
        "kubernetes/kustomize/base/kustomization.yaml",
        "kubernetes/kustomize/overlays/production/kustomization.yaml",
        "kubernetes/kustomize/overlays/staging/kustomization.yaml",
        "kubernetes/kustomize/overlays/dev/kustomization.yaml",
    ]
    for f in k8s_files:
        check(f"K8s: {f}", (ROOT / f).is_file())


# ──────────────────────────────────────────────────────────────
# 6. Analysis scripts
# ──────────────────────────────────────────────────────────────
def verify_analysis():
    section("6. Analysis Scripts")

    scripts = [
        "analysis/security_compliance.py",
        "analysis/drift_detection.py",
        "analysis/iac_cost_analysis.py",
        "analysis/reliability_slo.py",
        "analysis/multi_cloud_benchmarking.py",
        "analysis/capacity_planning.py",
        "analysis/cost_optimization.py",
        "analysis/observability.py",
        "analysis/network_topology.py",
        "analysis/iam_audit.py",
    ]
    for script in scripts:
        path = ROOT / script
        check(f"Exists: {script}", path.is_file())
        if path.is_file():
            content = path.read_text()
            check(f"  Has __main__: {script}",
                  'if __name__ == "__main__"' in content,
                  "script has no entry point")
            lines = len(content.splitlines())
            check(f"  ≥ 100 lines ({lines}): {script}", lines >= 100,
                  "script looks incomplete")


# ──────────────────────────────────────────────────────────────
# 7. Python imports (can the analysis scripts be imported?)
# ──────────────────────────────────────────────────────────────
def verify_python_syntax():
    section("7. Python Syntax Check")

    py_files = list((ROOT / "analysis").glob("*.py")) + \
               list((ROOT / "scripts").glob("*.py"))

    for pyf in py_files:
        result = subprocess.run(
            [sys.executable, "-m", "py_compile", str(pyf)],
            capture_output=True, text=True
        )
        check(f"Syntax OK: {pyf.relative_to(ROOT)}",
              result.returncode == 0,
              result.stderr.strip())


# ──────────────────────────────────────────────────────────────
# 8. Ansible structure
# ──────────────────────────────────────────────────────────────
def verify_ansible():
    section("8. Ansible Structure")

    check("ansible/playbooks/site.yml",
          (ROOT / "ansible/playbooks/site.yml").is_file())
    check("ansible/playbooks/hardening.yml",
          (ROOT / "ansible/playbooks/hardening.yml").is_file())
    check("ansible/inventory/production.ini",
          (ROOT / "ansible/inventory/production.ini").is_file())

    roles_dir = ROOT / "ansible/roles"
    if roles_dir.exists():
        roles = [r.name for r in roles_dir.iterdir() if r.is_dir()]
        check(f"Ansible roles exist ({roles})", len(roles) >= 2)
        for role in roles:
            check(f"  Role {role} has tasks/main.yml",
                  (roles_dir / role / "tasks" / "main.yml").is_file())


# ──────────────────────────────────────────────────────────────
# 9. Packer templates
# ──────────────────────────────────────────────────────────────
def verify_packer():   # noqa: E302
    section("9. Packer Templates")

    packer_files = list((ROOT / "packer").glob("**/*.pkr.hcl"))
    check(f"At least 1 Packer template ({len(packer_files)} found)",
          len(packer_files) >= 1, "add packer/aws/amazon-linux.pkr.hcl")
    for pf in packer_files:
        lines = len(pf.read_text().splitlines())
        check(f"  {pf.relative_to(ROOT)} ≥ 50 lines ({lines})", lines >= 50)


# ──────────────────────────────────────────────────────────────
# 10. OPA policy bundle
# ──────────────────────────────────────────────────────────────
def verify_opa_policies():
    section("10. OPA / Conftest Policy Bundle")

    opa_files = [
        "policy/terraform/main.rego",
        "policy/kubernetes/main.rego",
    ]
    for f in opa_files:
        path = ROOT / f
        check(f"Policy: {f}", path.is_file(), f"create {f}")
        if path.is_file():
            lines = len(path.read_text().splitlines())
            check(f"  {f} ≥ 20 lines ({lines})", lines >= 20,
                  "policy file looks like a stub")

    # Verify at least one deny rule exists in each rego file
    for f in opa_files:
        path = ROOT / f
        if path.is_file():
            content = path.read_text()
            check(f"  {f} has deny rule", "deny " in content or "deny[" in content,
                  "add at least one deny rule")


# ──────────────────────────────────────────────────────────────
# 11. Scripts
# ──────────────────────────────────────────────────────────────
# ──────────────────────────────────────────────────────────────
# 11. Runbooks
# ──────────────────────────────────────────────────────────────
def verify_docs():
    section("11. Runbooks & Documentation")

    runbooks = [
        "docs/runbooks/incident-response.md",
        "docs/runbooks/cluster-scaling.md",
        "docs/runbooks/disaster-recovery.md",
        "docs/runbooks/database-failover.md",
    ]
    for rb in runbooks:
        path = ROOT / rb
        check(f"Runbook: {rb}", path.is_file(), f"create {rb}")
        if path.is_file():
            lines = len(path.read_text().splitlines())
            check(f"  {rb} ≥ 30 lines ({lines})", lines >= 30,
                  "runbook looks like a stub")


# ──────────────────────────────────────────────────────────────
# 12. Utility Scripts
# ──────────────────────────────────────────────────────────────
def verify_scripts():
    section("12. Utility Scripts")

    scripts = [
        "scripts/inventory.py",
    ]
    for script in scripts:
        path = ROOT / script
        check(f"Exists: {script}", path.is_file())
        if path.is_file():
            content = path.read_text()
            check(f"  Has __main__: {script}",
                  'if __name__ == "__main__"' in content,
                  "script has no entry point")
            lines = len(content.splitlines())
            check(f"  ≥ 50 lines ({lines}): {script}", lines >= 50,
                  "script looks incomplete")

    # inventory.py must define a Resource dataclass and discover_all function
    inv = ROOT / "scripts/inventory.py"
    if inv.is_file():
        content = inv.read_text()
        check("  inventory.py has Resource dataclass",
              "class Resource" in content,
              "add Resource dataclass")
        check("  inventory.py has discover_all function",
              "def discover_all" in content,
              "add discover_all() function")
        check("  inventory.py has tag compliance check",
              "tag_compliant" in content or "REQUIRED_TAGS" in content,
              "add tag compliance logic")


# ──────────────────────────────────────────────────────────────
# Main
# ──────────────────────────────────────────────────────────────
if __name__ == "__main__":
    print("╔══════════════════════════════════════════════════════════╗")
    print("║  Terraform Multi-Cloud Portfolio — Verification          ║")
    print("╚══════════════════════════════════════════════════════════╝")

    verify_structure()
    verify_tf_modules()
    verify_environments()
    verify_cicd()
    verify_kubernetes()
    verify_analysis()
    verify_python_syntax()
    verify_ansible()
    verify_packer()
    verify_opa_policies()
    verify_scripts()
    verify_docs()

    print(f"\n{'═' * 60}")
    total = PASS + FAIL
    pct = PASS / total * 100 if total else 0
    print(f"  Results: {PASS}/{total} checks passed ({pct:.0f}%)")
    if FAIL == 0:
        print("  ✅  All checks passed — portfolio is complete!")
    else:
        print(f"  ⚠   {FAIL} checks failed — see ✗ items above")
    print(f"{'═' * 60}")

    sys.exit(0 if FAIL == 0 else 1)
