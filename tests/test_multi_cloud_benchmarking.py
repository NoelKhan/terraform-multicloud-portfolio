"""
Tests for terraform-multicloud-portfolio/analysis/multi_cloud_benchmarking.py
"""
import sys
from pathlib import Path
import numpy as np
import pytest

ANALYSIS_DIR = Path(__file__).parent.parent / "analysis"
sys.path.insert(0, str(ANALYSIS_DIR))


@pytest.fixture(autouse=True)
def no_plots(monkeypatch):
    monkeypatch.setattr("matplotlib.pyplot.savefig", lambda *a, **kw: None)
    monkeypatch.setattr("matplotlib.pyplot.show",    lambda *a, **kw: None)


@pytest.fixture(scope="module")
def mcb():
    import multi_cloud_benchmarking as _mcb
    return _mcb


# ---------------------------------------------------------------------------

class TestOutputDirConstant:
    def test_is_string(self, mcb):
        assert isinstance(mcb._OUTPUT_DIR, str)


class TestSection1ComputeSpinup:
    def test_returns_samples_and_percentiles(self, mcb):
        samples, percentiles = mcb.section1_compute_spinup()
        assert set(samples.keys()) == {"AWS", "Azure", "GCP"}
        assert set(percentiles.keys()) == {50, 95, 99}

    def test_p99_greater_than_p50(self, mcb):
        _, percentiles = mcb.section1_compute_spinup()
        for cloud in ["AWS", "Azure", "GCP"]:
            assert percentiles[99][cloud] > percentiles[50][cloud]

    def test_gcp_fastest_p50(self, mcb):
        """GCP should have the lowest median spin-up per benchmark params."""
        _, percentiles = mcb.section1_compute_spinup()
        assert percentiles[50]["GCP"] < percentiles[50]["AWS"]


class TestSection2DbLatency:
    def test_returns_samples_and_percentiles(self, mcb):
        samples, percentiles = mcb.section2_db_latency()
        assert set(samples.keys()) == {"AWS", "Azure", "GCP"}

    def test_p95_greater_than_p50(self, mcb):
        _, percentiles = mcb.section2_db_latency()
        for cloud in ["AWS", "Azure", "GCP"]:
            assert percentiles[95][cloud] > percentiles[50][cloud]

    def test_gcp_lowest_median_db_latency(self, mcb):
        """GCP should have lowest median DB latency per model params."""
        _, percentiles = mcb.section2_db_latency()
        assert percentiles[50]["GCP"] < percentiles[50]["Azure"]


class TestSection3StorageThroughput:
    def test_returns_throughput_dict_and_ops(self, mcb):
        throughput, operations = mcb.section3_storage_throughput()
        assert set(throughput.keys()) == {"AWS", "Azure", "GCP"}
        assert len(operations) == 3

    def test_parallel_read_faster_than_sequential(self, mcb):
        """Parallel read (index 2) should be faster than sequential write (index 0)."""
        throughput, _ = mcb.section3_storage_throughput()
        for cloud in ["AWS", "Azure", "GCP"]:
            seq_write_mean = np.mean(throughput[cloud][0])
            par_read_mean  = np.mean(throughput[cloud][2])
            assert par_read_mean > seq_write_mean, f"{cloud}: parallel read not faster"

    def test_all_throughput_positive(self, mcb):
        throughput, _ = mcb.section3_storage_throughput()
        for cloud, ops in throughput.items():
            for i, samples in enumerate(ops):
                assert np.all(np.array(samples) > 0), f"{cloud} op[{i}] has non-positive throughput"


class TestSection4CostComparison:
    def test_returns_cost_table(self, mcb):
        cost_table, totals, components = mcb.section4_cost_comparison()
        assert len(cost_table) > 0

    def test_all_costs_positive(self, mcb):
        _, totals, _ = mcb.section4_cost_comparison()
        for cloud, total in totals.items():
            assert total > 0, f"{cloud} total cost is not positive"

    def test_three_clouds_present(self, mcb):
        _, totals, _ = mcb.section4_cost_comparison()
        assert set(totals.keys()) == {"AWS", "Azure", "GCP"}


class TestSection5Compliance:
    def test_returns_coverage_and_frameworks(self, mcb):
        coverage, frameworks = mcb.section5_compliance()
        assert len(frameworks) > 0
        assert set(coverage.keys()) == {"AWS", "Azure", "GCP"}

    def test_coverage_between_0_and_100(self, mcb):
        coverage, frameworks = mcb.section5_compliance()
        for cloud, scores in coverage.items():
            for fw, score in zip(frameworks, scores):
                assert 0 <= score <= 100, f"{cloud}/{fw} coverage {score} out of [0,100]"


class TestSection6MigrationComplexity:
    def test_returns_complexity_dict(self, mcb):
        complexity, scores, dimensions = mcb.section6_migration_complexity()
        assert len(complexity) > 0

    def test_scores_nonnegative(self, mcb):
        complexity, scores, dimensions = mcb.section6_migration_complexity()
        for workload, score in scores.items():
            assert score >= 0, f"{workload} migration score is negative"


class TestPlotAll:
    """Verify plot_all() runs end-to-end without raising exceptions."""

    def test_plot_all_runs(self, mcb, monkeypatch):
        monkeypatch.setattr("matplotlib.pyplot.savefig", lambda *a, **kw: None)
        monkeypatch.setattr("matplotlib.pyplot.show",    lambda *a, **kw: None)
        # plot_all() calls sections internally — just invoke it
        mcb.plot_all()
