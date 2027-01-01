// tb_thermal_throttle_ctrl.sv
// Self-checking testbench for VecX DRAM thermal-ceiling guard FSM.
// Aligned with 84 C nominal DRAM steady state (88/84 THROTTLE, 93/89 SAFE).

`timescale 1ns/1ps

module tb_thermal_throttle_ctrl;
    logic       clk;
    logic       rst_n;
    logic [7:0] dram_temp_c;
    logic [1:0] therm_mode;
    logic [6:0] pwr_cap_pct;
    logic       thermal_irq;
    logic       safe_mode;

    thermal_throttle_ctrl dut (
        .clk        (clk),
        .rst_n      (rst_n),
        .dram_temp_c(dram_temp_c),
        .therm_mode (therm_mode),
        .pwr_cap_pct(pwr_cap_pct),
        .thermal_irq(thermal_irq),
        .safe_mode  (safe_mode)
    );

    initial clk = 1'b0;
    always #5 clk = ~clk;

    task automatic set_temp(input logic [7:0] t);
        dram_temp_c = t;
        @(posedge clk);
        #1;
    endtask

    initial begin
        $dumpfile("thermal_throttle.vcd");
        $dumpvars(0, tb_thermal_throttle_ctrl);

        rst_n       = 1'b0;
        dram_temp_c = 8'd84;
        repeat (2) @(posedge clk);
        rst_n = 1'b1;

        // 1) Nominal steady-state operating point (84 C) -> must stay FULL (100%)
        set_temp(8'd84);
        if (pwr_cap_pct !== 7'd100 || thermal_irq !== 1'b0 || safe_mode !== 1'b0)
            $fatal(1, "FAIL Test 1: Expected FULL 100%% at 84 C");
        $display("PASS Test 1: 84 C (nominal) -> FULL (100%%).");

        // 2) Cross 88 C -> enter THROTTLE (75%)
        set_temp(8'd88);
        if (pwr_cap_pct !== 7'd75 || thermal_irq !== 1'b1 || safe_mode !== 1'b0)
            $fatal(1, "FAIL Test 2: Expected THROTTLE 75%% at 88 C");
        $display("PASS Test 2: 88 C -> THROTTLE (75%%).");

        // 3) Hysteresis hold at 86 C (must STAY in THROTTLE)
        set_temp(8'd86);
        if (pwr_cap_pct !== 7'd75)
            $fatal(1, "FAIL Test 3: Hysteresis broken at 86 C (cap=%0d%%)", pwr_cap_pct);
        $display("PASS Test 3: 86 C -> stayed THROTTLE (hysteresis held).");

        // 4) Spike to 93 C -> enter SAFE (40%)
        set_temp(8'd93);
        if (pwr_cap_pct !== 7'd40 || safe_mode !== 1'b1 || thermal_irq !== 1'b1)
            $fatal(1, "FAIL Test 4: Expected SAFE 40%% at 93 C");
        $display("PASS Test 4: 93 C -> SAFE (40%%).");

        // 5) Hysteresis hold at 91 C (must STAY in SAFE)
        set_temp(8'd91);
        if (pwr_cap_pct !== 7'd40 || safe_mode !== 1'b1)
            $fatal(1, "FAIL Test 5: SAFE hysteresis broken at 91 C");
        $display("PASS Test 5: 91 C -> stayed SAFE (hysteresis held).");

        // 6) Cool to 89 C -> drop back to THROTTLE (75%)
        set_temp(8'd89);
        if (pwr_cap_pct !== 7'd75 || safe_mode !== 1'b0 || thermal_irq !== 1'b1)
            $fatal(1, "FAIL Test 6: Expected THROTTLE 75%% at 89 C");
        $display("PASS Test 6: 89 C -> stepped back to THROTTLE (75%%).");

        // 7) Cool to 84 C -> return cleanly to FULL (100%)
        set_temp(8'd84);
        if (pwr_cap_pct !== 7'd100 || thermal_irq !== 1'b0)
            $fatal(1, "FAIL Test 7: Expected FULL 100%% at 84 C");
        $display("PASS Test 7: 84 C -> recovered to FULL (100%%).");

        $display("ALL 7 THERMAL THROTTLE TESTS PASSED.");
        $finish;
    end
endmodule