# Quick Start Guide

Get up and running with this portfolio in 5 minutes.

## Prerequisites

Install required tools:

```bash
# macOS (with Homebrew)
brew install terraform
brew install packer
brew install kubectl
brew install helm
brew install awscli azure-cli

# Verify installations
terraform version  # >= 1.6.0
packer version     # >= 1.9.0
kubectl version --client
helm version
```

## 1. Clone and Setup

```bash
# Navigate to project
cd terraform-multicloud-portfolio

# Make scripts executable
chmod +x scripts/*.sh

# Initialize a specific environment
cd environments/aws/dev
terraform init
```

## 2. Configure Cloud Credentials

### AWS

```bash
# Option 1: AWS CLI configuration
aws configure

# Option 2: Environment variables
export AWS_ACCESS_KEY_ID="your-key"
export AWS_SECRET_ACCESS_KEY="your-secret"
export AWS_REGION="us-east-1"
```

### Azure

```bash
# Login with CLI
az login
az account set --subscription "Your Subscription Name"
```

### GCP

```bash
# Login with CLI
gcloud auth login
gcloud config set project your-project-id
gcloud auth application-default login
```

## 3. Deploy Infrastructure

### Using Scripts (Recommended)

```bash
# Plan changes
./scripts/deploy.sh -e dev -c aws -a plan

# Apply changes
./scripts/deploy.sh -e dev -c aws -a apply

# View outputs
./scripts/deploy.sh -e dev -c aws -a output
```

### Using Terraform Directly

```bash
cd environments/aws/dev

# Initialize
terraform init

# Plan
terraform plan -out=tfplan

# Apply
terraform apply tfplan
```

## 4. Connect to Kubernetes

### AWS EKS

```bash
aws eks update-kubeconfig --name tf-portfolio-dev --region us-east-1
kubectl get nodes
```

### Azure AKS

```bash
az aks get-credentials --resource-group tf-portfolio-dev-rg --name tf-portfolio-dev
kubectl get nodes
```

### GCP GKE

```bash
gcloud container clusters get-credentials tf-portfolio-dev --zone us-central1-a
kubectl get nodes
```

## 5. Deploy Sample Application

```bash
# Install with Helm
helm install myapp kubernetes/helm-charts/microservice \
  --namespace production \
  --create-namespace \
  --values kubernetes/helm-charts/microservice/values.yaml

# Check status
kubectl get pods -n production
kubectl get svc -n production
```

## 6. Cleanup

```bash
# Destroy infrastructure
./scripts/deploy.sh -e dev -c aws -a destroy -y

# Or manually
cd environments/aws/dev
terraform destroy
```

## Common Commands

| Task | Command |
|------|---------|
| Format code | `make fmt` or `terraform fmt -recursive` |
| Validate | `make validate` or `terraform validate` |
| Security scan | `make security-scan` |
| Cost estimate | `./scripts/cost-analysis.sh -c aws` |
| Backup state | `./scripts/state-management.sh backup -e dev -c aws` |
| Build image | `cd packer/aws && packer build amazon-linux.pkr.hcl` |

## Directory Structure Quick Reference

```
.
├── modules/           # Reusable Terraform modules
│   ├── aws/          # AWS-specific modules
│   ├── azure/        # Azure-specific modules
│   └── gcp/          # GCP-specific modules
├── environments/      # Environment configurations
│   ├── aws/dev/      # AWS development
│   └── aws/prod/     # AWS production
├── kubernetes/        # K8s manifests
├── docker/           # Dockerfiles
├── ansible/          # Ansible playbooks
├── packer/           # Image templates
├── scripts/          # Utility scripts
├── ci-cd/            # Pipeline configs
└── docs/             # Documentation
```

## Getting Help

- **README.md**: Full documentation
- **docs/interview-guide.md**: Interview preparation
- **docs/architecture.md**: Architecture diagrams
- **docs/runbooks/**: Operational procedures

## Next Steps

1. Explore the modules in `modules/`
2. Review the interview guide in `docs/interview-guide.md`
3. Practice deploying to different environments
4. Customize for your specific use case
5. Add your own modules and configurations
