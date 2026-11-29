# Runbook: Disaster Recovery

## Overview

This runbook covers disaster recovery procedures for multi-cloud infrastructure including failover, data recovery, and infrastructure reconstruction.

## Severity Levels

| Level | Description       | Response Time | Example                   |
| ----- | ----------------- | ------------- | ------------------------- |
| SEV-1 | Complete outage   | Immediate     | Region-wide failure       |
| SEV-2 | Major degradation | 15 minutes    | Primary database failure  |
| SEV-3 | Partial impact    | 1 hour        | Single AZ failure         |
| SEV-4 | Minor impact      | 4 hours       | Non-critical service down |

## Incident Response

### Initial Assessment

```bash
# 1. Identify affected services
kubectl get pods --all-namespaces | grep -v Running
kubectl get nodes | grep -v Ready

# 2. Check cloud provider status pages
# AWS: https://health.aws.amazon.com/
# Azure: https://status.azure.com/
# GCP: https://status.cloud.google.com/

# 3. Check monitoring dashboards
# - Grafana
# - CloudWatch/Azure Monitor/Cloud Monitoring
# - Application metrics
```

### Communication Template

```
INCIDENT NOTIFICATION

Severity: [SEV-1/2/3/4]
Start Time: [ISO 8601 timestamp]
Affected Services: [List services]
Impact: [User-facing impact]
Current Status: [Investigating/Identified/Resolved]
Next Update: [Timestamp]

--- Updates ---
[Timestamp]: [Update details]
```

## Failover Procedures

### Database Failover

#### AWS RDS

```bash
# Check current primary
aws rds describe-db-instances \
  --db-instance-identifier <instance-id> \
  --query 'DBInstances[0].{Endpoint:Endpoint.Address,Status:DBInstanceStatus}'

# For Multi-AZ: Failover is automatic
# Manual failover (if needed):
aws rds reboot-db-instance \
  --db-instance-identifier <instance-id> \
  --force-failover

# Promote read replica to standalone
aws rds promote-read-replica \
  --db-instance-identifier <replica-id>
```

#### Azure SQL

```bash
# Initiate failover
az sql db failover \
  --name <database-name> \
  --resource-group <rg-name> \
  --server <server-name>

# Check replication status
az sql db replica list-links \
  --name <database-name> \
  --resource-group <rg-name> \
  --server <server-name>
```

#### GCP Cloud SQL

```bash
# Promote replica
gcloud sql instances promote-replica <replica-name>

# Update application connection strings
# (stored in Secret Manager)
gcloud secrets versions add db-connection-string \
  --data-file=/tmp/new-connection-string.txt
```

### Kubernetes Cluster Failover

#### Option 1: DNS-Based Failover

```bash
# Update Route 53 health check
aws route53 update-health-check \
  --health-check-id <check-id> \
  --health-check-version <version>

# Verify DNS propagation
dig @8.8.8.8 app.example.com
```

#### Option 2: GitOps-Based Failover

```bash
# Update ArgoCD application
argocd app set <app-name> \
  --dest-server https://<dr-cluster-endpoint>

# Force sync
argocd app sync <app-name>
```

### Storage Failover

#### AWS S3 Cross-Region Replication

```bash
# S3 CRR is automatic
# Verify replica bucket has latest objects
aws s3 ls s3://<replica-bucket>/ --region <dr-region>

# Update application to use replica bucket
# Via ConfigMap or environment variable
```

#### Azure Blob Storage

```bash
# Initiate account failover (preview)
az storage account failover \
  --name <storage-account> \
  --resource-group <rg-name>
```

## Infrastructure Reconstruction

### From Terraform State

```bash
# 1. Ensure access to state backend
aws s3 ls s3://<state-bucket>/

# 2. Initialize in DR region
cd environments/aws/dr
terraform init

# 3. Plan and review
terraform plan -out=recovery.tfplan

# 4. Apply
terraform apply recovery.tfplan
```

### From Backup

```bash
# 1. Restore state from backup
./scripts/state-management.sh restore \
  -c aws \
  -e prod \
  -f terraform.tfstate.20231201

# 2. Verify state matches reality
terraform plan

# 3. Import any manual changes
terraform import <address> <id>
```

### Recreate from Scratch

```bash
# If state is lost, recreate infrastructure
cd environments/aws/prod

# 1. Initialize
terraform init

# 2. Import existing resources (if still running)
terraform import module.vpc.aws_vpc.main vpc-12345
terraform import module.eks.aws_eks_cluster.main my-cluster

# 3. Or create new
terraform apply
```

## Data Recovery

### Database Point-in-Time Recovery

#### AWS RDS

```bash
# Restore to point in time
aws rds restore-db-instance-to-point-in-time \
  --source-db-instance-identifier <source-id> \
  --target-db-instance-identifier <new-instance-id> \
  --restore-time <ISO-8601-timestamp>

# Restore from snapshot
aws rds restore-db-instance-from-db-snapshot \
  --db-instance-identifier <new-id> \
  --db-snapshot-identifier <snapshot-id>
```

#### Azure SQL

```bash
# Point-in-time restore
az sql db restore \
  --dest-name <new-database-name> \
  --name <original-database-name> \
  --resource-group <rg-name> \
  --server <server-name> \
  --time <ISO-8601-timestamp>
```

#### GCP Cloud SQL

```bash
# Create from backup
gcloud sql instances clone <source-instance> <new-instance> \
  --point-in-time <timestamp>
```

### Application Data Recovery

```bash
# Restore from Velero backup (Kubernetes)
velero restore create \
  --from-backup <backup-name> \
  --include-namespaces production

# Check restore status
velero restore describe <restore-name>
```

## Post-Recovery Verification

### Health Checks

```bash
# 1. Kubernetes cluster health
kubectl get componentstatuses
kubectl get nodes
kubectl get pods --all-namespaces

# 2. Application health
curl -f https://app.example.com/health

# 3. Database connectivity
kubectl exec -it <app-pod> -- nc -zv <db-host> 5432

# 4. Data integrity
# Run application-specific data validation
```

### Performance Verification

```bash
# Load test DR environment
# Use k6, locust, or similar
k6 run --vus 50 --duration 5m load-test.js

# Compare metrics to baseline
```

## DR Testing Schedule

| Test Type                | Frequency | Duration | Last Run   |
| ------------------------ | --------- | -------- | ---------- |
| Tabletop Exercise        | Monthly   | 2 hours  | YYYY-MM-DD |
| Failover Test (Non-prod) | Quarterly | 4 hours  | YYYY-MM-DD |
| Full DR Test             | Annually  | 8 hours  | YYYY-MM-DD |
| Backup Restore Test      | Monthly   | 1 hour   | YYYY-MM-DD |

## Runbook Review

- [ ] Review quarterly
- [ ] Update after any infrastructure change
- [ ] Test procedures after updates
- [ ] Document lessons learned from incidents

## Contacts

| Role                | Name   | Contact         |
| ------------------- | ------ | --------------- |
| Primary On-Call     | [Name] | [Phone/Slack]   |
| Secondary On-Call   | [Name] | [Phone/Slack]   |
| Infrastructure Lead | [Name] | [Phone/Slack]   |
| Database Admin      | [Name] | [Phone/Slack]   |
| Security Team       | [Team] | [Slack Channel] |

## Related Runbooks

- [Runbook: Cluster Scaling](./cluster-scaling.md)
- Runbook: Security Incident
- Runbook: On-Call Handoff
