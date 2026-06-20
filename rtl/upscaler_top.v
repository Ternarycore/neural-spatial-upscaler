// CERN Open Hardware Licence Version 2 — Strongly Reciprocal (CERN-OHL-S-2.0)
// SPDX-License-Identifier: CERN-OHL-S-2.0
//
// upscaler_top.v — Top-level integration for the TernaryCore upscaler
// Neural Spatial Upscaler Module — TernaryCore Edge AI Platform
//
// Datapath:
//   pixel_in → line_buffer → 3×3 sliding window (shift regs)
//   → cnn_kernel_3x3 → 3× tmds_encoder → 3× tmds_serialiser
//
// Clock architecture:
//   clk_px   — pixel clock domain (all logic except serialiser)
//   clk_tmds — 5× pixel clock (serialiser DDR shift only)
//   PLL generation from 27 MHz oscillator is external to this module.
//
// Resolution: parameterised for CTA-861 timing. Default = 1080p60.
// Input is 240p (320×240) monochrome; output maps single-channel kernel
// result to all three RGB TMDS channels (grayscale output).

`default_nettype none

module upscaler_top #(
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
    //
    // Each of the 3 line-buffer rows feeds a 3-deep shift register.
    // sr[row][0] = newest (current column)
    // sr[row][1] = column-1
    // sr[row][2] = column-2
    //
    // The assembled pixel_window is centred at column-1:
    //   left  = sr[*][2] (col-2) — zero-padded at start of line
    //   mid   = sr[*][1] (col-1)
    //   right = sr[*][0] (col)   — current line_out value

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

    // ── CNN kernel ──
    wire [WIDTH-1:0] kernel_out;
    wire             kernel_out_valid;

    cnn_kernel_3x3 #(
        .WIDTH      (WIDTH),
        .KERNEL_SIZE(3)
    ) u_cnn_kernel (
        .clk              (clk_px),
        .rst_n            (rst_n),
        .pixel_window     (pixel_window),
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

    // DVI: only TMDS channel 0 (d0, pins 71/70) carries HSYNC/VSYNC during the
    // blanking/control period; channels 1 and 2 carry the null control token.
    // Encoder control index is {C1,C0} = {VSYNC, HSYNC}; 720p60 = positive sync,
    // so no inversion. (Was {~hsync,~vsync} on ALL channels — H/V swapped +
    // inverted + driven on every channel, which breaks monitor sync lock.)
    wire [1:0] ctl;
    assign ctl = {vsync, hsync};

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
        .ctl_in   (2'b00),
        .tmds_out (tmds_par_g)
    );

    tmds_encoder #(.WIDTH(WIDTH)) u_enc_b (
        .clk      (clk_px),
        .rst_n    (rst_n),
        .pixel_in (pixel_b),
        .de_in    (de),
        .ctl_in   (2'b00),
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
