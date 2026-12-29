// sel_watchdog.sv
// Synthesizable Single-Event Latch-Up (SEL) watchdog controller
// for a commodity GPU/HBM compute slice in VecX orbital nodes.

module sel_watchdog #(
    parameter int DEGLITCH_CYCLES = 4,     // consecutive OC cycles to confirm SEL
    parameter int OFF_CYCLES      = 16,    // power-off discharge window
    parameter int BLANK_CYCLES    = 12,    // startup inrush blanking window
    parameter int MAX_RETRIES     = 3      // trips before permanent slice isolation
) (
    input  logic       clk,
    input  logic       rst_n,              // active-low synchronous reset
    input  logic       overcurrent_flag,   // from analog current-sense comparator
    input  logic       clear_fault,        // host command to recover an isolated slice
    output logic       pwr_en,             // 1 = slice power switch ON
    output logic       fault_irq,          // 1 = active fault / retry notification
    output logic       slice_isolated,     // 1 = slice locked out after MAX_RETRIES
    output logic [1:0] retry_count         // total SEL trips since last clear
);

    typedef enum logic [1:0] {
        ST_NORMAL    = 2'b00,
        ST_CUT_POWER = 2'b01,
        ST_BOOT_WAIT = 2'b10,
        ST_ISOLATED  = 2'b11
    } state_t;

    localparam int MAX_TIMER = (OFF_CYCLES > BLANK_CYCLES) ? OFF_CYCLES : BLANK_CYCLES;
    localparam int TIMER_W   = (MAX_TIMER > 1) ? $clog2(MAX_TIMER) : 1;
    localparam int OC_W      = $clog2(DEGLITCH_CYCLES + 1);

    localparam logic [TIMER_W-1:0] OFF_LAST   = TIMER_W'(OFF_CYCLES - 1);
    localparam logic [TIMER_W-1:0] BLANK_LAST = TIMER_W'(BLANK_CYCLES - 1);
    localparam logic [OC_W-1:0]    OC_LIMIT   = OC_W'(DEGLITCH_CYCLES);
    localparam logic [OC_W-1:0]    OC_LAST    = OC_W'(DEGLITCH_CYCLES - 1);

    state_t state, next_state;

    logic [OC_W-1:0]    oc_cnt;
    logic [TIMER_W-1:0] timer_cnt;

    // --- State Register & Counters ---
    always_ff @(posedge clk) begin
        if (!rst_n) begin
            state       <= ST_NORMAL;
            oc_cnt      <= '0;
            timer_cnt   <= '0;
            retry_count <= '0;
        end else begin
            state <= next_state;

            case (state)
                ST_NORMAL: begin
                    timer_cnt <= '0;
                    if (overcurrent_flag) begin
                        if (oc_cnt < OC_LIMIT)
                            oc_cnt <= oc_cnt + 1'b1;
                    end else begin
                        oc_cnt <= '0;
                    end
                    if (next_state == ST_CUT_POWER) begin
                        oc_cnt      <= '0;
                        retry_count <= retry_count + 1'b1;
                    end
                end

                ST_CUT_POWER: begin
                    oc_cnt <= '0;
                    if (timer_cnt == OFF_LAST)
                        timer_cnt <= '0;
                    else
                        timer_cnt <= timer_cnt + 1'b1;
                end

                ST_BOOT_WAIT: begin
                    oc_cnt <= '0;
                    if (timer_cnt == BLANK_LAST)
                        timer_cnt <= '0;
                    else
                        timer_cnt <= timer_cnt + 1'b1;
                end

                ST_ISOLATED: begin
                    oc_cnt    <= '0;
                    timer_cnt <= '0;
                    if (clear_fault)
                        retry_count <= '0;
                end

                default: begin
                    state       <= ST_NORMAL;
                    oc_cnt      <= '0;
                    timer_cnt   <= '0;
                    retry_count <= '0;
                end
            endcase
        end
    end

    // --- Next-State Logic ---
    always_comb begin
        next_state = state;
        case (state)
            ST_NORMAL: begin
                if (overcurrent_flag && (oc_cnt >= OC_LAST)) begin
                    if (retry_count >= MAX_RETRIES[1:0] - 2'd1)
                        next_state = ST_ISOLATED;
                    else
                        next_state = ST_CUT_POWER;
                end
            end

            ST_CUT_POWER: begin
                if (timer_cnt == OFF_LAST)
                    next_state = ST_BOOT_WAIT;
            end

            ST_BOOT_WAIT: begin
                if (timer_cnt == BLANK_LAST)
                    next_state = ST_NORMAL;
            end

            ST_ISOLATED: begin
                if (clear_fault)
                    next_state = ST_NORMAL;
            end

            default: next_state = ST_NORMAL;
        endcase
    end

    // --- Registered-Safe Moore Outputs ---
    always_comb begin
        pwr_en         = 1'b1;
        fault_irq      = 1'b0;
        slice_isolated = 1'b0;

        case (state)
            ST_NORMAL:    pwr_en = 1'b1;
            ST_CUT_POWER: begin
                pwr_en    = 1'b0;
                fault_irq = 1'b1;
            end
            ST_BOOT_WAIT: pwr_en = 1'b1;
            ST_ISOLATED: begin
                pwr_en         = 1'b0;
                fault_irq      = 1'b1;
                slice_isolated = 1'b1;
            end
            default: pwr_en = 1'b1;
        endcase
    end

endmodule
