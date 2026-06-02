#!/usr/bin/env bash
# CERN Open Hardware Licence Version 2 — Strongly Reciprocal (CERN-OHL-S-2.0)
# SPDX-License-Identifier: CERN-OHL-S-2.0
#
# run_tb_cnn_kernel_2layer.sh — Deterministic regression for 2-layer CNN kernel
# Neural Spatial Upscaler Module — TernaryCore Edge AI Platform
#
# Requires: Icarus Verilog 13.0+ (iverilog, vvp)
# Usage: ./sim/run_tb_cnn_kernel_2layer.sh

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJ_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"

cd "$PROJ_ROOT"

echo "=== tb_cnn_kernel_2layer regression ==="

SRC="rtl/ternary_mac.v rtl/line_buffer.v rtl/cnn_kernel_3x3_2layer.v sim/tb_cnn_kernel_2layer.v"
VVP="sim/tb_cnn_kernel_2layer.vvp"

iverilog -Wall -g2012 -o "$VVP" $SRC
vvp "$VVP"

# Parse pass/fail from VVP output
if vvp "$VVP" 2>&1 | tee /dev/stderr | grep -q "ALL TESTS PASSED"; then
    echo ""
    echo "=== tb_cnn_kernel_2layer regression PASSED ==="
    exit 0
else
    echo ""
    echo "=== tb_cnn_kernel_2layer regression FAILED ==="
    exit 1
fi
