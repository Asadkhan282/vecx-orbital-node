// tb_vecx_slice_top.sv
// End-to-end integration testbench for VecX Orbital Compute Slice Supervisor:
// verifies SEU healing, MBU rollback IRQ, SEL power-cycle, and telemetry reset together.

`timescale 1ns/1ps

module tb_vecx_slice_top;
    logic        clk;
    logic        rst_n;
    logic        overcurrent_flag;
    logic        clear_fault;
    logic        pwr_en;
    logic        fault_irq;
    logic        slice_isolated;
    logic [1:0]  retry_count;
    logic [7:0]  wr_data;
    logic [12:0] wr_code;
    logic        rd_valid;
    logic [12:0] rd_code;
    logic [7:0]  rd_data;
    logic        rollback_irq;
    logic [15:0] seu_corrected_cnt;
    logic [15:0] mbu_rollback_cnt;

    vecx_slice_top dut (
        .clk              (clk),
        .rst_n            (rst_n),
        .overcurrent_flag (overcurrent_flag),
        .clear_fault      (clear_fault),
        .pwr_en           (pwr_en),
        .fault_irq        (fault_irq),
        .slice_isolated   (slice_isolated),
        .retry_count      (retry_count),
        .wr_data          (wr_data),
        .wr_code          (wr_code),
        .rd_valid         (rd_valid),
        .rd_code          (rd_code),
        .rd_data          (rd_data),
        .rollback_irq     (rollback_irq),
        .seu_corrected_cnt(seu_corrected_cnt),
        .mbu_rollback_cnt (mbu_rollback_cnt)
    );

    initial clk = 1'b0;
    always #5 clk = ~clk;

    task automatic step(input int n);
        repeat (n) @(posedge clk);
        #1;
    endtask

    initial begin
        $dumpfile("vecx_slice_top.vcd");
        $dumpvars(0, tb_vecx_slice_top);

        // Reset
        rst_n            = 1'b0;
        overcurrent_flag = 1'b0;
        clear_fault      = 1'b0;
        wr_data          = 8'h3C;
        rd_valid         = 1'b0;
        rd_code          = 13'd0;
        step(2);
        rst_n = 1'b1;
        #1;

        // TEST 1: 1-bit SEU healed silently (counter increments, power stays ON)
        rd_code  = wr_code ^ (13'd1 << 4);
        rd_valid = 1'b1;
        #1;
        if (rd_data !== 8'h3C || rollback_irq !== 1'b0)
            $fatal(1, "FAIL Test 1a: SEU not healed cleanly!");
        step(1);
        rd_valid = 1'b0;
        if (seu_corrected_cnt !== 16'd1 || mbu_rollback_cnt !== 16'd0 || pwr_en !== 1'b1)
            $fatal(1, "FAIL Test 1b: SEU telemetry mismatch!");
        $display("PASS Test 1: 1-bit SEU healed silently (seu_cnt=%0d).", seu_corrected_cnt);

        // TEST 2: 2-bit MBU raises rollback_irq WITHOUT cutting power
        rd_code  = wr_code ^ (13'd1 << 2) ^ (13'd1 << 9);
        rd_valid = 1'b1;
        #1;
        if (rollback_irq !== 1'b1 || pwr_en !== 1'b1)
            $fatal(1, "FAIL Test 2a: MBU did not raise rollback_irq cleanly!");
        step(1);
        rd_valid = 1'b0;
        if (mbu_rollback_cnt !== 16'd1 || pwr_en !== 1'b1)
            $fatal(1, "FAIL Test 2b: MBU telemetry mismatch!");
        $display("PASS Test 2: 2-bit MBU flagged rollback_irq (mbu_cnt=%0d, pwr_en=%b).",
                 mbu_rollback_cnt, pwr_en);

        // TEST 3: Real 4-cycle SEL cuts slice power
        overcurrent_flag = 1'b1;
        step(4);
        overcurrent_flag = 1'b0;
        if (pwr_en !== 1'b0 || fault_irq !== 1'b1 || retry_count !== 2'd1)
            $fatal(1, "FAIL Test 3: SEL did not cut slice power!");
        $display("PASS Test 3: SEL cut power (retry_count=%0d, pwr_en=%b).", retry_count, pwr_en);

        // TEST 4: clear_fault resets telemetry counters cleanly
        clear_fault = 1'b1;
        step(1);
        clear_fault = 1'b0;
        if (seu_corrected_cnt !== 16'd0 || mbu_rollback_cnt !== 16'd0)
            $fatal(1, "FAIL Test 4: Telemetry counters did not clear!");
        $display("PASS Test 4: Telemetry counters cleared cleanly.");

        $display("ALL 4 VECX SLICE INTEGRATION TESTS PASSED.");
        $finish;
    end
endmodule