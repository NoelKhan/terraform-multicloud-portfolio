"""
Network Topology Analysis — Multi-Cloud Platform

Sections:
  1. VPC address space utilization (subnet allocation vs available)
  2. Inter-VPC / cross-cloud traffic cost matrix (data transfer heatmap)
  3. Security group rule complexity (ingress/egress rule count per SG)
  4. Network path latency (multi-hop RTT simulation across regions)
  5. Bandwidth utilization over time (throughput per link)
  6. DNS resolution topology (resolver hop count and latency)

Output: network_topology.png
"""

import numpy as np
import matplotlib.pyplot as plt
import matplotlib.patches as mpatches
from matplotlib.gridspec import GridSpec

rng = np.random.RandomState(42)

REGIONS      = ["us-east-1", "us-west-2", "eu-west-1", "ap-southeast-1", "ap-northeast-1"]
VPC_NAMES    = ["prod-vpc", "staging-vpc", "dev-vpc", "data-vpc", "mgmt-vpc"]
SEC_GROUPS   = ["web-sg", "app-sg", "db-sg", "cache-sg", "bastion-sg", "alb-sg", "eks-nodes-sg", "mgmt-sg"]


# ─────────────────────────────────────────────────────────────
# Section 1: VPC Address Space Utilization
# ─────────────────────────────────────────────────────────────
def section1_vpc_utilization(ax: plt.Axes) -> None:
    """Horizontal stacked bar: used vs reserved vs free IPs per VPC."""
    print("Section 1: VPC Address Space Utilization")

    cidr_sizes = [4096, 4096, 1024, 2048, 512]   # /20, /20, /22, /21, /23
    used_pct   = rng.uniform(0.25, 0.82, len(VPC_NAMES))
    reserved   = np.array([int(s * 0.05) for s in cidr_sizes])   # 5% reserved for AWS
    used       = (np.array(cidr_sizes) * used_pct).astype(int)
    free       = np.array(cidr_sizes) - used - reserved

    y = np.arange(len(VPC_NAMES))
    ax.barh(y, used,     color="#4C9BE8", label="Used")
    ax.barh(y, reserved, left=used, color="#F5A623", label="Reserved (AWS)")
    ax.barh(y, free,     left=used + reserved, color="#E0E0E0", label="Free")

    for i, (vpc, s, u) in enumerate(zip(VPC_NAMES, cidr_sizes, used)):
        pct = u / s * 100
        ax.text(s * 1.01, i, f"{pct:.0f}%", va="center", fontsize=8)
        print(f"  {vpc:15s}  size={s:5d}  used={u:4d} ({pct:.0f}%)")

    ax.set_yticks(y)
    ax.set_yticklabels(VPC_NAMES, fontsize=8)
    ax.set_xlabel("IP Addresses")
    ax.set_title("VPC Address Space Utilization", fontsize=10, fontweight="bold")
    ax.legend(fontsize=7, loc="lower right")


# ─────────────────────────────────────────────────────────────
# Section 2: Cross-Region Data Transfer Cost Matrix
# ─────────────────────────────────────────────────────────────
def section2_data_transfer_cost(ax: plt.Axes) -> None:
    """Heatmap of estimated monthly data transfer cost (USD) between region pairs."""
    print("\nSection 2: Inter-Region Data Transfer Cost Matrix")

    # GB transferred per month between each pair (asymmetric)
    gb_matrix = rng.uniform(0, 500, (len(REGIONS), len(REGIONS)))
    np.fill_diagonal(gb_matrix, 0)

    # AWS egress rates (simplified): within region=0, cross-region≈$0.02/GB
    cost_per_gb = 0.02
    cost_matrix = gb_matrix * cost_per_gb

    im = ax.imshow(cost_matrix, cmap="YlOrRd", aspect="auto")
    plt.colorbar(im, ax=ax, label="Est. Cost (USD/month)")

    ax.set_xticks(range(len(REGIONS)))
    ax.set_yticks(range(len(REGIONS)))
    short = [r.replace("-", "\n") for r in REGIONS]
    ax.set_xticklabels(short, fontsize=7)
    ax.set_yticklabels(short, fontsize=7)
    ax.set_title("Cross-Region Data Transfer Cost (USD/mo)", fontsize=10, fontweight="bold")

    total_cost = cost_matrix.sum()
    print(f"  Total estimated monthly transfer cost: ${total_cost:.0f}")
    for i, src in enumerate(REGIONS):
        row_cost = cost_matrix[i].sum()
        print(f"  {src:20s} egress cost: ${row_cost:.0f}/mo")


# ─────────────────────────────────────────────────────────────
# Section 3: Security Group Rule Complexity
# ─────────────────────────────────────────────────────────────
def section3_sg_complexity(ax: plt.Axes) -> None:
    """Scatter plot: ingress vs egress rule count per security group."""
    print("\nSection 3: Security Group Rule Complexity")

    ingress_rules = rng.randint(1, 20, len(SEC_GROUPS))
    egress_rules  = rng.randint(1, 10, len(SEC_GROUPS))
    # Flag SGs with excessive rules (> 15 ingress or > 8 egress)
    colors = ["#E85C4C" if (i > 15 or e > 8) else "#4C9BE8"
              for i, e in zip(ingress_rules, egress_rules)]

    scatter = ax.scatter(ingress_rules, egress_rules, s=120, c=colors, zorder=3, alpha=0.85)
    for i, sg in enumerate(SEC_GROUPS):
        ax.annotate(sg, (ingress_rules[i], egress_rules[i]),
                    textcoords="offset points", xytext=(5, 3), fontsize=7)
        print(f"  {sg:20s}  ingress={ingress_rules[i]:2d}  egress={egress_rules[i]:2d}  "
              f"{'⚠ COMPLEX' if ingress_rules[i] > 15 or egress_rules[i] > 8 else 'OK'}")

    ax.axvline(15, color="orange", linestyle="--", alpha=0.6, label="Ingress limit (15)")
    ax.axhline(8,  color="orange", linestyle=":",  alpha=0.6, label="Egress limit (8)")
    ax.set_xlabel("Ingress Rules")
    ax.set_ylabel("Egress Rules")
    ax.set_title("Security Group Rule Complexity", fontsize=10, fontweight="bold")
    high_patch = mpatches.Patch(color="#E85C4C", label="Overly permissive")
    ok_patch   = mpatches.Patch(color="#4C9BE8", label="Within limits")
    ax.legend(handles=[high_patch, ok_patch], fontsize=7)


# ─────────────────────────────────────────────────────────────
# Section 4: Network Path Latency (Region Mesh RTT)
# ─────────────────────────────────────────────────────────────
def section4_latency_mesh(ax: plt.Axes) -> None:
    """Symmetric RTT heatmap between all region pairs."""
    print("\nSection 4: Network Path Latency (RTT, ms)")

    # Approximate real-world latencies (ms)
    base_rtt = np.array([
        [  0,  70, 100, 200, 160],   # us-east-1
        [ 70,   0, 140, 140, 110],   # us-west-2
        [100, 140,   0, 180, 210],   # eu-west-1
        [200, 140, 180,   0,  80],   # ap-southeast-1
        [160, 110, 210,  80,   0],   # ap-northeast-1
    ], dtype=float)
    rtt = base_rtt + rng.uniform(-5, 5, base_rtt.shape)
    np.fill_diagonal(rtt, 0)

    im = ax.imshow(rtt, cmap="RdYlGn_r", aspect="auto", vmin=0, vmax=230)
    plt.colorbar(im, ax=ax, label="RTT (ms)")

    short = [r.replace("-", "\n") for r in REGIONS]
    ax.set_xticks(range(len(REGIONS)))
    ax.set_yticks(range(len(REGIONS)))
    ax.set_xticklabels(short, fontsize=7)
    ax.set_yticklabels(short, fontsize=7)

    for i in range(len(REGIONS)):
        for j in range(len(REGIONS)):
            if i != j:
                ax.text(j, i, f"{rtt[i,j]:.0f}", ha="center", va="center", fontsize=7)

    ax.set_title("Inter-Region RTT Latency (ms)", fontsize=10, fontweight="bold")
    print(f"  Max latency: {rtt.max():.0f}ms  "
          f"({REGIONS[np.unravel_index(rtt.argmax(), rtt.shape)[0]]} → "
          f"{REGIONS[np.unravel_index(rtt.argmax(), rtt.shape)[1]]})")


# ─────────────────────────────────────────────────────────────
# Section 5: Bandwidth Utilization Over Time
# ─────────────────────────────────────────────────────────────
def section5_bandwidth_utilization(ax: plt.Axes) -> None:
    """Line chart: bandwidth utilization % for each major link over 24h."""
    print("\nSection 5: Bandwidth Utilization (24h)")

    hours = np.arange(0, 25)
    links = {
        "prod-vpc ↔ internet":     rng.uniform(30, 85, 25),
        "prod-vpc ↔ data-vpc":     rng.uniform(20, 60, 25),
        "us-east-1 ↔ eu-west-1":  rng.uniform(10, 45, 25),
        "us-east-1 ↔ ap-se-1":    rng.uniform(5,  30, 25),
        "mgmt-vpc ↔ prod-vpc":     rng.uniform(2,  15, 25),
    }

    colors = ["#4C9BE8", "#E85C4C", "#59B86C", "#F5A623", "#9B59B6"]
    for (link, util), color in zip(links.items(), colors):
        ax.plot(hours, util, color=color, linewidth=1.5, label=link)
        print(f"  {link:30s}  avg={util.mean():.0f}%  peak={util.max():.0f}%")

    ax.axhline(80, color="red", linestyle="--", linewidth=1, alpha=0.6, label="80% threshold")
    ax.set_xlabel("Hour (UTC)")
    ax.set_ylabel("Utilization (%)")
    ax.set_xlim(0, 24)
    ax.set_ylim(0, 105)
    ax.set_title("Network Link Bandwidth Utilization (24h)", fontsize=10, fontweight="bold")
    ax.legend(fontsize=7, loc="upper left")


# ─────────────────────────────────────────────────────────────
# Section 6: DNS Resolution Topology
# ─────────────────────────────────────────────────────────────
def section6_dns_topology(ax: plt.Axes) -> None:
    """Bar chart: DNS resolution latency breakdown (recursive + authoritative) per zone."""
    print("\nSection 6: DNS Resolution Latency")

    zones = [
        "example.com (public)",
        "internal.corp (private)",
        "eks.internal (CoreDNS)",
        "rds.internal (Route53 Resolver)",
        "api.example.com (CloudFront)",
    ]
    recursive_ms    = rng.uniform(2,  10, len(zones))
    authoritative_ms = rng.uniform(1, 20, len(zones))

    x = np.arange(len(zones))
    ax.bar(x, recursive_ms,     label="Recursive resolver",     color="#4C9BE8")
    ax.bar(x, authoritative_ms, bottom=recursive_ms,
           label="Authoritative lookup", color="#59B86C")

    ax.set_xticks(x)
    ax.set_xticklabels([z.split(" ")[0] for z in zones], rotation=20, ha="right", fontsize=8)
    ax.set_ylabel("Latency (ms)")
    ax.set_title("DNS Resolution Latency by Zone", fontsize=10, fontweight="bold")
    ax.legend(fontsize=7)

    for i, zone in enumerate(zones):
        total = recursive_ms[i] + authoritative_ms[i]
        print(f"  {zone:42s}  total={total:.1f}ms")


# ─────────────────────────────────────────────────────────────
# Main
# ─────────────────────────────────────────────────────────────
def plot_all() -> None:
    fig = plt.figure(figsize=(20, 22))
    gs  = GridSpec(3, 2, figure=fig, hspace=0.45, wspace=0.35)

    section1_vpc_utilization(fig.add_subplot(gs[0, 0]))
    section2_data_transfer_cost(fig.add_subplot(gs[0, 1]))
    section3_sg_complexity(fig.add_subplot(gs[1, 0]))
    section4_latency_mesh(fig.add_subplot(gs[1, 1]))
    section5_bandwidth_utilization(fig.add_subplot(gs[2, 0]))
    section6_dns_topology(fig.add_subplot(gs[2, 1]))

    fig.suptitle("Network Topology Analysis — Multi-Cloud Platform",
                 fontsize=14, fontweight="bold", y=0.98)
    plt.savefig("network_topology.png", dpi=150, bbox_inches="tight")
    print("\nSaved: network_topology.png")
    plt.close(fig)


if __name__ == "__main__":
    plot_all()
