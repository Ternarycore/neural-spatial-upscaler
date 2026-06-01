// CERN Open Hardware Licence Version 2 — Strongly Reciprocal (CERN-OHL-S-2.0)
// SPDX-License-Identifier: CERN-OHL-S-2.0
//
// line_buffer.v — BRAM sliding window line buffer
// Neural Spatial Upscaler Module — TernaryCore Edge AI Platform

`default_nettype none

module line_buffer #(
    parameter WIDTH  = 8,
    parameter HEIGHT = 240,
    parameter LINES  = 3
) (
    input  wire                     clk,
    input  wire                     rst_n,
    input  wire [WIDTH-1:0]         pixel_in,
    input  wire                     pixel_in_valid,
    output wire [2:0][WIDTH-1:0]    line_out,
    output wire                     window_ready
);

    assign line_out     = '0;
    assign window_ready = 1'b0;

endmodule

`default_nettype wire
