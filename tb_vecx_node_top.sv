// tb_vecx_node_top.sv
// Full-chip integration testbench for VecX 10 kW Orbital Compute Node Supervisor:
// tests thermal throttling, active SEU healing, autonomous scrub repair,
// unified MBU rollback IRQ, and automatic scrubber gating during SEL power-cut.

`timescale 1ns/1ps

module tb_vecx_node_top;
    localparam int DEPTH  = 16;
    localparam int ADDR_W = $clog2(DEPTH);

    logic              clk;
    logic              rst_n;
    logic              overcurrent_flag;
    logic              clear_fault;
    logic              pwr_en;
    logic              fault_irq;
    logic              slice_isolated;
    logic [1:0]        retry_count;
    logic [7:0]        wr_data;
    logic [12:0]       wr_code;
    logic              rd_valid;
    logic [12:0]       rd_code;
    logic [7:0]        rd_data;
    logic              scrub_enable;
    logic              scrub_tick;
    logic [ADDR_W-1:0] scrub_addr;
    logic [12:0]       scrub_rd_code;
    logic              scrub_we;
    logic [12:0]       scrub_wr_code;
    logic [7:0]        dram_temp_c;
    logic [1:0]        therm_mode;
    logic [6:0]        pwr_cap_pct;
    logic              thermal_irq;
    logic              safe_mode;
    logic              node_rollback_irq;
    logic [15:0]       seu_corrected_cnt;
    logic [15:0]       mbu_rollback_cnt;
    logic [15:0]       scrub_healed_cnt;
    logic [15:0]       scrub_mbu_cnt;

    logic [12:0] mem      [0:DEPTH-1];
    logic [12:0] ref_code [0:DEPTH-1];
    logic [ADDR_W-1:0] addr_paused;

    vecx_node_top #(.SCRUB_DEPTH(DEPTH)) dut (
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
        .scrub_enable     (scrub_enable),
        .scrub_tick       (scrub_tick),
        .scrub_addr       (scrub_addr),
        .scrub_rd_code    (scrub_rd_code),
        .scrub_we         (scrub_we),
        .scrub_wr_code    (scrub_wr_code),
        .dram_temp_c      (dram_temp_c),
        .therm_mode       (therm_mode),
        .pwr_cap_pct      (pwr_cap_pct),
        .thermal_irq      (thermal_irq),
        .safe_mode        (safe_mode),
        .node_rollback_irq(node_rollback_irq),
        .seu_corrected_cnt(seu_corrected_cnt),
        .mbu_rollback_cnt (mbu_rollback_cnt),
        .scrub_healed_cnt (scrub_healed_cnt),
        .scrub_mbu_cnt    (scrub_mbu_cnt)
    );

    assign scrub_rd_code = mem[scrub_addr];

    always_ff @(posedge clk) begin
        if (scrub_we)
            mem[scrub_addr] <= scrub_wr_code;
    end

    initial clk = 1'b0;
    always #5 clk = ~clk;

    task automatic step(input int n);
        repeat (n) @(posedge clk);
        #1;
    endtask

    initial begin
        $dumpfile("vecx_node_top.vcd");
        $dumpvars(0, tb_vecx_node_top);

        // Initialize golden memory using DUT encoder
        for (int i = 0; i < DEPTH; i++) begin
            wr_data = 8'(i * 11 + 3);
            #1;
            mem[i]      = wr_code;
            ref_code[i] = wr_code;
        end

        // Inject cold faults: 1-bit SEU at addr 2, 2-bit MBU at addr 5
        mem[2] = mem[2] ^ (13'd1 << 3);
        mem[5] = mem[5] ^ (13'd1 << 1) ^ (13'd1 << 6);

        // Reset
        rst_n            = 1'b0;
        overcurrent_flag = 1'b0;
        clear_fault      = 1'b0;
        wr_data          = 8'h5A;
        rd_valid         = 1'b0;
        rd_code          = 13'd0;
        scrub_enable     = 1'b1;
        scrub_tick       = 1'b0;
        dram_temp_c      = 8'd84;
        step(2);
        rst_n = 1'b1;
        step(1);

        // TEST 1: Thermal guard holds 84 C nominal (FULL 100%) -> 88 C (THROTTLE 75%) -> 93 C (SAFE 40%)
        dram_temp_c = 8'd84;
        step(1);
        if (pwr_cap_pct !== 7'd100 || thermal_irq !== 1'b0 || safe_mode !== 1'b0)
            $fatal(1, "FAIL Test 1a: Expected FULL 100%% at 84 C nominal");
        dram_temp_c = 8'd88;
        step(1);
        if (pwr_cap_pct !== 7'd75 || thermal_irq !== 1'b1)
            $fatal(1, "FAIL Test 1b: Expected THROTTLE 75%% at 88 C");
        dram_temp_c = 8'd93;
        step(1);
        if (pwr_cap_pct !== 7'd40 || safe_mode !== 1'b1)
            $fatal(1, "FAIL Test 1c: Expected SAFE 40%% at 93 C");
        $display("PASS Test 1: Thermal guard held 84 C nominal (100%%) and escalated -> 75%% -> 40%%.");

        // TEST 2: Active read 1-bit SEU healed silently
        rd_code  = wr_code ^ (13'd1 << 7);
        rd_valid = 1'b1;
        #1;
        if (rd_data !== 8'h5A || node_rollback_irq !== 1'b0)
            $fatal(1, "FAIL Test 2a: Active SEU not healed cleanly!");
        step(1);
        rd_valid = 1'b0;
        if (seu_corrected_cnt !== 16'd1)
            $fatal(1, "FAIL Test 2b: Active SEU counter mismatch!");
        $display("PASS Test 2: Active read 1-bit SEU healed silently (cnt=%0d).", seu_corrected_cnt);

        // TEST 3: Background scrubber sweeps addr 0..2 and heals mem[2] in place
        // (registered 1-cycle write-back holds addr=2 during wb_pending)
        scrub_tick = 1'b1;
        step(4);
        scrub_tick = 1'b0;
        if (mem[2] !== ref_code[2] || scrub_healed_cnt !== 16'd1)
            $fatal(1, "FAIL Test 3: Background scrub did not heal mem[2]!");
        $display("PASS Test 3: Background scrubber healed mem[2] in place.");

        // TEST 4: Advance to addr 5 and verify unified node_rollback_irq on MBU
        // (scrub_mbu_irq is registered 1 cycle after addr 5 is sampled)
        scrub_tick = 1'b1;
        step(3); // addr 3 -> 4 -> 5 (registers scrub_mbu_irq=1, advances to 6)
        scrub_tick = 1'b0;
        if (node_rollback_irq !== 1'b1)
            $fatal(1, "FAIL Test 4a: Expected unified node_rollback_irq at addr 5!");
        if (scrub_mbu_cnt !== 16'd1)
            $fatal(1, "FAIL Test 4b: scrub_mbu_cnt mismatch!");
        $display("PASS Test 4: Unified node_rollback_irq asserted on background MBU (addr=5).");

        // TEST 5: SEL power-cut automatically gates scrubber off
        overcurrent_flag = 1'b1;
        step(4);
        overcurrent_flag = 1'b0;
        addr_paused = scrub_addr;
        scrub_tick  = 1'b1;
        step(3);
        scrub_tick  = 1'b0;
        if (pwr_en !== 1'b0 || scrub_addr !== addr_paused || scrub_we !== 1'b0)
            $fatal(1, "FAIL Test 5: Scrubber did not pause while slice power was cut!");
        $display("PASS Test 5: Scrubber paused automatically during SEL power-cut (addr=%0d).", scrub_addr);

        $display("ALL 5 FULL-CHIP VECX NODE INTEGRATION TESTS PASSED.");
        $finish;
    end
endmodule