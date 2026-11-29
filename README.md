# Terraform Multi-Cloud Portfolio

> **Expert-Level Infrastructure as Code Portfolio** showcasing Terraform expertise across AWS, Azure, GCP, Kubernetes, Docker, and DevOps tooling.

[![Terraform](https://img.shields.io/badge/Terraform-1.6+-purple.svg)](https://terraform.io)
[![AWS](https://img.shields.io/badge/AWS-Expert-orange.svg)](https://aws.amazon.com)
[![Azure](https://img.shields.io/badge/Azure-Expert-blue.svg)](https://azure.microsoft.com)
[![GCP](https://img.shields.io/badge/GCP-Expert-red.svg)](https://cloud.google.com)
[![Kubernetes](https://img.shields.io/badge/Kubernetes-1.28+-326CE5.svg)](https://kubernetes.io)

## 🏗️ Project Structure

```
terraform-multicloud-portfolio/
├── modules/              # Reusable Terraform modules
│   ├── aws/              # VPC, EKS, EC2, ALB, RDS, S3, IAM, Lambda and more
│   ├── azure/            # VNet, AKS, ACR, Key Vault, storage
│   └── gcp/              # VPC, GKE, Cloud Run, Cloud SQL, storage, registry
├── environments/         # dev, staging and prod for each of aws/, azure/, gcp/
├── terraform/            # Additional root configuration
├── kubernetes/           # Helm chart and Kustomize base + overlays
├── k8s/                  # Plain Kubernetes manifests
├── ansible/              # Inventory, playbooks and roles
├── packer/               # Image builds for aws/, azure/, gcp/
├── policy/               # Policy checks for Terraform and Kubernetes
├── docker/               # Dockerfiles and a local development stack
├── ci-cd/                # GitHub Actions and GitLab CI pipeline examples
├── analysis/             # Python reports on cost, security and reliability
├── scripts/              # Utility scripts
├── tests/                # Infrastructure tests
└── docs/                 # Architecture notes and runbooks
```

## 🎯 Key Features Demonstrated

### Terraform Expertise

- **State Management**: Remote state with S3/Azure Blob/GCS backends
- **Workspaces**: Multi-environment management
- **Modules**: Reusable, versioned infrastructure components
- **Provider Configuration**: Multi-region, multi-account setups
- **Data Sources**: Dynamic infrastructure discovery
- **Provisioners**: Remote-exec, local-exec, file
- **Dynamic Blocks**: Flexible resource configuration
- **Expressions**: Complex conditional logic
- **Functions**: String, collection, numeric manipulations
- **Meta-Arguments**: count, for_each, depends_on, lifecycle

### Multi-Cloud Architecture

- **AWS**: VPC, EKS, EC2, RDS, S3, Lambda, CloudFront, Route53
- **Azure**: VNet, AKS, VMs, SQL, Storage, Functions, CDN
- **GCP**: VPC, GKE, Compute Engine, Cloud SQL, GCS, Cloud Run

### Kubernetes & Container Orchestration

- **EKS/AKS/GKE**: Managed Kubernetes across clouds
- **Helm Charts**: Package management and templating
- **Kustomize**: Environment-specific overlays
- **Service Mesh**: Istio, Linkerd configurations
- **GitOps**: ArgoCD, Flux deployment patterns

### DevOps Integration

- **Ansible**: Configuration management integration
- **Packer**: Machine image building
- **CI/CD**: GitHub Actions, GitLab CI, Jenkins
- **Testing**: Terratest, Checkov, tfsec

## 🚀 Quick Start

### Prerequisites

```bash
# Install required tools
brew install terraform
brew install ansible
brew install packer
brew install kubectl
brew install helm
brew install awscli azure-cli google-cloud-sdk
```

### Initialize and Plan

```bash
# Clone and setup
cd terraform-multicloud-portfolio

# Initialize a specific environment
cd live/aws-eks-production
terraform init

# Plan infrastructure
terraform plan -var-file="../../environments/prod/terraform.tfvars"

# Apply (with approval)
terraform apply -var-file="../../environments/prod/terraform.tfvars"
```

## 📚 Interview Topics Covered

### 1. Terraform Fundamentals

- State management strategies
- Module design patterns
- Provider versioning
- Resource dependencies

### 2. AWS Deep Dive

- VPC design with public/private subnets
- EKS with managed node groups
- RDS Multi-AZ deployments
- S3 with encryption and lifecycle policies

### 3. Azure Deep Dive

- Hub-spoke network topology
- AKS with Azure CNI
- Azure SQL with failover groups
- Storage with geo-redundancy

### 4. GCP Deep Dive

- Shared VPC architecture
- GKE Autopilot and Standard modes
- Cloud SQL with read replicas
- Cloud Storage with CDN integration

### 5. Kubernetes Administration

- Cluster provisioning and upgrades
- RBAC and security policies
- Ingress and load balancing
- Autoscaling (HPA, VPA, Cluster Autoscaler)

### 6. CI/CD Best Practices

- GitOps workflows
- Infrastructure testing
- Blue-green deployments
- Canary releases

## 🔐 Security Features

- **Secrets Management**: HashiCorp Vault, AWS Secrets Manager
- **Encryption**: At-rest and in-transit
- **IAM**: Least privilege access
- **Network Security**: Security groups, NACLs, firewalls
- **Compliance**: CIS benchmarks, SOC2 controls

## 📖 Documentation

- Architecture Decision Records
- Module Documentation
- [Runbooks](docs/runbooks/)
- Interview Preparation Guide

## 🧪 Testing

```bash
# Run Terraform validation
make validate

# Run security scans
make security-scan

# Run integration tests
make test

# Run all checks
make check-all
```

## 📝 License

MIT License - See [LICENSE](LICENSE) for details.

---

**Built with ❤️ for Infrastructure Excellence**
