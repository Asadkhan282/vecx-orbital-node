// tb_vecx_demo_trace.sv
// Drives a 100-cycle orbital fault timeline through vecx_node_top.sv
// and logs cycle-accurate supervisor outputs to vecx_demo_trace.csv.
`timescale 1ns/1ps

module tb_vecx_demo_trace;
    localparam int SCRUB_DEPTH  = 16;
    localparam int SCRUB_ADDR_W = $clog2(SCRUB_DEPTH);

    logic                    clk = 1'b0;
    logic                    rst_n = 1'b0;

    logic                    overcurrent_flag = 1'b0;
    logic                    clear_fault = 1'b0;
    logic                    pwr_en;
    logic                    fault_irq;
    logic                    slice_isolated;
    logic [1:0]              retry_count;

    logic [7:0]              wr_data = 8'hA5;
    logic [12:0]             wr_code;
    logic                    rd_valid = 1'b0;
    logic [12:0]             rd_code = 13'd0;
    logic [7:0]              rd_data;

    logic                    scrub_enable = 1'b1;
    logic                    scrub_tick = 1'b0;
    logic [SCRUB_ADDR_W-1:0] scrub_addr;
    logic [12:0]             scrub_rd_code;
    logic                    scrub_we;
    logic [12:0]             scrub_wr_code;

    logic [7:0]              dram_temp_c = 8'd84;
    logic [1:0]              therm_mode;
    logic [6:0]              pwr_cap_pct;
    logic                    thermal_irq;
    logic                    safe_mode;

    logic                    node_rollback_irq;
    logic [15:0]             seu_corrected_cnt;
    logic [15:0]             mbu_rollback_cnt;
    logic [15:0]             scrub_healed_cnt;
    logic [15:0]             scrub_mbu_cnt;

    // External/supervisor SRAM array (not GPU HBM)
    logic [12:0] sram [0:SCRUB_DEPTH-1];
    logic [12:0] clean_code;
    integer      fd;
    integer      c;
    reg [127:0]  ev_name;

    assign scrub_rd_code = sram[scrub_addr];

    always #5 clk = ~clk;

    always_ff @(posedge clk) begin
        if (scrub_we)
            sram[scrub_addr] <= scrub_wr_code;
    end

    vecx_node_top #(
        .DEGLITCH_CYCLES (4),
        .OFF_CYCLES      (16),
        .BLANK_CYCLES    (12),
        .MAX_RETRIES     (3),
        .SCRUB_DEPTH     (SCRUB_DEPTH)
    ) dut (
        .clk               (clk),
        .rst_n             (rst_n),
        .overcurrent_flag  (overcurrent_flag),
        .clear_fault       (clear_fault),
        .pwr_en            (pwr_en),
        .fault_irq         (fault_irq),
        .slice_isolated    (slice_isolated),
        .retry_count       (retry_count),
        .wr_data           (wr_data),
        .wr_code           (wr_code),
        .rd_valid          (rd_valid),
        .rd_code           (rd_code),
        .rd_data           (rd_data),
        .scrub_enable      (scrub_enable),
        .scrub_tick        (scrub_tick),
        .scrub_addr        (scrub_addr),
        .scrub_rd_code     (scrub_rd_code),
        .scrub_we          (scrub_we),
        .scrub_wr_code     (scrub_wr_code),
        .dram_temp_c       (dram_temp_c),
        .therm_mode        (therm_mode),
        .pwr_cap_pct       (pwr_cap_pct),
        .thermal_irq       (thermal_irq),
        .safe_mode         (safe_mode),
        .node_rollback_irq (node_rollback_irq),
        .seu_corrected_cnt (seu_corrected_cnt),
        .mbu_rollback_cnt  (mbu_rollback_cnt),
        .scrub_healed_cnt  (scrub_healed_cnt),
        .scrub_mbu_cnt     (scrub_mbu_cnt)
    );

    initial begin
        // Preload supervisor SRAM with valid encoded codewords
        wr_data = 8'h5A;
        #1;
        clean_code = wr_code;
        for (c = 0; c < SCRUB_DEPTH; c = c + 1)
            sram[c] = clean_code;

        // Latent supervisor SRAM faults to exercise background scrubber
        sram[3] = clean_code ^ 13'b0_0000_0000_0100; // 1-bit SEU -> healed in place
        sram[6] = clean_code ^ 13'b0_0000_0000_1100; // 2-bit MBU -> rollback IRQ

        fd = $fopen("vecx_demo_trace.csv", "w");
        $fwrite(fd, "cycle,dram_temp_c,therm_mode,pwr_cap_pct,safe_mode,pwr_en,fault_irq,slice_isolated,retry_count,node_rollback_irq,seu_corrected_cnt,mbu_rollback_cnt,scrub_healed_cnt,scrub_mbu_cnt,event\n");

        // Reset
        rst_n = 1'b0;
        repeat (3) @(posedge clk);
        rst_n = 1'b1;

        for (c = 0; c < 100; c = c + 1) begin
            // Defaults per cycle
            rd_valid         = 1'b0;
            rd_code          = clean_code;
            overcurrent_flag = 1'b0;
            scrub_tick       = (c % 4 == 0);
            ev_name          = "NOMINAL";

            // Thermal profile
            if (c < 15) begin
                dram_temp_c = 8'd84;
                ev_name     = "NOMINAL_84C";
            end else if (c < 30) begin
                dram_temp_c = 8'd88;
                ev_name     = "THROTTLE_88C";
            end else if (c < 45) begin
                dram_temp_c = 8'd93;
                ev_name     = "SAFE_93C";
            end else if (c < 52) begin
                dram_temp_c = 8'd89;
                ev_name     = "COOL_89C";
            end else begin
                dram_temp_c = 8'd84;
            end

            // Active radiation fault injections
            if (c == 61) begin
                rd_valid = 1'b1;
                rd_code  = clean_code ^ 13'b0_0000_0000_0001; // 1-bit SEU
                ev_name  = "ACTIVE_SEU";
            end else if (c == 66) begin
                rd_valid = 1'b1;
                rd_code  = clean_code ^ 13'b0_0000_0000_0011; // 2-bit MBU
                ev_name  = "ACTIVE_MBU";
            end

            // SEL overcurrent latchup event (5 cycles > DEGLITCH_CYCLES=4)
            if (c >= 71 && c <= 75) begin
                overcurrent_flag = 1'b1;
                ev_name          = "SEL_TRIP";
            end else if (c > 75 && !pwr_en) begin
                ev_name = "SEL_PWR_OFF";
            end else if (c > 75 && pwr_en && c <= 99) begin
                ev_name = "RECOVERED";
            end

            @(posedge clk);
            #1;
            $fwrite(fd, "%0d,%0d,%0d,%0d,%0d,%0d,%0d,%0d,%0d,%0d,%0d,%0d,%0d,%0d,%0s\n",
                c, dram_temp_c, therm_mode, pwr_cap_pct, safe_mode,
                pwr_en, fault_irq, slice_isolated, retry_count,
                node_rollback_irq, seu_corrected_cnt, mbu_rollback_cnt,
                scrub_healed_cnt, scrub_mbu_cnt, ev_name);
        end

        $fclose(fd);
        $display("DEMO TRACE COMPLETE: wrote 100 cycles to vecx_demo_trace.csv");
        $display("Final counters: SEU=%0d  MBU=%0d  SCRUB_HEAL=%0d  SCRUB_MBU=%0d  RETRIES=%0d",
            seu_corrected_cnt, mbu_rollback_cnt, scrub_healed_cnt, scrub_mbu_cnt, retry_count);
        $finish;
    end
endmodule