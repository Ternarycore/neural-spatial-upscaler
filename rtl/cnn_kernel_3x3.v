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
    // When WEIGHTS_INCLUDE_FILE is defined, loads weights from the
    // .vh file produced by scripts/gen_weights.py.  Otherwise falls
    // back to the identity pass-through placeholder (centre tap = +1).
    `ifdef WEIGHTS_INCLUDE_FILE
        `include `WEIGHTS_INCLUDE_FILE
    `else
        // Real ternary high-pass kernel — net weight = +1 (5×+1, 4×-1).
        // Every tap is non-zero, so all nine ternary_mac cells contribute
        // real logic to the netlist and none is constant-folded away.
        // On flat image regions the response = centre pixel, so the gradient
        // and ramp test patterns are preserved; edges get enhanced.
        //   +1 -1 +1
        //   -1 +1 -1
        //   +1 -1 +1
        localparam signed [1:0] W_R0C0 =  2'sd1;
        localparam signed [1:0] W_R0C1 = -2'sd1;
        localparam signed [1:0] W_R0C2 =  2'sd1;
        localparam signed [1:0] W_R1C0 = -2'sd1;
        localparam signed [1:0] W_R1C1 =  2'sd1;  // centre tap = +1
        localparam signed [1:0] W_R1C2 = -2'sd1;
        localparam signed [1:0] W_R2C0 =  2'sd1;
        localparam signed [1:0] W_R2C1 = -2'sd1;
        localparam signed [1:0] W_R2C2 =  2'sd1;
    `endif

    // US-016: Nine ternary_mac instances — one per kernel position.
    // Row-major order matching pixel_window[8:0] and localparam weights.
    wire signed [WIDTH:0] mac_out [0:8];

    // Row 0
    ternary_mac #(.WIDTH(WIDTH)) u_mac_r0c0 (
        .pixel (pixel_window[0]),
        .weight(W_R0C0),
        .result(mac_out[0])
    );
    ternary_mac #(.WIDTH(WIDTH)) u_mac_r0c1 (
        .pixel (pixel_window[1]),
        .weight(W_R0C1),
        .result(mac_out[1])
    );
    ternary_mac #(.WIDTH(WIDTH)) u_mac_r0c2 (
        .pixel (pixel_window[2]),
        .weight(W_R0C2),
        .result(mac_out[2])
    );

    // Row 1
    ternary_mac #(.WIDTH(WIDTH)) u_mac_r1c0 (
        .pixel (pixel_window[3]),
        .weight(W_R1C0),
        .result(mac_out[3])
    );
    ternary_mac #(.WIDTH(WIDTH)) u_mac_r1c1 (
        .pixel (pixel_window[4]),
        .weight(W_R1C1),
        .result(mac_out[4])
    );
    ternary_mac #(.WIDTH(WIDTH)) u_mac_r1c2 (
        .pixel (pixel_window[5]),
        .weight(W_R1C2),
        .result(mac_out[5])
    );

    // Row 2
    ternary_mac #(.WIDTH(WIDTH)) u_mac_r2c0 (
        .pixel (pixel_window[6]),
        .weight(W_R2C0),
        .result(mac_out[6])
    );
    ternary_mac #(.WIDTH(WIDTH)) u_mac_r2c1 (
        .pixel (pixel_window[7]),
        .weight(W_R2C1),
        .result(mac_out[7])
    );
    ternary_mac #(.WIDTH(WIDTH)) u_mac_r2c2 (
        .pixel (pixel_window[8]),
        .weight(W_R2C2),
        .result(mac_out[8])
    );

    wire signed [12:0] mac_sum;

    assign mac_sum = {{4{mac_out[0][WIDTH]}}, mac_out[0]}
                   + {{4{mac_out[1][WIDTH]}}, mac_out[1]}
                   + {{4{mac_out[2][WIDTH]}}, mac_out[2]}
                   + {{4{mac_out[3][WIDTH]}}, mac_out[3]}
                   + {{4{mac_out[4][WIDTH]}}, mac_out[4]}
                   + {{4{mac_out[5][WIDTH]}}, mac_out[5]}
                   + {{4{mac_out[6][WIDTH]}}, mac_out[6]}
                   + {{4{mac_out[7][WIDTH]}}, mac_out[7]}
                   + {{4{mac_out[8][WIDTH]}}, mac_out[8]};

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            kernel_out       <= {WIDTH{1'b0}};
            kernel_out_valid <= 1'b0;
        end else begin
            if (mac_sum[12]) begin
                kernel_out <= {WIDTH{1'b0}};
            end else if (mac_sum > 13'sd255) begin
                kernel_out <= {WIDTH{1'b1}};
            end else begin
                kernel_out <= mac_sum[WIDTH-1:0];
            end
            kernel_out_valid <= 1'b1;
        end
    end

endmodule

`default_nettype wire
