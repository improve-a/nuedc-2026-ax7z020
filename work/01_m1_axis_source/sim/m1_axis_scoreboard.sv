`timescale 1ns/1ps

module m1_axis_scoreboard #(
    parameter integer DATA_W = 32,
    parameter integer PRBS_W = 31
) (
    input  logic                  clk,
    input  logic                  rst,
    input  logic                  start_i,
    input  logic [2:0]            mode_i,
    input  logic [DATA_W-1:0]     fixed_value_i,
    input  logic [DATA_W-1:0]     counter_init_i,
    input  logic [PRBS_W-1:0]     prbs_seed_i,
    input  logic [DATA_W-1:0]     m_axis_tdata,
    input  logic                  m_axis_tvalid,
    input  logic                  m_axis_tready,
    input  logic                  m_axis_tlast,
    output logic [31:0]           run_fire_count_o,
    output logic [31:0]           run_stall_count_o,
    output logic [31:0]           run_start_count_o
);
    localparam logic [2:0] MODE_COUNTER = 3'd0;
    localparam logic [2:0] MODE_FIXED   = 3'd1;
    localparam logic [2:0] MODE_IMPULSE = 3'd2;
    localparam logic [2:0] MODE_PRBS31  = 3'd3;

    logic              reference_active;
    logic [2:0]        reference_mode;
    logic [DATA_W-1:0] reference_fixed;
    logic [DATA_W-1:0] expected_data;
    logic              expected_first;

    // Independent reference expression: do not call the DUT package helper.
    function automatic logic [30:0] reference_prbs31_next(input logic [30:0] state);
        reference_prbs31_next = {state[29:0], state[30] ^ state[27]};
    endfunction

    always @(posedge clk) begin
        if (rst) begin
            reference_active  <= 1'b0;
            reference_mode    <= MODE_COUNTER;
            reference_fixed   <= {DATA_W{1'b0}};
            expected_data     <= {DATA_W{1'b0}};
            expected_first    <= 1'b0;
            run_fire_count_o  <= 32'd0;
            run_stall_count_o <= 32'd0;
            run_start_count_o <= 32'd0;
        end else begin
            if (!m_axis_tvalid && start_i) begin
                reference_active  <= 1'b1;
                reference_mode    <= mode_i;
                reference_fixed   <= fixed_value_i;
                expected_first    <= 1'b1;
                run_start_count_o <= run_start_count_o + 1'b1;
                case (mode_i)
                    MODE_COUNTER: expected_data <= counter_init_i;
                    MODE_FIXED:   expected_data <= fixed_value_i;
                    MODE_IMPULSE: expected_data <= fixed_value_i;
                    MODE_PRBS31:  expected_data <= {{(DATA_W-PRBS_W){1'b0}}, prbs_seed_i};
                    default:      $fatal(1, "M1-B scoreboard received illegal mode at accepted start: %0d", mode_i);
                endcase
            end

            if (m_axis_tvalid && !m_axis_tready)
                run_stall_count_o <= run_stall_count_o + 1'b1;

            if (m_axis_tvalid && m_axis_tready) begin
                if (!reference_active)
                    $fatal(1, "M1-B transfer observed without accepted start");
                if (m_axis_tlast !== 1'b0)
                    $fatal(1, "M1-B TLAST must remain zero");
                if (m_axis_tdata !== expected_data)
                    $fatal(1, "M1-B scoreboard mismatch mode=%0d fire=%0d expected=%08h actual=%08h",
                           reference_mode, run_fire_count_o, expected_data, m_axis_tdata);

                run_fire_count_o <= run_fire_count_o + 1'b1;
                expected_first   <= 1'b0;
                case (reference_mode)
                    MODE_COUNTER: expected_data <= expected_data + {{(DATA_W-1){1'b0}}, 1'b1};
                    MODE_FIXED:   expected_data <= reference_fixed;
                    MODE_IMPULSE: expected_data <= {DATA_W{1'b0}};
                    MODE_PRBS31:  expected_data <= {{(DATA_W-PRBS_W){1'b0}},
                                                     reference_prbs31_next(expected_data[30:0])};
                    default:      $fatal(1, "M1-B scoreboard reference mode became illegal");
                endcase
            end
        end
    end

    wire unused_expected_first = expected_first;
endmodule
