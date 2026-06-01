// CERN Open Hardware Licence Version 2 — Strongly Reciprocal (CERN-OHL-S-2.0)
// SPDX-License-Identifier: CERN-OHL-S-2.0
//
// synth_wrapper_cnn_kernel_test.v — Synthesis wrapper for cnn_kernel_3x3_synth_test
// Drives all inputs with LUT-free port mapping. Not for implementation.

`default_nettype none

module synth_wrapper_cnn_kernel_test (
    input  wire          clk,
    input  wire          rst_n,
    input  wire  [7:0]   p00, p01, p02,
    input  wire  [7:0]   p10, p11, p12,
    input  wire  [7:0]   p20, p21, p22,
    output wire  [7:0]   pixel_out,
    output wire           pixel_valid
);

    wire [8:0][7:0] pixel_window;

    assign pixel_window[0] = p00;
    assign pixel_window[1] = p01;
    assign pixel_window[2] = p02;
    assign pixel_window[3] = p10;
    assign pixel_window[4] = p11;
    assign pixel_window[5] = p12;
    assign pixel_window[6] = p20;
    assign pixel_window[7] = p21;
    assign pixel_window[8] = p22;

    cnn_kernel_3x3_synth_test #(
        .WIDTH(8),
        .KERNEL_SIZE(3)
    ) u_cnn (
        .clk             (clk),
        .rst_n           (rst_n),
        .pixel_window    (pixel_window),
        .kernel_out      (pixel_out),
        .kernel_out_valid(pixel_valid)
    );

endmodule

`default_nettype wire
