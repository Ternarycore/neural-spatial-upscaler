// CERN Open Hardware Licence Version 2 — Strongly Reciprocal (CERN-OHL-S-2.0)
// SPDX-License-Identifier: CERN-OHL-S-2.0
//
// tmds_subsystem.v — TMDS output subsystem top-level wrapper
// Neural Spatial Upscaler Module — TernaryCore Edge AI Platform
//
// Combines sync timing generation, 3-channel TMDS 8b/10b encoding,
// and 10:1 LVDS serialisation into a single synthesizable module.
//
// Clock architecture:
//   clk_px   — pixel clock (PCLK): 148.5 MHz for 1080p60
//   clk_tmds — TMDS fast clock (FCLK): 742.5 MHz = 5× PCLK
//   OSER10 DDR serial rate = 2 × FCLK = 10 × PCLK = 1.485 Gbps
//
// The PLL that generates clk_px/clk_tmds from the 27 MHz oscillator
// is external to this module (instantiate in upscaler_top.v with
// appropriate FBDIV/IDIV/ODIV for the target resolution).

`default_nettype none

module tmds_subsystem #(
    parameter WIDTH = 8,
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
    output wire         tmds_d0_p,
    output wire         tmds_d0_n,
    output wire         tmds_d1_p,
    output wire         tmds_d1_n,
    output wire         tmds_d2_p,
    output wire         tmds_d2_n,
    output wire         tmds_clk_p,
    output wire         tmds_clk_n
);

    // ── Sync generator ──
    wire        hsync;
    wire        vsync;
    wire        de;

    sync_gen_1080p60 #(
        .H_ACTIVE(H_ACTIVE), .H_FRONT(H_FRONT), .H_SYNC(H_SYNC),
        .H_BACK(H_BACK), .H_TOTAL(H_TOTAL),
        .V_ACTIVE(V_ACTIVE), .V_FRONT(V_FRONT), .V_SYNC(V_SYNC),
        .V_BACK(V_BACK), .V_TOTAL(V_TOTAL)
    ) u_sync_gen (
        .clk    (clk_px),
        .rst_n  (rst_n),
        .hsync  (hsync),
        .vsync  (vsync),
        .de     (de)
    );

    // ── Control signal encoding ──
    // CTL[1:0] encodes HSYNC/VSYNC per DVI 1.0 Table 3-1:
    //   {hsync, vsync} → CTL
    //   2'b00 → 2'b00  (normal)
    //   2'b01 → 2'b01  (vsync only)
    //   2'b10 → 2'b10  (hsync only)
    //   2'b11 → 2'b11  (both)
    // For standard TMDS: CTL[1] = ~hsync, CTL[0] = ~vsync is also
    // common, but the encoder's case statement maps CTL to symbol.
    // Here we use the direct mapping: CTL[1]=~hsync, CTL[0]=~vsync
    // which maps to the correct DVI control codes.
    wire [1:0] ctl;
    assign ctl = {~hsync, ~vsync};

    // ── Test pattern generator: 8-vertical-bar colour ramp ──
    // Drive RGB channels with a repeating 8-colour bar pattern
    // that exercises all TMDS encoding modes (data and control).
    localparam BAR_WIDTH = H_ACTIVE / 8;
    localparam H_CNT_W   = $clog2(H_TOTAL);

    reg [H_CNT_W-1:0] h_dly;
    reg [7:0]         bar_pixel;

    always @(posedge clk_px or negedge rst_n) begin
        if (!rst_n) begin
            h_dly     <= {H_CNT_W{1'b0}};
            bar_pixel <= 8'd0;
        end else begin
            h_dly <= h_dly + 1'b1;
            case (h_dly / BAR_WIDTH)
                3'd0: bar_pixel <= 8'hFF;
                3'd1: bar_pixel <= 8'hE0;
                3'd2: bar_pixel <= 8'hC0;
                3'd3: bar_pixel <= 8'hA0;
                3'd4: bar_pixel <= 8'h80;
                3'd5: bar_pixel <= 8'h60;
                3'd6: bar_pixel <= 8'h40;
                3'd7: bar_pixel <= 8'h20;
            endcase
        end
    end

    // ── RGB pixel mux: test pattern when DE=1, else black ──
    wire [7:0] pixel_r;
    wire [7:0] pixel_g;
    wire [7:0] pixel_b;

    assign pixel_r = de ? bar_pixel       : 8'd0;
    assign pixel_g = de ? {bar_pixel[2:0], bar_pixel[7:3]} : 8'd0;
    assign pixel_b = de ? {bar_pixel[5:0], bar_pixel[7:6]} : 8'd0;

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

    // ── TMDS clock output (direct LVDS, no serialiser) ──
    ELVDS_OBUF u_tmds_clk (
        .I  (clk_px),
        .O  (tmds_clk_p),
        .OB (tmds_clk_n)
    );

endmodule

`default_nettype wire
