#!/usr/bin/env python3
"""
capacity_planning.py
=====================
Infrastructure capacity planning and rightsizing analysis:

  Section 1 – Traffic growth model (linear + exponential fits, 12-month forecast)
  Section 2 – Pod autoscaling headroom and node capacity ceiling
  Section 3 – Database connection pool sizing vs concurrent users
  Section 4 – Reserved Instance / Committed Use breakeven analysis
  Section 5 – Rightsizing recommendations (CPU + memory utilisation histogram)
  Section 6 – Cost-per-user efficiency curve (unit economics)

Run: python analysis/capacity_planning.py
Output: capacity_planning.png
"""

import numpy as np
import matplotlib.pyplot as plt
import matplotlib.patches as mpatches
from matplotlib.gridspec import GridSpec
from scipy.optimize import curve_fit
from scipy.stats import norm

rng = np.random.RandomState(42)

MONTHS = np.arange(1, 13)
MONTH_LABELS = ["Jan", "Feb", "Mar", "Apr", "May", "Jun",
                "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]

# ═══════════════════════════════════════════════════════════════
# Section 1 – Traffic growth model
# ═══════════════════════════════════════════════════════════════

def section1_traffic_growth():
    print("=" * 60)
    print("SECTION 1: Traffic Growth Forecast")
    print("=" * 60)

    # Observed RPM (requests per minute) for the last 12 months
    observed_rpm = np.array([
        1_200, 1_350, 1_580, 1_620, 1_800, 1_950,
        2_100, 2_350, 2_600, 2_780, 3_050, 3_200
    ])
    months = np.arange(1, len(observed_rpm) + 1, dtype=float)

    # ── Linear fit ──────────────────────────────────────────
    lin_coeffs = np.polyfit(months, observed_rpm, 1)
    lin_fit = np.poly1d(lin_coeffs)

    # ── Exponential fit ─────────────────────────────────────
    def exp_model(x, a, b):
        return a * np.exp(b * x)

    popt, _ = curve_fit(exp_model, months, observed_rpm, p0=[1000, 0.1])

    # ── 6-month forecast ─────────────────────────────────────
    future_months = np.arange(1, len(observed_rpm) + 7, dtype=float)
    lin_forecast  = lin_fit(future_months)
    exp_forecast  = exp_model(future_months, *popt)

    # Growth metrics
    monthly_growth_pct = (observed_rpm[-1] / observed_rpm[0]) ** (1 / 11) - 1
    yoy_growth         = observed_rpm[-1] / observed_rpm[0] - 1

    print(f"  MoM growth rate: {monthly_growth_pct:.1%}")
    print(f"  YoY growth:       {yoy_growth:.1%}")
    print(f"  Linear forecast (month 18): {lin_forecast[-1]:,.0f} RPM")
    print(f"  Exponential forecast (month 18): {exp_forecast[-1]:,.0f} RPM")

    # Capacity trigger: when will we need to scale beyond current max (5000 RPM)?
    cap_limit = 5_000
    trigger_month_lin = next((m for m, v in zip(future_months, lin_forecast) if v > cap_limit), None)
    trigger_month_exp = next((m for m, v in zip(future_months, exp_forecast) if v > cap_limit), None)
    print(f"\n  Capacity ceiling ({cap_limit:,} RPM) breach:")
    print(f"    Linear model:      month {trigger_month_lin:.0f}")
    print(f"    Exponential model: month {trigger_month_exp:.0f}")

    return observed_rpm, months, future_months, lin_forecast, exp_forecast


# ═══════════════════════════════════════════════════════════════
# Section 2 – Pod autoscaling headroom and node ceiling
# ═══════════════════════════════════════════════════════════════

def section2_pod_capacity():
    print("\n" + "=" * 60)
    print("SECTION 2: Pod Autoscaling Headroom & Node Capacity")
    print("=" * 60)

    # Current cluster config
    node_count   = 6
    node_cpu_m   = 4_000   # millicores per node (4 vCPU)
    node_mem_mb  = 15_360  # MB per node (15 GB)
    pod_cpu_req  = 250     # millicores per pod
    pod_mem_req  = 256     # MB per pod
    hpa_max_pods = 50

    # Per-node allocatable (subtract k8s system overhead ~10%)
    allocatable_cpu = node_cpu_m  * 0.90
    allocatable_mem = node_mem_mb * 0.90

    pods_by_cpu = int((allocatable_cpu * node_count) / pod_cpu_req)
    pods_by_mem = int((allocatable_mem * node_count) / pod_mem_req)
    cluster_max_pods = min(pods_by_cpu, pods_by_mem, hpa_max_pods)

    # Simulate current utilisation over 24h
    hours    = np.arange(0, 24)
    baseline = 12  # pods at night
    # Bimodal daily pattern (morning + afternoon peaks)
    util_pods = (
        baseline
        + 10 * np.exp(-0.5 * ((hours - 9)  / 1.5) ** 2)
        + 8  * np.exp(-0.5 * ((hours - 15) / 1.5) ** 2)
        + rng.normal(0, 0.5, len(hours))
    ).astype(int)
    util_pods = np.clip(util_pods, baseline, hpa_max_pods)

    headroom = cluster_max_pods - util_pods.max()

    print(f"\n  Cluster: {node_count} nodes × {node_cpu_m}m CPU / {node_mem_mb} MB RAM")
    print(f"  Pod requests: {pod_cpu_req}m CPU / {pod_mem_req} MB RAM")
    print(f"  Max schedulable pods (CPU): {pods_by_cpu}")
    print(f"  Max schedulable pods (MEM): {pods_by_mem}")
    print(f"  HPA ceiling: {hpa_max_pods}")
    print(f"  Effective cluster ceiling: {cluster_max_pods}")
    print(f"  Peak pods observed: {util_pods.max()}")
    print(f"  Scheduling headroom: {headroom} pods")

    node_targets = [8, 10, 12]
    print("\n  Scale-out capacity scenarios:")
    for n in node_targets:
        max_p = min(
            int(allocatable_cpu / pod_cpu_req * n),
            int(allocatable_mem / pod_mem_req * n),
            hpa_max_pods
        )
        print(f"    {n} nodes → {max_p} pods ceiling")

    return hours, util_pods, cluster_max_pods, hpa_max_pods


# ═══════════════════════════════════════════════════════════════
# Section 3 – Database connection pool sizing
# ═══════════════════════════════════════════════════════════════

def section3_db_connections():
    print("\n" + "=" * 60)
    print("SECTION 3: Database Connection Pool Sizing")
    print("=" * 60)

    # PgBouncer pooling model: optimal connections = ceil((cpu_cores * 2) + disk_spindles)
    # Cloud SQL db-custom-2-7680 has 2 vCPU
    db_vcpu       = 2
    pg_max_conn   = 200   # max_connections flag on Cloud SQL
    pgbouncer_max = db_vcpu * 2 + 1   # pg formula: ~5 server connections

    pod_counts     = np.arange(1, 55, 2)
    conns_per_pod  = 5   # pool size per pod without pooler
    total_raw      = pod_counts * conns_per_pod
    total_pooled   = np.minimum(total_raw, pgbouncer_max + pod_counts * 0.5)

    exhaustion_pods = next((p for p, c in zip(pod_counts, total_raw) if c >= pg_max_conn), None)

    print(f"\n  DB: {db_vcpu} vCPU, max_connections={pg_max_conn}")
    print(f"  PgBouncer target server connections: {pgbouncer_max}")
    print(f"  Connections per pod (app pool): {conns_per_pod}")
    print(f"\n  Connection exhaustion at {exhaustion_pods} pods (without pooler)")
    print(f"  With PgBouncer: supports effectively unlimited pods")

    # Saturation probability model
    lambda_qps = np.linspace(10, 300, 100)
    avg_query_s = 0.005   # 5ms average query
    little_law_conns = lambda_qps * avg_query_s
    saturation_qps = pg_max_conn / avg_query_s
    print(f"\n  Little's Law: saturation at ~{saturation_qps:.0f} QPS (without pooler)")

    return pod_counts, total_raw, total_pooled, pg_max_conn, lambda_qps, little_law_conns


# ═══════════════════════════════════════════════════════════════
# Section 4 – Reserved Instance / Committed Use breakeven
# ═══════════════════════════════════════════════════════════════

def section4_reserved_breakeven():
    print("\n" + "=" * 60)
    print("SECTION 4: Reserved Instance / CUD Breakeven Analysis")
    print("=" * 60)

    # Hourly on-demand prices (USD) for benchmark compute tier
    on_demand_hourly = {
        "AWS t3.large":        0.0832,
        "AWS m5.large":        0.096,
        "Azure D2s_v5":        0.096,
        "GCP n2-standard-2":   0.0949,
    }
    # Effective hourly after 1-year upfront RI / CUD discount
    one_yr_discount = {
        "AWS t3.large":       0.38,
        "AWS m5.large":       0.40,
        "Azure D2s_v5":       0.30,
        "GCP n2-standard-2":  0.28,
    }

    months_arr = np.arange(1, 25)

    results = {}
    for instance, od_hr in on_demand_hourly.items():
        disc = one_yr_discount[instance]
        ri_hr = od_hr * (1 - disc)
        ri_upfront = ri_hr * 8_760   # 1-year total

        od_cumulative = od_hr * 730 * months_arr      # 730h/month
        ri_cumulative = ri_hr * 730 * months_arr

        # Add upfront cost to RI in month 1
        ri_cum_with_upfront = ri_cumulative.copy()
        ri_cum_with_upfront += ri_upfront - ri_hr * 730  # already counted month 1

        breakeven_month = next(
            (m for m, od, ri in zip(months_arr, od_cumulative, ri_cum_with_upfront)
             if ri <= od), None
        )
        savings_24m = od_cumulative[-1] - ri_cum_with_upfront[-1]
        results[instance] = {
            "od": od_cumulative, "ri": ri_cum_with_upfront,
            "breakeven_month": breakeven_month, "savings_24m": savings_24m,
            "discount_pct": disc
        }
        print(f"  {instance:<22}  {disc:.0%} discount  "
              f"breakeven month {breakeven_month}  "
              f"24m saving ${savings_24m:,.0f}")

    return months_arr, results


# ═══════════════════════════════════════════════════════════════
# Section 5 – Rightsizing (CPU + memory utilisation histograms)
# ═══════════════════════════════════════════════════════════════

def section5_rightsizing():
    print("\n" + "=" * 60)
    print("SECTION 5: Rightsizing Recommendations")
    print("=" * 60)

    # Simulate 30-day utilisation samples for 50 pods
    n_pods = 50
    # CPU: most pods hover around 15-25% but some are over-provisioned (< 5% use)
    cpu_util   = np.concatenate([
        rng.beta(2, 8, n_pods // 2) * 100,      # under-utilised (peak ~20%)
        rng.beta(5, 5, n_pods // 2) * 100,      # healthy utilisation (~50%)
    ])
    mem_util   = np.concatenate([
        rng.beta(3, 6, n_pods // 2) * 100,
        rng.beta(6, 4, n_pods // 2) * 100,
    ])

    # Thresholds
    cpu_overprovisioned = (cpu_util < 10).sum()
    cpu_underprovisioned = (cpu_util > 80).sum()
    mem_overprovisioned  = (mem_util < 20).sum()
    mem_underprovisioned = (mem_util > 85).sum()

    print(f"\n  Pods analysed: {n_pods}")
    print(f"\n  CPU utilisation:")
    print(f"    Over-provisioned (<10% use):   {cpu_overprovisioned} pods → downsize recommended")
    print(f"    Healthy (10–80%):              {n_pods - cpu_overprovisioned - cpu_underprovisioned} pods")
    print(f"    Under-provisioned (>80% use):  {cpu_underprovisioned} pods → upsize recommended")
    print(f"\n  Memory utilisation:")
    print(f"    Over-provisioned (<20% use):   {mem_overprovisioned} pods → downsize recommended")
    print(f"    Healthy (20–85%):              {n_pods - mem_overprovisioned - mem_underprovisioned} pods")
    print(f"    Under-provisioned (>85% use):  {mem_underprovisioned} pods → upsize recommended")

    # Estimated cost saving from rightsizing over-provisioned pods
    waste_pct_cpu = cpu_util[cpu_util < 10].mean() / 100
    print(f"\n  Avg CPU waste in over-provisioned pods: {(1-waste_pct_cpu/0.1):.0%} of allocated")

    return cpu_util, mem_util


# ═══════════════════════════════════════════════════════════════
# Section 6 – Cost-per-user efficiency curve
# ═══════════════════════════════════════════════════════════════

def section6_unit_economics():
    print("\n" + "=" * 60)
    print("SECTION 6: Unit Economics (Cost per Active User)")
    print("=" * 60)

    # MAU (Monthly Active Users) growth scenario
    mau = np.array([500, 1_200, 2_800, 5_500, 9_000, 12_500,
                    16_000, 20_000, 24_500, 28_000, 32_000, 38_000])

    # Infrastructure cost (USD/month) — economies of scale kick in after ~5k users
    # Fixed cost: $300/month, variable: $0.012/user up to 5k then $0.007/user
    def infra_cost(users):
        fixed = 300
        variable = np.where(users <= 5_000,
                            users * 0.012,
                            5_000 * 0.012 + (users - 5_000) * 0.007)
        return fixed + variable

    cost = infra_cost(mau)
    cpu = cost / mau  # cost per user

    # Simulate noise
    cost_noisy = cost * (1 + rng.uniform(-0.05, 0.10, len(cost)))
    cpu_noisy  = cost_noisy / mau

    print(f"\n  {'Month':<8} {'MAU':>8} {'Cost ($)':>10} {'$/User':>8}")
    print("  " + "-" * 38)
    for i, (m, u, c, pu) in enumerate(zip(MONTH_LABELS, mau, cost_noisy, cpu_noisy)):
        print(f"  {m:<8} {u:>8,} ${c:>9,.0f}  ${pu:>6.4f}")

    # Breakeven with $15/user ARR target ($1.25/month)
    arpu_monthly = 1.25
    profitable_idx = next((i for i, pu in enumerate(cpu_noisy) if pu < arpu_monthly), None)
    if profitable_idx is not None:
        print(f"\n  ✓ Infra cost < ARPU (${arpu_monthly:.2f}/user) from month {profitable_idx+1} ({MONTH_LABELS[profitable_idx]})")
        print(f"    MAU at profitability: {mau[profitable_idx]:,}")
    else:
        print(f"\n  ✗ Infra cost never drops below ARPU in this window")

    return mau, cost_noisy, cpu_noisy, arpu_monthly


# ═══════════════════════════════════════════════════════════════
# Plot All
# ═══════════════════════════════════════════════════════════════

def plot_all():
    obs_rpm, hist_months, fut_months, lin_fc, exp_fc = section1_traffic_growth()
    hours, util_pods, cluster_max, hpa_max             = section2_pod_capacity()
    pod_c, raw_c, pool_c, pg_max, qps, little_c        = section3_db_connections()
    months_ri, ri_results                               = section4_reserved_breakeven()
    cpu_u, mem_u                                        = section5_rightsizing()
    mau, cost_m, cpu_m, arpu                            = section6_unit_economics()

    fig = plt.figure(figsize=(22, 28))
    fig.suptitle(
        "Infrastructure Capacity Planning & Rightsizing Analysis",
        fontsize=17, fontweight="bold", y=0.99
    )
    gs = GridSpec(3, 2, figure=fig, hspace=0.44, wspace=0.35)

    # ── Panel 1: Traffic forecast ────────────────────────────
    ax1 = fig.add_subplot(gs[0, 0])
    ax1.scatter(hist_months, obs_rpm, color="steelblue", zorder=5, label="Observed RPM", s=40)
    ax1.plot(fut_months, lin_fc,  "b--", linewidth=1.5, label="Linear forecast")
    ax1.plot(fut_months, exp_fc,  "r-",  linewidth=1.5, label="Exponential forecast")
    ax1.axhline(5000, color="grey", linestyle=":", linewidth=1, alpha=0.7, label="Capacity ceiling")
    ax1.fill_between(fut_months[11:], lin_fc[11:], exp_fc[11:],
                     alpha=0.15, color="orange", label="Forecast uncertainty")
    ax1.axvline(x=12.5, color="grey", linestyle="--", linewidth=0.8, alpha=0.5)
    ax1.set_title("§1 Traffic Growth Forecast (RPM)", fontsize=11, fontweight="bold")
    ax1.set_xlabel("Month")
    ax1.set_ylabel("Requests per Minute")
    ax1.legend(fontsize=8)
    ax1.grid(True, alpha=0.3)
    ax1.annotate("Forecast →", xy=(13, obs_rpm.max() * 0.5), fontsize=8, color="grey")

    # ── Panel 2: Pod utilisation timeline ────────────────────
    ax2 = fig.add_subplot(gs[0, 1])
    ax2.fill_between(hours, util_pods, alpha=0.4, color="teal", label="Running pods")
    ax2.plot(hours, util_pods, color="teal", linewidth=2)
    ax2.axhline(cluster_max, color="red",   linestyle="--", linewidth=1.5, label=f"Cluster ceiling ({cluster_max})")
    ax2.axhline(hpa_max,     color="orange",linestyle=":",  linewidth=1.5, label=f"HPA max ({hpa_max})")
    ax2.set_xticks(hours[::3])
    ax2.set_xticklabels([f"{h:02d}:00" for h in hours[::3]], fontsize=8, rotation=30)
    ax2.set_title("§2 Pod Autoscaling Headroom (24h)", fontsize=11, fontweight="bold")
    ax2.set_xlabel("Hour (UTC)")
    ax2.set_ylabel("Pod count")
    ax2.legend(fontsize=8)
    ax2.grid(True, alpha=0.3)

    # ── Panel 3: DB connection scaling ───────────────────────
    ax3 = fig.add_subplot(gs[1, 0])
    ax3.plot(pod_c, raw_c,    "r-", linewidth=2, label="Raw connections (no pooler)")
    ax3.plot(pod_c, pool_c,   "g-", linewidth=2, label="With PgBouncer")
    ax3.axhline(pg_max, color="red", linestyle="--", linewidth=1, alpha=0.7,
                label=f"max_connections={pg_max}")
    ax3.fill_betweenx([0, pg_max * 1.15], 0, pod_c[raw_c >= pg_max].min() if any(raw_c >= pg_max) else pod_c[-1],
                      alpha=0.07, color="red", label="Exhaustion zone")
    ax3.set_title("§3 DB Connection Pool Scaling", fontsize=11, fontweight="bold")
    ax3.set_xlabel("Number of pods")
    ax3.set_ylabel("Total DB connections")
    ax3.legend(fontsize=8)
    ax3.grid(True, alpha=0.3)

    # ── Panel 4: Reserved instance breakeven ─────────────────
    ax4 = fig.add_subplot(gs[1, 1])
    colors = ["#FF9900", "#CC6600", "#0078D4", "#4285F4"]
    for (instance, data), color in zip(ri_results.items(), colors):
        ax4.plot(months_ri, data["od"], "--",  color=color, linewidth=1.2, alpha=0.6)
        ax4.plot(months_ri, data["ri"], "-",   color=color, linewidth=2,
                 label=f"{instance.split(' ')[1]} ({data['discount_pct']:.0%} off)")

    ax4.axvline(x=12, color="grey", linestyle=":", linewidth=0.8, alpha=0.6)
    ax4.text(12.3, ax4.get_ylim()[0] * 1.1 if ax4.get_ylim()[0] > 0 else 50,
             "12-mo mark", fontsize=7, color="grey")
    ax4.set_title("§4 RI/CUD Breakeven: On-Demand (--) vs Reserved (—)", fontsize=11, fontweight="bold")
    ax4.set_xlabel("Month")
    ax4.set_ylabel("Cumulative cost (USD)")
    ax4.legend(fontsize=7, ncol=2)
    ax4.grid(True, alpha=0.3)

    # ── Panel 5: Rightsizing histograms ──────────────────────
    ax5 = fig.add_subplot(gs[2, 0])
    bins = np.linspace(0, 100, 21)
    ax5.hist(cpu_u, bins=bins, alpha=0.6, color="tomato",   label="CPU util %", edgecolor="white")
    ax5.hist(mem_u, bins=bins, alpha=0.6, color="steelblue",label="Memory util %", edgecolor="white")
    ax5.axvspan(0,  10, alpha=0.10, color="red",   label="Over-provisioned (CPU<10%)")
    ax5.axvspan(80, 100, alpha=0.10, color="orange", label="Under-provisioned (CPU>80%)")
    ax5.set_title("§5 Pod Rightsizing — Utilisation Distribution", fontsize=11, fontweight="bold")
    ax5.set_xlabel("Utilisation (%)")
    ax5.set_ylabel("Pod count")
    ax5.legend(fontsize=8)
    ax5.grid(True, axis="y", alpha=0.3)

    # ── Panel 6: Unit economics ──────────────────────────────
    ax6l = fig.add_subplot(gs[2, 1])
    ax6r = ax6l.twinx()

    ax6l.bar(MONTH_LABELS, cost_m, color="skyblue", alpha=0.7, label="Infra cost ($)")
    ax6r.plot(MONTH_LABELS, cpu_m, color="navy", linewidth=2, marker="o", markersize=5, label="$/user")
    ax6r.axhline(arpu, color="green", linestyle="--", linewidth=1.5, label=f"ARPU target ${arpu:.2f}")

    ax6l.set_title("§6 Unit Economics — Cost per Active User", fontsize=11, fontweight="bold")
    ax6l.set_xlabel("Month")
    ax6l.set_ylabel("Monthly infra cost (USD)", color="steelblue")
    ax6r.set_ylabel("Cost per user (USD)", color="navy")
    ax6l.tick_params(axis="x", rotation=45)

    lines1, labels1 = ax6l.get_legend_handles_labels()
    lines2, labels2 = ax6r.get_legend_handles_labels()
    ax6l.legend(lines1 + lines2, labels1 + labels2, fontsize=8, loc="upper left")
    ax6l.grid(True, axis="y", alpha=0.3)

    fig.text(
        0.5, 0.005,
        "All data is simulated for portfolio demonstration. "
        "Real capacity planning requires production telemetry from CloudWatch / Azure Monitor / Cloud Monitoring.",
        ha="center", fontsize=7, color="grey"
    )

    out_path = "capacity_planning.png"
    plt.savefig(out_path, dpi=150, bbox_inches="tight")
    print(f"\n[✓] Dashboard saved → {out_path}")
    plt.show()


if __name__ == "__main__":
    plot_all()
