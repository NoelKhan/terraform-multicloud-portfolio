# Database Failover Runbook

**Service:** Multi-Cloud RDS / Cloud SQL  
**Severity:** SEV-1 (data unavailability) / SEV-2 (degraded write performance)  
**Owner:** Platform / Data Engineering  
**Last Updated:** 2026-06-02  

---

## Overview

This runbook covers planned and emergency failover procedures for:

| Cloud | Engine | HA Mechanism |
|-------|--------|-------------|
| AWS | PostgreSQL (RDS Multi-AZ) | Synchronous standby, automatic failover |
| AWS | MySQL (RDS Read Replica promotion) | Manual promotion required |
| GCP | PostgreSQL (Cloud SQL HA) | Regional persistent disk, automatic failover |
| Azure | PostgreSQL Flexible Server | Zone-redundant standby, automatic failover |

---

## Automated Failover (RDS Multi-AZ)

RDS will automatically fail over when it detects:
- Primary instance failure or underlying hardware failure
- AZ unavailability
- Primary DB instance OS patching (planned reboot)

**Expected RTO:** 60–120 seconds  
**RPO:** 0 (synchronous replication)

### What happens automatically
1. Route 53 CNAME endpoint (`prod-postgres.cluster-xxx.us-east-1.rds.amazonaws.com`) is updated
2. Applications reconnect after connection timeout — **no DNS changes required**
3. Former primary becomes standby in the other AZ

### Verify automatic failover succeeded
```bash
# Check current writer endpoint
aws rds describe-db-instances \
  --db-instance-identifier prod-postgres \
  --query 'DBInstances[0].{Status:DBInstanceStatus,AZ:AvailabilityZone,Role:ReadReplicaSourceDBInstanceIdentifier}' \
  --output table

# Confirm endpoint DNS resolves to new primary
dig +short prod-postgres.cluster-xxx.us-east-1.rds.amazonaws.com

# Check event log
aws rds describe-events \
  --source-identifier prod-postgres \
  --source-type db-instance \
  --duration 60 \
  --output table
```

---

## Manual Failover — RDS Multi-AZ

**When to use:** Planned maintenance or when automatic failover does not trigger within 5 minutes.

### Pre-failover checklist
- [ ] Notify #incidents channel and update status page
- [ ] Confirm standby is in sync (`SecondsBehindMaster = 0`)
- [ ] Confirm application teams are aware of ~2-minute write outage
- [ ] Verify application connection retry logic is in place

### Steps

```bash
# 1. Confirm current AZ
aws rds describe-db-instances \
  --db-instance-identifier prod-postgres \
  --query 'DBInstances[0].AvailabilityZone' \
  --output text

# 2. Initiate failover
aws rds reboot-db-instance \
  --db-instance-identifier prod-postgres \
  --force-failover

# 3. Monitor failover progress (poll every 10s)
watch -n 10 "aws rds describe-db-instances \
  --db-instance-identifier prod-postgres \
  --query 'DBInstances[0].{Status:DBInstanceStatus,AZ:AvailabilityZone}' \
  --output text"

# 4. Confirm new AZ differs from step 1 output
# 5. Verify application health checks recover
```

**Post-failover:** Confirm Terraform state reflects new primary AZ (run `terraform plan` to detect drift).

---

## Manual Failover — RDS Read Replica Promotion

**When to use:** Primary instance is irrecoverable and no Multi-AZ standby exists.

> ⚠️ **This is destructive**: the promoted replica becomes a standalone instance. Replication is broken permanently.

### Pre-failover checklist
- [ ] SEV-1 declared — approval from on-call manager required
- [ ] Confirm all read replicas list (`aws rds describe-db-instances --filters Name=read-replica-source-db-instance-identifier,Values=prod-mysql`)
- [ ] Choose replica with lowest replication lag
- [ ] Accept data loss window = replication lag at time of promotion

### Steps

```bash
# 1. List replicas and their replication lag
aws rds describe-db-instances \
  --filters "Name=read-replica-source-db-instance-identifier,Values=prod-mysql" \
  --query 'DBInstances[*].{ID:DBInstanceIdentifier,Lag:StatusInfos}' \
  --output table

# 2. Promote the chosen replica
aws rds promote-read-replica \
  --db-instance-identifier prod-mysql-replica-us-east-1a

# 3. Monitor promotion
watch -n 10 "aws rds describe-db-instances \
  --db-instance-identifier prod-mysql-replica-us-east-1a \
  --query 'DBInstances[0].DBInstanceStatus' --output text"

# 4. Update application config to point to new primary endpoint
# Edit SSM Parameter Store or Secrets Manager entry:
aws ssm put-parameter \
  --name "/prod/db/primary_host" \
  --value "prod-mysql-replica-us-east-1a.xxx.us-east-1.rds.amazonaws.com" \
  --type "SecureString" \
  --overwrite

# 5. Restart application pods to pick up new connection string
kubectl rollout restart deployment/api -n prod
```

---

## GCP Cloud SQL Failover

Cloud SQL HA uses a synchronous standby in a different zone. Failover is automatic.

### Manual switchover (planned)
```bash
# Trigger manual failover (preserves data, brief ~30s downtime)
gcloud sql instances failover prod-postgres-instance \
  --project=my-project

# Monitor
gcloud sql operations list \
  --instance=prod-postgres-instance \
  --filter="status!=DONE" \
  --format="table(name,status,startTime)"

# Verify instance is available
gcloud sql instances describe prod-postgres-instance \
  --format="value(state,gceZone)"
```

---

## Azure PostgreSQL Flexible Server Failover

### Planned failover (zone-redundant HA)
```bash
# Trigger switchover via Azure CLI
az postgres flexible-server restart \
  --resource-group prod-rg \
  --name prod-postgres-flexible \
  --failover Planned

# Monitor
az postgres flexible-server show \
  --resource-group prod-rg \
  --name prod-postgres-flexible \
  --query "{state:state,ha:highAvailability.state,zone:availabilityZone}"
```

---

## Post-Failover Validation

Run after **every** failover regardless of cloud/engine:

```bash
# 1. Application health check
curl -sf https://api.example.com/health | jq .database

# 2. Smoke test — read + write
psql "$DATABASE_URL" -c "
  BEGIN;
  INSERT INTO health_checks (check_time, check_type) VALUES (NOW(), 'failover-validation');
  SELECT COUNT(*) FROM health_checks WHERE check_type = 'failover-validation';
  ROLLBACK;
"

# 3. Verify no replication lag alerts firing
aws cloudwatch describe-alarms \
  --alarm-name-prefix "prod-rds-replica-lag" \
  --state-value ALARM \
  --output table

# 4. Check slow query log for any post-failover connection storms
aws rds describe-db-log-files \
  --db-instance-identifier prod-postgres \
  --filename-contains "slowquery"
```

---

## Rollback / Re-establish Replication

After emergency promotion, re-establish HA:

```bash
# Terraform: update module to re-add Multi-AZ or read replica
# In environments/aws/prod/main.tf:
#   module "rds" {
#     multi_az              = true   # was false during incident
#     replica_count         = 1
#   }

terraform plan -target=module.rds
terraform apply -target=module.rds -auto-approve
```

---

## Escalation Path

| Duration | Action |
|----------|--------|
| 0–5 min  | On-call engineer investigates |
| 5 min    | Initiate manual failover if auto hasn't triggered |
| 15 min   | Escalate to Database Lead |
| 30 min   | Escalate to VP Engineering, consider DR site activation |

---

## Related Runbooks

- [Incident Response](incident-response.md)
- [Disaster Recovery](disaster-recovery.md)
- [Cluster Scaling](cluster-scaling.md)
