// CERN Open Hardware Licence Version 2 — Strongly Reciprocal (CERN-OHL-S-2.0)
// SPDX-License-Identifier: CERN-OHL-S-2.0
//
// tmds_serialiser.v — TMDS 10:1 LVDS serialiser
// Neural Spatial Upscaler Module — TernaryCore Edge AI Platform
//
// Instantiates Gowin OSER10 primitive for 10:1 parallel-to-serial
// DDR conversion and ELVDS_OBUF for differential LVDS output.
//
// Clock domains:
//   clk_px    — pixel clock (PCLK to OSER10): parallel data load
//   clk_tmds  — 5x pixel clock (FCLK to OSER10): DDR serial shift
//               Effective serial rate = 2 × 5 = 10 transfers per pixel clock
//
// One instance per TMDS colour channel (R, G, B). The TMDS clock
// channel bypasses the serializer — drive ELVDS_OBUF directly with
// clk_px to output the TMDS reference clock.
//
// Reference: Gowin OSER10 primitive, Tang Nano 9K HDMI example
//            (Sipeed svo_hdmi_top.v)

`default_nettype none

module tmds_serialiser #(
    parameter WIDTH = 10,
    parameter OBUF_TYPE = "ELVDS"   // "ELVDS" (9K emulated LVDS) | "TLVDS" (20K true LVDS)
) (
    input  wire                clk_px,
    input  wire                clk_tmds,
    input  wire                rst_n,
    input  wire [WIDTH-1:0]    parallel_in,
    output wire                serial_out_p,
    output wire                serial_out_n
);

    wire reset_oser;
    assign reset_oser = ~rst_n;

    wire serial_out;

    OSER10 u_oser10 (
        .Q      (serial_out),
        .D0     (parallel_in[0]),
        .D1     (parallel_in[1]),
        .D2     (parallel_in[2]),
        .D3     (parallel_in[3]),
        .D4     (parallel_in[4]),
        .D5     (parallel_in[5]),
        .D6     (parallel_in[6]),
        .D7     (parallel_in[7]),
        .D8     (parallel_in[8]),
        .D9     (parallel_in[9]),
        .PCLK   (clk_px),
        .FCLK   (clk_tmds),
        .RESET  (reset_oser)
    );

    // Output buffer: emulated LVDS (9K) or true LVDS (20K), per OBUF_TYPE.
    generate
        if (OBUF_TYPE == "TLVDS") begin : g_tlvds
            TLVDS_OBUF u_obuf (.I(serial_out), .O(serial_out_p), .OB(serial_out_n));
        end else begin : g_elvds
            ELVDS_OBUF u_obuf (.I(serial_out), .O(serial_out_p), .OB(serial_out_n));
        end
    endgenerate

endmodule

`default_nettype wire
