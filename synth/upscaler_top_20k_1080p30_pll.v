// CERN Open Hardware Licence Version 2 — Strongly Reciprocal (CERN-OHL-S-2.0)
// SPDX-License-Identifier: CERN-OHL-S-2.0
//
// upscaler_top_20k_pll.v — PLL-inclusive synthesis wrapper for Tang Nano 20K
// Neural Spatial Upscaler Module — TernaryCore Edge AI Platform
//
// Wraps upscaler_top with the 2-layer CNN kernel
// (cnn_kernel_3x3_2layer) and a Gowin rPLL that generates pixel
// clock and TMDS fast clock from the 27 MHz oscillator.
//
// For Tang Nano 20K (GW2AR-18 speed grade -7), 720p60:
//   rPLL: IDIV_SEL=3, FBDIV_SEL=54 -> CLKOUT = 27*55/4 = 371.25 MHz (TMDS FCLK)
//         ODIV_SEL=2 -> VCO = 742.5 MHz (within 400-1200 MHz range)
//   PCLK = CLKOUT/5 = 74.25 MHz via a dedicated CLKDIV (DIV_MODE="5"),
//   because the rPLL SDIV path supports only even dividers (/5 is odd).
//   TMDS out is TRUE LVDS (TLVDS_OBUF) on LVDS25 pins 33-40; clk_27m on pin 4.
//   (1080p60 later: retune rPLL to 742.5 MHz FCLK / 148.5 MHz PCLK.)

`default_nettype none

// 1080p30 variant: same 74.25 MHz pixel / 371.25 MHz serial clock as the
// working 720p60 build, but 1080p (1920x1080) framing -> 2200x1125 @ 74.25 MHz
// = 30 Hz. (1080p60 needs 148.5 MHz pixel / 742.5 MHz serial, above the GW2A
// rPLL ceiling of ~625 MHz, so it is not reachable on this part.)
module upscaler_top_20k_1080p30_pll (
    input  wire   clk_27m,
    output wire   tmds_d0_p,
    output wire   tmds_d0_n,
    output wire   tmds_d1_p,
    output wire   tmds_d1_n,
    output wire   tmds_d2_p,
    output wire   tmds_d2_n,
    output wire   tmds_clk_p,
    output wire   tmds_clk_n
);

    // ── PLL internal nets ──
    wire        clk_px;
    wire        clk_tmds;
    wire        pll_lock;
    wire        gw_gnd;
    wire        gw_vcc;

    assign gw_gnd = 1'b0;
    assign gw_vcc = 1'b1;

    rPLL u_pll (
        .CLKOUT   (clk_tmds),
        .CLKOUTP  (),
        .CLKOUTD  (),
        .CLKOUTD3 (),
        .LOCK     (pll_lock),
        .CLKIN    (clk_27m),
        .CLKFB    (gw_gnd),
        .FBDSEL   ({6{gw_gnd}}),
        .IDSEL    ({6{gw_gnd}}),
        .ODSEL    ({6{gw_gnd}}),
        .DUTYDA   ({4{gw_gnd}}),
        .PSDA     ({4{gw_gnd}}),
        .FDLY     ({4{gw_vcc}}),
        .RESET    (gw_gnd),
        .RESET_P  (gw_gnd)
    );

    defparam u_pll.FCLKIN          = "27";
    defparam u_pll.DYN_IDIV_SEL    = "false";
    defparam u_pll.IDIV_SEL        = 3;
    defparam u_pll.DYN_FBDIV_SEL   = "false";
    defparam u_pll.FBDIV_SEL       = 54;
    defparam u_pll.DYN_ODIV_SEL    = "false";
    defparam u_pll.ODIV_SEL        = 2;
    defparam u_pll.PSDA_SEL        = "0100";
    defparam u_pll.DYN_DA_EN       = "false";
    defparam u_pll.DUTYDA_SEL      = "1000";
    defparam u_pll.CLKOUT_FT_DIR   = 1'b1;
    defparam u_pll.CLKOUTP_FT_DIR  = 1'b1;
    defparam u_pll.CLKOUT_DLY_STEP = 0;
    defparam u_pll.CLKOUTP_DLY_STEP = 0;
    defparam u_pll.CLKFB_SEL       = "internal";
    defparam u_pll.CLKOUT_BYPASS   = "false";
    defparam u_pll.CLKOUTP_BYPASS  = "false";
    defparam u_pll.CLKOUTD_BYPASS  = "false";
    defparam u_pll.DYN_SDIV_SEL    = 2;
    defparam u_pll.CLKOUTD_SRC     = "CLKOUT";
    defparam u_pll.CLKOUTD3_SRC    = "CLKOUT";
    defparam u_pll.DEVICE          = "GW2AR-18C";

    // ── CLKDIV: pixel clock = CLKOUT / 5 (odd divide; rPLL SDIV is even-only) ──
    CLKDIV u_clkdiv (
        .CLKOUT (clk_px),
        .HCLKIN (clk_tmds),
        .RESETN (pll_lock),
        .CALIB  (1'b1)
    );
    defparam u_clkdiv.DIV_MODE = "5";
    defparam u_clkdiv.GSREN    = "false";

    // ── Internal reset (from PLL lock; no external reset pin required) ──
    wire int_rst_n;
    assign int_rst_n = pll_lock;

    // ── Hardware test pattern generator ──
    // Auto-cycling patterns for HW validation (~2s per pattern).
    parameter PATTERN_PERIOD = 30'd148_000_000;  // ~2s at 74.25 MHz
    localparam IN_H = 320;
    localparam IN_V = 240;
    localparam H_BITS = 9;
    localparam V_BITS = 8;

    reg  [29:0] pattern_timer;
    reg   [1:0] pattern_select;
    reg   [H_BITS-1:0] in_h_count;
    reg   [V_BITS-1:0] in_v_count;
    reg   [7:0] test_pixel;

    always @(posedge clk_px or negedge int_rst_n) begin
        if (!int_rst_n) begin
            in_h_count <= {H_BITS{1'b0}};
            in_v_count <= {V_BITS{1'b0}};
        end else if (frame_start) begin
            in_h_count <= {H_BITS{1'b0}};
            in_v_count <= {V_BITS{1'b0}};
        end else begin
            if (in_h_count == (IN_H - 1)) begin
                in_h_count <= {H_BITS{1'b0}};
                if (in_v_count == (IN_V - 1))
                    in_v_count <= {V_BITS{1'b0}};
                else
                    in_v_count <= in_v_count + {{V_BITS-1{1'b0}}, 1'b1};
            end else begin
                in_h_count <= in_h_count + {{H_BITS-1{1'b0}}, 1'b1};
            end
        end
    end

    always @(posedge clk_px or negedge int_rst_n) begin
        if (!int_rst_n) begin
            pattern_timer   <= 30'd0;
            pattern_select  <= 2'd0;
        end else begin
            if (pattern_timer == PATTERN_PERIOD - 1) begin
                pattern_timer  <= 30'd0;
                pattern_select <= pattern_select + 2'd1;
            end else begin
                pattern_timer <= pattern_timer + 30'd1;
            end
        end
    end

    always @(*) begin
        case (pattern_select)
            2'd0: begin
                casez (in_h_count[H_BITS-1 -: 3])
                    3'd0:    test_pixel = 8'd0;
                    3'd1:    test_pixel = 8'd36;
                    3'd2:    test_pixel = 8'd73;
                    3'd3:    test_pixel = 8'd109;
                    3'd4:    test_pixel = 8'd146;
                    3'd5:    test_pixel = 8'd182;
                    3'd6:    test_pixel = 8'd219;
                    default: test_pixel = 8'd255;
                endcase
            end

            2'd1: begin
                test_pixel = {1'b0, in_h_count[H_BITS-2:0]};
            end

            2'd2: begin
                test_pixel = ((in_h_count[3] ^ in_v_count[3]) == 1'b1) ? 8'd255 : 8'd0;
            end

            default: test_pixel = 8'd128;
        endcase
    end

    reg [3:0] fs_counter;
    wire      frame_start;

    always @(posedge clk_px or negedge int_rst_n) begin
        if (!int_rst_n)
            fs_counter <= 4'd0;
        else if (fs_counter < 4'd1)
            fs_counter <= fs_counter + 4'd1;
    end

    assign frame_start = (fs_counter == 4'd0);

    // ── upscaler_top instantiation with 2-layer kernel ──
    // Uses the 2-layer CNN kernel for improved PSNR.
    // cnn_kernel_3x3_2layer replaces the single-layer cnn_kernel_3x3
    // through the USE_2LAYER_KERNEL define at compile time.
    upscaler_top_20k #(
        .WIDTH    (8),
        .IN_H_RES (320),
        .IN_V_RES (240),
        .H_ACTIVE (1920),
        .H_FRONT  (88),
        .H_SYNC   (44),
        .H_BACK   (148),
        .H_TOTAL  (2200),
        .V_ACTIVE (1080),
        .V_FRONT  (4),
        .V_SYNC   (5),
        .V_BACK   (36),
        .V_TOTAL  (1125)
    ) u_top (
        .clk_px         (clk_px),
        .clk_tmds       (clk_tmds),
        .rst_n          (int_rst_n),
        .pixel_in       (test_pixel),
        .pixel_in_valid (1'b1),
        .frame_start    (frame_start),
        .tmds_d0_p      (tmds_d0_p),
        .tmds_d0_n      (tmds_d0_n),
        .tmds_d1_p      (tmds_d1_p),
        .tmds_d1_n      (tmds_d1_n),
        .tmds_d2_p      (tmds_d2_p),
        .tmds_d2_n      (tmds_d2_n),
        .tmds_clk_p     (tmds_clk_p),
        .tmds_clk_n     (tmds_clk_n),
        .debug_tmds_r   (),
        .debug_tmds_g   (),
        .debug_tmds_b   ()
    );

endmodule

`default_nettype wire
