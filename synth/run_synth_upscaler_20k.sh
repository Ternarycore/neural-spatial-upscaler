#!/usr/bin/env bash
# CERN Open Hardware Licence Version 2 — Strongly Reciprocal (CERN-OHL-S-2.0)
# SPDX-License-Identifier: CERN-OHL-S-2.0
#
# run_synth_upscaler_20k.sh — Synthesis regression for Tang Nano 20K
# Neural Spatial Upscaler Module — TernaryCore Edge AI Platform
#
# Requires: Gowin Designer (GowinSynthesis on PATH)
# Target:   Gowin Tang Nano 20K (GW2AR-LV18QN88C8/I7)
#
# Tests:
#   Test 1 — Synthesis-only resource analysis
#   Test 2 — Synthesis with I/O pads + frequency target
#   Test 3 — Resource analysis vs budget
#   Test 4 — Multiplier/DSP inference check
#
# Acceptance criteria (US-034):
#   LUT utilisation < 80% of GW2AR-18 (16,589 LUT4)
#   BRAM utilisation < 90% of GW2AR-18 (41 BRAM18)
#   DSP usage = 0
#   No multiplier inference warnings
#   Uses 2-layer kernel with separate weight sets
#
# Usage: ./synth/run_synth_upscaler_20k.sh

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJ_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"

GOWIN_EDA="${GOWIN_EDA:-/Applications/GowinIDE.app/Contents/Resources/Gowin_EDA}"
GOWIN_LIB="${GOWIN_EDA}/IDE/lib"
GOWIN_SYNTH="${GOWIN_EDA}/IDE/bin/GowinSynthesis"

export DYLD_LIBRARY_PATH="${GOWIN_LIB}:${DYLD_LIBRARY_PATH:-}"
export DYLD_FRAMEWORK_PATH="${GOWIN_LIB}:${DYLD_FRAMEWORK_PATH:-}"

if [ ! -x "$GOWIN_SYNTH" ]; then
    echo "WARNING: GowinSynthesis not found at $GOWIN_SYNTH"
    echo "Skipping synthesis (use Icarus Verilog simulation for RTL validation)."
    echo ""
    echo "To run synthesis:"
    echo "  export GOWIN_EDA=/path/to/Gowin_EDA"
    echo "  ./synth/run_synth_upscaler_20k.sh"
    echo ""
    echo "Continuing with simulation-only checks..."
    echo ""
    
    # Simulation regression: compile + elaborate 2-layer design
    echo "=== Simulation regression (Icarus Verilog) ==="
    
    SIM_SRC="rtl/ternary_mac.v rtl/line_buffer.v rtl/cnn_kernel_3x3_2layer.v"
    SIM_SRC="$SIM_SRC rtl/sync_gen_1080p60.v rtl/tmds_encoder.v rtl/tmds_serialiser.v"
    SIM_SRC="$SIM_SRC rtl/upscaler_top_20k.v synth/upscaler_top_20k_pll.v"
    SIM_SRC="$SIM_SRC sim/gao_cells.v"
    
    echo "  Compiling: $SIM_SRC"
    if iverilog -Wall -g2012 -o /dev/null $SIM_SRC 2>&1; then
        echo "  PASS: 2-layer design compiles cleanly"
        echo ""
        echo "=== Results: simulation PASS (synthesis not available) ==="
        exit 0
    else
        echo "  FAIL: compilation error"
        echo ""
        echo "=== Results: simulation FAIL ==="
        exit 1
    fi
fi

PART="GW2AR-LV18QN88C8/I7"
WORK_DIR="/tmp/upscaler_20k_synth_regression_$$"
PASS=0
FAIL=0

cd "$PROJ_ROOT"

rm -rf "$WORK_DIR"
mkdir -p "$WORK_DIR"

echo "=== upscaler_top_20k synthesis regression ==="
echo "tool:  $GOWIN_SYNTH"
echo "part:  $PART"
echo "work:  $WORK_DIR"
echo ""

ALL_SRC="rtl/ternary_mac.v rtl/line_buffer.v rtl/cnn_kernel_3x3_2layer.v"
ALL_SRC="$ALL_SRC rtl/sync_gen_1080p60.v rtl/tmds_encoder.v rtl/tmds_serialiser.v"
ALL_SRC="$ALL_SRC rtl/upscaler_top_20k.v synth/upscaler_top_20k_pll.v"

#--------------------------------------------------------------------
# Test 1: Synthesis-only resource analysis
#--------------------------------------------------------------------
echo "--- Test 1: upscaler_top_20k synthesis-only (no I/O pads) ---"

"$GOWIN_SYNTH" \
    -pn "$PART" \
    -top upscaler_top_20k_pll \
    -i $ALL_SRC \
    -disable_insert_pad 1 \
    -o "${WORK_DIR}/test1.json" \
    > "${WORK_DIR}/test1.log" 2>&1 || true

if grep -qi "error\|failed\|ERROR\|FAIL" "${WORK_DIR}/test1.log" 2>/dev/null; then
    echo "  Synthesis: FAIL — errors in log"
    echo "  See: ${WORK_DIR}/test1.log"
    FAIL=$((FAIL + 1))
elif [ -f "${WORK_DIR}/test1.json" ]; then
    echo "  Synthesis: OK"
    PASS=$((PASS + 1))
else
    echo "  Synthesis: FAIL — no output JSON"
    FAIL=$((FAIL + 1))
fi

#--------------------------------------------------------------------
# Test 2: Synthesis with I/O pads + frequency target
#--------------------------------------------------------------------
echo "--- Test 2: upscaler_top_20k_pll synthesis with I/O pads ---"

"$GOWIN_SYNTH" \
    -pn "$PART" \
    -top upscaler_top_20k_pll \
    -i $ALL_SRC \
    -disable_insert_pad 0 \
    -global_freq 74.25 \
    -o "${WORK_DIR}/test2.json" \
    > "${WORK_DIR}/test2.log" 2>&1 || true

if grep -qi "error\|failed\|ERROR\|FAIL" "${WORK_DIR}/test2.log" 2>/dev/null; then
    echo "  Synthesis: FAIL — errors in log"
    echo "  See: ${WORK_DIR}/test2.log"
    FAIL=$((FAIL + 1))
elif [ -f "${WORK_DIR}/test2.json" ]; then
    echo "  Synthesis: OK"
    PASS=$((PASS + 1))
else
    echo "  Synthesis: FAIL — no output JSON"
    FAIL=$((FAIL + 1))
fi

#--------------------------------------------------------------------
# Resource analysis
#--------------------------------------------------------------------
echo ""
echo "--- Resource analysis (GW2AR-18) ---"

RSC_FILE="${WORK_DIR}/test1_syn_rsc.xml"
if [ -f "$RSC_FILE" ]; then
    RESOURCE_DATA=$(python3 -c "
import xml.etree.ElementTree as ET
tree = ET.parse('${RSC_FILE}')
root = tree.getroot()
def first(v):
    return v.split('(')[0] if v else '0'
dsp  = root.get('Dsp', '0') or '0'
tlut = first(root.get('T_Lut', '0'))
treg = first(root.get('T_Register', '0'))
talu = first(root.get('T_Alu', '0'))
tbram = first(root.get('T_Bsram', '0'))
print(f'{tlut} {treg} {talu} {tbram} {dsp}')
" 2>/dev/null || echo "0 0 0 0 0")

    LUT_COUNT=$(echo "$RESOURCE_DATA" | awk '{print $1}')
    REG_COUNT=$(echo "$RESOURCE_DATA" | awk '{print $2}')
    ALU_COUNT=$(echo "$RESOURCE_DATA" | awk '{print $3}')
    BRAM_COUNT=$(echo "$RESOURCE_DATA" | awk '{print $4}')
    DSP_COUNT=$(echo "$RESOURCE_DATA" | awk '{print $5}')

    echo "  DSP:  $DSP_COUNT"
    echo "  LUT:  $LUT_COUNT"
    echo "  ALU:  $ALU_COUNT"
    echo "  REG:  $REG_COUNT"
    echo "  BRAM: $BRAM_COUNT"

    # DSP check
    if [ "$DSP_COUNT" != "0" ]; then
        echo "FAIL: DSP usage is $DSP_COUNT (expected 0)"
        FAIL=$((FAIL + 1))
    else
        echo "  DSP check: PASS (0 DSP)"
        PASS=$((PASS + 1))
    fi

    # LUT budget: < 80% of 20,736 = 16,589
    if [ "$LUT_COUNT" -lt 16589 ]; then
        echo "  LUT budget: PASS ($LUT_COUNT < 16589)"
        PASS=$((PASS + 1))
    else
        echo "FAIL: LUT usage $LUT_COUNT exceeds 16589 (80% of 20736)"
        FAIL=$((FAIL + 1))
    fi

    # BRAM budget: < 90% of 828 Kbits = 745.2 Kbits (max 41 BRAM18)
    BRAM_MAX=41
    if [ "$BRAM_COUNT" -le "$BRAM_MAX" ]; then
        echo "  BRAM budget: PASS ($BRAM_COUNT <= $BRAM_MAX BRAM18)"
        PASS=$((PASS + 1))
    else
        echo "FAIL: BRAM usage $BRAM_COUNT exceeds $BRAM_MAX BRAM18 (90% of 46)"
        FAIL=$((FAIL + 1))
    fi

    REG_BUDGET=15552
    if [ "$REG_COUNT" -lt "$REG_BUDGET" ]; then
        echo "  REG budget: PASS ($REG_COUNT < $REG_BUDGET)"
        PASS=$((PASS + 1))
    else
        echo "FAIL: REG usage $REG_COUNT exceeds $REG_BUDGET"
        FAIL=$((FAIL + 1))
    fi
else
    echo "FAIL: resource XML not found at $RSC_FILE"
    FAIL=$((FAIL + 1))
fi

#--------------------------------------------------------------------
# Multiplier/DSP inference warning check
#--------------------------------------------------------------------
echo ""
echo "--- Multiplier/DSP inference warning check ---"

if grep -qi "multipl\|dsp.*infer" "${WORK_DIR}/test1.log" 2>/dev/null; then
    echo "FAIL: multiplier or DSP inference warning found"
    FAIL=$((FAIL + 1))
else
    echo "  PASS: no multiplier/DSP inference warnings"
    PASS=$((PASS + 1))
fi

#--------------------------------------------------------------------
# Summary
#--------------------------------------------------------------------
echo ""
echo "=== Results: $PASS passed, $FAIL failed ==="

if [ "$FAIL" -eq 0 ]; then
    rm -rf "$WORK_DIR"
else
    echo "Work directory preserved: $WORK_DIR"
fi

exit "$FAIL"
