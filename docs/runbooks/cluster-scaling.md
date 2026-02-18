# Runbook: Kubernetes Cluster Scaling

## Overview

This runbook covers horizontal and vertical scaling of Kubernetes clusters across AWS EKS, Azure AKS, and Google GKE.

## When to Use

- Application performance degradation due to resource constraints
- Increased traffic requiring more compute capacity
- Cost optimization during low-traffic periods
- Node pool maintenance (cordoning before updates)

## Prerequisites

- `kubectl` configured for target cluster
- Cloud CLI authenticated (aws/az/gcloud)
- Terraform state access
- Monitoring dashboard access

## Procedures

### 1. Check Current Cluster State

```bash
# Get current node count
kubectl get nodes

# Check node resource utilization
kubectl top nodes

# Check pod resource utilization
kubectl top pods --all-namespaces

# View pending pods (scheduling issues)
kubectl get pods --all-namespaces | grep Pending
```

### 2. Horizontal Pod Autoscaling (Application Level)

#### Check HPA Status

```bash
kubectl get hpa --all-namespaces
kubectl describe hpa <hpa-name> -n <namespace>
```

#### Adjust HPA Settings

```yaml
# Example: Adjust via kubectl
kubectl patch hpa <name> -n <namespace> --patch '{"spec":{"minReplicas":5,"maxReplicas":20}}'

# Or update via Terraform/Helm values
```

### 3. Cluster Node Scaling

#### AWS EKS

**Manual Scaling:**

```bash
# Update ASG desired capacity
aws autoscaling set-desired-capacity \
  --auto-scaling-group-name <asg-name> \
  --desired-capacity <count>

# Via eksctl
eksctl scale nodegroup \
  --cluster=<cluster-name> \
  --name=<nodegroup-name> \
  --nodes=<count> \
  --nodes-min=<min> \
  --nodes-max=<max>
```

**Terraform Scaling:**

```hcl
# modules/aws/eks/variables.tf
variable "node_groups" {
  default = {
    application = {
      desired_size = 5    # Change this
      min_size     = 3
      max_size     = 10
    }
  }
}
```

```bash
cd environments/aws/prod
terraform plan
terraform apply
```

#### Azure AKS

**Manual Scaling:**

```bash
# Scale node pool
az aks nodepool scale \
  --resource-group <rg-name> \
  --cluster-name <cluster-name> \
  --name <nodepool-name> \
  --node-count <count>

# Enable cluster autoscaler
az aks update \
  --resource-group <rg-name> \
  --name <cluster-name> \
  --enable-cluster-autoscaler \
  --min-count <min> \
  --max-count <max>
```

#### Google GKE

**Manual Scaling:**

```bash
# Resize node pool
gcloud container clusters resize <cluster-name> \
  --node-pool <pool-name> \
  --num-nodes <count> \
  --zone <zone>

# Enable autoscaling
gcloud container clusters update <cluster-name> \
  --enable-autoscaling \
  --min-nodes <min> \
  --max-nodes <max> \
  --node-pool <pool-name> \
  --zone <zone>
```

### 4. Vertical Scaling (Node Size)

#### Add New Node Pool with Larger Instances

**AWS EKS:**

```bash
eksctl create nodegroup \
  --cluster=<cluster-name> \
  --name=<new-pool-name> \
  --node-type=m5.2xlarge \
  --nodes-min=2 \
  --nodes-max=10
```

**Azure AKS:**

```bash
az aks nodepool add \
  --resource-group <rg-name> \
  --cluster-name <cluster-name> \
  --name <new-pool-name> \
  --node-vm-size Standard_DS4_v2 \
  --node-count 3
```

**GKE:**

```bash
gcloud container node-pools create <new-pool-name> \
  --cluster=<cluster-name> \
  --machine-type=n2-standard-8 \
  --num-nodes=3
```

#### Migrate Workloads

```bash
# Cordon old nodes (prevent new scheduling)
kubectl cordon <old-node-name>

# Drain old nodes (evict pods)
kubectl drain <old-node-name> --ignore-daemonsets --delete-emptydir-data

# After migration, delete old node pool via cloud CLI or Terraform
```

### 5. Cost-Optimized Scaling (Spot/Preemptible)

#### AWS Spot Instances

```hcl
# Terraform configuration
node_groups = {
  spot = {
    capacity_type  = "SPOT"
    instance_types = ["m5.large", "m5a.large", "m5d.large"]
    desired_size   = 5
    max_size       = 20
    min_size       = 0
  }
}
```

#### Azure Spot VMs

```bash
az aks nodepool add \
  --resource-group <rg> \
  --cluster-name <cluster> \
  --name spotpool \
  --priority Spot \
  --eviction-policy Delete \
  --spot-max-price -1 \
  --node-count 3
```

#### GCP Preemptible VMs

```bash
gcloud container node-pools create preemptible-pool \
  --cluster=<cluster-name> \
  --preemptible \
  --num-nodes=3
```

## Verification

### After Scaling Up

```bash
# Verify new nodes joined
kubectl get nodes -w

# Check node status
kubectl describe node <new-node-name>

# Verify pending pods scheduled
kubectl get pods --all-namespaces | grep -v Running

# Check cluster autoscaler logs (if enabled)
kubectl logs -n kube-system -l app=cluster-autoscaler --tail=50
```

### After Scaling Down

```bash
# Ensure workloads redistributed
kubectl get pods -o wide --all-namespaces

# Check for eviction issues
kubectl get events --sort-by='.lastTimestamp' | grep -i evict

# Verify PDB compliance
kubectl get pdb --all-namespaces
```

## Rollback

If scaling causes issues:

```bash
# Revert to previous Terraform state
cd environments/<cloud>/prod
terraform plan -target=module.eks  # or module.aks, module.gke
terraform apply

# Or manually restore node count
aws autoscaling set-desired-capacity ...
az aks nodepool scale ...
gcloud container clusters resize ...
```

## Alerts to Set

```yaml
# Prometheus alert rules
groups:
  - name: cluster-scaling
    rules:
      - alert: ClusterNearCapacity
        expr: sum(kube_pod_status_phase{phase="Pending"}) > 5
        for: 5m
        labels:
          severity: warning
        annotations:
          summary: Multiple pods pending, consider scaling up
      
      - alert: NodeHighUtilization
        expr: avg(rate(node_cpu_seconds_total{mode!="idle"}[5m])) by (node) > 0.85
        for: 15m
        labels:
          severity: warning
        annotations:
          summary: Node {{ $labels.node }} CPU over 85%
```

## Related Runbooks

- [Runbook: Node Replacement](./node-replacement.md)
- [Runbook: Cluster Upgrade](./cluster-upgrade.md)
- [Runbook: Application Deployment](./application-deployment.md)
