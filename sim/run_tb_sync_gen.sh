#!/usr/bin/env bash
# CERN Open Hardware Licence Version 2 — Strongly Reciprocal (CERN-OHL-S-2.0)
# SPDX-License-Identifier: CERN-OHL-S-2.0
#
# run_tb_sync_gen.sh — Deterministic regression for sync_gen_1080p60.v
# Neural Spatial Upscaler Module — TernaryCore Edge AI Platform
#
# Requires: iverilog, vvp (Icarus Verilog 13.0+)
#
# Usage: ./sim/run_tb_sync_gen.sh
#   — Compiles rtl/sync_gen_1080p60.v + sim/tb_sync_gen.v
#   — Runs self-checking testbench (14 tests)
#   — Generates sim/tb_sync_gen.vcd waveform dump
#   — Exits zero on pass, non-zero on assertion failure

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJ_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"

cd "$PROJ_ROOT"

echo "=== sync_gen regression ==="
echo "compile: rtl/sync_gen_1080p60.v + sim/tb_sync_gen.v"

iverilog -Wall -g2012 -o sim/tb_sync_gen.vvp \
    rtl/sync_gen_1080p60.v \
    sim/tb_sync_gen.v

echo "run: sim/tb_sync_gen.vvp"
echo ""

vvp sim/tb_sync_gen.vvp

EXIT_CODE=$?

echo ""
echo "=== VCD dump: sim/tb_sync_gen.vcd ==="
ls -lh sim/tb_sync_gen.vcd 2>/dev/null || echo "(no VCD)"

exit "$EXIT_CODE"
