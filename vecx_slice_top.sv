// vecx_slice_top.sv
// Top-level resilience supervisor for one VecX commodity GPU/HBM compute slice.
// Integrates SEL current-monitor watchdog + SECDED(13,8) ECC + telemetry counters.

module vecx_slice_top #(
    parameter int DEGLITCH_CYCLES = 4,
    parameter int OFF_CYCLES      = 16,
    parameter int BLANK_CYCLES    = 12,
    parameter int MAX_RETRIES     = 3
) (
    input  logic        clk,
    input  logic        rst_n,

    // Power / SEL protection interface
    input  logic        overcurrent_flag,
    input  logic        clear_fault,
    output logic        pwr_en,
    output logic        fault_irq,
    output logic        slice_isolated,
    output logic [1:0]  retry_count,

    // Memory ECC encode/decode interface
    input  logic [7:0]  wr_data,
    output logic [12:0] wr_code,
    input  logic        rd_valid,
    input  logic [12:0] rd_code,
    output logic [7:0]  rd_data,
    output logic        rollback_irq,

    // Slice health telemetry counters
    output logic [15:0] seu_corrected_cnt,
    output logic [15:0] mbu_rollback_cnt
);

    logic single_err;
    logic double_err;

    // --- 1) Hard Latch-Up (SEL) Watchdog ---
    sel_watchdog #(
        .DEGLITCH_CYCLES(DEGLITCH_CYCLES),
        .OFF_CYCLES     (OFF_CYCLES),
        .BLANK_CYCLES   (BLANK_CYCLES),
        .MAX_RETRIES    (MAX_RETRIES)
    ) u_sel_watchdog (
        .clk             (clk),
        .rst_n           (rst_n),
        .overcurrent_flag(overcurrent_flag),
        .clear_fault     (clear_fault),
        .pwr_en          (pwr_en),
        .fault_irq       (fault_irq),
        .slice_isolated  (slice_isolated),
        .retry_count     (retry_count)
    );

    // --- 2) Soft Error (SEU/MBU) SECDED(13,8) Codec ---
    secded_13_8 u_secded (
        .data_in   (wr_data),
        .code_out  (wr_code),
        .code_in   (rd_code),
        .data_out  (rd_data),
        .single_err(single_err),
        .double_err(double_err)
    );

    // --- 3) Telemetry & Rollback IRQ ---
    assign rollback_irq = rd_valid && double_err;

    always_ff @(posedge clk) begin
        if (!rst_n || clear_fault) begin
            seu_corrected_cnt <= 16'd0;
            mbu_rollback_cnt  <= 16'd0;
        end else if (rd_valid) begin
            if (single_err)
                seu_corrected_cnt <= seu_corrected_cnt + 16'd1;
            if (double_err)
                mbu_rollback_cnt  <= mbu_rollback_cnt + 16'd1;
        end
    end

endmodule