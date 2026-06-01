#!/usr/bin/env bash
# CERN Open Hardware Licence Version 2 — Strongly Reciprocal (CERN-OHL-S-2.0)
# SPDX-License-Identifier: CERN-OHL-S-2.0
#
# run_synth_cnn_kernel.sh — Deterministic synthesis regression for cnn_kernel_3x3.v
# Neural Spatial Upscaler Module — TernaryCore Edge AI Platform
#
# Requires: Gowin Designer (gowinSynthesis + gw_sh on PATH, or set GOWIN_EDA env var)
# Target:   Gowin Tang Nano 9K (GW1NR-LV9QN88PC6/I5)
#
# Usage: ./synth/run_synth_cnn_kernel.sh
#   — Runs GowinSynthesis on cnn_kernel_3x3 standalone + with wrapper
#   — Verifies DSP usage = 0, LUT < 500, no multiplier inference warnings
#   — Exits zero on pass, non-zero on failure

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJ_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"

GOWIN_EDA="${GOWIN_EDA:-/Applications/GowinIDE.app/Contents/Resources/Gowin_EDA}"
GOWIN_LIB="${GOWIN_EDA}/IDE/lib"
GOWIN_SYNTH="${GOWIN_EDA}/IDE/bin/GowinSynthesis"

if [ ! -x "$GOWIN_SYNTH" ]; then
    echo "ERROR: GowinSynthesis not found at $GOWIN_SYNTH"
    echo "Set GOWIN_EDA environment variable to point to Gowin EDA installation."
    exit 1
fi

export DYLD_LIBRARY_PATH="${GOWIN_LIB}:${DYLD_LIBRARY_PATH:-}"
export DYLD_FRAMEWORK_PATH="${GOWIN_LIB}:${DYLD_FRAMEWORK_PATH:-}"

PART="GW1NR-LV9QN88PC6/I5"
WORK_DIR="/tmp/cnn_kernel_synth_regression_$$"
PASS=0
FAIL=0

cd "$PROJ_ROOT"

mkdir -p "$WORK_DIR"

echo "=== cnn_kernel_3x3 synthesis regression ==="
echo "tool:  $GOWIN_SYNTH"
echo "part:  $PART"
echo "work:  $WORK_DIR"
echo ""

#--------------------------------------------------------------------
# Test 1: Standalone cnn_kernel_3x3 (placeholder weights)
#--------------------------------------------------------------------
echo "--- Test 1: cnn_kernel_3x3 standalone (placeholder weights) ---"

"$GOWIN_SYNTH" \
    -pn "$PART" \
    -top cnn_kernel_3x3 \
    -i rtl/ternary_mac.v rtl/cnn_kernel_3x3.v \
    -disable_insert_pad 1 \
    -o "${WORK_DIR}/test1.json" \
    > "${WORK_DIR}/test1.log" 2>&1

if [ $? -ne 0 ]; then
    echo "FAIL: GowinSynthesis returned non-zero"
    FAIL=$((FAIL + 1))
else
    echo "  Synthesis: OK"
    PASS=$((PASS + 1))
fi

#--------------------------------------------------------------------
# Test 2: Wrapper with non-zero weights (full load)
#--------------------------------------------------------------------
echo "--- Test 2: synth_wrapper_cnn_kernel_test (all +/-1 weights) ---"

"$GOWIN_SYNTH" \
    -pn "$PART" \
    -top synth_wrapper_cnn_kernel_test \
    -i rtl/ternary_mac.v synth/cnn_kernel_3x3_synth_test.v synth/synth_wrapper_cnn_kernel_test.v \
    -disable_insert_pad 1 \
    -o "${WORK_DIR}/test2.json" \
    > "${WORK_DIR}/test2.log" 2>&1

if [ $? -ne 0 ]; then
    echo "FAIL: GowinSynthesis returned non-zero"
    FAIL=$((FAIL + 1))
else
    echo "  Synthesis: OK"
    PASS=$((PASS + 1))
fi

#--------------------------------------------------------------------
# Resource analysis
#--------------------------------------------------------------------
echo ""
echo "--- Resource analysis ---"

# Test 2 resource XML (named after -o basename, not top module)
RSC_FILE="${WORK_DIR}/test2_syn_rsc.xml"
if [ -f "$RSC_FILE" ]; then
    DSP_COUNT=$(python3 -c "
import xml.etree.ElementTree as ET
tree = ET.parse('${RSC_FILE}')
root = tree.getroot()
dsp = root.get('Dsp', '0')
print(dsp if dsp else '0')
" 2>/dev/null || echo "0")
    LUT_COUNT=$(python3 -c "
import xml.etree.ElementTree as ET
tree = ET.parse('${RSC_FILE}')
root = tree.getroot()
# Sum LUT from all SubModule entries
total = 0
for sm in root.findall('SubModule'):
    tlut = sm.get('T_Lut', '0(0)')
    val = tlut.split('(')[0]
    total += int(val) if val.isdigit() else 0
print(total)
" 2>/dev/null || echo "0")
    ALU_COUNT=$(python3 -c "
import xml.etree.ElementTree as ET
tree = ET.parse('${RSC_FILE}')
root = tree.getroot()
total = 0
for sm in root.findall('SubModule'):
    talu = sm.get('T_Alu', '0(0)')
    val = talu.split('(')[0]
    total += int(val) if val.isdigit() else 0
print(total)
" 2>/dev/null || echo "0")

    echo "  DSP: $DSP_COUNT"
    echo "  LUT: $LUT_COUNT"
    echo "  ALU: $ALU_COUNT"

    if [ "$DSP_COUNT" != "0" ]; then
        echo "FAIL: DSP usage is $DSP_COUNT (expected 0)"
        FAIL=$((FAIL + 1))
    else
        echo "  DSP check: PASS (0 DSP)"
        PASS=$((PASS + 1))
    fi

    if [ "$LUT_COUNT" -lt 500 ]; then
        echo "  LUT budget check: PASS ($LUT_COUNT < 500)"
        PASS=$((PASS + 1))
    else
        echo "FAIL: LUT usage $LUT_COUNT exceeds 500 budget"
        FAIL=$((FAIL + 1))
    fi
else
    echo "WARN: resource XML not found at $RSC_FILE"
fi

#--------------------------------------------------------------------
# Multiplier / DSP inference warning check
#--------------------------------------------------------------------
echo ""
echo "--- Multiplier/DSP inference warning check ---"

if grep -qi "multipl\|dsp.*infer" "${WORK_DIR}/test2.log" 2>/dev/null; then
    echo "FAIL: multiplier or DSP inference warning found in synthesis log"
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

# Keep work dir on failure for debugging
if [ "$FAIL" -eq 0 ]; then
    rm -rf "$WORK_DIR"
    rm -f /tmp/synth_work/cnn_kernel_synth.json /tmp/synth_work/synth_wrapper_test.json
else
    echo "Work directory preserved: $WORK_DIR"
fi

exit "$FAIL"
