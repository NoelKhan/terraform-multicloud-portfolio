"""
Tests for terraform-multicloud-portfolio/analysis/drift_detection.py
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
def dd():
    import drift_detection as _dd
    return _dd


# ---------------------------------------------------------------------------

class TestOutputDirConstant:
    def test_is_string(self, dd):
        assert isinstance(dd._OUTPUT_DIR, str)

    def test_ends_with_slash_or_empty(self, dd):
        assert dd._OUTPUT_DIR == "" or dd._OUTPUT_DIR.endswith("/")


class TestSection1DriftTaxonomy:
    def test_returns_dict(self, dd):
        result = dd.section1_drift_taxonomy()
        assert isinstance(result, dict)

    def test_all_types_have_rate_and_color(self, dd):
        drift_types = dd.section1_drift_taxonomy()
        for name, val in drift_types.items():
            assert len(val) >= 2, f"{name} missing rate or color"
            rate = val[1]
            assert 0 < rate < 100, f"{name} rate {rate} out of range"

    def test_rates_sum_less_than_100(self, dd):
        drift_types = dd.section1_drift_taxonomy()
        total_rate = sum(v[1] for v in drift_types.values())
        assert total_rate < 100


class TestSection2DriftVolume:
    @pytest.fixture(scope="class")
    def drift_types(self, dd):
        return dd.section1_drift_taxonomy()

    def test_returns_arrays(self, dd, drift_types):
        daily, cum = dd.section2_drift_volume(drift_types)
        assert len(daily) == 90
        assert len(cum) == 90

    def test_cumulative_is_monotone(self, dd, drift_types):
        daily, cum = dd.section2_drift_volume(drift_types)
        diffs = np.diff(cum)
        assert (diffs >= 0).all(), "Cumulative drift must be non-decreasing"

    def test_daily_counts_nonnegative(self, dd, drift_types):
        daily, cum = dd.section2_drift_volume(drift_types)
        assert (np.array(daily) >= 0).all()


class TestSection3MTTR:
    def test_returns_dicts(self, dd):
        ttd, ttr = dd.section3_mttr()
        assert isinstance(ttd, dict) and isinstance(ttr, dict)

    def test_ttd_has_median(self, dd):
        ttd, _ = dd.section3_mttr()
        for config, data in ttd.items():
            assert "median_h" in data, f"{config} missing median_h"
            assert data["median_h"] > 0

    def test_ttr_frozen_dist(self, dd):
        """Each TTR value should be a scipy frozen distribution."""
        from scipy.stats._distn_infrastructure import rv_continuous_frozen
        _, ttr = dd.section3_mttr()
        for config, dist in ttr.items():
            assert hasattr(dist, "rvs"), f"{config} TTR is not a distribution"


class TestSection4AutoRemediationROI:
    def test_returns_dict_with_roi(self, dd):
        result = dd.section4_auto_remediation_roi()
        assert "roi_pct" in result

    def test_roi_positive(self, dd):
        """Auto-remediation should have positive ROI."""
        result = dd.section4_auto_remediation_roi()
        assert result["roi_pct"] > 0

    def test_auto_cost_less_than_manual(self, dd):
        result = dd.section4_auto_remediation_roi()
        assert result["auto_total"] < result["manual_total"]


class TestSection5BlastRadius:
    def test_returns_dict(self, dd):
        result = dd.section5_blast_radius()
        assert isinstance(result, dict)

    def test_radius_between_zero_and_one(self, dd):
        result = dd.section5_blast_radius()
        for scenario, data in result.items():
            radius = data.get("radius_pct", data) if isinstance(data, dict) else data
            if isinstance(radius, (int, float)):
                assert 0 <= radius <= 100, f"{scenario} blast radius out of [0,100]"


class TestSection6CompliancePosture:
    def test_returns_four_arrays(self, dd):
        result = dd.section6_compliance_posture()
        assert len(result) == 4

    def test_scores_between_0_and_100(self, dd):
        _, scores, _, _ = dd.section6_compliance_posture()
        arr = np.array(scores)
        assert arr.min() >= 0 and arr.max() <= 100

    def test_auto_scores_higher_mean_than_weekly(self, dd):
        _, scores_none, scores_weekly, scores_auto = dd.section6_compliance_posture()
        assert np.mean(scores_auto) > np.mean(scores_weekly)


class TestPlotAll:
    """Verify plot_all() runs end-to-end without raising exceptions."""

    def test_plot_all_runs(self, dd, monkeypatch):
        monkeypatch.setattr("matplotlib.pyplot.savefig", lambda *a, **kw: None)
        monkeypatch.setattr("matplotlib.pyplot.show",    lambda *a, **kw: None)

        drift_types = dd.section1_drift_taxonomy()
        daily_counts, cumulative = dd.section2_drift_volume(drift_types)
        roi_data = dd.section4_auto_remediation_roi()
        blast_data = dd.section5_blast_radius()
        days, scores, scores_weekly, scores_auto = dd.section6_compliance_posture()

        # Should not raise
        dd.plot_all(
            daily_counts, cumulative,
            roi_data, blast_data,
            days, scores, scores_weekly, scores_auto,
        )
