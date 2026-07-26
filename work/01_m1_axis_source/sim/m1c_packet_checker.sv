`timescale 1ns/1ps

module m1c_packet_checker #(
    parameter integer DATA_W = 32,
    parameter integer MAX_PACKET_WORDS = 4096,
    parameter integer PACKET_SEQ_W = 32
) (
    input logic clk,
    input logic rst,
    input logic [DATA_W-1:0] m_axis_tdata,
    input logic m_axis_tvalid,
    input logic m_axis_tready,
    input logic m_axis_tlast,
    input logic running_i,
    input logic [PACKET_SEQ_W-1:0] packet_seq_i,
    input logic accepted_start_i,
    input logic axis_fire_i,
    input logic tail_fire_i,
    input logic pattern_load_i,
    input logic pattern_advance_i,
    input logic [$clog2(MAX_PACKET_WORDS)-1:0] word_index_i,
    input logic [DATA_W-1:0] counter_state_i,
    input logic [30:0] prbs_state_i
);
    logic previous_stall;
    logic [DATA_W-1:0] previous_data;
    logic previous_valid;
    logic previous_last;
    logic [PACKET_SEQ_W-1:0] seq_before;
    logic [$clog2(MAX_PACKET_WORDS)-1:0] index_before;
    logic [DATA_W-1:0] counter_before;
    logic [30:0] prbs_before;
    logic load_before;
    logic advance_before;
    logic tail_before;
    logic reset_before;

    initial previous_stall = 1'b0;

    always @(posedge rst) begin
        #1;
        if (m_axis_tvalid !== 1'b0 || m_axis_tdata !== {DATA_W{1'b0}} ||
            m_axis_tlast !== 1'b0 || running_i !== 1'b0)
            $fatal(1,"M1-C asynchronous reset failed");
    end

    always @(posedge clk) begin
        seq_before = packet_seq_i;
        index_before = word_index_i;
        counter_before = counter_state_i;
        prbs_before = prbs_state_i;
        load_before = pattern_load_i;
        advance_before = pattern_advance_i;
        tail_before = tail_fire_i;
        reset_before = rst;

        if (!rst) begin
            if (axis_fire_i !== (m_axis_tvalid && m_axis_tready))
                $fatal(1,"M1-C axis_fire relation failed");
            if (tail_fire_i !== (axis_fire_i && m_axis_tlast))
                $fatal(1,"M1-C tail_fire relation failed");
            if (pattern_advance_i !== axis_fire_i)
                $fatal(1,"M1-C advance differs from axis_fire");
            if (accepted_start_i && (!pattern_load_i || pattern_advance_i))
                $fatal(1,"M1-C accepted start load/advance mismatch");
            if (previous_stall &&
                (m_axis_tvalid !== previous_valid || m_axis_tvalid !== 1'b1 ||
                 m_axis_tdata !== previous_data || m_axis_tlast !== previous_last))
                $fatal(1,"M1-C output changed while stalled");
        end

        previous_stall = !rst && m_axis_tvalid && !m_axis_tready;
        previous_data = m_axis_tdata;
        previous_valid = m_axis_tvalid;
        previous_last = m_axis_tlast;

        #1;
        if (!reset_before) begin
            if (!load_before && !advance_before &&
                (counter_state_i !== counter_before || prbs_state_i !== prbs_before))
                $fatal(1,"M1-C pattern state changed without load/advance");
            if (!tail_before && packet_seq_i !== seq_before)
                $fatal(1,"M1-C packet_seq changed without tail_fire");
            if (previous_stall && word_index_i !== index_before)
                $fatal(1,"M1-C word index changed while stalled");
        end
    end
endmodule
