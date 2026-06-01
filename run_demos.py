#!/usr/bin/env python3
"""
Terraform Multi-Cloud Portfolio — Interactive Demo Runner
=========================================================
Run: python run_demos.py
"""

import os
import sys
import subprocess
from pathlib import Path
from typing import Optional

ROOT_DIR = Path(__file__).parent
SCRIPTS_DIR = ROOT_DIR / "scripts"
ANALYSIS_DIR = ROOT_DIR / "analysis"


def clear_screen() -> None:
    os.system("cls" if os.name == "nt" else "clear")


def print_header() -> None:
    print("╔══════════════════════════════════════════════════════════════╗")
    print("║      TERRAFORM MULTI-CLOUD PORTFOLIO — Demo Runner           ║")
    print("╚══════════════════════════════════════════════════════════════╝")
    print()


def run_script(path: Path, cwd: Optional[Path] = None) -> None:
    """Run a Python or shell script, streaming output to stdout."""
    if not path.exists():
        print(f"  [ERROR] Not found: {path}")
        input("\n  Press Enter to continue...")
        return

    print(f"\n  Running: {path.relative_to(ROOT_DIR)}")
    print("  " + "─" * 56)
    try:
        cmd = [sys.executable, str(path)] if path.suffix == ".py" else ["bash", str(path)]
        subprocess.run(cmd, check=True, cwd=str(cwd or path.parent))
    except subprocess.CalledProcessError as exc:
        print(f"\n  [ERROR] Exited with code {exc.returncode}")
    except KeyboardInterrupt:
        print("\n  [Interrupted]")

    input("\n  Press Enter to continue...")


def submenu_analysis() -> None:
    while True:
        clear_screen()
        print_header()
        print("  Analytics Demos")
        print("  " + "─" * 40)
        print("  1.  IaC Security & Compliance (9 sections + charts)")
        print("  2.  Infrastructure Drift Detection (6 sections + charts)")
        print("  3.  Cost & FinOps Analysis (6 sections + charts)")
        print("  0.  Back")
        choice = input("\n  Choice: ").strip()
        if choice == "1":
            run_script(ANALYSIS_DIR / "security_compliance.py")
        elif choice == "2":
            run_script(ANALYSIS_DIR / "drift_detection.py")
        elif choice == "3":
            run_script(ANALYSIS_DIR / "iac_cost_analysis.py")
        elif choice == "0":
            break


def submenu_iac_tools() -> None:
    while True:
        clear_screen()
        print_header()
        print("  IaC Tooling")
        print("  " + "─" * 40)
        print("  1.  Generate Terraform module (iac_gen.py)")
        print("  2.  Generate TF module scaffolding (tf_module_gen.py)")
        print("  0.  Back")
        choice = input("\n  Choice: ").strip()
        if choice == "1":
            run_script(SCRIPTS_DIR / "iac_gen.py")
        elif choice == "2":
            run_script(SCRIPTS_DIR / "tf_module_gen.py")
        elif choice == "0":
            break


def submenu_infra_ops() -> None:
    while True:
        clear_screen()
        print_header()
        print("  Infrastructure Operations")
        print("  " + "─" * 40)
        print("  1.  Cost analysis (Infracost shell script)")
        print("  2.  Secret rotation")
        print("  3.  State management")
        print("  0.  Back")
        choice = input("\n  Choice: ").strip()
        if choice == "1":
            run_script(SCRIPTS_DIR / "cost-analysis.sh")
        elif choice == "2":
            run_script(SCRIPTS_DIR / "rotate-secrets.sh")
        elif choice == "3":
            run_script(SCRIPTS_DIR / "state-management.sh")
        elif choice == "0":
            break


def run_verify() -> None:
    """Run the portfolio verification script."""
    print("\n  Running portfolio verification…\n")
    verify = ROOT_DIR / "verify_terraform.py"
    try:
        result = subprocess.run(
            [sys.executable, str(verify)],
            cwd=str(ROOT_DIR)
        )
        if result.returncode == 0:
            print("\n  All checks passed!")
        else:
            print("\n  Some checks failed — see output above.")
    except KeyboardInterrupt:
        pass
    input("\n  Press Enter to continue...")


def main_menu() -> None:
    while True:
        clear_screen()
        print_header()
        print("  Select a category:")
        print()
        print("  1.  Analytics & Quantitative Models")
        print("  2.  IaC Code Generation Tools")
        print("  3.  Infrastructure Operations")
        print("  4.  Verify Portfolio Completeness")
        print()
        print("  0.  Exit")
        choice = input("\n  Choice: ").strip()
        if choice == "1":
            submenu_analysis()
        elif choice == "2":
            submenu_iac_tools()
        elif choice == "3":
            submenu_infra_ops()
        elif choice == "4":
            run_verify()
        elif choice == "0":
            print("\n  Goodbye!")
            sys.exit(0)


if __name__ == "__main__":
    main_menu()
