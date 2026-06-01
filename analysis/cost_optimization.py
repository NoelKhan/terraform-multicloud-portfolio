#!/usr/bin/env python3
"""
cost_optimization.py
=====================
Cloud cost optimisation analysis across six dimensions:

  Section 1 – Idle & underutilised resource detection (CPU < 5% threshold)
  Section 2 – Savings Plans vs On-Demand breakeven over 36 months
  Section 3 – Spot / Preemptible workload opportunity sizing
  Section 4 – Storage tier rightsizing (Hot → Cool → Archive migration savings)
  Section 5 – Tag compliance and cost-attribution gap analysis
  Section 6 – Multi-cloud waste heatmap (service category × cloud provider)

Run: python analysis/cost_optimization.py
Output: cost_optimization.png
"""

import numpy as np
import matplotlib.pyplot as plt
import matplotlib.patches as mpatches
from matplotlib.gridspec import GridSpec
from matplotlib.colors import LinearSegmentedColormap
import warnings

warnings.filterwarnings("ignore")

rng = np.random.RandomState(42)

CLOUD_COLORS = {"AWS": "#FF9900", "Azure": "#0078D4", "GCP": "#4285F4"}
CLOUDS = list(CLOUD_COLORS.keys())

# ═══════════════════════════════════════════════════════════════
# Section 1 – Idle resource detection
# ═══════════════════════════════════════════════════════════════

def section1_idle_resources():
    print("=" * 60)
    print("SECTION 1: Idle & Underutilised Resource Detection")
    print("=" * 60)

    # Simulate 14-day average CPU utilisation for 80 instances across 3 clouds
    n_instances = 80
    instance_ids   = [f"i-{rng.randint(100000,999999)}" for _ in range(n_instances)]
    clouds_per_inst = rng.choice(CLOUDS, size=n_instances)

    # CPU: skewed distribution — many instances barely used
    cpu_util = np.concatenate([
        rng.beta(1.2, 9, 50) * 100,   # majority underutilised (0–25%)
        rng.beta(4, 4, 30)   * 100,   # minority moderate (25–75%)
    ])
    rng.shuffle(cpu_util)

    # Hourly cost (USD) per instance
    hourly_cost = rng.uniform(0.04, 0.50, n_instances)
    monthly_cost = hourly_cost * 730

    idle_threshold = 5.0    # < 5% CPU = idle
    low_threshold  = 20.0   # < 20% CPU = underutilised

    idle_mask = cpu_util < idle_threshold
    low_mask  = (cpu_util >= idle_threshold) & (cpu_util < low_threshold)

    idle_monthly_waste  = monthly_cost[idle_mask].sum()
    low_monthly_waste   = monthly_cost[low_mask].sum() * 0.50   # 50% overprovisioned
    total_monthly       = monthly_cost.sum()

    print(f"\n  Instances analysed: {n_instances}")
    print(f"  Idle (CPU < {idle_threshold:.0f}%):          {idle_mask.sum()} instances — "
          f"${idle_monthly_waste:,.0f}/mo waste")
    print(f"  Underutilised (CPU {idle_threshold:.0f}–{low_threshold:.0f}%): {low_mask.sum()} instances — "
          f"~${low_monthly_waste:,.0f}/mo overprovisioning")
    print(f"  Total monthly spend:          ${total_monthly:,.0f}")
    print(f"  Recoverable savings:          ${idle_monthly_waste + low_monthly_waste:,.0f}/mo "
          f"({(idle_monthly_waste + low_monthly_waste) / total_monthly:.1%})")
    print(f"\n  Annualised savings opportunity: ${(idle_monthly_waste + low_monthly_waste) * 12:,.0f}")

    return cpu_util, monthly_cost, idle_mask, low_mask, clouds_per_inst


# ═══════════════════════════════════════════════════════════════
# Section 2 – Savings Plans breakeven
# ═══════════════════════════════════════════════════════════════

def section2_savings_plans():
    print("\n" + "=" * 60)
    print("SECTION 2: Savings Plans / CUD Breakeven (36-month)")
    print("=" * 60)

    months = np.arange(1, 37)

    # Monthly on-demand baseline with 8% YoY growth assumption
    baseline_monthly_od = 8_500   # USD/month start
    growth_rate_monthly = (1.08 ** (1/12)) - 1
    od_monthly = baseline_monthly_od * (1 + growth_rate_monthly) ** (months - 1)

    # Savings Plan: commit to 1yr at 30% discount; renew at month 13 and 25
    sp_discount = 0.30
    sp_monthly  = od_monthly * (1 - sp_discount)

    od_cumulative = np.cumsum(od_monthly)
    sp_cumulative = np.cumsum(sp_monthly)

    savings_36m = od_cumulative[-1] - sp_cumulative[-1]

    print(f"\n  Baseline monthly spend:        ${baseline_monthly_od:,.0f}")
    print(f"  YoY growth assumption:          8%")
    print(f"  Savings Plan discount:          {sp_discount:.0%}")
    print(f"  36-month on-demand total:       ${od_cumulative[-1]:,.0f}")
    print(f"  36-month Savings Plan total:    ${sp_cumulative[-1]:,.0f}")
    print(f"  Total savings:                  ${savings_36m:,.0f} ({savings_36m/od_cumulative[-1]:.1%})")

    # Upfront commitment vs. pay-as-you-go flavours
    plans = {
        "No Upfront (30% off)":  {"discount": 0.30, "upfront_factor": 0.0},
        "Partial Upfront (35% off)": {"discount": 0.35, "upfront_factor": 0.5},
        "All Upfront (40% off)":  {"discount": 0.40, "upfront_factor": 1.0},
    }
    print("\n  Commitment flavour comparison (36 months):")
    for plan, p in plans.items():
        monthly_eff = od_monthly * (1 - p["discount"])
        upfront = monthly_eff[0] * 12 * p["upfront_factor"]
        total = np.sum(monthly_eff) + upfront
        saved = od_cumulative[-1] - total
        print(f"    {plan:<35} total ${total:,.0f}  save ${saved:,.0f}")

    return months, od_cumulative, sp_cumulative


# ═══════════════════════════════════════════════════════════════
# Section 3 – Spot / Preemptible opportunity
# ═══════════════════════════════════════════════════════════════

def section3_spot_opportunity():
    print("\n" + "=" * 60)
    print("SECTION 3: Spot / Preemptible Workload Opportunity")
    print("=" * 60)

    # Workload categories and their spot suitability
    workloads = {
        "Batch ETL":         {"spot_eligible": True,  "pct_of_fleet": 0.15, "od_hourly": 0.20},
        "ML Training":       {"spot_eligible": True,  "pct_of_fleet": 0.10, "od_hourly": 1.50},
        "CI/CD Runners":     {"spot_eligible": True,  "pct_of_fleet": 0.12, "od_hourly": 0.12},
        "Dev Environments":  {"spot_eligible": True,  "pct_of_fleet": 0.20, "od_hourly": 0.096},
        "API Servers":       {"spot_eligible": False, "pct_of_fleet": 0.25, "od_hourly": 0.192},
        "Stateful DBs":      {"spot_eligible": False, "pct_of_fleet": 0.10, "od_hourly": 0.35},
        "Cache (Redis)":     {"spot_eligible": False, "pct_of_fleet": 0.08, "od_hourly": 0.08},
    }

    total_fleet_units = 100   # normalised
    spot_discount = 0.72      # AWS spot ~70% off on average for batch workloads

    total_od_monthly = 0
    total_spot_monthly = 0

    print(f"\n  {'Workload':<22} {'Spot?':<6} {'Fleet%':>6} {'OD $/mo':>10} {'Spot $/mo':>10}")
    print("  " + "-" * 60)
    for wl, cfg in workloads.items():
        units     = total_fleet_units * cfg["pct_of_fleet"]
        od_mo     = units * cfg["od_hourly"] * 730
        spot_mo   = od_mo * (1 - spot_discount) if cfg["spot_eligible"] else od_mo
        total_od_monthly   += od_mo
        total_spot_monthly += spot_mo
        print(f"  {wl:<22} {'✓' if cfg['spot_eligible'] else '✗':<6} "
              f"{cfg['pct_of_fleet']:>5.0%} ${od_mo:>9,.0f} ${spot_mo:>9,.0f}")

    savings_monthly = total_od_monthly - total_spot_monthly
    print(f"  {'TOTAL':<22}       {'100%':>6} ${total_od_monthly:>9,.0f} ${total_spot_monthly:>9,.0f}")
    print(f"\n  Monthly spot savings: ${savings_monthly:,.0f} ({savings_monthly/total_od_monthly:.1%})")
    print(f"  Annual spot savings:  ${savings_monthly * 12:,.0f}")

    wl_names = list(workloads.keys())
    od_values   = [total_fleet_units * v["pct_of_fleet"] * v["od_hourly"] * 730 for v in workloads.values()]
    spot_values = [od * (1 - spot_discount) if workloads[n]["spot_eligible"] else od
                   for n, od in zip(wl_names, od_values)]

    return wl_names, od_values, spot_values


# ═══════════════════════════════════════════════════════════════
# Section 4 – Storage tier rightsizing
# ═══════════════════════════════════════════════════════════════

def section4_storage_tiers():
    print("\n" + "=" * 60)
    print("SECTION 4: Storage Tier Rightsizing")
    print("=" * 60)

    # Storage volumes (TB) by access pattern
    data_buckets = {
        "App Logs (write-heavy)":   {"tb": 8,   "access_days": 2,   "current": "Hot",    "recommended": "Cool"},
        "Backups (weekly restore)": {"tb": 25,  "access_days": 180, "current": "Hot",    "recommended": "Archive"},
        "ML Datasets (monthly)":    {"tb": 40,  "access_days": 60,  "current": "Hot",    "recommended": "Cool"},
        "Audit Logs (7yr retain)":  {"tb": 15,  "access_days": 365, "current": "Cool",   "recommended": "Archive"},
        "Active App Data":          {"tb": 5,   "access_days": 1,   "current": "Hot",    "recommended": "Hot"},
        "Old Reports (never read)": {"tb": 12,  "access_days": 730, "current": "Hot",    "recommended": "Archive"},
    }

    # AWS S3 pricing (USD/GB/month)
    tier_prices = {"Hot": 0.023, "Cool": 0.0125, "Archive": 0.004}

    total_current = 0.0
    total_optimal = 0.0

    print(f"\n  {'Dataset':<30} {'TB':>4} {'Current':>8} {'Optimal':>8} {'$/mo Now':>10} {'$/mo Opt':>10}")
    print("  " + "-" * 75)
    for name, cfg in data_buckets.items():
        gb = cfg["tb"] * 1024
        current_cost = gb * tier_prices[cfg["current"]]
        optimal_cost = gb * tier_prices[cfg["recommended"]]
        total_current += current_cost
        total_optimal += optimal_cost
        print(f"  {name:<30} {cfg['tb']:>4}  {cfg['current']:>8} {cfg['recommended']:>8} "
              f"${current_cost:>9,.0f} ${optimal_cost:>9,.0f}")

    savings = total_current - total_optimal
    print(f"\n  {'TOTAL':<30}         {'':>8}         {'':>8} ${total_current:>9,.0f} ${total_optimal:>9,.0f}")
    print(f"  Monthly savings from tiering: ${savings:,.0f} ({savings/total_current:.1%})")
    print(f"  Annual savings:               ${savings * 12:,.0f}")

    names  = list(data_buckets.keys())
    curr_c = [data_buckets[n]["tb"] * 1024 * tier_prices[data_buckets[n]["current"]] for n in names]
    opt_c  = [data_buckets[n]["tb"] * 1024 * tier_prices[data_buckets[n]["recommended"]] for n in names]

    return names, curr_c, opt_c


# ═══════════════════════════════════════════════════════════════
# Section 5 – Tag compliance
# ═══════════════════════════════════════════════════════════════

def section5_tag_compliance():
    print("\n" + "=" * 60)
    print("SECTION 5: Tag Compliance & Cost Attribution Gap")
    print("=" * 60)

    required_tags = ["environment", "team", "project", "cost-centre", "owner"]
    services = ["EC2", "RDS", "S3", "Lambda", "EKS Node", "ElastiCache", "ALB", "CloudFront"]

    # Simulate tag compliance percentages per service per tag
    compliance = rng.uniform(0.3, 1.0, (len(services), len(required_tags)))
    # EC2 is generally well-tagged; Lambda and S3 often miss cost-centre
    compliance[0] = rng.uniform(0.85, 1.0, len(required_tags))     # EC2
    compliance[2, 3] = rng.uniform(0.1, 0.4)                       # S3 cost-centre
    compliance[3, 3] = rng.uniform(0.1, 0.3)                       # Lambda cost-centre
    compliance[3, 4] = rng.uniform(0.2, 0.5)                       # Lambda owner

    overall_compliance = compliance.mean()
    unattributed_spend_pct = 1.0 - overall_compliance

    print(f"\n  Required tags: {', '.join(required_tags)}")
    print(f"  Overall compliance: {overall_compliance:.1%}")
    print(f"  Estimated unattributable spend: {unattributed_spend_pct:.1%}")
    print(f"\n  Per-service compliance:")
    for svc, row in zip(services, compliance):
        worst_tag = required_tags[row.argmin()]
        print(f"    {svc:<15} {row.mean():.0%}  (worst: {worst_tag} @ {row.min():.0%})")

    return services, required_tags, compliance


# ═══════════════════════════════════════════════════════════════
# Section 6 – Waste heatmap
# ═══════════════════════════════════════════════════════════════

def section6_waste_heatmap():
    print("\n" + "=" * 60)
    print("SECTION 6: Multi-Cloud Waste Heatmap")
    print("=" * 60)

    categories = ["Compute", "Storage", "Network", "Database", "Serverless", "AI/ML"]

    # Waste percentage (0–40%) per category per cloud
    waste_pct = np.array([
        [22, 15, 8,  18, 12, 30],   # AWS
        [18, 20, 10, 22, 8,  25],   # Azure
        [15, 12, 6,  16, 10, 35],   # GCP
    ], dtype=float)

    # Hypothetical monthly spend per category per cloud (USD)
    spend = np.array([
        [12000, 3500, 1800, 5000, 900,  2500],   # AWS
        [8000,  4000, 2200, 4500, 600,  1500],   # Azure
        [7000,  2800, 1500, 3000, 1100, 4000],   # GCP
    ], dtype=float)

    waste_usd = spend * waste_pct / 100

    print(f"\n  Monthly waste by cloud (USD):")
    for cloud, row in zip(CLOUDS, waste_usd):
        print(f"    {cloud:<6} total ${row.sum():,.0f}  "
              + "  ".join(f"{cat}: ${v:,.0f}" for cat, v in zip(categories, row)))

    total_waste = waste_usd.sum()
    total_spend = spend.sum()
    print(f"\n  Total monthly waste: ${total_waste:,.0f} / ${total_spend:,.0f} "
          f"({total_waste/total_spend:.1%})")
    print(f"  Annual waste:        ${total_waste * 12:,.0f}")

    return categories, waste_pct, waste_usd


# ═══════════════════════════════════════════════════════════════
# Plot All
# ═══════════════════════════════════════════════════════════════

def plot_all():
    cpu_util, monthly_cost, idle_mask, low_mask, clouds_inst = section1_idle_resources()
    months, od_cum, sp_cum                                   = section2_savings_plans()
    wl_names, od_vals, spot_vals                             = section3_spot_opportunity()
    stor_names, curr_c, opt_c                                = section4_storage_tiers()
    services, req_tags, compliance                           = section5_tag_compliance()
    categories, waste_pct, waste_usd                         = section6_waste_heatmap()

    fig = plt.figure(figsize=(22, 28))
    fig.suptitle(
        "Cloud Cost Optimisation Analysis",
        fontsize=17, fontweight="bold", y=0.99
    )
    gs = GridSpec(3, 2, figure=fig, hspace=0.46, wspace=0.35)

    # ── Panel 1: Instance CPU utilisation scatter ────────────
    ax1 = fig.add_subplot(gs[0, 0])
    cloud_c = [CLOUD_COLORS[c] for c in clouds_inst]
    scatter = ax1.scatter(range(len(cpu_util)), np.sort(cpu_util)[::-1],
                          c=[cloud_c[i] for i in np.argsort(cpu_util)[::-1]],
                          s=25, alpha=0.7)
    ax1.axhline(5,  color="red",    linestyle="--", linewidth=1.2, label="Idle threshold (5%)")
    ax1.axhline(20, color="orange", linestyle="--", linewidth=1.2, label="Under-util threshold (20%)")
    ax1.fill_between(range(len(cpu_util)), 0, 5,  alpha=0.06, color="red")
    ax1.fill_between(range(len(cpu_util)), 5, 20, alpha=0.05, color="orange")
    patches = [mpatches.Patch(color=c, label=cl) for cl, c in CLOUD_COLORS.items()]
    ax1.legend(handles=patches + [
        plt.Line2D([0], [0], color="red",    linestyle="--", label="Idle <5%"),
        plt.Line2D([0], [0], color="orange", linestyle="--", label="Low <20%"),
    ], fontsize=7, ncol=2)
    ax1.set_title("§1 Instance CPU Utilisation (sorted)", fontsize=11, fontweight="bold")
    ax1.set_xlabel("Instance rank")
    ax1.set_ylabel("14-day avg CPU (%)")
    ax1.grid(True, alpha=0.3)

    # ── Panel 2: Savings Plans cumulative cost ───────────────
    ax2 = fig.add_subplot(gs[0, 1])
    ax2.plot(months, od_cum / 1000, "r-",  linewidth=2.5, label="On-Demand")
    ax2.plot(months, sp_cum / 1000, "g-",  linewidth=2.5, label="Savings Plan (30% off)")
    ax2.fill_between(months, sp_cum / 1000, od_cum / 1000,
                     alpha=0.15, color="green", label=f"Savings ${(od_cum[-1]-sp_cum[-1])/1000:,.0f}k")
    ax2.axvline(12, color="grey", linestyle=":", linewidth=0.8)
    ax2.axvline(24, color="grey", linestyle=":", linewidth=0.8)
    ax2.set_title("§2 Savings Plans Breakeven (36-month)", fontsize=11, fontweight="bold")
    ax2.set_xlabel("Month")
    ax2.set_ylabel("Cumulative cost (USD k)")
    ax2.legend(fontsize=8)
    ax2.grid(True, alpha=0.3)

    # ── Panel 3: Spot opportunity bar chart ──────────────────
    ax3 = fig.add_subplot(gs[1, 0])
    x     = np.arange(len(wl_names))
    width = 0.38
    bars1 = ax3.bar(x - width/2, od_vals,   width, label="On-Demand", color="#e74c3c", alpha=0.85)
    bars2 = ax3.bar(x + width/2, spot_vals, width, label="With Spot",  color="#2ecc71", alpha=0.85)
    ax3.set_xticks(x)
    ax3.set_xticklabels(wl_names, rotation=35, ha="right", fontsize=8)
    ax3.set_title("§3 Spot / Preemptible Opportunity ($/mo)", fontsize=11, fontweight="bold")
    ax3.set_ylabel("Monthly cost (USD)")
    ax3.legend(fontsize=8)
    ax3.grid(True, axis="y", alpha=0.3)

    # ── Panel 4: Storage tier savings ────────────────────────
    ax4 = fig.add_subplot(gs[1, 1])
    y  = np.arange(len(stor_names))
    ax4.barh(y + 0.2,  curr_c, height=0.38, label="Current tier",  color="#e74c3c", alpha=0.8)
    ax4.barh(y - 0.2,  opt_c,  height=0.38, label="Optimal tier",  color="#3498db", alpha=0.8)
    ax4.set_yticks(y)
    ax4.set_yticklabels([n[:28] for n in stor_names], fontsize=8)
    ax4.set_title("§4 Storage Tier Rightsizing ($/mo)", fontsize=11, fontweight="bold")
    ax4.set_xlabel("Monthly cost (USD)")
    ax4.legend(fontsize=8)
    ax4.grid(True, axis="x", alpha=0.3)

    # ── Panel 5: Tag compliance heatmap ─────────────────────
    ax5 = fig.add_subplot(gs[2, 0])
    cmap = LinearSegmentedColormap.from_list("compliance", ["#e74c3c", "#f39c12", "#2ecc71"])
    im = ax5.imshow(compliance, cmap=cmap, vmin=0, vmax=1, aspect="auto")
    ax5.set_xticks(range(len(req_tags)))
    ax5.set_xticklabels(req_tags, rotation=30, ha="right", fontsize=8)
    ax5.set_yticks(range(len(services)))
    ax5.set_yticklabels(services, fontsize=8)
    plt.colorbar(im, ax=ax5, label="Tag compliance %", fraction=0.046, pad=0.04)
    for i in range(len(services)):
        for j in range(len(req_tags)):
            ax5.text(j, i, f"{compliance[i,j]:.0%}",
                     ha="center", va="center", fontsize=7,
                     color="white" if compliance[i,j] < 0.6 else "black")
    ax5.set_title("§5 Tag Compliance Heatmap", fontsize=11, fontweight="bold")

    # ── Panel 6: Waste heatmap ───────────────────────────────
    ax6 = fig.add_subplot(gs[2, 1])
    cmap2 = LinearSegmentedColormap.from_list("waste", ["#f9f9e0", "#f39c12", "#c0392b"])
    im2 = ax6.imshow(waste_usd, cmap=cmap2, aspect="auto")
    ax6.set_xticks(range(len(categories)))
    ax6.set_xticklabels(categories, rotation=30, ha="right", fontsize=9)
    ax6.set_yticks(range(len(CLOUDS)))
    ax6.set_yticklabels(CLOUDS, fontsize=9)
    plt.colorbar(im2, ax=ax6, label="Waste USD/month", fraction=0.046, pad=0.04)
    for i in range(len(CLOUDS)):
        for j in range(len(categories)):
            ax6.text(j, i, f"${waste_usd[i,j]:,.0f}",
                     ha="center", va="center", fontsize=8,
                     color="white" if waste_usd[i,j] > waste_usd.max() * 0.6 else "black")
    ax6.set_title("§6 Multi-Cloud Waste Heatmap (USD/month)", fontsize=11, fontweight="bold")

    fig.text(
        0.5, 0.005,
        "All cost data is simulated for portfolio demonstration. "
        "Integrate with AWS Cost Explorer, Azure Cost Management, or GCP Billing for production use.",
        ha="center", fontsize=7, color="grey"
    )

    out_path = "cost_optimization.png"
    plt.savefig(out_path, dpi=150, bbox_inches="tight")
    print(f"\n[✓] Dashboard saved → {out_path}")
    plt.show()


if __name__ == "__main__":
    plot_all()
