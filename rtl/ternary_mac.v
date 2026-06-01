// CERN Open Hardware Licence Version 2 — Strongly Reciprocal (CERN-OHL-S-2.0)
// SPDX-License-Identifier: CERN-OHL-S-2.0
//
// ternary_mac.v — Ternary Multiply-Accumulate Core
// Neural Spatial Upscaler Module — TernaryCore Edge AI Platform
//
// Multiplier-free ternary multiply unit. Given an unsigned pixel value and
// a signed 2-bit weight {-1, 0, +1}, produces the signed product in a single
// combinational path. No DSP blocks, multipliers, or block RAM — synthesises
// to pure LUT logic.
//
// Shared core maintained at shepherdscientific/ternarycore.

`default_nettype none

module ternary_mac #(
    parameter WIDTH = 8
) (
    input  wire [WIDTH-1:0]         pixel,
    input  wire signed [1:0]        weight,
    output wire signed [WIDTH:0]    result
);

    wire signed [WIDTH:0] pixel_signed;

    assign pixel_signed = {1'b0, pixel};

    assign result = (weight ==  2'sd1) ?  pixel_signed :
                    (weight == -2'sd1) ? -pixel_signed :
                    {WIDTH+1{1'b0}};

endmodule

`default_nettype wire
