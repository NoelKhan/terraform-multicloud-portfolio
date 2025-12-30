#!/usr/bin/env python3
import os
import sys
import subprocess

# Configuration
ROOT_DIR = os.path.dirname(os.path.abspath(__file__))
SCRIPTS_DIR = os.path.join(ROOT_DIR, "scripts")

def clear_screen():
    os.system('cls' if os.name == 'nt' else 'clear')

def print_header():
    print("╔══════════════════════════════════════════════════════════════╗")
    print("║       TERRAFORM MULTICLOUD - INFRASTRUCTURE MANAGER          ║")
    print("╚══════════════════════════════════════════════════════════════╝")

def run_script(script_name):
    script_path = os.path.join(SCRIPTS_DIR, script_name)
    if not os.path.exists(script_path):
        print(f"\n[ERROR] Script not found: {script_path}")
        input("\n[PRESS ENTER TO CONTINUE]")
        return

    print(f"\n[EXEC] Running {script_name}...")
    try:
        if script_name.endswith(".py"):
             subprocess.run([sys.executable, script_path], check=True, cwd=ROOT_DIR)
        else:
             subprocess.run(["bash", script_path], check=True, cwd=ROOT_DIR)
    except subprocess.CalledProcessError as e:
        print(f"\n[ERROR] Script failed with exit code {e.returncode}.")
    except Exception as e:
        print(f"\n[ERROR] Execution failed: {e}")
    
    input("\n[PRESS ENTER TO CONTINUE]")

def menu():
    while True:
        clear_screen()
        print_header()
        print("\nSelect an Operation:")
        print("1.  🚀 Deploy Infrastructure (Apply)")
        print("2.  💰 Cost Analysis (Infracost)")
        print("3.  🔐 Rotate Secrets")
        print("4.  📝 Generate IaC Code (Python Generator)")
        print("5.  💾 State Management")
        print("0.  Exit")
        
        choice = input("\nEnter choice: ")
        
        if choice == '1':
            run_script("deploy.sh")
        elif choice == '2':
            run_script("cost-analysis.sh")
        elif choice == '3':
            run_script("rotate-secrets.sh")
        elif choice == '4':
            run_script("iac_gen.py")
        elif choice == '5':
            run_script("state-management.sh")
        elif choice == '0':
            print("Goodbye!")
            sys.exit(0)

if __name__ == "__main__":
    menu()
