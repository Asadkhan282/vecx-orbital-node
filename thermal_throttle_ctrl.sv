// thermal_throttle_ctrl.sv
// Closed-loop DRAM thermal-ceiling guard & hysteresis DVFS throttle FSM
// for VecX orbital compute nodes (prevents JEDEC 85 C / 95 C refresh cliffs).

module thermal_throttle_ctrl #(
    parameter logic [7:0] T_THROTTLE_ON  = 8'd82, // enter 75% cap before 85 C 2x cliff
    parameter logic [7:0] T_THROTTLE_OFF = 8'd78, // 4 C hysteresis back to 100%
    parameter logic [7:0] T_SAFE_ON      = 8'd90, // enter 40% cap before 95 C 4x cliff
    parameter logic [7:0] T_SAFE_OFF     = 8'd85  // 5 C hysteresis back to 75%
) (
    input  logic       clk,
    input  logic       rst_n,
    input  logic [7:0] dram_temp_c,    // sensor reading in deg C (0..255)
    output logic [1:0] therm_mode,     // 00=FULL, 01=THROTTLE, 10=SAFE
    output logic [6:0] pwr_cap_pct,    // 100, 75, or 40 (%)
    output logic       thermal_irq,    // 1 = throttled or safe mode active
    output logic       safe_mode       // 1 = emergency 40% cap active
);

    typedef enum logic [1:0] {
        ST_FULL     = 2'b00,
        ST_THROTTLE = 2'b01,
        ST_SAFE     = 2'b10
    } mode_t;

    mode_t state, next_state;

    always_ff @(posedge clk) begin
        if (!rst_n)
            state <= ST_FULL;
        else
            state <= next_state;
    end

    always_comb begin
        next_state = state;
        case (state)
            ST_FULL: begin
                if (dram_temp_c >= T_SAFE_ON)
                    next_state = ST_SAFE;
                else if (dram_temp_c >= T_THROTTLE_ON)
                    next_state = ST_THROTTLE;
            end

            ST_THROTTLE: begin
                if (dram_temp_c >= T_SAFE_ON)
                    next_state = ST_SAFE;
                else if (dram_temp_c <= T_THROTTLE_OFF)
                    next_state = ST_FULL;
            end

            ST_SAFE: begin
                if (dram_temp_c <= T_SAFE_OFF)
                    next_state = ST_THROTTLE;
            end

            default: next_state = ST_FULL;
        endcase
    end

    always_comb begin
        therm_mode  = state;
        pwr_cap_pct = 7'd100;
        thermal_irq = 1'b0;
        safe_mode   = 1'b0;

        case (state)
            ST_FULL: begin
                pwr_cap_pct = 7'd100;
            end
            ST_THROTTLE: begin
                pwr_cap_pct = 7'd75;
                thermal_irq = 1'b1;
            end
            ST_SAFE: begin
                pwr_cap_pct = 7'd40;
                thermal_irq = 1'b1;
                safe_mode   = 1'b1;
            end
            default: pwr_cap_pct = 7'd100;
        endcase
    end

endmodule