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

    reg [CNT_LINE:0] lines_filled;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            lines_filled <= '0;
        end else if (frame_start) begin
            lines_filled <= '0;
        end else if (pixel_in_valid && col_last) begin
            if (lines_filled < LINES)
                lines_filled <= lines_filled + 1'b1;
        end
    end

    wire window_ready_int;
    assign window_ready_int = (lines_filled >= CNT_LINE'(2));

    wire [CNT_LINE-1:0] oldest_line;
    wire [CNT_LINE-1:0] middle_line;

    assign oldest_line = (wr_line >= 2)       ? (wr_line - 2) :
                         (wr_line == 1)       ? (LINES - 1)  :
                         (LINES - 2);

    assign middle_line = (wr_line >= 1) ? (wr_line - 1) : (LINES - 1);

    wire [CNT_COL-1:0] rd_col;
    assign rd_col = wr_col;

    wire [ADDR_BITS-1:0] rd_addr_oldest;
    wire [ADDR_BITS-1:0] rd_addr_middle;

    assign rd_addr_oldest = oldest_line * H_RES + rd_col;
    assign rd_addr_middle = middle_line * H_RES + rd_col;

    wire [WIDTH-1:0] ram_rd_oldest;
    wire [WIDTH-1:0] ram_rd_middle;

    assign ram_rd_oldest = line_buf_ram[rd_addr_oldest];
    assign ram_rd_middle = line_buf_ram[rd_addr_middle];

    wire [WIDTH-1:0] line0_int;
    wire [WIDTH-1:0] line1_int;
    wire [WIDTH-1:0] line2_int;

    assign line0_int = window_ready_int ? ram_rd_oldest : {WIDTH{1'b0}};
    assign line1_int = window_ready_int ? ram_rd_middle : {WIDTH{1'b0}};
    assign line2_int = window_ready_int ? pixel_in       : {WIDTH{1'b0}};

    reg [2:0][WIDTH-1:0] line_out_reg;
    reg                  window_ready_reg;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            line_out_reg     <= '0;
            window_ready_reg <= 1'b0;
        end else begin
            line_out_reg[0] <= line0_int;
            line_out_reg[1] <= line1_int;
            line_out_reg[2] <= line2_int;
            window_ready_reg <= window_ready_int;
        end
    end

    assign line_out     = line_out_reg;
    assign window_ready = window_ready_reg;

endmodule

`default_nettype wire
