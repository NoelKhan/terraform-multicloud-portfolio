#!/usr/bin/env bash
# Secret Rotation Script
# Rotate secrets across cloud providers and update dependent resources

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

# Default values
CLOUD="${CLOUD:-aws}"
SECRET_TYPE="${SECRET_TYPE:-database}"
DRY_RUN="${DRY_RUN:-false}"

usage() {
    cat <<EOF
Usage: $(basename "$0") [OPTIONS]

Rotate secrets and credentials across cloud providers.

Options:
    -c, --cloud         Cloud provider (aws, azure, gcp). Default: aws
    -t, --type          Secret type (database, api-key, ssh-key, tls-cert). Default: database
    -s, --secret-name   Specific secret name to rotate
    -n, --dry-run       Show what would be done without making changes
    -h, --help          Show this help message

Secret Types:
    database    Rotate database passwords
    api-key     Rotate API keys and tokens
    ssh-key     Rotate SSH keys
    tls-cert    Rotate TLS certificates

Examples:
    $(basename "$0") -c aws -t database
    $(basename "$0") -c azure -t api-key -s myapp-api-key
    $(basename "$0") -c gcp -t tls-cert --dry-run
EOF
}

parse_args() {
    while [[ $# -gt 0 ]]; do
        case $1 in
            -c|--cloud)
                CLOUD="$2"
                shift 2
                ;;
            -t|--type)
                SECRET_TYPE="$2"
                shift 2
                ;;
            -s|--secret-name)
                SECRET_NAME="$2"
                shift 2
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

# Generate strong password
generate_password() {
    local length="${1:-32}"
    openssl rand -base64 "$length" | tr -d '/+=' | head -c "$length"
}

# Generate API key
generate_api_key() {
    openssl rand -hex 32
}

# AWS secret rotation
rotate_aws_secret() {
    log_info "Rotating AWS secrets..."
    
    case $SECRET_TYPE in
        database)
            rotate_aws_database_secret
            ;;
        api-key)
            rotate_aws_api_key
            ;;
        ssh-key)
            rotate_aws_ssh_key
            ;;
        tls-cert)
            rotate_aws_tls_cert
            ;;
    esac
}

rotate_aws_database_secret() {
    log_info "Rotating database credentials in AWS Secrets Manager..."
    
    local secret_name="${SECRET_NAME:-rds/production/master}"
    
    if [[ "$DRY_RUN" == "true" ]]; then
        log_warning "DRY RUN: Would rotate secret $secret_name"
        return
    fi
    
    # Check if secret exists
    if ! aws secretsmanager describe-secret --secret-id "$secret_name" &>/dev/null; then
        log_error "Secret not found: $secret_name"
        exit 1
    fi
    
    # Generate new password
    local new_password
    new_password=$(generate_password 32)
    
    # Get current secret
    local current_secret
    current_secret=$(aws secretsmanager get-secret-value --secret-id "$secret_name" --query 'SecretString' --output text)
    
    # Update password in secret
    local updated_secret
    updated_secret=$(echo "$current_secret" | jq --arg pw "$new_password" '.password = $pw')
    
    # Store new version
    aws secretsmanager put-secret-value \
        --secret-id "$secret_name" \
        --secret-string "$updated_secret"
    
    log_success "AWS database secret rotated: $secret_name"
    
    # Trigger Lambda for RDS password update if configured
    if aws lambda get-function --function-name "secret-rotation-$secret_name" &>/dev/null; then
        log_info "Triggering rotation Lambda..."
        aws secretsmanager rotate-secret --secret-id "$secret_name"
    fi
}

rotate_aws_api_key() {
    log_info "Rotating API keys in AWS..."
    
    local secret_name="${SECRET_NAME:-api-keys/production}"
    
    if [[ "$DRY_RUN" == "true" ]]; then
        log_warning "DRY RUN: Would rotate API key $secret_name"
        return
    fi
    
    local new_api_key
    new_api_key=$(generate_api_key)
    
    # Get current secret and add new key
    local current_secret
    current_secret=$(aws secretsmanager get-secret-value --secret-id "$secret_name" --query 'SecretString' --output text 2>/dev/null || echo '{}')
    
    # Create new version with old key as backup
    local updated_secret
    updated_secret=$(echo "$current_secret" | jq --arg key "$new_api_key" '.previous_key = .current_key | .current_key = $key | .rotated_at = now')
    
    aws secretsmanager put-secret-value \
        --secret-id "$secret_name" \
        --secret-string "$updated_secret"
    
    log_success "AWS API key rotated: $secret_name"
}

rotate_aws_ssh_key() {
    log_info "Rotating SSH keys in AWS..."
    
    local key_name="${SECRET_NAME:-ec2-access-key}"
    
    if [[ "$DRY_RUN" == "true" ]]; then
        log_warning "DRY RUN: Would rotate SSH key $key_name"
        return
    fi
    
    # Generate new key pair
    local temp_dir
    temp_dir=$(mktemp -d)
    ssh-keygen -t rsa -b 4096 -f "${temp_dir}/new_key" -N "" -q
    
    # Import new key to EC2
    local new_key_name="${key_name}-$(date +%Y%m%d)"
    aws ec2 import-key-pair \
        --key-name "$new_key_name" \
        --public-key-material "fileb://${temp_dir}/new_key.pub"
    
    # Store private key in Secrets Manager
    aws secretsmanager put-secret-value \
        --secret-id "ssh-keys/${new_key_name}" \
        --secret-string "$(cat "${temp_dir}/new_key")"
    
    # Cleanup
    rm -rf "$temp_dir"
    
    log_success "AWS SSH key rotated: $new_key_name"
    log_warning "Remember to update instances to use new key"
}

rotate_aws_tls_cert() {
    log_info "Rotating TLS certificates in AWS ACM..."
    
    local domain="${SECRET_NAME:-example.com}"
    
    if [[ "$DRY_RUN" == "true" ]]; then
        log_warning "DRY RUN: Would request new certificate for $domain"
        return
    fi
    
    # Request new certificate
    local cert_arn
    cert_arn=$(aws acm request-certificate \
        --domain-name "$domain" \
        --validation-method DNS \
        --query 'CertificateArn' \
        --output text)
    
    log_success "New certificate requested: $cert_arn"
    log_warning "Complete DNS validation to activate certificate"
}

# Azure secret rotation
rotate_azure_secret() {
    log_info "Rotating Azure secrets..."
    
    case $SECRET_TYPE in
        database)
            rotate_azure_database_secret
            ;;
        api-key)
            rotate_azure_api_key
            ;;
        ssh-key)
            rotate_azure_ssh_key
            ;;
        tls-cert)
            rotate_azure_tls_cert
            ;;
    esac
}

rotate_azure_database_secret() {
    log_info "Rotating database credentials in Azure Key Vault..."
    
    local vault_name="${VAULT_NAME:-production-vault}"
    local secret_name="${SECRET_NAME:-db-password}"
    
    if [[ "$DRY_RUN" == "true" ]]; then
        log_warning "DRY RUN: Would rotate secret $secret_name in vault $vault_name"
        return
    fi
    
    local new_password
    new_password=$(generate_password 32)
    
    # Set new secret version
    az keyvault secret set \
        --vault-name "$vault_name" \
        --name "$secret_name" \
        --value "$new_password" \
        --tags rotated="$(date -Iseconds)"
    
    log_success "Azure database secret rotated: $secret_name"
}

rotate_azure_api_key() {
    log_info "Rotating API keys in Azure Key Vault..."
    
    local vault_name="${VAULT_NAME:-production-vault}"
    local secret_name="${SECRET_NAME:-api-key}"
    
    if [[ "$DRY_RUN" == "true" ]]; then
        log_warning "DRY RUN: Would rotate API key $secret_name"
        return
    fi
    
    local new_api_key
    new_api_key=$(generate_api_key)
    
    az keyvault secret set \
        --vault-name "$vault_name" \
        --name "$secret_name" \
        --value "$new_api_key"
    
    log_success "Azure API key rotated: $secret_name"
}

rotate_azure_ssh_key() {
    log_info "Rotating SSH keys in Azure..."
    
    local resource_group="${RESOURCE_GROUP:-production-rg}"
    local key_name="${SECRET_NAME:-vm-ssh-key}"
    
    if [[ "$DRY_RUN" == "true" ]]; then
        log_warning "DRY RUN: Would rotate SSH key $key_name"
        return
    fi
    
    # Generate new key pair
    local temp_dir
    temp_dir=$(mktemp -d)
    ssh-keygen -t rsa -b 4096 -f "${temp_dir}/new_key" -N "" -q
    
    # Create SSH key resource
    local new_key_name="${key_name}-$(date +%Y%m%d)"
    az sshkey create \
        --resource-group "$resource_group" \
        --name "$new_key_name" \
        --public-key "@${temp_dir}/new_key.pub"
    
    # Store private key in Key Vault
    az keyvault secret set \
        --vault-name "${VAULT_NAME:-production-vault}" \
        --name "$new_key_name" \
        --file "${temp_dir}/new_key"
    
    # Cleanup
    rm -rf "$temp_dir"
    
    log_success "Azure SSH key rotated: $new_key_name"
}

rotate_azure_tls_cert() {
    log_info "Rotating TLS certificates in Azure Key Vault..."
    
    local vault_name="${VAULT_NAME:-production-vault}"
    local cert_name="${SECRET_NAME:-tls-cert}"
    
    if [[ "$DRY_RUN" == "true" ]]; then
        log_warning "DRY RUN: Would rotate certificate $cert_name"
        return
    fi
    
    # Create new certificate version
    az keyvault certificate create \
        --vault-name "$vault_name" \
        --name "$cert_name" \
        --policy "$(az keyvault certificate get-default-policy)"
    
    log_success "Azure TLS certificate rotation initiated: $cert_name"
}

# GCP secret rotation
rotate_gcp_secret() {
    log_info "Rotating GCP secrets..."
    
    case $SECRET_TYPE in
        database)
            rotate_gcp_database_secret
            ;;
        api-key)
            rotate_gcp_api_key
            ;;
        ssh-key)
            rotate_gcp_ssh_key
            ;;
        tls-cert)
            rotate_gcp_tls_cert
            ;;
    esac
}

rotate_gcp_database_secret() {
    log_info "Rotating database credentials in GCP Secret Manager..."
    
    local project="${GCP_PROJECT:-$(gcloud config get-value project)}"
    local secret_name="${SECRET_NAME:-db-password}"
    
    if [[ "$DRY_RUN" == "true" ]]; then
        log_warning "DRY RUN: Would rotate secret $secret_name in project $project"
        return
    fi
    
    local new_password
    new_password=$(generate_password 32)
    
    # Add new secret version
    echo -n "$new_password" | gcloud secrets versions add "$secret_name" \
        --project="$project" \
        --data-file=-
    
    log_success "GCP database secret rotated: $secret_name"
    
    # Disable old versions (keep last 3)
    local old_versions
    old_versions=$(gcloud secrets versions list "$secret_name" \
        --project="$project" \
        --filter="state=enabled" \
        --format="value(name)" | tail -n +4)
    
    for version in $old_versions; do
        gcloud secrets versions disable "$version" \
            --secret="$secret_name" \
            --project="$project"
        log_info "Disabled old version: $version"
    done
}

rotate_gcp_api_key() {
    log_info "Rotating API keys in GCP..."
    
    local project="${GCP_PROJECT:-$(gcloud config get-value project)}"
    local key_name="${SECRET_NAME:-api-key}"
    
    if [[ "$DRY_RUN" == "true" ]]; then
        log_warning "DRY RUN: Would rotate API key $key_name"
        return
    fi
    
    # Create new API key
    local new_key_id
    new_key_id=$(gcloud alpha services api-keys create \
        --display-name="${key_name}-$(date +%Y%m%d)" \
        --project="$project" \
        --format="value(uid)")
    
    log_success "GCP API key created: $new_key_id"
    log_warning "Remember to update applications with new key and delete old key"
}

rotate_gcp_ssh_key() {
    log_info "Rotating SSH keys in GCP..."
    
    local project="${GCP_PROJECT:-$(gcloud config get-value project)}"
    
    if [[ "$DRY_RUN" == "true" ]]; then
        log_warning "DRY RUN: Would rotate SSH keys in project metadata"
        return
    fi
    
    # Generate new key pair
    local temp_dir
    temp_dir=$(mktemp -d)
    ssh-keygen -t rsa -b 4096 -f "${temp_dir}/new_key" -N "" -q
    
    # Store private key in Secret Manager
    local secret_name="ssh-key-$(date +%Y%m%d)"
    gcloud secrets create "$secret_name" \
        --project="$project" \
        --replication-policy="automatic" 2>/dev/null || true
    
    gcloud secrets versions add "$secret_name" \
        --project="$project" \
        --data-file="${temp_dir}/new_key"
    
    log_success "GCP SSH key rotated and stored in: $secret_name"
    log_warning "Update project/instance metadata with new public key"
    cat "${temp_dir}/new_key.pub"
    
    # Cleanup
    rm -rf "$temp_dir"
}

rotate_gcp_tls_cert() {
    log_info "Rotating TLS certificates in GCP..."
    
    local project="${GCP_PROJECT:-$(gcloud config get-value project)}"
    local cert_name="${SECRET_NAME:-tls-cert}"
    
    if [[ "$DRY_RUN" == "true" ]]; then
        log_warning "DRY RUN: Would rotate certificate $cert_name"
        return
    fi
    
    log_info "For GCP managed certificates, they auto-renew."
    log_info "For self-managed certificates, upload new cert to Certificate Manager."
    
    # List current certificates
    gcloud compute ssl-certificates list --project="$project"
}

main() {
    parse_args "$@"
    
    log_info "======================================"
    log_info "Secret Rotation Script"
    log_info "======================================"
    log_info "Cloud: $CLOUD"
    log_info "Secret Type: $SECRET_TYPE"
    log_info "Secret Name: ${SECRET_NAME:-default}"
    log_info "Dry Run: $DRY_RUN"
    log_info "======================================"
    
    case $CLOUD in
        aws)
            rotate_aws_secret
            ;;
        azure)
            rotate_azure_secret
            ;;
        gcp)
            rotate_gcp_secret
            ;;
        *)
            log_error "Unsupported cloud provider: $CLOUD"
            exit 1
            ;;
    esac
    
    log_success "Secret rotation completed"
}

main "$@"
