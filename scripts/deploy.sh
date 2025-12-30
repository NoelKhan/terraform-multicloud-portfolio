#!/usr/bin/env bash
# Terraform Infrastructure Deployment Script
# Multi-cloud deployment with safety checks and rollback support

set -euo pipefail

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

# Default values
ENVIRONMENT="${ENVIRONMENT:-dev}"
CLOUD="${CLOUD:-aws}"
ACTION="${ACTION:-plan}"
AUTO_APPROVE="${AUTO_APPROVE:-false}"
BACKUP_STATE="${BACKUP_STATE:-true}"
DRY_RUN="${DRY_RUN:-false}"

# Script directory
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(dirname "$SCRIPT_DIR")"

# Logging
log_info() { echo -e "${BLUE}[INFO]${NC} $1"; }
log_success() { echo -e "${GREEN}[SUCCESS]${NC} $1"; }
log_warning() { echo -e "${YELLOW}[WARNING]${NC} $1"; }
log_error() { echo -e "${RED}[ERROR]${NC} $1" >&2; }

# Help message
usage() {
    cat <<EOF
Usage: $(basename "$0") [OPTIONS]

Deploy or manage Terraform infrastructure across multiple cloud providers.

Options:
    -e, --environment   Environment (dev, staging, prod). Default: dev
    -c, --cloud         Cloud provider (aws, azure, gcp). Default: aws
    -a, --action        Action to perform (plan, apply, destroy, output). Default: plan
    -y, --auto-approve  Auto-approve changes without prompt
    -n, --dry-run       Show what would be done without making changes
    -h, --help          Show this help message

Examples:
    $(basename "$0") -e dev -c aws -a plan
    $(basename "$0") -e prod -c azure -a apply -y
    $(basename "$0") -e staging -c gcp -a destroy
EOF
}

# Parse arguments
parse_args() {
    while [[ $# -gt 0 ]]; do
        case $1 in
            -e|--environment)
                ENVIRONMENT="$2"
                shift 2
                ;;
            -c|--cloud)
                CLOUD="$2"
                shift 2
                ;;
            -a|--action)
                ACTION="$2"
                shift 2
                ;;
            -y|--auto-approve)
                AUTO_APPROVE="true"
                shift
                ;;
            -n|--dry-run)
                DRY_RUN="true"
                shift
                ;;
            -h|--help)
                usage
                exit 0
                ;;
            *)
                log_error "Unknown option: $1"
                usage
                exit 1
                ;;
        esac
    done
}

# Validate prerequisites
check_prerequisites() {
    log_info "Checking prerequisites..."

    # Check Terraform
    if ! command -v terraform &> /dev/null; then
        log_error "Terraform is not installed"
        exit 1
    fi
    local tf_version
    tf_version=$(terraform version -json | jq -r '.terraform_version')
    log_info "Terraform version: $tf_version"

    # Check cloud CLI tools
    case $CLOUD in
        aws)
            if ! command -v aws &> /dev/null; then
                log_error "AWS CLI is not installed"
                exit 1
            fi
            aws sts get-caller-identity > /dev/null 2>&1 || {
                log_error "Not authenticated with AWS"
                exit 1
            }
            log_info "AWS authentication verified"
            ;;
        azure)
            if ! command -v az &> /dev/null; then
                log_error "Azure CLI is not installed"
                exit 1
            fi
            az account show > /dev/null 2>&1 || {
                log_error "Not authenticated with Azure"
                exit 1
            }
            log_info "Azure authentication verified"
            ;;
        gcp)
            if ! command -v gcloud &> /dev/null; then
                log_error "Google Cloud SDK is not installed"
                exit 1
            fi
            gcloud auth list --filter=status:ACTIVE 2>/dev/null | grep -q ACTIVE || {
                log_error "Not authenticated with GCP"
                exit 1
            }
            log_info "GCP authentication verified"
            ;;
        *)
            log_error "Unsupported cloud provider: $CLOUD"
            exit 1
            ;;
    esac
}

# Validate environment
validate_environment() {
    local env_dir="${ROOT_DIR}/environments/${CLOUD}/${ENVIRONMENT}"
    
    if [[ ! -d "$env_dir" ]]; then
        log_error "Environment directory not found: $env_dir"
        exit 1
    fi
    
    log_info "Environment directory: $env_dir"
}

# Backup state
backup_state() {
    if [[ "$BACKUP_STATE" != "true" ]]; then
        return
    fi

    log_info "Backing up Terraform state..."
    
    local backup_dir="${ROOT_DIR}/backups/${CLOUD}/${ENVIRONMENT}"
    local timestamp
    timestamp=$(date +%Y%m%d_%H%M%S)
    
    mkdir -p "$backup_dir"
    
    local env_dir="${ROOT_DIR}/environments/${CLOUD}/${ENVIRONMENT}"
    if [[ -f "${env_dir}/terraform.tfstate" ]]; then
        cp "${env_dir}/terraform.tfstate" "${backup_dir}/terraform.tfstate.${timestamp}"
        log_success "State backed up to: ${backup_dir}/terraform.tfstate.${timestamp}"
    fi
}

# Initialize Terraform
terraform_init() {
    log_info "Initializing Terraform..."
    
    local env_dir="${ROOT_DIR}/environments/${CLOUD}/${ENVIRONMENT}"
    cd "$env_dir"
    
    terraform init -upgrade
    
    log_success "Terraform initialized"
}

# Run Terraform plan
terraform_plan() {
    log_info "Running Terraform plan..."
    
    local env_dir="${ROOT_DIR}/environments/${CLOUD}/${ENVIRONMENT}"
    cd "$env_dir"
    
    terraform plan -out=tfplan -detailed-exitcode || {
        local exit_code=$?
        if [[ $exit_code -eq 2 ]]; then
            log_warning "Changes detected in plan"
            return 2
        elif [[ $exit_code -eq 1 ]]; then
            log_error "Terraform plan failed"
            return 1
        fi
    }
    
    log_success "Terraform plan completed"
}

# Run Terraform apply
terraform_apply() {
    log_info "Running Terraform apply..."
    
    local env_dir="${ROOT_DIR}/environments/${CLOUD}/${ENVIRONMENT}"
    cd "$env_dir"
    
    backup_state
    
    if [[ "$DRY_RUN" == "true" ]]; then
        log_warning "Dry run mode - skipping apply"
        return 0
    fi
    
    local apply_args=()
    if [[ "$AUTO_APPROVE" == "true" ]]; then
        apply_args+=("-auto-approve")
    fi
    
    if [[ -f "tfplan" ]]; then
        terraform apply "${apply_args[@]}" tfplan
    else
        terraform apply "${apply_args[@]}"
    fi
    
    log_success "Terraform apply completed"
}

# Run Terraform destroy
terraform_destroy() {
    log_warning "Running Terraform destroy..."
    
    local env_dir="${ROOT_DIR}/environments/${CLOUD}/${ENVIRONMENT}"
    cd "$env_dir"
    
    # Extra confirmation for production
    if [[ "$ENVIRONMENT" == "prod" && "$AUTO_APPROVE" != "true" ]]; then
        log_warning "You are about to destroy PRODUCTION infrastructure!"
        read -r -p "Type 'destroy-prod' to confirm: " confirm
        if [[ "$confirm" != "destroy-prod" ]]; then
            log_error "Destruction cancelled"
            exit 1
        fi
    fi
    
    backup_state
    
    if [[ "$DRY_RUN" == "true" ]]; then
        log_warning "Dry run mode - skipping destroy"
        terraform plan -destroy
        return 0
    fi
    
    local destroy_args=()
    if [[ "$AUTO_APPROVE" == "true" ]]; then
        destroy_args+=("-auto-approve")
    fi
    
    terraform destroy "${destroy_args[@]}"
    
    log_success "Terraform destroy completed"
}

# Show outputs
terraform_output() {
    log_info "Showing Terraform outputs..."
    
    local env_dir="${ROOT_DIR}/environments/${CLOUD}/${ENVIRONMENT}"
    cd "$env_dir"
    
    terraform output -json | jq .
}

# Main function
main() {
    parse_args "$@"
    
    log_info "======================================"
    log_info "Terraform Deployment Script"
    log_info "======================================"
    log_info "Environment: $ENVIRONMENT"
    log_info "Cloud: $CLOUD"
    log_info "Action: $ACTION"
    log_info "Auto-approve: $AUTO_APPROVE"
    log_info "Dry-run: $DRY_RUN"
    log_info "======================================"
    
    check_prerequisites
    validate_environment
    terraform_init
    
    case $ACTION in
        plan)
            terraform_plan
            ;;
        apply)
            terraform_plan
            terraform_apply
            ;;
        destroy)
            terraform_destroy
            ;;
        output)
            terraform_output
            ;;
        *)
            log_error "Unknown action: $ACTION"
            exit 1
            ;;
    esac
    
    log_success "Deployment script completed successfully"
}

main "$@"
