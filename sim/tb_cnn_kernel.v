// CERN Open Hardware Licence Version 2 — Strongly Reciprocal (CERN-OHL-S-2.0)
// SPDX-License-Identifier: CERN-OHL-S-2.0
//
// tb_cnn_kernel.v — Self-checking testbench for cnn_kernel_3x3.v
// Neural Spatial Upscaler Module — TernaryCore Edge AI Platform
//
// Feeds known 3×3 pixel windows and verifies kernel output against
// hand-computed golden references. The current kernel has identity
// pass-through weights (only centre tap = +1, all others = 0),
// so the expected output simply equals the centre pixel clamped to [0,255].

`default_nettype none
`timescale 1ns/1ps

module tb_cnn_kernel;

    localparam WIDTH       = 8;
    localparam CLK_PERIOD  = 37;
    localparam CLK_HALF    = 18.5;

    reg clk;
    reg rst_n;
    reg [8:0][WIDTH-1:0] pixel_window;

    wire [WIDTH-1:0] kernel_out;
    wire kernel_out_valid;

    cnn_kernel_3x3 #(
        .WIDTH(WIDTH)
    ) dut (
        .clk              (clk),
        .rst_n            (rst_n),
        .pixel_window     (pixel_window),
        .kernel_out       (kernel_out),
        .kernel_out_valid (kernel_out_valid)
    );

    initial clk = 0;
    always #(CLK_HALF) clk = ~clk;

    integer test_pass;
    integer test_fail;
    integer i;

    initial begin
        $dumpfile("sim/tb_cnn_kernel.vcd");
        $dumpvars(0, dut);
        $dumpvars(1, tb_cnn_kernel.kernel_out);
        $dumpvars(1, tb_cnn_kernel.kernel_out_valid);
        $dumpvars(1, tb_cnn_kernel.pixel_window);
    end

    function [WIDTH-1:0] golden;
        input [8:0][WIDTH-1:0] window;
        begin
            golden = window[4];
        end
    endfunction

    task drive_reset;
        begin
            rst_n        = 0;
            pixel_window = 72'd0;
            repeat (5) @(posedge clk);
            #1;
            rst_n = 1;
            @(posedge clk);
            #1;
        end
    endtask

    task apply_window;
        input [8:0][WIDTH-1:0] window;
        begin
            pixel_window = window;
            @(posedge clk);
            #1;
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
                $display("  PASS: %s (got=%0d)", msg, actual);
                test_pass = test_pass + 1;
            end else begin
                $display("  FAIL: %s (got=%0d exp=%0d)", msg, actual, expected);
                test_fail = test_fail + 1;
            end
        end
    endtask

    initial begin : test_runner
        $display("============================================");
        $display(" tb_cnn_kernel — Self-Checking Testbench");
        $display("============================================");
        $display(" Kernel: identity pass-through (centre tap +1)");
        $display("");

        test_pass = 0;
        test_fail = 0;

        // ───────────────────────────────────────
        // Test 1: Reset state
        // ───────────────────────────────────────
        $display("── Test 1: Reset state ──");

        // Assert reset, check state while rst_n=0
        rst_n        = 0;
        pixel_window = 72'd0;
        repeat (5) @(posedge clk);
        #1;
        check_eq(kernel_out_valid === 0, "kernel_out_valid = 0 during rst_n=0");
        check_eq(kernel_out === 8'd0,     "kernel_out = 0 during rst_n=0");

        // Release reset — kernel_out_valid asserts on first posedge after release
        rst_n = 1;
        @(posedge clk); #1;
        check_eq(kernel_out_valid === 1,   "kernel_out_valid = 1 after rst release");
        check_eq(kernel_out === 8'd0,      "kernel_out = 0 after rst release (no window yet)");

        // Apply first window
        apply_window({8'd0, 8'd0, 8'd0, 8'd0, 8'd42, 8'd0, 8'd0, 8'd0, 8'd0});
        @(posedge clk); #1;
        check_eq(kernel_out_valid === 1,   "kernel_out_valid = 1 after window");
        check_eq_val(kernel_out, 8'd42,    "kernel_out = 42 (centre pixel)");
        $display("");

        // ───────────────────────────────────────
        // Test 2: Uniform input — all-100
        // ───────────────────────────────────────
        $display("── Test 2: Uniform input (all 100) ──");
        drive_reset;
        repeat (2) @(posedge clk); #1;
        apply_window({8'd100, 8'd100, 8'd100,
                      8'd100, 8'd100, 8'd100,
                      8'd100, 8'd100, 8'd100});
        @(posedge clk); #1;
        check_eq_val(kernel_out, 8'd100,    "uniform all-100 → kernel_out = 100");
        check_eq(kernel_out_valid === 1,     "uniform all-100 → kernel_out_valid = 1");
        $display("");

        // ───────────────────────────────────────
        // Test 3: Centre-only nonzero
        // ───────────────────────────────────────
        $display("── Test 3: Centre-only nonzero (centre = 200) ──");
        apply_window({8'd0, 8'd0,   8'd0,
                      8'd0, 8'd200, 8'd0,
                      8'd0, 8'd0,   8'd0});
        @(posedge clk); #1;
        check_eq_val(kernel_out, 8'd200,    "centre=200 → kernel_out = 200");
        check_eq(kernel_out_valid === 1,     "centre-only → kernel_out_valid = 1");
        $display("");

        // ───────────────────────────────────────
        // Test 4: All-zeros input
        // ───────────────────────────────────────
        $display("── Test 4: All-zeros input ──");
        apply_window({8'd0, 8'd0, 8'd0,
                      8'd0, 8'd0, 8'd0,
                      8'd0, 8'd0, 8'd0});
        @(posedge clk); #1;
        check_eq_val(kernel_out, 8'd0,       "all-zeros → kernel_out = 0");
        check_eq(kernel_out_valid === 1,      "all-zeros → kernel_out_valid = 1");
        $display("");

        // ───────────────────────────────────────
        // Test 5: Checkerboard pattern
        // ───────────────────────────────────────
        $display("── Test 5: Checkerboard pattern ──");
        apply_window({8'd255, 8'd0,   8'd255,
                      8'd0,   8'd128, 8'd0,
                      8'd255, 8'd0,   8'd255});
        @(posedge clk); #1;
        check_eq_val(kernel_out, 8'd128,     "checkerboard centre=128 → kernel_out = 128");
        check_eq(kernel_out_valid === 1,      "checkerboard → kernel_out_valid = 1");
        $display("");

        // ───────────────────────────────────────
        // Test 6: Full-scale ramp through centre
        // ───────────────────────────────────────
        $display("── Test 6: Full-scale ramp through centre ──");
        for (i = 0; i < 256; i = i + 1) begin
            apply_window({8'd0, 8'd0, 8'd0,
                          8'd0, i,    8'd0,
                          8'd0, 8'd0, 8'd0});
            @(posedge clk); #1;
            if (kernel_out !== i) begin
                $display("  FAIL: ramp centre=%0d → kernel_out=%0d (exp=%0d)", i, kernel_out, i);
                test_fail = test_fail + 1;
            end
        end
        check_eq_val(kernel_out, 8'd255,     "ramp final: centre=255 → kernel_out = 255");
        check_eq(kernel_out_valid === 1,      "ramp → kernel_out_valid = 1 throughout");
        $display("");

        // ───────────────────────────────────────
        // Test 7: Edge input — centre nonzero, neighbours all 255
        // ───────────────────────────────────────
        $display("── Test 7: Edge input (all-255 neighbours, centre=50) ──");
        apply_window({8'd255, 8'd255, 8'd255,
                      8'd255, 8'd50,  8'd255,
                      8'd255, 8'd255, 8'd255});
        @(posedge clk); #1;
        check_eq_val(kernel_out, 8'd50,       "all-255 neighbours, centre=50 → kernel_out = 50");
        check_eq(kernel_out_valid === 1,       "edge input → kernel_out_valid = 1");

        apply_window({8'd0,   8'd0,   8'd0,
                      8'd255, 8'd127, 8'd255,
                      8'd255, 8'd255, 8'd255});
        @(posedge clk); #1;
        check_eq_val(kernel_out, 8'd127,      "mixed neighbours, centre=127 → kernel_out = 127");
        $display("");

        // ───────────────────────────────────────
        // Test 8: Asynchronous reset during operation
        // ───────────────────────────────────────
        $display("── Test 8: Asynchronous reset during operation ──");
        apply_window({8'd0, 8'd0, 8'd0, 8'd0, 8'd99, 8'd0, 8'd0, 8'd0, 8'd0});
        @(posedge clk); #1;
        check_eq_val(kernel_out, 8'd99,       "before async reset: kernel_out = 99");
        check_eq(kernel_out_valid === 1,       "before async reset: kernel_out_valid = 1");

        rst_n = 0;
        repeat (2) @(posedge clk); #1;
        check_eq(kernel_out_valid === 0,       "during rst_n=0: kernel_out_valid = 0");
        check_eq(kernel_out === 8'd0,          "during rst_n=0: kernel_out = 0");

        rst_n = 1;
        @(posedge clk); #1;
        apply_window({8'd0, 8'd0, 8'd0, 8'd0, 8'd77, 8'd0, 8'd0, 8'd0, 8'd0});
        @(posedge clk); #1;
        check_eq_val(kernel_out, 8'd77,       "after async reset: kernel_out = 77");
        check_eq(kernel_out_valid === 1,       "after async reset: kernel_out_valid = 1");
        $display("");

        // ───────────────────────────────────────
        // Test 9: Maximum value — all-255 input
        // ───────────────────────────────────────
        $display("── Test 9: All-255 input ──");
        apply_window({8'd255, 8'd255, 8'd255,
                      8'd255, 8'd255, 8'd255,
                      8'd255, 8'd255, 8'd255});
        @(posedge clk); #1;
        check_eq_val(kernel_out, 8'd255,      "all-255 → kernel_out = 255 (clamped)");
        check_eq(kernel_out_valid === 1,       "all-255 → kernel_out_valid = 1");
        $display("");

        // ───────────────────────────────────────
        // Test 10: Pipelined: back-to-back window changes
        // ───────────────────────────────────────
        $display("── Test 10: Pipelined back-to-back windows ──");
        drive_reset;
        repeat (2) @(posedge clk); #1;

        apply_window({8'd0, 8'd0, 8'd0, 8'd0, 8'd10, 8'd0, 8'd0, 8'd0, 8'd0});
        @(posedge clk); #1;
        check_eq_val(kernel_out, 8'd10,       "pipeline: cycle 1 → kernel_out = 10");

        apply_window({8'd0, 8'd0, 8'd0, 8'd0, 8'd20, 8'd0, 8'd0, 8'd0, 8'd0});
        @(posedge clk); #1;
        check_eq_val(kernel_out, 8'd20,       "pipeline: cycle 2 → kernel_out = 20");

        apply_window({8'd0, 8'd0, 8'd0, 8'd0, 8'd30, 8'd0, 8'd0, 8'd0, 8'd0});
        @(posedge clk); #1;
        check_eq_val(kernel_out, 8'd30,       "pipeline: cycle 3 → kernel_out = 30");
        check_eq(kernel_out_valid === 1,       "pipeline: kernel_out_valid stays asserted");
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
