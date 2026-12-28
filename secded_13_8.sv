// secded_13_8.sv
// Synthesizable Hamming(12,8) + overall parity SECDED(13,8) codec
// for soft-error (SEU/MBU) protection in VecX orbital compute nodes.

module secded_13_8 (
    // Encoder path
    input  logic [7:0]  data_in,
    output logic [12:0] code_out,

    // Decoder path
    input  logic [12:0] code_in,
    output logic [7:0]  data_out,
    output logic        single_err,   // 1 = correctable 1-bit SEU detected & fixed
    output logic        double_err    // 1 = uncorrectable 2-bit MBU (trigger rollback)
);

    // --- Encoder: map 8 data bits into 1-based Hamming positions 1..12 ---
    logic p1, p2, p4, p8, p0;
    logic [11:0] h_enc;

    always_comb begin
        p1 = data_in[0] ^ data_in[1] ^ data_in[3] ^ data_in[4] ^ data_in[6];
        p2 = data_in[0] ^ data_in[2] ^ data_in[3] ^ data_in[5] ^ data_in[6];
        p4 = data_in[1] ^ data_in[2] ^ data_in[3] ^ data_in[7];
        p8 = data_in[4] ^ data_in[5] ^ data_in[6] ^ data_in[7];

        // index i holds 1-based Hamming position (i + 1)
        h_enc[0]  = p1;          // pos 1
        h_enc[1]  = p2;          // pos 2
        h_enc[2]  = data_in[0];  // pos 3
        h_enc[3]  = p4;          // pos 4
        h_enc[4]  = data_in[1];  // pos 5
        h_enc[5]  = data_in[2];  // pos 6
        h_enc[6]  = data_in[3];  // pos 7
        h_enc[7]  = p8;          // pos 8
        h_enc[8]  = data_in[4];  // pos 9
        h_enc[9]  = data_in[5];  // pos 10
        h_enc[10] = data_in[6];  // pos 11
        h_enc[11] = data_in[7];  // pos 12

        p0 = ^h_enc;             // overall parity across all 12 bits
        code_out = {p0, h_enc};
    end

    // --- Decoder: recompute syndrome & overall parity ---
    logic [3:0]  syndrome;
    logic        overall_p;
    logic [11:0] h_dec;

    always_comb begin
        h_dec = code_in[11:0];

        // pos 1=h[0], 2=h[1], 3=h[2], 4=h[3], 5=h[4], 6=h[5], 7=h[6],
        //     8=h[7], 9=h[8], 10=h[9], 11=h[10], 12=h[11]
        syndrome[0] = h_dec[0] ^ h_dec[2] ^ h_dec[4] ^ h_dec[6] ^ h_dec[8]  ^ h_dec[10];
        syndrome[1] = h_dec[1] ^ h_dec[2] ^ h_dec[5] ^ h_dec[6] ^ h_dec[9]  ^ h_dec[10];
        syndrome[2] = h_dec[3] ^ h_dec[4] ^ h_dec[5] ^ h_dec[6] ^ h_dec[11];
        syndrome[3] = h_dec[7] ^ h_dec[8] ^ h_dec[9] ^ h_dec[10] ^ h_dec[11];

        overall_p = ^code_in;

        single_err = 1'b0;
        double_err = 1'b0;

        if (overall_p == 1'b1) begin
            single_err = 1'b1;
            if (syndrome != 4'd0 && syndrome <= 4'd12)
                h_dec[syndrome - 4'd1] = ~h_dec[syndrome - 4'd1]; // flip bad bit
        end else if (syndrome != 4'd0) begin
            double_err = 1'b1;
        end

        data_out = {h_dec[11], h_dec[10], h_dec[9], h_dec[8],
                    h_dec[6],  h_dec[5],  h_dec[4], h_dec[2]};
    end

endmodule