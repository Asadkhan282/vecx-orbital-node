// tb_sel_watchdog.sv
// Self-checking testbench for VecX SEL Watchdog Controller

`timescale 1ns/1ps

module tb_sel_watchdog;
    localparam int DEGLITCH = 4;
    localparam int OFF_CYC  = 16;
    localparam int BLANK    = 12;
    localparam int RETRIES  = 3;

    logic       clk;
    logic       rst_n;
    logic       overcurrent_flag;
    logic       clear_fault;
    logic       pwr_en;
    logic       fault_irq;
    logic       slice_isolated;
    logic [1:0] retry_count;

    sel_watchdog #(
        .DEGLITCH_CYCLES(DEGLITCH),
        .OFF_CYCLES     (OFF_CYC),
        .BLANK_CYCLES   (BLANK),
        .MAX_RETRIES    (RETRIES)
    ) dut (
        .clk             (clk),
        .rst_n           (rst_n),
        .overcurrent_flag(overcurrent_flag),
        .clear_fault     (clear_fault),
        .pwr_en          (pwr_en),
        .fault_irq       (fault_irq),
        .slice_isolated  (slice_isolated),
        .retry_count     (retry_count)
    );

    initial clk = 1'b0;
    always #5 clk = ~clk;  // 100 MHz clock

    task automatic step(input int n);
        repeat (n) @(posedge clk);
        #1;
    endtask

    initial begin
        $dumpfile("sel_watchdog.vcd");
        $dumpvars(0, tb_sel_watchdog);

        // Reset
        rst_n            = 1'b0;
        overcurrent_flag = 1'b0;
        clear_fault      = 1'b0;
        step(2);
        rst_n = 1'b1;
        step(1);

        // TEST 1: Short 2-cycle glitch must be ignored
        overcurrent_flag = 1'b1;
        step(2);
        overcurrent_flag = 1'b0;
        step(2);
        if (pwr_en !== 1'b1 || retry_count !== 2'd0)
            $fatal(1, "FAIL Test 1: Glitch caused false trip!");
        $display("PASS Test 1: 2-cycle OC glitch rejected.");

        // TEST 2: Real 4-cycle SEL #1 cuts power
        overcurrent_flag = 1'b1;
        step(DEGLITCH);
        overcurrent_flag = 1'b0;
        if (pwr_en !== 1'b0 || fault_irq !== 1'b1 || retry_count !== 2'd1)
            $fatal(1, "FAIL Test 2: SEL #1 did not cut power! pwr_en=%b retry=%0d", pwr_en, retry_count);
        $display("PASS Test 2: SEL #1 cut power (retry_count=%0d).", retry_count);

        // Wait through power-off window into BOOT_WAIT
        step(OFF_CYC);
        if (pwr_en !== 1'b1)
            $fatal(1, "FAIL Test 3a: Power did not re-enable for BOOT_WAIT!");

        // TEST 3: Inrush current spike during blanking window must be ignored
        overcurrent_flag = 1'b1;
        step(BLANK);
        overcurrent_flag = 1'b0;
        if (pwr_en !== 1'b1 || retry_count !== 2'd1)
            $fatal(1, "FAIL Test 3b: Inrush spike during blanking caused re-trip!");
        $display("PASS Test 3: Startup inrush blanking held cleanly.");

        // TEST 4: SEL #2 (recovers) then SEL #3 (locks out to ISOLATED)
        overcurrent_flag = 1'b1;
        step(DEGLITCH);
        overcurrent_flag = 1'b0;
        if (pwr_en !== 1'b0 || slice_isolated !== 1'b0)
            $fatal(1, "FAIL Test 4a: SEL #2 should cut power without isolating.");
        step(OFF_CYC + BLANK);

        overcurrent_flag = 1'b1;
        step(DEGLITCH);
        overcurrent_flag = 1'b0;
        if (pwr_en !== 1'b0 || slice_isolated !== 1'b1)
            $fatal(1, "FAIL Test 4b: SEL #3 should isolate slice!");
        $display("PASS Test 4: Slice permanently isolated after %0d SEL trips.", RETRIES);

        // TEST 5: Host clear_fault recovers slice back to NORMAL
        clear_fault = 1'b1;
        step(1);
        clear_fault = 1'b0;
        step(1);
        if (pwr_en !== 1'b1 || slice_isolated !== 1'b0 || retry_count !== 2'd0)
            $fatal(1, "FAIL Test 5: Host clear_fault did not recover slice!");
        $display("PASS Test 5: Host clear_fault recovered slice cleanly.");

        $display("ALL 5 SEL WATCHDOG TESTS PASSED.");
        $finish;
    end
endmodule