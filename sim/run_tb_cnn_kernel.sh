#!/usr/bin/env bash
# CERN Open Hardware Licence Version 2 — Strongly Reciprocal (CERN-OHL-S-2.0)
# SPDX-License-Identifier: CERN-OHL-S-2.0
#
# run_tb_cnn_kernel.sh — Deterministic regression for cnn_kernel_3x3.v
# Neural Spatial Upscaler Module — TernaryCore Edge AI Platform
#
# Requires: iverilog, vvp (Icarus Verilog 13.0+)
#
# Usage: ./sim/run_tb_cnn_kernel.sh
#   — Compiles rtl/cnn_kernel_3x3.v + rtl/ternary_mac.v + sim/tb_cnn_kernel.v
#   — Runs self-checking testbench (10 tests)
#   — Generates sim/tb_cnn_kernel.vcd waveform dump
#   — Exits zero on pass, non-zero on assertion failure

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJ_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"

cd "$PROJ_ROOT"

echo "=== cnn_kernel_3x3 regression ==="
echo "compile: rtl/cnn_kernel_3x3.v + rtl/ternary_mac.v + sim/tb_cnn_kernel.v"

iverilog -Wall -g2012 -o sim/tb_cnn_kernel.vvp \
    rtl/ternary_mac.v \
    rtl/cnn_kernel_3x3.v \
    sim/tb_cnn_kernel.v

echo "run: sim/tb_cnn_kernel.vvp"
echo ""

vvp sim/tb_cnn_kernel.vvp

EXIT_CODE=$?

echo ""
echo "=== VCD dump: sim/tb_cnn_kernel.vcd ==="
ls -lh sim/tb_cnn_kernel.vcd 2>/dev/null || echo "(no VCD)"

exit "$EXIT_CODE"
