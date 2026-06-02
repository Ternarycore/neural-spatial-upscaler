#!/usr/bin/env bash
# CERN Open Hardware Licence Version 2 — Strongly Reciprocal (CERN-OHL-S-2.0)
# SPDX-License-Identifier: CERN-OHL-S-2.0
#
# run_tb_tmds_encoder.sh — Deterministic regression for tmds_encoder.v
# Neural Spatial Upscaler Module — TernaryCore Edge AI Platform
#
# Requires: iverilog, vvp (Icarus Verilog 13.0+)
#
# Usage: ./sim/run_tb_tmds_encoder.sh
#   — Compiles rtl/tmds_encoder.v + sim/tb_tmds_encoder.v
#   — Runs self-checking testbench (10 tests)
#   — Generates sim/tb_tmds_encoder.vcd waveform dump
#   — Exits zero on pass, non-zero on assertion failure

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJ_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"

cd "$PROJ_ROOT"

echo "=== tmds_encoder regression ==="
echo "compile: rtl/tmds_encoder.v + sim/tb_tmds_encoder.v"

iverilog -Wall -g2012 -o sim/tb_tmds_encoder.vvp \
    rtl/tmds_encoder.v \
    sim/tb_tmds_encoder.v

echo "run: sim/tb_tmds_encoder.vvp"
echo ""

vvp sim/tb_tmds_encoder.vvp

EXIT_CODE=$?

echo ""
echo "=== VCD dump: sim/tb_tmds_encoder.vcd ==="
ls -lh sim/tb_tmds_encoder.vcd 2>/dev/null || echo "(no VCD)"

exit "$EXIT_CODE"
