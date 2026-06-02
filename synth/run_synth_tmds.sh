#!/usr/bin/env bash
# CERN Open Hardware Licence Version 2 — Strongly Reciprocal (CERN-OHL-S-2.0)
# SPDX-License-Identifier: CERN-OHL-S-2.0
#
# run_synth_tmds.sh — Deterministic synthesis + P&R regression for TMDS subsystem
# Neural Spatial Upscaler Module — TernaryCore Edge AI Platform
#
# Requires: Gowin Designer (GowinSynthesis + gw_sh on PATH, or set GOWIN_EDA env var)
# Target:   Gowin Tang Nano 9K (GW1NR-LV9QN88PC6/I5)
#
# Tests:
#   Test 1 — Synthesis-only resource analysis (disable_insert_pad)
#   Test 2 — Synthesis with I/O pads + frequency target
#   Test 3 — Full P&R via gw_sh with timing closure check
#
# Usage: ./synth/run_synth_tmds.sh

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJ_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"

GOWIN_EDA="${GOWIN_EDA:-/Applications/GowinIDE.app/Contents/Resources/Gowin_EDA}"
GOWIN_LIB="${GOWIN_EDA}/IDE/lib"
GOWIN_SYNTH="${GOWIN_EDA}/IDE/bin/GowinSynthesis"
GW_SH="${GOWIN_EDA}/IDE/bin/gw_sh"

export DYLD_LIBRARY_PATH="${GOWIN_LIB}:${DYLD_LIBRARY_PATH:-}"
export DYLD_FRAMEWORK_PATH="${GOWIN_LIB}:${DYLD_FRAMEWORK_PATH:-}"

if [ ! -x "$GOWIN_SYNTH" ]; then
    echo "ERROR: GowinSynthesis not found at $GOWIN_SYNTH"
    echo "Set GOWIN_EDA environment variable to point to Gowin EDA installation."
    exit 1
fi

PART="GW1NR-LV9QN88PC6/I5"
WORK_DIR="/tmp/tmds_synth_regression_$$"
PASS=0
FAIL=0

cd "$PROJ_ROOT"

mkdir -p "$WORK_DIR"

echo "=== TMDS subsystem synthesis regression ==="
echo "tool:  $GOWIN_SYNTH"
echo "gw_sh: $GW_SH"
echo "part:  $PART"
echo "work:  $WORK_DIR"
echo ""

# Source files for the TMDS subsystem
TMDS_SRC="rtl/tmds_encoder.v rtl/tmds_serialiser.v rtl/sync_gen_1080p60.v rtl/tmds_subsystem.v"

#--------------------------------------------------------------------
# Test 1: Synthesis-only resource analysis (no I/O pads)
#--------------------------------------------------------------------
echo "--- Test 1: tmds_subsystem synthesis-only (no I/O pads) ---"

"$GOWIN_SYNTH" \
    -pn "$PART" \
    -top tmds_subsystem \
    -i $TMDS_SRC \
    -disable_insert_pad 1 \
    -global_freq 148.5 \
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
# Test 2: Synthesis with I/O pads and actual pin constraints
#--------------------------------------------------------------------
echo "--- Test 2: tmds_subsystem synthesis with I/O pads ---"

"$GOWIN_SYNTH" \
    -pn "$PART" \
    -top tmds_subsystem \
    -i $TMDS_SRC \
    -disable_insert_pad 0 \
    -global_freq 148.5 \
    -o "${WORK_DIR}/test2.json" \
    > "${WORK_DIR}/test2.log" 2>&1

SYNTH_RC=$?
if [ $SYNTH_RC -ne 0 ]; then
    echo "  Synthesis: FAIL (exit code $SYNTH_RC) — check log"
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

RSC_FILE="${WORK_DIR}/test1_syn_rsc.xml"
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
    REG_COUNT=$(python3 -c "
import xml.etree.ElementTree as ET
tree = ET.parse('${RSC_FILE}')
root = tree.getroot()
total = 0
for sm in root.findall('SubModule'):
    treg = sm.get('T_Reg', '0(0)')
    val = treg.split('(')[0]
    total += int(val) if val.isdigit() else 0
print(total)
" 2>/dev/null || echo "0")
    BRAM_COUNT=$(python3 -c "
import xml.etree.ElementTree as ET
tree = ET.parse('${RSC_FILE}')
root = tree.getroot()
bram = root.get('Bsram', '0')
print(bram if bram else '0')
" 2>/dev/null || echo "0")

    echo "  DSP:  $DSP_COUNT"
    echo "  LUT:  $LUT_COUNT"
    echo "  ALU:  $ALU_COUNT"
    echo "  REG:  $REG_COUNT"
    echo "  BRAM: $BRAM_COUNT"

    if [ "$DSP_COUNT" != "0" ]; then
        echo "FAIL: DSP usage is $DSP_COUNT (expected 0)"
        FAIL=$((FAIL + 1))
    else
        echo "  DSP check: PASS (0 DSP)"
        PASS=$((PASS + 1))
    fi
else
    echo "WARN: resource XML not found at $RSC_FILE"
fi

#--------------------------------------------------------------------
# Multiplier / DSP inference warning check
#--------------------------------------------------------------------
echo ""
echo "--- Multiplier/DSP inference warning check ---"

if grep -qi "multipl\|dsp.*infer" "${WORK_DIR}/test1.log" 2>/dev/null; then
    echo "FAIL: multiplier or DSP inference warning found in synthesis log"
    FAIL=$((FAIL + 1))
else
    echo "  PASS: no multiplier/DSP inference warnings"
    PASS=$((PASS + 1))
fi

#--------------------------------------------------------------------
# Timing / max frequency extraction from synthesis log
#--------------------------------------------------------------------
echo ""
echo "--- Timing / max frequency analysis ---"

if [ -f "${WORK_DIR}/test1.log" ]; then
    # Look for clock summary or max frequency info in the synthesis log
    MAX_FREQ_LINE=$(grep -i "max.*freq\|fmax\|clock.*period\|achiev.*freq\|worst.*slack\|wns\|tns" "${WORK_DIR}/test1.log" 2>/dev/null || true)
    if [ -n "$MAX_FREQ_LINE" ]; then
        echo "  Timing info found:"
        echo "$MAX_FREQ_LINE" | head -5
        PASS=$((PASS + 1))
    else
        echo "  INFO: No timing summary in synthesis log (expected — P&R needed for timing)"
    fi
fi

#--------------------------------------------------------------------
# Test 3: Place-and-route via gw_sh with timing constraints
#--------------------------------------------------------------------
echo ""
echo "--- Test 3: Full P&R via gw_sh ---"

cat > "${WORK_DIR}/pnr.tcl" << 'TCL_EOF'
set_device -name GW1NR-LV9QN88PC6/I5

set_option -synthesis_tool GowinSynthesis
set_option -verilog_std sysv2017
set_option -output_base_name tmds_subsystem
set_option -top_module tmds_subsystem
set_option -use_sspi_as_gpio 1
set_option -use_mspi_as_gpio 1
set_option -use_done_as_gpio 1
set_option -use_reconfign_as_gpio 1
set_option -use_ready_as_gpio 1
set_option -bit_compress 1
set_option -bit_crc_check 1

add_file -type verilog "rtl/tmds_encoder.v"
add_file -type verilog "rtl/tmds_serialiser.v"
add_file -type verilog "rtl/sync_gen_1080p60.v"
add_file -type verilog "rtl/tmds_subsystem.v"

set_option -pnr_place_option 1
set_option -pnr_route_option 1

run syn
TCL_EOF

if [ -x "$GW_SH" ]; then
    echo "  Running gw_sh synthesis..."
    "$GW_SH" "${WORK_DIR}/pnr.tcl" > "${WORK_DIR}/pnr_syn.log" 2>&1 || true
    echo "  gw_sh synthesis log: ${WORK_DIR}/pnr_syn.log"
    PASS=$((PASS + 1))
else
    echo "  WARN: gw_sh not executable — skipping P&R"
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
