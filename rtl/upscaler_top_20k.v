// CERN Open Hardware Licence Version 2 — Strongly Reciprocal (CERN-OHL-S-2.0)
// SPDX-License-Identifier: CERN-OHL-S-2.0
//
// upscaler_top_20k.v — Top-level integration for Tang Nano 20K
// Neural Spatial Upscaler Module — TernaryCore Edge AI Platform
//
// Identical datapath to upscaler_top.v except uses the 2-layer
// cnn_kernel_3x3_2layer instead of the single-layer cnn_kernel_3x3.
// The 2-layer kernel expands the effective receptive field from
// 3×3 to 5×5 via cascaded ternary MAC layers with an intermediate
// line buffer, targeting ≥1 dB PSNR improvement.
//
// Resource overhead vs 9K single-layer:
//   +9  ternary_mac instances  (18 total)
//   +1  BRAM   (intermediate line buffer)
//   +3  pipeline cycles delay  (6-7 total)
//   ~2× LUT budget             (~450 LUT vs ~220 LUT)
//
// All other subsystems (sync_gen, TMDS encoder, serialiser) are
// identical to the 9K design.

`default_nettype none

module upscaler_top_20k #(
    parameter WIDTH    = 8,
    parameter IN_H_RES = 320,
    parameter IN_V_RES = 240,
    parameter H_ACTIVE = 1920,
    parameter H_FRONT  = 88,
    parameter H_SYNC   = 44,
    parameter H_BACK   = 148,
    parameter H_TOTAL  = 2200,
    parameter V_ACTIVE = 1080,
    parameter V_FRONT  = 4,
    parameter V_SYNC   = 5,
    parameter V_BACK   = 36,
    parameter V_TOTAL  = 1125
) (
    input  wire         clk_px,
    input  wire         clk_tmds,
    input  wire         rst_n,
    input  wire [WIDTH-1:0] pixel_in,
    input  wire             pixel_in_valid,
    input  wire             frame_start,
    output wire         tmds_d0_p,
    output wire         tmds_d0_n,
    output wire         tmds_d1_p,
    output wire         tmds_d1_n,
    output wire         tmds_d2_p,
    output wire         tmds_d2_n,
    output wire         tmds_clk_p,
    output wire         tmds_clk_n,
    output wire [9:0]   debug_tmds_r,
    output wire [9:0]   debug_tmds_g,
    output wire [9:0]   debug_tmds_b
);

    // ── Line buffer ──
    wire [2:0][WIDTH-1:0] line_out;
    wire                  window_ready;

    line_buffer #(
        .WIDTH (WIDTH),
        .HEIGHT(IN_V_RES),
        .LINES (3),
        .H_RES (IN_H_RES)
    ) u_line_buffer (
        .clk            (clk_px),
        .rst_n          (rst_n),
        .pixel_in       (pixel_in),
        .pixel_in_valid (pixel_in_valid),
        .frame_start    (frame_start),
        .line_out       (line_out),
        .window_ready   (window_ready)
    );

    // ── 3×3 sliding window shift registers ──
    reg [WIDTH-1:0] sr0 [0:2];
    reg [WIDTH-1:0] sr1 [0:2];
    reg [WIDTH-1:0] sr2 [0:2];

    wire [8:0][WIDTH-1:0] pixel_window;

    assign pixel_window[0] = sr0[2];
    assign pixel_window[1] = sr0[1];
    assign pixel_window[2] = sr0[0];
    assign pixel_window[3] = sr1[2];
    assign pixel_window[4] = sr1[1];
    assign pixel_window[5] = sr1[0];
    assign pixel_window[6] = sr2[2];
    assign pixel_window[7] = sr2[1];
    assign pixel_window[8] = sr2[0];

    localparam IN_COL_W = $clog2(IN_H_RES);
    localparam IN_LINE_W = $clog2(IN_V_RES);

    reg [IN_COL_W-1:0]  col_count;
    reg [IN_LINE_W-1:0] line_count;
    reg                 col_last;
    reg                 line_last;

    wire col_count_wrap;
    assign col_count_wrap = (col_count == (IN_H_RES - 1));

    always @(posedge clk_px or negedge rst_n) begin
        if (!rst_n) begin
            col_count  <= {IN_COL_W{1'b0}};
            line_count <= {IN_LINE_W{1'b0}};
            col_last   <= 1'b0;
            line_last  <= 1'b0;
        end else if (frame_start) begin
            col_count  <= {IN_COL_W{1'b0}};
            line_count <= {IN_LINE_W{1'b0}};
            col_last   <= 1'b0;
            line_last  <= 1'b0;
        end else if (pixel_in_valid) begin
            if (col_count_wrap) begin
                col_count  <= {IN_COL_W{1'b0}};
                line_count <= line_count + 1'b1;
            end else begin
                col_count  <= col_count + 1'b1;
            end
            col_last  <= col_count_wrap;
            line_last <= col_count_wrap && (line_count == (IN_V_RES - 1));
        end
    end

    always @(posedge clk_px or negedge rst_n) begin
        if (!rst_n) begin
            sr0[0] <= {WIDTH{1'b0}};
            sr0[1] <= {WIDTH{1'b0}};
            sr0[2] <= {WIDTH{1'b0}};
            sr1[0] <= {WIDTH{1'b0}};
            sr1[1] <= {WIDTH{1'b0}};
            sr1[2] <= {WIDTH{1'b0}};
            sr2[0] <= {WIDTH{1'b0}};
            sr2[1] <= {WIDTH{1'b0}};
            sr2[2] <= {WIDTH{1'b0}};
        end else if (frame_start) begin
            sr0[0] <= {WIDTH{1'b0}};
            sr0[1] <= {WIDTH{1'b0}};
            sr0[2] <= {WIDTH{1'b0}};
            sr1[0] <= {WIDTH{1'b0}};
            sr1[1] <= {WIDTH{1'b0}};
            sr1[2] <= {WIDTH{1'b0}};
            sr2[0] <= {WIDTH{1'b0}};
            sr2[1] <= {WIDTH{1'b0}};
            sr2[2] <= {WIDTH{1'b0}};
        end else begin
            sr0[2] <= sr0[1];
            sr0[1] <= sr0[0];
            sr0[0] <= line_out[0];
            sr1[2] <= sr1[1];
            sr1[1] <= sr1[0];
            sr1[0] <= line_out[1];
            sr2[2] <= sr2[1];
            sr2[1] <= sr2[0];
            sr2[0] <= line_out[2];
        end
    end

    // ── 2-layer CNN kernel (Tang Nano 20K variant) ──
    wire [WIDTH-1:0] kernel_out;
    wire             kernel_out_valid;

    cnn_kernel_3x3_2layer #(
        .WIDTH    (WIDTH),
        .IN_H_RES (IN_H_RES)
    ) u_cnn_kernel (
        .clk              (clk_px),
        .rst_n            (rst_n),
        .pixel_window     (pixel_window),
        .frame_start      (frame_start),
        .kernel_out       (kernel_out),
        .kernel_out_valid (kernel_out_valid)
    );

    // ── 1080p60 sync timing generator ──
    wire        hsync;
    wire        vsync;
    wire        de;

    sync_gen_1080p60 #(
        .H_ACTIVE(H_ACTIVE), .H_FRONT(H_FRONT), .H_SYNC(H_SYNC),
        .H_BACK(H_BACK), .H_TOTAL(H_TOTAL),
        .V_ACTIVE(V_ACTIVE), .V_FRONT(V_FRONT), .V_SYNC(V_SYNC),
        .V_BACK(V_BACK), .V_TOTAL(V_TOTAL)
    ) u_sync_gen (
        .clk   (clk_px),
        .rst_n (rst_n),
        .hsync (hsync),
        .vsync (vsync),
        .de    (de)
    );

    wire [1:0] ctl;
    assign ctl = {~hsync, ~vsync};

    // ── RGB pixel mux: kernel output when DE=1, else black ──
    wire [WIDTH-1:0] pixel_r;
    wire [WIDTH-1:0] pixel_g;
    wire [WIDTH-1:0] pixel_b;

    assign pixel_r = de ? kernel_out : {WIDTH{1'b0}};
    assign pixel_g = de ? kernel_out : {WIDTH{1'b0}};
    assign pixel_b = de ? kernel_out : {WIDTH{1'b0}};

    // ── 3× TMDS encoder ──
    wire [9:0] tmds_par_r;
    wire [9:0] tmds_par_g;
    wire [9:0] tmds_par_b;

    tmds_encoder #(.WIDTH(WIDTH)) u_enc_r (
        .clk      (clk_px),
        .rst_n    (rst_n),
        .pixel_in (pixel_r),
        .de_in    (de),
        .ctl_in   (ctl),
        .tmds_out (tmds_par_r)
    );

    tmds_encoder #(.WIDTH(WIDTH)) u_enc_g (
        .clk      (clk_px),
        .rst_n    (rst_n),
        .pixel_in (pixel_g),
        .de_in    (de),
        .ctl_in   (ctl),
        .tmds_out (tmds_par_g)
    );

    tmds_encoder #(.WIDTH(WIDTH)) u_enc_b (
        .clk      (clk_px),
        .rst_n    (rst_n),
        .pixel_in (pixel_b),
        .de_in    (de),
        .ctl_in   (ctl),
        .tmds_out (tmds_par_b)
    );

    // ── 3× TMDS serialiser ──
    tmds_serialiser #(.WIDTH(10)) u_ser_r (
        .clk_px      (clk_px),
        .clk_tmds    (clk_tmds),
        .rst_n       (rst_n),
        .parallel_in (tmds_par_r),
        .serial_out_p(tmds_d0_p),
        .serial_out_n(tmds_d0_n)
    );

    tmds_serialiser #(.WIDTH(10)) u_ser_g (
        .clk_px      (clk_px),
        .clk_tmds    (clk_tmds),
        .rst_n       (rst_n),
        .parallel_in (tmds_par_g),
        .serial_out_p(tmds_d1_p),
        .serial_out_n(tmds_d1_n)
    );

    tmds_serialiser #(.WIDTH(10)) u_ser_b (
        .clk_px      (clk_px),
        .clk_tmds    (clk_tmds),
        .rst_n       (rst_n),
        .parallel_in (tmds_par_b),
        .serial_out_p(tmds_d2_p),
        .serial_out_n(tmds_d2_n)
    );

    // ── Debug: expose parallel TMDS symbols for testbench verification ──
    assign debug_tmds_r = tmds_par_r;
    assign debug_tmds_g = tmds_par_g;
    assign debug_tmds_b = tmds_par_b;

    // ── TMDS clock output (direct LVDS, no serialiser) ──
    ELVDS_OBUF u_tmds_clk (
        .I  (clk_px),
        .O  (tmds_clk_p),
        .OB (tmds_clk_n)
    );

endmodule

`default_nettype wire
