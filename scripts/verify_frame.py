#!/usr/bin/env python3
"""
verify_frame.py — PSNR and SSIM quality metrics for output frames

Computes image quality metrics between a reference PPM frame and a test
output PPM frame. Supports both ASCII (P3) and binary (P6) PPM formats.

Usage:
    python3 verify_frame.py ref.ppm test.ppm
    python3 verify_frame.py ref.ppm test.ppm --psnr-threshold 30.0
    python3 verify_frame.py ref.ppm test.ppm --ssim-threshold 0.85

PSNR (Peak Signal-to-Noise Ratio) computed across all 3 RGB channels:
    PSNR = 10 * log10(MAX^2 / MSE),  MAX = 255

SSIM (Structural Similarity Index) computed on luminance channel:
    Y = 0.299*R + 0.587*G + 0.114*B
    Local window: 11x11 Gaussian-weighted, K1=0.01, K2=0.03
"""

import argparse
import sys
from pathlib import Path

import numpy as np


SSIM_K1 = 0.01
SSIM_K2 = 0.03
SSIM_WINDOW = 11
SSIM_SIGMA = 1.5
LUMINANCE_MAX = 255.0


def _make_gaussian_kernel(size: int, sigma: float) -> np.ndarray:
    """Create a 2D Gaussian kernel, normalised to sum to 1."""
    ax = np.arange(size) - (size - 1) / 2.0
    gx = np.exp(-0.5 * (ax / sigma) ** 2)
    kernel = np.outer(gx, gx)
    return kernel / kernel.sum()


def read_ppm(filepath: Path) -> np.ndarray:
    """
    Read a PPM image (P3 ASCII or P6 binary) and return as uint8
    ndarray of shape (height, width, 3) in RGB order.
    """
    with open(filepath, "rb") as f:
        header = f.readline().strip()
        while header == b"" or header.startswith(b"#"):
            header = f.readline().strip()
        if header == b"":
            raise ValueError(f"Empty PPM file: {filepath}")

        # Skip comment lines
        line = f.readline()
        while line.startswith(b"#"):
            line = f.readline()
        dims = line.strip()
        while dims == b"":
            dims = f.readline().strip()
        if b" " in dims:
            w_str, h_str = dims.split()
        else:
            w_str = dims
            h_str = f.readline().strip()
        width, height = int(w_str), int(h_str)

        maxval_line = f.readline().strip()
        while maxval_line.startswith(b"#") or maxval_line == b"":
            maxval_line = f.readline().strip()
        maxval = int(maxval_line)

        body = f.read()

    if header == b"P6":
        expected = width * height * 3
        if len(body) < expected:
            raise ValueError(
                f"Truncated P6 file {filepath}: expected {expected} bytes, "
                f"got {len(body)}"
            )
        data = np.frombuffer(body[:expected], dtype=np.uint8).reshape(
            (height, width, 3)
        )
    elif header == b"P3":
        values = [int(t) for t in body.decode("ascii").split()]
        expected = width * height * 3
        if len(values) < expected:
            raise ValueError(
                f"Truncated P3 file {filepath}: expected {expected} values, "
                f"got {len(values)}"
            )
        data = np.array(values[:expected], dtype=np.uint8).reshape(
            (height, width, 3)
        )
    else:
        raise ValueError(
            f"Unsupported PPM format '{header.decode()}' in {filepath}. "
            f"Expected P6 (binary) or P3 (ASCII)."
        )

    return data


def _validate_same_dims(ref: np.ndarray, test: np.ndarray,
                        ref_path: Path, test_path: Path) -> None:
    if ref.shape != test.shape:
        raise ValueError(
            f"Image dimensions do not match: {ref_path.name} "
            f"{ref.shape[1]}x{ref.shape[0]} vs {test_path.name} "
            f"{test.shape[1]}x{test.shape[0]}"
        )


def compute_psnr(ref: np.ndarray, test: np.ndarray) -> float:
    """
    Compute PSNR (dB) between two uint8 RGB images.

    PSNR = 10 * log10(MAX^2 / MSE), averaged over all 3 channels.
    Returns infinity if images are identical.
    """
    _validate_same_dims(ref, test, Path("ref"), Path("test"))
    mse = np.mean((ref.astype(np.float64) - test.astype(np.float64)) ** 2)
    if mse < 1e-12:
        return float("inf")
    psnr = 10.0 * np.log10(LUMINANCE_MAX**2 / mse)
    return float(psnr)


def _scalar_ssim(x: np.ndarray, y: np.ndarray, c1: float, c2: float) -> float:
    """Compute SSIM using global image statistics (no local window)."""
    mu_x = float(np.mean(x))
    mu_y = float(np.mean(y))
    var_x = float(np.var(x))
    var_y = float(np.var(y))
    cov_xy = float(np.mean((x - mu_x) * (y - mu_y)))
    num = (2.0 * mu_x * mu_y + c1) * (2.0 * cov_xy + c2)
    den = (mu_x**2 + mu_y**2 + c1) * (var_x + var_y + c2)
    if den < 1e-12:
        return 1.0
    return num / den


def _rgb_to_luminance(img: np.ndarray) -> np.ndarray:
    """Convert uint8 RGB image to float64 luminance channel."""
    r = img[:, :, 0].astype(np.float64)
    g = img[:, :, 1].astype(np.float64)
    b = img[:, :, 2].astype(np.float64)
    return 0.299 * r + 0.587 * g + 0.114 * b


def compute_ssim(ref: np.ndarray, test: np.ndarray) -> float:
    """
    Compute SSIM (0-1) between two uint8 RGB images.

    Converts to luminance channel and applies Gaussian-weighted local
    SSIM with an 11x11 window (K1=0.01, K2=0.03, L=255).
    Falls back to scalar SSIM for images smaller than the window.
    """
    _validate_same_dims(ref, test, Path("ref"), Path("test"))
    ref_y = _rgb_to_luminance(ref)
    test_y = _rgb_to_luminance(test)

    c1 = (SSIM_K1 * LUMINANCE_MAX) ** 2
    c2 = (SSIM_K2 * LUMINANCE_MAX) ** 2

    h, w = ref_y.shape
    if h < SSIM_WINDOW or w < SSIM_WINDOW:
        return float(_scalar_ssim(ref_y, test_y, c1, c2))

    kernel = _make_gaussian_kernel(SSIM_WINDOW, SSIM_SIGMA)
    mu_ref = _conv2d_valid(ref_y, kernel)
    mu_test = _conv2d_valid(test_y, kernel)

    mu_ref_sq = mu_ref ** 2
    mu_test_sq = mu_test ** 2
    mu_ref_x_mu_test = mu_ref * mu_test

    sigma_ref_sq = _conv2d_valid(ref_y ** 2, kernel) - mu_ref_sq
    sigma_test_sq = _conv2d_valid(test_y ** 2, kernel) - mu_test_sq
    sigma_cross = _conv2d_valid(ref_y * test_y, kernel) - mu_ref_x_mu_test

    numerator = (2.0 * mu_ref_x_mu_test + c1) * (2.0 * sigma_cross + c2)
    denominator = (mu_ref_sq + mu_test_sq + c1) * (sigma_ref_sq + sigma_test_sq + c2)

    ssim_map = numerator / denominator
    return float(np.mean(ssim_map))


def _conv2d_valid(img: np.ndarray, kernel: np.ndarray) -> np.ndarray:
    """2D valid convolution (output smaller than input by kernel_size - 1)."""
    k_h, k_w = kernel.shape
    h, w = img.shape
    out_h = h - k_h + 1
    out_w = w - k_w + 1
    strides = img.strides
    windows = np.lib.stride_tricks.as_strided(
        img, shape=(out_h, out_w, k_h, k_w), strides=strides + strides
    )
    return np.tensordot(windows, kernel, axes=((2, 3), (0, 1)))


def main() -> None:
    parser = argparse.ArgumentParser(
        description="Compute PSNR and SSIM between two PPM images"
    )
    parser.add_argument("reference", type=Path,
                        help="Reference (golden) PPM image file")
    parser.add_argument("test", type=Path,
                        help="Test output PPM image file")
    parser.add_argument("--psnr-threshold", type=float, default=None,
                        help="Minimum PSNR (dB) for pass/fail check")
    parser.add_argument("--ssim-threshold", type=float, default=None,
                        help="Minimum SSIM (0-1) for pass/fail check")
    parser.add_argument("-q", "--quiet", action="store_true",
                        help="Suppress detailed output (still prints pass/fail)")

    args = parser.parse_args()

    if not args.reference.is_file():
        sys.stderr.write(f"Error: reference file not found: {args.reference}\n")
        sys.exit(1)

    if not args.test.is_file():
        sys.stderr.write(f"Error: test file not found: {args.test}\n")
        sys.exit(1)

    ref = read_ppm(args.reference)
    test = read_ppm(args.test)

    if ref.shape != test.shape:
        sys.stderr.write(
            f"Error: image dimensions do not match: "
            f"{args.reference.name} {ref.shape[1]}x{ref.shape[0]} "
            f"vs {args.test.name} {test.shape[1]}x{test.shape[0]}\n"
        )
        sys.exit(1)

    psnr = compute_psnr(ref, test)
    ssim = compute_ssim(ref, test)

    if not args.quiet:
        print("─" * 48)
        print("Image Quality Report")
        print("─" * 48)
        print(f"  Reference : {args.reference}")
        print(f"  Test      : {args.test}")
        print(f"  Dimensions: {ref.shape[1]}x{ref.shape[0]} ({ref.shape[2]} channels)")
        print(f"  PSNR      : {psnr:.4f} dB")
        print(f"  SSIM      : {ssim:.6f}")
        print("─" * 48)

    exit_code = 0
    if args.psnr_threshold is not None:
        ok = psnr >= args.psnr_threshold
        print(f"PSNR: {psnr:.4f} dB {'PASS' if ok else 'FAIL'} "
              f"(threshold: {args.psnr_threshold} dB)")
        if not ok:
            exit_code = 1

    if args.ssim_threshold is not None:
        ok = ssim >= args.ssim_threshold
        print(f"SSIM: {ssim:.6f} {'PASS' if ok else 'FAIL'} "
              f"(threshold: {args.ssim_threshold})")
        if not ok:
            exit_code = 1

    if args.psnr_threshold is None and args.ssim_threshold is None:
        if args.quiet:
            print(f"{psnr:.4f} {ssim:.6f}")

    sys.exit(exit_code)


if __name__ == "__main__":
    main()
