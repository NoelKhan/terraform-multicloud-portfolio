#!/usr/bin/env bash
# State Management Script
# Backup, restore, and migrate Terraform state

set -euo pipefail

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

# Logging
log_info() { echo -e "${BLUE}[INFO]${NC} $1"; }
log_success() { echo -e "${GREEN}[SUCCESS]${NC} $1"; }
log_warning() { echo -e "${YELLOW}[WARNING]${NC} $1"; }
log_error() { echo -e "${RED}[ERROR]${NC} $1" >&2; }

# Script directory
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(dirname "$SCRIPT_DIR")"

# Default values
ACTION="${ACTION:-backup}"
ENVIRONMENT="${ENVIRONMENT:-dev}"
CLOUD="${CLOUD:-aws}"
BACKUP_DIR="${BACKUP_DIR:-${ROOT_DIR}/backups}"

usage() {
    cat <<EOF
Usage: $(basename "$0") [OPTIONS] ACTION

Manage Terraform state files.

Actions:
    backup      Backup current state
    restore     Restore from backup
    list        List available backups
    migrate     Migrate state to new backend
    import      Import existing resource
    remove      Remove resource from state

Options:
    -e, --environment   Environment (dev, staging, prod). Default: dev
    -c, --cloud         Cloud provider (aws, azure, gcp). Default: aws
    -b, --backup-dir    Backup directory. Default: ./backups
    -f, --file          Backup file (for restore)
    -h, --help          Show this help message

Examples:
    $(basename "$0") backup -e dev -c aws
    $(basename "$0") restore -e dev -c aws -f terraform.tfstate.20231201
    $(basename "$0") list -e prod -c azure
    $(basename "$0") migrate -e staging -c gcp
EOF
}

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
            -b|--backup-dir)
                BACKUP_DIR="$2"
                shift 2
                ;;
            -f|--file)
                BACKUP_FILE="$2"
                shift 2
                ;;
            -h|--help)
                usage
                exit 0
                ;;
            backup|restore|list|migrate|import|remove)
                ACTION="$1"
                shift
                ;;
            *)
                log_error "Unknown option: $1"
                usage
                exit 1
                ;;
        esac
    done
}

# Backup state
backup_state() {
    log_info "Backing up Terraform state..."
    
    local env_dir="${ROOT_DIR}/environments/${CLOUD}/${ENVIRONMENT}"
    local backup_path="${BACKUP_DIR}/${CLOUD}/${ENVIRONMENT}"
    local timestamp
    timestamp=$(date +%Y%m%d_%H%M%S)
    
    mkdir -p "$backup_path"
    cd "$env_dir"
    
    # For remote backend, pull state first
    if grep -q 'backend "s3"\|backend "azurerm"\|backend "gcs"' *.tf 2>/dev/null; then
        log_info "Remote backend detected, pulling state..."
        terraform state pull > "${backup_path}/terraform.tfstate.${timestamp}"
    elif [[ -f "terraform.tfstate" ]]; then
        cp "terraform.tfstate" "${backup_path}/terraform.tfstate.${timestamp}"
    else
        log_error "No state file found"
        exit 1
    fi
    
    # Create checksum
    if command -v sha256sum &> /dev/null; then
        sha256sum "${backup_path}/terraform.tfstate.${timestamp}" > "${backup_path}/terraform.tfstate.${timestamp}.sha256"
    elif command -v shasum &> /dev/null; then
        shasum -a 256 "${backup_path}/terraform.tfstate.${timestamp}" > "${backup_path}/terraform.tfstate.${timestamp}.sha256"
    fi
    
    # Compress backup
    gzip -k "${backup_path}/terraform.tfstate.${timestamp}"
    
    log_success "State backed up to: ${backup_path}/terraform.tfstate.${timestamp}"
    
    # Cleanup old backups (keep last 10)
    cleanup_old_backups "$backup_path"
}

# Cleanup old backups
cleanup_old_backups() {
    local backup_path="$1"
    local keep_count=10
    
    log_info "Cleaning up old backups (keeping last $keep_count)..."
    
    # Find and remove old backup files
    local files
    files=$(find "$backup_path" -name "terraform.tfstate.*" -type f ! -name "*.sha256" ! -name "*.gz" | sort -r | tail -n +$((keep_count + 1)))
    
    if [[ -n "$files" ]]; then
        echo "$files" | while read -r file; do
            rm -f "$file" "${file}.sha256" "${file}.gz"
            log_info "Removed old backup: $file"
        done
    fi
}

# Restore state
restore_state() {
    if [[ -z "${BACKUP_FILE:-}" ]]; then
        log_error "Backup file not specified. Use -f option."
        exit 1
    fi
    
    local backup_path="${BACKUP_DIR}/${CLOUD}/${ENVIRONMENT}"
    local backup_file="${backup_path}/${BACKUP_FILE}"
    
    if [[ ! -f "$backup_file" ]]; then
        # Check for gzipped version
        if [[ -f "${backup_file}.gz" ]]; then
            gunzip -k "${backup_file}.gz"
        else
            log_error "Backup file not found: $backup_file"
            exit 1
        fi
    fi
    
    # Verify checksum if available
    if [[ -f "${backup_file}.sha256" ]]; then
        log_info "Verifying checksum..."
        if command -v sha256sum &> /dev/null; then
            sha256sum -c "${backup_file}.sha256" || {
                log_error "Checksum verification failed"
                exit 1
            }
        elif command -v shasum &> /dev/null; then
            shasum -a 256 -c "${backup_file}.sha256" || {
                log_error "Checksum verification failed"
                exit 1
            }
        fi
    fi
    
    local env_dir="${ROOT_DIR}/environments/${CLOUD}/${ENVIRONMENT}"
    cd "$env_dir"
    
    # Backup current state before restore
    if [[ -f "terraform.tfstate" ]]; then
        local timestamp
        timestamp=$(date +%Y%m%d_%H%M%S)
        cp "terraform.tfstate" "terraform.tfstate.pre-restore.${timestamp}"
        log_info "Current state backed up to: terraform.tfstate.pre-restore.${timestamp}"
    fi
    
    # For remote backend, push state
    if grep -q 'backend "s3"\|backend "azurerm"\|backend "gcs"' *.tf 2>/dev/null; then
        log_info "Remote backend detected, pushing state..."
        terraform state push "$backup_file"
    else
        cp "$backup_file" "terraform.tfstate"
    fi
    
    log_success "State restored from: $backup_file"
}

# List backups
list_backups() {
    local backup_path="${BACKUP_DIR}/${CLOUD}/${ENVIRONMENT}"
    
    if [[ ! -d "$backup_path" ]]; then
        log_warning "No backups found for ${CLOUD}/${ENVIRONMENT}"
        return
    fi
    
    log_info "Available backups for ${CLOUD}/${ENVIRONMENT}:"
    echo ""
    
    find "$backup_path" -name "terraform.tfstate.*" -type f ! -name "*.sha256" ! -name "*.gz" | sort -r | while read -r file; do
        local filename
        filename=$(basename "$file")
        local size
        size=$(du -h "$file" | cut -f1)
        local date
        date=$(stat -f "%Sm" -t "%Y-%m-%d %H:%M:%S" "$file" 2>/dev/null || stat --format="%y" "$file" 2>/dev/null | cut -d. -f1)
        
        printf "  %-40s %8s  %s\n" "$filename" "$size" "$date"
    done
}

# Migrate state
migrate_state() {
    log_info "Migrating Terraform state..."
    
    local env_dir="${ROOT_DIR}/environments/${CLOUD}/${ENVIRONMENT}"
    cd "$env_dir"
    
    # Backup before migration
    backup_state
    
    # Re-initialize with migration
    terraform init -migrate-state
    
    log_success "State migration completed"
}

# Import resource
import_resource() {
    log_info "Importing resource into Terraform state..."
    
    if [[ -z "${RESOURCE_ADDRESS:-}" || -z "${RESOURCE_ID:-}" ]]; then
        log_error "Resource address and ID required"
        echo "Usage: RESOURCE_ADDRESS=aws_instance.example RESOURCE_ID=i-12345 $(basename "$0") import"
        exit 1
    fi
    
    local env_dir="${ROOT_DIR}/environments/${CLOUD}/${ENVIRONMENT}"
    cd "$env_dir"
    
    # Backup before import
    backup_state
    
    terraform import "$RESOURCE_ADDRESS" "$RESOURCE_ID"
    
    log_success "Resource imported: $RESOURCE_ADDRESS"
}

# Remove resource from state
remove_resource() {
    log_info "Removing resource from Terraform state..."
    
    if [[ -z "${RESOURCE_ADDRESS:-}" ]]; then
        log_error "Resource address required"
        echo "Usage: RESOURCE_ADDRESS=aws_instance.example $(basename "$0") remove"
        exit 1
    fi
    
    local env_dir="${ROOT_DIR}/environments/${CLOUD}/${ENVIRONMENT}"
    cd "$env_dir"
    
    # Backup before removal
    backup_state
    
    terraform state rm "$RESOURCE_ADDRESS"
    
    log_success "Resource removed from state: $RESOURCE_ADDRESS"
}

main() {
    parse_args "$@"
    
    log_info "======================================"
    log_info "Terraform State Management"
    log_info "======================================"
    log_info "Action: $ACTION"
    log_info "Environment: $ENVIRONMENT"
    log_info "Cloud: $CLOUD"
    log_info "======================================"
    
    case $ACTION in
        backup)
            backup_state
            ;;
        restore)
            restore_state
            ;;
        list)
            list_backups
            ;;
        migrate)
            migrate_state
            ;;
        import)
            import_resource
            ;;
        remove)
            remove_resource
            ;;
        *)
            log_error "Unknown action: $ACTION"
            usage
            exit 1
            ;;
    esac
}

main "$@"
