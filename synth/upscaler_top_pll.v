// CERN Open Hardware Licence Version 2 — Strongly Reciprocal (CERN-OHL-S-2.0)
// SPDX-License-Identifier: CERN-OHL-S-2.0
//
// upscaler_top_pll.v — PLL-inclusive synthesis wrapper for upscaler_top
// Neural Spatial Upscaler Module — TernaryCore Edge AI Platform
//
// Wraps upscaler_top with a Gowin PLLVR that generates pixel clock
// (clk_px) and TMDS fast clock (clk_tmds) from the 27 MHz oscillator.
//
// For Tang Nano 9K (GW1NR-9C speed grade -6):
//   Target: 720p60 → PCLK=74.25 MHz, FCLK=371.25 MHz
//   rPLL: IDIV_SEL=3, FBDIV_SEL=54 → CLKOUT = 27*(54+1)/(3+1) = 371.25 MHz (FCLK)
//         ODIV_SEL=2 → VCO = CLKOUT*2 = 742.5 MHz (within 400–1200 MHz range)
//   PCLK = CLKOUT/5 = 74.25 MHz, derived via a SEPARATE CLKDIV (DIV_MODE="5"),
//   because the rPLL SDIV path supports only EVEN dividers (/5 is odd).
//
// Drives pixel_in with a free-running counter to prevent synthesis
// from optimizing away the datapath logic.  Leave debug outputs
// unconnected.

`default_nettype none

module upscaler_top_pll (
    input  wire   clk_27m,
    input  wire   rst_n,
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
    defparam u_pll.DEVICE          = "GW1NR-9C";

    // ── CLKDIV: pixel clock = CLKOUT / 5 (odd divide; rPLL SDIV is even-only) ──
    CLKDIV u_clkdiv (
        .CLKOUT (clk_px),
        .HCLKIN (clk_tmds),
        .RESETN (pll_lock),
        .CALIB  (1'b0)
    );
    defparam u_clkdiv.DIV_MODE = "5";
    defparam u_clkdiv.GSREN    = "false";

    // ── Internal reset (gated by PLL lock) ──
    wire int_rst_n;
    assign int_rst_n = rst_n & pll_lock;

    // ── Hardware test pattern generator ──
    // Generates cycling visual patterns for HW validation.
    // Patterns auto-cycle every ~2 seconds (~74.25M clk_px cycles).
    //
    // Input counters track the 240p input pixel stream (IN_H_RES=320,
    // IN_V_RES=240) so patterns align with input frame geometry.
    // The CNN upscaler stretches each input pixel across ~6 output
    // pixels horizontally and ~4.5 output pixels vertically at 1080p.
    //
    // Patterns:
    //   0: Gradient bars — 8 vertical luminance zones (visually distinct)
    //   1: Horizontal grayscale ramp — smooth 0→255 sweep
    //   2: Checkerboard — 8×8 input-pixel alternating black/white

    parameter PATTERN_PERIOD = 30'd148_000_000;  // ~2s at 74.25 MHz
    localparam IN_H = 320;
    localparam IN_V = 240;
    localparam H_BITS = 9;   // $clog2(320) ≈ 9
    localparam V_BITS = 8;   // $clog2(240) = 8

    reg  [29:0] pattern_timer;
    reg   [1:0] pattern_select;
    reg   [H_BITS-1:0] in_h_count;
    reg   [V_BITS-1:0] in_v_count;
    reg   [7:0] test_pixel;

    // ── Input pixel position counters (240p space) ──
    // Track position within the input frame so test patterns align.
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

    // ── Pattern cycling timer ──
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

    // ── Test pattern pixel generation (combinational) ──
    always @(*) begin
        case (pattern_select)
            2'd0: begin
                // Gradient bars: 8 vertical zones in 320-pixel input space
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
                // Grayscale ramp: h position maps to luminance
                test_pixel = {1'b0, in_h_count[H_BITS-2:0]};
            end

            2'd2: begin
                // Checkerboard: 8×8 pixel squares in input space
                test_pixel = ((in_h_count[3] ^ in_v_count[3]) == 1'b1) ? 8'd255 : 8'd0;
            end

            default: test_pixel = 8'd128;
        endcase
    end

    // ── Frame start: short pulse after reset release ──
    reg [3:0] fs_counter;
    wire      frame_start;

    always @(posedge clk_px or negedge int_rst_n) begin
        if (!int_rst_n)
            fs_counter <= 4'd0;
        else if (fs_counter < 4'd1)
            fs_counter <= fs_counter + 4'd1;
    end

    assign frame_start = (fs_counter == 4'd0);

    // ── upscaler_top instantiation ──
    upscaler_top #(
        .WIDTH    (8),
        .IN_H_RES (320),
        .IN_V_RES (240),
        .H_ACTIVE (1280),
        .H_FRONT  (110),
        .H_SYNC   (40),
        .H_BACK   (220),
        .H_TOTAL  (1650),
        .V_ACTIVE (720),
        .V_FRONT  (5),
        .V_SYNC   (5),
        .V_BACK   (20),
        .V_TOTAL  (750)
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
