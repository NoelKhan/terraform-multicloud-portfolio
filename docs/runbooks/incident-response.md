# Incident Response Runbook

**Classification:** Internal Operations  
**Last Updated:** 2026-05-31  
**Owner:** Platform Engineering Team  
**SLA Targets:** P0 < 15 min acknowledge | P1 < 1 hr | P2 < 4 hr | P3 < 24 hr

---

## Table of Contents

1. [Severity Classification](#1-severity-classification)
2. [On-Call Escalation Path](#2-on-call-escalation-path)
3. [Incident Command Structure](#3-incident-command-structure)
4. [Communication Templates](#4-communication-templates)
5. [Detection & Triage (0–15 min)](#5-detection--triage-015-min)
6. [Playbooks by Symptom](#6-playbooks-by-symptom)
   - [6.1 Service Completely Down (P0)](#61-service-completely-down-p0)
   - [6.2 Elevated Error Rate (P1)](#62-elevated-error-rate-p1)
   - [6.3 High Latency / Slow Requests (P1/P2)](#63-high-latency--slow-requests-p1p2)
   - [6.4 Database Failover / Unavailability](#64-database-failover--unavailability)
   - [6.5 Memory Leak / OOM Kill Loop](#65-memory-leak--oom-kill-loop)
   - [6.6 Certificate Expiry](#66-certificate-expiry)
   - [6.7 DDoS / Abnormal Traffic Spike](#67-ddos--abnormal-traffic-spike)
   - [6.8 Kubernetes Node Not Ready](#68-kubernetes-node-not-ready)
   - [6.9 Deployment Regression Rollback](#69-deployment-regression-rollback)
   - [6.10 Infrastructure Drift Detected](#610-infrastructure-drift-detected)
7. [Post-Incident Process](#7-post-incident-process)
8. [Useful Commands Reference](#8-useful-commands-reference)

---

## 1. Severity Classification

| Severity | Description | User Impact | Example |
|----------|-------------|-------------|---------|
| **P0** | Complete service outage | 100% of users affected | API returning 5xx, no traffic passing |
| **P1** | Major degradation | >25% of users affected OR SLO burn rate >6× | Error rate >5%, p99 latency >10s |
| **P2** | Minor degradation | <25% of users, workaround exists | Non-critical feature broken, slow dashboard |
| **P3** | Low impact / cosmetic | Minimal user impact | Incorrect metric, UI glitch in non-critical flow |

---

## 2. On-Call Escalation Path

```
Alert fires
     │
     ▼
Primary On-Call (5 min)
     │  no response
     ▼
Secondary On-Call (10 min)
     │  no response
     ▼
Engineering Manager (15 min)
     │  P0 only
     ▼
VP Engineering + CTO (20 min)
```

**Pages sent via:** PagerDuty → SMS + phone call  
**Slack channels:** `#incidents` (P0/P1), `#alerts` (P2/P3)

---

## 3. Incident Command Structure

For P0/P1 incidents, assign roles immediately:

| Role | Responsibility |
|------|----------------|
| **Incident Commander (IC)** | Coordinates response, owns timeline, makes go/no-go decisions |
| **Technical Lead** | Drives investigation and remediation |
| **Communications Lead** | Updates status page, drafts customer comms |
| **Scribe** | Real-time notes in incident doc (shared Google Doc or Notion) |

---

## 4. Communication Templates

### Status Page – Initial (T+5 min)
```
[INVESTIGATING] We are aware of an issue affecting [service].
Engineers are investigating. More updates in 15 minutes.
Started: [HH:MM UTC]
```

### Status Page – Update (every 15 min)
```
[UPDATE - HH:MM UTC] We have identified [root cause / still investigating].
Current impact: [X% of users affected].
Next update: [HH:MM UTC].
```

### Status Page – Resolution
```
[RESOLVED - HH:MM UTC] The issue affecting [service] has been resolved.
Duration: [X hours Y minutes].
We will publish a Post-Incident Review within 5 business days.
```

### Internal Slack (P0 open)
```
🚨 P0 INCIDENT OPENED – #INC-[NUMBER]
Service: [service name]
Impact: [description]
IC: @[name]
War room: [Zoom/Meet link]
Incident doc: [link]
```

---

## 5. Detection & Triage (0–15 min)

### Step 1: Confirm the alert is real (2 min)
```bash
# Check current error rate via CloudWatch
aws cloudwatch get-metric-statistics \
  --namespace AWS/ApplicationELB \
  --metric-name HTTPCode_Target_5XX_Count \
  --dimensions Name=LoadBalancer,Value=$(terraform output -raw alb_arn_suffix) \
  --start-time $(date -u -d '5 minutes ago' +%Y-%m-%dT%H:%M:%SZ) \
  --end-time $(date -u +%Y-%m-%dT%H:%M:%SZ) \
  --period 60 --statistics Sum

# Quick canary test
curl -sI https://api.example.com/health | head -5
```

### Step 2: Identify blast radius (3 min)
```bash
# Which services are affected?
kubectl get pods --all-namespaces | grep -v Running | grep -v Completed

# Recent events
kubectl get events --all-namespaces --sort-by='.lastTimestamp' | tail -30

# Check ALB target health
aws elbv2 describe-target-health \
  --target-group-arn $(terraform -chdir=environments/aws/prod output -json | jq -r '.target_group_arns.value.api')
```

### Step 3: Identify recent changes (5 min)
```bash
# Last 10 deployments (Helm)
helm history <release-name> -n app-backend --max 10

# CloudTrail – recent API calls that changed infra
aws cloudtrail lookup-events \
  --lookup-attributes AttributeKey=EventName,AttributeValue=RunInstances \
  --start-time $(date -u -d '1 hour ago' +%Y-%m-%dT%H:%M:%SZ) \
  --max-results 20

# GitHub – last merged PRs
git log --oneline --since="2 hours ago" origin/main
```

---

## 6. Playbooks by Symptom

---

### 6.1 Service Completely Down (P0)

**Symptoms:** ALB 5xx alarm, canary health check failing, zero successful requests

```bash
# 1. Check pod status
kubectl get pods -n app-backend -o wide

# 2. Check pod logs for crash loop
kubectl logs -n app-backend deployment/backend-deployment --previous --tail=100

# 3. Check recent Deployment events
kubectl describe deployment backend-deployment -n app-backend

# 4. Check if Deployment was recently updated
kubectl rollout history deployment/backend-deployment -n app-backend

# 5. QUICK FIX: rollback to previous known-good revision
kubectl rollout undo deployment/backend-deployment -n app-backend

# 6. Verify rollback succeeded
kubectl rollout status deployment/backend-deployment -n app-backend --timeout=120s

# 7. Confirm traffic recovering
watch -n5 'curl -sI https://api.example.com/health'
```

---

### 6.2 Elevated Error Rate (P1)

**Symptoms:** 5xx error rate >1%, CloudWatch `5XXError` alarm firing

```bash
# 1. Check which endpoint is failing
aws logs filter-log-events \
  --log-group-name /aws/applicationloadbalancer/access-logs \
  --filter-pattern '"5" "POST /api/"' \
  --start-time $(date -d '15 minutes ago' +%s)000

# 2. Application logs
kubectl logs -n app-backend -l app=backend --since=15m --tail=200 | grep -E "ERROR|FATAL"

# 3. Check downstream dependencies (DB, cache, external APIs)
kubectl exec -n app-backend deployment/backend-deployment -- \
  curl -sf http://localhost:8080/api/health/detailed

# 4. Check ElastiCache connection errors
aws cloudwatch get-metric-statistics \
  --namespace AWS/ElastiCache \
  --metric-name CurrConnections \
  --dimensions Name=ReplicationGroupId,Value=<redis-id> \
  --start-time $(date -u -d '30 minutes ago' +%Y-%m-%dT%H:%M:%SZ) \
  --end-time $(date -u +%Y-%m-%dT%H:%M:%SZ) \
  --period 60 --statistics Average

# 5. Check RDS connections / CPU
aws cloudwatch get-metric-statistics \
  --namespace AWS/RDS \
  --metric-name CPUUtilization \
  --dimensions Name=DBInstanceIdentifier,Value=<rds-id> \
  --start-time $(date -u -d '30 minutes ago' +%Y-%m-%dT%H:%M:%SZ) \
  --end-time $(date -u +%Y-%m-%dT%H:%M:%SZ) \
  --period 60 --statistics Average
```

---

### 6.3 High Latency / Slow Requests (P1/P2)

**Symptoms:** p99 latency >2s, `TargetResponseTime` alarm, user complaints about slowness

```bash
# 1. Check current latency percentiles
aws cloudwatch get-metric-statistics \
  --namespace AWS/ApplicationELB \
  --metric-name TargetResponseTime \
  --dimensions Name=LoadBalancer,Value=<alb-suffix> \
  --start-time $(date -u -d '30 minutes ago' +%Y-%m-%dT%H:%M:%SZ) \
  --end-time $(date -u +%Y-%m-%dT%H:%M:%SZ) \
  --period 60 --extended-statistics p50 p95 p99

# 2. Check pod CPU/memory utilisation
kubectl top pods -n app-backend --sort-by=cpu

# 3. Check HPA state
kubectl get hpa -n app-backend
kubectl describe hpa backend-hpa -n app-backend

# 4. Manually scale if HPA hasn't caught up
kubectl scale deployment backend-deployment -n app-backend --replicas=10

# 5. Check for slow DB queries
# (PostgreSQL slow query log via CloudWatch)
aws logs filter-log-events \
  --log-group-name /aws/rds/instance/<rds-id>/postgresql \
  --filter-pattern 'duration:' \
  --start-time $(date -d '30 minutes ago' +%s)000 | \
  grep -oP 'duration: \d+\.\d+' | sort -t: -k2 -rn | head -20

# 6. Check Redis cache hit rate
aws cloudwatch get-metric-statistics \
  --namespace AWS/ElastiCache \
  --metric-name CacheHitRate \
  --dimensions Name=ReplicationGroupId,Value=<redis-id> \
  --start-time $(date -u -d '30 minutes ago' +%Y-%m-%dT%H:%M:%SZ) \
  --end-time $(date -u +%Y-%m-%dT%H:%M:%SZ) \
  --period 60 --statistics Average
```

---

### 6.4 Database Failover / Unavailability

**Symptoms:** `RDSConnectionErrors` alarm, `DBInstanceNotAvailable` event

```bash
# 1. Check RDS status
aws rds describe-db-instances \
  --db-instance-identifier <rds-id> \
  --query 'DBInstances[0].{Status:DBInstanceStatus,AZ:AvailabilityZone,SecondaryAZ:SecondaryAvailabilityZone}'

# 2. Check recent RDS events
aws rds describe-events \
  --source-identifier <rds-id> \
  --source-type db-instance \
  --duration 60

# 3. Wait for automatic Multi-AZ failover (typically 60–120s)
# Do NOT force-failover unless RDS status stuck > 5 min

# 4. Force failover if stuck
aws rds reboot-db-instance --db-instance-identifier <rds-id> --force-failover

# 5. Update connection string if endpoint changed (Multi-AZ writer endpoint rotates)
# Verify app is using the CNAME endpoint, not the static IP:
dig +short <rds-endpoint>

# 6. Verify application reconnects (check connection pool metrics)
kubectl logs -n app-backend -l app=backend --since=5m | grep -E "reconnect|connection"
```

---

### 6.5 Memory Leak / OOM Kill Loop

**Symptoms:** Pods restarting, `OOMKilled` in pod status, memory alarm

```bash
# 1. Identify OOMKilled pods
kubectl get pods -n app-backend -o json | \
  jq '.items[] | select(.status.containerStatuses[].lastState.terminated.reason=="OOMKilled") | .metadata.name'

# 2. Check memory usage trend
kubectl top pods -n app-backend --sort-by=memory

# 3. Get memory profile before restart
kubectl exec -n app-backend <pod-name> -- cat /sys/fs/cgroup/memory/memory.usage_in_bytes

# 4. Increase memory limit temporarily (edit and apply)
kubectl patch deployment backend-deployment -n app-backend \
  --type='json' \
  -p='[{"op":"replace","path":"/spec/template/spec/containers/0/resources/limits/memory","value":"1Gi"}]'

# 5. Identify leak in heap dump
kubectl exec -n app-backend <pod-name> -- kill -SIGUSR1 1  # trigger heap dump if supported

# 6. Long-term: add resource monitoring sidecar or enable JVM heap analytics
```

---

### 6.6 Certificate Expiry

**Symptoms:** HTTPS connection errors, browser SSL warning, cert expiry alert

```bash
# 1. Check ACM certificate expiry
aws acm describe-certificate \
  --certificate-arn <cert-arn> \
  --query 'Certificate.{Status:Status,Expiry:NotAfter,Domains:DomainName}'

# 2. Check actual cert served by the endpoint
echo | openssl s_client -connect api.example.com:443 -servername api.example.com 2>/dev/null | \
  openssl x509 -noout -dates

# 3. If ACM cert – trigger re-validation
aws acm request-certificate \
  --domain-name api.example.com \
  --validation-method DNS \
  --subject-alternative-names "*.example.com"

# 4. If cert-manager (K8s) – force renewal
kubectl annotate certificate app-tls-cert -n app-frontend \
  cert-manager.io/issue-temporary-certificate="true"
kubectl delete secret app-tls -n app-frontend  # cert-manager will recreate

# 5. Verify new cert is issued
kubectl describe certificate app-tls-cert -n app-frontend
```

---

### 6.7 DDoS / Abnormal Traffic Spike

**Symptoms:** WAF alarm, ALB request count spike, origin CPU spike

```bash
# 1. Check WAF blocked request count
aws cloudwatch get-metric-statistics \
  --namespace AWS/WAFV2 \
  --metric-name BlockedRequests \
  --dimensions Name=WebACL,Value=<waf-name> Name=Region,Value=us-east-1 Name=Rule,Value=ALL \
  --start-time $(date -u -d '30 minutes ago' +%Y-%m-%dT%H:%M:%SZ) \
  --end-time $(date -u +%Y-%m-%dT%H:%M:%SZ) \
  --period 60 --statistics Sum

# 2. Identify top source IPs
aws logs filter-log-events \
  --log-group-name aws-waf-logs-<name> \
  --filter-pattern '{ $.action = "ALLOW" }' \
  --start-time $(date -d '10 minutes ago' +%s)000 | \
  jq -r '.events[].message | fromjson | .httpRequest.clientIp' | \
  sort | uniq -c | sort -rn | head -20

# 3. Enable AWS Shield Advanced rate-based rule (emergency)
aws wafv2 create-ip-set \
  --name DDoS-Block-$(date +%Y%m%d) \
  --scope REGIONAL \
  --ip-address-version IPV4 \
  --addresses <ip1>/32 <ip2>/32

# 4. Enable CloudFront + WAF rate limiting if not already active
# Update WAF rule to rate limit > 2000 req/5min per IP

# 5. Scale EKS node group if origin is overloaded
aws eks update-nodegroup-config \
  --cluster-name <cluster> \
  --nodegroup-name general \
  --scaling-config minSize=5,maxSize=20,desiredSize=10
```

---

### 6.8 Kubernetes Node Not Ready

**Symptoms:** Node `NotReady`, pods evicted, `kube-node-not-ready` alert

```bash
# 1. Identify not-ready nodes
kubectl get nodes | grep NotReady

# 2. Describe the node
kubectl describe node <node-name> | grep -A 20 "Conditions:"

# 3. Common causes: disk pressure, memory pressure, kubelet crash
ssh ec2-user@<node-ip> 'sudo systemctl status kubelet'
ssh ec2-user@<node-ip> 'df -h && free -m'

# 4. If disk pressure: clean Docker images
ssh ec2-user@<node-ip> 'sudo docker system prune -f'

# 5. Drain node safely (pods reschedule to healthy nodes)
kubectl drain <node-name> --ignore-daemonsets --delete-emptydir-data --grace-period=60

# 6. Terminate unhealthy node (ASG will replace it)
aws ec2 terminate-instances --instance-ids <instance-id>

# 7. Verify replacement node joins
kubectl get nodes -w
```

---

### 6.9 Deployment Regression Rollback

**Symptoms:** Error rate spike immediately after deploy, new pod version causing errors

```bash
# 1. Check when deployment changed
kubectl rollout history deployment/backend-deployment -n app-backend

# 2. Verify error rate started with deploy time
# Compare deploy timestamp with CloudWatch error metric

# 3. Immediate rollback (keep in progress while investigating)
kubectl rollout undo deployment/backend-deployment -n app-backend

# 4. Verify rollback
kubectl rollout status deployment/backend-deployment -n app-backend
kubectl get pods -n app-backend -o custom-columns=NAME:.metadata.name,IMAGE:.spec.containers[0].image

# 5. If using Helm
helm rollback <release-name> <previous-revision> -n app-backend --wait --timeout 5m

# 6. Block the bad image in your registry
# (Deny specific tag in ECR lifecycle policy or image signing policy)

# 7. Create hotfix branch from last-known-good tag
git checkout -b hotfix/<incident-id> <good-tag>
```

---

### 6.10 Infrastructure Drift Detected

**Symptoms:** `drift-check.yml` CI workflow detected changes, GitHub Issue opened

```bash
# 1. Review the plan output in the CI workflow run (link in the GitHub Issue)

# 2. Categorise each changed resource:
#    a) Intentional auto-scaling adjustment → update Terraform code, mark as expected
#    b) Manual change for incident response → incorporate into Terraform, document
#    c) Shadow ops / unauthorised change → escalate to security, remediate

# 3. For safe resources (tags, log retention), auto-apply:
terraform -chdir=environments/aws/prod plan -out=drift.tfplan
terraform -chdir=environments/aws/prod apply drift.tfplan

# 4. For high-risk resources (security groups, IAM), peer-review first:
#    - Open a PR with the `terraform import` or config change
#    - Get security team approval
#    - Apply through normal CI/CD pipeline

# 5. Investigate root cause via CloudTrail
aws cloudtrail lookup-events \
  --lookup-attributes AttributeKey=ResourceName,AttributeValue=<resource-id> \
  --start-time $(date -u -d '24 hours ago' +%Y-%m-%dT%H:%M:%SZ) \
  --max-results 10

# 6. Add prevention control (AWS Config rule or SCP if repeated)
```

---

## 7. Post-Incident Process

### Immediate (within 24 hours)
- [ ] Close the incident in PagerDuty
- [ ] Update status page to "Resolved"
- [ ] Send customer communication if P0/P1
- [ ] Open PIR (Post-Incident Review) document using template

### PIR Document Template
```
## Incident: [INC-NUMBER] – [Brief title]
**Date:** YYYY-MM-DD  
**Severity:** P0/P1/P2  
**Duration:** Xh Ym  
**IC:** @name  
**Scribe:** @name

### Timeline (UTC)
| Time  | Event |
|-------|-------|
| HH:MM | Alert fired |
| HH:MM | [action] |
| HH:MM | Root cause identified |
| HH:MM | Mitigation applied |
| HH:MM | Service recovered |

### Root Cause
[One paragraph – what failed and why]

### Impact
- Users affected: X%
- Revenue impact: ~$X
- Data loss: None / [description]

### What Went Well
- ...

### What Went Poorly
- ...

### Action Items
| Action | Owner | Due date |
|--------|-------|----------|
| [fix] | @name | YYYY-MM-DD |
```

### Blameless Culture
Post-mortems are **blameless**. The goal is to identify system weaknesses, not individual fault. Every human error is a sign of a process or tooling gap to fix.

---

## 8. Useful Commands Reference

```bash
# ── Kubernetes ──────────────────────────────────────────────
# All non-running pods across namespaces
kubectl get pods -A | grep -v Running | grep -v Completed

# Force-delete stuck terminating pod
kubectl delete pod <name> -n <ns> --grace-period=0 --force

# Get resource usage by namespace
kubectl top pods -A --sort-by=cpu | head -20

# Port-forward for local debugging
kubectl port-forward -n app-backend svc/backend-service 8080:8080

# ── AWS ─────────────────────────────────────────────────────
# List running EC2 instances with Name tag
aws ec2 describe-instances \
  --filters "Name=instance-state-name,Values=running" \
  --query 'Reservations[*].Instances[*].{ID:InstanceId,Name:Tags[?Key==`Name`]|[0].Value,IP:PrivateIpAddress}' \
  --output table

# Tail CloudWatch logs
aws logs tail /ecs/backend --follow --since 10m

# Describe most recent CloudWatch alarms in ALARM state
aws cloudwatch describe-alarms --state-value ALARM \
  --query 'MetricAlarms[*].{Name:AlarmName,Reason:StateReason}' --output table

# ── Terraform ───────────────────────────────────────────────
# Show current state for a resource
terraform state show module.rds.aws_db_instance.this

# Remove resource from state (without destroying it)
terraform state rm module.eks.aws_eks_cluster.this

# Import existing resource into state
terraform import module.vpc.aws_vpc.this vpc-XXXXXXXX

# ── Networking ──────────────────────────────────────────────
# Test DNS resolution from within cluster
kubectl run -it --rm dns-test --image=busybox --restart=Never -- nslookup backend-service.app-backend.svc.cluster.local

# Test connectivity pod → DB
kubectl run -it --rm pg-test --image=postgres:15 --restart=Never -- \
  psql "host=<rds-endpoint> dbname=appdb user=app" -c 'SELECT 1'
```
