// CERN Open Hardware Licence Version 2 — Strongly Reciprocal (CERN-OHL-S-2.0)
// SPDX-License-Identifier: CERN-OHL-S-2.0
//
// tb_line_buffer.v — Self-checking testbench for line_buffer.v
// Neural Spatial Upscaler Module — TernaryCore Edge AI Platform
//
// Feeds known sequential pixel data through the line buffer and verifies
// output correctness at each cycle. line_buffer.v has a 1-cycle registered
// output pipeline: outputs are checked on the clock edge following each feed.

`default_nettype none
`timescale 1ns/1ps

module tb_line_buffer;

    localparam TEST_WIDTH  = 8;
    localparam TEST_H_RES  = 10;
    localparam TEST_HEIGHT = 8;
    localparam TEST_LINES  = 3;

    localparam CLK_PERIOD = 37;
    localparam CLK_HALF   = 18.5;

    reg  clk;
    reg  rst_n;
    reg  [TEST_WIDTH-1:0] pixel_in;
    reg  pixel_in_valid;
    reg  frame_start;
    wire [2:0][TEST_WIDTH-1:0] line_out;
    wire window_ready;

    line_buffer #(
        .WIDTH (TEST_WIDTH),
        .HEIGHT(TEST_HEIGHT),
        .LINES (TEST_LINES),
        .H_RES (TEST_H_RES)
    ) dut (
        .clk            (clk),
        .rst_n          (rst_n),
        .pixel_in       (pixel_in),
        .pixel_in_valid (pixel_in_valid),
        .frame_start    (frame_start),
        .line_out       (line_out),
        .window_ready   (window_ready)
    );

    initial clk = 0;
    always #(CLK_HALF) clk = ~clk;

    integer test_pass;
    integer test_fail;
    integer line;
    integer col;
    integer c;

    initial begin
        $dumpfile("sim/tb_line_buffer.vcd");
        $dumpvars(0, dut);
        $dumpvars(1, tb_line_buffer.line_out);
        $dumpvars(1, tb_line_buffer.window_ready);
    end

    function [TEST_WIDTH-1:0] expected_pixel;
        input integer l, c;
        begin
            expected_pixel = (l * TEST_H_RES + c) % 256;
        end
    endfunction

    task drive_reset;
        begin
            rst_n          = 0;
            pixel_in       = 0;
            pixel_in_valid = 0;
            frame_start    = 0;
            repeat (5) @(posedge clk);
            #1;
            rst_n = 1;
            @(posedge clk);
            #1;
        end
    endtask

    task send_frame_start;
        begin
            pixel_in_valid = 0;
            frame_start = 1;
            @(posedge clk);
            #1;
            frame_start = 0;
            @(posedge clk);
            #1;
        end
    endtask

    task feed_pixel;
        input integer l, c;
        begin
            pixel_in       = expected_pixel(l, c);
            pixel_in_valid = 1;
            @(posedge clk);
            #1;
        end
    endtask

    task feed_line;
        input integer l;
        integer c;
        begin
            for (c = 0; c < TEST_H_RES; c = c + 1)
                feed_pixel(l, c);
        end
    endtask

    task check_eq;
        input integer cond;
        input string msg;
        begin
            if (cond) begin
                $display("  PASS: %s", msg);
                test_pass = test_pass + 1;
            end else begin
                $display("  FAIL: %s", msg);
                test_fail = test_fail + 1;
            end
        end
    endtask

    task check_eq_val;
        input integer actual;
        input integer expected;
        input string msg;
        begin
            if (actual === expected) begin
                $display("  PASS: %s", msg);
                test_pass = test_pass + 1;
            end else begin
                $display("  FAIL: %s (got=%0d exp=%0d)", msg, actual, expected);
                test_fail = test_fail + 1;
            end
        end
    endtask

    initial begin : test_runner
        $display("============================================");
        $display(" tb_line_buffer — Self-Checking Testbench");
        $display("============================================");
        $display(" Parameters: WIDTH=%0d H_RES=%0d HEIGHT=%0d LINES=%0d",
                 TEST_WIDTH, TEST_H_RES, TEST_HEIGHT, TEST_LINES);
        $display("");

        test_pass = 0;
        test_fail = 0;

        // ───────────────────────────────────────
        // Test 1: Reset state
        // ───────────────────────────────────────
        $display("── Test 1: Reset state ──");
        drive_reset;
        check_eq(window_ready === 0, "window_ready = 0 after reset");
        check_eq(line_out === 24'd0, "line_out = 0 after reset");
        $display("");

        // ───────────────────────────────────────
        // Test 2: First 2 lines — window_ready stays 0
        // ───────────────────────────────────────
        $display("── Test 2: First 2 lines (window_ready = 0) ──");
        drive_reset;
        send_frame_start;

        for (line = 0; line < 2; line = line + 1) begin
            for (col = 0; col < TEST_H_RES; col = col + 1) begin
                feed_pixel(line, col);
                check_eq(window_ready === 0,
                    $sformatf("window_ready=0 line=%0d col=%0d", line, col));
                check_eq(line_out === 24'd0,
                    $sformatf("line_out=0 line=%0d col=%0d", line, col));
            end
        end
        $display("");

        // ───────────────────────────────────────
        // Test 3: Third line — window asserts, outputs correct
        //
        // With registered output: flush one dummy cycle to
        // drain the pipeline, then feed + check on alternating edges.
        // ───────────────────────────────────────
        $display("── Test 3: Third line (window_ready asserts) ──");

        // Feed first pixel of line 2 (pipeline fill)
        feed_pixel(2, 0);
        // Output now reflects line 2 col 0 window (captured on previous edge)
        check_eq(window_ready === 1, "window_ready=1 at line=2");
        check_eq(line_out[0] === expected_pixel(0, 0),
            $sformatf("line_out[0] col=0 got=%0d", line_out[0]));
        check_eq(line_out[1] === expected_pixel(1, 0),
            $sformatf("line_out[1] col=0 got=%0d", line_out[1]));
        check_eq(line_out[2] === expected_pixel(2, 0),
            $sformatf("line_out[2] col=0 got=%0d exp=%0d", line_out[2], expected_pixel(2, 0)));

        // Feed remaining pixels of line 2
        for (col = 1; col < TEST_H_RES; col = col + 1) begin
            feed_pixel(2, col);
            check_eq(window_ready === 1,
                $sformatf("window_ready=1 line=2 col=%0d", col));
            check_eq(line_out[0] === expected_pixel(0, col),
                $sformatf("line_out[0] col=%0d", col));
            check_eq(line_out[1] === expected_pixel(1, col),
                $sformatf("line_out[1] col=%0d", col));
            check_eq(line_out[2] === expected_pixel(2, col),
                $sformatf("line_out[2] col=%0d got=%0d exp=%0d", col, line_out[2], expected_pixel(2, col)));
        end
        $display("");

        // ───────────────────────────────────────
        // Test 4: Ring buffer wrap (line 3 overwrites line 0)
        // ───────────────────────────────────────
        $display("── Test 4: Ring buffer wrap (line 3 overwrites line 0) ──");
        for (col = 0; col < TEST_H_RES; col = col + 1) begin
            feed_pixel(3, col);
            check_eq(window_ready === 1,
                $sformatf("window_ready=1 wrap line=3 col=%0d", col));
            check_eq(line_out[0] === expected_pixel(1, col),
                $sformatf("line_out[0] wrap col=%0d", col));
            check_eq(line_out[1] === expected_pixel(2, col),
                $sformatf("line_out[1] wrap col=%0d", col));
            check_eq(line_out[2] === expected_pixel(3, col),
                $sformatf("line_out[2] wrap col=%0d", col));
        end
        $display("");

        // ───────────────────────────────────────
        // Test 5: Multiple wraps through full frame
        // ───────────────────────────────────────
        $display("── Test 5: Multiple wraps (lines 4–%0d) ──", TEST_HEIGHT - 1);
        for (line = 4; line < TEST_HEIGHT; line = line + 1) begin
            for (col = 0; col < TEST_H_RES; col = col + 1) begin
                feed_pixel(line, col);
                check_eq(window_ready === 1,
                    $sformatf("window_ready=1 line=%0d col=%0d", line, col));
                check_eq(line_out[0] === expected_pixel(line-2, col),
                    $sformatf("line_out[0] line=%0d col=%0d", line, col));
                check_eq(line_out[1] === expected_pixel(line-1, col),
                    $sformatf("line_out[1] line=%0d col=%0d", line, col));
                check_eq(line_out[2] === expected_pixel(line,   col),
                    $sformatf("line_out[2] line=%0d col=%0d", line, col));
            end
        end
        $display("");

        // ───────────────────────────────────────
        // Test 6: Frame start resets internal state
        // ───────────────────────────────────────
        $display("── Test 6: Frame start reset ──");
        send_frame_start;
        check_eq(window_ready === 0, "window_ready = 0 after frame_start");
        check_eq(line_out === 24'd0, "line_out = 0 after frame_start");

        // Feed new frame — should behave identically to first frame
        send_frame_start;
        for (line = 0; line < 2; line = line + 1) begin
            for (col = 0; col < TEST_H_RES; col = col + 1) begin
                feed_pixel(line, col);
                check_eq(window_ready === 0,
                    $sformatf("frame2 window_ready=0 line=%0d col=%0d", line, col));
                check_eq(line_out === 24'd0,
                    $sformatf("frame2 line_out=0 line=%0d col=%0d", line, col));
            end
        end
        // First pixel of line 2
        feed_pixel(2, 0);
        check_eq(window_ready === 1, "frame2 window_ready=1 line=2");
        check_eq(line_out[0] === expected_pixel(0, 0), "frame2 line_out[0]");
        check_eq(line_out[1] === expected_pixel(1, 0), "frame2 line_out[1]");
        check_eq(line_out[2] === expected_pixel(2, 0), "frame2 line_out[2]");
        for (col = 1; col < TEST_H_RES; col = col + 1) begin
            feed_pixel(2, col);
            check_eq(line_out[0] === expected_pixel(0, col),
                $sformatf("frame2 line_out[0] col=%0d", col));
            check_eq(line_out[1] === expected_pixel(1, col),
                $sformatf("frame2 line_out[1] col=%0d", col));
            check_eq(line_out[2] === expected_pixel(2, col),
                $sformatf("frame2 line_out[2] col=%0d", col));
        end
        $display("");

        // ───────────────────────────────────────
        // Test 7: pixel_in_valid gating
        // ───────────────────────────────────────
        $display("── Test 7: pixel_in_valid gating ──");
        drive_reset;
        send_frame_start;
        feed_line(0);
        feed_line(1);
        feed_line(2);
        // window_ready should be 1 now

        // Deassert pixel_in_valid — buffer holds state
        pixel_in_valid = 0;
        repeat (3) begin
            @(posedge clk);
            #1;
        end
        check_eq(window_ready === 1, "window_ready stays 1 when pixel_in_valid=0");

        // Resume — outputs should be correct
        for (col = 0; col < TEST_H_RES; col = col + 1) begin
            feed_pixel(3, col);
            check_eq(window_ready === 1,
                $sformatf("gate window_ready=1 line=3 col=%0d", col));
            check_eq_val(line_out[0], expected_pixel(1, col),
                $sformatf("gate line_out[0] col=%0d", col));
            check_eq_val(line_out[1], expected_pixel(2, col),
                $sformatf("gate line_out[1] col=%0d", col));
            check_eq_val(line_out[2], expected_pixel(3, col),
                $sformatf("gate line_out[2] col=%0d", col));
        end
        $display("");

        // ───────────────────────────────────────
        // Test 8: Write pointer frozen without pixel_in_valid
        // ───────────────────────────────────────
        $display("── Test 8: Write pointer frozen during gap ──");
        drive_reset;
        send_frame_start;

        // Write first 5 pixels of line 0
        for (col = 0; col < 5; col = col + 1)
            feed_pixel(0, col);

        // Pause 3 cycles
        pixel_in_valid = 0;
        repeat (3) begin
            @(posedge clk);
            #1;
        end

        // Resume: write pixels 5-9
        for (col = 5; col < TEST_H_RES; col = col + 1)
            feed_pixel(0, col);

        // Write line 1
        feed_line(1);

        // Write line 2 and verify
        for (col = 0; col < TEST_H_RES; col = col + 1) begin
            feed_pixel(2, col);
            check_eq(window_ready === 1,
                $sformatf("gap window_ready=1 line=2 col=%0d", col));
            check_eq_val(line_out[0], expected_pixel(0, col),
                $sformatf("gap line_out[0] col=%0d", col));
            check_eq_val(line_out[1], expected_pixel(1, col),
                $sformatf("gap line_out[1] col=%0d", col));
            check_eq_val(line_out[2], expected_pixel(2, col),
                $sformatf("gap line_out[2] col=%0d", col));
        end
        $display("");

        // ───────────────────────────────────────
        // Test 9: Asynchronous reset during operation
        // ───────────────────────────────────────
        $display("── Test 9: Asynchronous reset during operation ──");
        drive_reset;
        send_frame_start;
        feed_line(0);
        feed_line(1);
        feed_line(2);

        // Assert reset mid-operation
        rst_n = 0;
        repeat (2) begin
            @(posedge clk);
            #1;
        end
        check_eq(window_ready === 0, "window_ready = 0 during rst_n = 0");
        check_eq(line_out === 24'd0, "line_out = 0 during rst_n = 0");
        rst_n = 1;
        @(posedge clk);
        #1;

        // Clean restart
        send_frame_start;
        feed_line(0);
        feed_line(1);
        feed_pixel(2, 0);
        check_eq(window_ready === 1, "async-rst restart window_ready=1");
        check_eq(line_out[0] === expected_pixel(0, 0), "async-rst restart line_out[0]");
        check_eq(line_out[1] === expected_pixel(1, 0), "async-rst restart line_out[1]");
        check_eq(line_out[2] === expected_pixel(2, 0), "async-rst restart line_out[2]");
        for (col = 1; col < TEST_H_RES; col = col + 1) begin
            feed_pixel(2, col);
            check_eq(line_out[0] === expected_pixel(0, col),
                $sformatf("async-rst line_out[0] col=%0d", col));
            check_eq(line_out[1] === expected_pixel(1, col),
                $sformatf("async-rst line_out[1] col=%0d", col));
            check_eq(line_out[2] === expected_pixel(2, col),
                $sformatf("async-rst line_out[2] col=%0d", col));
        end
        $display("");

        // ───────────────────────────────────────
        // Test 10: First/last pixel boundary across ring wrap
        // ───────────────────────────────────────
        $display("── Test 10: First/last pixel boundary across ring wrap ──");
        drive_reset;
        send_frame_start;
        feed_line(0);
        feed_line(1);

        // First pixel of line 2 (window asserts)
        feed_pixel(2, 0);
        check_eq(window_ready === 1, "boundary window_ready=1 first pixel line2");
        check_eq(line_out[0] === expected_pixel(0, 0), "boundary line_out[0] first pixel");
        check_eq(line_out[1] === expected_pixel(1, 0), "boundary line_out[1] first pixel");
        check_eq(line_out[2] === expected_pixel(2, 0), "boundary line_out[2] first pixel");

        // Last pixel of line 2 (col=H_RES-1)
        for (col = 1; col < TEST_H_RES - 1; col = col + 1)
            feed_pixel(2, col);
        feed_pixel(2, TEST_H_RES - 1);
        check_eq(line_out[0] === expected_pixel(0, TEST_H_RES-1),
            "boundary line_out[0] last pixel line2");
        check_eq(line_out[1] === expected_pixel(1, TEST_H_RES-1),
            "boundary line_out[1] last pixel line2");
        check_eq(line_out[2] === expected_pixel(2, TEST_H_RES-1),
            "boundary line_out[2] last pixel line2");

        // First pixel of line 3 (ring wrap — wr_line wraps 2→0)
        feed_pixel(3, 0);
        check_eq(line_out[0] === expected_pixel(1, 0),
            "boundary line_out[0] first pixel line3 (ring wrap)");
        check_eq(line_out[1] === expected_pixel(2, 0),
            "boundary line_out[1] first pixel line3 (ring wrap)");
        check_eq(line_out[2] === expected_pixel(3, 0),
            "boundary line_out[2] first pixel line3 (ring wrap)");
        $display("");

        // ───────────────────────────────────────
        // Results
        // ───────────────────────────────────────
        $display("============================================");
        if (test_fail == 0) begin
            $display(" ALL %0d CHECKS PASSED", test_pass);
            $display("============================================");
        end else begin
            $display(" %0d passed, %0d FAILED", test_pass, test_fail);
            $display("============================================");
            $fatal(1, "TESTBENCH FAILED");
        end

        repeat (5) @(posedge clk);
        $finish;
    end

endmodule

`default_nettype wire
