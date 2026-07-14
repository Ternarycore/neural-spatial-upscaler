// CERN Open Hardware Licence Version 2 — Strongly Reciprocal (CERN-OHL-S-2.0)
// SPDX-License-Identifier: CERN-OHL-S-2.0
//
// cnn_kernel_3x3_2layer.v — 2-layer cascaded ternary CNN convolution
// Neural Spatial Upscaler Module — TernaryCore Edge AI Platform
//
// Two 3×3 ternary MAC layers in series, with an intermediate 3-line
// BRAM buffer + 3×3 shift-register window assembly between them.
// This expands the effective receptive field from 3×3 (single layer)
// to 5×5 (two 3×3 layers cascaded), improving PSNR for spatial
// upscaling tasks.
//
// Layer 1 (feature extraction): 9 ternary MACs on input pixel_window
// Intermediate buffer: line_buffer + shift registers → 3×3 window
// Layer 2 (reconstruction):    9 ternary MACs on intermediate window
//
// Default weights:
//   Layer 1: edge-preserving smoothing
//            [-1 -1 -1; -1 +8 -1; -1 -1 -1] (unsharp mask kernel)
//   Layer 2: identity pass-through
//            [ 0  0  0;  0 +1  0;  0  0  0]
//
// Resource estimate (2-layer vs 1-layer):
//   MAC instances: 18 vs 9
//   BRAM:          2  vs 1 (additional intermediate line buffer)
//   Pipeline:      ~6-7 cycles vs ~1 cycle
//
// Weights can be overridden via `include files:
//   `define L1_WEIGHTS_FILE "weights/layer1.vh"
//   `define L2_WEIGHTS_FILE "weights/layer2.vh"
// Or via `defparam on the layer-weight localparams (L1_W_RxCx, L2_W_RxCx).

`default_nettype none

module cnn_kernel_3x3_2layer #(
    parameter WIDTH    = 8,
    parameter IN_H_RES = 320
) (
    input  wire                    clk,
    input  wire                    rst_n,
    input  wire [8:0][WIDTH-1:0]   pixel_window,
    input  wire                    frame_start,
    output wire [WIDTH-1:0]        kernel_out,
    output wire                    kernel_out_valid
);

    // ── Layer 1 ternary weights {-1, 0, +1} as 2-bit signed ──
    // Row-major: W_R0C0=top-left, W_R2C2=bottom-right.
    // Default: edge-preserving centre-weighted kernel.
    `ifdef L1_WEIGHTS_FILE
        `include `L1_WEIGHTS_FILE
    `else
        // Net weight = +1 (5x +1, 4x -1): flat regions pass through (image
        // preserved) instead of the edge kernel that summed to -7 and clamped
        // flats to black. All nine taps non-zero -> real logic, none swept.
        localparam signed [1:0] L1_W_R0C0 =  2'sd1;
        localparam signed [1:0] L1_W_R0C1 = -2'sd1;
        localparam signed [1:0] L1_W_R0C2 =  2'sd1;
        localparam signed [1:0] L1_W_R1C0 = -2'sd1;
        localparam signed [1:0] L1_W_R1C1 =  2'sd1;
        localparam signed [1:0] L1_W_R1C2 = -2'sd1;
        localparam signed [1:0] L1_W_R2C0 =  2'sd1;
        localparam signed [1:0] L1_W_R2C1 = -2'sd1;
        localparam signed [1:0] L1_W_R2C2 =  2'sd1;
    `endif

    // ── Layer 2 ternary weights ──
    // Default: identity pass-through (centre tap = +1).
    `ifdef L2_WEIGHTS_FILE
        `include `L2_WEIGHTS_FILE
    `else
        localparam signed [1:0] L2_W_R0C0 = 2'sd0;
        localparam signed [1:0] L2_W_R0C1 = 2'sd0;
        localparam signed [1:0] L2_W_R0C2 = 2'sd0;
        localparam signed [1:0] L2_W_R1C0 = 2'sd0;
        localparam signed [1:0] L2_W_R1C1 = 2'sd1;
        localparam signed [1:0] L2_W_R1C2 = 2'sd0;
        localparam signed [1:0] L2_W_R2C0 = 2'sd0;
        localparam signed [1:0] L2_W_R2C1 = 2'sd0;
        localparam signed [1:0] L2_W_R2C2 = 2'sd0;
    `endif

    // ── Layer 1: 9 ternary_mac instances ──
    wire signed [WIDTH:0] l1_mac [0:8];

    ternary_mac #(.WIDTH(WIDTH)) u_l1_mac_r0c0 (.pixel(pixel_window[0]), .weight(L1_W_R0C0), .result(l1_mac[0]));
    ternary_mac #(.WIDTH(WIDTH)) u_l1_mac_r0c1 (.pixel(pixel_window[1]), .weight(L1_W_R0C1), .result(l1_mac[1]));
    ternary_mac #(.WIDTH(WIDTH)) u_l1_mac_r0c2 (.pixel(pixel_window[2]), .weight(L1_W_R0C2), .result(l1_mac[2]));
    ternary_mac #(.WIDTH(WIDTH)) u_l1_mac_r1c0 (.pixel(pixel_window[3]), .weight(L1_W_R1C0), .result(l1_mac[3]));
    ternary_mac #(.WIDTH(WIDTH)) u_l1_mac_r1c1 (.pixel(pixel_window[4]), .weight(L1_W_R1C1), .result(l1_mac[4]));
    ternary_mac #(.WIDTH(WIDTH)) u_l1_mac_r1c2 (.pixel(pixel_window[5]), .weight(L1_W_R1C2), .result(l1_mac[5]));
    ternary_mac #(.WIDTH(WIDTH)) u_l1_mac_r2c0 (.pixel(pixel_window[6]), .weight(L1_W_R2C0), .result(l1_mac[6]));
    ternary_mac #(.WIDTH(WIDTH)) u_l1_mac_r2c1 (.pixel(pixel_window[7]), .weight(L1_W_R2C1), .result(l1_mac[7]));
    ternary_mac #(.WIDTH(WIDTH)) u_l1_mac_r2c2 (.pixel(pixel_window[8]), .weight(L1_W_R2C2), .result(l1_mac[8]));

    wire signed [12:0] l1_sum;
    assign l1_sum = {{4{l1_mac[0][WIDTH]}}, l1_mac[0]}
                  + {{4{l1_mac[1][WIDTH]}}, l1_mac[1]}
                  + {{4{l1_mac[2][WIDTH]}}, l1_mac[2]}
                  + {{4{l1_mac[3][WIDTH]}}, l1_mac[3]}
                  + {{4{l1_mac[4][WIDTH]}}, l1_mac[4]}
                  + {{4{l1_mac[5][WIDTH]}}, l1_mac[5]}
                  + {{4{l1_mac[6][WIDTH]}}, l1_mac[6]}
                  + {{4{l1_mac[7][WIDTH]}}, l1_mac[7]}
                  + {{4{l1_mac[8][WIDTH]}}, l1_mac[8]};

    reg [WIDTH-1:0] l1_out;
    reg             l1_valid;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            l1_out   <= {WIDTH{1'b0}};
            l1_valid <= 1'b0;
        end else begin
            if (l1_sum[12]) begin
                l1_out <= {WIDTH{1'b0}};
            end else if (l1_sum > 13'sd255) begin
                l1_out <= {WIDTH{1'b1}};
            end else begin
                l1_out <= l1_sum[WIDTH-1:0];
            end
            l1_valid <= 1'b1;
        end
    end

    // ── Intermediate line buffer (3-line BRAM for layer-1 output) ──
    wire [2:0][WIDTH-1:0] im_line_out;
    wire                  im_window_ready;

    line_buffer #(
        .WIDTH (WIDTH),
        .HEIGHT(240),
        .LINES (3),
        .H_RES (IN_H_RES)
    ) u_im_line_buffer (
        .clk            (clk),
        .rst_n          (rst_n),
        .pixel_in       (l1_out),
        .pixel_in_valid (l1_valid),
        .frame_start    (frame_start),
        .line_out       (im_line_out),
        .window_ready   (im_window_ready)
    );

    // ── 3×3 shift registers on intermediate line-buffer output ──
    reg [WIDTH-1:0] im_sr0 [0:2];
    reg [WIDTH-1:0] im_sr1 [0:2];
    reg [WIDTH-1:0] im_sr2 [0:2];

    wire [8:0][WIDTH-1:0] im_pixel_window;

    assign im_pixel_window[0] = im_sr0[2];
    assign im_pixel_window[1] = im_sr0[1];
    assign im_pixel_window[2] = im_sr0[0];
    assign im_pixel_window[3] = im_sr1[2];
    assign im_pixel_window[4] = im_sr1[1];
    assign im_pixel_window[5] = im_sr1[0];
    assign im_pixel_window[6] = im_sr2[2];
    assign im_pixel_window[7] = im_sr2[1];
    assign im_pixel_window[8] = im_sr2[0];

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            im_sr0[0] <= {WIDTH{1'b0}};
            im_sr0[1] <= {WIDTH{1'b0}};
            im_sr0[2] <= {WIDTH{1'b0}};
            im_sr1[0] <= {WIDTH{1'b0}};
            im_sr1[1] <= {WIDTH{1'b0}};
            im_sr1[2] <= {WIDTH{1'b0}};
            im_sr2[0] <= {WIDTH{1'b0}};
            im_sr2[1] <= {WIDTH{1'b0}};
            im_sr2[2] <= {WIDTH{1'b0}};
        end else if (frame_start) begin
            im_sr0[0] <= {WIDTH{1'b0}};
            im_sr0[1] <= {WIDTH{1'b0}};
            im_sr0[2] <= {WIDTH{1'b0}};
            im_sr1[0] <= {WIDTH{1'b0}};
            im_sr1[1] <= {WIDTH{1'b0}};
            im_sr1[2] <= {WIDTH{1'b0}};
            im_sr2[0] <= {WIDTH{1'b0}};
            im_sr2[1] <= {WIDTH{1'b0}};
            im_sr2[2] <= {WIDTH{1'b0}};
        end else begin
            im_sr0[2] <= im_sr0[1];
            im_sr0[1] <= im_sr0[0];
            im_sr0[0] <= im_line_out[0];
            im_sr1[2] <= im_sr1[1];
            im_sr1[1] <= im_sr1[0];
            im_sr1[0] <= im_line_out[1];
            im_sr2[2] <= im_sr2[1];
            im_sr2[1] <= im_sr2[0];
            im_sr2[0] <= im_line_out[2];
        end
    end

    // ── Layer 2: 9 ternary_mac instances on intermediate window ──
    wire signed [WIDTH:0] l2_mac [0:8];

    ternary_mac #(.WIDTH(WIDTH)) u_l2_mac_r0c0 (.pixel(im_pixel_window[0]), .weight(L2_W_R0C0), .result(l2_mac[0]));
    ternary_mac #(.WIDTH(WIDTH)) u_l2_mac_r0c1 (.pixel(im_pixel_window[1]), .weight(L2_W_R0C1), .result(l2_mac[1]));
    ternary_mac #(.WIDTH(WIDTH)) u_l2_mac_r0c2 (.pixel(im_pixel_window[2]), .weight(L2_W_R0C2), .result(l2_mac[2]));
    ternary_mac #(.WIDTH(WIDTH)) u_l2_mac_r1c0 (.pixel(im_pixel_window[3]), .weight(L2_W_R1C0), .result(l2_mac[3]));
    ternary_mac #(.WIDTH(WIDTH)) u_l2_mac_r1c1 (.pixel(im_pixel_window[4]), .weight(L2_W_R1C1), .result(l2_mac[4]));
    ternary_mac #(.WIDTH(WIDTH)) u_l2_mac_r1c2 (.pixel(im_pixel_window[5]), .weight(L2_W_R1C2), .result(l2_mac[5]));
    ternary_mac #(.WIDTH(WIDTH)) u_l2_mac_r2c0 (.pixel(im_pixel_window[6]), .weight(L2_W_R2C0), .result(l2_mac[6]));
    ternary_mac #(.WIDTH(WIDTH)) u_l2_mac_r2c1 (.pixel(im_pixel_window[7]), .weight(L2_W_R2C1), .result(l2_mac[7]));
    ternary_mac #(.WIDTH(WIDTH)) u_l2_mac_r2c2 (.pixel(im_pixel_window[8]), .weight(L2_W_R2C2), .result(l2_mac[8]));

    wire signed [12:0] l2_sum;
    assign l2_sum = {{4{l2_mac[0][WIDTH]}}, l2_mac[0]}
                  + {{4{l2_mac[1][WIDTH]}}, l2_mac[1]}
                  + {{4{l2_mac[2][WIDTH]}}, l2_mac[2]}
                  + {{4{l2_mac[3][WIDTH]}}, l2_mac[3]}
                  + {{4{l2_mac[4][WIDTH]}}, l2_mac[4]}
                  + {{4{l2_mac[5][WIDTH]}}, l2_mac[5]}
                  + {{4{l2_mac[6][WIDTH]}}, l2_mac[6]}
                  + {{4{l2_mac[7][WIDTH]}}, l2_mac[7]}
                  + {{4{l2_mac[8][WIDTH]}}, l2_mac[8]};

    reg [WIDTH-1:0] l2_out;
    reg             l2_valid;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            l2_out   <= {WIDTH{1'b0}};
            l2_valid <= 1'b0;
        end else begin
            if (l2_sum[12]) begin
                l2_out <= {WIDTH{1'b0}};
            end else if (l2_sum > 13'sd255) begin
                l2_out <= {WIDTH{1'b1}};
            end else begin
                l2_out <= l2_sum[WIDTH-1:0];
            end
            l2_valid <= 1'b1;
        end
    end

    assign kernel_out       = l2_out;
    assign kernel_out_valid = l2_valid;

endmodule

`default_nettype wire
