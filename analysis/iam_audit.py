"""
IAM Audit Analysis — Multi-Cloud Platform

Sections:
  1. Privilege distribution (IAM roles by permission level)
  2. Stale credentials / unused access keys (age histogram)
  3. Over-privileged roles: granted vs used permissions ratio
  4. Cross-account trust surface (who can assume what)
  5. MFA adoption rate by user group
  6. Service account / workload identity risk heatmap

Output: iam_audit.png
"""

import numpy as np
import matplotlib.pyplot as plt
import matplotlib.patches as mpatches
from matplotlib.gridspec import GridSpec

rng = np.random.RandomState(42)

GROUPS    = ["admins", "developers", "read-only", "ci-cd", "data-analysts", "security"]
CLOUDS    = ["AWS", "Azure", "GCP"]
SERVICES  = ["Lambda", "EC2", "EKS", "RDS", "S3", "CloudFront", "SQS", "Secrets Mgr"]


# ─────────────────────────────────────────────────────────────
# Section 1: Privilege Distribution
# ─────────────────────────────────────────────────────────────
def section1_privilege_distribution(ax: plt.Axes) -> None:
    """Stacked bar: privilege levels per cloud per environment."""
    print("Section 1: Privilege Distribution")

    envs   = ["dev", "staging", "prod"]
    levels = {
        "Admin":     rng.randint(2,  8,  len(envs)),
        "PowerUser": rng.randint(5,  15, len(envs)),
        "ReadWrite": rng.randint(10, 30, len(envs)),
        "ReadOnly":  rng.randint(20, 50, len(envs)),
    }
    colors = ["#E85C4C", "#F5A623", "#4C9BE8", "#59B86C"]

    x      = np.arange(len(envs))
    bottom = np.zeros(len(envs))
    for (level, counts), color in zip(levels.items(), colors):
        ax.bar(x, counts, bottom=bottom, color=color, label=level, width=0.5)
        bottom += counts
        for i, (cnt, env) in enumerate(zip(counts, envs)):
            print(f"  {env:10s}  {level:12s}  {cnt} roles")

    ax.set_xticks(x)
    ax.set_xticklabels(envs)
    ax.set_ylabel("Number of IAM Roles / Principals")
    ax.set_title("IAM Privilege Distribution by Environment", fontsize=10, fontweight="bold")
    ax.legend(fontsize=7, loc="upper right")


# ─────────────────────────────────────────────────────────────
# Section 2: Stale Credentials (Access Key Age)
# ─────────────────────────────────────────────────────────────
def section2_stale_credentials(ax: plt.Axes) -> None:
    """Histogram of access key age in days with rotation thresholds."""
    print("\nSection 2: Stale Access Key Analysis")

    # Simulate key age distribution — mix of fresh and stale
    fresh  = rng.uniform(0,  90,  40)
    stale  = rng.uniform(91, 365, 25)
    ancient= rng.uniform(366, 730, 8)
    ages   = np.concatenate([fresh, stale, ancient])

    ax.hist(ages, bins=30, color="#4C9BE8", alpha=0.8, edgecolor="white")
    ax.axvline(90,  color="orange", linestyle="--", linewidth=2, label="90-day rotation (recommended)")
    ax.axvline(365, color="red",    linestyle="--", linewidth=2, label="365-day (critical)")
    ax.fill_betweenx([0, 20], 90,  365, alpha=0.08, color="orange")
    ax.fill_betweenx([0, 20], 365, 730, alpha=0.12, color="red")

    stale_count  = (ages > 90).sum()
    critical_count = (ages > 365).sum()
    print(f"  Total keys: {len(ages)}")
    print(f"  Stale (>90d): {stale_count}  ({stale_count/len(ages)*100:.0f}%)")
    print(f"  Critical (>365d): {critical_count}  ({critical_count/len(ages)*100:.0f}%)")

    ax.set_xlabel("Key Age (days)")
    ax.set_ylabel("Count")
    ax.set_title("Access Key Age Distribution", fontsize=10, fontweight="bold")
    ax.legend(fontsize=7)


# ─────────────────────────────────────────────────────────────
# Section 3: Granted vs Actually Used Permissions
# ─────────────────────────────────────────────────────────────
def section3_overprivileged_roles(ax: plt.Axes) -> None:
    """Scatter: granted actions vs last-30d used actions — over-privilege quadrant."""
    print("\nSection 3: Over-Privileged Role Analysis")

    roles = [
        "lambda-exec", "ecs-task", "eks-node", "rds-monitoring",
        "ci-deploy",   "data-lake-read", "admin-break-glass",
        "billing-read","s3-backup", "cross-account-auditor",
    ]
    granted = rng.randint(10, 300, len(roles))
    used    = np.minimum(granted, rng.randint(2, 80, len(roles)))

    utilization = used / granted
    colors = ["#E85C4C" if u < 0.2 else "#F5A623" if u < 0.5 else "#59B86C"
              for u in utilization]

    ax.scatter(granted, used, s=100, c=colors, zorder=3, alpha=0.85)
    # Diagonal = perfectly sized
    m = granted.max()
    ax.plot([0, m], [0, m], "k--", alpha=0.3, linewidth=1, label="Perfectly sized")
    # 20% usage line
    ax.plot([0, m], [0, m * 0.2], color="orange", linestyle=":", linewidth=1, alpha=0.6)

    for i, role in enumerate(roles):
        ax.annotate(role, (granted[i], used[i]),
                    textcoords="offset points", xytext=(4, 2), fontsize=6.5)
        print(f"  {role:25s}  granted={granted[i]:3d}  used={used[i]:3d}  util={utilization[i]*100:.0f}%")

    red_patch    = mpatches.Patch(color="#E85C4C", label="< 20% utilised (critical)")
    orange_patch = mpatches.Patch(color="#F5A623", label="20–50% utilised (warning)")
    green_patch  = mpatches.Patch(color="#59B86C", label="> 50% utilised (healthy)")
    ax.legend(handles=[red_patch, orange_patch, green_patch], fontsize=7)
    ax.set_xlabel("Granted Actions (IAM policy)")
    ax.set_ylabel("Used Actions (last 30 days)")
    ax.set_title("Granted vs Used IAM Permissions", fontsize=10, fontweight="bold")


# ─────────────────────────────────────────────────────────────
# Section 4: Cross-Account Trust Surface
# ─────────────────────────────────────────────────────────────
def section4_cross_account_trust(ax: plt.Axes) -> None:
    """Heatmap: which accounts can assume roles in which target accounts."""
    print("\nSection 4: Cross-Account Trust Surface")

    accounts = ["prod", "staging", "dev", "security", "logging", "shared-services"]
    # 1 = trust exists, 0 = no trust
    trust = rng.choice([0, 1], size=(len(accounts), len(accounts)),
                        p=[0.65, 0.35])
    np.fill_diagonal(trust, 0)   # same-account trust always exists, not shown

    im = ax.imshow(trust, cmap="RdYlGn", vmin=0, vmax=1, aspect="auto")
    ax.set_xticks(range(len(accounts)))
    ax.set_yticks(range(len(accounts)))
    ax.set_xticklabels(accounts, rotation=35, ha="right", fontsize=8)
    ax.set_yticklabels(accounts, fontsize=8)
    ax.set_xlabel("Target Account (role exists here)")
    ax.set_ylabel("Source Account (can assume)")
    ax.set_title("Cross-Account Role Trust Matrix", fontsize=10, fontweight="bold")

    total_trusts = trust.sum()
    print(f"  Total cross-account trusts: {total_trusts}")
    for src_idx, src in enumerate(accounts):
        targets = [accounts[j] for j in range(len(accounts)) if trust[src_idx, j]]
        if targets:
            print(f"  {src:20s} → {', '.join(targets)}")

    for i in range(len(accounts)):
        for j in range(len(accounts)):
            if trust[i, j]:
                ax.text(j, i, "✓", ha="center", va="center", fontsize=9, color="white")


# ─────────────────────────────────────────────────────────────
# Section 5: MFA Adoption Rate
# ─────────────────────────────────────────────────────────────
def section5_mfa_adoption(ax: plt.Axes) -> None:
    """Grouped bar: MFA-enabled vs MFA-disabled users per group."""
    print("\nSection 5: MFA Adoption Rate by Group")

    total_users = rng.randint(5, 30, len(GROUPS))
    mfa_pct     = rng.uniform(0.5, 1.0, len(GROUPS))
    mfa_pct[GROUPS.index("admins")]   = 1.0    # admins must have MFA
    mfa_pct[GROUPS.index("read-only")]= 0.55   # simulate low adoption

    mfa_enabled  = (total_users * mfa_pct).astype(int)
    mfa_disabled = total_users - mfa_enabled

    x = np.arange(len(GROUPS))
    ax.bar(x - 0.2, mfa_enabled,  width=0.38, color="#59B86C", label="MFA enabled")
    ax.bar(x + 0.2, mfa_disabled, width=0.38, color="#E85C4C", label="MFA disabled")

    for i, (grp, total, enabled) in enumerate(zip(GROUPS, total_users, mfa_enabled)):
        pct = enabled / total * 100
        ax.text(i, max(mfa_enabled[i], mfa_disabled[i]) + 0.3, f"{pct:.0f}%",
                ha="center", fontsize=7)
        print(f"  {grp:15s}  {enabled}/{total} MFA ({pct:.0f}%)")

    ax.set_xticks(x)
    ax.set_xticklabels(GROUPS, rotation=20, ha="right", fontsize=8)
    ax.set_ylabel("Users")
    ax.set_title("MFA Adoption Rate by User Group", fontsize=10, fontweight="bold")
    ax.legend(fontsize=7)


# ─────────────────────────────────────────────────────────────
# Section 6: Workload Identity Risk Heatmap
# ─────────────────────────────────────────────────────────────
def section6_workload_risk(ax: plt.Axes) -> None:
    """Heatmap: risk score per service × risk dimension."""
    print("\nSection 6: Workload Identity Risk Heatmap")

    risk_dims = ["Scope\n(blast radius)", "Freshness\n(credential age)", "Rotation\n(automated)",
                 "Least\nPrivilege", "Audit\nLogging"]

    # Risk scores 1–5 (5 = high risk)
    risk = rng.randint(1, 6, (len(SERVICES), len(risk_dims)))

    im = ax.imshow(risk, cmap="RdYlGn_r", vmin=1, vmax=5, aspect="auto")
    plt.colorbar(im, ax=ax, label="Risk (1=low, 5=high)")

    ax.set_xticks(range(len(risk_dims)))
    ax.set_yticks(range(len(SERVICES)))
    ax.set_xticklabels(risk_dims, fontsize=7)
    ax.set_yticklabels(SERVICES, fontsize=8)
    ax.set_title("Workload Identity Risk Heatmap", fontsize=10, fontweight="bold")

    for i in range(len(SERVICES)):
        for j in range(len(risk_dims)):
            ax.text(j, i, str(risk[i, j]), ha="center", va="center",
                    fontsize=8, color="white" if risk[i, j] >= 4 else "black")
        avg = risk[i].mean()
        print(f"  {SERVICES[i]:15s}  avg risk={avg:.1f}")


# ─────────────────────────────────────────────────────────────
# Main
# ─────────────────────────────────────────────────────────────
def plot_all() -> None:
    fig = plt.figure(figsize=(20, 22))
    gs  = GridSpec(3, 2, figure=fig, hspace=0.50, wspace=0.35)

    section1_privilege_distribution(fig.add_subplot(gs[0, 0]))
    section2_stale_credentials(fig.add_subplot(gs[0, 1]))
    section3_overprivileged_roles(fig.add_subplot(gs[1, 0]))
    section4_cross_account_trust(fig.add_subplot(gs[1, 1]))
    section5_mfa_adoption(fig.add_subplot(gs[2, 0]))
    section6_workload_risk(fig.add_subplot(gs[2, 1]))

    fig.suptitle("IAM Audit Analysis — Multi-Cloud Platform",
                 fontsize=14, fontweight="bold", y=0.98)
    plt.savefig("iam_audit.png", dpi=150, bbox_inches="tight")
    print("\nSaved: iam_audit.png")
    plt.close(fig)


if __name__ == "__main__":
    plot_all()
