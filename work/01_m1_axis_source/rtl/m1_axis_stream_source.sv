`timescale 1ns/1ps

module m1_axis_stream_source #(
    parameter integer DATA_W = m1_axis_source_pkg::M1_DEFAULT_DATA_W,
    parameter integer PRBS_W = m1_axis_source_pkg::M1_DEFAULT_PRBS_W
) (
    input  logic                  clk,
    input  logic                  rst,
    input  logic                  start_i,
    input  logic [2:0]            mode_i,
    input  logic [DATA_W-1:0]     fixed_value_i,
    input  logic [DATA_W-1:0]     counter_init_i,
    input  logic [PRBS_W-1:0]     prbs_seed_i,
    output logic [DATA_W-1:0]     m_axis_tdata,
    output logic                  m_axis_tvalid,
    input  logic                  m_axis_tready,
    output logic                  m_axis_tlast,
    output logic                  running_o
);
    import m1_axis_source_pkg::*;

    logic                  running_q;
    logic [2:0]            run_mode_q;
    logic [DATA_W-1:0]     run_fixed_value_q;
    logic [DATA_W-1:0]     run_counter_init_q;
    logic [PRBS_W-1:0]     run_prbs_seed_q;
    logic                  first_word_q;

    logic                  accepted_start_event;
    logic                  axis_fire;
    logic                  pattern_load;
    logic                  pattern_advance;
    logic [2:0]            pattern_mode;
    logic [DATA_W-1:0]     pattern_fixed_value;
    logic [DATA_W-1:0]     pattern_counter_init;
    logic [PRBS_W-1:0]     pattern_prbs_seed;
    logic [DATA_W-1:0]     pattern_data_current;
    logic [DATA_W-1:0]     pattern_data_next;
    logic [DATA_W-1:0]     start_initial_data;

    initial begin
        if (DATA_W < PRBS_W)
            $error("m1_axis_stream_source requires DATA_W >= PRBS_W");
        if (PRBS_W != 31)
            $error("m1_axis_stream_source implements PRBS31 only; PRBS_W must equal 31");
    end

    assign accepted_start_event = !rst && !running_q && start_i;
    assign axis_fire             = !rst && m_axis_tvalid && m_axis_tready;
    assign pattern_load          = accepted_start_event;
    assign pattern_advance       = axis_fire;

    // The accepted-start edge must load the engine from the same pre-edge
    // external configuration that forms the first registered output word.
    assign pattern_mode         = accepted_start_event ? mode_i          : run_mode_q;
    assign pattern_fixed_value  = accepted_start_event ? fixed_value_i   : run_fixed_value_q;
    assign pattern_counter_init = accepted_start_event ? counter_init_i  : run_counter_init_q;
    assign pattern_prbs_seed    = accepted_start_event ? prbs_seed_i     : run_prbs_seed_q;

    always_comb begin
        case (mode_i)
            M1_MODE_COUNTER: start_initial_data = counter_init_i;
            M1_MODE_FIXED:   start_initial_data = fixed_value_i;
            M1_MODE_IMPULSE: start_initial_data = fixed_value_i;
            M1_MODE_PRBS31:  start_initial_data = {{(DATA_W-PRBS_W){1'b0}}, prbs_seed_i};
            default:         start_initial_data = {DATA_W{1'b0}};
        endcase
    end

    m1_pattern_engine #(
        .DATA_W(DATA_W),
        .PRBS_W(PRBS_W)
    ) u_pattern_engine (
        .clk(clk),
        .rst(rst),
        .load_i(pattern_load),
        .advance_i(pattern_advance),
        .packet_first_i(first_word_q || accepted_start_event),
        .mode_i(pattern_mode),
        .fixed_value_i(pattern_fixed_value),
        .counter_init_i(pattern_counter_init),
        .prbs_seed_i(pattern_prbs_seed),
        .data_o(pattern_data_current),
        .next_data_o(pattern_data_next)
    );

    always_ff @(posedge clk or posedge rst) begin
        if (rst) begin
            running_q          <= 1'b0;
            run_mode_q         <= M1_MODE_COUNTER;
            run_fixed_value_q  <= {DATA_W{1'b0}};
            run_counter_init_q <= {DATA_W{1'b0}};
            run_prbs_seed_q    <= {{(PRBS_W-1){1'b0}}, 1'b1};
            first_word_q       <= 1'b0;
            m_axis_tvalid      <= 1'b0;
            m_axis_tdata       <= {DATA_W{1'b0}};
        end else if (accepted_start_event) begin
            running_q          <= 1'b1;
            run_mode_q         <= mode_i;
            run_fixed_value_q  <= fixed_value_i;
            run_counter_init_q <= counter_init_i;
            run_prbs_seed_q    <= prbs_seed_i;
            first_word_q       <= 1'b1;
            m_axis_tvalid      <= 1'b1;
            m_axis_tdata       <= start_initial_data;
        end else if (axis_fire) begin
            first_word_q  <= 1'b0;
            m_axis_tdata  <= pattern_data_next;
            m_axis_tvalid <= 1'b1;
        end
    end

    assign m_axis_tlast = 1'b0;
    assign running_o    = running_q;

    // pattern_data_current is intentionally retained for structural alignment
    // review and hierarchical simulation checks; it is not an external port.
    wire unused_pattern_current = ^pattern_data_current;
endmodule
