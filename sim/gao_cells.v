// CERN Open Hardware Licence Version 2 — Strongly Reciprocal (CERN-OHL-S-2.0)
// SPDX-License-Identifier: CERN-OHL-S-2.0
//
// gao_cells.v — Gowin primitive behavioural models for simulation
// Neural Spatial Upscaler Module — TernaryCore Edge AI Platform
//
// Provides Verilog behavioural models of Gowin vendor primitives
// so that RTL can be simulated with Icarus Verilog. These models
// are functional approximations and are NOT for synthesis.

`default_nettype none
`timescale 1ns / 1ps

// ── OSER10: 10:1 Gearing-Ratio Output SERialiser ──
// PCLK: pixel clock — latches parallel data (D0..D9) on each cycle.
// FCLK: fast clock (5× PCLK) — shifts serial data at DDR rate,
//       producing 10 output transitions per pixel clock.
// Behavioural model: assigns D0 directly for connectivity checks.

module OSER10 (
    output wire Q,
    input  wire D0, D1, D2, D3, D4,
    input  wire D5, D6, D7, D8, D9,
    input  wire PCLK,
    input  wire FCLK,
    input  wire RESET
);

    reg q_reg;

    assign Q = q_reg;

    always @(posedge PCLK or posedge RESET) begin
        if (RESET)
            q_reg <= 1'b0;
        else
            q_reg <= D0;
    end

endmodule

// ── ELVDS_OBUF: Embedded LVDS Output Buffer ──
// Drives a differential LVDS pair from a single-ended CMOS input.
// I  — single-ended logic input
// O  — positive LVDS output
// OB — negative LVDS output (180° phase)
// Behavioural model: passes I to O, inverts for OB.

module ELVDS_OBUF (
    input  wire I,
    output wire O,
    output wire OB
);

    assign O  = I;
    assign OB = ~I;

endmodule

`default_nettype wire
