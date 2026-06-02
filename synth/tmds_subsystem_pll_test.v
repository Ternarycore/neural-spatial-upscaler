// CERN Open Hardware Licence Version 2 — Strongly Reciprocal (CERN-OHL-S-2.0)
// SPDX-License-Identifier: CERN-OHL-S-2.0
//
// tmds_subsystem_pll_test.v — PLL-inclusive TMDS test wrapper
// Neural Spatial Upscaler Module — TernaryCore Edge AI Platform
//
// Wraps tmds_subsystem with a Gowin PLLVR that generates pixel clock
// (clk_px) and TMDS fast clock (clk_tmds) from the 27 MHz oscillator.
//
// For Tang Nano 9K (GW1NR-9 speed grade -6):
//   Target: 720p60 → PCLK=74.25 MHz, FCLK=371.25 MHz
//   VCO = 27 * 55 / 4 = 371.25 MHz  (within 400-800 MHz VCO range)
//   CLKOUT  (FCLK) = VCO / 1 = 371.25 MHz
//   CLKOUTD (PCLK) = scaled to 74.25 MHz via DYN_SDIV_SEL
//
// Note: 1080p60 (PCLK=148.5, FCLK=742.5) exceeds GW1NR-9 -6
// OSER10 max FCLK (~400 MHz). Use Tang Nano 20K (GW2AR-18) for 1080p60.

`default_nettype none

module tmds_subsystem_pll_test (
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
        .CLKOUTD  (clk_px),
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
    defparam u_pll.IDIV_SEL        = 4;
    defparam u_pll.DYN_FBDIV_SEL   = "false";
    defparam u_pll.FBDIV_SEL       = 55;
    defparam u_pll.DYN_ODIV_SEL    = "false";
    defparam u_pll.ODIV_SEL        = 1;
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
    defparam u_pll.DYN_SDIV_SEL    = 5;
    defparam u_pll.CLKOUTD_SRC     = "CLKOUT";
    defparam u_pll.CLKOUTD3_SRC    = "CLKOUT";
    defparam u_pll.DEVICE          = "GW1NR-9";

    tmds_subsystem u_tmds (
        .clk_px     (clk_px),
        .clk_tmds   (clk_tmds),
        .rst_n      (rst_n & pll_lock),
        .tmds_d0_p  (tmds_d0_p),
        .tmds_d0_n  (tmds_d0_n),
        .tmds_d1_p  (tmds_d1_p),
        .tmds_d1_n  (tmds_d1_n),
        .tmds_d2_p  (tmds_d2_p),
        .tmds_d2_n  (tmds_d2_n),
        .tmds_clk_p (tmds_clk_p),
        .tmds_clk_n (tmds_clk_n)
    );

endmodule

`default_nettype wire
