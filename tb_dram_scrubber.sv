// tb_dram_scrubber.sv
// Self-checking testbench for VecX autonomous SECDED(13,8) background scrubber.
// Corrupts cold words with 1-bit SEUs and a 2-bit MBU, sweeps memory once,
// and verifies in-place repair + MBU alert + pointer wraparound.

`timescale 1ns/1ps

module tb_dram_scrubber;
    localparam int DEPTH  = 16;
    localparam int ADDR_W = $clog2(DEPTH);

    logic              clk;
    logic              rst_n;
    logic              enable;
    logic              scrub_tick;
    logic [ADDR_W-1:0] scrub_addr;
    logic [12:0]       mem_rd_code;
    logic              scrub_we;
    logic [12:0]       scrub_wr_code;
    logic              scrub_mbu_irq;
    logic [15:0]       scrub_healed_cnt;
    logic [15:0]       scrub_mbu_cnt;

    logic [12:0] mem      [0:DEPTH-1];
    logic [12:0] ref_code [0:DEPTH-1];
    logic [7:0]  init_byte;
    logic [12:0] enc_code;
    int          mbu_seen_addr = -1;

    // Helper encoder to populate golden memory
    secded_13_8 u_init_enc (
        .data_in   (init_byte),
        .code_out  (enc_code),
        .code_in   (13'd0),
        .data_out  (),
        .single_err(),
        .double_err()
    );

    dram_scrubber #(
        .DEPTH(DEPTH)
    ) dut (
        .clk             (clk),
        .rst_n           (rst_n),
        .enable          (enable),
        .scrub_tick      (scrub_tick),
        .scrub_addr      (scrub_addr),
        .mem_rd_code     (mem_rd_code),
        .scrub_we        (scrub_we),
        .scrub_wr_code   (scrub_wr_code),
        .scrub_mbu_irq   (scrub_mbu_irq),
        .scrub_healed_cnt(scrub_healed_cnt),
        .scrub_mbu_cnt   (scrub_mbu_cnt)
    );

    assign mem_rd_code = mem[scrub_addr];

    // Synchronous write-back of healed codewords
    always_ff @(posedge clk) begin
        if (scrub_we)
            mem[scrub_addr] <= scrub_wr_code;
        if (scrub_mbu_irq)
            mbu_seen_addr <= int'(scrub_addr);
    end

    initial clk = 1'b0;
    always #5 clk = ~clk;

    initial begin
        $dumpfile("dram_scrubber.vcd");
        $dumpvars(0, tb_dram_scrubber);

        // 1) Initialize all 16 words with clean SECDED codewords
        for (int i = 0; i < DEPTH; i++) begin
            init_byte = 8'(i * 17 + 5);
            #1;
            mem[i]      = enc_code;
            ref_code[i] = enc_code;
        end

        // 2) Inject faults into cold words
        mem[3]  = mem[3]  ^ (13'd1 << 5);                  // 1-bit SEU (data bit)
        mem[9]  = mem[9]  ^ (13'd1 << 12);                 // 1-bit SEU (overall parity bit)
        mem[12] = mem[12] ^ (13'd1 << 1) ^ (13'd1 << 7);   // 2-bit MBU (uncorrectable)

        // 3) Reset and run one full 16-word scrub sweep
        rst_n      = 1'b0;
        enable     = 1'b0;
        scrub_tick = 1'b0;
        repeat (2) @(posedge clk);
        rst_n      = 1'b1;
        enable     = 1'b1;
        scrub_tick = 1'b1;
        repeat (DEPTH) @(posedge clk);
        #1;
        scrub_tick = 1'b0;

        // 4) Verify results
        if (mem[3] !== ref_code[3])
            $fatal(1, "FAIL: mem[3] SEU not repaired! got=%013b exp=%013b", mem[3], ref_code[3]);
        if (mem[9] !== ref_code[9])
            $fatal(1, "FAIL: mem[9] parity SEU not repaired! got=%013b exp=%013b", mem[9], ref_code[9]);
        if (scrub_healed_cnt !== 16'd2)
            $fatal(1, "FAIL: Expected 2 healed SEUs, got %0d", scrub_healed_cnt);
        if (scrub_mbu_cnt !== 16'd1 || mbu_seen_addr !== 12)
            $fatal(1, "FAIL: Expected 1 MBU at addr 12, got cnt=%0d addr=%0d", scrub_mbu_cnt, mbu_seen_addr);
        if (scrub_addr !== '0)
            $fatal(1, "FAIL: Expected scrub_addr to wrap to 0, got %0d", scrub_addr);

        $display("PASS Test 1: mem[3] data SEU repaired in place.");
        $display("PASS Test 2: mem[9] parity SEU repaired in place.");
        $display("PASS Test 3: mem[12] 2-bit MBU flagged (scrub_mbu_irq at addr=%0d).", mbu_seen_addr);
        $display("PASS Test 4: Pointer wrapped cleanly (healed=%0d, mbu=%0d, addr=%0d).",
                 scrub_healed_cnt, scrub_mbu_cnt, scrub_addr);
        $display("ALL 4 DRAM SCRUBBER TESTS PASSED.");
        $finish;
    end
endmodule