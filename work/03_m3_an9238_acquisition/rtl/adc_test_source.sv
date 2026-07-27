`timescale 1ns/1ps

module adc_test_source (
    input  logic        clk,
    input  logic        rst,
    input  logic        start_i,
    input  logic        advance_i,
    input  logic [1:0]  mode_i,
    input  logic [11:0] external_data_i,
    input  logic [11:0] fixed_code_i,
    input  logic [30:0] prbs_seed_i,
    output logic [11:0] sample_o
);
    logic [11:0] counter_q;
    logic [30:0] prbs_q;
    logic feedback;

    assign feedback = prbs_q[30] ^ prbs_q[27];

    always_ff @(posedge clk) begin
        if (rst) begin
            counter_q <= 12'h000;
            prbs_q <= 31'h0000001;
        end else if (start_i) begin
            counter_q <= 12'h000;
            prbs_q <= (prbs_seed_i == 0) ? 31'h0000001 : prbs_seed_i;
        end else if (advance_i) begin
            counter_q <= counter_q + 1'b1;
            prbs_q <= {prbs_q[29:0],feedback};
        end
    end

    always_comb begin
        case (mode_i)
            m3_pkg::SOURCE_COUNTER12: sample_o = counter_q;
            m3_pkg::SOURCE_FIXED12:   sample_o = fixed_code_i;
            m3_pkg::SOURCE_PRBS31:    sample_o = prbs_q[11:0];
            default:                  sample_o = external_data_i;
        endcase
    end
endmodule
