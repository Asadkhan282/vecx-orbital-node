// tb_secded_13_8.sv
// Exhaustive self-checking testbench for VecX SECDED(13,8) codec:
// - Verifies clean round-trip
// - Injects all 13 possible 1-bit SEUs (100% correction check)
// - Injects all 78 possible 2-bit MBUs (100% detection check)

`timescale 1ns/1ps

module tb_secded_13_8;
    logic [7:0]  data_in;
    logic [12:0] code_out;
    logic [12:0] code_in;
    logic [7:0]  data_out;
    logic        single_err;
    logic        double_err;

    int seu_pass = 0;
    int mbu_pass = 0;

    secded_13_8 dut (
        .data_in   (data_in),
        .code_out  (code_out),
        .code_in   (code_in),
        .data_out  (data_out),
        .single_err(single_err),
        .double_err(double_err)
    );

    initial begin
        // TEST 1: Clean encode/decode
        data_in = 8'hA5;
        code_in = 13'd0;
        #1;
        code_in = code_out;
        #1;
        if (data_out !== 8'hA5 || single_err !== 1'b0 || double_err !== 1'b0)
            $fatal(1, "FAIL Test 1: Clean round-trip failed!");
        $display("PASS Test 1: Clean encode/decode (0x%02h -> 13'b%013b -> 0x%02h).",
                 data_in, code_out, data_out);

        // TEST 2: Exhaustive 1-bit SEU injection (all 13 bit positions)
        for (int i = 0; i < 13; i++) begin
            code_in = code_out ^ (13'd1 << i);
            #1;
            if (data_out !== data_in || single_err !== 1'b1 || double_err !== 1'b0)
                $fatal(1, "FAIL Test 2: SEU at bit %0d not corrected! out=0x%02h se=%b de=%b",
                       i, data_out, single_err, double_err);
            seu_pass++;
        end
        $display("PASS Test 2: %0d/13 single-bit SEUs corrected silently.", seu_pass);

        // TEST 3: Exhaustive 2-bit MBU injection (all 78 unique pairs)
        for (int i = 0; i < 13; i++) begin
            for (int j = i + 1; j < 13; j++) begin
                code_in = code_out ^ (13'd1 << i) ^ (13'd1 << j);
                #1;
                if (double_err !== 1'b1 || single_err !== 1'b0)
                    $fatal(1, "FAIL Test 3: MBU at bits (%0d,%0d) missed! se=%b de=%b",
                           i, j, single_err, double_err);
                mbu_pass++;
            end
        end
        $display("PASS Test 3: %0d/78 double-bit MBUs detected for rollback.", mbu_pass);

        $display("ALL EXHAUSTIVE SECDED(13,8) TESTS PASSED.");
        $finish;
    end
endmodule