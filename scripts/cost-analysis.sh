#!/usr/bin/env bash
# Cost Analysis Script
# Analyze and estimate costs across cloud providers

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
CLOUD="${CLOUD:-all}"
PERIOD="${PERIOD:-30}"
FORMAT="${FORMAT:-table}"

usage() {
    cat <<EOF
Usage: $(basename "$0") [OPTIONS]

Analyze infrastructure costs across cloud providers.

Options:
    -c, --cloud     Cloud provider (aws, azure, gcp, all). Default: all
    -p, --period    Number of days to analyze. Default: 30
    -f, --format    Output format (table, json, csv). Default: table
    -e, --estimate  Estimate costs from Terraform plan
    -h, --help      Show this help message

Examples:
    $(basename "$0") -c aws -p 7
    $(basename "$0") -c all -f json
    $(basename "$0") --estimate
EOF
}

parse_args() {
    while [[ $# -gt 0 ]]; do
        case $1 in
            -c|--cloud)
                CLOUD="$2"
                shift 2
                ;;
            -p|--period)
                PERIOD="$2"
                shift 2
                ;;
            -f|--format)
                FORMAT="$2"
                shift 2
                ;;
            -e|--estimate)
                ESTIMATE="true"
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

# AWS cost analysis
analyze_aws_costs() {
    log_info "Analyzing AWS costs..."
    
    local start_date
    local end_date
    start_date=$(date -v-${PERIOD}d +%Y-%m-%d 2>/dev/null || date -d "-${PERIOD} days" +%Y-%m-%d)
    end_date=$(date +%Y-%m-%d)
    
    echo ""
    echo "AWS Cost Analysis ($start_date to $end_date)"
    echo "============================================="
    
    # Get cost by service
    local costs
    costs=$(aws ce get-cost-and-usage \
        --time-period "Start=$start_date,End=$end_date" \
        --granularity MONTHLY \
        --metrics BlendedCost \
        --group-by Type=DIMENSION,Key=SERVICE 2>/dev/null || echo '{"ResultsByTime":[]}')
    
    if [[ "$FORMAT" == "json" ]]; then
        echo "$costs" | jq .
        return
    fi
    
    echo ""
    echo "Cost by Service:"
    echo "----------------"
    
    echo "$costs" | jq -r '
        .ResultsByTime[].Groups[]? | 
        select(.Metrics.BlendedCost.Amount != "0") |
        "\(.Keys[0])|\(.Metrics.BlendedCost.Amount)"
    ' | while IFS='|' read -r service amount; do
        printf "  %-40s $%10.2f\n" "$service" "$amount"
    done
    
    # Total cost
    local total
    total=$(echo "$costs" | jq -r '
        [.ResultsByTime[].Groups[]?.Metrics.BlendedCost.Amount | tonumber] | add // 0
    ')
    
    echo ""
    printf "  %-40s $%10.2f\n" "TOTAL" "$total"
    
    # Get cost forecast
    echo ""
    echo "Cost Forecast (Next 30 days):"
    echo "-----------------------------"
    
    local forecast_end
    forecast_end=$(date -v+30d +%Y-%m-%d 2>/dev/null || date -d "+30 days" +%Y-%m-%d)
    
    aws ce get-cost-forecast \
        --time-period "Start=$end_date,End=$forecast_end" \
        --metric BLENDED_COST \
        --granularity MONTHLY 2>/dev/null | jq -r '
        "  Predicted: $\(.Total.Amount) (\(.Total.Unit))"
    ' || echo "  Forecast not available"
    
    # Recommendations
    echo ""
    echo "Cost Optimization Recommendations:"
    echo "-----------------------------------"
    
    aws ce get-rightsizing-recommendation \
        --service AmazonEC2 2>/dev/null | jq -r '
        .RightsizingRecommendations[:5][]? |
        "  \(.CurrentInstance.ResourceId): \(.RightsizingType) - Save $\(.SavingsEstimate.MonthlyNetSavings)"
    ' || echo "  No EC2 rightsizing recommendations"
}

# Azure cost analysis
analyze_azure_costs() {
    log_info "Analyzing Azure costs..."
    
    local start_date
    local end_date
    start_date=$(date -v-${PERIOD}d +%Y-%m-%d 2>/dev/null || date -d "-${PERIOD} days" +%Y-%m-%d)
    end_date=$(date +%Y-%m-%d)
    
    echo ""
    echo "Azure Cost Analysis ($start_date to $end_date)"
    echo "=============================================="
    
    # Get subscription ID
    local subscription_id
    subscription_id=$(az account show --query id -o tsv 2>/dev/null || echo "")
    
    if [[ -z "$subscription_id" ]]; then
        log_error "Not authenticated with Azure"
        return
    fi
    
    # Get cost by resource group
    echo ""
    echo "Cost by Resource Group:"
    echo "-----------------------"
    
    az consumption usage list \
        --start-date "$start_date" \
        --end-date "$end_date" \
        --query "[].{ResourceGroup:instanceLocation, Cost:pretaxCost}" \
        --output table 2>/dev/null || echo "  Cost data not available"
    
    # Budget status
    echo ""
    echo "Budget Status:"
    echo "--------------"
    
    az consumption budget list \
        --query "[].{Name:name, Amount:amount, CurrentSpend:currentSpend.amount}" \
        --output table 2>/dev/null || echo "  No budgets configured"
}

# GCP cost analysis
analyze_gcp_costs() {
    log_info "Analyzing GCP costs..."
    
    local project
    project=$(gcloud config get-value project 2>/dev/null)
    
    echo ""
    echo "GCP Cost Analysis (Project: $project)"
    echo "======================================"
    
    # BigQuery billing export query
    echo ""
    echo "Cost by Service (requires billing export to BigQuery):"
    echo "-------------------------------------------------------"
    
    local billing_dataset="${GCP_BILLING_DATASET:-billing_export}"
    local billing_table="${GCP_BILLING_TABLE:-gcp_billing_export}"
    
    cat <<EOF
To analyze GCP costs, set up billing export to BigQuery and run:

bq query --use_legacy_sql=false '
SELECT
  service.description as service,
  SUM(cost) as total_cost,
  SUM(IFNULL(credits.amount, 0)) as credits,
  SUM(cost) + SUM(IFNULL(credits.amount, 0)) as net_cost
FROM \`$project.$billing_dataset.$billing_table\`
LEFT JOIN UNNEST(credits) as credits
WHERE DATE(_PARTITIONTIME) >= DATE_SUB(CURRENT_DATE(), INTERVAL $PERIOD DAY)
GROUP BY service
ORDER BY total_cost DESC
LIMIT 20
'
EOF
    
    # Compute recommendations
    echo ""
    echo "Compute Recommendations:"
    echo "------------------------"
    
    gcloud recommender recommendations list \
        --recommender=google.compute.instance.MachineTypeRecommender \
        --location=us-central1 \
        --project="$project" \
        --format="table(name.basename(),content.overview.resource,content.overview.recommendedAction)" \
        2>/dev/null || echo "  No recommendations available"
}

# Estimate costs from Terraform
estimate_terraform_costs() {
    log_info "Estimating costs from Terraform plan..."
    
    # Check for infracost
    if ! command -v infracost &> /dev/null; then
        log_warning "Infracost not installed. Installing..."
        curl -fsSL https://raw.githubusercontent.com/infracost/infracost/master/scripts/install.sh | sh
    fi
    
    # Run infracost on environments
    for cloud in aws azure gcp; do
        for env in dev staging prod; do
            local env_dir="${ROOT_DIR}/environments/${cloud}/${env}"
            
            if [[ -d "$env_dir" ]]; then
                echo ""
                echo "Cost Estimate: ${cloud}/${env}"
                echo "=============================="
                
                infracost breakdown \
                    --path "$env_dir" \
                    --format table \
                    2>/dev/null || echo "  Could not estimate costs"
            fi
        done
    done
}

# Summary across all clouds
show_summary() {
    echo ""
    echo "======================================"
    echo "Multi-Cloud Cost Summary"
    echo "======================================"
    echo ""
    
    local total=0
    
    if [[ "$CLOUD" == "all" || "$CLOUD" == "aws" ]]; then
        if command -v aws &> /dev/null && aws sts get-caller-identity &>/dev/null; then
            local aws_total
            aws_total=$(aws ce get-cost-and-usage \
                --time-period "Start=$(date -v-${PERIOD}d +%Y-%m-%d 2>/dev/null || date -d "-${PERIOD} days" +%Y-%m-%d),End=$(date +%Y-%m-%d)" \
                --granularity MONTHLY \
                --metrics BlendedCost 2>/dev/null | jq -r '
                [.ResultsByTime[].Total.BlendedCost.Amount | tonumber] | add // 0
            ')
            printf "  AWS:   $%10.2f\n" "$aws_total"
            total=$(echo "$total + $aws_total" | bc)
        fi
    fi
    
    echo ""
    printf "  TOTAL: $%10.2f\n" "$total"
    echo ""
}

main() {
    parse_args "$@"
    
    log_info "======================================"
    log_info "Cloud Cost Analysis"
    log_info "======================================"
    log_info "Cloud(s): $CLOUD"
    log_info "Period: $PERIOD days"
    log_info "Format: $FORMAT"
    log_info "======================================"
    
    if [[ "${ESTIMATE:-false}" == "true" ]]; then
        estimate_terraform_costs
        exit 0
    fi
    
    case $CLOUD in
        aws)
            analyze_aws_costs
            ;;
        azure)
            analyze_azure_costs
            ;;
        gcp)
            analyze_gcp_costs
            ;;
        all)
            analyze_aws_costs
            analyze_azure_costs
            analyze_gcp_costs
            show_summary
            ;;
        *)
            log_error "Unknown cloud provider: $CLOUD"
            exit 1
            ;;
    esac
}

main "$@"
