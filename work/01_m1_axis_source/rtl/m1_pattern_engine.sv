`timescale 1ns/1ps

module m1_pattern_engine #(
    parameter integer DATA_W = m1_axis_source_pkg::M1_DEFAULT_DATA_W,
    parameter integer PRBS_W = m1_axis_source_pkg::M1_DEFAULT_PRBS_W
) (
    input  logic                  clk,
    input  logic                  rst,
    input  logic                  load_i,
    input  logic                  advance_i,
    input  logic                  packet_first_i,
    input  logic [2:0]            mode_i,
    input  logic [DATA_W-1:0]     fixed_value_i,
    input  logic [DATA_W-1:0]     counter_init_i,
    input  logic [PRBS_W-1:0]     prbs_seed_i,
    output logic [DATA_W-1:0]     data_o,
    output logic [DATA_W-1:0]     next_data_o
);
    import m1_axis_source_pkg::*;

    logic [DATA_W-1:0] counter_state;
    logic [30:0]       prbs_state;

    initial begin
        if (DATA_W < 31)
            $error("m1_pattern_engine requires DATA_W >= 31");
        if (PRBS_W != 31)
            $error("m1_pattern_engine implements PRBS31 only; PRBS_W must equal 31");
    end

    always_ff @(posedge clk or posedge rst) begin
        if (rst) begin
            counter_state <= '0;
            prbs_state    <= '0;
        end else if (load_i) begin
            // At a boundary the visible old word has already fired. Load wins
            // over advance so the next visible word uses the new active state.
            counter_state <= counter_init_i;
            prbs_state    <= prbs_seed_i[30:0];
        end else if (advance_i) begin
            if (mode_i == M1_MODE_COUNTER)
                counter_state <= counter_state + {{(DATA_W-1){1'b0}}, 1'b1};
            if (mode_i == M1_MODE_PRBS31)
                prbs_state <= prbs31_next(prbs_state);
        end
    end

    always_comb begin
        case (mode_i)
            M1_MODE_COUNTER: begin
                data_o      = counter_state;
                next_data_o = counter_state + {{(DATA_W-1){1'b0}}, 1'b1};
            end
            M1_MODE_FIXED: begin
                data_o      = fixed_value_i;
                next_data_o = fixed_value_i;
            end
            M1_MODE_IMPULSE: begin
                data_o      = packet_first_i ? fixed_value_i : {DATA_W{1'b0}};
                next_data_o = {DATA_W{1'b0}};
            end
            M1_MODE_PRBS31: begin
                data_o      = {{(DATA_W-PRBS_W){1'b0}}, prbs_state};
                next_data_o = {{(DATA_W-PRBS_W){1'b0}}, prbs31_next(prbs_state)};
            end
            default: begin
                data_o      = {DATA_W{1'b0}};
                next_data_o = {DATA_W{1'b0}};
            end
        endcase
    end
endmodule
