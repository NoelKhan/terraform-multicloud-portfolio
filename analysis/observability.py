"""
Observability Analysis — Multi-Cloud Platform

Sections:
  1. SLI latency distribution (P50 / P95 / P99 across services)
  2. Error budget burn rate over 30-day rolling window (SLO 99.9%)
  3. Alert fatigue: actionable vs noise ratio per team
  4. Distributed trace latency waterfall by service span
  5. Log volume vs error signal ratio (cardinality analysis)
  6. Dashboard coverage heatmap (services × signal types)

Output: observability.png
"""

import numpy as np
import matplotlib.pyplot as plt
import matplotlib.patches as mpatches
from matplotlib.gridspec import GridSpec

rng = np.random.RandomState(42)

SERVICES = ["api-gateway", "auth", "orders", "inventory", "payments", "notifications"]
TEAMS    = ["platform", "backend", "frontend", "data"]


# ─────────────────────────────────────────────────────────────
# Section 1: SLI Latency Distribution (P50/P95/P99)
# ─────────────────────────────────────────────────────────────
def section1_latency_distribution(ax: plt.Axes) -> None:
    """Violin plots showing latency percentile spread per service."""
    print("Section 1: SLI Latency Distribution")

    base_latencies = [20, 35, 80, 45, 120, 25]   # ms median per service
    data = []
    for i, base in enumerate(base_latencies):
        # Simulate lognormal latency (heavy tail = realistic traffic)
        samples = rng.lognormal(mean=np.log(base), sigma=0.6, size=500)
        data.append(samples)

    percentiles = {}
    for svc, d in zip(SERVICES, data):
        p50, p95, p99 = np.percentile(d, [50, 95, 99])
        percentiles[svc] = (p50, p95, p99)
        print(f"  {svc:20s} P50={p50:6.1f}ms  P95={p95:6.1f}ms  P99={p99:6.1f}ms")

    # Violin plot
    vp = ax.violinplot(data, showmedians=True, showextrema=False)
    for body in vp["bodies"]:
        body.set_facecolor("#4C9BE8")
        body.set_alpha(0.7)
    vp["cmedians"].set_color("#E85C4C")
    vp["cmedians"].set_linewidth(2)

    ax.set_xticks(range(1, len(SERVICES) + 1))
    ax.set_xticklabels(SERVICES, rotation=30, ha="right", fontsize=8)
    ax.set_ylabel("Latency (ms)")
    ax.set_title("SLI Latency Distribution per Service", fontsize=10, fontweight="bold")
    ax.set_yscale("log")

    red_patch   = mpatches.Patch(color="#E85C4C", label="P50 (median)")
    blue_patch  = mpatches.Patch(color="#4C9BE8", label="Distribution (P5–P95)")
    ax.legend(handles=[red_patch, blue_patch], fontsize=7)


# ─────────────────────────────────────────────────────────────
# Section 2: Error Budget Burn Rate (30-day, SLO 99.9%)
# ─────────────────────────────────────────────────────────────
def section2_error_budget_burn(ax: plt.Axes) -> None:
    """Cumulative error budget consumed over 30 days."""
    print("\nSection 2: Error Budget Burn Rate (SLO 99.9%)")

    days          = np.arange(0, 31)
    # Total error budget minutes for 30 days at 99.9% SLO
    budget_total  = 30 * 24 * 60 * 0.001   # 43.2 minutes

    # Simulate 3 services with different burn characteristics
    svc_burns = {
        "api-gateway":   rng.exponential(scale=0.8, size=30).cumsum(),
        "payments":      rng.exponential(scale=1.5, size=30).cumsum(),
        "notifications": rng.exponential(scale=0.3, size=30).cumsum(),
    }

    for svc, burn in svc_burns.items():
        burn_pct = np.concatenate([[0], burn / budget_total * 100])
        ax.plot(days, burn_pct, marker="o", markersize=3, linewidth=1.5, label=svc)
        final = burn_pct[-1]
        print(f"  {svc:20s}  {final:5.1f}% of budget consumed")

    # 100% line = budget exhausted
    ax.axhline(100, color="red", linestyle="--", linewidth=1, label="Budget exhausted")
    # 50% fast-burn warning
    ax.axhline(50, color="orange", linestyle=":", linewidth=1, label="Fast-burn threshold (50%)")

    ax.fill_between(days, 100, 120, alpha=0.1, color="red")
    ax.set_xlabel("Day")
    ax.set_ylabel("Error Budget Consumed (%)")
    ax.set_xlim(0, 30)
    ax.set_ylim(0, 120)
    ax.set_title("Error Budget Burn Rate (30-day, SLO 99.9%)", fontsize=10, fontweight="bold")
    ax.legend(fontsize=7)


# ─────────────────────────────────────────────────────────────
# Section 3: Alert Fatigue Analysis
# ─────────────────────────────────────────────────────────────
def section3_alert_fatigue(ax: plt.Axes) -> None:
    """Stacked bar: actionable vs noise alerts per team per week."""
    print("\nSection 3: Alert Fatigue Analysis")

    weeks = ["W1", "W2", "W3", "W4"]
    actionable = {
        "platform": rng.randint(5,  15, 4),
        "backend":  rng.randint(8,  20, 4),
        "frontend": rng.randint(2,  8,  4),
        "data":     rng.randint(3,  10, 4),
    }
    noise = {
        "platform": rng.randint(20, 60, 4),
        "backend":  rng.randint(30, 80, 4),
        "frontend": rng.randint(10, 30, 4),
        "data":     rng.randint(15, 40, 4),
    }

    x       = np.arange(len(weeks))
    width   = 0.18
    offsets = np.linspace(-0.27, 0.27, len(TEAMS))
    colors  = ["#4C9BE8", "#E85C4C", "#59B86C", "#F5A623"]

    for i, team in enumerate(TEAMS):
        a = actionable[team]
        n = noise[team]
        ax.bar(x + offsets[i], a + n, width, color=colors[i], alpha=0.4, label=f"{team} noise")
        ax.bar(x + offsets[i], a,     width, color=colors[i], alpha=0.9, label=f"{team} actionable")
        ratio = a.mean() / (a + n).mean() * 100
        print(f"  {team:10s}  actionable ratio: {ratio:.1f}%")

    ax.set_xticks(x)
    ax.set_xticklabels(weeks)
    ax.set_ylabel("Alert Count")
    ax.set_title("Alert Fatigue: Actionable vs Noise per Team", fontsize=10, fontweight="bold")
    # Custom legend
    handles = [mpatches.Patch(color=c, label=t) for c, t in zip(colors, TEAMS)]
    ax.legend(handles=handles, fontsize=7)


# ─────────────────────────────────────────────────────────────
# Section 4: Distributed Trace Waterfall
# ─────────────────────────────────────────────────────────────
def section4_trace_waterfall(ax: plt.Axes) -> None:
    """Horizontal bar waterfall showing span timings within a trace."""
    print("\nSection 4: Distributed Trace Latency Waterfall")

    spans = [
        {"name": "api-gateway",    "start":   0, "duration":  12},
        {"name": "auth.validate",  "start":  12, "duration":  18},
        {"name": "orders.get",     "start":  30, "duration":  45},
        {"name": "inventory.check","start":  30, "duration":  25},
        {"name": "db.query",       "start":  55, "duration":  20},
        {"name": "payments.charge","start":  75, "duration":  80},
        {"name": "notifications",  "start": 155, "duration":  15},
        {"name": "api-gateway.resp","start":170, "duration":   8},
    ]

    colors = plt.cm.tab10(np.linspace(0, 0.8, len(spans)))
    for i, (span, color) in enumerate(zip(spans, colors)):
        ax.barh(i, span["duration"], left=span["start"], height=0.6,
                color=color, alpha=0.85)
        ax.text(span["start"] + span["duration"] + 1, i,
                f'{span["duration"]}ms', va="center", fontsize=7)
        print(f"  {span['name']:25s}  start={span['start']:4d}ms  dur={span['duration']:4d}ms")

    total = spans[-1]["start"] + spans[-1]["duration"]
    ax.axvline(total, color="red", linestyle="--", linewidth=1, label=f"Total: {total}ms")
    ax.set_yticks(range(len(spans)))
    ax.set_yticklabels([s["name"] for s in spans], fontsize=8)
    ax.set_xlabel("Time (ms)")
    ax.set_title("Distributed Trace — Request Waterfall", fontsize=10, fontweight="bold")
    ax.legend(fontsize=7)
    ax.invert_yaxis()


# ─────────────────────────────────────────────────────────────
# Section 5: Log Volume vs Error Signal Ratio
# ─────────────────────────────────────────────────────────────
def section5_log_cardinality(ax: plt.Axes) -> None:
    """Scatter: log volume vs error ratio — quadrant analysis."""
    print("\nSection 5: Log Volume vs Error Signal Ratio")

    log_volumes_mb  = rng.uniform(10, 500, len(SERVICES))
    error_ratios    = rng.uniform(0.001, 0.15,  len(SERVICES))

    scatter = ax.scatter(log_volumes_mb, error_ratios * 100,
                         s=100, c=range(len(SERVICES)),
                         cmap="tab10", zorder=3)

    for i, svc in enumerate(SERVICES):
        ax.annotate(svc, (log_volumes_mb[i], error_ratios[i] * 100),
                    textcoords="offset points", xytext=(6, 3), fontsize=7)
        print(f"  {svc:20s}  log_volume={log_volumes_mb[i]:.0f}MB  error_ratio={error_ratios[i]*100:.2f}%")

    # Quadrant lines
    med_vol   = np.median(log_volumes_mb)
    med_err   = np.median(error_ratios) * 100
    ax.axvline(med_vol, color="grey", linestyle="--", alpha=0.5)
    ax.axhline(med_err, color="grey", linestyle="--", alpha=0.5)

    ax.text(med_vol + 5, ax.get_ylim()[1] * 0.95, "High noise", fontsize=7, color="grey")
    ax.text(5,           ax.get_ylim()[1] * 0.95, "Low signal", fontsize=7, color="grey")

    ax.set_xlabel("Log Volume (MB/day)")
    ax.set_ylabel("Error Log Ratio (%)")
    ax.set_title("Log Volume vs Error Signal Ratio", fontsize=10, fontweight="bold")


# ─────────────────────────────────────────────────────────────
# Section 6: Dashboard Coverage Heatmap
# ─────────────────────────────────────────────────────────────
def section6_dashboard_coverage(ax: plt.Axes) -> None:
    """Heatmap: which services have dashboards for which signal types."""
    print("\nSection 6: Dashboard Coverage Heatmap")

    signal_types = ["Latency", "Error Rate", "Throughput", "Saturation", "Availability", "Cost"]
    # 0 = no dashboard, 1 = dashboard exists
    coverage = rng.choice([0, 1], size=(len(SERVICES), len(signal_types)),
                           p=[0.25, 0.75])   # 75% coverage on average

    im = ax.imshow(coverage, cmap="RdYlGn", vmin=0, vmax=1, aspect="auto")

    ax.set_xticks(range(len(signal_types)))
    ax.set_xticklabels(signal_types, rotation=30, ha="right", fontsize=8)
    ax.set_yticks(range(len(SERVICES)))
    ax.set_yticklabels(SERVICES, fontsize=8)
    ax.set_title("Dashboard Coverage (green=exists, red=missing)", fontsize=10, fontweight="bold")

    # Annotate cells
    for i in range(len(SERVICES)):
        for j in range(len(signal_types)):
            txt = "✓" if coverage[i, j] == 1 else "✗"
            ax.text(j, i, txt, ha="center", va="center", fontsize=8,
                    color="white" if coverage[i, j] == 0 else "black")

    total_gaps = (coverage == 0).sum()
    print(f"  Coverage gaps: {total_gaps}/{len(SERVICES)*len(signal_types)} "
          f"({total_gaps/(len(SERVICES)*len(signal_types))*100:.1f}% missing)")


# ─────────────────────────────────────────────────────────────
# Main
# ─────────────────────────────────────────────────────────────
def plot_all() -> None:
    fig = plt.figure(figsize=(20, 22))
    gs  = GridSpec(3, 2, figure=fig, hspace=0.45, wspace=0.35)

    section1_latency_distribution(fig.add_subplot(gs[0, 0]))
    section2_error_budget_burn(fig.add_subplot(gs[0, 1]))
    section3_alert_fatigue(fig.add_subplot(gs[1, 0]))
    section4_trace_waterfall(fig.add_subplot(gs[1, 1]))
    section5_log_cardinality(fig.add_subplot(gs[2, 0]))
    section6_dashboard_coverage(fig.add_subplot(gs[2, 1]))

    fig.suptitle("Observability Analysis — Multi-Cloud Platform",
                 fontsize=14, fontweight="bold", y=0.98)
    plt.savefig("observability.png", dpi=150, bbox_inches="tight")
    print("\nSaved: observability.png")
    plt.close(fig)


if __name__ == "__main__":
    plot_all()
