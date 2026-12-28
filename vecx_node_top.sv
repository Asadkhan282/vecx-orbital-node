// vecx_node_top.sv
// Complete top-level fault, ECC-scrub, and thermal supervisor
// for one modular VecX 10 kW orbital compute node.

module vecx_node_top #(
    parameter int DEGLITCH_CYCLES = 4,
    parameter int OFF_CYCLES      = 16,
    parameter int BLANK_CYCLES    = 12,
    parameter int MAX_RETRIES     = 3,
    parameter int SCRUB_DEPTH     = 16,
    parameter int SCRUB_ADDR_W    = $clog2(SCRUB_DEPTH)
) (
    input  logic                    clk,
    input  logic                    rst_n,

    // Power / SEL protection
    input  logic                    overcurrent_flag,
    input  logic                    clear_fault,
    output logic                    pwr_en,
    output logic                    fault_irq,
    output logic                    slice_isolated,
    output logic [1:0]              retry_count,

    // Active memory ECC path
    input  logic [7:0]              wr_data,
    output logic [12:0]             wr_code,
    input  logic                    rd_valid,
    input  logic [12:0]             rd_code,
    output logic [7:0]              rd_data,

    // Autonomous background DRAM scrubber path
    input  logic                    scrub_enable,
    input  logic                    scrub_tick,
    output logic [SCRUB_ADDR_W-1:0] scrub_addr,
    input  logic [12:0]             scrub_rd_code,
    output logic                    scrub_we,
    output logic [12:0]             scrub_wr_code,

    // Closed-loop DRAM thermal guard
    input  logic [7:0]              dram_temp_c,
    output logic [1:0]              therm_mode,
    output logic [6:0]              pwr_cap_pct,
    output logic                    thermal_irq,
    output logic                    safe_mode,

    // Unified node health & rollback outputs
    output logic                    node_rollback_irq,
    output logic [15:0]             seu_corrected_cnt,
    output logic [15:0]             mbu_rollback_cnt,
    output logic [15:0]             scrub_healed_cnt,
    output logic [15:0]             scrub_mbu_cnt
);

    logic active_rollback_irq;
    logic scrub_mbu_irq;

    // 1) Active Slice Resilience Supervisor (SEL Watchdog + SECDED)
    vecx_slice_top #(
        .DEGLITCH_CYCLES(DEGLITCH_CYCLES),
        .OFF_CYCLES     (OFF_CYCLES),
        .BLANK_CYCLES   (BLANK_CYCLES),
        .MAX_RETRIES    (MAX_RETRIES)
    ) u_slice (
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
        .rollback_irq     (active_rollback_irq),
        .seu_corrected_cnt(seu_corrected_cnt),
        .mbu_rollback_cnt (mbu_rollback_cnt)
    );

    // 2) Autonomous Background DRAM Scrubber (gating off when slice is powered down)
    dram_scrubber #(
        .DEPTH (SCRUB_DEPTH),
        .ADDR_W(SCRUB_ADDR_W)
    ) u_scrubber (
        .clk             (clk),
        .rst_n           (rst_n),
        .enable          (scrub_enable && pwr_en),
        .scrub_tick      (scrub_tick),
        .scrub_addr      (scrub_addr),
        .mem_rd_code     (scrub_rd_code),
        .scrub_we        (scrub_we),
        .scrub_wr_code   (scrub_wr_code),
        .scrub_mbu_irq   (scrub_mbu_irq),
        .scrub_healed_cnt(scrub_healed_cnt),
        .scrub_mbu_cnt   (scrub_mbu_cnt)
    );

    // 3) Closed-Loop DRAM Thermal-Ceiling Guard (JEDEC 85 C / 95 C hysteresis)
    thermal_throttle_ctrl u_thermal (
        .clk        (clk),
        .rst_n      (rst_n),
        .dram_temp_c(dram_temp_c),
        .therm_mode (therm_mode),
        .pwr_cap_pct(pwr_cap_pct),
        .thermal_irq(thermal_irq),
        .safe_mode  (safe_mode)
    );

    // Unified rollback interrupt (active read MBU OR background scrub MBU)
    assign node_rollback_irq = active_rollback_irq || scrub_mbu_irq;

endmodule