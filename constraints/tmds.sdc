# CERN Open Hardware Licence Version 2 — Strongly Reciprocal (CERN-OHL-S-2.0)
# SPDX-License-Identifier: CERN-OHL-S-2.0
#
# tmds.sdc — Timing constraints for TMDS subsystem
# Neural Spatial Upscaler Module — TernaryCore Edge AI Platform
#
# Input clock: 27 MHz onboard oscillator (pin 52)
# Clock tree (720p60):
#   rPLL  : IDIV_SEL=3, FBDIV_SEL=54, ODIV_SEL=2
#           CLKOUT = 27 * (54+1)/(3+1) = 371.25 MHz  -> clk_tmds (OSER10 FCLK)
#           VCO    = CLKOUT * 2 = 742.5 MHz (in 400-1200 MHz range)
#   CLKDIV: DIV_MODE="5"  ->  clk_px = CLKOUT/5 = 74.25 MHz (pixel clock)
#
# Only the 27 MHz primary input is constrained here; Gowin's timing engine
# automatically derives the rPLL CLKOUT and CLKDIV pixel clock from the
# primitive parameters. (The previous CLKOUTD-based generated clocks were
# removed — the odd /5 pixel divide now comes from a dedicated CLKDIV.)

create_clock -name clk_27m -period 37.037 [get_ports {clk_27m}]
