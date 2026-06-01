#!/usr/bin/env bash
# CERN Open Hardware Licence Version 2 — Strongly Reciprocal (CERN-OHL-S-2.0)
# SPDX-License-Identifier: CERN-OHL-S-2.0
#
# run_tb_line_buffer.sh — Deterministic regression for line_buffer.v
# Neural Spatial Upscaler Module — TernaryCore Edge AI Platform
#
# Requires: iverilog, vvp (Icarus Verilog 13.0+)
#
# Usage: ./sim/run_tb_line_buffer.sh
#   — Compiles rtl/line_buffer.v + sim/tb_line_buffer.v
#   — Runs self-checking testbench (10 tests, 479 checks)
#   — Generates sim/tb_line_buffer.vcd waveform dump
#   — Exits zero on pass, non-zero on assertion failure

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJ_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"

cd "$PROJ_ROOT"

echo "=== line_buffer regression ==="
echo "compile: rtl/line_buffer.v + sim/tb_line_buffer.v"

iverilog -Wall -g2012 -o sim/tb_line_buffer.vvp rtl/line_buffer.v sim/tb_line_buffer.v

echo "run: sim/tb_line_buffer.vvp"
echo ""

vvp sim/tb_line_buffer.vvp

EXIT_CODE=$?

echo ""
echo "=== VCD dump: sim/tb_line_buffer.vcd ==="
ls -lh sim/tb_line_buffer.vcd 2>/dev/null || echo "(no VCD)"

exit "$EXIT_CODE"
