# Infrastructure Engineering Interview Guide

## Overview

This guide prepares you to demonstrate expertise in cloud infrastructure, Terraform, and DevOps practices during technical interviews.

## Core Competencies

### 1. Terraform Deep Dive

#### State Management

- **Remote backends**: S3, Azure Blob, GCS with locking
- **State operations**: `terraform state mv`, `rm`, `import`, `pull`, `push`
- **Workspaces vs. directories**: When to use each approach

```hcl
# Example: Remote backend with encryption
terraform {
  backend "s3" {
    bucket         = "terraform-state-prod"
    key            = "infrastructure/terraform.tfstate"
    region         = "us-east-1"
    encrypt        = true
    dynamodb_table = "terraform-locks"
  }
}
```

#### Module Design Patterns

- **Composition over inheritance**: Small, focused modules
- **Versioning strategy**: Semantic versioning for modules
- **Input validation**: Using `validation` blocks

```hcl
variable "environment" {
  type        = string
  description = "Deployment environment"
  
  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "Environment must be dev, staging, or prod."
  }
}
```

#### Advanced Terraform Features

- **`for_each` vs `count`**: Use `for_each` for maps, `count` for simple duplication
- **Dynamic blocks**: Generate repeated nested blocks
- **`locals`**: Compute values once, reference many times
- **Data sources**: Query existing infrastructure

```hcl
# Dynamic security group rules
dynamic "ingress" {
  for_each = var.ingress_rules
  content {
    from_port   = ingress.value.port
    to_port     = ingress.value.port
    protocol    = ingress.value.protocol
    cidr_blocks = ingress.value.cidr_blocks
  }
}
```

### 2. AWS Architecture

#### Networking Best Practices

- **VPC design**: Multi-AZ, public/private subnets, NAT gateways
- **VPC endpoints**: Reduce data transfer costs, improve security
- **Transit Gateway**: Hub-and-spoke for multi-VPC

Key interview points:
1. Why separate public and private subnets?
2. NAT Gateway vs NAT Instance trade-offs
3. VPC peering vs Transit Gateway decision criteria

#### Container Orchestration (EKS)

- **Managed node groups**: Easier lifecycle management
- **Fargate profiles**: Serverless container compute
- **IRSA (IAM Roles for Service Accounts)**: Fine-grained pod permissions

```hcl
# IRSA configuration
resource "aws_iam_role" "app" {
  name = "eks-app-role"
  
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Principal = {
        Federated = aws_iam_openid_connect_provider.eks.arn
      }
      Action = "sts:AssumeRoleWithWebIdentity"
      Condition = {
        StringEquals = {
          "${aws_iam_openid_connect_provider.eks.url}:sub" = "system:serviceaccount:default:app"
        }
      }
    }]
  })
}
```

#### Database Considerations

- **RDS Multi-AZ**: Synchronous replication, automatic failover
- **Read replicas**: Scale read traffic, cross-region DR
- **Aurora**: Higher performance, auto-scaling storage

### 3. Azure Architecture

#### Networking

- **Virtual Networks**: Address space planning, peering
- **Network Security Groups**: Stateful, priority-based rules
- **Azure Firewall**: Central network security

#### AKS Specifics

- **Azure CNI vs kubenet**: CNI for production (pod IPs in VNet)
- **AAD integration**: Kubernetes RBAC with Azure AD
- **Node pools**: System vs user pools, different VM sizes

```hcl
# AKS with Azure AD integration
resource "azurerm_kubernetes_cluster" "main" {
  azure_active_directory_role_based_access_control {
    managed                = true
    admin_group_object_ids = var.admin_group_ids
    azure_rbac_enabled     = true
  }
}
```

### 4. GCP Architecture

#### Networking

- **Shared VPC**: Centralized network management
- **Cloud NAT**: Managed NAT for private instances
- **Private Google Access**: Access Google APIs without public IPs

#### GKE Features

- **Workload Identity**: Map K8s service accounts to GCP IAM
- **Binary Authorization**: Enforce deployment policies
- **GKE Autopilot**: Fully managed Kubernetes

```hcl
# Workload Identity configuration
resource "google_container_cluster" "main" {
  workload_identity_config {
    workload_pool = "${var.project_id}.svc.id.goog"
  }
}

resource "google_service_account_iam_binding" "workload_identity" {
  service_account_id = google_service_account.app.name
  role               = "roles/iam.workloadIdentityUser"
  members = [
    "serviceAccount:${var.project_id}.svc.id.goog[default/app]"
  ]
}
```

## Common Interview Questions

### Terraform Questions

**Q: How do you handle secrets in Terraform?**

A: Multiple approaches:
1. Environment variables (`TF_VAR_*`)
2. Encrypted `.tfvars` files (git-crypt, SOPS)
3. External secret managers (Vault, AWS Secrets Manager)
4. `sensitive = true` on variables/outputs
5. Never commit secrets to state - use `-target` carefully

**Q: Explain Terraform dependency management**

A:

- Implicit: Resource references create dependencies
- Explicit: `depends_on` for hidden dependencies
- Module dependencies: Outputs create inter-module dependencies
- `terraform graph` visualizes the dependency tree

**Q: How do you manage environments (dev/staging/prod)?**

A: Several patterns:
1. **Workspaces**: Same code, different state files (simpler)
2. **Directory structure**: Separate directories per environment (more control)
3. **Terragrunt**: DRY configurations with inheritance

### Architecture Questions

**Q: Design a multi-region disaster recovery setup**

A:

```
Primary Region (us-east-1)          DR Region (us-west-2)
├── VPC                             ├── VPC
│   ├── EKS Cluster                 │   ├── EKS Cluster (scaled down)
│   └── RDS (Multi-AZ)              │   └── RDS (Read Replica)
├── Route 53 (Active)               ├── Route 53 (Passive)
└── S3 (CRR enabled) ───────────────└── S3 (Replica)
```

Key points:

- DNS-based failover with health checks
- Cross-region replication for databases and storage
- IaC ensures identical infrastructure
- Regular DR drills

**Q: How do you handle database migrations with zero downtime?**

A:
1. Expand-contract pattern for schema changes
2. Read replicas for traffic during migration
3. Blue-green deployments for application layer
4. Feature flags to control new functionality
5. Backwards-compatible schema changes

### Operations Questions

**Q: Describe your CI/CD pipeline for infrastructure**

A:

```yaml
stages:
  - lint:        # terraform fmt, tflint, checkov
  - validate:    # terraform validate
  - plan:        # terraform plan with output artifact
  - approval:    # manual gate for production
  - apply:       # terraform apply with plan file
  - verify:      # smoke tests, monitoring checks
```

Key practices:

- Plan artifacts ensure apply matches reviewed plan
- Separate service account per environment
- State locking prevents concurrent modifications
- Automated rollback on failure

**Q: How do you monitor infrastructure changes?**

A:

- **Drift detection**: Scheduled `terraform plan` in CI
- **State file versioning**: S3 versioning for rollback
- **Change logs**: Git history + PR descriptions
- **Alerting**: CloudWatch/Azure Monitor/Cloud Monitoring
- **Cost monitoring**: AWS Cost Explorer, infracost

## Hands-On Scenarios

### Scenario 1: Migrate VMs to Kubernetes

**Steps:**

1. Containerize applications (Dockerfile best practices)
2. Create Kubernetes manifests (Deployment, Service, ConfigMap)
3. Set up Helm charts for environment-specific values
4. Configure ingress/load balancer
5. Implement health checks and readiness probes
6. Set up horizontal pod autoscaling
7. Migrate gradually using traffic splitting

### Scenario 2: Implement GitOps

**Architecture:**

```
Git Repository
    │
    ├── /apps (Kubernetes manifests)
    ├── /infrastructure (Terraform code)
    └── /clusters (Cluster-specific config)
         │
         ▼
    ArgoCD/Flux ────► Kubernetes Cluster
         │
         ▼
    Terraform Cloud ──► Cloud Infrastructure
```

**Key points:**
- Single source of truth in Git
- Automated sync with reconciliation
- Audit trail through Git history
- Pull-based deployment model

### Scenario 3: Secure Multi-Tenant Infrastructure

**Requirements:**
- Tenant isolation
- Resource quotas
- Network policies
- RBAC

**Implementation:**

```hcl
# Per-tenant namespace with quotas
resource "kubernetes_namespace" "tenant" {
  for_each = var.tenants
  
  metadata {
    name = each.key
    labels = {
      tenant = each.key
    }
  }
}

resource "kubernetes_resource_quota" "tenant" {
  for_each = var.tenants
  
  metadata {
    name      = "tenant-quota"
    namespace = kubernetes_namespace.tenant[each.key].metadata[0].name
  }
  
  spec {
    hard = {
      "requests.cpu"    = each.value.cpu_limit
      "requests.memory" = each.value.memory_limit
      "pods"            = each.value.pod_limit
    }
  }
}
```

## Best Practices Summary

### Security

- [ ] Use least privilege IAM policies
- [ ] Enable encryption at rest and in transit
- [ ] Implement network segmentation
- [ ] Regular security scanning (tfsec, checkov)
- [ ] Rotate credentials automatically

### Reliability

- [ ] Multi-AZ deployments
- [ ] Health checks and auto-healing
- [ ] Backup and disaster recovery
- [ ] Chaos engineering practices
- [ ] Runbooks for common issues

### Cost Optimization

- [ ] Right-size resources
- [ ] Use spot/preemptible instances where possible
- [ ] Implement auto-scaling
- [ ] Monitor with cost allocation tags
- [ ] Regular cost reviews

### Operations

- [ ] Infrastructure as Code (100%)
- [ ] GitOps workflow
- [ ] Comprehensive monitoring
- [ ] Documentation and runbooks
- [ ] Regular DR testing

## Interview Tips

1. **Think out loud**: Explain your reasoning process
2. **Ask clarifying questions**: Requirements, constraints, scale
3. **Consider trade-offs**: Cost vs performance vs complexity
4. **Reference real experience**: Use examples from this portfolio
5. **Discuss alternatives**: Show breadth of knowledge
6. **Address security early**: It's always a consideration
7. **Be honest about unknowns**: Explain how you'd learn

## Sample Whiteboard Problems

### Problem 1: Design a CI/CD Pipeline

Draw a complete pipeline from code commit to production deployment, including:

- Build stage
- Testing (unit, integration, security)
- Artifact storage
- Environment promotion
- Rollback strategy

### Problem 2: Kubernetes Network Architecture

Design network connectivity for a microservices application:

- Service mesh considerations
- Ingress configuration
- Network policies
- External service connectivity

### Problem 3: Multi-Cloud Strategy

Design a workload distribution across AWS, Azure, and GCP:

- When to use each cloud
- Data synchronization
- Identity federation
- Cost optimization

## Resources

### Documentation

- [Terraform Documentation](https://developer.hashicorp.com/terraform/docs)
- [AWS Well-Architected Framework](https://aws.amazon.com/architecture/well-architected/)
- [Azure Architecture Center](https://docs.microsoft.com/azure/architecture/)
- [Google Cloud Architecture Framework](https://cloud.google.com/architecture/framework)

### Certifications (Recommended Order)

1. HashiCorp Terraform Associate
2. AWS Solutions Architect Professional
3. CKA (Certified Kubernetes Administrator)
4. Azure Solutions Architect Expert
5. Google Cloud Professional Cloud Architect

### Practice

- Regularly deploy this portfolio infrastructure
- Contribute to open-source Terraform modules
- Write blog posts about infrastructure challenges
- Build personal projects with IaC
