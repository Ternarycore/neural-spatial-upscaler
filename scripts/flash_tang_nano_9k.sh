#!/usr/bin/env bash
# CERN Open Hardware Licence Version 2 — Strongly Reciprocal (CERN-OHL-S-2.0)
# SPDX-License-Identifier: CERN-OHL-S-2.0
#
# flash_tang_nano_9k.sh — Gowin Programmer CLI flash script
# Neural Spatial Upscaler Module — TernaryCore Edge AI Platform
#
# Programs a .fs bitstream to the Tang Nano 9K (GW1NR-LV9QN88PC6/I5)
# internal Flash via Gowin Programmer CLI. Supports SRAM-only (volatile)
# and embedded Flash (non-volatile) programming modes.
#
# Usage:
#   ./scripts/flash_tang_nano_9k.sh [--sram] [--fsFile <path>]
#
#   Default: embFlash Erase,Program,Verify (persistent across power cycles)
#   --sram:  SRAM Program only (volatile, lost on power cycle)
#   --fsFile: path to .fs bitstream (default: synth/impl/pnr/upscaler_top.fs)
#
# Prerequisites:
#   - Gowin IDE installed (default: /Applications/GowinIDE.app)
#   - Tang Nano 9K connected via USB-C
#   - Device detected as Gowin USB Cable on host

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJ_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"

GOWIN_EDA="${GOWIN_EDA:-/Applications/GowinIDE.app/Contents/Resources/Gowin_EDA}"
PROGRAMMER_CLI="${PROGRAMMER_CLI:-${GOWIN_EDA}/Programmer/bin/programmer_cli}"

PART="GW1NR-LV9QN88PC6/I5"
DEVICE_FLAG="GW1NR-9C"
MODE="embflash_verify"

DEFAULT_FS="${PROJ_ROOT}/synth/impl/pnr/upscaler_top.fs"
FS_FILE=""

usage() {
    cat << EOF
Usage: $0 [--sram] [--fsFile <path>] [--device <part>]

Options:
  --sram       SRAM program only (volatile, faster for dev iteration)
  --fsFile     Path to .fs bitstream file
  --device     Device part number (default: GW1NR-9C)
  --scan       Scan for attached cables/devices only
  --help       Show this help

Examples:
  $0                                          # Flash default bitstream to Flash (non-volatile)
  $0 --sram                                   # Program SRAM only (volatile)
  $0 --fsFile ./synth/impl/pnr/upscaler_top.fs  # Flash specific bitstream
  $0 --scan                                   # List attached devices
EOF
    exit 0
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        --sram)      MODE="sram" ;;
        --fsFile)    FS_FILE="$2"; shift ;;
        --device)    DEVICE_FLAG="$2"; shift ;;
        --scan)      SCAN_ONLY=1 ;;
        --help|-h)   usage ;;
        *)           echo "Unknown option: $1"; usage ;;
    esac
    shift
done

FS_FILE="${FS_FILE:-${DEFAULT_FS}}"

PROG_OPTS=(
    --device "$DEVICE_FLAG"
    --cable "Gowin USB CableFT2CH"
)

if [ "${SCAN_ONLY:-0}" = "1" ]; then
    echo "=== Scanning for Gowin devices ==="
    "$PROGRAMMER_CLI" "${PROG_OPTS[@]}" --scan 2>&1 || {
        echo "ERROR: No Gowin device detected. Check USB connection."
        exit 1
    }
    exit 0
fi

echo "=== Gowin Programmer CLI — Tang Nano 9K Flash ==="
echo "tool:     $PROGRAMMER_CLI"
echo "device:   $DEVICE_FLAG"
echo "mode:     $MODE"
echo "bitstream: $FS_FILE"
echo ""

if [ ! -x "$PROGRAMMER_CLI" ]; then
    echo "ERROR: Gowin Programmer CLI not found at $PROGRAMMER_CLI"
    echo ""
    echo "Install Gowin IDE from: https://www.gowinsemi.com/en/support/download_eda/"
    echo "Or set GOWIN_EDA to point to your Gowin installation."
    exit 1
fi

if [ ! -f "$FS_FILE" ]; then
    echo "ERROR: Bitstream file not found: $FS_FILE"
    echo ""
    echo "Run synthesis + P&R first:"
    echo "  ./synth/run_synth_upscaler_top.sh"
    echo ""
    echo "Or for a complete P&R flow (generates .fs):"
    echo "  Open Gowin IDE GUI → New Project → add RTL files → Run Synthesis → Run P&R"
    echo "  Bitstream output location: <project>/impl/pnr/<top>.fs"
    exit 1
fi

echo "Scanning for connected device..."
SCAN_OUTPUT=$("$PROGRAMMER_CLI" "${PROG_OPTS[@]}" --scan 2>&1) || {
    echo "ERROR: No Gowin device detected on USB."
    echo "${SCAN_OUTPUT}"
    echo ""
    echo "Troubleshooting:"
    echo "  1. Ensure Tang Nano 9K is connected via USB-C"
    echo "  2. On macOS, check System Report → USB for 'Gowin USB Cable'"
    echo "  3. Try a different USB port or cable"
    exit 1
}
echo "$SCAN_OUTPUT"

case "$MODE" in
    sram)
        echo ""
        echo "=== Programming SRAM (volatile) ==="
        echo "This mode programs the FPGA SRAM directly."
        echo "The design will be lost on power cycle."
        echo ""
        "$PROGRAMMER_CLI" \
            "${PROG_OPTS[@]}" \
            --run 4 \
            --fsFile "$FS_FILE" \
            --operation_index 2>&1

        echo ""
        echo "SRAM programming complete. FPGA is now running."
        echo "NOTE: Design is volatile — power cycle to revert."
        ;;

    embflash_verify)
        echo ""
        echo "=== Programming embedded Flash (non-volatile) ==="
        echo "This mode erases, programs, and verifies the internal Flash."
        echo "The design will persist across power cycles."
        echo ""
        "$PROGRAMMER_CLI" \
            "${PROG_OPTS[@]}" \
            --run 6 \
            --fsFile "$FS_FILE" \
            --operation_index 2>&1

        echo ""
        echo "Flash programming complete. Design will persist across power cycles."
        echo "Disconnect USB and power cycle the board to test."
        ;;

    *)
        echo "ERROR: Unknown mode: $MODE"
        exit 1
        ;;
esac

echo ""
echo "=== Hardware validation checklist ==="
echo "  1. HDMI display shows stable image (no flicker/sync loss)"
echo "  2. Test pattern visible: vertical color bars cycling R→G→B→W→K"
echo "  3. No visible artifacts, tearing, or frame drops"
echo "  4. Run for >60 minutes to validate thermal stability"
echo "  5. Power cycle the board to verify Flash persistence"
echo ""
echo "See docs/hardware_validation.md for full validation procedure."
