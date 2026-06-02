// CERN Open Hardware Licence Version 2 — Strongly Reciprocal (CERN-OHL-S-2.0)
// SPDX-License-Identifier: CERN-OHL-S-2.0
//
// tb_sync_gen.v — Self-checking testbench for sync_gen_1080p60.v
// Neural Spatial Upscaler Module — TernaryCore Edge AI Platform

`default_nettype none
`timescale 1ns/1ps

module tb_sync_gen;

    localparam CLK_PERIOD = 10;
    localparam CLK_HALF   = 5;

    localparam H_ACTIVE = 1920;
    localparam H_FRONT  = 88;
    localparam H_SYNC   = 44;
    localparam H_BACK   = 148;
    localparam H_TOTAL  = 2200;
    localparam V_ACTIVE = 1080;
    localparam V_FRONT  = 4;
    localparam V_SYNC   = 5;
    localparam V_BACK   = 36;
    localparam V_TOTAL  = 1125;

    localparam CYCLES_PER_FRAME = H_TOTAL * V_TOTAL;

    reg  clk;
    reg  rst_n;
    wire hsync;
    wire vsync;
    wire de;

    sync_gen_1080p60 #(
        .H_ACTIVE(H_ACTIVE), .H_FRONT(H_FRONT),
        .H_SYNC(H_SYNC),     .H_BACK(H_BACK), .H_TOTAL(H_TOTAL),
        .V_ACTIVE(V_ACTIVE), .V_FRONT(V_FRONT),
        .V_SYNC(V_SYNC),     .V_BACK(V_BACK), .V_TOTAL(V_TOTAL)
    ) dut (
        .clk(clk),
        .rst_n(rst_n),
        .hsync(hsync),
        .vsync(vsync),
        .de(de)
    );

    initial clk = 0;
    always #(CLK_HALF) clk = ~clk;

    integer test_pass;
    integer test_fail;
    integer i;
    integer cycle;

    reg hsync_r, vsync_r, de_r;

    always @(posedge clk) hsync_r <= hsync;
    always @(posedge clk) vsync_r <= vsync;
    always @(posedge clk) de_r    <= de;

    initial begin
        $dumpfile("sim/tb_sync_gen.vcd");
        $dumpvars(0, dut);
    end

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
        integer h_total_measured;
        integer h_sync_measured;
        integer h_front_measured;
        integer h_back_measured;
        integer de_h_measured;

        integer prev_hsync;
        integer prev_vsync;
        integer prev_de;

        integer last_hsync_rise;
        integer last_vsync_rise;

        integer v_total_measured;
        integer v_sync_measured;
        integer de_line_starts;

        integer de_error;
        integer de_total_cycles;
        integer blank_cycles;
        integer active_cycles;
        integer hsync_toggles_in_vsync;
        integer h;
        integer v;
        integer idx;

        time frame_start_time;
        time frame_end_time;

        $display("============================================");
        $display(" tb_sync_gen — Self-Checking Testbench");
        $display("============================================");
        $display(" Sync Gen: CTA-861 1080p60 timing");
        $display(" H_TOTAL=%0d V_TOTAL=%0d  H_ACTIVE=%0d V_ACTIVE=%0d", H_TOTAL, V_TOTAL, H_ACTIVE, V_ACTIVE);
        $display("");

        test_pass = 0;
        test_fail = 0;

        // ─────────── Test 1: Reset state ───────────
        $display("── Test 1: Reset state ──");
        rst_n = 0;
        repeat (3) @(posedge clk);
        #1;
        check_eq(hsync === 1'b0, "hsync = 0 during reset");
        check_eq(vsync === 1'b0, "vsync = 0 during reset");
        check_eq(de    === 1'b0, "de    = 0 during reset");

        rst_n = 1;
        @(posedge clk); #1;
        check_eq(de === 1'b1, "de = 1 after reset release (first active pixel)");
        $display("");

        // ─────────── Test 2: H_TOTAL measurement ───────────
        $display("── Test 2: H_TOTAL = 2200 ──");
        rst_n = 0;
        repeat (3) @(posedge clk); #1;
        rst_n = 1;

        prev_hsync = 1'b0;
        last_hsync_rise = -1;
        for (cycle = 0; cycle < 3 * H_TOTAL + 100; cycle = cycle + 1) begin
            @(posedge clk);
            #1;
            if (hsync === 1'b1 && prev_hsync === 1'b0) begin
                if (last_hsync_rise >= 0) begin
                    h_total_measured = cycle - last_hsync_rise;
                    cycle = 3 * H_TOTAL + 100;
                end
                last_hsync_rise = cycle;
            end
            prev_hsync = hsync;
        end
        check_eq_val(h_total_measured, H_TOTAL, "H_TOTAL = 2200");
        $display("");

        // ─────────── Test 3: H_SYNC pulse width ───────────
        $display("── Test 3: H_SYNC pulse width = 44 ──");
        rst_n = 0;
        repeat (3) @(posedge clk); #1;
        rst_n = 1;

        prev_hsync = 1'b0;
        h_sync_measured = 0;
        for (cycle = 0; cycle < 3 * H_TOTAL + 100; cycle = cycle + 1) begin
            @(posedge clk); #1;
            if (hsync === 1'b1 && prev_hsync === 1'b0)
                h_sync_measured = 0;
            if (hsync === 1'b1)
                h_sync_measured = h_sync_measured + 1;
            if (hsync === 1'b0 && prev_hsync === 1'b1) begin
                check_eq_val(h_sync_measured, H_SYNC, "HSYNC pulse = 44 cycles");
                cycle = 3 * H_TOTAL + 100;
            end
            prev_hsync = hsync;
        end
        $display("");

        // ─────────── Test 4: DE active pixels per line ───────────
        $display("── Test 4: DE pixels per line = 1920 ──");
        rst_n = 0;
        repeat (3) @(posedge clk); #1;
        rst_n = 1;

        prev_de = 1'b0;
        de_h_measured = 0;
        for (cycle = 0; cycle < 3 * H_TOTAL + 100; cycle = cycle + 1) begin
            @(posedge clk); #1;
            if (de === 1'b1 && prev_de === 1'b0)
                de_h_measured = 0;
            if (de === 1'b1)
                de_h_measured = de_h_measured + 1;
            if (de === 1'b0 && prev_de === 1'b1) begin
                check_eq_val(de_h_measured, H_ACTIVE, "DE active width = 1920");
                cycle = 3 * H_TOTAL + 100;
            end
            prev_de = de;
        end
        $display("");

        // ─────────── Test 5: H front porch ───────────
        $display("── Test 5: H front porch = 88 ──");
        rst_n = 0;
        repeat (3) @(posedge clk); #1;
        rst_n = 1;
        @(posedge clk); #1;

        prev_hsync = 1'b0;
        prev_de    = 1'b1;  // DE=1 at start, so first 1→0 is the real transition
        h_front_measured = 0;
        for (cycle = 0; cycle < 3 * H_TOTAL + 100; cycle = cycle + 1) begin
            @(posedge clk); #1;
            if (de === 1'b0 && prev_de === 1'b1)
                h_front_measured = 0;
            if (de === 1'b0 && hsync === 1'b0)
                h_front_measured = h_front_measured + 1;
            if (hsync === 1'b1 && prev_hsync === 1'b0 && de === 1'b0) begin
                check_eq_val(h_front_measured, H_FRONT,
                             $sformatf("front porch = %0d (DE↓→HSYNC↑)", H_FRONT));
                cycle = 3 * H_TOTAL + 100;
            end
            prev_hsync = hsync;
            prev_de    = de;
        end
        $display("");

        // ─────────── Test 6: H back porch ───────────
        $display("── Test 6: H back porch = 148 ──");
        rst_n = 0;
        repeat (3) @(posedge clk); #1;
        rst_n = 1;
        @(posedge clk); #1;

        prev_hsync = 1'b0;
        prev_de    = 1'b1;  // DE=1 at start, skip first 1→0→1
        h_back_measured = 0;
        for (cycle = 0; cycle < 3 * H_TOTAL + 100; cycle = cycle + 1) begin
            @(posedge clk); #1;
            if (hsync === 1'b0 && prev_hsync === 1'b1 && de === 1'b0)
                h_back_measured = 0;
            if (hsync === 1'b0 && de === 1'b0)
                h_back_measured = h_back_measured + 1;
            if (de === 1'b1 && prev_de === 1'b0 && hsync === 1'b0) begin
                check_eq_val(h_back_measured, H_BACK,
                             $sformatf("back porch = %0d (HSYNC↓→DE↑)", H_BACK));
                cycle = 3 * H_TOTAL + 100;
            end
            prev_hsync = hsync;
            prev_de    = de;
        end
        $display("");

        // ─────────── Full-frame scan for tests 7-12, 14, 16 ───────────
        $display("── Full-frame scan (for tests 7-16) ──");
        rst_n = 0;
        repeat (3) @(posedge clk); #1;
        rst_n = 1;
        @(posedge clk); #1;
        @(posedge clk); #1;
        // Now h_count≈2, DE=1, steady state

        // Initialize tracking variables
        prev_hsync = 1'b0;
        prev_vsync = 1'b0;
        prev_de    = 1'b1;  // DE=1, so first 1→0 after this is the real front porch
        last_hsync_rise  = -1;
        last_vsync_rise  = -1;
        h_total_measured = 0;
        v_total_measured = 0;
        de_line_starts   = 0;
        de_total_cycles  = 0;
        v_sync_measured  = 0;
        de_error         = 0;
        hsync_toggles_in_vsync = 0;

        for (cycle = 0; cycle < CYCLES_PER_FRAME; cycle = cycle + 1) begin
            @(posedge clk);
            #1;

            // Count DE active cycles
            if (de === 1'b1) de_total_cycles = de_total_cycles + 1;

            // Count DE line starts (0→1 transitions)
            if (de === 1'b1 && prev_de === 1'b0)
                de_line_starts = de_line_starts + 1;

            // Measure H_TOTAL between hsync rising edges
            if (hsync === 1'b1 && prev_hsync === 1'b0) begin
                if (last_hsync_rise >= 0 && h_total_measured == 0)
                    h_total_measured = cycle - last_hsync_rise;
                last_hsync_rise = cycle;
            end

            // Measure V_TOTAL between vsync rising edges
            if (vsync === 1'b1 && prev_vsync === 1'b0) begin
                if (last_vsync_rise < 0) begin
                    last_vsync_rise = cycle;
                end else if (v_total_measured == 0) begin
                    v_total_measured = cycle - last_vsync_rise;
                end
            end

            // Count hsync toggles during vsync
            if (vsync === 1'b1 && hsync === 1'b1 && prev_hsync === 1'b0)
                hsync_toggles_in_vsync = hsync_toggles_in_vsync + 1;

            // DE correctness: check if DE asserted during sync
            if (de === 1'b1 && hsync === 1'b1) begin
                if (!de_error) $display("  FAIL: DE=1 during HSYNC at cycle %0d", cycle);
                de_error = 1;
            end
            if (de === 1'b1 && vsync === 1'b1) begin
                if (!de_error) $display("  FAIL: DE=1 during VSYNC at cycle %0d", cycle);
                de_error = 1;
            end

            prev_hsync = hsync;
            prev_vsync = vsync;
            prev_de    = de;
        end

        // Report full-frame results
        check_eq_val(h_total_measured, H_TOTAL, "H_TOTAL = 2200 (from full-frame scan)");
        check_eq_val(de_line_starts, V_ACTIVE, $sformatf("DE line starts = %0d", V_ACTIVE));
        check_eq_val(de_total_cycles, V_ACTIVE * H_ACTIVE,
                     $sformatf("DE=1 cycles = %0d × %0d = %0d", V_ACTIVE, H_ACTIVE, V_ACTIVE * H_ACTIVE));
        check_eq(de_error == 0, "DE never asserted during HSYNC or VSYNC");
        check_eq(hsync_toggles_in_vsync >= 4,
                 $sformatf("HSYNC toggled %0d times during VSYNC (expect >=4)", hsync_toggles_in_vsync));
        $display("");

        // ─────────── Test: VSYNC pulse duration ───────────
        $display("── VSYNC pulse duration ──");
        rst_n = 0;
        repeat (3) @(posedge clk); #1;
        rst_n = 1;

        prev_vsync = 1'b0;
        v_sync_measured = 0;
        for (cycle = 0; cycle < CYCLES_PER_FRAME * 2; cycle = cycle + 1) begin
            @(posedge clk); #1;
            if (vsync === 1'b1 && prev_vsync === 1'b0)
                v_sync_measured = 0;
            if (vsync === 1'b1)
                v_sync_measured = v_sync_measured + 1;
            if (vsync === 1'b0 && prev_vsync === 1'b1) begin
                check_eq_val(v_sync_measured, V_SYNC * H_TOTAL,
                             $sformatf("VSYNC pulse = %0d × %0d = %0d cycles", V_SYNC, H_TOTAL, V_SYNC * H_TOTAL));
                cycle = CYCLES_PER_FRAME * 2;
            end
            prev_vsync = vsync;
        end
        $display("");

        // ─────────── Test: Frame period ───────────
        $display("── Frame period ──");
        rst_n = 0;
        repeat (3) @(posedge clk); #1;
        rst_n = 1;

        prev_vsync = 1'b0;
        for (cycle = 0; cycle < CYCLES_PER_FRAME * 2; cycle = cycle + 1) begin
            @(posedge clk); #1;
            if (vsync === 1'b1 && prev_vsync === 1'b0) begin
                frame_start_time = $time;
                cycle = CYCLES_PER_FRAME * 2;
            end
            prev_vsync = vsync;
        end

        // Wait for vsync to deassert, then look for next rising edge
        prev_vsync = 1'b1;
        for (cycle = 0; cycle < CYCLES_PER_FRAME * 2; cycle = cycle + 1) begin
            @(posedge clk); #1;
            if (vsync === 1'b1 && prev_vsync === 1'b0) begin
                frame_end_time = $time;
                cycle = CYCLES_PER_FRAME * 2;
            end
            prev_vsync = vsync;
        end

        begin
            integer measured_ns;
            integer expected_ns;
            measured_ns = frame_end_time - frame_start_time;
            expected_ns = CYCLES_PER_FRAME * CLK_PERIOD;
            $display("  Measured frame = %0d ns (expected = %0d ns)", measured_ns, expected_ns);
            check_eq_val(measured_ns, expected_ns, "Frame period = H_TOTAL × V_TOTAL × clk_period");
        end
        $display("");

        // ─────────── Test: Async reset ───────────
        $display("── Async reset mid-frame ──");
        rst_n = 0;
        repeat (3) @(posedge clk); #1;
        rst_n = 1;
        repeat (500) @(posedge clk); #1;

        rst_n = 0;
        repeat (3) @(posedge clk); #1;
        check_eq(hsync === 1'b0, "hsync = 0 after async reset");
        check_eq(vsync === 1'b0, "vsync = 0 after async reset");
        check_eq(de    === 1'b0, "de    = 0 after async reset");

        rst_n = 1;
        @(posedge clk); #1;
        check_eq(de    === 1'b1, "de = 1 after reset recovery");
        check_eq(hsync === 1'b0, "hsync = 0 after reset recovery");
        $display("");

        // ─────────── Test: Blanking arithmetic ───────────
        $display("── Blanking arithmetic ──");
        check_eq_val(H_FRONT + H_SYNC + H_BACK, H_TOTAL - H_ACTIVE,
                     $sformatf("H: %0d + %0d + %0d = %0d", H_FRONT, H_SYNC, H_BACK, H_TOTAL - H_ACTIVE));
        check_eq_val(V_FRONT + V_SYNC + V_BACK, V_TOTAL - V_ACTIVE,
                     $sformatf("V: %0d + %0d + %0d = %0d", V_FRONT, V_SYNC, V_BACK, V_TOTAL - V_ACTIVE));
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
