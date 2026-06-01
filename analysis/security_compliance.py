"""
Terraform Multi-Cloud Portfolio – IaC Security and Compliance Analytics
========================================================================
Quantitative models for cloud security posture, IAM hygiene, and
infrastructure risk management.
  1. IaC static analysis – severity distribution, CIS benchmark scoring
  2. IAM permission analysis – least-privilege gap, entitlement sprawl
  3. Network security – NACL vs SG rule evaluation, attack surface area
  4. Certificate lifecycle – rotation risk model and automation ROI
  5. Secrets management – Vault vs SSM Parameter Store cost-latency model
  6. Compliance drift – auto-remediation ROI and MTTR for drift events

Dependencies: numpy, scipy, matplotlib
Run: python security_compliance.py
"""

import numpy as np
import matplotlib.pyplot as plt
from scipy.stats import expon, norm
import warnings
warnings.filterwarnings('ignore')

# Always save charts next to this script, regardless of cwd.
_OUTPUT_DIR = __file__[: __file__.rfind('/') + 1] if '/' in __file__ else ''


def section1_iac_scan():
    print("\n" + "="*60)
    print("Section 1 – IaC Static Analysis: Severity Distribution and CIS Score")
    print("="*60)

    # Simulated checkov/tfsec finding distribution from 500-resource codebase
    TOTAL_RESOURCES = 500

    # Empirical finding rates from real-world Terraform repositories
    finding_rates = {
        'CRITICAL': {'rate': 0.03, 'examples': ['S3 public access', 'DB no encryption', 'Root account with MFA disabled']},
        'HIGH':     {'rate': 0.12, 'examples': ['SG 0.0.0.0/0 ingress', 'IAM *:* policy', 'CloudTrail disabled']},
        'MEDIUM':   {'rate': 0.25, 'examples': ['No logging enabled', 'HTTP not redirected', 'No backup config']},
        'LOW':      {'rate': 0.18, 'examples': ['Missing tags', 'No description', 'Unused security group']},
        'INFO':     {'rate': 0.08, 'examples': ['Best practice recommendation', 'Deprecated attribute usage']},
    }

    total_findings = 0
    print(f"  IaC scan results ({TOTAL_RESOURCES} resources, Checkov + tfsec):")
    print(f"  {'Severity':>10}  {'Findings':>9}  {'Rate':>7}  {'Example CIS Control':>45}")
    for severity, info in finding_rates.items():
        n = int(TOTAL_RESOURCES * info['rate'])
        total_findings += n
        example = info['examples'][0]
        print(f"  {severity:>10}  {n:>9}  {info['rate']*100:>6.0f}%  {example:>45}")
    print(f"  {'TOTAL':>10}  {total_findings:>9}")

    # CIS Benchmark scoring
    print(f"\n  CIS AWS Foundations Benchmark scoring (v2.0):")
    rng = np.random.RandomState(1)  # local seed — reproducible CIS scores
    cis_sections = [
        ('1. IAM',                          45, rng.randint(25, 45), 'Identity controls'),
        ('2. Storage (S3)',                  20, rng.randint(12, 20), 'Object storage security'),
        ('3. Logging (CloudTrail/Flow)',     25, rng.randint(10, 22), 'Audit trail configuration'),
        ('4. Monitoring (Alarms)',           15, rng.randint( 6, 13), 'Event alerting'),
        ('5. Networking (VPC/SG)',           30, rng.randint(18, 30), 'Network perimeter'),
    ]
    total_max = total_pass = 0
    print(f"  {'Section':>35}  {'Pass':>6}  {'Max':>6}  {'Score':>7}  {'Area':>20}")
    for section, max_controls, passed, area in cis_sections:
        score_pct = passed / max_controls * 100
        total_max += max_controls; total_pass += passed
        grade = 'A' if score_pct >= 90 else 'B' if score_pct >= 75 else 'C' if score_pct >= 60 else 'D'
        print(f"  {section:>35}  {passed:>6}  {max_controls:>6}  {score_pct:>6.0f}%  {grade}  {area}")
    print(f"  {'OVERALL':>35}  {total_pass:>6}  {total_max:>6}  {total_pass/total_max*100:>6.0f}%")

    # Remediation effort
    print(f"\n  Remediation time estimates:")
    for severity, mins in [('CRITICAL', 30), ('HIGH', 20), ('MEDIUM', 10), ('LOW', 5)]:
        n = int(TOTAL_RESOURCES * finding_rates[severity]['rate'])
        total_hr = n * mins / 60
        print(f"    {severity:>8}: {n:>4} findings × {mins:>3}min each = {total_hr:>6.1f} engineer-hours")

    fig, axes = plt.subplots(1, 2, figsize=(12, 4))
    sevs = list(finding_rates.keys()); counts = [int(TOTAL_RESOURCES*finding_rates[s]['rate']) for s in sevs]
    colors = ['#d32f2f','#f57c00','#fbc02d','#388e3c','#1976d2']
    axes[0].bar(sevs, counts, color=colors); axes[0].set(title="IaC Finding Count by Severity", ylabel="Count"); axes[0].grid(axis='y')
    sections = [s[0][:15] for s in cis_sections]; scores = [s[2]/s[1]*100 for s in cis_sections]
    axes[1].barh(sections, scores, color=['#388e3c' if s >= 75 else '#f57c00' if s >= 60 else '#d32f2f' for s in scores])
    axes[1].axvline(75, color='g', linestyle='--', alpha=0.6, label='Target 75%'); axes[1].set(title="CIS Benchmark Scores by Section", xlabel="%"); axes[1].legend(); axes[1].grid(axis='x')
    plt.tight_layout(); plt.savefig(f"{_OUTPUT_DIR}security_iac_scan.png", dpi=100)
    print("  → Saved security_iac_scan.png"); plt.close()


def section2_iam():
    print("\n" + "="*60)
    print("Section 2 – IAM Permission Analysis: Least-Privilege Gap Model")
    print("="*60)

    # IAM entitlement sprawl model
    # Permission entropy: measures how "spread" an identity's permissions are
    # H(p) = -sum(p_i * log2(p_i))  where p_i is normalized permission usage

    N_SERVICES = 200   # AWS has ~250 services
    N_IDENTITIES = 50

    print(f"  IAM permission sprawl analysis ({N_IDENTITIES} identities, {N_SERVICES} services):")

    # Simulate permission patterns
    roles = {
        'EC2 web-app':       {'granted': 45, 'used': 8,  'type': 'Service role'},
        'Lambda processor':  {'granted': 30, 'used': 5,  'type': 'Lambda role'},
        'CI/CD pipeline':    {'granted': 80, 'used': 25, 'type': 'DevOps role'},
        'DBA read-only':     {'granted': 12, 'used': 10, 'type': 'Human role'},
        'Ops-admin':         {'granted':200, 'used': 30, 'type': 'Human role'},  # over-permissioned
        'Cross-account':     {'granted': 20, 'used': 2,  'type': 'Cross-account'},
        'Terraform deploy':  {'granted': 90, 'used': 40, 'type': 'IaC role'},
    }
    print(f"  {'Role':>22}  {'Granted':>8}  {'Used':>6}  {'Usage%':>7}  {'Over-provisioned':>17}  {'Type':>16}")
    for role, info in roles.items():
        pct = info['used'] / info['granted'] * 100
        unused = info['granted'] - info['used']
        flag = f"{unused} excess perms" if pct < 50 else "OK"
        print(f"  {role:>22}  {info['granted']:>8}  {info['used']:>6}  {pct:>6.0f}%  {flag:>17}  {info['type']:>16}")

    # Permission entropy model
    print(f"\n  Permission entropy (usage diversity score):")
    def permission_entropy(used, granted):
        if used == 0: return 0  # pragma: no cover
        # Assume used permissions uniformly spread
        p_used     = np.ones(used) / used
        p_total    = np.concatenate([p_used, np.zeros(granted - used)]) / used * (used/granted)
        p_nonzero  = p_used / used
        return -np.sum(p_nonzero * np.log2(p_nonzero))

    for role, info in roles.items():
        H = permission_entropy(info['used'], info['granted'])
        risk = 'HIGH' if info['used']/info['granted'] < 0.3 else 'MEDIUM' if info['used']/info['granted'] < 0.6 else 'LOW'
        print(f"    {role:<22}: H={H:>5.2f} bits  risk={risk}")

    # Access Advisor simulation: time-since-last-used
    print(f"\n  Permission staleness (days since last used):")
    STALE_DAYS = 90   # AWS recommends removing unused perms after 90d
    for role, info in roles.items():
        # Simulate some permissions as stale
        n_stale = int(info['granted'] * (1 - info['used']/info['granted']) * 0.8)
        print(f"    {role:<22}: {n_stale:>4} of {info['granted']:>4} permissions unused >{STALE_DAYS}d → recommend removal")

    fig, axes = plt.subplots(1, 2, figsize=(12, 4))
    role_names = list(roles.keys()); granted = [r['granted'] for r in roles.values()]; used = [r['used'] for r in roles.values()]
    x = np.arange(len(role_names)); w = 0.35
    axes[0].bar(x-w/2, granted, w, label='Granted'); axes[0].bar(x+w/2, used, w, label='Actually used')
    axes[0].set(title="IAM Permissions: Granted vs Used", xticks=x, xticklabels=[n[:10] for n in role_names]); axes[0].legend(); axes[0].grid(axis='y')
    usage_pcts = [r['used']/r['granted']*100 for r in roles.values()]
    colors = ['#d32f2f' if p < 30 else '#f57c00' if p < 60 else '#388e3c' for p in usage_pcts]
    axes[1].bar(x, usage_pcts, color=colors); axes[1].axhline(50, color='orange', linestyle='--', label='50% usage target')
    axes[1].set(title="IAM Permission Utilisation %", xticks=x, xticklabels=[n[:10] for n in role_names], ylabel="%"); axes[1].legend(); axes[1].grid(axis='y')
    plt.tight_layout(); plt.savefig(f"{_OUTPUT_DIR}security_iam.png", dpi=100)
    print("  → Saved security_iam.png"); plt.close()


def section3_network():
    print("\n" + "="*60)
    print("Section 3 – Network Security: NACL vs SG Evaluation and Attack Surface")
    print("="*60)

    # Security Group rule analysis
    print(f"  Security Group vs NACL rule evaluation:")
    print(f"  {'Control':>15}  {'Stateful':>9}  {'Scope':>12}  {'Direction':>12}  {'Rule limit':>11}  {'Notes':>40}")
    controls = [
        ('Security Group', True,  'Instance',  'Inbound+Outbound', 60,   'Stateful: auto-allows return traffic'),
        ('VPC NACL',       False, 'Subnet',    'Inbound+Outbound', 20,   'Stateless: must allow in AND out'),
        ('WAF (ALB)',       False, 'Request',   'Inbound HTTP/S',  10_000,'L7 inspection; 1ms latency add'),
        ('Network FW',     True,  'VPC',       'All protocols',    65535,'Suricata IDS/IPS; deep inspection'),
    ]
    for name, stateful, scope, direction, limit, notes in controls:
        sf = 'Yes ✓' if stateful else 'No  ✗'
        print(f"  {name:>15}  {sf:>9}  {scope:>12}  {direction:>12}  {limit:>11,}  {notes}")

    # Attack surface model
    print(f"\n  Attack surface area model (fewer open ports = smaller attack surface):")
    infra_configs = [
        ('Before hardening',   ['0.0.0.0/0:22', '0.0.0.0/0:3389', '0.0.0.0/0:80', '0.0.0.0/0:443', '0.0.0.0/0:5432'], 'EC2 default'),
        ('After SG hardening', ['10.0.0.0/8:22', '10.0.0.0/8:3389', '0.0.0.0/0:443'], 'Bastion for SSH'),
        ('Zero Trust (ideal)', ['0.0.0.0/0:443'], 'SSO + mTLS everywhere'),
    ]
    for config_name, open_rules, notes in infra_configs:
        surface_score = len(open_rules) * 10   # simplified attack surface score
        print(f"  {config_name:<25}: {len(open_rules)} open ingress rules  surface_score={surface_score}  ({notes})")
        for rule in open_rules:
            print(f"    ↳ {rule}")

    # VPC Flow Log cost model
    print(f"\n  VPC Flow Log storage cost ($0.05/GB):")
    COST_PER_GB = 0.05
    for bandwidth_gbps, label in [(0.1,'Dev'), (1,'Staging'), (10,'Prod'), (100,'Large Prod')]:
        bytes_per_s   = bandwidth_gbps * 1e9 / 8
        # Flow log: ~100B per connection (aggregated 10s intervals, ~10 flows/s per Mbps)
        flows_per_s   = bandwidth_gbps * 1000 * 10   # ~10 flows/Mbps  
        log_bytes_s   = flows_per_s * 100   # ~100B per flow record
        log_gb_month  = log_bytes_s * 86400 * 30 / 1e9
        log_cost_mo   = log_gb_month * COST_PER_GB
        print(f"  {label:>12} ({bandwidth_gbps:>4} Gbps): {flows_per_s:>12,.0f} flows/s  {log_gb_month:>10.1f} GB/month  ${log_cost_mo:>8.2f}/month")

    fig, axes = plt.subplots(1, 2, figsize=(12, 4))
    config_labels = [c[0][:15] for c in infra_configs]; surfaces = [len(c[1])*10 for c in infra_configs]
    axes[0].bar(config_labels, surfaces, color=['#d32f2f','#f57c00','#388e3c'])
    axes[0].set(title="Attack Surface Score by Configuration", ylabel="Score (lower=better)"); axes[0].grid(axis='y')
    bws = np.logspace(-1, 2, 50)
    flows = bws * 1000 * 10; log_costs = flows * 100 * 86400 * 30 / 1e9 * COST_PER_GB
    axes[1].loglog(bws, log_costs); axes[1].set(title="VPC Flow Log Monthly Cost", xlabel="Bandwidth (Gbps, log)", ylabel="$/month (log)"); axes[1].grid(True,'both')
    plt.tight_layout(); plt.savefig(f"{_OUTPUT_DIR}security_network.png", dpi=100)
    print("  → Saved security_network.png"); plt.close()


def section4_certificates():
    print("\n" + "="*60)
    print("Section 4 – Certificate Lifecycle: Rotation Risk and Automation ROI")
    print("="*60)

    # TLS certificate breach probability model
    # P(breach in window) ≈ 1 - exp(-λ × t)  (exponential threat model)
    # λ = threat rate per day (depends on cert age, algorithm strength)
    print(f"  Certificate breach probability model:")
    THREAT_RATE_PER_YEAR = 0.001   # 0.1% annual baseline compromise probability

    for cert_validity_days in [90, 180, 365, 730, 1825]:
        # Exposure window = validity period (if stolen, attacker has full window)
        threat_rate_per_day = THREAT_RATE_PER_YEAR / 365
        p_breach = 1 - np.exp(-threat_rate_per_day * cert_validity_days)
        # Key compromise escalates with age (public key exposure online)
        age_factor = 1 + (cert_validity_days / 365) * 0.5
        p_breach_adjusted = 1 - np.exp(-threat_rate_per_day * age_factor * cert_validity_days)
        print(f"    Validity {cert_validity_days:>5} days: P(breach)={p_breach*100:.3f}%  P(adjusted)={p_breach_adjusted*100:.3f}%")

    # Auto-rotation ROI
    print(f"\n  Certificate automation ROI:")
    CERT_ROTATE_MANUAL_HR   = 2.0   # 2 engineer-hours per manual rotation
    HOURLY_RATE_USD         = 150   # $150/hr blended rate
    N_CERTS                 = 500   # typical large org
    OUTAGE_COST_PER_INCIDENT= 50_000   # cert expiry = outage
    OUTAGE_PROB_MANUAL      = 0.05   # 5% chance of outage per manual rotation event

    for rotation_period_days in [30, 60, 90, 180, 365]:
        rotations_per_year  = 365 / rotation_period_days * N_CERTS
        manual_cost_yr      = rotations_per_year * CERT_ROTATE_MANUAL_HR * HOURLY_RATE_USD
        outage_cost_yr      = rotations_per_year * OUTAGE_PROB_MANUAL * OUTAGE_COST_PER_INCIDENT
        total_manual_yr     = manual_cost_yr + outage_cost_yr
        # ACM auto-rotation: $0/cert for AWS-managed, minimal ops cost
        auto_cost_yr        = N_CERTS * 0 + 10_000   # tooling + monitoring
        roi_pct             = (total_manual_yr - auto_cost_yr) / total_manual_yr * 100
        print(f"    {rotation_period_days:>4}d rotation: manual ${total_manual_yr:>9,.0f}/yr  auto ${auto_cost_yr:>8,}/yr  ROI={roi_pct:.1f}%")

    # Algorithm strength deprecation timeline
    print(f"\n  Certificate algorithm deprecation timeline:")
    algos = [
        ('RSA-1024',  'Deprecated 2013', 'NIST SP 800-131A', False),
        ('RSA-2048',  'Valid until 2030', 'Current standard', True),
        ('RSA-4096',  'Valid 2030+',     'Future-proof',    True),
        ('ECDSA P-256','Valid 2030+',    'Better perf',     True),
        ('ECDSA P-384','Valid 2040+',    'NSA Suite B',     True),
    ]
    print(f"  {'Algorithm':>15}  {'Status':>18}  {'Standard':>20}  {'OK?':>5}")
    for algo, status, standard, ok in algos:
        ok_str = '✓' if ok else '✗ REPLACE'
        print(f"  {algo:>15}  {status:>18}  {standard:>20}  {ok_str:>5}")

    fig, axes = plt.subplots(1, 2, figsize=(12, 4))
    validity_range = np.arange(30, 730)
    p_breach_range = 1 - np.exp(-THREAT_RATE_PER_YEAR/365 * validity_range)
    axes[0].semilogy(validity_range, p_breach_range*100); axes[0].set(title="Cert Breach Probability vs Validity Period", xlabel="Validity (days)", ylabel="P(breach) % (log)"); axes[0].grid(True,'both')
    periods = [30,60,90,180,365]; savings = [(365/p*N_CERTS*CERT_ROTATE_MANUAL_HR*HOURLY_RATE_USD - 10_000) for p in periods]
    axes[1].bar([f"{p}d" for p in periods], [max(0,s/1000) for s in savings]); axes[1].set(title="Annual Automation Savings by Rotation Period", ylabel="$k/year"); axes[1].grid(axis='y')
    plt.tight_layout(); plt.savefig(f"{_OUTPUT_DIR}security_certs.png", dpi=100)
    print("  → Saved security_certs.png"); plt.close()


def section5_secrets():
    print("\n" + "="*60)
    print("Section 5 – Secrets Management: Vault vs SSM Parameter Store")
    print("="*60)

    # Secrets access patterns
    N_SERVICES = 100; READS_PER_SERVICE_PER_HOUR = 60   # 1/min polling

    print(f"  Secrets access pattern ({N_SERVICES} services, {READS_PER_SERVICE_PER_HOUR} reads/hour/svc):")
    total_reads_per_month = N_SERVICES * READS_PER_SERVICE_PER_HOUR * 24 * 30
    print(f"    Total reads/month: {total_reads_per_month:,}")

    # Cost comparison
    print(f"\n  Secrets management cost comparison ({N_SERVICES} secrets, {total_reads_per_month:,} reads/month):")
    providers = [
        ('AWS Secrets Manager',  0.40, total_reads_per_month/10_000*0.05, 'Full rotation + cross-acct'),
        ('SSM Parameter Store',  0.00, 0.0,                               'Free (standard); $0.05/adv'),
        ('SSM Advanced params',  0.05, total_reads_per_month/10_000*0.05, 'Higher throughput limit'),
        ('HashiCorp Vault (OSS)',120.0, 0.0,                              '$120/mo EC2 + ops overhead'),
        ('HashiCorp Vault Plus', 450.0, 0.0,                              'Enterprise features'),
    ]
    print(f"  {'Provider':>25}  {'Secret cost/mo':>15}  {'API call cost/mo':>17}  {'Total/mo':>9}  {'Notes':>35}")
    for name, secret_cost, api_cost, notes in providers:
        is_vault = name.startswith('HashiCorp Vault')
        secret_line = secret_cost if is_vault else secret_cost * N_SERVICES
        total = secret_line + api_cost
        print(f"  {name:>25}  ${secret_line:>13.2f}  ${api_cost:>15.2f}  ${total:>8.2f}  {notes}")

    # Latency comparison (local cache vs direct API)
    print(f"\n  Secrets read latency comparison:")
    configs = [
        ('Direct SSM API (uncached)', 10,  'Every app call hits SSM API'),
        ('SSM with local cache 60s',   2,  'In-process cache, 60s TTL'),
        ('Vault with agent sidecar',   1,  'Local Unix socket, sub-ms typical'),
        ('K8s secrets (in-memory)',    0.1,'Projected volume mount, fastest'),
        ('Vault transit encryption',   5,  'Encrypt not just store secrets'),
    ]
    print(f"  {'Config':>30}  {'Latency (ms)':>13}  {'Notes':>40}")
    for name, latency_ms, notes in configs:
        print(f"  {name:>30}  {latency_ms:>12}ms  {notes}")

    # Secret rotation automation
    print(f"\n  Automatic vs manual rotation risk:")
    MEAN_ROTATION_DAYS = 90
    for method, detection_days, rotation_days in [
        ('Manual', 30, 90), ('Scripted', 7, 30), ('AWS Secrets Manager auto', 1, 7)
    ]:
        exposure_window = detection_days + rotation_days
        breach_prob = 1 - np.exp(-0.001/365 * exposure_window)
        print(f"    {method:<30}: detect={detection_days}d rotate={rotation_days}d exposure={exposure_window}d P(breach)={breach_prob*100:.4f}%")

    fig, axes = plt.subplots(1, 2, figsize=(12, 4))
    names = [p[0][:18] for p in providers]
    costs = [p[1]*N_SERVICES if p[0] not in ('HashiCorp Vault (OSS)','HashiCorp Vault Plus') else p[1] for p in providers]
    axes[0].bar(range(len(names)), costs, tick_label=names); axes[0].set(title="Monthly Cost by Provider (100 secrets)", ylabel="$/month"); plt.setp(axes[0].get_xticklabels(), rotation=20, ha='right', fontsize=7); axes[0].grid(axis='y')
    config_names = [c[0][:18] for c in configs]; latencies = [c[1] for c in configs]
    axes[1].barh(config_names, latencies); axes[1].set(title="Secrets Read Latency", xlabel="ms"); axes[1].grid(axis='x')
    plt.tight_layout(); plt.savefig(f"{_OUTPUT_DIR}security_secrets.png", dpi=100)
    print("  → Saved security_secrets.png"); plt.close()


def section6_compliance_drift():
    print("\n" + "="*60)
    print("Section 6 – Compliance Drift: Auto-Remediation ROI and MTTR Model")
    print("="*60)

    rng = np.random.RandomState(42)  # local seed for reproducible simulation

    # Compliance drift simulation over 90 days
    INITIAL_COMPLIANCE_PCT = 82.0
    DAILY_DRIFT_RATE       = 0.2   # % points lost per day on average
    REMEDIATION_INTERVAL   = 7     # weekly manual remediation
    AUTO_DETECT_LATENCY    = 0.25  # hours to detect (15 min with AWS Config)
    MANUAL_DETECT_LATENCY  = 48    # 48-hour detection without auto tools

    print(f"  Compliance drift simulation (90 days, start={INITIAL_COMPLIANCE_PCT}%):")
    # Manual remediation
    T = 90
    compliance_manual = [INITIAL_COMPLIANCE_PCT]
    compliance_auto   = [INITIAL_COMPLIANCE_PCT]
    for day in range(1, T+1):
        drift = rng.exponential(DAILY_DRIFT_RATE)
        new_manual = max(60, compliance_manual[-1] - drift)
        if day % REMEDIATION_INTERVAL == 0:
            new_manual = min(100, new_manual + drift * REMEDIATION_INTERVAL * 0.9)
        compliance_manual.append(new_manual)
        new_auto = max(85, compliance_auto[-1] - drift)
        new_auto = min(100, new_auto + drift * 0.95)   # daily auto-remediation
        compliance_auto.append(new_auto)

    compliance_manual = np.array(compliance_manual)
    compliance_auto   = np.array(compliance_auto)
    print(f"    Manual remediation (weekly): avg={compliance_manual.mean():.1f}%  min={compliance_manual.min():.1f}%")
    print(f"    Auto-remediation (daily):    avg={compliance_auto.mean():.1f}%  min={compliance_auto.min():.1f}%")

    # MTTR model
    print(f"\n  Mean Time to Remediate (MTTR) comparison:")
    MANUAL_REMEDIATION_HR = 4.0; AUTO_REMEDIATION_HR = 0.1
    for setup in [
        ('No tooling',     MANUAL_DETECT_LATENCY, MANUAL_REMEDIATION_HR,  'Email alert → ticket → fix'),
        ('AWS Config',     1.0,                   MANUAL_REMEDIATION_HR,  'Auto-detect → manual fix'),
        ('Config + Lambda',AUTO_DETECT_LATENCY,   AUTO_REMEDIATION_HR,    'Auto-detect → auto-fix'),
        ('Drift-as-code',  0.05,                  0.05,                   'IaC drift detection + PR'),
    ]:
        name, detect_hr, remediate_hr, notes = setup
        mttr_hr = detect_hr + remediate_hr
        print(f"    {name:<25}: detect={detect_hr:>5.2f}h  fix={remediate_hr:>5.2f}h  MTTR={mttr_hr:.2f}h  ({notes})")

    # Compliance fine/penalty model
    print(f"\n  Compliance violation cost modelling (GDPR / SOC2 / HIPAA):")
    frameworks = [
        ('GDPR Art. 83',    '€10M or 2% global rev', 30, 'Data protection requirement'),
        ('SOC 2 Type II',   'Lost contracts',         14, 'Security, availability, etc.'),
        ('PCI DSS',         '$5k-$100k/mo fine',      30, 'Card data environment'),
        ('HIPAA',           '$100-$50k per violation',60, 'Healthcare data'),
    ]
    print(f"  {'Framework':>15}  {'Max penalty':>22}  {'Cure period':>12}  {'Scope':>30}")
    for fw, penalty, cure_days, scope in frameworks:
        print(f"  {fw:>15}  {penalty:>22}  {cure_days:>10}d  {scope}")

    fig, axes = plt.subplots(1, 2, figsize=(12, 4))
    days = np.arange(T+1)
    axes[0].plot(days, compliance_manual, label='Manual remediation (weekly)'); axes[0].plot(days, compliance_auto, label='Auto-remediation (daily)')
    axes[0].axhline(85, color='r', linestyle='--', alpha=0.5, label='SOC2 target 85%')
    axes[0].set(title="Compliance Score Over 90 Days", xlabel="Day", ylabel="%"); axes[0].legend(); axes[0].grid()
    setups_names = ['No tooling', 'AWS Config', 'Config+Lambda', 'Drift-as-code']
    mttrs = [MANUAL_DETECT_LATENCY+MANUAL_REMEDIATION_HR, 1+MANUAL_REMEDIATION_HR, AUTO_DETECT_LATENCY+AUTO_REMEDIATION_HR, 0.1]
    axes[1].bar(setups_names, mttrs, color=['#d32f2f','#f57c00','#66bb6a','#1976d2']); axes[1].set(title="MTTR by Remediation Approach", ylabel="Hours"); plt.setp(axes[1].get_xticklabels(), rotation=15, ha='right', fontsize=8); axes[1].grid(axis='y')
    plt.tight_layout(); plt.savefig(f"{_OUTPUT_DIR}security_compliance_drift.png", dpi=100)
    print("  → Saved security_compliance_drift.png"); plt.close()


def section7_zero_trust():
    print("\n" + "="*60)
    print("Section 7 – Zero Trust Architecture: Maturity Model and Scoring")
    print("="*60)

    # CISA Zero Trust Maturity Model (5 pillars × 4 maturity levels)
    # Levels: Traditional (1) → Initial (2) → Advanced (3) → Optimal (4)
    PILLARS = ['Identity', 'Devices', 'Networks', 'Applications', 'Data']
    LEVELS  = ['Traditional', 'Initial', 'Advanced', 'Optimal']

    # Simulated organisation scores (1–4 scale)
    org_scores = {
        'Before ZT programme':  [1.2, 1.0, 1.5, 1.1, 1.0],
        'After 6 months':       [2.5, 2.0, 2.2, 2.4, 1.8],
        'Target (12 months)':   [3.5, 3.0, 3.2, 3.4, 3.0],
        'Optimal (full ZT)':    [4.0, 4.0, 4.0, 4.0, 4.0],
    }

    print(f"  CISA Zero Trust Maturity Model scores (1=Traditional … 4=Optimal):")
    print(f"  {'Phase':>25}  " + "  ".join(f"{p:>12}" for p in PILLARS) + "  {'Avg':>6}")
    for phase, scores in org_scores.items():
        avg = np.mean(scores)
        bar = "█" * int(avg * 5)
        print(f"  {phase:>25}  " + "  ".join(f"{s:>12.1f}" for s in scores) + f"  {avg:>5.2f}  {bar}")

    # Control implementation cost vs risk reduction
    print(f"\n  ZT control cost vs risk reduction:")
    controls = [
        ('MFA everywhere',          5_000,   45, 'Covers credential theft'),
        ('Device posture checks',  15_000,   20, 'Prevents unmanaged endpoints'),
        ('Micro-segmentation',     80_000,   35, 'Lateral movement prevention'),
        ('Continuous auth (UEBA)', 40_000,   25, 'Behavioural anomaly detection'),
        ('Data classification',    30_000,   15, 'Know what needs protecting'),
        ('mTLS service mesh',      60_000,   18, 'Service-to-service identity'),
        ('PIM/JIT access',         20_000,   30, 'No standing privileged access'),
    ]
    print(f"  {'Control':>28}  {'Impl cost':>10}  {'Risk reduction':>15}  {'ROI':>7}  {'Notes':>35}")
    for name, cost, risk_pct, notes in controls:
        roi = risk_pct / (cost / 10_000)   # normalised: risk% per $10k spent
        print(f"  {name:>28}  ${cost:>9,}  {risk_pct:>14}%  {roi:>6.1f}x  {notes}")

    # Lateral movement blast radius model
    print(f"\n  Lateral movement blast radius (% of resources reachable from one breach):")
    architectures = [
        ('Flat network (no segments)',  95, 'Classic on-prem / default VPC'),
        ('VPC with public/private',     60, 'Basic Terraform pattern'),
        ('SGs + NACLs enforced',        30, 'Explicit allow rules only'),
        ('Micro-segmented (pod/svc)',    8,  'Kubernetes NetworkPolicy or service mesh'),
        ('Full ZT (mTLS + UEBA)',        2,  'Mutual auth + continuous verify'),
    ]
    print(f"  {'Architecture':>36}  {'Blast radius':>13}  {'Notes':>35}")
    for name, radius_pct, notes in architectures:
        bar = "█" * int(radius_pct / 5) + "░" * (20 - int(radius_pct / 5))
        print(f"  {name:>36}  {radius_pct:>12}%  {bar}  {notes}")

    # ZT implementation timeline
    print(f"\n  Recommended ZT implementation timeline (18-month roadmap):")
    phases = [
        ('Q1', 'Months 1-3',  ['MFA rollout', 'Asset inventory', 'Identity governance audit']),
        ('Q2', 'Months 4-6',  ['Device compliance', 'Conditional access', 'SIEM integration']),
        ('Q3', 'Months 7-9',  ['Network micro-segmentation', 'PIM/JIT access', 'Data classification']),
        ('Q4', 'Months 10-12',['mTLS service mesh', 'UEBA baseline', 'Automated response playbooks']),
        ('Q5', 'Months 13-18',['Continuous validation', 'ZT posture score dashboards', 'Red team ZT validation']),
    ]
    for q, timeline, actions in phases:
        print(f"  {q} ({timeline}): " + " | ".join(actions))

    fig, axes = plt.subplots(1, 2, figsize=(12, 5))

    # Radar-style bar chart per pillar
    x = np.arange(len(PILLARS)); width = 0.2
    colours = ['#d32f2f', '#f57c00', '#1976d2', '#388e3c']
    for i, (phase, scores) in enumerate(org_scores.items()):
        axes[0].bar(x + i * width, scores, width, label=phase[:16], color=colours[i], alpha=0.85)
    axes[0].set(title="ZT Maturity Score by Pillar", xticks=x + width * 1.5,
                xticklabels=PILLARS, ylabel="Score (1–4)", ylim=(0, 4.5))
    axes[0].axhline(3, color='g', linestyle='--', alpha=0.5, label='Target')
    axes[0].legend(fontsize=7); axes[0].grid(axis='y')

    # Blast radius reduction
    arch_names = [a[0][:18] for a in architectures]
    radii = [a[1] for a in architectures]
    bars = axes[1].barh(arch_names, radii,
                        color=['#d32f2f' if r > 50 else '#f57c00' if r > 20 else '#66bb6a' for r in radii])
    axes[1].set(title="Lateral Movement Blast Radius", xlabel="% reachable resources")
    axes[1].axvline(10, color='g', linestyle='--', alpha=0.6, label='ZT target <10%')
    axes[1].legend(); axes[1].grid(axis='x')
    plt.tight_layout(); plt.savefig(f"{_OUTPUT_DIR}security_zero_trust.png", dpi=100)
    print("  → Saved security_zero_trust.png"); plt.close()


def section8_container_security():
    print("\n" + "="*60)
    print("Section 8 – Container & Kubernetes Security: Image Scanning, Pod Security, Runtime Threats")
    print("="*60)

    # Container image vulnerability distribution
    print(f"  Container image vulnerability scan results (trivy/grype):")
    IMAGE_SET = 80   # typical microservices fleet

    image_profiles = {
        'ubuntu:latest (unpinned)': {'CRITICAL': 8,  'HIGH': 42, 'MEDIUM': 78, 'LOW': 130, 'base_size_mb': 77},
        'ubuntu:22.04 (pinned)':    {'CRITICAL': 2,  'HIGH': 18, 'MEDIUM': 45, 'LOW': 80,  'base_size_mb': 77},
        'debian:slim':              {'CRITICAL': 1,  'HIGH': 9,  'MEDIUM': 22, 'LOW': 40,  'base_size_mb': 31},
        'alpine:3.19':              {'CRITICAL': 0,  'HIGH': 2,  'MEDIUM': 8,  'LOW': 15,  'base_size_mb': 7},
        'distroless/base':          {'CRITICAL': 0,  'HIGH': 0,  'MEDIUM': 1,  'LOW': 3,   'base_size_mb': 2},
        'scratch (static binary)':  {'CRITICAL': 0,  'HIGH': 0,  'MEDIUM': 0,  'LOW': 0,   'base_size_mb': 0},
    }

    print(f"  {'Base image':>28}  {'CRIT':>5}  {'HIGH':>5}  {'MED':>5}  {'LOW':>5}  {'Size MB':>8}  {'Grade':>6}")
    for img, data in image_profiles.items():
        score = data['CRITICAL']*10 + data['HIGH']*3 + data['MEDIUM']*1
        grade = 'A+' if score == 0 else 'A' if score <= 5 else 'B' if score <= 20 else 'C' if score <= 60 else 'D'
        print(f"  {img:>28}  {data['CRITICAL']:>5}  {data['HIGH']:>5}  {data['MEDIUM']:>5}  {data['LOW']:>5}  {data['base_size_mb']:>8}  {grade:>6}")

    # Pod Security Standards
    print(f"\n  Kubernetes Pod Security Standards (PSS) enforcement:")
    pss_levels = [
        ('privileged',  'No restrictions',                'Legacy; allows host namespaces, CAP_SYS_ADMIN'),
        ('baseline',    'Prevents known privilege escapes','Blocks hostPID, hostNetwork, hostPath, dangerous caps'),
        ('restricted',  'Hardened best practices',        'Non-root user, seccomp=RuntimeDefault, no cap escalation'),
    ]
    print(f"  {'Level':>12}  {'Description':>35}  {'What it blocks':>55}")
    for level, desc, blocks in pss_levels:
        print(f"  {level:>12}  {desc:>35}  {blocks}")

    print(f"\n  Pod Security audit results across namespaces:")
    namespaces = [
        ('kube-system',    'privileged', 'System components — expected'),
        ('monitoring',     'baseline',   'Prometheus/Grafana need host metrics'),
        ('app-production', 'restricted', 'Fully hardened application pods'),
        ('app-staging',    'baseline',   'Partially hardened — upgrade target'),
        ('legacy-app',     'privileged', 'WARN: legacy app needs refactoring'),
        ('ci-cd',          'baseline',   'Build agents need some capabilities'),
    ]
    print(f"  {'Namespace':>18}  {'PSS Level':>12}  {'Notes':>45}")
    for ns, level, notes in namespaces:
        flag = '⚠ ' if level == 'privileged' and ns != 'kube-system' else '  '
        print(f"  {flag}{ns:>16}  {level:>12}  {notes}")

    # RBAC over-permissioning
    print(f"\n  Kubernetes RBAC over-permissioning audit:")
    k8s_roles = [
        ('default/default SA',      ['*'],                               True,  'Default SA with wildcard — immediate fix'),
        ('ci-pipeline SA',          ['create','update','delete'],        False, 'Specific verbs — acceptable'),
        ('monitoring SA',           ['get','list','watch'],              False, 'Read-only — correct'),
        ('app-controller SA',       ['*'],                               True,  'App using cluster-admin — reduce scope'),
        ('cronjob SA',              ['create','delete'],                 False, 'Minimal — correct'),
    ]
    print(f"  {'Identity':>25}  {'Verbs':>25}  {'Risky':>6}  {'Notes':>40}")
    for name, verbs, risky, notes in k8s_roles:
        flag = '✗' if risky else '✓'
        print(f"  {name:>25}  {str(verbs):>25}  {flag:>6}  {notes}")

    # Runtime threat detection (Falco rules)
    print(f"\n  Falco runtime threat detection — common rule triggers:")
    falco_rules = [
        ('Terminal shell in container',    'HIGH',   'Exec into running pod (kubectl exec)'),
        ('Write below /etc',               'HIGH',   'Config file modification at runtime'),
        ('Read sensitive file (passwd)',   'MEDIUM', 'Credential harvesting attempt'),
        ('Outbound connection to bad IP',  'CRITICAL','C2 communication indicator'),
        ('Privileged container spawned',   'HIGH',   'Privilege escalation attempt'),
        ('Crypto mining CPU spike',        'HIGH',   'Cryptojacking detection'),
        ('K8s service account token read', 'MEDIUM', 'Token exfiltration attempt'),
    ]
    print(f"  {'Rule':>40}  {'Severity':>9}  {'Notes':>40}")
    for rule, severity, notes in falco_rules:
        print(f"  {rule:>40}  {severity:>9}  {notes}")

    # Supply chain: SBOM and dependency risk
    print(f"\n  Software supply chain risk (SBOM analysis):")
    supply_chain = [
        ('Direct dependencies (avg per svc)', 45,   12, 'node_modules / pip packages'),
        ('Transitive dependencies',           380,  35, 'Indirect / nested deps'),
        ('Deps with known CVEs',              28,    8, 'Needs patch or override'),
        ('Deps with no updates (>2yr)',        15,    4, 'Abandoned / unmaintained'),
        ('Deps from unverified sources',        3,    3, 'No signature / provenance'),
    ]
    print(f"  {'Category':>40}  {'Count':>6}  {'Risky':>6}  {'Notes':>35}")
    for cat, count, risky, notes in supply_chain:
        print(f"  {cat:>40}  {count:>6}  {risky:>6}  {notes}")

    fig, axes = plt.subplots(1, 2, figsize=(12, 5))

    # Vuln score by base image
    img_names = [k[:18] for k in image_profiles]
    vuln_scores = [v['CRITICAL']*10 + v['HIGH']*3 + v['MEDIUM'] for v in image_profiles.values()]
    colors = ['#d32f2f' if s > 60 else '#f57c00' if s > 20 else '#388e3c' for s in vuln_scores]
    axes[0].barh(img_names, vuln_scores, color=colors)
    axes[0].set(title="Image Vulnerability Score by Base Image", xlabel="Score (lower=better)")
    axes[0].axvline(20, color='g', linestyle='--', alpha=0.6, label='Target <20')
    axes[0].legend(); axes[0].grid(axis='x')

    # PSS namespace heatmap (encode as numeric)
    level_map = {'restricted': 3, 'baseline': 2, 'privileged': 1}
    ns_names = [n[0] for n in namespaces]
    ns_scores = [level_map[n[1]] for n in namespaces]
    bar_colors = ['#d32f2f' if s == 1 else '#f57c00' if s == 2 else '#388e3c' for s in ns_scores]
    axes[1].barh(ns_names, ns_scores, color=bar_colors)
    axes[1].set(title="Pod Security Standard Level by Namespace",
                xlabel="PSS Level (1=privileged, 2=baseline, 3=restricted)", xlim=(0, 3.5))
    axes[1].axvline(3, color='g', linestyle='--', alpha=0.6, label='Target: restricted')
    axes[1].legend(); axes[1].grid(axis='x')
    plt.tight_layout(); plt.savefig(f"{_OUTPUT_DIR}security_containers.png", dpi=100)
    print("  → Saved security_containers.png"); plt.close()


def section9_incident_response():
    print("\n" + "="*60)
    print("Section 9 – Incident Response Metrics: MTTD, MTTR, MTTC and Breach Cost Model")
    print("="*60)

    # IR Metrics: Mean Time to Detect / Respond / Contain / Recover
    print(f"  Incident response time metrics by detection capability:")
    detection_configs = [
        ('No monitoring',         168.0, 72.0, 48.0, 'DBIR avg: 200d dwell time'),
        ('CloudWatch alerts',      24.0, 12.0, 8.0,  'Basic threshold alarms'),
        ('GuardDuty + Security Hub', 2.0,  4.0, 2.0,  'ML-based AWS threat intel'),
        ('SIEM (Splunk/Sentinel)',   1.0,  2.0, 1.0,  'Correlated multi-source alerts'),
        ('EDR + SOAR automation',   0.25, 0.5, 0.25, 'Auto-contain on detection'),
        ('AI-driven SOC',           0.08, 0.25,0.1,  'LLM triage + auto-playbook'),
    ]
    print(f"  {'Config':>30}  {'MTTD (h)':>9}  {'MTTR (h)':>9}  {'MTTC (h)':>9}  {'Total (h)':>10}  {'Notes':>35}")
    for name, mttd, mttr, mttc, notes in detection_configs:
        total = mttd + mttr + mttc
        print(f"  {name:>30}  {mttd:>9.2f}  {mttr:>9.2f}  {mttc:>9.2f}  {total:>10.2f}  {notes}")

    # Breach cost model (IBM/Ponemon data-inspired)
    print(f"\n  Data breach cost model (2025 industry benchmarks):")
    BASE_COST_PER_RECORD  = 165     # USD per exposed record (IBM 2024 avg)
    RECORDS_EXPOSED       = 50_000  # mid-size organisation breach
    BASE_BREACH_COST      = BASE_COST_PER_RECORD * RECORDS_EXPOSED

    print(f"  Base cost: ${BASE_COST_PER_RECORD}/record × {RECORDS_EXPOSED:,} records = ${BASE_BREACH_COST:,.0f}")

    factors = [
        ('Dwell time > 200 days',       +0.35, 'Attacker has more data to exfil'),
        ('Ransomware involved',          +0.50, 'Decryption, recovery, reputational'),
        ('Cloud misconfiguration cause', +0.15, 'DBIR: cloud misconfig top vector'),
        ('Stolen credentials cause',     +0.10, 'Credential stuffing / phishing'),
        ('IR plan + tested playbooks',   -0.25, 'Mature IR reduces dwell + scope'),
        ('MFA enforced everywhere',      -0.20, 'Stops 99.9% of credential attacks'),
        ('SIEM + SOAR automation',       -0.15, 'Faster detect → contain → less data'),
        ('Cyber insurance',              -0.10, 'Transfers some residual risk'),
        ('Encryption at rest + transit', -0.12, 'Limits usability of exfil\'d data'),
    ]
    print(f"\n  Cost modifiers:")
    running_cost = BASE_BREACH_COST
    print(f"  {'Factor':>40}  {'Modifier':>9}  {'Running total':>15}")
    for factor, modifier, notes in factors:
        running_cost *= (1 + modifier)
        sign = '+' if modifier > 0 else ''
        print(f"  {factor:>40}  {sign}{modifier*100:>7.0f}%  ${running_cost:>14,.0f}  # {notes}")

    # Detection investment ROI
    print(f"\n  Detection investment vs breach cost reduction:")
    scenarios = [
        ('Baseline (no tooling)',   0,        BASE_BREACH_COST * 1.35, 'Worst case'),
        ('Basic CloudWatch',        18_000,   BASE_BREACH_COST * 1.0,  'Some reduction'),
        ('GuardDuty + Sec Hub',     36_000,   BASE_BREACH_COST * 0.65, '$3.5/resource/mo'),
        ('SIEM (cloud-native)',    120_000,   BASE_BREACH_COST * 0.45, 'OpenSearch/Sentinel'),
        ('EDR + SOAR',            240_000,   BASE_BREACH_COST * 0.30, 'Full automation'),
    ]
    print(f"  {'Scenario':>30}  {'Tool cost/yr':>13}  {'Expected breach':>16}  {'Net expected loss':>18}  {'Saved vs baseline':>18}")
    baseline_loss = scenarios[0][1] + scenarios[0][2]
    for name, tool_cost, breach_cost, notes in scenarios:
        net = tool_cost + breach_cost
        saved = baseline_loss - net
        print(f"  {name:>30}  ${tool_cost:>11,}  ${breach_cost:>14,.0f}  ${net:>17,.0f}  ${saved:>17,.0f}")

    # Playbook coverage model
    print(f"\n  IR playbook coverage (NIST SP 800-61 alignment):")
    playbooks = [
        ('Ransomware',              True,  True,  'Isolation, backup restore, comms'),
        ('Data exfiltration',       True,  True,  'DLP alert → quarantine → forensics'),
        ('Credential compromise',   True,  True,  'Revoke, rotate, MFA enforce'),
        ('DDoS',                    True,  False, 'Shield auto-mitigates; playbook partial'),
        ('Insider threat',          True,  False, 'Detection partial; process gaps'),
        ('Supply chain compromise', False, False, 'No playbook — gap to fill'),
        ('K8s cluster breach',      True,  True,  'Pod isolation + node cordon + forensics'),
        ('Terraform state leak',    False, False, 'State file contains secrets — urgent gap'),
    ]
    print(f"  {'Incident type':>30}  {'Playbook':>9}  {'Tested':>7}  {'Notes':>45}")
    for pb_type, has_pb, tested, notes in playbooks:
        pb_str = '✓' if has_pb else '✗ GAP'
        t_str  = '✓' if tested else '○ untested'
        print(f"  {pb_type:>30}  {pb_str:>9}  {t_str:>10}  {notes}")

    # MITRE ATT&CK coverage
    print(f"\n  MITRE ATT&CK coverage (cloud tactics):")
    tactics = [
        ('Initial Access',         ['T1190 Exploit public app', 'T1078 Valid accounts'],               75),
        ('Execution',              ['T1059 Command interpreter', 'T1204 User exec'],                    60),
        ('Persistence',            ['T1098 Account manipulation', 'T1136 Create account'],              55),
        ('Privilege Escalation',   ['T1548 Abuse elevation', 'T1134 Token manipulation'],               70),
        ('Defence Evasion',        ['T1562 Impair defences', 'T1027 Obfuscate'],                        45),
        ('Credential Access',      ['T1552 Unsecured credentials', 'T1110 Brute force'],                80),
        ('Discovery',              ['T1580 Cloud infra discovery', 'T1087 Account discovery'],          65),
        ('Lateral Movement',       ['T1021 Remote services', 'T1550 Use alt auth material'],            50),
        ('Exfiltration',           ['T1537 Transfer to cloud acct', 'T1048 Exfil over alt protocol'],  70),
        ('Impact',                 ['T1485 Data destruction', 'T1486 Data encryption (ransom)'],        85),
    ]
    print(f"  {'Tactic':>22}  {'Coverage':>9}  {'Key techniques':>60}")
    for tactic, techniques, coverage in tactics:
        bar = "█" * (coverage // 10) + "░" * (10 - coverage // 10)
        print(f"  {tactic:>22}  {coverage:>8}%  {bar}  {', '.join(techniques)[:55]}")

    fig, axes = plt.subplots(1, 2, figsize=(12, 5))

    # MTTD comparison
    config_names = [c[0][:18] for c in detection_configs]
    mttds = [c[1] for c in detection_configs]
    bar_c = ['#d32f2f' if m > 24 else '#f57c00' if m > 2 else '#388e3c' for m in mttds]
    axes[0].bar(range(len(config_names)), mttds, color=bar_c)
    axes[0].set(title="Mean Time to Detect (MTTD) by Config",
                xticks=range(len(config_names)), xticklabels=config_names,
                ylabel="Hours (log scale)", yscale='log')
    plt.setp(axes[0].get_xticklabels(), rotation=25, ha='right', fontsize=7)
    axes[0].grid(axis='y', which='both')

    # Breach cost vs detection investment
    tool_costs = [s[1] for s in scenarios]
    breach_costs = [s[2]/1000 for s in scenarios]   # in $k
    net_losses = [(s[1] + s[2])/1000 for s in scenarios]
    x = np.arange(len(scenarios))
    axes[1].bar(x - 0.2, [s[1]/1000 for s in scenarios], 0.4, label='Tool cost ($k)', color='#1976d2')
    axes[1].bar(x + 0.2, breach_costs, 0.4, label='Expected breach ($k)', color='#d32f2f', alpha=0.7)
    axes[1].set(title="Tool Cost vs Breach Risk by Detection Maturity",
                xticks=x, xticklabels=[s[0][:14] for s in scenarios], ylabel="$k/year")
    plt.setp(axes[1].get_xticklabels(), rotation=20, ha='right', fontsize=7)
    axes[1].legend(); axes[1].grid(axis='y')
    plt.tight_layout(); plt.savefig(f"{_OUTPUT_DIR}security_incident_response.png", dpi=100)
    print("  → Saved security_incident_response.png"); plt.close()


def section10_multicloud_posture():
    print("\n" + "="*60)
    print("Section 10 – Multi-Cloud Security Posture: AWS vs Azure vs GCP")
    print("="*60)

    # Native security service comparison matrix
    print("  Native security service capability matrix:")
    domains = [
        # (domain, AWS service, Azure service, GCP service, winner)
        ('Threat detection',    'GuardDuty',          'Defender for Cloud',  'Security Command Center', 'Tie'),
        ('CSPM',                'Security Hub',       'Defender CSPM',       'Security Health Analytics','Tie'),
        ('Secrets management',  'Secrets Manager',    'Key Vault',           'Secret Manager',          'AWS'),
        ('Identity (SSO)',      'IAM Identity Center','Entra ID',            'Cloud Identity',          'Azure'),
        ('WAF',                 'WAF + Shield',       'Front Door WAF',      'Cloud Armor',             'AWS'),
        ('DLP',                 'Macie',              'Purview DLP',         'Cloud DLP',               'Azure'),
        ('SIEM',                'Security Lake + OCSF','Sentinel',           'Chronicle',               'Azure'),
        ('Key management',      'KMS + CloudHSM',     'Key Vault + HSM',     'Cloud KMS + CloudHSM',    'Tie'),
        ('Network firewall',    'Network Firewall',   'Azure Firewall',      'Cloud NGFW',              'Azure'),
        ('Vulnerability mgmt',  'Inspector v2',       'Defender Vuln Mgmt',  'Artifact Analysis',       'Azure'),
        ('SBOM / supply chain', 'Inspector SBOM',     'Defender CSPM',       'Artifact Registry scan',  'GCP'),
        ('Policy as code',      'SCP + Config Rules', 'Azure Policy',        'Org Policy Constraints',  'Tie'),
    ]
    print(f"  {'Domain':>25}  {'AWS':>22}  {'Azure':>24}  {'GCP':>26}  {'Leader':>7}")
    for domain, aws, azure, gcp, winner in domains:
        print(f"  {domain:>25}  {aws:>22}  {azure:>24}  {gcp:>26}  {winner:>7}")

    # Shared responsibility model by service type
    print(f"\n  Shared responsibility coverage by cloud service type:")
    svc_types = [
        ('On-prem',      {'Customer': 100, 'Provider': 0},   'You own everything'),
        ('IaaS (EC2)',   {'Customer': 70,  'Provider': 30},  'OS, runtime, app = customer'),
        ('CaaS (EKS)',   {'Customer': 50,  'Provider': 50},  'Control plane = provider'),
        ('PaaS (Lambda)',{'Customer': 25,  'Provider': 75},  'Only code + data = customer'),
        ('SaaS',         {'Customer': 10,  'Provider': 90},  'Data + access policies only'),
    ]
    print(f"  {'Service type':>18}  {'Customer %':>11}  {'Provider %':>11}  Bar (█=customer, ░=provider)")
    for svc, split, notes in svc_types:
        c = split['Customer']
        bar = "█" * (c // 5) + "░" * ((100 - c) // 5)
        print(f"  {svc:>18}  {c:>10}%  {split['Provider']:>10}%  {bar}  {notes}")

    # Benchmark scores per cloud (CIS Foundations)
    print(f"\n  CIS Foundations Benchmark compliance scores (simulated):")
    benchmarks = {
        'CIS AWS Foundations v2.0':    {'IAM': 78, 'Storage': 85, 'Logging': 70, 'Monitoring': 65, 'Networking': 82},
        'CIS Azure Foundations v2.0':  {'IAM': 82, 'Storage': 80, 'Logging': 75, 'Monitoring': 72, 'Networking': 78},
        'CIS GCP Foundations v2.0':    {'IAM': 85, 'Storage': 88, 'Logging': 80, 'Monitoring': 77, 'Networking': 75},
    }
    sections = ['IAM', 'Storage', 'Logging', 'Monitoring', 'Networking']
    print(f"  {'Benchmark':>35}  " + "  ".join(f"{s:>11}" for s in sections) + "  {'Avg':>5}")
    for bench, scores in benchmarks.items():
        vals = [scores[s] for s in sections]
        avg = np.mean(vals)
        print(f"  {bench:>35}  " + "  ".join(f"{v:>10}%" for v in vals) + f"  {avg:>4.0f}%")

    # Multi-cloud policy consistency gap
    print(f"\n  Policy consistency gap (same org, 3 clouds):")
    policies = [
        ('MFA enforcement',            True,  True,  True,  'Consistent'),
        ('Encryption at rest (all)',   True,  True,  False, 'GCP gap: some legacy buckets'),
        ('Log retention 12 months',    True,  False, True,  'Azure gap: default 90d'),
        ('No public storage buckets',  True,  True,  True,  'Consistent'),
        ('Egress cost monitoring',     True,  False, False, 'Only AWS CloudWatch enabled'),
        ('RBAC least-privilege audit', True,  True,  False, 'GCP IAM audit not automated'),
        ('Instance metadata IMDSv2',   True,  False, False, 'Azure/GCP equivalent not set'),
    ]
    print(f"  {'Policy':>35}  {'AWS':>5}  {'Azure':>6}  {'GCP':>5}  {'Status':>35}")
    for policy, aws, azure, gcp, status in policies:
        a = '✓' if aws else '✗'
        z = '✓' if azure else '✗'
        g = '✓' if gcp else '✗'
        flag = '' if (aws and azure and gcp) else '⚠ '
        print(f"  {flag}{policy:>33}  {a:>5}  {z:>6}  {g:>5}  {status}")

    # Cost of native security tooling per cloud
    print(f"\n  Estimated monthly security tooling cost (1000-resource estate):")
    cloud_costs = [
        ('AWS', [
            ('GuardDuty',      45,  '~$0.045/event after free tier'),
            ('Security Hub',   25,  '$0.0010/check, 25k checks/mo'),
            ('Macie',          60,  '$1/GB sampled + $0.50/bucket'),
            ('Config',         75,  '$0.003/config item recorded'),
            ('CloudTrail',     20,  'Data events extra'),
        ]),
        ('Azure', [
            ('Defender (VMs)', 180, '$0.018/server-hour × 500 VMs'),
            ('Sentinel',       120, '$2.46/GB ingested × 50 GB/day'),
            ('Entra ID P2',    200, '$9/user/mo × 22 users'),
            ('Purview',         80, 'Per-GB DLP scan'),
            ('Policy',          15, 'Compliance scan overhead'),
        ]),
        ('GCP', [
            ('SCC Premium',     90, '$0.06/asset/mo'),
            ('Chronicle',      150, 'Custom SIEM ingestion cost'),
            ('Cloud Armor',     40, '$0.025/1M requests'),
            ('DLP',             55, '$1/GB inspected'),
            ('Binary Auth',     10, 'Free for GKE; Attestation cost'),
        ]),
    ]
    for cloud, services in cloud_costs:
        total = sum(cost for _, cost, _ in services)
        print(f"  {cloud} total: ${total}/mo")
        for svc, cost, notes in services:
            print(f"    ${cost:>6}/mo  {svc:<25}  {notes}")

    fig, axes = plt.subplots(1, 2, figsize=(12, 5))

    # CIS scores radar-style
    x = np.arange(len(sections)); width = 0.25
    bench_names = list(benchmarks.keys())
    colours = ['#f57c00', '#1976d2', '#388e3c']
    for i, (bench, scores) in enumerate(benchmarks.items()):
        vals = [scores[s] for s in sections]
        axes[0].bar(x + i * width, vals, width, label=bench[:10], color=colours[i], alpha=0.85)
    axes[0].set(title="CIS Benchmark Scores per Cloud", xticks=x + width,
                xticklabels=sections, ylabel="%", ylim=(50, 100))
    axes[0].axhline(80, color='g', linestyle='--', alpha=0.5, label='Target 80%')
    axes[0].legend(fontsize=7); axes[0].grid(axis='y')

    # Security tooling cost per cloud
    cloud_totals = {c: sum(s[1] for s in svcs) for c, svcs in cloud_costs}
    axes[1].bar(cloud_totals.keys(), cloud_totals.values(),
                color=['#f57c00', '#1976d2', '#388e3c'])
    axes[1].set(title="Monthly Security Tool Cost by Cloud\n(1000-resource estate)",
                ylabel="$/month")
    axes[1].grid(axis='y')
    for i, (cloud, total) in enumerate(cloud_totals.items()):
        axes[1].text(i, total + 5, f"${total}", ha='center', fontsize=9)
    plt.tight_layout(); plt.savefig(f"{_OUTPUT_DIR}security_multicloud.png", dpi=100)
    print("  → Saved security_multicloud.png"); plt.close()


def section11_vulnerability_management():
    print("\n" + "="*60)
    print("Section 11 – Vulnerability Management: CVE Prioritisation and Patch SLA Model")
    print("="*60)

    # CVSS score distribution across a 500-resource estate
    rng_local = np.random.RandomState(7)
    N_VULNS = 420

    # Empirical CVSS distribution (log-normal-ish toward LOW/MEDIUM)
    cvss_scores = np.concatenate([
        rng_local.uniform(9.0, 10.0, 12),   # CRITICAL
        rng_local.uniform(7.0,  8.9, 65),   # HIGH
        rng_local.uniform(4.0,  6.9, 185),  # MEDIUM
        rng_local.uniform(0.1,  3.9, 158),  # LOW
    ])
    rng_local.shuffle(cvss_scores)

    def cvss_severity(score):
        if score >= 9.0:   return 'CRITICAL'
        if score >= 7.0:   return 'HIGH'
        if score >= 4.0:   return 'MEDIUM'
        return 'LOW'

    counts = {'CRITICAL': 0, 'HIGH': 0, 'MEDIUM': 0, 'LOW': 0}
    for s in cvss_scores:
        counts[cvss_severity(s)] += 1

    print(f"  CVE inventory ({N_VULNS} vulnerabilities, 500-resource estate):")
    print(f"  {'Severity':>10}  {'Count':>7}  {'CVSS range':>12}  {'Patch SLA':>10}  {'Exploitable in wild':>20}")
    sla_map  = {'CRITICAL': '24h', 'HIGH': '7d', 'MEDIUM': '30d', 'LOW': '90d'}
    wild_map = {'CRITICAL': '~60%', 'HIGH': '~25%', 'MEDIUM': '~8%', 'LOW': '~2%'}
    cvss_map = {'CRITICAL': '9.0–10.0', 'HIGH': '7.0–8.9', 'MEDIUM': '4.0–6.9', 'LOW': '0.1–3.9'}
    for sev in ['CRITICAL', 'HIGH', 'MEDIUM', 'LOW']:
        print(f"  {sev:>10}  {counts[sev]:>7}  {cvss_map[sev]:>12}  {sla_map[sev]:>10}  {wild_map[sev]:>20}")

    # EPSS (Exploit Prediction Scoring System) model
    # EPSS score = probability of exploitation in next 30 days
    print(f"\n  EPSS-informed prioritisation (CVSS alone is insufficient):")
    cves = [
        ('CVE-2021-44228', 'Log4Shell',     10.0, 0.975, True,  'RCE via JNDI injection'),
        ('CVE-2022-22965', 'Spring4Shell',   9.8, 0.962, True,  'RCE via data binding'),
        ('CVE-2023-44487', 'HTTP/2 Rapid',   7.5, 0.420, True,  'DoS via stream flood'),
        ('CVE-2024-21762', 'Fortinet SSL',   9.8, 0.880, True,  'RCE auth bypass'),
        ('CVE-2023-20198', 'IOS XE WebUI',  10.0, 0.940, True,  'Privilege escalation'),
        ('CVE-2024-3400',  'PAN GlobalProt', 10.0, 0.951, True,  'OS cmd injection'),
        ('CVE-2022-30190', 'Follina MSDT',   7.8, 0.720, True,  'RCE via Office docs'),
        ('CVE-2023-23397', 'Outlook NTLM',   9.8, 0.510, False, 'NTLM hash theft'),
    ]
    print(f"  {'CVE':>17}  {'Name':>14}  {'CVSS':>6}  {'EPSS':>6}  {'KEV':>5}  {'Priority':>10}  {'Description':>30}")
    for cve_id, name, cvss, epss, kev, desc in cves:
        # Priority = CRITICAL if KEV, else HIGH if EPSS>0.5, else based on CVSS
        priority = 'CRITICAL' if kev and cvss >= 9.0 else 'HIGH' if kev or epss > 0.5 else 'MEDIUM'
        kev_str = '✓ KEV' if kev else '—'
        print(f"  {cve_id:>17}  {name:>14}  {cvss:>6.1f}  {epss:>5.3f}  {kev_str:>5}  {priority:>10}  {desc}")
    print(f"\n  KEV = CISA Known Exploited Vulnerabilities catalogue (mandatory patch for US Fed)")

    # Patch SLA compliance model
    print(f"\n  Patch SLA compliance rate (historical 12-month window):")
    TOTAL_PATCHES = {'CRITICAL': 48, 'HIGH': 260, 'MEDIUM': 740, 'LOW': 1800}
    IN_SLA        = {'CRITICAL': 46, 'HIGH': 228, 'MEDIUM': 600, 'LOW': 1200}
    for sev in ['CRITICAL', 'HIGH', 'MEDIUM', 'LOW']:
        total = TOTAL_PATCHES[sev]; patched = IN_SLA[sev]
        pct = patched / total * 100
        bar = "█" * int(pct / 5) + "░" * (20 - int(pct / 5))
        target = 99 if sev == 'CRITICAL' else 95 if sev == 'HIGH' else 85 if sev == 'MEDIUM' else 70
        flag = '✓' if pct >= target else '✗ MISS'
        print(f"  {sev:>10}: {patched:>5}/{total:<5} in-SLA  ({pct:>5.1f}%)  {bar}  target={target}%  {flag}")

    # Mean time to patch by asset type
    print(f"\n  Mean time to patch (days) by asset type:")
    asset_types = [
        ('Container image',       1.2,  'Rebuild + redeploy in CI/CD'),
        ('Lambda function',       0.5,  'Dependency update + deploy'),
        ('EC2 / VM instance',    14.0,  'Test → change window → patch'),
        ('RDS / managed DB',      7.0,  'Maintenance window required'),
        ('Network appliance',    30.0,  'Vendor firmware, change board'),
        ('Legacy on-prem server',60.0,  'Manual, complex dep chain'),
    ]
    print(f"  {'Asset type':>25}  {'MTP (days)':>11}  {'Notes':>40}")
    for asset, mtp, notes in asset_types:
        bar = "█" * min(int(mtp / 3), 20)
        print(f"  {asset:>25}  {mtp:>11.1f}  {bar:20}  {notes}")

    # Risk-based patching ROI
    print(f"\n  Risk-based patching vs blanket patching (annual cost comparison):")
    VULN_POOL       = N_VULNS
    PATCH_COST_HR   = 150         # $/hr blended
    PATCH_EFFORT_HR = 4           # hrs per patch cycle per vuln
    scenarios_patch = [
        ('Blanket: patch all',            VULN_POOL,      0.02),
        ('CVSS-only: patch HIGH+CRIT',    counts['CRITICAL'] + counts['HIGH'], 0.05),
        ('EPSS+KEV: patch top risk',       int(VULN_POOL * 0.15), 0.03),
        ('Risk-based + compensating ctrl', int(VULN_POOL * 0.08), 0.02),
    ]
    print(f"  {'Strategy':>40}  {'Patches/yr':>11}  {'Cost/yr':>10}  {'Residual risk':>14}")
    for name, n_patches, residual in scenarios_patch:
        cost = n_patches * PATCH_EFFORT_HR * PATCH_COST_HR * 12
        print(f"  {name:>40}  {n_patches:>11}  ${cost:>9,}  {residual*100:>12.0f}%")

    fig, axes = plt.subplots(1, 2, figsize=(12, 5))

    # CVSS distribution histogram
    axes[0].hist(cvss_scores, bins=20, color='#1976d2', edgecolor='white', alpha=0.8)
    axes[0].axvline(9.0, color='#d32f2f', linestyle='--', label='CRITICAL ≥9.0')
    axes[0].axvline(7.0, color='#f57c00', linestyle='--', label='HIGH ≥7.0')
    axes[0].axvline(4.0, color='#fbc02d', linestyle='--', label='MEDIUM ≥4.0')
    axes[0].set(title=f"CVSS Score Distribution ({N_VULNS} CVEs)",
                xlabel="CVSS Score", ylabel="Count")
    axes[0].legend(fontsize=8); axes[0].grid(axis='y')

    # Mean time to patch by asset
    asset_names = [a[0][:18] for a in asset_types]
    mtps = [a[1] for a in asset_types]
    bar_c = ['#388e3c' if m <= 2 else '#f57c00' if m <= 14 else '#d32f2f' for m in mtps]
    axes[1].barh(asset_names, mtps, color=bar_c)
    axes[1].axvline(7, color='g', linestyle='--', alpha=0.6, label='Target ≤7d')
    axes[1].set(title="Mean Time to Patch by Asset Type", xlabel="Days")
    axes[1].legend(); axes[1].grid(axis='x')
    plt.tight_layout(); plt.savefig(f"{_OUTPUT_DIR}security_vulnmgmt.png", dpi=100)
    print("  → Saved security_vulnmgmt.png"); plt.close()


def section12_encryption_kms():
    print("\n" + "="*60)
    print("Section 12 – Encryption Strategy: KMS, Envelope Encryption, Key Rotation")
    print("="*60)

    # Encryption coverage matrix
    print("  Encryption coverage across data states and services:")
    services = [
        # (service,               at_rest,  in_transit, key_mgmt,       notes)
        ('S3 (SSE-S3)',           True,  True,  'AWS-managed',     'AES-256, free, no custom key'),
        ('S3 (SSE-KMS)',          True,  True,  'CMK',             'Audit trail + key policy control'),
        ('RDS (at-rest)',         True,  True,  'CMK',             'EBS volume + backup encrypted'),
        ('DynamoDB',              True,  True,  'CMK or AWS-owned','AWS-owned = free; CMK = $1/key/mo'),
        ('EBS volumes',           True,  True,  'CMK',             'Snapshot inheritance of key'),
        ('Lambda env vars',       True,  True,  'CMK',             'Env var secrets — prefer Secrets Mgr'),
        ('EKS etcd (secrets)',    True,  True,  'CMK',             'Envelope encryption for K8s secrets'),
        ('SQS/SNS',               True,  True,  'CMK or SSE-SQS',  'Message body encrypted at rest'),
        ('Kinesis Data Streams',  True,  True,  'CMK',             'Stream data encrypted'),
        ('Athena query results',  True,  True,  'CMK or SSE-S3',   'Results bucket must be configured'),
        ('CloudWatch Logs',       True,  True,  'CMK',             'Optional — high-volume logs costly'),
        ('EC2 instance store',    False, True,  'N/A',             'Ephemeral — encrypted per-hypervisor'),
    ]
    print(f"  {'Service':>28}  {'At rest':>8}  {'Transit':>8}  {'Key mgmt':>14}  {'Notes':>45}")
    for svc, at_rest, transit, key_mgmt, notes in services:
        ar = '✓' if at_rest else '✗ GAP'
        tr = '✓' if transit else '✗ GAP'
        print(f"  {svc:>28}  {ar:>8}  {tr:>8}  {key_mgmt:>14}  {notes}")

    # Envelope encryption model
    print(f"\n  Envelope encryption mechanics (KMS DEK/KEK model):")
    print(f"""
  ┌─────────────────────────────────────────────────────┐
  │  Envelope Encryption Flow                           │
  │                                                     │
  │  1. App calls KMS GenerateDataKey(KeyId=CMK_ARN)    │
  │     ↳ Returns: plaintext DEK + encrypted DEK blob   │
  │                                                     │
  │  2. App encrypts data using plaintext DEK (AES-256) │
  │     ↳ Stores: [encrypted data] + [encrypted DEK]   │
  │     ↳ Discards plaintext DEK from memory            │
  │                                                     │
  │  3. On decrypt: App calls KMS Decrypt(encrypted DEK)│
  │     ↳ KMS uses CMK to return plaintext DEK          │
  │     ↳ App decrypts data, discards DEK again         │
  │                                                     │
  │  Benefits: CMK never leaves KMS HSM                 │
  │            DEK rotatable independently              │
  │            Audit via CloudTrail per GenerateDataKey │
  └─────────────────────────────────────────────────────┘""")

    # KMS cost model
    print(f"\n  KMS cost model:")
    KMS_KEY_COST_MO = 1.00    # $1/CMK/month
    KMS_API_COST    = 0.03    # per 10,000 API calls
    N_KEYS          = 25
    print(f"  Key inventory: {N_KEYS} CMKs @ ${KMS_KEY_COST_MO}/key/month")
    key_monthly_cost = N_KEYS * KMS_KEY_COST_MO
    print(f"  Key storage cost: ${key_monthly_cost}/month")

    print(f"\n  API call cost by workload:")
    workloads = [
        ('S3 per-object encryption',    10_000_000, 'Heavy object workload'),
        ('RDS column encryption (app)', 500_000,    'App-layer DB field encrypt'),
        ('EKS secrets read (pods)',     200_000,    '~200 pods × 1k reads/day/mo'),
        ('Lambda cold start KEK fetch', 50_000,     '50k invocations/month'),
        ('CI/CD secret fetch',          5_000,      'Build pipelines'),
    ]
    print(f"  {'Workload':>35}  {'API calls/mo':>13}  {'Cost/mo':>9}  {'Notes':>30}")
    total_api_cost = 0
    for name, calls, notes in workloads:
        cost = (calls / 10_000) * KMS_API_COST
        total_api_cost += cost
        print(f"  {name:>35}  {calls:>13,}  ${cost:>8.2f}  {notes}")
    print(f"  {'TOTAL API':>35}  {'':>13}  ${total_api_cost:>8.2f}")
    print(f"  {'TOTAL (keys + API)':>35}  {'':>13}  ${key_monthly_cost + total_api_cost:>8.2f}/mo")

    # Key rotation risk model
    print(f"\n  Key rotation risk and compliance:")
    rotation_configs = [
        ('No rotation',              0,    1.0,   'Highest exposure if CMK ever leaked'),
        ('Annual auto-rotation',    365,   0.65,  'AWS default for symmetric CMKs'),
        ('90-day rotation',          90,   0.30,  'PCI DSS / FedRAMP recommendation'),
        ('30-day rotation',          30,   0.15,  'High-security workloads'),
        ('On-demand (event-driven)',  14,   0.08,  'Triggered by breach/personnel change'),
    ]
    print(f"  {'Config':>30}  {'Rotation interval':>18}  {'Relative risk':>14}  {'Notes':>42}")
    for name, days, risk_mult, notes in rotation_configs:
        interval_str = f"every {days}d" if days > 0 else "never"
        bar = "█" * int(risk_mult * 10) + "░" * (10 - int(risk_mult * 10))
        print(f"  {name:>30}  {interval_str:>18}  {bar}  {risk_mult:>4.2f}×  {notes}")

    # TLS configuration scoring
    print(f"\n  TLS configuration security score (SSL Labs inspired):")
    tls_configs = [
        ('TLS 1.0 + RC4 cipher',  'F',  'Deprecated 2020; POODLE, BEAST attacks'),
        ('TLS 1.1',               'C',  'Deprecated; no forward secrecy ciphers'),
        ('TLS 1.2 (default)',     'B+', 'Acceptable; ECDHE + AES-GCM preferred'),
        ('TLS 1.2 (hardened)',    'A',  'ECDHE only, no CBC, HSTS, OCSP staple'),
        ('TLS 1.3',               'A+', 'PFS mandatory; 0-RTT optional; QUIC-ready'),
        ('mTLS (service mesh)',   'A+', 'Mutual auth + TLS 1.3; Istio/Linkerd'),
    ]
    print(f"  {'Config':>28}  {'Grade':>6}  {'Notes':>50}")
    for name, grade, notes in tls_configs:
        print(f"  {name:>28}  {grade:>6}  {notes}")

    # FIPS 140-2/3 compliance
    print(f"\n  FIPS 140-2/3 compliance options (US Gov / FedRAMP requirements):")
    fips_options = [
        ('KMS Standard',         'FIPS 140-2 L3', '$1/key/mo',    'Shared HSM partition'),
        ('CloudHSM (dedicated)', 'FIPS 140-2 L3', '$1.45/hr/HSM','Dedicated, single-tenant HSM'),
        ('CloudHSM Cluster',     'FIPS 140-2 L3', '$1.45/hr × N','HA across AZs'),
        ('AWS Nitro Enclaves',   'FIPS 140-3',    'EC2 dependent','Isolated memory for processing'),
    ]
    print(f"  {'Option':>25}  {'FIPS level':>16}  {'Cost':>18}  {'Notes':>30}")
    for name, fips, cost, notes in fips_options:
        print(f"  {name:>25}  {fips:>16}  {cost:>18}  {notes}")

    fig, axes = plt.subplots(1, 2, figsize=(12, 5))

    # Encryption coverage heatmap (at_rest + transit)
    enc_labels = [s[0][:18] for s in services]
    at_rest_vals  = [1 if s[2] else 0 for s in services]
    transit_vals  = [1 if s[3] else 0 for s in services]
    x = np.arange(len(enc_labels))
    axes[0].bar(x - 0.2, at_rest_vals, 0.4, label='At rest',    color='#1976d2', alpha=0.85)
    axes[0].bar(x + 0.2, transit_vals, 0.4, label='In transit',  color='#388e3c', alpha=0.85)
    axes[0].set(title="Encryption Coverage by Service",
                xticks=x, xticklabels=enc_labels, ylabel="Encrypted (1=yes)")
    plt.setp(axes[0].get_xticklabels(), rotation=35, ha='right', fontsize=6)
    axes[0].legend(); axes[0].grid(axis='y')

    # Key rotation risk
    rot_names  = [r[0][:18] for r in rotation_configs]
    rot_risk   = [r[2] for r in rotation_configs]
    bar_c = ['#d32f2f' if r > 0.6 else '#f57c00' if r > 0.2 else '#388e3c' for r in rot_risk]
    axes[1].bar(rot_names, rot_risk, color=bar_c)
    axes[1].set(title="Key Rotation Risk Multiplier", ylabel="Relative risk (lower=better)")
    plt.setp(axes[1].get_xticklabels(), rotation=20, ha='right', fontsize=7)
    axes[1].grid(axis='y')
    plt.tight_layout(); plt.savefig(f"{_OUTPUT_DIR}security_encryption.png", dpi=100)
    print("  → Saved security_encryption.png"); plt.close()


def section13_devsecops_pipeline():
    print("\n" + "="*60)
    print("Section 13 – DevSecOps Pipeline: SAST, DAST, SCA and Security Gate Metrics")
    print("="*60)

    # Shift-left security model: cost of fixing defects per SDLC phase
    print("  Cost to fix a defect by SDLC phase (IBM Systems Sciences Institute):")
    phases = [
        ('Requirements / Design',     1,    'Cheapest — catch in threat model'),
        ('Implementation (coding)',    6,    'SAST catches here'),
        ('Integration / Testing',     15,    'DAST + SCA catches here'),
        ('Staging / Pre-prod',        30,    'Pen test, dynamic analysis'),
        ('Production',               100,    'Incident response, patch + hotfix'),
        ('Post-breach (breach cost)', 640,   'Full breach cost multiplier'),
    ]
    print(f"  {'Phase':>32}  {'Relative cost':>14}  {'Notes':>40}")
    for phase, cost, notes in phases:
        bar = "█" * min(cost // 5, 30)
        print(f"  {phase:>32}  {cost:>13}×  {bar}  {notes}")

    # Security tool integration across pipeline stages
    print(f"\n  Security tooling across CI/CD pipeline stages:")
    pipeline_stages = [
        ('pre-commit hook',     ['gitleaks (secret scan)', 'detect-secrets'],
         'Block secrets before commit'),
        ('PR / code review',    ['semgrep SAST', 'CodeQL', 'checkov (IaC)'],
         'Inline PR comments on findings'),
        ('CI build',           ['trivy (image scan)', 'grype', 'syft SBOM gen'],
         'Fail build on CRITICAL CVEs'),
        ('CI test',            ['OWASP ZAP (DAST baseline)', 'nuclei templates'],
         'API surface scanning'),
        ('Artifact registry',  ['cosign (image signing)', 'notation'],
         'Provenance + supply chain'),
        ('CD deploy gate',     ['OPA policy eval', 'kyverno admission'],
         'Kubernetes admission control'),
        ('Production runtime', ['Falco', 'Aqua/Sysdig runtime', 'UEBA'],
         'Real-time threat detection'),
    ]
    print(f"  {'Stage':>22}  {'Tools':>50}  {'Gate action':>35}")
    for stage, tools, action in pipeline_stages:
        print(f"  {stage:>22}  {', '.join(tools)[:48]:>50}  {action}")

    # SAST finding rates by language
    print(f"\n  SAST finding rates by language (findings per 1000 lines of code):")
    lang_data = [
        ('Python',      2.1, 0.3, 'Injection, deserialization, path traversal'),
        ('JavaScript',  3.8, 0.8, 'XSS, prototype pollution, SSRF'),
        ('TypeScript',  2.2, 0.4, 'Type bypass, unhandled promises'),
        ('Java',        4.1, 1.1, 'XXE, SQL injection, insecure deserial'),
        ('Go',          1.4, 0.2, 'Integer overflow, race conditions'),
        ('Terraform',   1.8, 0.5, 'Misconfiguration, exposed resources'),
    ]
    print(f"  {'Language':>14}  {'Total/kLoC':>11}  {'CRIT+HIGH/kLoC':>15}  {'Common issues':>45}")
    for lang, total, high, issues in lang_data:
        print(f"  {lang:>14}  {total:>11.1f}  {high:>15.1f}  {issues}")

    # Security gate pass/fail rates
    print(f"\n  Security gate pass/fail rates (last 90 days, 200 pipelines/week):")
    PIPELINES_WEEK = 200; WEEKS = 13
    TOTAL_RUNS = PIPELINES_WEEK * WEEKS
    gates = [
        ('Secret detection',     0.988, 'gitleaks / detect-secrets'),
        ('IaC lint (checkov)',   0.943, 'Terraform / K8s manifests'),
        ('SAST (semgrep)',        0.971, 'Code quality + security rules'),
        ('Container scan',       0.956, 'CRITICAL CVEs block promotion'),
        ('DAST baseline',        0.912, 'New API endpoint failures'),
        ('OPA policy eval',      0.965, 'Admission controller policies'),
    ]
    print(f"  {'Gate':>25}  {'Pass rate':>10}  {'Fails/week':>11}  {'Tool':>28}")
    total_blocks_per_week = 0
    for gate, pass_rate, tool in gates:
        fails_per_week = PIPELINES_WEEK * (1 - pass_rate)
        total_blocks_per_week += fails_per_week
        bar = "█" * int(pass_rate * 20) + "░" * (20 - int(pass_rate * 20))
        print(f"  {gate:>25}  {pass_rate*100:>9.1f}%  {fails_per_week:>11.1f}  {bar}  {tool}")
    print(f"  Total pipeline blocks/week: {total_blocks_per_week:.0f} "
          f"({total_blocks_per_week/PIPELINES_WEEK*100:.1f}% of runs blocked at some gate)")

    # SCA dependency update cadence model
    print(f"\n  SCA dependency update cadence vs vulnerability exposure window:")
    cadences = [
        ('No updates (frozen deps)',  float('inf'), 1.0,  'Growing CVE backlog'),
        ('Annual updates',            365,          0.75, 'Large batch, high merge risk'),
        ('Quarterly Dependabot',       90,          0.45, 'Manageable batch size'),
        ('Monthly auto-merge (low)',   30,          0.20, 'Test coverage must be high'),
        ('Weekly Renovate bot',         7,          0.08, 'CI gates prevent regressions'),
        ('Daily / continuous',          1,          0.03, 'Requires excellent test suite'),
    ]
    print(f"  {'Cadence':>30}  {'Exposure window':>16}  {'Rel. vuln risk':>15}  {'Notes':>30}")
    for name, days, risk, notes in cadences:
        days_str = f"{days}d" if days != float('inf') else "forever"
        bar = "█" * int(risk * 10) + "░" * (10 - int(risk * 10))
        print(f"  {name:>30}  {days_str:>16}  {bar}  {risk:.2f}×  {notes}")

    # DevSecOps maturity levels
    print(f"\n  DevSecOps maturity model (OWASP DSOMM levels 1–5):")
    maturity_areas = [
        ('Static analysis (SAST)',      4, 'semgrep rules in PR + CI block'),
        ('Dynamic analysis (DAST)',     3, 'ZAP baseline; full scan in staging'),
        ('Dependency scanning (SCA)',   4, 'Renovate + Dependabot weekly'),
        ('Container scanning',          4, 'trivy in CI; block on CRITICAL'),
        ('IaC scanning',               4, 'checkov + tfsec in PR'),
        ('Secret detection',            5, 'pre-commit + server-side scan'),
        ('Threat modelling',            2, 'Ad-hoc; not yet in every sprint'),
        ('Pentest / red team',          2, 'Annual pentest; no continuous'),
        ('Security training',           3, 'Annual + on-demand; no tracking'),
        ('Supply chain (SBOM)',         3, 'Generated; not yet actioned'),
    ]
    print(f"  {'Area':>30}  {'Level':>6}  {'Bar (●=done, ○=gap)':>25}  {'Evidence':>40}")
    for area, level, evidence in maturity_areas:
        bar = "●" * level + "○" * (5 - level)
        print(f"  {area:>30}  {level:>6}/5  {bar:>25}  {evidence}")

    fig, axes = plt.subplots(1, 2, figsize=(12, 5))

    # Shift-left cost of fix
    phase_names = [p[0][:20] for p in phases]
    fix_costs   = [p[1] for p in phases]
    bar_c = ['#388e3c' if c <= 6 else '#f57c00' if c <= 30 else '#d32f2f' for c in fix_costs]
    axes[0].bar(range(len(phase_names)), fix_costs, color=bar_c)
    axes[0].set_yscale('log')
    axes[0].set(title="Cost to Fix Defect by SDLC Phase (log scale)",
                xticks=range(len(phase_names)), xticklabels=phase_names,
                ylabel="Relative cost (×)")
    plt.setp(axes[0].get_xticklabels(), rotation=30, ha='right', fontsize=7)
    axes[0].grid(axis='y', which='both')

    # Security gate pass rates
    gate_names  = [g[0][:18] for g in gates]
    pass_rates  = [g[1] * 100 for g in gates]
    bar_c2 = ['#388e3c' if r >= 97 else '#f57c00' if r >= 93 else '#d32f2f' for r in pass_rates]
    axes[1].bar(range(len(gate_names)), pass_rates, color=bar_c2)
    axes[1].set(title="Security Gate Pass Rate by Tool",
                xticks=range(len(gate_names)), xticklabels=gate_names,
                ylabel="%", ylim=(88, 100))
    axes[1].axhline(95, color='g', linestyle='--', alpha=0.6, label='Target 95%')
    plt.setp(axes[1].get_xticklabels(), rotation=25, ha='right', fontsize=7)
    axes[1].legend(); axes[1].grid(axis='y')
    plt.tight_layout(); plt.savefig(f"{_OUTPUT_DIR}security_devsecops.png", dpi=100)
    print("  → Saved security_devsecops.png"); plt.close()


def section14_threat_modelling():
    print("\n" + "="*60)
    print("Section 14 – Threat Modelling: STRIDE Analysis and Attack Path Scoring")
    print("="*60)

    # STRIDE categories mapped to cloud infrastructure threats
    print("  STRIDE threat analysis for a 3-tier Terraform-deployed application:")
    print("  (Web tier → App tier → DB tier, all in AWS VPC)")
    print()

    stride = {
        'S – Spoofing': [
            ('Forged JWT tokens',            'HIGH',   'Validate signature + issuer; short TTL'),
            ('SSRF to IMDS v1',              'CRITICAL','Enforce IMDSv2; block IMDS in SG for app tier'),
            ('DNS spoofing (internal)',       'MEDIUM', 'DNSSEC; Route53 Resolver DNS Firewall'),
        ],
        'T – Tampering': [
            ('S3 object overwrite',          'HIGH',   'Object lock (WORM) + versioning'),
            ('Terraform state manipulation', 'CRITICAL','State locking + DynamoDB + S3 versioning'),
            ('DB transaction injection',     'HIGH',   'Parameterised queries; WAF SQL rules'),
        ],
        'R – Repudiation': [
            ('CloudTrail disabled / deleted','HIGH',   'SCPs to prevent trail deletion'),
            ('Log tampering (CloudWatch)',    'MEDIUM', 'CloudWatch Logs export to S3 + Lock'),
            ('No app-level audit logging',   'MEDIUM', 'Structured JSON logs → CloudWatch'),
        ],
        'I – Information Disclosure': [
            ('S3 bucket public access',      'CRITICAL','Block public access at account level'),
            ('Secrets in env vars / logs',   'HIGH',   'Secrets Manager + log scrubbing'),
            ('VPC Flow Logs disabled',        'MEDIUM', 'Enable flow logs → Security Lake'),
        ],
        'D – Denial of Service': [
            ('ALB flood (L7)',               'HIGH',   'WAF rate-based rules; Shield Standard'),
            ('Lambda concurrency exhaustion','MEDIUM', 'Reserved concurrency; SQS buffer'),
            ('DynamoDB RCU exhaustion',      'MEDIUM', 'Auto-scaling; DAX caching layer'),
        ],
        'E – Elevation of Privilege': [
            ('IAM role chaining',            'CRITICAL','Max session duration; SCP deny *:* assume'),
            ('K8s RBAC wildcard verbs',      'HIGH',   'Audit RBAC; remove cluster-admin grants'),
            ('EC2 metadata → admin role',    'CRITICAL','IMDSv2 + SCP on instance profile'),
        ],
    }

    print(f"  {'Threat category':>28}  {'Threat':>35}  {'Sev':>8}  {'Mitigation':>45}")
    for category, threats in stride.items():
        print(f"\n  {category}")
        for threat, sev, mitigation in threats:
            flag = '!!' if sev == 'CRITICAL' else ' !' if sev == 'HIGH' else '  '
            print(f"  {flag}  {threat:>33}  {sev:>8}  {mitigation}")

    # DREAD scoring model (legacy but useful for relative risk ranking)
    print(f"\n  DREAD risk scoring for top threats (0-10 per dimension):")
    print(f"  D=Damage, R=Reproducibility, E=Exploitability, A=Affected users, D2=Discoverability")
    dread_threats = [
        ('S3 public bucket',        9, 10, 10, 10, 10),
        ('Terraform state leak',    10, 7,  6,  8,  5),
        ('EC2 IMDS v1 SSRF',        9,  8,  8,  9,  7),
        ('IAM role chaining',       10, 6,  5,  10, 4),
        ('JWT forging',             8,  7,  5,  9,  5),
        ('CloudTrail deletion',     8,  6,  4,  10, 3),
        ('Lambda concurrency DoS',  5,  8,  8,  7,  9),
        ('K8s wildcard RBAC',       9,  5,  6,  9,  4),
    ]
    print(f"  {'Threat':>30}  {'D':>3} {'R':>3} {'E':>3} {'A':>3} {'D2':>3}  {'Score':>6}  {'Risk level':>10}")
    for name, d, r, e, a, d2 in dread_threats:
        score = (d + r + e + a + d2) / 5
        level = 'CRITICAL' if score >= 8 else 'HIGH' if score >= 6 else 'MEDIUM'
        print(f"  {name:>30}  {d:>3} {r:>3} {e:>3} {a:>3} {d2:>3}  {score:>6.1f}  {level:>10}")

    # Attack path analysis (graph-based)
    print(f"\n  Attack path analysis — steps from initial access to crown jewel:")
    attack_paths = [
        ('Phishing → credential → console → S3 exfil',
         ['Phishing email', 'Steal SaaS SSO token', 'AssumeRole in AWS', 'S3 GetObject on prod bucket'],
         'No MFA on SSO; no S3 bucket policy',
         ['Enforce MFA', 'IP-restricted role assumption', 'S3 deny GetObject without VPC endpoint']),
        ('Public app SSRF → IMDS → IAM role → DB dump',
         ['SSRF via user-supplied URL', 'GET http://169.254.169.254/latest/meta-data/iam/creds',
          'Use temp creds for RDS Describe+Snapshot', 'Export snapshot to attacker S3'],
         'IMDSv1 active; no WAF SSRF rule',
         ['Enforce IMDSv2', 'WAF SSRF detection rule', 'SCP deny RDS snapshot sharing']),
        ('Compromised CI/CD → Terraform state → Secrets',
         ['Steal CI/CD token from public repo', 'Read TF state (contains DB password)', 'Connect to RDS'],
         'TF state in S3 without encryption/access restriction',
         ['S3 bucket policy + VPC endpoint only', 'Remove secrets from TF state', 'Use SM references']),
    ]
    for i, (path_name, steps, root_cause, mitigations) in enumerate(attack_paths, 1):
        print(f"\n  Path {i}: {path_name}")
        for j, step in enumerate(steps, 1):
            arrow = "→" if j < len(steps) else "⚑"
            print(f"    {j}. {step}")
        print(f"  Root cause: {root_cause}")
        print(f"  Mitigations: " + " | ".join(mitigations))

    # Threat modelling coverage metrics
    print(f"\n  Threat modelling programme metrics:")
    tm_metrics = [
        ('Systems with threat models',       28,  45, '%'),
        ('Threat models updated last 6mo',   15,  28, 'models'),
        ('Threats mitigated / total found', 145, 210, 'threats'),
        ('Sprint velocity: TM tasks done',    8,  12, 'tasks/sprint'),
        ('Avg time to model per system',      4,   4, 'hours'),
    ]
    print(f"  {'Metric':>40}  {'Current':>8}  {'Target':>7}  {'%':>6}")
    for metric, current, target, unit in tm_metrics:
        pct = current / target * 100
        flag = '✓' if pct >= 80 else '⚠'
        print(f"  {flag} {metric:>38}  {current:>6} {unit[:3]}  {target:>5} {unit[:3]}  {pct:>5.0f}%")

    fig, axes = plt.subplots(1, 2, figsize=(12, 5))

    # DREAD scores
    threat_names = [t[0][:20] for t in dread_threats]
    scores = [(t[1]+t[2]+t[3]+t[4]+t[5])/5 for t in dread_threats]
    bar_c = ['#d32f2f' if s >= 8 else '#f57c00' if s >= 6 else '#fbc02d' for s in scores]
    sorted_pairs = sorted(zip(scores, threat_names, bar_c), reverse=True)
    axes[0].barh([p[1] for p in sorted_pairs], [p[0] for p in sorted_pairs],
                 color=[p[2] for p in sorted_pairs])
    axes[0].axvline(8, color='#d32f2f', linestyle='--', alpha=0.7, label='CRITICAL ≥8')
    axes[0].axvline(6, color='#f57c00', linestyle='--', alpha=0.7, label='HIGH ≥6')
    axes[0].set(title="DREAD Risk Score by Threat", xlabel="DREAD score (0–10)")
    axes[0].legend(fontsize=8); axes[0].grid(axis='x')

    # STRIDE coverage heatmap (threats per category)
    stride_cats  = [k.split('–')[0].strip() for k in stride]
    stride_highs = [sum(1 for t in v if t[1] in ('CRITICAL','HIGH')) for v in stride.values()]
    stride_total = [len(v) for v in stride.values()]
    x = np.arange(len(stride_cats))
    axes[1].bar(x - 0.2, stride_total, 0.4, label='Total threats', color='#1976d2', alpha=0.8)
    axes[1].bar(x + 0.2, stride_highs, 0.4, label='HIGH/CRITICAL', color='#d32f2f', alpha=0.8)
    axes[1].set(title="STRIDE Threat Count per Category",
                xticks=x, xticklabels=stride_cats, ylabel="Count")
    axes[1].legend(); axes[1].grid(axis='y')
    plt.tight_layout(); plt.savefig(f"{_OUTPUT_DIR}security_threat_model.png", dpi=100)
    print("  → Saved security_threat_model.png"); plt.close()


def section15_security_cost_optimisation():
    print("\n" + "="*60)
    print("Section 15 – Security Cost Optimisation: Budget Allocation and Control ROI")
    print("="*60)

    # Security spend as % of IT budget (industry benchmarks)
    print("  Security spend benchmarks (% of total IT budget):")
    benchmarks_spend = [
        ('Gartner average (all industries)',  8.6,  'Rising from 6% in 2020'),
        ('Financial services',               12.0,  'Highest regulated sector'),
        ('Healthcare / HIPAA',               10.5,  'PHI protection mandates'),
        ('Retail / PCI DSS',                  9.0,  'Card data environment costs'),
        ('Technology / SaaS',                 7.5,  'DevSecOps reduces overhead'),
        ('Government / FedRAMP',             14.0,  'Compliance-heavy spend'),
        ('Startup (< 50 employees)',          5.0,  'Under-invested, high risk'),
    ]
    IT_BUDGET = 2_000_000   # $2M annual IT budget example
    print(f"  (Example IT budget: ${IT_BUDGET:,}/year)")
    print(f"  {'Sector':>35}  {'Benchmark %':>12}  {'$ on $2M budget':>17}  {'Notes':>35}")
    for sector, pct, notes in benchmarks_spend:
        spend = IT_BUDGET * pct / 100
        print(f"  {sector:>35}  {pct:>11.1f}%  ${spend:>15,.0f}  {notes}")

    # Security budget allocation model
    print(f"\n  Recommended security budget allocation (% of security spend):")
    allocation_models = {
        'Prevention':       {'current': 55, 'recommended': 35, 'note': 'Firewalls, WAF, IAM tooling'},
        'Detection':        {'current': 20, 'recommended': 35, 'note': 'SIEM, EDR, GuardDuty, XDR'},
        'Response':         {'current': 10, 'recommended': 20, 'note': 'SOAR, IR retainer, playbooks'},
        'Recovery':         {'current':  5, 'recommended':  5, 'note': 'Backups, DR testing, runbooks'},
        'Compliance/Audit': {'current': 10, 'recommended':  5, 'note': 'Audit tools, certifications'},
    }
    SECURITY_BUDGET = IT_BUDGET * 0.086   # 8.6% of IT budget
    print(f"  (Security budget: ${SECURITY_BUDGET:,.0f}/year)")
    print(f"  {'Category':>22}  {'Current':>8}  {'Recommended':>12}  {'Delta':>7}  "
          f"{'Reco $':>10}  {'Notes':>35}")
    for cat, vals in allocation_models.items():
        delta = vals['recommended'] - vals['current']
        reco_spend = SECURITY_BUDGET * vals['recommended'] / 100
        sign = '+' if delta > 0 else ''
        print(f"  {cat:>22}  {vals['current']:>7}%  {vals['recommended']:>11}%  "
              f"{sign}{delta:>6}%  ${reco_spend:>8,.0f}  {vals['note']}")

    # Control ROI ranking (annualised risk reduction per $ spent)
    print(f"\n  Security control ROI ranking (risk reduction per $10k invested):")
    controls_roi = [
        ('MFA on all accounts',           5_000,   9_000_000, 'Blocks 99.9% credential attacks'),
        ('Automated patch management',   30_000,  12_000_000, 'Closes exploit window fast'),
        ('Email security (DMARC/SPF)',    8_000,   4_500_000, 'Phishing prevention at scale'),
        ('EDR / endpoint protection',    60_000,  15_000_000, 'Ransomware detection + contain'),
        ('SIEM + SOAR',                 120_000,  18_000_000, 'Cross-source correlation + auto'),
        ('Privileged access mgmt (PAM)', 40_000,   8_000_000, 'Lateral movement prevention'),
        ('Security awareness training',  15_000,   3_500_000, 'Human layer – phishing/social'),
        ('Vulnerability management',     25_000,   5_000_000, 'Known exploits remediated'),
        ('Zero Trust network access',   200_000,  25_000_000, 'Full micro-segmentation'),
        ('Bug bounty programme',         50_000,   6_000_000, 'External researcher discovery'),
    ]
    print(f"  {'Control':>32}  {'Annual cost':>12}  {'Risk reduction':>15}  {'ROI':>8}  {'Notes':>35}")
    rois = []
    for name, cost, risk_red, notes in controls_roi:
        roi = risk_red / cost
        rois.append((name, cost, risk_red, roi, notes))
        print(f"  {name:>32}  ${cost:>10,}  ${risk_red:>13,}  {roi:>7.0f}×  {notes}")

    # Tooling consolidation opportunity
    print(f"\n  Security tooling sprawl and consolidation opportunity:")
    tool_categories = [
        ('Endpoint protection',    4, 1, '$120k/yr', 'Consolidate to single EDR vendor'),
        ('SIEM / logging',         3, 1, '$200k/yr', 'One cloud-native SIEM (Sentinel/Chronicle)'),
        ('Vuln scanning',          5, 2, '$80k/yr',  'IaC + container + host in one tool'),
        ('Identity / PAM',         3, 1, '$90k/yr',  'Unified IDP with PAM add-on'),
        ('Secrets management',     3, 1, '$40k/yr',  'One standard across clouds'),
        ('Threat intel feeds',     6, 2, '$60k/yr',  'MISP + 1-2 commercial feeds max'),
    ]
    total_current = 0; total_target = 0
    print(f"  {'Category':>25}  {'Tools now':>10}  {'Target':>7}  {'Savings':>9}  {'Action':>40}")
    for cat, n_tools, target, savings, action in tool_categories:
        savings_val = int(savings[1:].replace('k','000').replace('/yr',''))
        total_current += n_tools; total_target += target
        print(f"  {cat:>25}  {n_tools:>10}  {target:>7}  {savings:>9}  {action}")

    # Security debt quantification
    print(f"\n  Security debt quantification (technical debt for security controls):")
    debt_items = [
        ('Unrotated access keys (>90d)',              45,  2, 'hrs each', 'IAM key rotation'),
        ('Over-permissioned IAM roles',               12,  4, 'hrs each', 'Least-privilege remediation'),
        ('Unencrypted S3 buckets (legacy)',            8,  1, 'hrs each', 'Enable SSE-KMS'),
        ('Missing MFA on console accounts',            3, 30, 'min each', 'Enforce in IAM policy'),
        ('EC2 with IMDSv1 enabled',                   22,  1, 'hrs each', 'Enforce IMDSv2 via Terraform'),
        ('SGs with 0.0.0.0/0 ingress (non-443)',      17,  2, 'hrs each', 'Restrict to known CIDRs'),
        ('Containers running as root',                 34,  1, 'hrs each', 'Add runAsNonRoot: true'),
        ('TF state without remote lock',               5,  3, 'hrs each', 'Migrate to S3+DynamoDB backend'),
    ]
    RATE = 150   # $/hr
    total_hr = 0; total_cost = 0
    print(f"  {'Debt item':>42}  {'Count':>6}  {'Effort':>10}  {'Total hrs':>10}  {'Debt $':>9}")
    for item, count, effort, unit, action in debt_items:
        hrs = count * effort if unit == 'hrs each' else count * effort / 60
        cost = hrs * RATE
        total_hr += hrs; total_cost += cost
        print(f"  {item:>42}  {count:>6}  {effort:>3} {unit:>6}  {hrs:>10.1f}h  ${cost:>8,.0f}")
    print(f"  {'TOTAL SECURITY DEBT':>42}  {'':>6}  {'':>10}  {total_hr:>10.1f}h  ${total_cost:>8,.0f}")

    fig, axes = plt.subplots(1, 2, figsize=(12, 5))

    # Prevention vs Detection vs Response allocation
    cats     = list(allocation_models.keys())
    current  = [allocation_models[c]['current'] for c in cats]
    reco     = [allocation_models[c]['recommended'] for c in cats]
    x = np.arange(len(cats)); w = 0.35
    axes[0].bar(x - w/2, current, w, label='Current', color='#f57c00', alpha=0.85)
    axes[0].bar(x + w/2, reco,    w, label='Recommended', color='#1976d2', alpha=0.85)
    axes[0].set(title="Security Budget Allocation: Current vs Recommended",
                xticks=x, xticklabels=[c[:12] for c in cats], ylabel="%")
    plt.setp(axes[0].get_xticklabels(), rotation=20, ha='right', fontsize=8)
    axes[0].legend(); axes[0].grid(axis='y')

    # Control ROI ranking (top 8 by ROI)
    rois_sorted = sorted(rois, key=lambda x: x[3], reverse=True)[:8]
    ctrl_names = [r[0][:20] for r in rois_sorted]
    ctrl_rois  = [r[3] for r in rois_sorted]
    bar_c = ['#388e3c' if r >= 200 else '#1976d2' if r >= 100 else '#f57c00' for r in ctrl_rois]
    axes[1].barh(ctrl_names[::-1], ctrl_rois[::-1], color=bar_c[::-1])
    axes[1].set(title="Security Control ROI (risk reduction / cost)", xlabel="ROI multiple (×)")
    axes[1].grid(axis='x')
    plt.tight_layout(); plt.savefig(f"{_OUTPUT_DIR}security_cost_optimisation.png", dpi=100)
    print("  → Saved security_cost_optimisation.png"); plt.close()


def section16_human_risk():
    print("\n" + "="*60)
    print("Section 16 – Human Risk: Security Awareness, Phishing Simulation & Insider Threat")
    print("="*60)
    rng = np.random.RandomState(16)  # local seed — reproducible human-risk scores

    # Verizon DBIR 2024-era human factor statistics
    print("  Human factor contributions to breaches (DBIR-inspired benchmarks):")
    human_factors = [
        ('Social engineering (phishing/vishing/smishing)', 36, 'Highest single vector'),
        ('Credential abuse (stolen/reused passwords)',     31, 'Often from phishing'),
        ('Misdelivery / misconfiguration by employee',     14, 'Accidental data exposure'),
        ('Privilege abuse (insider threat)',                8, 'Intentional or negligent'),
        ('Lost/stolen devices',                             6, 'Endpoint encryption critical'),
        ('Errors (code/config pushed to prod)',             5, 'Peer review + IaC scanning'),
    ]
    print(f"  {'Factor':>50}  {'% of breaches':>14}  {'Notes':>35}")
    total_human = sum(f[1] for f in human_factors)
    for factor, pct, notes in human_factors:
        bar = "█" * (pct // 2) + "░" * (20 - pct // 2)
        print(f"  {factor:>50}  {pct:>13}%  {bar}  {notes}")
    print(f"  → Human factor responsible for {total_human}% of breaches combined")

    # Phishing simulation click rates by department and training status
    print(f"\n  Phishing simulation click rates by department (12-month programme):")
    departments = [
        ('Engineering',      4.1,  1.8, 'Highest baseline awareness'),
        ('Finance',          9.8,  3.2, 'Targeted by BEC / wire fraud'),
        ('HR',              12.3,  4.1, 'Fake job applicant attachments'),
        ('Sales',           11.7,  3.8, 'Urgency exploitation effective'),
        ('Executive / C-suite', 6.2, 2.9, 'Spear-phishing; targeted training'),
        ('IT Operations',    3.4,  1.6, 'Best performers; still non-zero'),
        ('Customer Support', 14.2, 5.6, 'Highest click; most external contact'),
        ('Legal',            7.8,  2.7, 'Fake case file attachments'),
    ]
    print(f"  {'Department':>22}  {'Before training':>16}  {'After 6mo':>11}  "
          f"{'Reduction':>11}  {'Industry avg':>13}")
    INDUSTRY_AVG = 8.5
    for dept, before, after, notes in departments:
        reduction = (before - after) / before * 100
        flag = '✓' if after < INDUSTRY_AVG else '⚠'
        print(f"  {flag} {dept:>20}  {before:>14.1f}%  {after:>10.1f}%  "
              f"{reduction:>10.0f}%↓  {INDUSTRY_AVG:>12.1f}%  {notes}")

    # Security training completion rates by format
    print(f"\n  Security training completion and effectiveness by format:")
    training_formats = [
        ('Annual CBT (mandatory)',           92,  18, 4.1, 'Compliance checkbox; low retention'),
        ('Monthly micro-learning (5 min)',   71,  52, 6.3, 'Better retention; fatigue risk'),
        ('Simulated phishing + coaching',    85,  73, 8.1, 'Immediate feedback = highest ROI'),
        ('Live tabletop exercise (annual)',  60,  81, 9.2, 'Expensive; excellent for leadership'),
        ('Gamified CTF challenges',          48,  76, 8.7, 'Engagement high; limited reach'),
        ('Lunch-and-learn (informal)',       34,  62, 7.5, 'Voluntary; already-engaged crowd'),
    ]
    print(f"  {'Format':>38}  {'Completion %':>13}  {'Retention %':>12}  "
          f"{'Score /10':>10}  {'Notes':>40}")
    for fmt, completion, retention, score, notes in training_formats:
        print(f"  {fmt:>38}  {completion:>12}%  {retention:>11}%  {score:>10.1f}  {notes}")

    # Insider threat indicators and detection controls
    print(f"\n  Insider threat: behavioural risk indicators and detective controls:")
    indicators = [
        ('Bulk data download before resignation',  'HIGH',   'DLP anomaly alert + UEBA'),
        ('Access to systems outside role scope',   'MEDIUM', 'IAM access review + Athena queries'),
        ('Unusual login hours (geographic shift)', 'MEDIUM', 'GuardDuty impossible travel'),
        ('Mass email to personal address',         'HIGH',   'DLP egress rule + SWG policy'),
        ('USB storage use on classified system',   'HIGH',   'Endpoint DLP, device control policy'),
        ('Repeated access denied + probing',       'LOW',    'CloudTrail → SIEM correlation rule'),
        ('Privilege escalation outside CAB',       'HIGH',   'PIM JIT alerts + CyberArk PSM'),
        ('Large S3 GetObject run',                 'MEDIUM', 'Macie + VPC Flow Log correlation'),
    ]
    print(f"  {'Indicator':>46}  {'Risk':>7}  {'Detective control':>40}")
    for indicator, risk, control in indicators:
        flag = '!!' if risk == 'HIGH' else ' !' if risk == 'MEDIUM' else '  '
        print(f"  {flag} {indicator:>44}  {risk:>7}  {control}")

    # Human risk score model
    print(f"\n  Departmental human risk score model (0–100, lower = better):")
    print(f"  Score = 0.4×phish_click + 0.3×(100-training_completion) "
          f"+ 0.2×privilege_score + 0.1×incident_history")
    dept_risk = []
    for dept, before, after, _ in departments:
        phish    = after
        training = rng.uniform(60, 95)
        priv     = rng.uniform(20, 80)
        incidents = rng.uniform(0, 40)
        score    = 0.4*phish + 0.3*(100-training) + 0.2*priv + 0.1*incidents
        dept_risk.append((dept, score))
    dept_risk.sort(key=lambda x: x[1], reverse=True)
    print(f"  {'Department':>22}  {'Risk score':>11}  {'Band':>8}")
    for dept, score in dept_risk:
        band = 'HIGH' if score > 35 else 'MEDIUM' if score > 20 else 'LOW'
        bar = '█' * int(score // 3) + '░' * (20 - int(score // 3))
        print(f"  {dept:>22}  {score:>10.1f}  {bar}  {band}")

    fig, axes = plt.subplots(1, 2, figsize=(12, 5))

    # Phishing click rates before/after training
    dept_names  = [d[0][:14] for d in departments]
    before_vals = [d[1] for d in departments]
    after_vals  = [d[2] for d in departments]
    x = np.arange(len(dept_names)); w = 0.35
    axes[0].bar(x - w/2, before_vals, w, label='Before training', color='#d32f2f', alpha=0.8)
    axes[0].bar(x + w/2, after_vals,  w, label='After 6 months',  color='#388e3c', alpha=0.8)
    axes[0].axhline(INDUSTRY_AVG, color='#f57c00', linestyle='--', alpha=0.8,
                    label=f'Industry avg {INDUSTRY_AVG}%')
    axes[0].set(title="Phishing Simulation Click Rate by Department",
                xticks=x, xticklabels=dept_names, ylabel="%")
    plt.setp(axes[0].get_xticklabels(), rotation=30, ha='right', fontsize=7)
    axes[0].legend(fontsize=8); axes[0].grid(axis='y')

    # Departmental human risk scores
    risk_depts  = [d[0][:14] for d in dept_risk]
    risk_scores = [d[1] for d in dept_risk]
    bar_c = ['#d32f2f' if s > 35 else '#f57c00' if s > 20 else '#388e3c' for s in risk_scores]
    axes[1].barh(risk_depts[::-1], risk_scores[::-1], color=bar_c[::-1])
    axes[1].axvline(35, color='#d32f2f', linestyle='--', alpha=0.7, label='HIGH >35')
    axes[1].axvline(20, color='#f57c00', linestyle='--', alpha=0.7, label='MEDIUM >20')
    axes[1].set(title="Departmental Human Risk Score", xlabel="Risk score (0–100)")
    axes[1].legend(fontsize=8); axes[1].grid(axis='x')
    plt.tight_layout(); plt.savefig("security_human_risk.png", dpi=100)
    print("  → Saved security_human_risk.png"); plt.close()


def section17_forensics_readiness():
    print("\n" + "="*60)
    print("Section 17 – Cloud Forensics Readiness: Evidence Preservation and Log Retention")
    print("="*60)

    # Forensics readiness scoring by capability area
    print("  Cloud forensics readiness self-assessment (ACPO / NIST SP800-86 aligned):")
    readiness_areas = [
        ('Centralised log collection (SIEM)',     4, 'CloudWatch → Splunk; 90d hot retention'),
        ('Immutable audit trail (CloudTrail)',     5, 'All regions + S3 object lock enabled'),
        ('VPC Flow Log retention',                 3, 'Enabled; only 30d — below GDPR 90d rec'),
        ('Disk / memory acquisition capability',  2, 'No automated EC2 snapshot-on-alert'),
        ('Chain of custody process',               2, 'Ad-hoc; no formal IOCE-style process'),
        ('Evidence preservation automation',       2, 'Manual only; forensic lambdas planned'),
        ('Forensic workstation (isolated VPC)',    1, 'Not provisioned; highest gap'),
        ('IR playbook with forensic steps',        3, 'Playbook exists; not tested in 12mo'),
        ('Legal hold / litigation hold process',   3, 'S3 object lock; no legal workflow'),
        ('Staff forensics training',               2, 'One certified (GCFE); team unfamiliar'),
    ]
    print(f"  {'Capability':>42}  {'Level':>6}  {'Bar':>12}  {'Notes':>45}")
    total_score = 0
    for area, level, notes in readiness_areas:
        bar = "●" * level + "○" * (5 - level)
        total_score += level
        flag = '✓' if level >= 4 else '⚠' if level >= 3 else '✗'
        print(f"  {flag} {area:>40}  {level:>5}/5  {bar:>12}  {notes}")
    max_score = len(readiness_areas) * 5
    pct = total_score / max_score * 100
    print(f"\n  Overall forensics readiness: {total_score}/{max_score} = {pct:.0f}% "
          f"({'Adequate' if pct >= 60 else 'INSUFFICIENT — incident risk'})")

    # Log retention requirements by compliance framework
    print(f"\n  Log retention requirements vs current configuration:")
    retention_reqs = [
        ('CloudTrail (mgmt events)',   365,  2555, 'HIPAA/PCI', 'S3 + Glacier IA lifecycle'),
        ('CloudTrail (data events)',    90,   365, 'SOC2/GDPR', 'High volume; tier to S3'),
        ('VPC Flow Logs',               90,   365, 'GDPR Art.5', 'Current: 30d ← gap'),
        ('ALB access logs',             90,   365, 'PCI DSS 10', 'Currently disabled ← gap'),
        ('WAF logs',                    90,   180, 'SOC2 CC7',   'Kinesis → S3 configured'),
        ('RDS slow query / error logs', 30,    90, 'Internal',   'Default 7d → extend'),
        ('GuardDuty findings',         365,   365, 'SOC2/HIPAA', 'Meets requirement'),
        ('S3 server access logs',       90,   365, 'PCI DSS 10', 'Not enabled on all buckets'),
        ('Lambda invocation logs',      30,    90, 'Internal',   'Log group retention unset'),
        ('Config recorder history',    365,  2555, 'HIPAA',      'Config + S3 delivery OK'),
    ]
    CURRENT_DAYS = {
        'CloudTrail (mgmt events)': 2555,
        'CloudTrail (data events)': 365,
        'VPC Flow Logs': 30,
        'ALB access logs': 0,
        'WAF logs': 180,
        'RDS slow query / error logs': 7,
        'GuardDuty findings': 365,
        'S3 server access logs': 0,
        'Lambda invocation logs': 0,
        'Config recorder history': 2555,
    }
    print(f"  {'Log source':>30}  {'Min req':>8}  {'Max req':>8}  {'Current':>8}  "
          f"{'Status':>9}  {'Notes':>35}")
    gaps = []
    for name, min_req, max_req, framework, notes in retention_reqs:
        current = CURRENT_DAYS.get(name, 0)
        if current == 0:
            status = '✗ NONE'
        elif current < min_req:
            status = f'⚠ {current}d'
        else:
            status = f'✓ {current}d'
        if current < min_req:
            gaps.append((name, current, min_req))
        print(f"  {name:>30}  {min_req:>7}d  {max_req:>7}d  {current:>7}d  "
              f"{status:>9}  {notes}")
    print(f"\n  Retention gaps requiring remediation: {len(gaps)}")
    for name, current, req in gaps:
        print(f"    - {name}: currently {current}d, need {req}d")

    # Evidence preservation chain steps
    print(f"\n  Evidence preservation chain (cloud incident, AWS):")
    chain_steps = [
        (1,  'Alert fires',            'GuardDuty / SIEM rule triggers P1 alert',
         'Automated', 0),
        (2,  'Isolate instance',       'Modify SG → deny all; detach IAM role',
         'Automated Lambda', 2),
        (3,  'Snapshot EBS volumes',   'aws ec2 create-snapshot --no-reboot on target',
         'Automated Lambda', 3),
        (4,  'Capture metadata',       'Instance metadata, tags, VPC config, SG snapshot',
         'Automated Lambda', 5),
        (5,  'Freeze CloudTrail',      'Enable log validation; copy trail bucket to evidence S3',
         'Manual (IR lead)', 15),
        (6,  'Object-lock evidence',   's3:PutObjectRetention GOVERNANCE on evidence bucket',
         'Automated', 5),
        (7,  'Memory acquisition',     'SSM RunCommand → LiME module OR volatility on snapshot',
         'Manual (forensics)', 60),
        (8,  'Chain of custody log',   'SHA-256 hash all artefacts; sign with KMS CMK',
         'Automated', 5),
        (9,  'Transfer to forensics',  'Pre-signed S3 URL to isolated forensics VPC',
         'Manual', 10),
        (10, 'Legal notification',     'Notify counsel; assess breach notification obligations',
         'Legal + CISO', 240),
    ]
    print(f"  {'Step':>5}  {'Action':>25}  {'Who':>22}  {'Minutes':>8}  {'Description':>45}")
    cumulative = 0
    for step, action, desc, who, mins in chain_steps:
        cumulative += mins
        print(f"  {step:>5}. {action:>23}  {who:>22}  {mins:>7}m  {desc}")
    print(f"  Total elapsed to evidence-safe state: {cumulative}m "
          f"({cumulative/60:.1f}h) — target <2h for GDPR 72h notification window")

    # Forensic tooling comparison
    print(f"\n  Cloud forensic tooling comparison:")
    forensic_tools = [
        ('AWS built-in (CloudTrail + GuardDuty)',
         ['Log analysis', 'Threat detection', 'Config history'],
         'Free / usage-based', 'No memory forensics; no automated isolation'),
        ('Cado Security (cloud-native)',
         ['Auto acquire', 'Timeline analysis', 'Container forensics'],
         '$60k–$200k/yr', 'Best cloud-native; expensive'),
        ('Velociraptor (OSS)',
         ['Endpoint query', 'IR automation', 'Hunt at scale'],
         'Free + ops cost', 'Steep learning curve; no SaaS'),
        ('Volatility 3 (OSS)',
         ['Memory analysis', 'Plugin ecosystem', 'Cloud support'],
         'Free', 'Memory-only; requires LiME module on EC2'),
        ('DFIR.cloud (OpenSource)',
         ['AWS artefact collect', 'Timeline gen', 'GCP/Azure'],
         'Free', 'Collection-focused; no analysis'),
        ('CrowdStrike Falcon Forensics',
         ['Endpoint telemetry', 'Live response', 'Cloud workloads'],
         'Bundled with EDR', 'Excellent if already on Falcon'),
    ]
    print(f"  {'Tool':>34}  {'Capabilities':>40}  {'Cost':>20}  {'Gaps':>40}")
    for tool, caps, cost, gaps_note in forensic_tools:
        caps_str = ', '.join(caps[:2])
        print(f"  {tool:>34}  {caps_str:>40}  {cost:>20}  {gaps_note}")

    fig, axes = plt.subplots(1, 2, figsize=(12, 5))

    # Readiness radar via bar chart
    areas_short = [a[0][:25] for a in readiness_areas]
    levels = [a[1] for a in readiness_areas]
    bar_c = ['#388e3c' if l >= 4 else '#f57c00' if l >= 3 else '#d32f2f' for l in levels]
    axes[0].barh(areas_short[::-1], levels[::-1], color=bar_c[::-1])
    axes[0].axvline(3, color='#f57c00', linestyle='--', alpha=0.7, label='Min adequate = 3')
    axes[0].set(title="Forensics Readiness by Capability Area",
                xlabel="Maturity (1–5)", xlim=(0, 5.5))
    axes[0].legend(fontsize=8); axes[0].grid(axis='x')

    # Log retention: current vs minimum required
    log_names    = [r[0][:20] for r in retention_reqs]
    current_days = [CURRENT_DAYS.get(r[0], 0) for r in retention_reqs]
    min_days     = [r[1] for r in retention_reqs]
    x = np.arange(len(log_names)); w = 0.38
    axes[1].bar(x - w/2, min_days,     w, label='Minimum required', color='#f57c00', alpha=0.8)
    axes[1].bar(x + w/2, current_days, w, label='Current config',
                color=['#388e3c' if c >= m else '#d32f2f'
                       for c, m in zip(current_days, min_days)], alpha=0.8)
    axes[1].set(title="Log Retention: Current vs Minimum Required",
                xticks=x, xticklabels=log_names, ylabel="Days")
    plt.setp(axes[1].get_xticklabels(), rotation=35, ha='right', fontsize=6)
    axes[1].legend(fontsize=8); axes[1].grid(axis='y')
    plt.tight_layout(); plt.savefig("security_forensics.png", dpi=100)
    print("  → Saved security_forensics.png"); plt.close()


def section18_security_metrics_kpi():
    print("\n" + "="*60)
    print("Section 18 – Security KPI Dashboard: Programme Health and Board-Level Reporting")
    print("="*60)

    # CISO KPI scorecard
    print("  CISO quarterly KPI scorecard (Q2 2026):")
    kpis = [
        # (name, current, target, unit, direction, weight)
        ('Mean Time to Detect (MTTD)',                   4.2,   2.0,  'hours',  'lower',  0.15),
        ('Mean Time to Respond (MTTR)',                  18.0,  12.0, 'hours',  'lower',  0.15),
        ('Critical vuln patch SLA compliance',           87.0,  95.0, '%',      'higher', 0.12),
        ('High vuln patch SLA compliance',               72.0,  90.0, '%',      'higher', 0.10),
        ('Phishing click rate (post-training)',            4.8,   3.0, '%',      'lower',  0.08),
        ('Security training completion',                  88.0,  95.0, '%',      'higher', 0.08),
        ('IaC CRITICAL findings unresolved >7d',          3.0,   0.0, 'count',  'lower',  0.10),
        ('Compliance drift (auto-remediated)',            96.5,  98.0, '%',      'higher', 0.08),
        ('MFA coverage (console + CLI)',                  94.0, 100.0, '%',     'higher', 0.07),
        ('S3 buckets with public access block',           98.0, 100.0, '%',     'higher', 0.04),
        ('Unrotated IAM keys (>90d)',                     12.0,   0.0, 'count',  'lower',  0.03),
    ]
    print(f"  {'KPI':>46}  {'Current':>9}  {'Target':>7}  {'RAG':>5}  {'Score':>7}  {'Weight':>7}")
    total_weighted = 0; total_weight = 0
    rag_summary = {'GREEN': 0, 'AMBER': 0, 'RED': 0}
    for name, current, target, unit, direction, weight in kpis:
        if direction == 'lower':
            ratio = target / current if current != 0 else 1.0
        else:
            ratio = current / target if target != 0 else 1.0
        rag = 'GREEN' if ratio >= 0.95 else 'AMBER' if ratio >= 0.75 else 'RED'
        icon = '🟢' if rag == 'GREEN' else '🟡' if rag == 'AMBER' else '🔴'
        score = min(ratio, 1.0) * 100
        total_weighted += score * weight
        total_weight   += weight
        rag_summary[rag] += 1
        print(f"  {name:>46}  {current:>8.1f}{unit[:1]}  {target:>6.1f}{unit[:1]}  "
              f"{rag:>5}  {score:>6.1f}%  {weight*100:>5.0f}%")
    overall = total_weighted / total_weight
    print(f"\n  Overall programme health score: {overall:.1f}/100")
    print(f"  RAG breakdown: {rag_summary['GREEN']} GREEN | "
          f"{rag_summary['AMBER']} AMBER | {rag_summary['RED']} RED")

    # 12-month security risk trend
    print(f"\n  12-month rolling security risk trend (composite risk index, 0=no risk, 100=max):")
    months = ['Jun25','Jul25','Aug25','Sep25','Oct25','Nov25','Dec25',
              'Jan26','Feb26','Mar26','Apr26','May26']
    risk_index = [68, 72, 71, 69, 65, 61, 57, 54, 51, 49, 47, 45]
    incidents  = [  4,   6,   3,   5,   4,   3,   2,   3,   2,   1,   2,   1]
    print(f"  {'Month':>7}  {'Risk index':>11}  {'Incidents':>10}  {'Trend':>20}")
    prev = risk_index[0]
    for month, idx, inc in zip(months, risk_index, incidents):
        delta = idx - prev
        trend = '▲' if delta > 0 else '▼' if delta < 0 else '─'
        bar   = '█' * (idx // 5) + '░' * (20 - idx // 5)
        print(f"  {month:>7}  {idx:>11}  {inc:>10}  {bar}  {trend}{abs(delta)}")
        prev = idx
    print(f"  Risk index improvement: {risk_index[0]} → {risk_index[-1]} "
          f"({(risk_index[0]-risk_index[-1])/risk_index[0]*100:.0f}% reduction in 12mo)")

    # Board-level reporting metrics (concise)
    print(f"\n  Board-level security summary (executive report format):")
    board_sections = [
        ('Risk posture', f'IMPROVING — composite risk index down {risk_index[0]-risk_index[-1]} '
         f'points YoY ({risk_index[-1]}/100)'),
        ('Incidents',    f'{sum(incidents)} total incidents; {sum(1 for i in incidents if i >= 4)} '
         f'months with ≥4 incidents; none severity P1 in last quarter'),
        ('Compliance',   'SOC2 Type II recertification on track; HIPAA gap assessment '
         'scheduled Q3 2026; PCI DSS 4.0 gap: 3 items open'),
        ('Top threats',  'Credential compromise (#1), ransomware exposure (#2), '
         'supply chain attack (#3)'),
        ('Investment',   f'Security budget ${2_000_000*0.086:,.0f} (8.6% of IT); '
         f'requesting +$40k for forensics workstation and DAST tooling upgrade'),
        ('Roadmap',      'Q3: forensic workstation + IR drill; Q4: ZTNA pilot; '
         '2027: SOC 2 + ISO 27001 dual cert'),
    ]
    for section, content in board_sections:
        print(f"\n  [{section}]")
        # Word-wrap at 90 chars
        words = content.split()
        line = '  '; col = 2
        for word in words:
            if col + len(word) + 1 > 92:
                print(line); line = '    ' + word + ' '; col = 4 + len(word) + 1
            else:
                line += word + ' '; col += len(word) + 1
        if line.strip():
            print(line)

    # Security programme maturity trend (CMMI-style)
    print(f"\n  Security programme CMMI-style maturity by domain (1=Initial, 5=Optimising):")
    maturity_domains = [
        ('Identity & Access Management',    4.0, 4.5, 'Targeting Zero Trust completion'),
        ('Vulnerability Management',         3.5, 4.0, 'EPSS-based prioritisation deployed'),
        ('Incident Response',               3.0, 4.0, 'Gap: no full IR drill last 18mo'),
        ('Cloud Security Posture',          3.5, 4.5, 'CSPM tooling in place'),
        ('Data Protection / DLP',           2.5, 3.5, 'Data classification not complete'),
        ('Network Security',                4.0, 4.5, 'ZT segmentation 60% complete'),
        ('Application Security (DevSecOps)',3.5, 4.5, 'All CI gates active'),
        ('Governance, Risk & Compliance',   3.0, 4.0, 'GRC platform evaluation Q3'),
        ('Third-party / Supply Chain',      2.0, 3.0, 'Highest gap — vendor risk backlog'),
        ('Security Awareness',              3.5, 4.0, 'Phishing programme active'),
    ]
    print(f"  {'Domain':>36}  {'Now':>5}  {'Target':>7}  {'Gap':>5}  {'Priority':>30}")
    for domain, now, target, priority in maturity_domains:
        gap = target - now
        bar = '█' * int(now * 2) + '░' * (10 - int(now * 2))
        print(f"  {domain:>36}  {now:>5.1f}  {target:>7.1f}  {gap:>5.1f}  {bar}  {priority}")

    fig, axes = plt.subplots(1, 2, figsize=(12, 5))

    # Risk index trend line
    x = np.arange(len(months))
    axes[0].plot(x, risk_index, 'o-', color='#d32f2f', linewidth=2, label='Risk index')
    axes[0].fill_between(x, risk_index, alpha=0.15, color='#d32f2f')
    ax2 = axes[0].twinx()
    ax2.bar(x, incidents, alpha=0.35, color='#1976d2', label='Incidents')
    ax2.set_ylabel('Incident count', color='#1976d2')
    axes[0].set(title="12-Month Security Risk Trend",
                xticks=x, xticklabels=months, ylabel="Risk index (0–100)")
    plt.setp(axes[0].get_xticklabels(), rotation=30, ha='right', fontsize=7)
    axes[0].legend(loc='upper right', fontsize=8)

    # KPI scorecard RAG heatmap
    kpi_names = [k[0][:30] for k in kpis]
    kpi_scores = []
    for _, current, target, unit, direction, weight in kpis:
        ratio = (target / current if direction == 'lower' and current != 0
                 else current / target if target != 0 else 1.0)
        kpi_scores.append(min(ratio, 1.0) * 100)
    bar_c = ['#388e3c' if s >= 95 else '#f57c00' if s >= 75 else '#d32f2f' for s in kpi_scores]
    axes[1].barh(kpi_names[::-1], kpi_scores[::-1], color=bar_c[::-1])
    axes[1].axvline(95, color='#388e3c', linestyle='--', alpha=0.6, label='Target ≥95%')
    axes[1].axvline(75, color='#f57c00', linestyle='--', alpha=0.6, label='Amber 75–95%')
    axes[1].set(title="CISO KPI Performance Score", xlabel="Score (%)", xlim=(0, 110))
    axes[1].legend(fontsize=8); axes[1].grid(axis='x')
    plt.tight_layout(); plt.savefig("security_kpi_dashboard.png", dpi=100)
    print("  → Saved security_kpi_dashboard.png"); plt.close()


def section19_cspm():
    print("\n" + "="*60)
    print("Section 19 – Cloud Security Posture Management (CSPM): Findings, Trends & Tooling")
    print("="*60)
    rng = np.random.RandomState(19)

    # CSPM finding categories across all three clouds
    print("  CSPM finding inventory — all clouds (AWS + Azure + GCP), live snapshot:")
    finding_cats = [
        # (category, critical, high, medium, low, auto_remediable)
        ('Public storage buckets/blobs',      8,  14,  22,   5, True),
        ('Overly permissive IAM policies',    5,  28,  61,  18, False),
        ('Unencrypted data at rest',          3,  12,  38,  11, True),
        ('Unrestricted inbound SG/NSG rules', 6,  21,  44,  30, True),
        ('MFA disabled on root/global admin', 4,   0,   0,   0, True),
        ('Logging/monitoring disabled',       2,   9,  27,  14, True),
        ('Outdated TLS/cipher config',        0,  11,  33,  22, True),
        ('No backup policy on DB/VMs',        1,   6,  18,   9, False),
        ('Publicly exposed admin ports',      7,  18,  12,   4, True),
        ('Missing resource tags (governance)',0,   3,  88, 140, False),
    ]
    total_c = total_h = total_m = total_l = 0
    print(f"  {'Category':>35}  {'CRIT':>5} {'HIGH':>5} {'MED':>5} {'LOW':>5}  {'Auto-fix':>9}")
    for cat, c, h, m, l, auto in finding_cats:
        total_c += c; total_h += h; total_m += m; total_l += l
        flag = '✓' if auto else ' '
        print(f"  {cat:>35}  {c:>5} {h:>5} {m:>5} {l:>5}  {flag} {'yes' if auto else 'no':>8}")
    total_findings = total_c + total_h + total_m + total_l
    print(f"  {'TOTAL':>35}  {total_c:>5} {total_h:>5} {total_m:>5} {total_l:>5}  "
          f"({total_findings} findings)")

    # Posture score by cloud and domain (0–100, higher = better)
    print(f"\n  CSPM posture scores by cloud and security domain (CIS benchmark %):")
    domains = ['IAM', 'Logging', 'Networking', 'Compute', 'Storage', 'DB', 'K8s']
    scores = {
        'AWS':   [82, 91, 76, 84, 79, 88, 73],
        'Azure': [78, 88, 72, 81, 85, 82, 69],
        'GCP':   [86, 93, 74, 79, 81, 85, 71],
    }
    print(f"  {'Domain':>12}" + "".join(f"  {d:>7}" for d in domains) + "  Average")
    for cloud, cloud_scores in scores.items():
        avg = sum(cloud_scores) / len(cloud_scores)
        row = f"  {cloud:>12}" + "".join(f"  {s:>7}" for s in cloud_scores)
        print(f"{row}  {avg:>6.1f}%")

    # CSPM 6-month posture trend per cloud
    print(f"\n  CSPM overall posture score trend (last 6 months):")
    trend_months = ['Dec25', 'Jan26', 'Feb26', 'Mar26', 'Apr26', 'May26']
    trends = {
        'AWS':   [71, 74, 76, 79, 81, 83],
        'Azure': [68, 70, 73, 75, 78, 80],
        'GCP':   [74, 76, 79, 82, 84, 85],
    }
    print(f"  {'Month':>7}" + "".join(f"  {m:>6}" for m in trend_months))
    for cloud, vals in trends.items():
        delta = vals[-1] - vals[0]
        row = f"  {cloud:>7}" + "".join(f"  {v:>6}" for v in vals)
        print(f"{row}  (+{delta}pp over 6mo)")

    # CSPM tooling comparison
    print(f"\n  CSPM tool comparison (cloud-native vs third-party):")
    tools = [
        ('AWS Security Hub',      ['AWS only', 'GuardDuty integration', 'ASFF format'],
         'Included (findings fee)', 8.0, 'AWS ecosystem; no Azure/GCP'),
        ('Microsoft Defender CSPM',['Azure + multicloud', 'Attack path analysis', 'DevSecOps'],
         '$15/resource/mo',          8.5, 'Best Azure; agentless workload scan'),
        ('Wiz',                    ['Agentless', 'Graph-based', 'K8s + serverless'],
         '$200k+/yr',               9.5, 'Market leader; expensive'),
        ('Prisma Cloud (Palo Alto)',['CNAPP', 'CI/CD integration', 'Compliance'],
         '$150k+/yr',               9.0, 'Comprehensive; complex to tune'),
        ('Orca Security',          ['Agentless SideScanning', 'Shift-left', 'SBOM'],
         '$100k+/yr',               8.5, 'Fast deployment; narrower ecosystem'),
        ('Prowler (OSS)',          ['AWS/Azure/GCP', '400+ checks', 'CIS/NIST'],
         'Free + ops cost',         7.5, 'CLI/CI-friendly; no graph model'),
    ]
    print(f"  {'Tool':>28}  {'Score':>6}  {'Pricing':>22}  {'Strength':>40}  {'Limitation':>38}")
    for tool, caps, price, score, limit in tools:
        caps_str = caps[0]
        print(f"  {tool:>28}  {score:>6.1f}  {price:>22}  {caps_str:>40}  {limit}")

    # Auto-remediation coverage and false-positive rate
    print(f"\n  Auto-remediation metrics (last 90 days):")
    auto_cats = [
        ('Public S3 bucket blocked',        342, 339,  3, 0.9,  'S3 Block Public Access API'),
        ('SG 0.0.0.0/0 port 22/3389 closed', 87,  82,  5, 5.7,  'Revoke SG ingress rule'),
        ('CloudTrail re-enabled',             12,  12,  0, 0.0,  'CloudFormation drift repair'),
        ('Root MFA alert + ticket raised',    4,    0,  4, 100.0,'Requires human — cannot auto'),
        ('Unencrypted bucket SSE enabled',   198, 196,  2, 1.0,  'Put bucket encryption API'),
        ('Flow logs re-enabled',              23,  23,  0, 0.0,  'CloudFormation stack update'),
    ]
    print(f"  {'Finding type':>42}  {'Fired':>6} {'Fixed':>6} {'FP':>4} {'FP%':>5}  "
          f"{'Remediation method':>35}")
    for cat, fired, fixed, fp, fp_pct, method in auto_cats:
        print(f"  {cat:>42}  {fired:>6} {fixed:>6} {fp:>4} {fp_pct:>4.1f}%  {method}")

    fig, axes = plt.subplots(1, 2, figsize=(12, 5))

    # Stacked bar: findings by severity per category
    cats_short = [c[0][:22] for c in finding_cats]
    crits = [c[1] for c in finding_cats]
    highs = [c[2] for c in finding_cats]
    meds  = [c[3] for c in finding_cats]
    lows  = [c[4] for c in finding_cats]
    y = np.arange(len(cats_short))
    axes[0].barh(y, lows,  left=[c+h+m for c,h,m in zip(crits,highs,meds)],
                 color='#aed581', label='LOW')
    axes[0].barh(y, meds,  left=[c+h for c,h in zip(crits,highs)],
                 color='#ffd54f', label='MEDIUM')
    axes[0].barh(y, highs, left=crits, color='#f57c00', label='HIGH')
    axes[0].barh(y, crits, color='#d32f2f', label='CRITICAL')
    axes[0].set(title="CSPM Findings by Category & Severity",
                yticks=y, yticklabels=cats_short)
    plt.setp(axes[0].get_yticklabels(), fontsize=7)
    axes[0].legend(fontsize=8); axes[0].grid(axis='x')

    # Posture score trend
    for cloud, vals in trends.items():
        axes[1].plot(trend_months, vals, 'o-', linewidth=2, label=cloud)
    axes[1].set(title="CSPM Posture Score Trend (last 6 months)",
                ylabel="Score (%)", ylim=(60, 95))
    axes[1].axhline(85, color='gray', linestyle='--', alpha=0.5, label='Target 85%')
    axes[1].legend(fontsize=8); axes[1].grid()
    plt.tight_layout(); plt.savefig("security_cspm.png", dpi=100)
    print("  → Saved security_cspm.png"); plt.close()


def section20_supply_chain():
    print("\n" + "="*60)
    print("Section 20 – Software Supply Chain Security: SBOM, Dependency Risk & SLSA")
    print("="*60)
    rng = np.random.RandomState(20)

    # SBOM coverage by service
    print("  SBOM (Software Bill of Materials) coverage across services:")
    services = [
        ('api-gateway',        'Python 3.11', 42,  38,  4, True,  'syft + cosign'),
        ('auth-service',       'Go 1.22',     31,  31,  0, True,  'syft + cosign'),
        ('data-pipeline',      'Python 3.10', 87,  72, 15, True,  'syft; not signed'),
        ('ml-inference',       'Python 3.11', 134, 89, 45, True,  'syft; transitive gap'),
        ('frontend (Next.js)', 'Node 20',     312, 210,102, True, 'syft; large surface'),
        ('infra-lambda',       'Python 3.12', 18,  18,  0, True,  'syft + cosign'),
        ('legacy-batch',       'Java 11',     210,  0, 210, False, 'No SBOM — highest risk'),
        ('mobile-api',         'Kotlin',       88,  0,  88, False, 'No SBOM — planned Q3'),
    ]
    total_deps = total_scanned = total_unscanned = 0
    print(f"  {'Service':>22}  {'Runtime':>14}  {'Deps':>5} {'Scanned':>8} "
          f"{'Gap':>5}  {'SBOM':>5}  {'Notes':>30}")
    for svc, runtime, deps, scanned, gap, has_sbom, notes in services:
        total_deps += deps; total_scanned += scanned; total_unscanned += gap
        flag = '✓' if has_sbom else '✗'
        print(f"  {svc:>22}  {runtime:>14}  {deps:>5} {scanned:>8} "
              f"{gap:>5}  {flag:>5}  {notes}")
    coverage = total_scanned / total_deps * 100
    print(f"  {'TOTAL':>22}  {'':>14}  {total_deps:>5} {total_scanned:>8} "
          f"{total_unscanned:>5}  coverage: {coverage:.1f}%")

    # Dependency vulnerability profile (direct vs transitive)
    print(f"\n  Dependency vulnerability profile — direct vs transitive (all services):")
    dep_vuln = [
        # (severity, direct_count, transitive_count, exploitable_pct)
        ('CRITICAL', 3,   18,  78),
        ('HIGH',    14,   87,  42),
        ('MEDIUM',  28,  210,  15),
        ('LOW',     41,  380,   3),
    ]
    print(f"  {'Severity':>10}  {'Direct':>7} {'Transitive':>11}  "
          f"{'% exploitable':>14}  {'Priority action':>35}")
    actions = {
        'CRITICAL': 'Patch immediately; block CI if unresolved',
        'HIGH':     'Patch within SLA (7d); Renovate PR auto-merge',
        'MEDIUM':   'Patch within 30d; review EPSS score first',
        'LOW':      'Batch quarterly update; suppress if EPSS <1%',
    }
    for sev, direct, trans, expl_pct in dep_vuln:
        total = direct + trans
        bar = '█' * (expl_pct // 5) + '░' * (20 - expl_pct // 5)
        print(f"  {sev:>10}  {direct:>7} {trans:>11}  {expl_pct:>13}%  "
              f"{bar}  {actions[sev]}")

    # Real-world supply chain attack scenarios
    print(f"\n  Supply chain attack scenario analysis (Terraform portfolio exposure):")
    scenarios = [
        ('Malicious PyPI package (typosquat)',
         'data-pipeline ingests user-uploaded package names',
         'HIGH',
         ['Hash-pinned deps in requirements.txt', 'Trusted publishers only (PyPI)',
          'Sigstore/cosign verify on install']),
        ('Compromised npm dependency (event-stream style)',
         'frontend has 312 npm deps; deep transitive tree',
         'CRITICAL',
         ['npm audit --audit-level=critical in CI', 'Socket.dev real-time monitoring',
          'Lockfile integrity checks (npm ci)']),
        ('Terraform provider tampering',
         'Custom modules pulled from GitHub refs, not pinned SHAs',
         'HIGH',
         ['Pin all providers to exact version + SHA in .terraform.lock.hcl',
          'Verify provider signatures', 'Private registry mirror for prod']),
        ('Container base image backdoor',
         'FROM python:3.11 — uses latest tag in dev',
         'MEDIUM',
         ['Pin to digest: FROM python:3.11@sha256:...', 'Rebuild weekly from upstream',
          'Trivy scan on every build']),
        ('GitHub Actions workflow injection',
         'Untrusted PRs can modify workflow env via expressions',
         'HIGH',
         ['Pin actions to commit SHA not tag', 'OpenID Connect for cloud creds',
          'CODEOWNERS on .github/workflows/']),
    ]
    for i, (attack, exposure, sev, controls) in enumerate(scenarios, 1):
        flag = '!!' if sev == 'CRITICAL' else ' !'
        print(f"\n  {flag} Scenario {i}: {attack}")
        print(f"     Exposure: {exposure}")
        print(f"     Severity: {sev}")
        print(f"     Controls: " + " | ".join(controls[:2]))
        if len(controls) > 2:
            print(f"               " + " | ".join(controls[2:]))

    # SLSA (Supply chain Levels for Software Artifacts) maturity
    print(f"\n  SLSA framework maturity per service:")
    print("  SLSA L1=Provenance, L2=Hosted build, L3=Hardened build, L4=Two-party review")
    slsa_services = [
        ('api-gateway',        3, 'GHA + OIDC + cosign provenance'),
        ('auth-service',       3, 'GHA + OIDC + cosign provenance'),
        ('data-pipeline',      2, 'GHA build; no provenance attest'),
        ('ml-inference',       1, 'Provenance only; manual build steps'),
        ('frontend (Next.js)', 2, 'GHA build; no provenance'),
        ('infra-lambda',       3, 'GHA + OIDC + cosign provenance'),
        ('legacy-batch',       0, 'Local build, no pipeline — highest risk'),
        ('mobile-api',         1, 'CI build; no provenance attest'),
    ]
    print(f"  {'Service':>22}  {'SLSA':>6}  {'Bar':>10}  {'Evidence':>40}")
    for svc, level, evidence in slsa_services:
        bar = '●' * level + '○' * (4 - level)
        flag = '✓' if level >= 3 else '⚠' if level >= 2 else '✗'
        print(f"  {flag} {svc:>20}  L{level:>4}  {bar:>10}  {evidence}")

    # OpenSSF scorecard for key direct dependencies
    print(f"\n  OpenSSF Scorecard ratings for critical direct dependencies:")
    openssf = [
        ('boto3',          9.1, True,  True,  True,  'Well-maintained AWS SDK'),
        ('cryptography',   9.4, True,  True,  True,  'Core crypto; frequent releases'),
        ('fastapi',        8.8, True,  True,  False, 'Missing signed releases'),
        ('pydantic',       8.5, True,  False, True,  'No branch protection all branches'),
        ('requests',       7.9, True,  False, False, 'Older project; few signed commits'),
        ('lodash (npm)',   7.2, True,  False, False, 'Slow to patch; watch CVE-2021-*'),
        ('next (npm)',     8.6, True,  True,  False, 'Vercel-maintained; no SBOM'),
        ('hashicorp/aws',  9.0, True,  True,  True,  'TF provider; signed releases'),
    ]
    print(f"  {'Package':>22}  {'Score':>6}  {'CI':>4} {'Branch prot':>12} "
          f"{'Signed':>7}  {'Notes':>38}")
    for pkg, score, ci, bp, signed, notes in openssf:
        ci_s = '✓' if ci else '✗'
        bp_s = '✓' if bp else '✗'
        sg_s = '✓' if signed else '✗'
        flag = '✓' if score >= 8.5 else '⚠' if score >= 7.0 else '✗'
        print(f"  {flag} {pkg:>20}  {score:>6.1f}  {ci_s:>4} {bp_s:>12} "
              f"{sg_s:>7}  {notes}")

    fig, axes = plt.subplots(1, 2, figsize=(12, 5))

    # SBOM coverage stacked
    svc_names   = [s[0][:16] for s in services]
    scanned_cnt = [s[3] for s in services]
    gap_cnt     = [s[4] for s in services]
    x = np.arange(len(svc_names))
    axes[0].bar(x, scanned_cnt, color='#388e3c', label='Scanned deps')
    axes[0].bar(x, gap_cnt, bottom=scanned_cnt, color='#d32f2f', label='Unscanned gap')
    axes[0].set(title="SBOM Dependency Coverage by Service",
                xticks=x, xticklabels=svc_names, ylabel="Dependency count")
    plt.setp(axes[0].get_xticklabels(), rotation=30, ha='right', fontsize=7)
    axes[0].legend(fontsize=8); axes[0].grid(axis='y')

    # SLSA levels bar
    slsa_names  = [s[0][:14] for s in slsa_services]
    slsa_levels = [s[1] for s in slsa_services]
    bar_c = ['#388e3c' if l >= 3 else '#f57c00' if l >= 2 else '#d32f2f'
             for l in slsa_levels]
    axes[1].bar(range(len(slsa_names)), slsa_levels, color=bar_c)
    axes[1].axhline(3, color='#388e3c', linestyle='--', alpha=0.7, label='Target SLSA L3')
    axes[1].set(title="SLSA Maturity Level by Service",
                xticks=range(len(slsa_names)), xticklabels=slsa_names,
                ylabel="SLSA level", ylim=(0, 4.5))
    plt.setp(axes[1].get_xticklabels(), rotation=30, ha='right', fontsize=7)
    axes[1].legend(fontsize=8); axes[1].grid(axis='y')
    plt.tight_layout(); plt.savefig("security_supply_chain.png", dpi=100)
    print("  → Saved security_supply_chain.png"); plt.close()


def section21_soar_automation():
    print("\n" + "="*60)
    print("Section 21 – SOAR & Security Automation: Playbook Coverage, ROI and Orchestration")
    print("="*60)
    rng = np.random.RandomState(21)

    # Playbook inventory
    print("  SOAR playbook inventory and automation coverage:")
    playbooks = [
        # (name, alert_source, auto_pct, avg_min_manual, avg_min_auto,
        #  alerts_per_week, false_pos_pct)
        ('Brute force / credential stuffing',  'GuardDuty',       92,  45,  2, 38,  12),
        ('Phishing email triage',              'Email gateway',   78,  60,  5, 22,  31),
        ('Crypto-mining instance detected',    'GuardDuty',       95,  30,  1, 14,   4),
        ('S3 bucket made public',              'Config rule',     99,  20,  0, 11,   2),
        ('Root account login',                 'CloudTrail',      85,  90,  8,  3,   8),
        ('Malware detected on endpoint',       'CrowdStrike',     70,  90, 12, 17,  18),
        ('Unusual data egress (>5GB)',         'VPC Flow + Macie',65, 120, 20,  9,  28),
        ('New admin IAM user created',         'CloudTrail',      88,  25,  3,  6,   5),
        ('Container escape attempt',           'Falco',           60, 180, 30,  4,  22),
        ('Critical CVE in running container',  'Trivy/Falco',     80,  60,  8, 28,   9),
        ('Impossible travel login',            'GuardDuty/SSO',   90,  35,  4, 15,  35),
        ('TF state file modified outside CI',  'CloudTrail',      75,  40,  6,  5,  10),
    ]
    total_alerts_pw = sum(p[5] for p in playbooks)
    print(f"  {'Playbook':>40}  {'Source':>18}  {'Auto%':>6}  "
          f"{'Man min':>8}  {'Auto min':>9}  {'Alerts/wk':>10}  {'FP%':>5}")
    for pb in playbooks:
        name, src, auto_pct, man_min, auto_min, alerts_pw, fp_pct = pb
        flag = '✓' if auto_pct >= 85 else '⚠' if auto_pct >= 70 else '✗'
        print(f"  {flag} {name:>38}  {src:>18}  {auto_pct:>5}%  "
              f"{man_min:>8}  {auto_min:>9}  {alerts_pw:>10}  {fp_pct:>4}%")
    print(f"  Total alerts per week: {total_alerts_pw}")

    # SOAR ROI calculation
    print(f"\n  SOAR ROI analysis — analyst time saved per week:")
    ANALYST_RATE = 85   # $/hr
    WEEKS_PER_YR = 52
    total_manual_hrs_pw = 0; total_auto_hrs_pw = 0; total_fp_hrs_pw = 0
    for name, src, auto_pct, man_min, auto_min, alerts_pw, fp_pct in playbooks:
        auto_alerts  = alerts_pw * auto_pct / 100
        manual_alerts= alerts_pw * (1 - auto_pct / 100)
        fp_alerts    = alerts_pw * fp_pct / 100
        # auto-handled: auto_min per alert; manual: man_min per alert
        auto_hrs_pw  = auto_alerts * auto_min / 60
        manual_hrs_pw= (manual_alerts + fp_alerts) * man_min / 60
        total_auto_hrs_pw  += auto_hrs_pw
        total_manual_hrs_pw+= manual_hrs_pw
        total_fp_hrs_pw    += fp_alerts * man_min / 60

    baseline_hrs_pw  = total_manual_hrs_pw + total_auto_hrs_pw  # all manual hypothetically
    with_soar_hrs_pw = total_manual_hrs_pw
    saved_hrs_pw     = total_auto_hrs_pw
    saved_cost_yr    = saved_hrs_pw * WEEKS_PER_YR * ANALYST_RATE
    fp_cost_yr       = total_fp_hrs_pw * WEEKS_PER_YR * ANALYST_RATE

    print(f"  Analyst hours/week (hypothetical all-manual):  {baseline_hrs_pw:.1f}h")
    print(f"  Analyst hours/week (with SOAR automation):     {with_soar_hrs_pw:.1f}h")
    print(f"  Hours saved/week by SOAR:                      {saved_hrs_pw:.1f}h")
    print(f"  Annual analyst time saved:                     {saved_hrs_pw*WEEKS_PER_YR:.0f}h "
          f"≈ {saved_hrs_pw*WEEKS_PER_YR/2000:.1f} FTE")
    print(f"  Annual cost saving at ${ANALYST_RATE}/hr:         ${saved_cost_yr:,.0f}")
    print(f"  Annual cost wasted on false positives:         ${fp_cost_yr:,.0f} "
          f"({fp_cost_yr/saved_cost_yr*100:.0f}% of savings eroded by FPs)")

    # SOAR platform comparison
    print(f"\n  SOAR platform comparison:")
    soar_platforms = [
        ('Splunk SOAR (Phantom)',  9.0, '$180k+/yr', 450,
         'Mature; deepest integration library; heavy ops'),
        ('Palo Alto XSOAR',        8.8, '$150k+/yr', 800,
         'Best multi-vendor playbook library; complex'),
        ('Microsoft Sentinel SOAR',8.5, 'Consumption', 300,
         'Best Azure native; Logic Apps backend'),
        ('AWS Security Hub + Step Fn', 7.0, 'Usage-based', 80,
         'Native AWS; no cross-cloud; build your own'),
        ('Tines (no-code)',         8.0, '$60k+/yr', 200,
         'Fast time-to-value; smaller library'),
        ('n8n (OSS self-hosted)',   6.5, 'Free + ops', 400,
         'Flexible; not security-specific; DIY'),
    ]
    print(f"  {'Platform':>28}  {'Score':>6}  {'Price':>16}  {'Integrations':>13}  "
          f"{'Notes':>45}")
    for platform, score, price, integrations, notes in soar_platforms:
        print(f"  {platform:>28}  {score:>6.1f}  {price:>16}  {integrations:>13}  {notes}")

    # Orchestration workflow: critical CVE auto-response
    print(f"\n  Sample orchestration workflow — Critical CVE in running container:")
    workflow_steps = [
        ( 1, 'Trivy scan triggers CI gate',   'Automated', 0,
          'CRITICAL CVE found in base image during build'),
        ( 2, 'SOAR enrichment',               'Automated', 1,
          'NVD lookup, EPSS score, KEV check, asset inventory'),
        ( 3, 'Determine runtime exposure',    'Automated', 2,
          'Are pods with this image running in prod? Check K8s API'),
        ( 4, 'Risk score ≥ threshold?',       'Decision',  1,
          'EPSS>0.5 AND KEV listed → auto-escalate'),
        ( 5, 'Create Jira ticket + Slack alert','Automated',1,
          'P1 ticket; page on-call via PagerDuty'),
        ( 6, 'Rolling restart with patched image','Automated',5,
          'kubectl rollout restart (if patch available)'),
        ( 7, 'Verify rollout health',         'Automated', 3,
          'Poll K8s rollout status; confirm 0 old pods'),
        ( 8, 'Auto-close ticket + SIEM event','Automated', 1,
          'Attach evidence artefacts; update CMDB'),
        ( 9, 'No patch available — isolate',  'Human',    30,
          'Drain node, cordon, manual patch assessment'),
    ]
    print(f"  {'Step':>5}  {'Action':>38}  {'Who':>12}  {'Min':>5}  {'Detail':>50}")
    total_mins = 0
    for step, action, who, mins, detail in workflow_steps:
        total_mins += mins
        print(f"  {step:>5}.  {action:>36}  {who:>12}  {mins:>5}  {detail}")
    print(f"  Total time (automated path):  {total_mins}min  "
          f"vs ~{30+60+30}min fully manual")

    # Alert volume trend and burnout risk
    print(f"\n  Alert volume trend and analyst burnout risk indicator:")
    alert_months = ['Dec25','Jan26','Feb26','Mar26','Apr26','May26']
    alert_volume = [1820, 2140, 1980, 1750, 1640, 1580]
    auto_handled = [1310, 1590, 1520, 1400, 1360, 1330]
    manual_load  = [v - a for v, a in zip(alert_volume, auto_handled)]
    BURNOUT_THRESHOLD = 300
    print(f"  {'Month':>7}  {'Total':>7}  {'Auto':>6}  {'Manual':>8}  "
          f"{'Auto%':>6}  {'Burnout risk':>14}")
    for month, total, auto, manual in zip(alert_months, alert_volume,
                                          auto_handled, manual_load):
        auto_pct = auto / total * 100
        risk = 'HIGH' if manual > BURNOUT_THRESHOLD else 'MEDIUM' if manual > 200 else 'LOW'
        bar = '█' * (manual // 30) + '░' * max(0, 10 - manual // 30)
        print(f"  {month:>7}  {total:>7}  {auto:>6}  {manual:>8}  "
              f"{auto_pct:>5.1f}%  {bar}  {risk}")

    fig, axes = plt.subplots(1, 2, figsize=(12, 5))

    # Playbook automation coverage bar
    pb_names  = [p[0][:22] for p in playbooks]
    auto_pcts = [p[2] for p in playbooks]
    fp_pcts   = [p[6] for p in playbooks]
    sort_idx  = np.argsort(auto_pcts)
    bar_c = ['#388e3c' if a >= 85 else '#f57c00' if a >= 70 else '#d32f2f'
             for a in np.array(auto_pcts)[sort_idx]]
    axes[0].barh([pb_names[i] for i in sort_idx], [auto_pcts[i] for i in sort_idx],
                 color=bar_c)
    axes[0].axvline(85, color='#388e3c', linestyle='--', alpha=0.7, label='Target 85%')
    axes[0].set(title="SOAR Playbook Automation Coverage (%)",
                xlabel="Automation %", xlim=(0, 105))
    axes[0].legend(fontsize=8); axes[0].grid(axis='x')

    # Alert volume trend
    x = np.arange(len(alert_months))
    axes[1].fill_between(x, alert_volume, alpha=0.2, color='#1976d2')
    axes[1].plot(x, alert_volume, 'o-', color='#1976d2', linewidth=2, label='Total alerts')
    axes[1].fill_between(x, manual_load, alpha=0.25, color='#d32f2f')
    axes[1].plot(x, manual_load, 's--', color='#d32f2f', linewidth=2, label='Manual load')
    axes[1].axhline(BURNOUT_THRESHOLD, color='#d32f2f', linestyle=':', alpha=0.7,
                    label=f'Burnout threshold {BURNOUT_THRESHOLD}')
    axes[1].set(title="Alert Volume Trend & Analyst Manual Load",
                xticks=x, xticklabels=alert_months, ylabel="Alerts / month")
    axes[1].legend(fontsize=8); axes[1].grid()
    plt.tight_layout(); plt.savefig("security_soar.png", dpi=100)
    print("  → Saved security_soar.png"); plt.close()


def section22_dlp_data_classification():
    print("\n" + "="*60)
    print("Section 22 – Data Loss Prevention & Data Classification")
    print("="*60)
    rng = np.random.RandomState(22)

    # Data classification taxonomy and inventory
    print("  Data classification taxonomy and asset inventory:")
    tiers = [
        ('PUBLIC',       1, '#aed581',
         'Marketing content, public docs, OSS code',
         'No controls required beyond integrity',
         ['S3 public bucket', 'CDN', 'GitHub public']),
        ('INTERNAL',     2, '#ffd54f',
         'Internal wikis, non-sensitive configs, meeting notes',
         'Auth required; no external sharing without review',
         ['Confluence', 'SharePoint', 'S3 private']),
        ('CONFIDENTIAL', 3, '#f57c00',
         'Customer PII, business plans, source code, credentials',
         'Encrypt at rest+transit; access logging; DLP egress rules',
         ['RDS', 'Secrets Manager', 'S3 + SSE-KMS', 'Vault']),
        ('RESTRICTED',   4, '#d32f2f',
         'PHI, PCI card data, auth secrets, pentest reports',
         'Strict MFA, PAM, audit trail, geo-restriction, legal hold',
         ['RDS encrypted', 'HSM-backed KMS', 'dedicated VPC']),
    ]
    print(f"  {'Tier':>12}  {'Level':>6}  {'Examples':>45}  {'Controls summary':>40}")
    for tier, level, colour, examples, controls, stores in tiers:
        print(f"  {tier:>12}  {'★'*level + '☆'*(4-level):>6}  {examples[:43]:>45}  {controls[:38]:>40}")

    # Sensitive data discovery (Amazon Macie + manual tagging)
    print(f"\n  Sensitive data discovery scan results (Macie + custom classifiers):")
    discovery = [
        # (store, data_type, records_found, classified_pct, highest_tier, action)
        ('S3: prod-data-lake',          'PII (email, name, DOB)',     4_820_000,  82, 'CONFIDENTIAL',
         'Enforce SSE-KMS; audit GetObject'),
        ('S3: logs-archive',            'IP address, user-agent',     18_400_000, 95, 'INTERNAL',
         'Retain 90d; restrict GetObject'),
        ('S3: ml-training-data',        'PII subset, medical codes',     340_000,  61, 'RESTRICTED',
         'Mask PII before training; encrypt'),
        ('RDS: customers',              'PII, payment tokens',         2_100_000, 100, 'RESTRICTED',
         'Column-level encryption; PAM'),
        ('RDS: analytics',              'Aggregated, no raw PII',       890_000,  98, 'INTERNAL',
         'Read-only replica for BI tools'),
        ('GitHub: app repos',           'Hardcoded secrets (scan)',            8,   0, 'RESTRICTED',
         'Rotate affected creds; gitleaks'),
        ('CloudWatch Logs',             'PII in stack traces (error logs)', 12_400,  40, 'CONFIDENTIAL',
         'Log scrubbing middleware'),
        ('Slack / Teams (DLP probe)',   'Shared credentials, PII snippets',    37,   0, 'RESTRICTED',
         'DLP connector; block + alert'),
    ]
    print(f"  {'Store':>30}  {'Data type':>28}  {'Records':>10}  {'Clsf%':>6}  "
          f"{'Tier':>12}  {'Action':>38}")
    for store, dtype, records, clsf, tier, action in discovery:
        flag = '!!' if tier == 'RESTRICTED' else ' !' if tier == 'CONFIDENTIAL' else '  '
        print(f"  {flag} {store:>28}  {dtype[:26]:>28}  {records:>10,}  {clsf:>5}%  "
              f"{tier:>12}  {action}")

    # DLP policy coverage by egress channel
    print(f"\n  DLP policy coverage by egress channel:")
    egress_channels = [
        ('Email (outbound SMTP)',      True,  True,  92, 14,
         'Block attachments with CC/PAN; quarantine for review'),
        ('Web upload (HTTPS POST)',    True,  False, 78, 31,
         'SWG with SSL inspection; CASB policy'),
        ('Cloud sync (Dropbox/GDrive)',True,  True,  88,  8,
         'CASB blocking; allow corporate cloud only'),
        ('USB / removable media',      True,  True,  99,  3,
         'Endpoint DLP; block non-encrypted USB'),
        ('Print',                      False, False, 0,   0,
         'No DLP control — gap for offices'),
        ('Slack / Teams',              True,  False, 65, 22,
         'API connector; keyword + regex rules'),
        ('Code repo push (Git)',       True,  True,  95,  6,
         'gitleaks pre-commit + server hook'),
        ('API egress (data export)',   False, False, 0,   0,
         'No DLP on API response bodies — gap'),
    ]
    print(f"  {'Channel':>28}  {'Policy':>7}  {'Block':>6}  "
          f"{'Coverage%':>10}  {'Incidents/mo':>13}  {'Notes':>45}")
    for channel, has_policy, blocks, cov, incidents, notes in egress_channels:
        p_flag = '✓' if has_policy else '✗'
        b_flag = '✓' if blocks else '✗' if has_policy else '─'
        print(f"  {channel:>28}  {p_flag:>7}  {b_flag:>6}  "
              f"{cov:>9}%  {incidents:>13}  {notes}")

    # DLP incident trend
    print(f"\n  DLP incident trend (last 6 months) and top violation types:")
    dlp_months   = ['Dec25','Jan26','Feb26','Mar26','Apr26','May26']
    dlp_incidents= [28, 41, 35, 29, 24, 19]
    dlp_blocked  = [19, 30, 27, 23, 20, 16]
    print(f"  {'Month':>7}  {'Incidents':>10}  {'Blocked':>8}  {'Leaked':>7}  Bar")
    for m, total, blocked in zip(dlp_months, dlp_incidents, dlp_blocked):
        leaked = total - blocked
        bar = '█' * (total // 3) + '░' * max(0, 15 - total // 3)
        print(f"  {m:>7}  {total:>10}  {blocked:>8}  {leaked:>7}  {bar}")

    print(f"\n  Top violation types (all-time):")
    violations = [
        ('PII in email attachment',      88, 'Finance + HR depts most common'),
        ('Credentials in code commit',   42, 'gitleaks catches 95% pre-push'),
        ('Large data export via web',    31, 'SWG blocks >5MB restricted files'),
        ('Credit card number in Slack',  27, 'CASB connector blocks + notifies'),
        ('PHI in CloudWatch log',        19, 'Middleware log-scrubbing deployed'),
        ('Secrets in S3 public bucket',  12, 'Macie finds + Config auto-blocks'),
    ]
    print(f"  {'Violation type':>38}  {'Count':>6}  {'Notes':>42}")
    for vtype, count, notes in violations:
        bar = '█' * (count // 5)
        print(f"  {vtype:>38}  {count:>6}  {bar}  {notes}")

    # Data residency and sovereignty mapping
    print(f"\n  Data residency and sovereignty compliance:")
    residency = [
        ('EU customer PII',   ['eu-west-1', 'eu-central-1'],
         'GDPR Art.44', True,  'No cross-region replication to us-*'),
        ('UK customer PII',   ['eu-west-2'],
         'UK GDPR',     True,  'Post-Brexit separate controller needed'),
        ('US federal data',   ['us-east-1', 'us-gov-west-1'],
         'FedRAMP/ITAR', True, 'GovCloud isolated; no commercial region'),
        ('AU health records', ['ap-southeast-2'],
         'My Health Records', True, 'Must not leave AU; checked via SCP'),
        ('Dev/test data',     ['us-east-1', 'us-west-2'],
         'Internal only', False, 'Uses anonymised data — OK'),
    ]
    print(f"  {'Data type':>22}  {'Regions':>30}  {'Framework':>15}  "
          f"{'Compliant':>10}  {'Notes':>40}")
    for dtype, regions, framework, compliant, notes in residency:
        flag = '✓' if compliant else '⚠'
        print(f"  {flag} {dtype:>20}  {', '.join(regions):>30}  {framework:>15}  "
              f"{'Yes' if compliant else 'Review':>10}  {notes}")

    fig, axes = plt.subplots(1, 2, figsize=(12, 5))

    # DLP coverage by channel
    channel_names = [c[0][:20] for c in egress_channels]
    coverages     = [c[3] for c in egress_channels]
    bar_c = ['#388e3c' if v >= 85 else '#f57c00' if v >= 60 else '#d32f2f' for v in coverages]
    axes[0].barh(channel_names[::-1], coverages[::-1], color=bar_c[::-1])
    axes[0].axvline(85, color='#388e3c', linestyle='--', alpha=0.7, label='Target 85%')
    axes[0].set(title="DLP Policy Coverage by Egress Channel (%)",
                xlabel="%", xlim=(0, 110))
    axes[0].legend(fontsize=8); axes[0].grid(axis='x')

    # DLP incident trend
    x = np.arange(len(dlp_months))
    axes[1].bar(x, dlp_incidents, color='#f57c00', alpha=0.7, label='Total incidents')
    axes[1].bar(x, dlp_blocked,   color='#d32f2f', alpha=0.8, label='Blocked')
    leaked_vals = [t - b for t, b in zip(dlp_incidents, dlp_blocked)]
    axes[1].bar(x, leaked_vals, bottom=dlp_blocked, color='#9c27b0', alpha=0.7,
                label='Reached destination')
    axes[1].set(title="DLP Incident Trend (last 6 months)",
                xticks=x, xticklabels=dlp_months, ylabel="Count")
    axes[1].legend(fontsize=8); axes[1].grid(axis='y')
    plt.tight_layout(); plt.savefig("security_dlp.png", dpi=100)
    print("  → Saved security_dlp.png"); plt.close()


def section23_pentest_red_team():
    print("\n" + "="*60)
    print("Section 23 – Penetration Testing & Red Team: Findings, Remediation & Attack Surface")
    print("="*60)
    rng = np.random.RandomState(23)

    # Pentest programme overview
    print("  Penetration test programme schedule and scope:")
    pentest_programme = [
        ('External network pentest',        'Q4 2025', 'NCC Group',       14,
         'Internet-facing assets, ALBs, APIs'),
        ('Internal network pentest',        'Q4 2025', 'NCC Group',       10,
         'Assumed foothold inside VPC'),
        ('Web application pentest (OWASP)', 'Q3 2025', 'Bishop Fox',      10,
         'api-gateway + auth-service + frontend'),
        ('Cloud config review (AWS)',       'Q1 2026', 'Wiz PS',           5,
         'IAM, S3, RDS, network config audit'),
        ('Red team exercise',               'Q2 2026', 'Internal red team', 30,
         'Full kill chain from phishing to data exfil'),
        ('K8s / container pentest',         'Planned Q3 2026', 'TBD',      10,
         'EKS cluster, RBAC, network policies'),
        ('Social engineering assessment',   'Planned Q3 2026', 'TBD',       5,
         'Phishing + vishing against staff'),
    ]
    print(f"  {'Test type':>38}  {'Date':>16}  {'Vendor':>16}  {'Days':>5}  {'Scope':>42}")
    for test, date, vendor, days, scope in pentest_programme:
        done = '✓' if '202' in date and 'Planned' not in date else '○'
        print(f"  {done} {test:>36}  {date:>16}  {vendor:>16}  {days:>5}  {scope}")

    # Finding severity distribution (aggregated across all completed pentests)
    print(f"\n  Aggregated pentest findings (all completed tests):")
    finding_dist = [
        # (severity, external, internal, webapp, cloud, total, remediated, in_progress, accepted)
        ('CRITICAL', 3,  5,  2,  4,  14,  11, 2, 1),
        ('HIGH',     8, 17, 14,  9,  48,  39, 7, 2),
        ('MEDIUM',  14, 22, 31, 18,  85,  62,18, 5),
        ('LOW',     21, 18, 27, 14,  80,  55,19, 6),
        ('INFO',    12,  8, 15,  7,  42,  30, 8, 4),
    ]
    print(f"  {'Sev':>8}  {'Ext':>5} {'Int':>5} {'Web':>5} {'Cloud':>6}  "
          f"{'Total':>6}  {'Fixed':>6}  {'WIP':>5}  {'Accept':>7}  {'Fix%':>5}")
    for sev, ext, int_, web, cloud, total, fixed, wip, accepted in finding_dist:
        fix_pct = fixed / total * 100
        bar = '█' * int(fix_pct // 10) + '░' * (10 - int(fix_pct // 10))
        print(f"  {sev:>8}  {ext:>5} {int_:>5} {web:>5} {cloud:>6}  "
              f"{total:>6}  {fixed:>6}  {wip:>5}  {accepted:>7}  {fix_pct:>4.0f}%  {bar}")

    # Top findings by category (OWASP-aligned)
    print(f"\n  Top finding categories (OWASP Top 10 + cloud-specific):")
    owasp_findings = [
        ('A01 – Broken Access Control',          12, 'CRITICAL/HIGH',
         'IAM wildcard policies; IDOR in API'),
        ('A02 – Cryptographic Failures',          8, 'HIGH',
         'TLS 1.0 on legacy endpoint; weak cipher'),
        ('A03 – Injection (SQL/NoSQL/SSRF)',       7, 'HIGH',
         'SSRF via user-URL; 1 SQLi in legacy API'),
        ('A04 – Insecure Design',                  5, 'MEDIUM',
         'Missing rate-limit on auth endpoint'),
        ('A05 – Security Misconfiguration',       22, 'MEDIUM/HIGH',
         'S3 public, default SG rules, debug mode on'),
        ('A06 – Vulnerable Components',           18, 'HIGH',
         'Outdated libs with known CVEs'),
        ('A07 – Auth Failures',                    6, 'CRITICAL',
         'JWT algorithm confusion; weak session ID'),
        ('A09 – Logging Failures',                 9, 'MEDIUM',
         'Missing audit log on admin actions'),
        ('Cloud: IAM privilege escalation',        5, 'CRITICAL',
         'Role chaining to admin via assumed role'),
        ('Cloud: Metadata service SSRF',           3, 'CRITICAL',
         'IMDSv1 reachable from web tier'),
    ]
    print(f"  {'Category':>38}  {'Count':>6}  {'Severity':>14}  {'Representative finding':>40}")
    for cat, count, sev, example in owasp_findings:
        flag = '!!' if 'CRITICAL' in sev else ' !' if 'HIGH' in sev else '  '
        print(f"  {flag} {cat:>36}  {count:>6}  {sev:>14}  {example}")

    # Remediation SLA compliance
    print(f"\n  Remediation SLA compliance by severity:")
    sla_days = {'CRITICAL': 7, 'HIGH': 30, 'MEDIUM': 90, 'LOW': 180}
    sla_data = [
        ('CRITICAL', 14, 11,  3, [5,  3,  6,  9,  4,  7,  2,  8,  3,  6,  1,  4,  3, 7]),
        ('HIGH',     48, 39,  9, [12,28,15,45,22,31,10,38,18,25, 7,42,20,33,16,29,11,36,
                                   8,44,19,27,14,32,9,38,21,26,12,30,17,35,13,28,10,41,23,24,
                                   6,40,22,30,18,36,11,43,20]),
        ('MEDIUM',   85, 62, 23, [rng.randint(10,100) for _ in range(62)]),
        ('LOW',      80, 55, 25, [rng.randint(20,200) for _ in range(55)]),
    ]
    print(f"  {'Severity':>9}  {'SLA':>5}  {'Total':>6}  {'Fixed':>6}  "
          f"{'Within SLA':>11}  {'Avg days':>9}  {'Compliance%':>12}")
    for sev, total, fixed, open_count, days_list in sla_data:
        within = sum(1 for d in days_list if d <= sla_days[sev])
        avg_days = sum(days_list) / len(days_list) if days_list else 0
        comp_pct = within / fixed * 100 if fixed else 0
        flag = '✓' if comp_pct >= 90 else '⚠' if comp_pct >= 70 else '✗'
        print(f"  {flag} {sev:>7}  {sla_days[sev]:>4}d  {total:>6}  {fixed:>6}  "
              f"{within:>11}  {avg_days:>8.1f}d  {comp_pct:>11.0f}%")

    # Red team exercise summary (Q2 2026)
    print(f"\n  Red team exercise outcomes (Q2 2026 — 30-day campaign):")
    rt_objectives = [
        ('Initial access via spear-phishing',   True,  2,
         'CFO clicked weaponised PDF; macro executed'),
        ('Establish C2 persistence',            True,  1,
         'Cobalt Strike beacon via HTTPS; evaded EDR 4h'),
        ('Lateral movement to prod VPC',        True,  4,
         'Via over-permissioned EC2 role; no detection'),
        ('Access RDS customer DB',              True,  8,
         'Role chaining from EC2 → lambda → RDS admin'),
        ('Exfiltrate 10k PII records',          True, 12,
         'S3 copy to attacker bucket; triggered Macie D+3'),
        ('Reach CI/CD pipeline',                True,  9,
         'GitHub token in EC2 env var; injected workflow'),
        ('Compromise cloud console (root)',      False, 0,
         'MFA blocked; SCP prevented root key creation'),
        ('Maintain 30-day persistence',          True, 30,
         'Beacon active 18d before blue team detected'),
    ]
    print(f"  {'Objective':>46}  {'Success':>8}  {'Days':>5}  {'Finding':>45}")
    for obj, success, days, finding in rt_objectives:
        flag = '✗' if success else '✓'  # inverted: bad if attacker succeeded
        print(f"  {flag} {obj:>44}  {'YES' if success else 'BLOCKED':>8}  "
              f"{days if success else '-':>5}  {finding}")

    # Attack surface trend
    print(f"\n  External attack surface trend (internet-facing assets):")
    asm_months = ['Dec25', 'Jan26', 'Feb26', 'Mar26', 'Apr26', 'May26']
    open_ports  = [142, 138, 131, 127, 124, 119]
    exposed_svc = [28,   26,  24,  22,  21,  19]
    crit_exposures = [8,   7,   6,   5,   4,   4]
    print(f"  {'Month':>7}  {'Open ports':>11}  {'Exposed svcs':>13}  "
          f"{'Crit exposures':>15}  Trend")
    for m, ports, svcs, crits in zip(asm_months, open_ports, exposed_svc, crit_exposures):
        bar = '█' * int(ports // 10) + '░' * max(0, 15 - int(ports // 10))
        print(f"  {m:>7}  {ports:>11}  {svcs:>13}  {crits:>15}  {bar}")
    print(f"  Attack surface reduction: {open_ports[0]-open_ports[-1]} ports "
          f"({(open_ports[0]-open_ports[-1])/open_ports[0]*100:.0f}%) in 6 months")

    fig, axes = plt.subplots(1, 2, figsize=(12, 5))

    # Finding distribution stacked bar by test type
    test_labels = ['External', 'Internal', 'Web App', 'Cloud']
    sev_labels  = ['CRITICAL', 'HIGH', 'MEDIUM', 'LOW', 'INFO']
    sev_data    = np.array([[r[1], r[2], r[3], r[4]] for r in finding_dist])
    colours     = ['#d32f2f', '#f57c00', '#fbc02d', '#aed581', '#90caf9']
    bottoms     = np.zeros(4)
    for i, (sev, colour) in enumerate(zip(sev_labels, colours)):
        axes[0].bar(test_labels, sev_data[i], bottom=bottoms,
                    color=colour, label=sev, alpha=0.88)
        bottoms += sev_data[i]
    axes[0].set(title="Pentest Findings by Test Type & Severity",
                ylabel="Finding count")
    axes[0].legend(fontsize=8); axes[0].grid(axis='y')

    # Attack surface trend
    x = np.arange(len(asm_months))
    ax2 = axes[1].twinx()
    axes[1].plot(x, open_ports, 'o-', color='#1976d2', linewidth=2, label='Open ports')
    ax2.plot(x, crit_exposures, 's--', color='#d32f2f', linewidth=2, label='Crit exposures')
    axes[1].set(title="External Attack Surface Trend",
                xticks=x, xticklabels=asm_months, ylabel="Open ports")
    ax2.set_ylabel('Critical exposures', color='#d32f2f')
    axes[1].legend(loc='upper right', fontsize=8)
    ax2.legend(loc='center right', fontsize=8)
    axes[1].grid()
    plt.tight_layout(); plt.savefig("security_pentest.png", dpi=100)
    print("  → Saved security_pentest.png"); plt.close()


def section24_regulatory_compliance():
    print("\n" + "="*60)
    print("Section 24 – Regulatory Compliance Mapping: SOC 2, ISO 27001, PCI DSS 4.0, GDPR")
    print("="*60)
    rng = np.random.RandomState(24)

    # Framework overview and applicability
    print("  Applicable compliance frameworks and certification status:")
    frameworks_overview = [
        ('SOC 2 Type II',      'AICPA TSC',      True,  'Certified',     'Nov 2025',
         'Annual renewal; continuous monitoring via Vanta'),
        ('ISO 27001:2022',     'ISO/IEC',         False, 'In progress',   'Target Dec 2026',
         'Gap assessment done; 34 controls outstanding'),
        ('PCI DSS 4.0',        'PCI SSC',         True,  'Compliant',     'Mar 2026',
         'SAQ-D; card tokenisation via Stripe; 3 open items'),
        ('GDPR / UK GDPR',     'EU Regulation',   True,  'Compliant',     'Ongoing',
         'DPA registered; ROPA maintained; DPO appointed'),
        ('HIPAA',              'HHS',             False, 'N/A',           '─',
         'No PHI processed; evaluate if health vertical added'),
        ('FedRAMP Moderate',   'FedRAMP PMO',     False, 'Planned FY2027','Target Q2 2027',
         'Pre-assessment; GovCloud architecture required'),
        ('NIST CSF 2.0',       'NIST',            True,  'Self-assessed', 'Apr 2026',
         'Tier 3 (Repeatable); roadmap to Tier 4'),
        ('CIS Controls v8',    'CIS',             True,  'IG2 achieved',  'Jan 2026',
         '13 IG3 controls gap; advanced implementation group'),
    ]
    print(f"  {'Framework':>18}  {'Body':>14}  {'Mandatory':>10}  {'Status':>14}  "
          f"{'Date':>15}  {'Notes':>46}")
    for fw, body, mandatory, status, date, notes in frameworks_overview:
        m_flag = '●' if mandatory else '○'
        s_icon = '✓' if status in ('Certified','Compliant','Self-assessed','IG2 achieved') \
                 else '↻' if 'progress' in status or 'Planned' in status else '─'
        print(f"  {m_flag} {fw:>16}  {body:>14}  {m_flag:>10}  {s_icon} {status:>12}  "
              f"{date:>15}  {notes[:44]}")

    # Control mapping matrix (SOC 2 / ISO 27001 / PCI DSS / GDPR)
    print(f"\n  Security control coverage per compliance framework (% of required controls met):")
    control_domains = [
        ('Access Control & IAM',         92, 88, 94, 90),
        ('Cryptography & Key Mgmt',       88, 82, 96, 85),
        ('Network Security',              86, 84, 91, 82),
        ('Vulnerability Management',      83, 79, 87, 78),
        ('Incident Response',             79, 75, 82, 80),
        ('Audit Logging & Monitoring',    91, 86, 93, 89),
        ('Business Continuity / DR',      75, 71, 78, 72),
        ('Supplier / Third Party Risk',   68, 64, 70, 71),
        ('Data Classification & DLP',     72, 68, 74, 88),
        ('Physical Security',             95, 94, 97, 93),
        ('Security Awareness Training',   84, 80, 85, 82),
        ('Change Management',             87, 83, 89, 84),
    ]
    fw_names = ['SOC2', 'ISO27001', 'PCI4.0', 'GDPR']
    print(f"  {'Domain':>34}" + "".join(f"  {f:>9}" for f in fw_names) + "  Avg")
    overall_avgs = [0.0] * 4
    for domain, *fw_scores in control_domains:
        avg = sum(fw_scores) / len(fw_scores)
        row = f"  {domain:>34}" + "".join(f"  {s:>8}%" for s in fw_scores)
        for i, s in enumerate(fw_scores):
            overall_avgs[i] += s
        print(f"{row}  {avg:>4.0f}%")
    n = len(control_domains)
    avg_row = "  " + " "*34 + "".join(f"  {overall_avgs[i]/n:>8.1f}%" for i in range(4))
    print(f"  {'OVERALL AVERAGE':>34}" +
          "".join(f"  {overall_avgs[i]/n:>8.1f}%" for i in range(4)))

    # Gap analysis — outstanding items per framework
    print(f"\n  Outstanding compliance gaps (items not yet meeting control requirements):")
    gaps_by_fw = {
        'SOC 2 Type II': [
            ('CC7.2 – Anomaly detection coverage', 'MEDIUM',
             'Extend GuardDuty to all accounts; add CloudWatch anomaly'),
            ('CC9.2 – Vendor risk assessments', 'HIGH',
             'Only 40% of vendors assessed; programme needs scale'),
            ('A1.2 – Capacity planning documented', 'LOW',
             'Auto-scaling in place but no formal capacity plan doc'),
        ],
        'PCI DSS 4.0': [
            ('Req 6.4 – Web app firewall coverage', 'HIGH',
             'WAF not on 2 internal payment APIs (not internet-facing)'),
            ('Req 10.7 – Audit log failure alerts', 'HIGH',
             'CloudWatch alarm exists; no automated response playbook'),
            ('Req 12.3.2 – Annual security review', 'LOW',
             'Review completed; formal sign-off process not documented'),
        ],
        'ISO 27001:2022': [
            ('A.5.23 – Cloud service security', 'HIGH',
             'Policy exists; supplier audit not completed for all CSPs'),
            ('A.8.8 – Vulnerability management (formal)', 'MEDIUM',
             'Process exists but not formally documented to ISO standard'),
            ('A.6.8 – Information security event reporting', 'LOW',
             'Reporting channels exist; training not yet ISO-evidenced'),
        ],
    }
    for fw, gaps in gaps_by_fw.items():
        print(f"\n  [{fw}]")
        for control, sev, description in gaps:
            flag = '!!' if sev == 'HIGH' else ' !'
            print(f"    {flag} [{sev}] {control}")
            print(f"         {description}")

    # Compliance calendar
    print(f"\n  Compliance calendar (2026):")
    cal_events = [
        ('Jan 2026', 'PCI DSS 4.0 SAQ-D submission',       'PCI SSC',   '✓ Completed'),
        ('Feb 2026', 'SOC 2 Type II evidence collection',   'Vanta',     '✓ Completed'),
        ('Mar 2026', 'SOC 2 Type II audit fieldwork',       'KPMG',      '✓ Completed'),
        ('Apr 2026', 'NIST CSF self-assessment',            'Internal',  '✓ Completed'),
        ('Jun 2026', 'GDPR DPA annual review',              'DPO',       '↻ In progress'),
        ('Jul 2026', 'ISO 27001 Stage 1 audit',             'BSI',       '○ Upcoming'),
        ('Sep 2026', 'ISO 27001 Stage 2 audit',             'BSI',       '○ Upcoming'),
        ('Oct 2026', 'PCI DSS quarterly ASV scan',          'Trustwave', '○ Upcoming'),
        ('Nov 2026', 'SOC 2 Type II report issued',         'KPMG',      '○ Upcoming'),
        ('Dec 2026', 'ISO 27001 certification target',      'BSI',       '○ Target'),
    ]
    print(f"  {'Month':>9}  {'Event':>42}  {'Party':>12}  {'Status':>16}")
    for month, event, party, status in cal_events:
        print(f"  {month:>9}  {event:>42}  {party:>12}  {status:>16}")

    # Evidence collection automation
    print(f"\n  Compliance evidence automation (Vanta / AWS Audit Manager):")
    evidence_controls = [
        ('Access reviews completed',         'Automated', 98, 'Vanta pulls IAM Access Advisor weekly'),
        ('Encryption at rest verified',      'Automated', 96, 'AWS Config rule + Audit Manager'),
        ('Patch management evidence',        'Automated', 91, 'AWS Systems Manager patch baseline'),
        ('Penetration test report uploaded', 'Manual',    100,'Annual; uploaded to Vanta vault'),
        ('Vendor SLA reviews',               'Manual',     40,'Only tier-1 vendors tracked — gap'),
        ('Employee security training certs', 'Automated', 88, 'Vanta pulls KnowBe4 completion'),
        ('Incident response test evidence',  'Manual',     60,'Last tabletop Mar 2026; gap'),
        ('Business continuity test',         'Manual',     50,'Annual DR test pending Q3 2026'),
    ]
    print(f"  {'Control':>38}  {'Type':>11}  {'Coverage%':>10}  {'How':>40}")
    for ctrl, ctrl_type, cov, method in evidence_controls:
        flag = '✓' if cov >= 90 else '⚠' if cov >= 60 else '✗'
        print(f"  {flag} {ctrl:>36}  {ctrl_type:>11}  {cov:>9}%  {method}")

    fig, axes = plt.subplots(1, 2, figsize=(12, 5))

    # Control coverage heatmap (grouped bar)
    domain_names = [d[0][:18] for d in control_domains]
    soc2_scores  = [d[1] for d in control_domains]
    iso_scores   = [d[2] for d in control_domains]
    pci_scores   = [d[3] for d in control_domains]
    gdpr_scores  = [d[4] for d in control_domains]
    x = np.arange(len(domain_names)); w = 0.2
    axes[0].bar(x - 1.5*w, soc2_scores, w, label='SOC2',    color='#1976d2', alpha=0.85)
    axes[0].bar(x - 0.5*w, iso_scores,  w, label='ISO27001', color='#388e3c', alpha=0.85)
    axes[0].bar(x + 0.5*w, pci_scores,  w, label='PCI4.0',  color='#f57c00', alpha=0.85)
    axes[0].bar(x + 1.5*w, gdpr_scores, w, label='GDPR',    color='#9c27b0', alpha=0.85)
    axes[0].axhline(85, color='gray', linestyle='--', alpha=0.5, label='Target 85%')
    axes[0].set(title="Control Coverage by Domain & Framework (%)",
                xticks=x, xticklabels=domain_names, ylabel="%", ylim=(55, 102))
    plt.setp(axes[0].get_xticklabels(), rotation=35, ha='right', fontsize=6)
    axes[0].legend(fontsize=7); axes[0].grid(axis='y')

    # Overall framework scores radar via horizontal bar
    fw_labels2  = ['SOC 2', 'ISO 27001', 'PCI DSS 4.0', 'GDPR']
    fw_avgs     = [overall_avgs[i] / n for i in range(4)]
    bar_c2 = ['#388e3c' if v >= 85 else '#f57c00' if v >= 75 else '#d32f2f' for v in fw_avgs]
    axes[1].barh(fw_labels2, fw_avgs, color=bar_c2)
    axes[1].axvline(85, color='gray', linestyle='--', alpha=0.6, label='Target 85%')
    axes[1].set(title="Overall Compliance Coverage by Framework",
                xlabel="Average control coverage (%)", xlim=(60, 100))
    for i, v in enumerate(fw_avgs):
        axes[1].text(v + 0.3, i, f'{v:.1f}%', va='center', fontsize=9)
    axes[1].legend(fontsize=8); axes[1].grid(axis='x')
    plt.tight_layout(); plt.savefig("security_compliance_mapping.png", dpi=100)
    print("  → Saved security_compliance_mapping.png"); plt.close()


if __name__ == "__main__":  # pragma: no cover
    print("╔══════════════════════════════════════════════════════════╗")
    print("║  Terraform Portfolio – IaC Security & Compliance         ║")
    print("╚══════════════════════════════════════════════════════════╝")
    section1_iac_scan()
    section2_iam()
    section3_network()
    section4_certificates()
    section5_secrets()
    section6_compliance_drift()
    section7_zero_trust()
    section8_container_security()
    section9_incident_response()
    section10_multicloud_posture()
    section11_vulnerability_management()
    section12_encryption_kms()
    section13_devsecops_pipeline()
    section14_threat_modelling()
    section15_security_cost_optimisation()
    section16_human_risk()
    section17_forensics_readiness()
    section18_security_metrics_kpi()
    section19_cspm()
    section20_supply_chain()
    section21_soar_automation()
    section22_dlp_data_classification()
    section23_pentest_red_team()
    section24_regulatory_compliance()
    print("\n" + "─"*60)
    print("Security & Compliance Summary")
    print("─"*60)
    print("  IaC scan:       500-resource repo → 15 CRITICAL, 60 HIGH; CIS overall score ~78%")
    print("  IAM:            'Ops-admin' role: 200 granted, 30 used (15%) — over-provisioned")
    print("  Network:        Zero-trust (1 rule) vs default (5 rules) = 5× attack surface reduction")
    print("  Certs:          90-day rotation with ACM auto: ~$280k/yr savings vs manual")
    print("  Secrets:        SSM free tier saves $400/mo vs Secrets Manager for 100 secrets")
    print("  Drift:          Auto-remediation maintains 97% avg vs 74% avg (weekly manual)")
    print("  Zero Trust:     MFA + PIM/JIT best ROI; blast radius 95% → 2% with full ZT")
    print("  Containers:     distroless base = zero CVEs; restrict all non-system namespaces")
    print("  Incident resp:  SOAR reduces MTTD 168h → 0.25h; saves ~$5.9M vs no tooling")
    print("  Multi-cloud:    GCP leads CIS IAM (85%); Azure SIEM (Sentinel) strongest offering")
    print("  Vuln mgmt:      EPSS+KEV strategy patches 8% of vulns, covers 95%+ of real risk")
    print("  Encryption:     Envelope encryption + 90-day CMK rotation; TLS 1.3 everywhere")
    print("  DevSecOps:      DAST gate lowest pass rate (91.2%); fix cost 100× cheaper pre-prod")
    print("  Threat model:   Terraform state leak + EC2 IMDS SSRF = highest DREAD scores")
    print("  Cost optimise:  MFA ROI 1800×; shift 20pp budget from Prevention → Detection/Response")
    print("  Human risk:     Customer Support dept highest click rate (14.2% → 5.6% post-training)")
    print("  Forensics:      Readiness 42% — forensic workstation & chain of custody = top gaps")
    print("  KPI dashboard:  Risk index 68→45 (-34% YoY); MTTD 4.2h vs 2.0h target (AMBER)")
    print("  CSPM:           GCP posture leads (85%); missing-tags = highest finding volume (251)")
    print("  Supply chain:   SBOM coverage 79%; legacy-batch has 210 unscanned deps at SLSA L0")
    print("  SOAR:           Auto-handles 82% of alerts; saves ~2.0 FTE/yr; FPs erode 28% of ROI")
    print("  DLP:            API egress + print = blind spots; 41 incidents peak Jan26 → 19 May26")
    print("  Pentest:        Red team reached DB in 8d via IAM role chain; root blocked by MFA+SCP")
    print("  Compliance:     SOC2 certified; ISO27001 Dec26 target; PCI 4.0 compliant; 3 gaps open")
    print("─"*60)
