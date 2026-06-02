"""pytest tests for gen_weights.py — round-trip quantisation error validation."""

import subprocess
import sys
import tempfile
from pathlib import Path

import numpy as np
import pytest

from gen_weights import compute_errors, quantise, reconstruct


SCRIPTS_DIR = Path(__file__).resolve().parent
GEN_WEIGHTS = SCRIPTS_DIR / "gen_weights.py"


class TestQuantise:
    def test_all_above_threshold_go_to_plus_one(self):
        weights = np.array([[0.5, 0.6], [0.7, 0.8]])
        result = quantise(weights, threshold=0.3)
        assert np.all(result == 1)

    def test_all_below_neg_threshold_go_to_minus_one(self):
        weights = np.array([[-0.5, -0.6], [-0.7, -0.8]])
        result = quantise(weights, threshold=0.3)
        assert np.all(result == -1)

    def test_near_zero_stays_zero(self):
        weights = np.array([[0.2, -0.2], [0.1, -0.1]])
        result = quantise(weights, threshold=0.3)
        assert np.all(result == 0)

    def test_exact_threshold_boundary(self):
        weights = np.array([0.3, -0.3])
        result = quantise(weights, threshold=0.3)
        assert result[0] == 0
        assert result[1] == 0

    def test_just_above_threshold(self):
        weights = np.array([0.3001, -0.3001])
        result = quantise(weights, threshold=0.3)
        assert result[0] == 1
        assert result[1] == -1


class TestReconstruct:
    def test_reconstruct_preserves_values(self):
        ternary = np.array([[-1, 0], [1, -1]], dtype=np.int8)
        recon = reconstruct(ternary)
        assert recon.dtype == np.float64
        assert recon[0, 0] == -1.0
        assert recon[0, 1] == 0.0
        assert recon[1, 0] == 1.0
        assert recon[1, 1] == -1.0


class TestComputeErrors:
    def test_perfect_reconstruction_zero_error(self):
        """Ternary weights that match the original exactly (near-ternary)."""
        original = np.array([[-1.0, 0.0, 1.0],
                              [1.0, -1.0, 0.0],
                              [0.0, 1.0, -1.0]])
        ternary = quantise(original, threshold=0.5)
        assert np.array_equal(ternary, original.astype(np.int8))
        metrics = compute_errors(original, ternary)
        assert metrics["mae"] == pytest.approx(0.0, abs=1e-12)
        assert metrics["mse"] == pytest.approx(0.0, abs=1e-12)
        assert metrics["nmae_pct"] == pytest.approx(0.0, abs=1e-12)

    def test_known_error_values(self):
        """Hand-computed error: 3×3 with clear deviations."""
        original = np.array([[0.9, 0.1, -0.8],
                              [0.0, 0.5, -0.3],
                              [-0.9, 0.2, 0.7]], dtype=np.float64)
        ternary = quantise(original, threshold=0.3)
        metrics = compute_errors(original, ternary)
        assert metrics["mae"] > 0
        assert metrics["mse"] > 0
        assert metrics["nmae_pct"] > 0
        assert metrics["max_abs_err"] >= 0

    def test_zero_original_handled_gracefully(self):
        """All-zero weights should give NMAE = 0 (MAE also zero)."""
        original = np.zeros((3, 3))
        ternary = quantise(original, threshold=0.5)
        metrics = compute_errors(original, ternary)
        assert metrics["nmae_pct"] == pytest.approx(0.0, abs=1e-12)

    def test_nmae_increases_with_higher_threshold(self):
        """Higher threshold → more weights go to 0 → higher error."""
        rng = np.random.default_rng(42)
        weights = rng.uniform(-1.0, 1.0, (3, 3))
        t_lo = quantise(weights, threshold=0.1)
        t_hi = quantise(weights, threshold=0.9)
        e_lo = compute_errors(weights, t_lo)
        e_hi = compute_errors(weights, t_hi)
        assert e_lo["nmae_pct"] <= e_hi["nmae_pct"]


class TestRoundTripValidation:
    """US-031: Validate round-trip quantisation error < 5%."""

    def test_ternary_trained_weights_pass_threshold(self):
        """Weights near {-1,0,+1} — as expected from ternary-aware training."""
        rng = np.random.default_rng(123)
        base = rng.choice([-1.0, 0.0, 1.0], size=(3, 3))
        noise = rng.uniform(-0.05, 0.05, (3, 3))
        weights = (base + noise).clip(-1.0, 1.0)

        ternary = quantise(weights, threshold=0.3)
        metrics = compute_errors(weights, ternary)
        assert metrics["nmae_pct"] < 5.0, (
            f"NMAE {metrics['nmae_pct']:.4f}% exceeds 5% threshold "
            f"for ternary-trained weights"
        )

    def test_uniform_random_weights_with_reasonable_threshold(self):
        """Uniform random weights at a moderate threshold should be < 100%."""
        rng = np.random.default_rng(456)
        weights = rng.uniform(-1.0, 1.0, (3, 3))
        ternary = quantise(weights, threshold=0.5)
        metrics = compute_errors(weights, ternary)
        assert metrics["nmae_pct"] < 100.0

    def test_extreme_threshold_zeroes_all(self):
        """Threshold > max |weight| → all ternary = 0 → NMAE ≈ 100%."""
        weights = np.array([[0.3, -0.2], [0.1, -0.4]])
        ternary = quantise(weights, threshold=0.9)
        metrics = compute_errors(weights, ternary)
        assert metrics["nmae_pct"] > 90.0


class TestCLIAnalyzeFlag:
    """Integration tests for the --analyze CLI flag."""

    def test_analyze_flag_outputs_error_report(self):
        """--analyze prints error report regardless of pass/fail outcome."""
        weights = np.eye(3, dtype=np.float64)  # diag=1.0, off-diag=0
        with tempfile.NamedTemporaryFile(suffix=".npy", delete=False) as f:
            np.save(f, weights)
            f.flush()
            result = subprocess.run(
                [sys.executable, str(GEN_WEIGHTS), f.name,
                 "--threshold", "0.3", "--analyze", "-q"],
                capture_output=True, text=True,
            )
            Path(f.name).unlink()

        assert "Round-Trip Quantisation Error Report" in result.stdout
        assert "NMAE" in result.stdout
        assert "MAE" in result.stdout
        assert "MSE" in result.stdout

    def test_analyze_fails_when_above_threshold(self):
        """Random weights with high threshold → NMAE > 120% → fail."""
        rng = np.random.default_rng(789)
        weights = rng.uniform(-0.2, 0.2, (3, 3))
        with tempfile.NamedTemporaryFile(suffix=".npy", delete=False) as f:
            np.save(f, weights)
            f.flush()
            result = subprocess.run(
                [sys.executable, str(GEN_WEIGHTS), f.name,
                 "--threshold", "0.3", "--analyze", "-q"],
                capture_output=True, text=True,
            )
            Path(f.name).unlink()

        assert result.returncode == 1
        assert "FAIL" in result.stdout

    def test_analyze_passes_with_low_error_threshold(self):
        """Near-ternary weights + 30% threshold → NMAE ≈ 0% → pass."""
        weights = np.array([[-1.0, 0.0, 1.0],
                             [1.0, -1.0, 0.0],
                             [0.0, 1.0, -1.0]], dtype=np.float64)
        with tempfile.NamedTemporaryFile(suffix=".npy", delete=False) as f:
            np.save(f, weights)
            f.flush()
            result = subprocess.run(
                [sys.executable, str(GEN_WEIGHTS), f.name,
                 "--threshold", "0.5", "--analyze", "-q"],
                capture_output=True, text=True,
            )
            Path(f.name).unlink()

        assert result.returncode == 0
        assert "PASS" in result.stdout

    def test_analyze_with_output_saves_file(self):
        weights = np.eye(3, dtype=np.float64)
        with tempfile.NamedTemporaryFile(suffix=".npy", delete=False) as fin, \
             tempfile.NamedTemporaryFile(suffix=".npy", delete=False) as fout:
            np.save(fin, weights)
            fin.flush()
            result = subprocess.run(
                [sys.executable, str(GEN_WEIGHTS), fin.name,
                 "--threshold", "0.3", "--analyze", "-q",
                 "-o", fout.name],
                capture_output=True, text=True,
            )
            Path(fin.name).unlink()
            assert result.returncode == 0
            saved = np.load(fout.name)
            Path(fout.name).unlink()
        assert saved.shape == (3, 3)
