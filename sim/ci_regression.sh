#!/usr/bin/env bash
# CERN Open Hardware Licence Version 2 — Strongly Reciprocal (CERN-OHL-S-2.0)
# SPDX-License-Identifier: CERN-OHL-S-2.0
#
# ci_regression.sh — CI regression for upscaler_top full-chain
# Neural Spatial Upscaler Module — TernaryCore Edge AI Platform
#
# Runs tb_upscaler_top.v, captures output frame as PPM, and compares
# against golden reference via verify_frame.py.
#
# Exit code:
#   0 — All checks pass (PSNR >= 30 dB, SSIM >= 0.85)
#   1 — Testbench assertion failure or quality threshold not met
#
# Usage: ./sim/ci_regression.sh
#
# Requires: iverilog, vvp (Icarus Verilog 13.0+), python3, numpy

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJ_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"

cd "$PROJ_ROOT"

PSNR_THRESHOLD="${PSNR_THRESHOLD:-30.0}"
SSIM_THRESHOLD="${SSIM_THRESHOLD:-0.85}"
GOLDEN_REF="sim/ref/golden_upscaler.ppm"
OUTPUT_FRAME="sim/output_frame.ppm"

echo "=== upscaler_top CI regression ==="
echo ""

# ── Step 1: Run self-checking testbench ──
echo "── Step 1: Simulation (tb_upscaler_top) ──"
"$SCRIPT_DIR/run_tb_upscaler_top.sh"
echo ""

# ── Step 2: Verify output frame exists ──
if [ ! -f "$OUTPUT_FRAME" ]; then
    echo "FAIL: Output frame not found: $OUTPUT_FRAME"
    exit 1
fi
echo "  Output frame: $OUTPUT_FRAME ($(wc -c < "$OUTPUT_FRAME") bytes)"

# ── Step 3: Image quality check against golden reference ──
echo ""
echo "── Step 2: Quality metrics (verify_frame.py) ──"
python3 scripts/verify_frame.py \
    "$GOLDEN_REF" \
    "$OUTPUT_FRAME" \
    --psnr-threshold "$PSNR_THRESHOLD" \
    --ssim-threshold "$SSIM_THRESHOLD"

EXIT_CODE=$?

echo ""
if [ "$EXIT_CODE" -eq 0 ]; then
    echo "=== CI REGRESSION PASSED ==="
else
    echo "=== CI REGRESSION FAILED ==="
fi

exit "$EXIT_CODE"
