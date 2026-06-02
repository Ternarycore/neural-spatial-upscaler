// CERN Open Hardware Licence Version 2 — Strongly Reciprocal (CERN-OHL-S-2.0)
// SPDX-License-Identifier: CERN-OHL-S-2.0
//
// sync_gen_1080p60.v — CTA-861 1080p60 sync timing generator
// Neural Spatial Upscaler Module — TernaryCore Edge AI Platform
//
// Generates HSYNC, VSYNC, and DE (Data Enable) signals per CTA-861
// standard timing for 1920×1080 @ 60 Hz progressive video.
//
// Timing parameters (1080p60):
//   H_ACTIVE = 1920, H_FRONT = 88, H_SYNC = 44, H_BACK = 148 → H_TOTAL = 2200
//   V_ACTIVE = 1080, V_FRONT = 4,  V_SYNC = 5,  V_BACK = 36  → V_TOTAL = 1125
//
// All outputs are registered (synchronous to pixel clock).

`default_nettype none

module sync_gen_1080p60 #(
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
    input  wire   clk,
    input  wire   rst_n,
    output reg    hsync,
    output reg    vsync,
    output reg    de
);

    localparam H_WIDTH = $clog2(H_TOTAL);
    localparam V_WIDTH = $clog2(V_TOTAL);

    reg [H_WIDTH-1:0] h_count;
    reg [V_WIDTH-1:0] v_count;

    wire h_max;
    wire v_max;

    assign h_max = (h_count == (H_TOTAL - 1));
    assign v_max = (v_count == (V_TOTAL - 1));

    wire h_sync_start;
    wire h_sync_end;
    wire v_sync_start;
    wire v_sync_end;

    assign h_sync_start = (h_count == (H_ACTIVE + H_FRONT));
    assign h_sync_end   = (h_count == (H_ACTIVE + H_FRONT + H_SYNC - 1));

    assign v_sync_start = (v_count == (V_ACTIVE + V_FRONT));
    assign v_sync_end   = (v_count == (V_ACTIVE + V_FRONT + V_SYNC - 1));

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            h_count <= {H_WIDTH{1'b0}};
            v_count <= {V_WIDTH{1'b0}};
        end else begin
            if (h_max) begin
                h_count <= {H_WIDTH{1'b0}};
                if (v_max)
                    v_count <= {V_WIDTH{1'b0}};
                else
                    v_count <= v_count + 1'b1;
            end else begin
                h_count <= h_count + 1'b1;
            end
        end
    end

    wire h_active;
    wire v_active;
    assign h_active = (h_count < H_ACTIVE);
    assign v_active = (v_count < V_ACTIVE);

    wire hsync_int;
    wire vsync_int;

    assign hsync_int = (h_count >= (H_ACTIVE + H_FRONT)) &&
                       (h_count <  (H_ACTIVE + H_FRONT + H_SYNC));
    assign vsync_int = (v_count >= (V_ACTIVE + V_FRONT)) &&
                       (v_count <  (V_ACTIVE + V_FRONT + V_SYNC));

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            hsync <= 1'b0;
            vsync <= 1'b0;
            de    <= 1'b0;
        end else begin
            hsync <= hsync_int;
            vsync <= vsync_int;
            de    <= h_active && v_active;
        end
    end

endmodule

`default_nettype wire
