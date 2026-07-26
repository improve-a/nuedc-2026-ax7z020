`timescale 1ns/1ps

module m1_axis_stream_checker #(
    parameter integer DATA_W = 32,
    parameter integer PRBS_W = 31
) (
    input logic                  clk,
    input logic                  rst,
    input logic                  start_i,
    input logic [2:0]            mode_i,
    input logic [DATA_W-1:0]     fixed_value_i,
    input logic [DATA_W-1:0]     counter_init_i,
    input logic [PRBS_W-1:0]     prbs_seed_i,
    input logic [DATA_W-1:0]     m_axis_tdata,
    input logic                  m_axis_tvalid,
    input logic                  m_axis_tready,
    input logic                  m_axis_tlast,
    input logic                  running_i,
    input logic                  accepted_start_event_i,
    input logic                  axis_fire_i,
    input logic                  pattern_load_i,
    input logic                  pattern_advance_i,
    input logic [DATA_W-1:0]     counter_state_i,
    input logic [30:0]           prbs_state_i
);
    localparam logic [2:0] MODE_COUNTER = 3'd0;
    localparam logic [2:0] MODE_FIXED   = 3'd1;
    localparam logic [2:0] MODE_IMPULSE = 3'd2;
    localparam logic [2:0] MODE_PRBS31  = 3'd3;

    logic                  previous_stall;
    logic [DATA_W-1:0]     previous_data;
    logic                  previous_valid;
    logic                  previous_last;
    logic                  awaiting_first_transfer;
    logic [DATA_W-1:0]     counter_before;
    logic [30:0]           prbs_before;
    logic                  load_before;
    logic                  advance_before;
    logic                  reset_before;
    logic                  accepted_before;
    logic [DATA_W-1:0]     expected_start_data_before;

    function automatic logic [DATA_W-1:0] initial_word(
        input logic [2:0] mode,
        input logic [DATA_W-1:0] fixed_value,
        input logic [DATA_W-1:0] counter_init,
        input logic [PRBS_W-1:0] prbs_seed
    );
        begin
            case (mode)
                MODE_COUNTER: initial_word = counter_init;
                MODE_FIXED:   initial_word = fixed_value;
                MODE_IMPULSE: initial_word = fixed_value;
                MODE_PRBS31:  initial_word = {{(DATA_W-PRBS_W){1'b0}}, prbs_seed};
                default:      initial_word = {DATA_W{1'b0}};
            endcase
        end
    endfunction

    initial begin
        previous_stall            = 1'b0;
        previous_data             = {DATA_W{1'b0}};
        previous_valid            = 1'b0;
        previous_last             = 1'b0;
        awaiting_first_transfer   = 1'b0;
    end

    always @(posedge rst) begin
        #1;
        if (m_axis_tvalid !== 1'b0 || m_axis_tdata !== {DATA_W{1'b0}} ||
            m_axis_tlast !== 1'b0 || running_i !== 1'b0)
            $fatal(1, "M1-B asynchronous reset did not immediately clear outputs/run state");
    end

    always @(posedge clk) begin
        counter_before            = counter_state_i;
        prbs_before               = prbs_state_i;
        load_before               = pattern_load_i;
        advance_before            = pattern_advance_i;
        reset_before              = rst;
        accepted_before           = accepted_start_event_i;
        expected_start_data_before = initial_word(mode_i, fixed_value_i, counter_init_i, prbs_seed_i);

        if (rst) begin
            if (axis_fire_i !== 1'b0 || pattern_advance_i !== 1'b0)
                $fatal(1, "M1-B reset edge accepted a transfer/advance");
            previous_stall          = 1'b0;
            awaiting_first_transfer = 1'b0;
        end else begin
            if (m_axis_tlast !== 1'b0)
                $fatal(1, "M1-B TLAST was not zero");
            if (pattern_advance_i !== axis_fire_i)
                $fatal(1, "M1-B pattern advance differs from axis_fire");
            if (previous_stall) begin
                if (m_axis_tvalid !== previous_valid || m_axis_tvalid !== 1'b1 ||
                    m_axis_tdata !== previous_data || m_axis_tlast !== previous_last)
                    $fatal(1, "M1-B output changed across stalled rising edge");
            end
            if (accepted_start_event_i) begin
                if (!pattern_load_i || pattern_advance_i || axis_fire_i)
                    $fatal(1, "M1-B accepted start did not have load=1 advance=0 fire=0");
                awaiting_first_transfer = 1'b1;
            end
            if (running_i && start_i && pattern_load_i)
                $fatal(1, "M1-B running start caused pattern reload");
            if (awaiting_first_transfer && axis_fire_i) begin
                if (pattern_load_i || !pattern_advance_i)
                    $fatal(1, "M1-B first transfer did not have load=0 advance=1");
                awaiting_first_transfer = 1'b0;
            end
            previous_stall = m_axis_tvalid && !m_axis_tready;
            previous_data  = m_axis_tdata;
            previous_valid = m_axis_tvalid;
            previous_last  = m_axis_tlast;
        end

        #1;
        if (reset_before) begin
            if (m_axis_tvalid !== 1'b0 || m_axis_tdata !== {DATA_W{1'b0}} ||
                m_axis_tlast !== 1'b0 || running_i !== 1'b0)
                $fatal(1, "M1-B synchronous reset observation mismatch");
        end else begin
            if (!load_before && !advance_before &&
                (counter_state_i !== counter_before || prbs_state_i !== prbs_before))
                $fatal(1, "M1-B pattern state changed without reset, load or advance");
            if (accepted_before) begin
                if (!running_i || !m_axis_tvalid || m_axis_tlast !== 1'b0)
                    $fatal(1, "M1-B accepted start did not present valid first word after edge");
                if (m_axis_tdata !== expected_start_data_before)
                    $fatal(1, "M1-B accepted-start first word used stale configuration");
            end
            if (!running_i && m_axis_tvalid)
                $fatal(1, "M1-B valid asserted while not running");
        end
    end
endmodule
