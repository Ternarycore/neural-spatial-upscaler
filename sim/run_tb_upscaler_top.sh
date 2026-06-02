#!/usr/bin/env bash
# CERN Open Hardware Licence Version 2 — Strongly Reciprocal (CERN-OHL-S-2.0)
# SPDX-License-Identifier: CERN-OHL-S-2.0
#
# run_tb_upscaler_top.sh — Full-chain regression for upscaler_top.v
# Neural Spatial Upscaler Module — TernaryCore Edge AI Platform
#
# Requires: iverilog, vvp (Icarus Verilog 13.0+)
#
# Usage: ./sim/run_tb_upscaler_top.sh
#   — Compiles all RTL modules + gao_cells.v + tb_upscaler_top.v
#   — Runs self-checking testbench (12 tests, 491 checks)
#   — Generates sim/tb_upscaler_top.vcd waveform dump
#   — Exits zero on pass, non-zero on assertion failure

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJ_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"

cd "$PROJ_ROOT"

echo "=== upscaler_top full-chain regression ==="
echo "compile: rtl/*.v + sim/gao_cells.v + sim/tb_upscaler_top.v"

iverilog -Wall -g2012 -o sim/tb_upscaler_top.vvp \
    rtl/line_buffer.v \
    rtl/ternary_mac.v \
    rtl/cnn_kernel_3x3.v \
    rtl/sync_gen_1080p60.v \
    rtl/tmds_encoder.v \
    rtl/tmds_serialiser.v \
    rtl/upscaler_top.v \
    sim/gao_cells.v \
    sim/tb_upscaler_top.v

echo "run: sim/tb_upscaler_top.vvp"
echo ""

vvp sim/tb_upscaler_top.vvp

EXIT_CODE=$?

echo ""
echo "=== VCD dump: sim/tb_upscaler_top.vcd ==="
ls -lh sim/tb_upscaler_top.vcd 2>/dev/null || echo "(no VCD)"

exit "$EXIT_CODE"
