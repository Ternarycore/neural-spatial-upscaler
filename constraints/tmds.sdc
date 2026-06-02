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

# PLL-generated clocks for 720p60
# PLL: FCLKIN=27, IDIV_SEL=4, FBDIV_SEL=55, ODIV_SEL=1, DYN_SDIV_SEL=5
# VCO = 27 * 55 / 4 = 371.25 MHz
# CLKOUT  = VCO / 1 = 371.25 MHz (clk_tmds, drives CLKOUTD source)
# CLKOUTD = VCO / 5 = 74.25 MHz  (clk_px via DYN_SDIV_SEL=5)
create_generated_clock -name clk_px   -source [get_ports clk_27m] -divide_by 5 [get_nets {u_pll/CLKOUTD}]
create_generated_clock -name clk_tmds -source [get_ports clk_27m]                 [get_nets {u_pll/CLKOUT}]
