# Neural Spatial Upscaler Module

**TernaryCore Edge AI Platform — Product Track 2**
*Powered by the TernaryCore ternary\_mac.v convolutional accelerator*

---

## Overview

The Neural Spatial Upscaler is a compact inline pass-through FPGA module that performs real-time spatial super-resolution using localised ternary convolutional neural network (CNN) kernels synthesised directly onto Gowin FPGA fabric. There is no external DDR memory, no CPU softcore inference loop, and no frame-buffer latency — the upscaling pipeline is a pure RTL datapath clocked at the pixel clock frequency.

**Target MSRP:** $15–$25
**Target Hardware:** Gowin Tang Nano 9K / Tang Nano 20K
**License:** CERN-OHL-S v2

---

## Core Technical Approach

| Stage | Implementation |
|---|---|
| Input capture | Incoming 240p video stream → BRAM sliding line-buffer array |
| Compute | `ternary_mac.v` convolutional kernel array (1.58-bit ternary weights, multiplier-free) |
| Output | Native 1080p TMDS differential signal via FPGA LVDS I/O |
| Latency | Single system clock cycle end-to-end (no frame store) |
| External memory | None — BRAM-only pipeline |

The ternary MAC array executes spatial interpolation math with uniform power draw, eliminating the dynamic power signatures exploitable by Differential Power Analysis — a property inherited from the TernaryCore PQC architecture.

---

## Target Markets

- **Retro gaming console modification** — inline 240p → 1080p upscaler replacing discrete ASIC solutions (OSSC, RetroTINK) with an open, reconfigurable FPGA alternative
- **FPV drone telemetry** — real-time reconstruction of low-bandwidth compressed video streams at the ground station receiver

---

## Relationship to TernaryCore Platform

This module is one of two Crowd Supply launch products for the TernaryCore platform. The same Tang Nano hardware that runs the spatial upscaler bitstream can be reflashed with the TernaryCore PQC secure element firmware (`USE_TERNARYCORE_SE`), giving backers a dual-use edge AI + zero-trust cryptographic development platform.

See also:
- [`shepherdscientific/ternarycore`](https://github.com/shepherdscientific/ternarycore) — RTL core, `ternary_mac.v`, Artix-7 block designs
- [`shepherdscientific/wallet-hardware`](https://github.com/shepherdscientific/wallet-hardware) — PQC wallet firmware, HAL, UI state machine
- [`shepherdscientific/pqc-secure-element`](https://github.com/shepherdscientific/pqc-secure-element) — Tang Nano 9K PicoRV32 + PQC accelerator pipeline

---

## Repository Structure (planned)

```
rtl/
  ternary_mac.v          — Ternary multiply-accumulate core (shared with ternarycore)
  line_buffer.v          — BRAM sliding window line buffer (3-line, parameterised width)
  cnn_kernel_3x3.v       — 3×3 ternary CNN convolution tile
  upscaler_top.v         — Top-level: input capture → kernel array → TMDS output
  tmds_encoder.v         — TMDS differential encoder (10b per channel)
  tmds_serialiser.v      — LVDS serialiser using Gowin OSER10 primitives
sim/
  tb_line_buffer.v       — Testbench: line buffer fill/drain cycles
  tb_cnn_kernel.v        — Testbench: kernel output verification against reference
  tb_upscaler_top.v      — Full-chain simulation: 240p frame in → 1080p frame out
  ref/                   — Reference output frames for sim regression
constraints/
  tang_nano_9k.cst       — Physical pin constraints (Tang Nano 9K)
  tang_nano_20k.cst      — Physical pin constraints (Tang Nano 20K)
  timing.sdc             — Timing constraints: pixel clock, TMDS bit clock
scripts/
  gen_weights.py         — Quantise float CNN weights → 1.58-bit ternary {-1, 0, +1} LUT
  verify_frame.py        — PSNR/SSIM diff between sim output and reference frame
  flash.sh               — Gowin Programmer CLI flash script
docs/
  architecture.md        — Datapath block diagram and pipeline stage description
  bom.md                 — Bill of materials (Tang Nano 9K / 20K variants)
  benchmarks.md          — GOPS/W measurements vs. Jetson Orin Nano baseline
prd.json                 — Product requirements (Ralph implementation spec)
```

---

## Build Status

| Track | Status |
|---|---|
| `ternary_mac.v` baseline (shared RTL) | ✅ Verified on physical Tang Nano 9K fabric |
| BRAM line-buffer synthesis | 🚧 In progress — timing closure for 1080p TMDS |
| CNN kernel array | 🔜 Pending line-buffer lock |
| TMDS output | 🔜 Pending kernel integration |
| Tang Nano 20K port | 🔜 Phase 2 |

---

## License

Neural Spatial Upscaler is **dual-licensed**.

**Open source — CERN Open Hardware Licence v2, Strongly Reciprocal (CERN-OHL-S v2):** the hardware equivalent of the GPL — all modifications and products built from this design must remain available under the same terms. See [LICENSE](./LICENSE). `SPDX-License-Identifier: CERN-OHL-S-2.0`

**Commercial:** if CERN-OHL-S reciprocity does not fit your product (e.g. combining this core with proprietary RTL in a closed bitstream), a commercial license is available from TernaryCore, Inc. — **licensing@ternarycore.io**.

Copyright © 2026 **TernaryCore, Inc.**, sole copyright holder, which reserves the right to license this work under terms other than CERN-OHL-S, including proprietary terms.

### Contributing

Contributions are accepted under the [Contributor License Agreement](CLA.md), which keeps the project both open and commercially licensable while you retain copyright. PRs without an agreed CLA cannot be merged.

