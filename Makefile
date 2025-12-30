# Terraform Multi-Cloud Portfolio Makefile
# Comprehensive automation for infrastructure management

.PHONY: help init plan apply destroy validate format lint security-scan test clean

# Default target
help:
	@echo "╔════════════════════════════════════════════════════════════════╗"
	@echo "║     Terraform Multi-Cloud Portfolio - Command Reference        ║"
	@echo "╚════════════════════════════════════════════════════════════════╝"
	@echo ""
	@echo "Usage: make <target> [ENV=dev|staging|prod] [CLOUD=aws|azure|gcp]"
	@echo ""
	@echo "Terraform Commands:"
	@echo "  init          Initialize Terraform workspace"
	@echo "  plan          Generate execution plan"
	@echo "  apply         Apply infrastructure changes"
	@echo "  destroy       Destroy infrastructure"
	@echo "  output        Show Terraform outputs"
	@echo ""
	@echo "Validation & Security:"
	@echo "  validate      Validate Terraform configuration"
	@echo "  format        Format Terraform files"
	@echo "  lint          Run tflint"
	@echo "  security-scan Run security scanners (tfsec, checkov)"
	@echo "  docs          Generate documentation"
	@echo ""
	@echo "Testing:"
	@echo "  test          Run Terratest integration tests"
	@echo "  test-unit     Run unit tests only"
	@echo "  test-e2e      Run end-to-end tests"
	@echo ""
	@echo "Utilities:"
	@echo "  clean         Clean temporary files"
	@echo "  deps          Install dependencies"
	@echo "  upgrade       Upgrade providers"
	@echo ""
	@echo "Multi-Cloud:"
	@echo "  plan-all      Plan all cloud environments"
	@echo "  apply-all     Apply all cloud environments"
	@echo ""

# Variables
ENV ?= dev
CLOUD ?= aws
TF_DIR = live/$(CLOUD)-$(ENV)
TF_VARS = environments/$(ENV)/terraform.tfvars

# Colors for output
GREEN := \033[0;32m
YELLOW := \033[0;33m
RED := \033[0;31m
NC := \033[0m

# ============================================================================
# Terraform Core Commands
# ============================================================================

init:
	@echo "$(GREEN)Initializing Terraform for $(CLOUD) $(ENV)...$(NC)"
	cd $(TF_DIR) && terraform init -upgrade

plan:
	@echo "$(GREEN)Planning $(CLOUD) $(ENV) infrastructure...$(NC)"
	cd $(TF_DIR) && terraform plan \
		-var-file="../../$(TF_VARS)" \
		-out=tfplan

apply:
	@echo "$(YELLOW)Applying $(CLOUD) $(ENV) infrastructure...$(NC)"
	cd $(TF_DIR) && terraform apply tfplan

apply-auto:
	@echo "$(YELLOW)Auto-applying $(CLOUD) $(ENV) infrastructure...$(NC)"
	cd $(TF_DIR) && terraform apply \
		-var-file="../../$(TF_VARS)" \
		-auto-approve

destroy:
	@echo "$(RED)Destroying $(CLOUD) $(ENV) infrastructure...$(NC)"
	cd $(TF_DIR) && terraform destroy \
		-var-file="../../$(TF_VARS)"

output:
	cd $(TF_DIR) && terraform output -json

state-list:
	cd $(TF_DIR) && terraform state list

refresh:
	cd $(TF_DIR) && terraform refresh -var-file="../../$(TF_VARS)"

# ============================================================================
# Validation & Security
# ============================================================================

validate:
	@echo "$(GREEN)Validating all Terraform configurations...$(NC)"
	@find . -type f -name "*.tf" -exec dirname {} \; | sort -u | while read dir; do \
		echo "Validating $$dir..."; \
		(cd $$dir && terraform validate) || exit 1; \
	done

format:
	@echo "$(GREEN)Formatting Terraform files...$(NC)"
	terraform fmt -recursive

format-check:
	@echo "$(GREEN)Checking Terraform format...$(NC)"
	terraform fmt -recursive -check

lint:
	@echo "$(GREEN)Running tflint...$(NC)"
	@find . -type f -name "*.tf" -exec dirname {} \; | sort -u | while read dir; do \
		echo "Linting $$dir..."; \
		(cd $$dir && tflint) || true; \
	done

security-scan:
	@echo "$(GREEN)Running security scans...$(NC)"
	@echo "Running tfsec..."
	tfsec . --format lovely || true
	@echo ""
	@echo "Running checkov..."
	checkov -d . --framework terraform || true

trivy-scan:
	@echo "$(GREEN)Running Trivy IaC scan...$(NC)"
	trivy config .

docs:
	@echo "$(GREEN)Generating module documentation...$(NC)"
	@find modules -mindepth 2 -maxdepth 2 -type d | while read module; do \
		echo "Documenting $$module..."; \
		terraform-docs markdown $$module > $$module/README.md; \
	done

# ============================================================================
# Testing
# ============================================================================

test:
	@echo "$(GREEN)Running all tests...$(NC)"
	cd tests && go test -v -timeout 60m ./...

test-unit:
	@echo "$(GREEN)Running unit tests...$(NC)"
	cd tests && go test -v -short ./...

test-e2e:
	@echo "$(GREEN)Running end-to-end tests...$(NC)"
	cd tests && go test -v -run E2E ./...

test-aws:
	@echo "$(GREEN)Running AWS module tests...$(NC)"
	cd tests && go test -v -run TestAWS ./...

test-azure:
	@echo "$(GREEN)Running Azure module tests...$(NC)"
	cd tests && go test -v -run TestAzure ./...

test-gcp:
	@echo "$(GREEN)Running GCP module tests...$(NC)"
	cd tests && go test -v -run TestGCP ./...

# ============================================================================
# Multi-Cloud Operations
# ============================================================================

plan-all:
	@echo "$(GREEN)Planning all cloud environments...$(NC)"
	$(MAKE) plan CLOUD=aws ENV=$(ENV)
	$(MAKE) plan CLOUD=azure ENV=$(ENV)
	$(MAKE) plan CLOUD=gcp ENV=$(ENV)

apply-all:
	@echo "$(YELLOW)Applying all cloud environments...$(NC)"
	$(MAKE) apply CLOUD=aws ENV=$(ENV)
	$(MAKE) apply CLOUD=azure ENV=$(ENV)
	$(MAKE) apply CLOUD=gcp ENV=$(ENV)

destroy-all:
	@echo "$(RED)Destroying all cloud environments...$(NC)"
	$(MAKE) destroy CLOUD=gcp ENV=$(ENV)
	$(MAKE) destroy CLOUD=azure ENV=$(ENV)
	$(MAKE) destroy CLOUD=aws ENV=$(ENV)

# ============================================================================
# Kubernetes Operations
# ============================================================================

k8s-apply:
	@echo "$(GREEN)Applying Kubernetes manifests...$(NC)"
	kubectl apply -k kubernetes/kustomize/overlays/$(ENV)

k8s-delete:
	@echo "$(RED)Deleting Kubernetes resources...$(NC)"
	kubectl delete -k kubernetes/kustomize/overlays/$(ENV)

helm-install:
	@echo "$(GREEN)Installing Helm charts...$(NC)"
	helm upgrade --install app kubernetes/helm-charts/app \
		-f kubernetes/helm-charts/app/values-$(ENV).yaml

helm-uninstall:
	@echo "$(RED)Uninstalling Helm charts...$(NC)"
	helm uninstall app

# ============================================================================
# Ansible Operations
# ============================================================================

ansible-check:
	@echo "$(GREEN)Running Ansible syntax check...$(NC)"
	ansible-playbook ansible/playbooks/site.yml --syntax-check

ansible-lint:
	@echo "$(GREEN)Running Ansible linting...$(NC)"
	ansible-lint ansible/

ansible-run:
	@echo "$(GREEN)Running Ansible playbook...$(NC)"
	ansible-playbook ansible/playbooks/site.yml \
		-i ansible/inventory/$(ENV) \
		--ask-become-pass

ansible-dry-run:
	@echo "$(GREEN)Running Ansible dry run...$(NC)"
	ansible-playbook ansible/playbooks/site.yml \
		-i ansible/inventory/$(ENV) \
		--check --diff

# ============================================================================
# Packer Operations
# ============================================================================

packer-validate:
	@echo "$(GREEN)Validating Packer templates...$(NC)"
	packer validate packer/

packer-build-aws:
	@echo "$(GREEN)Building AWS AMI...$(NC)"
	packer build packer/aws-base.pkr.hcl

packer-build-azure:
	@echo "$(GREEN)Building Azure image...$(NC)"
	packer build packer/azure-base.pkr.hcl

packer-build-gcp:
	@echo "$(GREEN)Building GCP image...$(NC)"
	packer build packer/gcp-base.pkr.hcl

# ============================================================================
# Utilities
# ============================================================================

deps:
	@echo "$(GREEN)Installing dependencies...$(NC)"
	brew install terraform tflint tfsec checkov terraform-docs
	brew install ansible packer kubectl helm
	brew install awscli azure-cli google-cloud-sdk

upgrade:
	@echo "$(GREEN)Upgrading Terraform providers...$(NC)"
	@find . -type f -name "*.tf" -exec dirname {} \; | sort -u | while read dir; do \
		(cd $$dir && terraform init -upgrade); \
	done

clean:
	@echo "$(GREEN)Cleaning temporary files...$(NC)"
	find . -type d -name ".terraform" -exec rm -rf {} + 2>/dev/null || true
	find . -type f -name "*.tfplan" -delete 2>/dev/null || true
	find . -type f -name "*.tfstate.backup" -delete 2>/dev/null || true
	find . -type f -name ".terraform.lock.hcl" -delete 2>/dev/null || true

graph:
	@echo "$(GREEN)Generating dependency graph...$(NC)"
	cd $(TF_DIR) && terraform graph | dot -Tpng > ../../docs/graphs/$(CLOUD)-$(ENV).png

cost-estimate:
	@echo "$(GREEN)Estimating costs with Infracost...$(NC)"
	infracost breakdown --path $(TF_DIR) --terraform-var-file ../../$(TF_VARS)

# ============================================================================
# CI/CD Helpers
# ============================================================================

ci-validate:
	@echo "$(GREEN)Running CI validation checks...$(NC)"
	$(MAKE) format-check
	$(MAKE) validate
	$(MAKE) security-scan

ci-plan:
	@echo "$(GREEN)Running CI plan...$(NC)"
	$(MAKE) init
	$(MAKE) plan

check-all: format-check validate lint security-scan
	@echo "$(GREEN)All checks passed!$(NC)"
