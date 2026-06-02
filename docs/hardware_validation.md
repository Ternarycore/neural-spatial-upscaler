# Hardware Validation Procedure — Tang Nano 9K

**Neural Spatial Upscaler Module — TernaryCore Edge AI Platform**
**CERN-OHL-S-2.0**

## Target Hardware

| Parameter | Value |
|---|---|
| Board | Sipeed Tang Nano 9K |
| FPGA | Gowin GW1NR-LV9QN88PC6/I5 (speed grade -6) |
| Programmer | Gowin USB CableFT2CH (built-in USB-C) |
| Max resolution | 720p60 (74.25 MHz PCLK, 371.25 MHz FCLK) |

> **Known limitation (OQ-001):** Tang Nano 9K cannot sustain 1080p60 TMDS.
> The GW1NR-9 speed-grade -6 OSER10 max FCLK is ~400 MHz, but 1080p60 requires
> 742.5 MHz FCLK. Maximum standard resolution on this hardware is 720p60.
> 1080p60 target requires Tang Nano 20K (GW2AR-18).

## Prerequisites

1. **Gowin IDE** installed (tested with v1.9.11.03 Education)
   - Download from: https://www.gowinsemi.com/en/support/download_eda/
2. **Tang Nano 9K** board with USB-C cable
3. **HDMI display** capable of 720p60 or 1080p60
4. **USB power** (5V) — can be same USB-C cable used for programming

## 1. Build the Bitstream

### Option A: Gowin IDE GUI (recommended for first build)

1. Open Gowin IDE
2. File → New Project → FPGA Design Project
3. Set device to `GW1NR-LV9QN88PC6/I5`
4. Add source files from `rtl/`:
   - `rtl/ternary_mac.v`
   - `rtl/line_buffer.v`
   - `rtl/cnn_kernel_3x3.v`
   - `rtl/sync_gen_1080p60.v`
   - `rtl/tmds_encoder.v`
   - `rtl/tmds_serialiser.v`
   - `rtl/upscaler_top.v`
   - `synth/upscaler_top_pll.v`
5. Set top module to `upscaler_top_pll`
6. Add constraints:
   - `constraints/tang_nano_9k.cst` (physical pins)
   - `constraints/tmds.sdc` (timing)
7. Run Synthesis → Run Place & Route
8. Bitstream output: `<project>/impl/pnr/upscaler_top_pll.fs`

### Option B: Command-line synthesis

```bash
./synth/run_synth_upscaler_top.sh
```

This runs GowinSynthesis standalone. For full P&R + bitstream generation, use the GUI.

## 2. Flash the Bitstream

```bash
# Non-volatile Flash (persists across power cycles)
./scripts/flash_tang_nano_9k.sh --fsFile <path/to/bitstream.fs>

# SRAM-only (volatile, for fast development iteration)
./scripts/flash_tang_nano_9k.sh --sram --fsFile <path/to/bitstream.fs>

# Scan for connected devices only
./scripts/flash_tang_nano_9k.sh --scan
```

### Troubleshooting flashing

| Problem | Solution |
|---|---|
| "No Gowin device detected" | Check USB connection; on macOS verify System Report → USB shows "Gowin USB Cable" |
| "Cannot open device" | Ensure no other programmer instance is running (close Gowin IDE) |
| Flash verify fails | Retry; if persistent, check USB cable quality |

## 3. Hardware Connection

### HDMI Pinout (Tang Nano 9K)

| Signal | FPGA Pin | HDMI Pin |
|---|---|---|
| TMDS Clock + | 69 | 10 |
| TMDS Clock - | 68 | 12 |
| TMDS D0 + (Blue) | 75 | 1 |
| TMDS D0 - (Blue) | 74 | 3 |
| TMDS D1 + (Green) | 73 | 4 |
| TMDS D1 - (Green) | 72 | 6 |
| TMDS D2 + (Red) | 71 | 7 |
| TMDS D2 - (Red) | 70 | 9 |

> **HDMI breakout:** Use Sipeed Tang Nano 9K HDMI daughterboard or wire
> directly to an HDMI connector. The `.cst` file matches the standard
> Sipeed Tang Nano 9K HDMI reference design pinout.

### Power

Power the Tang Nano 9K via the same USB-C cable used for programming (5V).
The board draws <200 mA in normal operation.

## 4. Visual Validation

### Test Patterns

The `upscaler_top_pll.v` wrapper generates a cycling test pattern:

| Pattern | Description | What to verify |
|---|---|---|
| Color bars | Vertical R→G→B→W→K bar sweep | Color channel independence, HDMI color mapping correct |
| Grayscale ramp | Horizontal 0→255 luminance sweep | No banding, smooth gradient, full 8-bit range |
| Checkerboard | 16×16 alternating black/white | Sharp edges, no ghosting or smearing |

Pattern cycles automatically every ~2 seconds. Verify all three patterns
display correctly.

### Acceptance Criteria

- [ ] HDMI display shows stable image with no flicker, sync drop, or tearing
- [ ] All three test patterns render correctly
- [ ] Color mapping correct: R=red channel, G=green channel, B=blue channel
- [ ] No visual artifacts: ghosting, banding, incorrect pixels
- [ ] 720p60 timing stable: no "no signal" or "out of range" messages
- [ ] Run-time ≥ 60 minutes without degradation
- [ ] Power cycle test: design persists in Flash and boots correctly
- [ ] Thermal: FPGA stays below 60°C (warm to touch, not hot)

### Video Capture (optional)

For quantitative validation, capture the HDMI output using a capture card:

```bash
# Save a reference frame (requires capture card at /dev/video0)
ffmpeg -f v4l2 -video_size 1280x720 -i /dev/video0 -frames:v 1 reference.ppm

# Compare against golden reference
# (verify_frame.py — planned, not yet created)
```

## 5. Known Limitations

1. **Resolution:** Tang Nano 9K maximum is 720p60 (not 1080p60). The
   GW1NR-9 speed-grade -6 OSER10 cannot sustain 742.5 MHz FCLK needed
   for 1080p60 TMDS.

2. **Single-layer kernel:** Current bitstream uses a single 3×3 ternary
   CNN kernel layer. Quality improvements require additional layers
   (more LUT budget, planned for Tang Nano 20K phase 2).

3. **Grayscale output:** CNN kernel output is mapped identically to all
   three RGB channels (grayscale). Color upscaling requires separate
   per-channel CNN kernels (3× LUT budget) or chroma sub-sampling
   approach.

4. **No input capture:** Current test pattern is internally generated
   (counter). External video input capture (ADC or digital GPIO) is not
   yet implemented.

## 6. Burn-in Test Protocol

For 60-minute stability validation:

```
1. Flash bitstream (non-volatile)
2. Disconnect programmer USB, power via separate 5V supply (or keep USB-C)
3. Connect HDMI monitor
4. Mark start time: _________
5. Observe for:
   - Any flicker or sync loss events (count: ______)
   - Frame corruption artifacts (count: ______)
   - HDMI signal loss / "no signal" events (count: ______)
6. Check at t=5, 10, 15, 30, 45, 60 minutes
7. Record ambient temperature: ____°C
8. Record FPGA temperature (touch test): warm / hot / very hot
9. End time: _________
10. Result: PASS / FAIL

Sign-off: _____________________  Date: _________
```

## References

- [Gowin GW1NR-9 Datasheet (DS100)](https://www.gowinsemi.com/en/support/datasheet/)
- [DVI 1.0 Specification](https://www.ddwg.org/)
- [CTA-861 1080p60 Video Timing](https://www.cta.tech/)
- Sipeed Tang Nano 9K HDMI reference design (`hdmi.cst`, `svo_hdmi_top.v`)
