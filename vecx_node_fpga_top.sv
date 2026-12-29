// vecx_node_fpga_top.sv
// Pin-efficient FPGA wrapper around vecx_node_top for Lattice iCE40UP5K (sg48).
// Reduces top-level I/O from 169 pins to 38 pins and registers telem_data and
// node_rollback_irq to eliminate combinational output feedthrough and glitches.

module vecx_node_fpga_top (
    input  logic       clk,
    input  logic       rst_n,

    // Critical real-time control pins (unmuxed)
    input  logic       overcurrent_flag,
    input  logic       clear_fault,
    input  logic       rd_valid,
    input  logic       scrub_enable,
    input  logic       scrub_tick,

    // Compact 8-bit input bus for host/memory stimulus
    input  logic       load_en,
    input  logic [2:0] load_sel,
    input  logic [7:0] data_in,

    // Compact 8-bit registered telemetry readout mux (1-cycle latency)
    input  logic [3:0] telem_sel,
    output logic [7:0] telem_data,

    // Critical real-time status outputs (unmuxed)
    output logic       pwr_en,
    output logic       fault_irq,
    output logic       slice_isolated,
    output logic       thermal_irq,
    output logic       safe_mode,
    output logic       node_rollback_irq,
    output logic       scrub_we
);

    // Internal stimulus registers feeding vecx_node_top
    logic [7:0]  wr_data;
    logic [12:0] rd_code;
    logic [12:0] scrub_rd_code;
    logic [7:0]  dram_temp_c;

    // Internal outputs from vecx_node_top
    logic [12:0] wr_code;
    logic [7:0]  rd_data;
    logic [3:0]  scrub_addr;
    logic [12:0] scrub_wr_code;
    logic [1:0]  retry_count;
    logic [1:0]  therm_mode;
    logic [6:0]  pwr_cap_pct;
    logic [15:0] seu_corrected_cnt;
    logic [15:0] mbu_rollback_cnt;
    logic [15:0] scrub_healed_cnt;
    logic [15:0] scrub_mbu_cnt;

    logic [7:0]  telem_mux_next;
    logic        node_rollback_irq_raw;

    always_ff @(posedge clk) begin
        if (!rst_n) begin
            wr_data       <= 8'd0;
            rd_code       <= 13'd0;
            scrub_rd_code <= 13'd0;
            dram_temp_c   <= 8'd45; // safe nominal boot temp
        end else if (load_en) begin
            case (load_sel)
                3'd0: wr_data             <= data_in;
                3'd1: rd_code[7:0]        <= data_in;
                3'd2: rd_code[12:8]       <= data_in[4:0];
                3'd3: scrub_rd_code[7:0]  <= data_in;
                3'd4: scrub_rd_code[12:8] <= data_in[4:0];
                3'd5: dram_temp_c         <= data_in;
                default: ;
            endcase
        end
    end

    vecx_node_top u_node (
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
        .node_rollback_irq(node_rollback_irq_raw),
        .seu_corrected_cnt(seu_corrected_cnt),
        .mbu_rollback_cnt (mbu_rollback_cnt),
        .scrub_healed_cnt (scrub_healed_cnt),
        .scrub_mbu_cnt    (scrub_mbu_cnt)
    );

    always_comb begin
        case (telem_sel)
            4'd0:  telem_mux_next = rd_data;
            4'd1:  telem_mux_next = wr_code[7:0];
            4'd2:  telem_mux_next = {3'b000, wr_code[12:8]};
            4'd3:  telem_mux_next = scrub_wr_code[7:0];
            4'd4:  telem_mux_next = {3'b000, scrub_wr_code[12:8]};
            4'd5:  telem_mux_next = {scrub_addr, therm_mode, retry_count};
            4'd6:  telem_mux_next = {1'b0, pwr_cap_pct};
            4'd7:  telem_mux_next = seu_corrected_cnt[7:0];
            4'd8:  telem_mux_next = seu_corrected_cnt[15:8];
            4'd9:  telem_mux_next = mbu_rollback_cnt[7:0];
            4'd10: telem_mux_next = mbu_rollback_cnt[15:8];
            4'd11: telem_mux_next = scrub_healed_cnt[7:0];
            4'd12: telem_mux_next = scrub_healed_cnt[15:8];
            4'd13: telem_mux_next = scrub_mbu_cnt[7:0];
            4'd14: telem_mux_next = scrub_mbu_cnt[15:8];
            default: telem_mux_next = 8'h00;
        endcase
    end

    // Register telemetry and rollback IRQ outputs to break combinational output paths
    always_ff @(posedge clk) begin
        if (!rst_n) begin
            telem_data        <= 8'h00;
            node_rollback_irq <= 1'b0;
        end else begin
            telem_data        <= telem_mux_next;
            node_rollback_irq <= node_rollback_irq_raw;
        end
    end

endmodule