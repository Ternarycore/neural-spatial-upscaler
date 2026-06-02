# CERN Open Hardware Licence Version 2 — Strongly Reciprocal (CERN-OHL-S-2.0)
# SPDX-License-Identifier: CERN-OHL-S-2.0
#
# tmds.sdc — Timing constraints for TMDS subsystem
# Neural Spatial Upscaler Module — TernaryCore Edge AI Platform
#
# Input clock: 27 MHz onboard oscillator (pin 52)
# PLL generates:
#   clk_px   = 74.25 MHz (720p60 pixel clock)
#   clk_tmds = 371.25 MHz (5x pixel clock for OSER10 FCLK)
# PLL parameters: FCLKIN=27, IDIV=4, FBDIV=55, ODIV=1
# VCO = 27 * 55 / 4 = 371.25 MHz

create_clock -name clk_27m -period 37.037 [get_ports clk_27m]
