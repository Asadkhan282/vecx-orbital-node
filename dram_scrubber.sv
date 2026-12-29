// dram_scrubber.sv
// Autonomous background SECDED(13,8) memory scrubber FSM for VecX orbital nodes.
// Single-port SRAM safe: holds scrub_addr aligned with scrub_we/scrub_wr_code
// for 1 cycle during in-place SEU repair (no address-skew corruption).

module dram_scrubber #(
    parameter int DEPTH  = 16,
    parameter int ADDR_W = $clog2(DEPTH)
) (
    input  logic              clk,
    input  logic              rst_n,
    input  logic              enable,           // 1 = scrubber active
    input  logic              scrub_tick,       // 1 = advance/check one word (idle cycle)

    // Memory interface (connects to external single-port SRAM/DRAM array)
    output logic [ADDR_W-1:0] scrub_addr,
    input  logic [12:0]       mem_rd_code,
    output logic              scrub_we,         // 1 = write repaired codeword back (registered)
    output logic [12:0]       scrub_wr_code,    // repaired codeword (registered, enabled on SEU)

    // Status & telemetry
    output logic              scrub_mbu_irq,    // 1 = uncorrectable 2-bit MBU found (registered)
    output logic [15:0]       scrub_healed_cnt, // total 1-bit SEUs repaired in place
    output logic [15:0]       scrub_mbu_cnt     // total 2-bit MBUs encountered
);

    logic [7:0]  decoded_data;
    logic [12:0] reencoded_code;
    logic        single_err;
    logic        double_err;
    logic        wb_pending;

    // Reuse verified SECDED(13,8) codec: decode read word & re-encode healed data
    secded_13_8 u_scrub_ecc (
        .data_in   (decoded_data),
        .code_out  (reencoded_code),
        .code_in   (mem_rd_code),
        .data_out  (decoded_data),
        .single_err(single_err),
        .double_err(double_err)
    );

    always_ff @(posedge clk) begin
        if (!rst_n) begin
            scrub_addr       <= '0;
            scrub_we         <= 1'b0;
            scrub_wr_code    <= '0;
            scrub_mbu_irq    <= 1'b0;
            scrub_healed_cnt <= 16'd0;
            scrub_mbu_cnt    <= 16'd0;
            wb_pending       <= 1'b0;
        end else begin
            scrub_we      <= 1'b0;
            scrub_mbu_irq <= 1'b0;

            if (wb_pending) begin
                // Write-back just completed on held scrub_addr; advance now.
                wb_pending <= 1'b0;
                if (scrub_addr == ADDR_W'(DEPTH - 1))
                    scrub_addr <= '0;
                else
                    scrub_addr <= scrub_addr + 1'b1;
            end else if (enable && scrub_tick) begin
                if (single_err) begin
                    // Schedule in-place write-back; hold scrub_addr for 1 cycle.
                    scrub_we         <= 1'b1;
                    scrub_wr_code    <= reencoded_code;
                    scrub_healed_cnt <= scrub_healed_cnt + 16'd1;
                    wb_pending       <= 1'b1;
                end else begin
                    if (double_err) begin
                        scrub_mbu_irq <= 1'b1;
                        scrub_mbu_cnt <= scrub_mbu_cnt + 16'd1;
                    end
                    if (scrub_addr == ADDR_W'(DEPTH - 1))
                        scrub_addr <= '0;
                    else
                        scrub_addr <= scrub_addr + 1'b1;
                end
            end
        end
    end

endmodule
