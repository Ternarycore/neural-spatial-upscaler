// CERN Open Hardware Licence Version 2 — Strongly Reciprocal (CERN-OHL-S-2.0)
// SPDX-License-Identifier: CERN-OHL-S-2.0
//
// cnn_kernel_3x3.v — 3x3 ternary CNN convolution tile
// Neural Spatial Upscaler Module — TernaryCore Edge AI Platform
//
// Flattened 3x3 pixel window in, single upscaled pixel out.
// Uses nine ternary_mac.v instances (US-016) with accumulation and
// clamping to [0, 255] (US-017). This skeleton establishes the port
// contract and weight parameterisation.

`default_nettype none

module cnn_kernel_3x3 #(
    parameter WIDTH       = 8,
    parameter KERNEL_SIZE = 3
) (
    input  wire                     clk,
    input  wire                     rst_n,
    input  wire [8:0][WIDTH-1:0]    pixel_window,
    output reg  [WIDTH-1:0]         kernel_out,
    output reg                      kernel_out_valid
);

    // Ternary weights {-1, 0, +1} encoded as 2-bit signed:
    //   2'sd0 =  0
    //   2'sd1 = +1
    //   -2'sd1 = -1  (2'sb11)
    //
    // Row-major order: W_R0C0 is top-left, W_R2C2 is bottom-right.
    localparam signed [1:0] W_R0C0 = 2'sd0;
    localparam signed [1:0] W_R0C1 = 2'sd0;
    localparam signed [1:0] W_R0C2 = 2'sd0;
    localparam signed [1:0] W_R1C0 = 2'sd0;
    localparam signed [1:0] W_R1C1 = 2'sd1;  // centre tap = +1 (identity pass-through placeholder)
    localparam signed [1:0] W_R1C2 = 2'sd0;
    localparam signed [1:0] W_R2C0 = 2'sd0;
    localparam signed [1:0] W_R2C1 = 2'sd0;
    localparam signed [1:0] W_R2C2 = 2'sd0;

    // Skeleton: register the input window and drive identity pass-through.
    // US-016 will instantiate nine ternary_mac.v instances here;
    // US-017 will accumulate and clamp their outputs.
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            kernel_out       <= {WIDTH{1'b0}};
            kernel_out_valid <= 1'b0;
        end else begin
            kernel_out       <= pixel_window[4];  // centre pixel (row 1, col 1) — placeholder
            kernel_out_valid <= 1'b1;
        end
    end

endmodule

`default_nettype wire
