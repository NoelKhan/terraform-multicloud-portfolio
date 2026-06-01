"""
Tests for terraform-multicloud-portfolio/analysis/reliability_slo.py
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
def slo():
    import reliability_slo as _slo
    return _slo


# ---------------------------------------------------------------------------

class TestOutputDirConstant:
    def test_is_string(self, slo):
        assert isinstance(slo._OUTPUT_DIR, str)


class TestSection1SloErrorBudget:
    def test_returns_budget_dict(self, slo):
        result = slo.section1_slo_error_budget()
        assert isinstance(result, dict)
        assert len(result) > 0

    def test_higher_slo_has_smaller_budget(self, slo):
        """A service with 99.99% SLO should have a smaller error budget than one at 99.9%."""
        result = slo.section1_slo_error_budget()
        for svcA, data_a in result.items():
            for svcB, data_b in result.items():
                if data_a["slo"] > data_b["slo"]:
                    assert data_a["budget"] < data_b["budget"], (
                        f"{svcA} ({data_a['slo']}%) should have smaller budget than "
                        f"{svcB} ({data_b['slo']}%)"
                    )

    def test_used_minutes_nonnegative(self, slo):
        result = slo.section1_slo_error_budget()
        for svc, data in result.items():
            assert float(data["used"]) >= 0, f"{svc} has negative used minutes"


class TestSection2AvailabilityTargets:
    def test_returns_composite_percent(self, slo):
        result = slo.section2_availability_targets()
        assert isinstance(result, float)

    def test_composite_between_0_and_100(self, slo):
        result = slo.section2_availability_targets()
        assert 0 <= result <= 100

    def test_composite_greater_than_90(self, slo):
        """A multi-tier system with 99%+ SLOs should have > 90% composite."""
        result = slo.section2_availability_targets()
        assert result > 90.0


class TestSection3MtbfMttr:
    def test_returns_reliability_dict(self, slo):
        result = slo.section3_mtbf_mttr()
        assert isinstance(result, dict)
        assert len(result) > 0

    def test_availability_between_0_and_1(self, slo):
        result = slo.section3_mtbf_mttr()
        for svc, data in result.items():
            avail = data.get("availability", data) if isinstance(data, dict) else data
            if isinstance(avail, float):
                assert 0.0 <= avail <= 1.0, f"{svc} availability {avail} out of [0,1]"

    def test_redundant_higher_availability(self, slo):
        """Redundant services should have higher availability than single instances."""
        result = slo.section3_mtbf_mttr()
        for svc, data in result.items():
            if isinstance(data, dict) and "availability" in data and "availability_redundant" in data:
                assert data["availability_redundant"] >= data["availability"]


class TestSection4FailureModes:
    def test_returns_eal_data_and_total(self, slo):
        eal_data, total_eal = slo.section4_failure_modes()
        assert total_eal > 0

    def test_eal_data_is_list_of_tuples(self, slo):
        eal_data, _ = slo.section4_failure_modes()
        assert isinstance(eal_data, list)
        for item in eal_data:
            assert len(item) == 3, f"Expected 3-tuple, got {len(item)}: {item}"
            assert isinstance(item[0], str), "First element should be failure name"

    def test_all_rates_nonnegative(self, slo):
        """Annual incident rate (P/yr) must be >= 0 for each failure mode."""
        eal_data, _ = slo.section4_failure_modes()
        for name, rate, impact in eal_data:
            assert rate >= 0, f"{name} has negative annual rate {rate}"


class TestSection5MulticloudResilience:
    def test_returns_scores_dict(self, slo):
        result = slo.section5_multicloud_resilience()
        assert isinstance(result, dict)

    def test_three_clouds_present(self, slo):
        result = slo.section5_multicloud_resilience()
        clouds = set(result.keys())
        assert {"AWS", "Azure", "GCP"}.issubset(clouds)

    def test_scores_between_0_and_100(self, slo):
        result = slo.section5_multicloud_resilience()
        for cloud, score in result.items():
            if isinstance(score, (int, float)):
                assert 0 <= score <= 100, f"{cloud} score {score} out of [0,100]"


class TestSection6ChaosRoi:
    def test_returns_net_benefit_and_roi(self, slo):
        net_benefit, roi_pct = slo.section6_chaos_roi()
        assert isinstance(float(net_benefit), float)
        assert isinstance(float(roi_pct), float)

    def test_roi_is_finite(self, slo):
        _, roi_pct = slo.section6_chaos_roi()
        assert np.isfinite(float(roi_pct))


class TestMinutesPerMonthConstant:
    def test_minutes_per_month_approx(self, slo):
        """MINUTES_PER_MONTH should be approximately 43 800 (30.4-day month)."""
        assert 43_000 <= slo.MINUTES_PER_MONTH <= 44_500


class TestPlotAll:
    """Verify plot_all() runs end-to-end without raising exceptions."""

    def test_plot_all_runs(self, slo, monkeypatch):
        monkeypatch.setattr("matplotlib.pyplot.savefig", lambda *a, **kw: None)
        monkeypatch.setattr("matplotlib.pyplot.show",    lambda *a, **kw: None)

        budget_data = slo.section1_slo_error_budget()
        eal_data, _total_eal = slo.section4_failure_modes()
        resilience_scores = slo.section5_multicloud_resilience()

        # Should not raise
        slo.plot_all(budget_data, eal_data, resilience_scores)
