// CERN Open Hardware Licence Version 2 — Strongly Reciprocal (CERN-OHL-S-2.0)
// SPDX-License-Identifier: CERN-OHL-S-2.0
//
// tmds_encoder.v — TMDS 8b/10b encoder per DVI 1.0 specification
// Neural Spatial Upscaler Module — TernaryCore Edge AI Platform
//
// Implements transition-minimized differential signalling (TMDS) encoding
// for one colour channel. Three encoding modes:
//   DE=1  — video pixel data with DC-balanced output
//   DE=0  — control period (CTL[1:0] drives HSYNC/VSYNC codes)
//   Guard band — special CTL codes inserted between control and video
//
// Output is fully registered (synchronous to pixel clock).

`default_nettype none

module tmds_encoder #(
    parameter WIDTH = 8
) (
    input  wire                clk,
    input  wire                rst_n,
    input  wire [WIDTH-1:0]    pixel_in,
    input  wire                de_in,
    input  wire [1:0]          ctl_in,
    output reg  [9:0]          tmds_out
);

    // ─────────────────────────────────
    // Stage 1: Transition Minimization (combinational)
    // ─────────────────────────────────

    wire [3:0] n1_d;
    assign n1_d = {3'd0, pixel_in[0]} + {3'd0, pixel_in[1]}
                + {3'd0, pixel_in[2]} + {3'd0, pixel_in[3]}
                + {3'd0, pixel_in[4]} + {3'd0, pixel_in[5]}
                + {3'd0, pixel_in[6]} + {3'd0, pixel_in[7]};

    wire use_xor;
    assign use_xor = (n1_d > 4'd4) || ((n1_d == 4'd4) && (pixel_in[0] == 1'b0));

    wire [8:0] q_m;

    assign q_m[0] = pixel_in[0];

    assign q_m[1] = pixel_in[1] ^ (use_xor ? q_m[0] : ~q_m[0]);
    assign q_m[2] = pixel_in[2] ^ (use_xor ? q_m[1] : ~q_m[1]);
    assign q_m[3] = pixel_in[3] ^ (use_xor ? q_m[2] : ~q_m[2]);
    assign q_m[4] = pixel_in[4] ^ (use_xor ? q_m[3] : ~q_m[3]);
    assign q_m[5] = pixel_in[5] ^ (use_xor ? q_m[4] : ~q_m[4]);
    assign q_m[6] = pixel_in[6] ^ (use_xor ? q_m[5] : ~q_m[5]);
    assign q_m[7] = pixel_in[7] ^ (use_xor ? q_m[6] : ~q_m[6]);

    assign q_m[8] = ~use_xor;

    wire [3:0] n1_qm;
    assign n1_qm = {3'd0, q_m[0]} + {3'd0, q_m[1]}
                 + {3'd0, q_m[2]} + {3'd0, q_m[3]}
                 + {3'd0, q_m[4]} + {3'd0, q_m[5]}
                 + {3'd0, q_m[6]} + {3'd0, q_m[7]};

    wire signed [5:0] cnt_t;
    assign cnt_t = $signed({3'b0, n1_qm, 1'b0}) - 6'sd8;

    // ─────────────────────────────────
    // Stage 2: DC Balancing (registered)
    // ─────────────────────────────────

    reg signed [5:0] disparity;

    wire same_sign;
    assign same_sign = (disparity > 0 && cnt_t > 0) || (disparity < 0 && cnt_t < 0);

    wire [5:0] nq_m8_d2;
    assign nq_m8_d2 = {4'd0, ~q_m[8], 1'b0};

    wire signed [5:0] q_m8_d2;
    assign q_m8_d2 = $signed({4'd0, q_m[8], 1'b0});

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            tmds_out  <= 10'd0;
            disparity <= 6'sd0;
        end else if (de_in) begin
            if (disparity == 0 || n1_qm == 4'd4) begin
                tmds_out[9]   <= ~q_m[8];
                tmds_out[8]   <= q_m[8];
                tmds_out[7:0] <= q_m[8] ? q_m[7:0] : ~q_m[7:0];
                disparity      <= disparity + (q_m[8] ? cnt_t : -cnt_t);
            end else if (same_sign) begin
                tmds_out[9]   <= 1'b1;
                tmds_out[8]   <= q_m[8];
                tmds_out[7:0] <= ~q_m[7:0];
                disparity      <= disparity + q_m8_d2 - cnt_t;
            end else begin
                tmds_out[9]   <= 1'b0;
                tmds_out[8]   <= q_m[8];
                tmds_out[7:0] <= q_m[7:0];
                disparity      <= disparity + cnt_t - $signed(nq_m8_d2);
            end
        end else begin
            case (ctl_in)
                2'b00: tmds_out <= 10'b1101010100;
                2'b01: tmds_out <= 10'b0010101011;
                2'b10: tmds_out <= 10'b0101010100;
                2'b11: tmds_out <= 10'b1010101011;
            endcase
            disparity <= 6'sd0;
        end
    end

endmodule

`default_nettype wire
