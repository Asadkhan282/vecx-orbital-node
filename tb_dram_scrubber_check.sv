`timescale 1ns/1ps
module tb_dram_scrubber_check;
    localparam int DEPTH  = 16;
    localparam int ADDR_W = 4;

    logic              clk = 0, rst_n = 0, enable = 1, scrub_tick = 0;
    logic [ADDR_W-1:0] scrub_addr;
    logic [12:0]       mem [0:DEPTH-1];
    logic [12:0]       golden [0:DEPTH-1];
    logic [12:0]       mem_rd_code, scrub_wr_code;
    logic              scrub_we, scrub_mbu_irq;
    logic [15:0]       scrub_healed_cnt, scrub_mbu_cnt;

    logic [7:0]  enc_in;
    logic [12:0] enc_out;
    secded_13_8 u_ref_enc (.data_in(enc_in), .code_out(enc_out), .code_in(13'd0), .data_out(), .single_err(), .double_err());

    assign mem_rd_code = mem[scrub_addr];

    dram_scrubber #(.DEPTH(DEPTH), .ADDR_W(ADDR_W)) dut (
        .clk(clk), .rst_n(rst_n), .enable(enable), .scrub_tick(scrub_tick),
        .scrub_addr(scrub_addr), .mem_rd_code(mem_rd_code),
        .scrub_we(scrub_we), .scrub_wr_code(scrub_wr_code),
        .scrub_mbu_irq(scrub_mbu_irq),
        .scrub_healed_cnt(scrub_healed_cnt), .scrub_mbu_cnt(scrub_mbu_cnt)
    );

    always #5 clk = ~clk;

    // Single-port SRAM write-back on held scrub_addr
    always_ff @(posedge clk) begin
        if (scrub_we)
            mem[scrub_addr] <= scrub_wr_code;
    end

    int i, errs = 0;
    initial begin
        for (i = 0; i < DEPTH; i++) begin
            enc_in = 8'(i * 13 + 7);
            #1;
            golden[i] = enc_out;
            mem[i]    = enc_out;
        end
        // Inject 1-bit SEUs at addr 2, 5, 15 and 2-bit MBU at addr 9
        mem[2]  = mem[2]  ^ 13'b0_0000_0000_0100;
        mem[5]  = mem[5]  ^ 13'b0_0010_0000_0000;
        mem[15] = mem[15] ^ 13'b1_0000_0000_0000;
        mem[9]  = mem[9]  ^ 13'b0_0000_0011_0000;

        repeat (2) @(posedge clk);
        rst_n = 1; scrub_tick = 1;
        repeat (19) @(posedge clk);
        scrub_tick = 0;
        repeat (2) @(posedge clk);

        for (i = 0; i < DEPTH; i++) begin
            if (i == 9) begin
                if (mem[i] == golden[i]) begin $display("FAIL: MBU at 9 changed"); errs++; end
            end else if (mem[i] !== golden[i]) begin
                $display("FAIL: addr %0d got %b expected %b", i, mem[i], golden[i]);
                errs++;
            end
        end
        if (scrub_healed_cnt !== 16'd3) begin $display("FAIL: healed=%0d (exp 3)", scrub_healed_cnt); errs++; end
        if (scrub_mbu_cnt    !== 16'd1) begin $display("FAIL: mbu=%0d (exp 1)", scrub_mbu_cnt); errs++; end

        if (errs == 0) $display("PASS: ALL 16 ADDRESSES ALIGNED (3 SEUs healed in place, 1 MBU flagged, 0 neighbor corruption)");
        else           $display("FAIL: %0d errors", errs);
        $finish;
    end
endmodule
