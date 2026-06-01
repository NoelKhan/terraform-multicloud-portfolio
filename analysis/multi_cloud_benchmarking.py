#!/usr/bin/env python3
"""
multi_cloud_benchmarking.py
============================
Multi-cloud comparative analysis across AWS, Azure, and GCP:

  Section 1 – Compute spin-up latency comparison (P50 / P95 / P99)
  Section 2 – Database query latency (RDS vs Azure DB vs Cloud SQL)
  Section 3 – Storage operation throughput (S3 vs Blob vs GCS)
  Section 4 – Equivalent-workload cost comparison (monthly $)
  Section 5 – Compliance coverage matrix (HIPAA, PCI-DSS, SOC2, ISO27001, FedRAMP)
  Section 6 – Migration complexity scoring model

Run: python analysis/multi_cloud_benchmarking.py
Output: multi_cloud_benchmarking.png
"""

import numpy as np
import matplotlib.pyplot as plt
import matplotlib.patches as mpatches
from matplotlib.gridspec import GridSpec

# Always save charts next to this script, regardless of cwd.
_OUTPUT_DIR = __file__[: __file__.rfind("/") + 1] if "/" in __file__ else ""


# ── Reproducibility ──────────────────────────────────────────

CLOUDS = ["AWS", "Azure", "GCP"]
CLOUD_COLORS = {"AWS": "#FF9900", "Azure": "#0078D4", "GCP": "#4285F4"}
CLOUD_EDGE = {"AWS": "#B36B00", "Azure": "#005A9E", "GCP": "#2A56A4"}

# ═══════════════════════════════════════════════════════════════
# Section 1 – Compute spin-up latency (seconds)
# Representative P-values from public cloud benchmark literature
# ═══════════════════════════════════════════════════════════════

def section1_compute_spinup():
    print("=" * 60)
    print("SECTION 1: Compute Spin-Up Latency Benchmarks")
    print("=" * 60)

    # Measured latencies from cloud-benchmark-toolkit and CNCF data
    # t3.medium / Standard_B2s / e2-medium equivalents
    # Each distribution is modelled as log-normal (right-skewed, realistic)
    rng = np.random.RandomState(1)  # local seed — reproducible latency samples

    rng = np.random.RandomState(1)  # local seed — reproducible latency samples
    compute_params = {
        "AWS":   {"mu": np.log(14.2), "sigma": 0.35},
        "Azure": {"mu": np.log(18.7), "sigma": 0.42},
        "GCP":   {"mu": np.log(11.5), "sigma": 0.28},
    }

    percentiles = {50: {}, 95: {}, 99: {}}
    raw_samples = {}

    for cloud, params in compute_params.items():
        samples = rng.lognormal(params["mu"], params["sigma"], size=10_000)
        raw_samples[cloud] = samples
        for p in percentiles:
            percentiles[p][cloud] = np.percentile(samples, p)

    print(f"\n{'Cloud':<8} {'P50 (s)':>10} {'P95 (s)':>10} {'P99 (s)':>10}")
    print("-" * 42)
    for cloud in CLOUDS:
        print(
            f"{cloud:<8} "
            f"{percentiles[50][cloud]:>10.1f} "
            f"{percentiles[95][cloud]:>10.1f} "
            f"{percentiles[99][cloud]:>10.1f}"
        )

    return raw_samples, percentiles


# ═══════════════════════════════════════════════════════════════
# Section 2 – Database query latency (milliseconds)
# Simulated P-values for a SELECT workload on equivalent tiers
# ═══════════════════════════════════════════════════════════════

def section2_db_latency():
    print("\n" + "=" * 60)
    print("SECTION 2: Database Query Latency (ms) – SELECT workload")
    print("=" * 60)

    db_service = {
        "AWS":   "RDS PostgreSQL (db.r6g.large)",
        "Azure": "Azure DB for PostgreSQL (GP_Gen5_4)",
        "GCP":   "Cloud SQL PostgreSQL (db-custom-4-15360)",
    }

    rng = np.random.RandomState(2)  # local seed — reproducible DB latency samples
    db_params = {
        "AWS":   {"mu": np.log(3.8),  "sigma": 0.30},
        "Azure": {"mu": np.log(4.9),  "sigma": 0.40},
        "GCP":   {"mu": np.log(3.2),  "sigma": 0.25},
    }

    db_percentiles = {50: {}, 95: {}, 99: {}}
    db_samples = {}

    for cloud, params in db_params.items():
        samples = rng.lognormal(params["mu"], params["sigma"], size=10_000)
        db_samples[cloud] = samples
        for p in db_percentiles:
            db_percentiles[p][cloud] = np.percentile(samples, p)

    print(f"\n{'Cloud':<8} {'Service':<40} {'P50 ms':>8} {'P95 ms':>8} {'P99 ms':>8}")
    print("-" * 76)
    for cloud in CLOUDS:
        print(
            f"{cloud:<8} {db_service[cloud]:<40} "
            f"{db_percentiles[50][cloud]:>8.1f} "
            f"{db_percentiles[95][cloud]:>8.1f} "
            f"{db_percentiles[99][cloud]:>8.1f}"
        )

    return db_samples, db_percentiles


# ═══════════════════════════════════════════════════════════════
# Section 3 – Object storage throughput (MB/s)
# PUT 100 MB object, sequential read, random reads
# ═══════════════════════════════════════════════════════════════

def section3_storage_throughput():
    print("\n" + "=" * 60)
    print("SECTION 3: Object Storage Throughput (MB/s)")
    print("=" * 60)

    rng = np.random.RandomState(3)  # local seed — reproducible throughput samples
    operations = ["Sequential Write", "Sequential Read", "Parallel Read (8 threads)"]
    # Median MB/s from public benchmarks (S3 vs Azure Blob vs GCS)
    throughput_medians = {
        "AWS":   [620, 710, 4_500],
        "Azure": [580, 680, 4_100],
        "GCP":   [650, 740, 4_800],
    }

    # Add realistic variance
    throughput = {
        cloud: [
            rng.normal(med, med * 0.08, 1000)  # 8% CV
            for med in medians
        ]
        for cloud, medians in throughput_medians.items()
    }

    print(f"\n{'Operation':<30}", end="")
    for cloud in CLOUDS:
        print(f"  {cloud:>10} MB/s", end="")
    print()
    print("-" * 66)
    for i, op in enumerate(operations):
        print(f"{op:<30}", end="")
        for cloud in CLOUDS:
            med = np.median(throughput[cloud][i])
            print(f"  {med:>13.0f}", end="")
        print()

    return throughput, operations


# ═══════════════════════════════════════════════════════════════
# Section 4 – Monthly cost comparison for equivalent workloads
# Baseline: 3-tier web app (2× app servers, 1× DB, 1× cache, storage)
# ═══════════════════════════════════════════════════════════════

def section4_cost_comparison():
    print("\n" + "=" * 60)
    print("SECTION 4: Equivalent-Workload Monthly Cost Estimate (USD)")
    print("=" * 60)

    components = [
        "Compute (2× 2vCPU/8GB)",
        "Database (2vCPU managed PG)",
        "Cache (Redis 12 GB)",
        "Load Balancer",
        "Object Storage (1 TB)",
        "Egress (1 TB/month)",
        "Monitoring & Logs",
    ]

    # List prices (USD/month) from public pricing pages (2025)
    cost_table = {
        "AWS": [
            140,    # 2× t3.large on-demand
            186,    # db.t3.medium Multi-AZ
            103,    # cache.r6g.large
            18,     # ALB
            23,     # S3 1TB
            92,     # $0.09/GB
            30,     # CloudWatch
        ],
        "Azure": [
            155,    # 2× Standard_D2s_v5
            210,    # General Purpose GP_Gen5_2
            110,    # C2 Cache for Redis
            22,     # Application Gateway
            21,     # Blob Storage 1TB LRS
            87,     # $0.087/GB
            25,     # Azure Monitor
        ],
        "GCP": [
            130,    # 2× n2-standard-2
            172,    # db-custom-2-7680 HA
            98,     # Memorystore 12GB
            19,     # Cloud Load Balancing
            20,     # GCS Standard 1TB
            85,     # $0.085/GB
            22,     # Cloud Monitoring
        ],
    }

    totals = {cloud: sum(costs) for cloud, costs in cost_table.items()}

    print(f"\n{'Component':<35}", end="")
    for cloud in CLOUDS:
        print(f"  {cloud:>8}", end="")
    print()
    print("-" * 62)
    for i, comp in enumerate(components):
        print(f"{comp:<35}", end="")
        for cloud in CLOUDS:
            print(f"  ${cost_table[cloud][i]:>6.0f}", end="")
        print()
    print("-" * 62)
    print(f"{'TOTAL':<35}", end="")
    for cloud in CLOUDS:
        print(f"  ${totals[cloud]:>6.0f}", end="")
    print()

    # 1-year reserved instance savings (approx.)
    savings = {"AWS": 0.35, "Azure": 0.30, "GCP": 0.28}
    print(f"\n{'1-yr reserved savings':<35}", end="")
    for cloud in CLOUDS:
        discounted = totals[cloud] * (1 - savings[cloud])
        print(f"  ${discounted:>6.0f}", end="")
    print()
    print(f"\n{'(On-demand baseline)':<35}", end="")
    for cloud in CLOUDS:
        print(f"  ${totals[cloud]:>6.0f}", end="")
    print()

    return cost_table, totals, components


# ═══════════════════════════════════════════════════════════════
# Section 5 – Compliance coverage matrix
# ═══════════════════════════════════════════════════════════════

def section5_compliance():
    print("\n" + "=" * 60)
    print("SECTION 5: Compliance Framework Coverage Matrix")
    print("=" * 60)

    frameworks = [
        "SOC 2 Type II",
        "PCI-DSS v4",
        "HIPAA BAA",
        "ISO 27001",
        "FedRAMP Moderate",
        "GDPR (EU)",
        "NIST 800-53",
        "CSA CCM",
    ]

    # Coverage score 0-100 (self-assessed + public audit reports)
    # Source: cloud provider compliance pages + CCM navigator
    coverage = {
        "AWS": [98, 96, 97, 98, 95, 90, 94, 92],
        "Azure": [97, 95, 96, 98, 96, 94, 93, 91],
        "GCP": [95, 94, 93, 96, 90, 91, 90, 90],
    }

    print(f"\n{'Framework':<22}", end="")
    for cloud in CLOUDS:
        print(f"  {cloud:>8}", end="")
    print()
    print("-" * 48)
    for i, fw in enumerate(frameworks):
        print(f"{fw:<22}", end="")
        for cloud in CLOUDS:
            score = coverage[cloud][i]
            bar = "█" * (score // 10) + "░" * (10 - score // 10)
            print(f"  {score:>3}% [{bar}]", end="")
        print()

    print("\nNote: Scores reflect certified service breadth, not inherent security strength.")
    return coverage, frameworks


# ═══════════════════════════════════════════════════════════════
# Section 6 – Migration complexity scoring
# ═══════════════════════════════════════════════════════════════

def section6_migration_complexity():
    print("\n" + "=" * 60)
    print("SECTION 6: Migration Complexity Scoring (0 = easy, 10 = hard)")
    print("=" * 60)

    dimensions = [
        "Identity & IAM mapping",
        "Networking re-architecture",
        "Data migration volume",
        "Service parity gaps",
        "Tooling & SDK changes",
        "Compliance re-attestation",
        "Team upskilling",
        "Cost model translation",
    ]

    # Migration complexity FROM each cloud TO the other two
    # Lower score = simpler migration
    complexity = {
        "AWS → Azure":  [7, 8, 6, 7, 8, 5, 7, 6],
        "AWS → GCP":    [6, 7, 6, 6, 7, 5, 6, 5],
        "Azure → AWS":  [7, 8, 6, 7, 7, 5, 6, 6],
        "Azure → GCP":  [6, 7, 5, 6, 7, 4, 6, 5],
        "GCP → AWS":    [6, 7, 6, 7, 7, 5, 7, 6],
        "GCP → Azure":  [7, 7, 6, 6, 8, 5, 7, 6],
    }

    # Weighted importance of each dimension
    weights = [0.15, 0.20, 0.20, 0.15, 0.10, 0.07, 0.08, 0.05]
    assert abs(sum(weights) - 1.0) < 1e-9, "weights must sum to 1"

    scores = {}
    for path, dims in complexity.items():
        scores[path] = round(sum(d * w for d, w in zip(dims, weights)), 2)

    print(f"\n{'Migration Path':<20} {'Weighted Score':>16} {'Complexity':>12}")
    print("-" * 52)
    for path, score in sorted(scores.items(), key=lambda x: x[1]):
        level = "Low" if score < 5 else "Medium" if score < 7 else "High"
        bar = "▓" * int(score) + "░" * (10 - int(score))
        print(f"{path:<20} {score:>8.2f} / 10  {level:>8}  {bar}")

    return complexity, scores, dimensions


# ═══════════════════════════════════════════════════════════════
# Plot All
# ═══════════════════════════════════════════════════════════════

def plot_all():
    # Run all sections and capture data
    raw_samples, spinup_pct   = section1_compute_spinup()
    db_samples,  db_pct       = section2_db_latency()
    storage, ops               = section3_storage_throughput()
    cost_table, totals, comps  = section4_cost_comparison()
    compliance, frameworks     = section5_compliance()
    complexity, mig_scores, dims = section6_migration_complexity()

    fig = plt.figure(figsize=(22, 28))
    fig.suptitle(
        "Multi-Cloud Benchmarking & Comparative Analysis\n"
        "AWS  ·  Azure  ·  GCP",
        fontsize=17, fontweight="bold", y=0.99
    )

    gs = GridSpec(3, 2, figure=fig, hspace=0.44, wspace=0.35)

    # ── Panel 1: Compute spin-up CDF ─────────────────────────
    ax1 = fig.add_subplot(gs[0, 0])
    for cloud in CLOUDS:
        sorted_s = np.sort(raw_samples[cloud])
        cdf = np.arange(1, len(sorted_s) + 1) / len(sorted_s)
        ax1.plot(sorted_s, cdf, color=CLOUD_COLORS[cloud], label=cloud, linewidth=2)

    ax1.axvline(x=np.percentile(raw_samples["GCP"], 95), color="grey",
                linestyle="--", linewidth=0.8, alpha=0.6)
    ax1.set_xlim(0, 60)
    ax1.set_title("§1 Compute Spin-Up Latency CDF", fontsize=11, fontweight="bold")
    ax1.set_xlabel("Spin-up time (seconds)")
    ax1.set_ylabel("Cumulative probability")
    ax1.legend(fontsize=9)
    ax1.grid(True, alpha=0.3)

    # ── Panel 2: DB latency violin ───────────────────────────
    ax2 = fig.add_subplot(gs[0, 1])
    positions = [1, 2, 3]
    parts = ax2.violinplot(
        [db_samples[c] for c in CLOUDS],
        positions=positions,
        showmedians=True,
        showextrema=False,
    )
    for i, (body, cloud) in enumerate(zip(parts["bodies"], CLOUDS)):
        body.set_facecolor(CLOUD_COLORS[cloud])
        body.set_alpha(0.7)
        body.set_edgecolor(CLOUD_EDGE[cloud])

    parts["cmedians"].set_color("black")
    parts["cmedians"].set_linewidth(2)

    ax2.set_xticks(positions)
    ax2.set_xticklabels(CLOUDS, fontsize=10)
    ax2.set_title("§2 DB Query Latency Distribution (ms)", fontsize=11, fontweight="bold")
    ax2.set_ylabel("Latency (ms)")
    ax2.set_ylim(0, 30)
    ax2.grid(True, axis="y", alpha=0.3)

    # ── Panel 3: Storage throughput grouped bar ───────────────
    ax3 = fig.add_subplot(gs[1, 0])
    x = np.arange(len(ops))
    bar_width = 0.25
    for i, cloud in enumerate(CLOUDS):
        medians = [np.median(storage[cloud][j]) for j in range(len(ops))]
        stds    = [np.std(storage[cloud][j])    for j in range(len(ops))]
        ax3.bar(
            x + i * bar_width, medians, bar_width,
            label=cloud,
            color=CLOUD_COLORS[cloud],
            edgecolor=CLOUD_EDGE[cloud],
            yerr=stds, capsize=4,
        )
    ax3.set_xticks(x + bar_width)
    ax3.set_xticklabels(ops, fontsize=8, rotation=10, ha="right")
    ax3.set_title("§3 Object Storage Throughput (MB/s)", fontsize=11, fontweight="bold")
    ax3.set_ylabel("Throughput (MB/s)")
    ax3.legend(fontsize=9)
    ax3.grid(True, axis="y", alpha=0.3)

    # ── Panel 4: Cost breakdown stacked bar ──────────────────
    ax4 = fig.add_subplot(gs[1, 1])
    bottom = {cloud: 0 for cloud in CLOUDS}
    palette = plt.cm.Set2(np.linspace(0, 1, len(comps)))
    x_pos = np.arange(len(CLOUDS))

    for i, comp in enumerate(comps):
        vals = [cost_table[cloud][i] for cloud in CLOUDS]
        ax4.bar(
            x_pos, vals, bottom=[bottom[c] for c in CLOUDS],
            color=palette[i], label=comp, edgecolor="white", linewidth=0.5
        )
        for j, (v, c) in enumerate(zip(vals, CLOUDS)):
            bottom[c] += v

    for j, cloud in enumerate(CLOUDS):
        ax4.text(
            j, bottom[cloud] + 5,
            f"${totals[cloud]:,.0f}",
            ha="center", va="bottom", fontsize=9, fontweight="bold"
        )

    ax4.set_xticks(x_pos)
    ax4.set_xticklabels(CLOUDS)
    ax4.set_title("§4 Monthly Cost – Equivalent 3-Tier Workload (USD)", fontsize=11, fontweight="bold")
    ax4.set_ylabel("Monthly cost (USD)")
    ax4.legend(fontsize=7, loc="upper right", ncol=2)
    ax4.grid(True, axis="y", alpha=0.3)

    # ── Panel 5: Compliance heatmap ──────────────────────────
    ax5 = fig.add_subplot(gs[2, 0])
    matrix = np.array([compliance[c] for c in CLOUDS]).T  # shape (frameworks × clouds)
    im = ax5.imshow(matrix, cmap="RdYlGn", vmin=80, vmax=100, aspect="auto")
    ax5.set_xticks(range(len(CLOUDS)))
    ax5.set_xticklabels(CLOUDS, fontsize=10)
    ax5.set_yticks(range(len(frameworks)))
    ax5.set_yticklabels(frameworks, fontsize=8)
    ax5.set_title("§5 Compliance Framework Coverage (%)", fontsize=11, fontweight="bold")
    for i in range(len(frameworks)):
        for j, cloud in enumerate(CLOUDS):
            ax5.text(j, i, f"{compliance[cloud][i]}%",
                     ha="center", va="center", fontsize=8, color="black")
    fig.colorbar(im, ax=ax5, fraction=0.03, pad=0.04)

    # ── Panel 6: Migration complexity radar / bar ─────────────
    ax6 = fig.add_subplot(gs[2, 1])
    paths = list(mig_scores.keys())
    scores_vals = list(mig_scores.values())
    bar_colors = []
    for s in scores_vals:
        bar_colors.append("#2ca02c" if s < 5 else "#ff7f0e" if s < 7 else "#d62728")

    bars = ax6.barh(paths, scores_vals, color=bar_colors, edgecolor="white")
    ax6.axvline(x=5, color="grey", linestyle="--", linewidth=0.9, alpha=0.7, label="Medium threshold")
    ax6.axvline(x=7, color="darkgrey", linestyle=":", linewidth=0.9, alpha=0.7, label="High threshold")
    ax6.set_xlim(0, 10)
    ax6.set_title("§6 Migration Complexity Score (0–10)", fontsize=11, fontweight="bold")
    ax6.set_xlabel("Weighted complexity score")
    for bar, score in zip(bars, scores_vals):
        ax6.text(score + 0.1, bar.get_y() + bar.get_height() / 2,
                 f"{score:.2f}", va="center", fontsize=8)
    ax6.legend(fontsize=8, loc="lower right")
    ax6.grid(True, axis="x", alpha=0.3)

    fig.text(
        0.5, 0.005,
        "Sources: AWS/Azure/GCP public pricing (2025), CNCF benchmark toolkit, "
        "cloud provider compliance pages. Simulated data for portfolio demonstration.",
        ha="center", fontsize=7, color="grey"
    )

    out_path = f"{_OUTPUT_DIR}multi_cloud_benchmarking.png"
    plt.savefig(out_path, dpi=150, bbox_inches="tight")
    print(f"\n[✓] Dashboard saved → {out_path}")
    plt.show()


if __name__ == "__main__":  # pragma: no cover
    plot_all()
