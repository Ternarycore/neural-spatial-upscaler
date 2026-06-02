# CERN Open Hardware Licence Version 2 — Strongly Reciprocal (CERN-OHL-S-2.0)
# SPDX-License-Identifier: CERN-OHL-S-2.0
#
# pnr_tmds.tcl — gw_sh Tcl script for TMDS subsystem P&R + timing
# Neural Spatial Upscaler Module — TernaryCore Edge AI Platform
#
# Run with: gw_sh synth/pnr_tmds.tcl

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
set_option -bit_compress 0
set_option -bit_crc_check 0

# --- Source files ---
add_file -type verilog "rtl/tmds_encoder.v"
add_file -type verilog "rtl/tmds_serialiser.v"
add_file -type verilog "rtl/sync_gen_1080p60.v"
add_file -type verilog "rtl/tmds_subsystem.v"

# --- Constraints ---
add_file -type cst "constraints/tang_nano_9k.cst"
add_file -type sdc "constraints/tmds.sdc"

# --- P&R options ---
set_option -pnr_place_option 1
set_option -pnr_route_option 1
set_option -place_incremental 0
set_option -route_incremental 0

# --- Run synthesis ---
puts "=== Running synthesis ==="
run syn

# --- Run P&R ---
puts "=== Running place-and-route ==="
run pnr

puts "=== P&R complete ==="
