// CERN Open Hardware Licence Version 2 — Strongly Reciprocal (CERN-OHL-S-2.0)
// SPDX-License-Identifier: CERN-OHL-S-2.0
//
// line_buffer.v — BRAM sliding window line buffer
// Neural Spatial Upscaler Module — TernaryCore Edge AI Platform

`default_nettype none

module line_buffer #(
    parameter WIDTH  = 8,       // pixel bit depth
    parameter HEIGHT = 240,     // frame height (lines per frame)
    parameter LINES  = 3,       // number of lines to buffer
    parameter H_RES  = 320      // horizontal resolution (pixels per line)
) (
    input  wire                     clk,
    input  wire                     rst_n,
    input  wire [WIDTH-1:0]         pixel_in,
    input  wire                     pixel_in_valid,
    input  wire                     frame_start,
    output wire [2:0][WIDTH-1:0]    line_out,
    output wire                     window_ready
);

    localparam ADDR_BITS = $clog2(LINES * H_RES);
    localparam CNT_LINE  = $clog2(LINES);
    localparam CNT_COL   = $clog2(H_RES);

    reg [WIDTH-1:0] line_buf_ram [0:(LINES * H_RES) - 1];

    reg [CNT_LINE-1:0]  wr_line;
    reg [CNT_COL-1:0]   wr_col;

    wire [ADDR_BITS-1:0] curr_addr;
    assign curr_addr = wr_line * H_RES + wr_col;

    wire col_last;
    assign col_last = (wr_col == (H_RES - 1));

    wire [CNT_LINE-1:0] wr_line_next;
    assign wr_line_next = col_last ? ((wr_line == (LINES - 1)) ? {CNT_LINE{1'b0}} : wr_line + 1) : wr_line;

    wire [CNT_COL-1:0] wr_col_next;
    assign wr_col_next = col_last ? {CNT_COL{1'b0}} : wr_col + 1;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            wr_line <= {CNT_LINE{1'b0}};
            wr_col  <= {CNT_COL{1'b0}};
        end else if (frame_start) begin
            wr_line <= {CNT_LINE{1'b0}};
            wr_col  <= {CNT_COL{1'b0}};
        end else if (pixel_in_valid) begin
            line_buf_ram[curr_addr] <= pixel_in;
            wr_line <= wr_line_next;
            wr_col  <= wr_col_next;
        end
    end

    assign line_out     = '0;
    assign window_ready = 1'b0;

endmodule

`default_nettype wire
