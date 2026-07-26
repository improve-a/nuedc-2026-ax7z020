`timescale 1ns/1ps

module m1_top #(
    parameter integer DATA_W = m1_axis_source_pkg::M1_DEFAULT_DATA_W,
    parameter integer MAX_PACKET_WORDS = m1_axis_source_pkg::M1_DEFAULT_MAX_PACKET_WORDS,
    parameter integer PRBS_W = m1_axis_source_pkg::M1_DEFAULT_PRBS_W,
    parameter integer PACKET_SEQ_W = m1_axis_source_pkg::M1_DEFAULT_PACKET_SEQ_W,
    parameter integer ERROR_COUNT_W = m1_axis_source_pkg::M1_DEFAULT_ERROR_COUNT_W,
    parameter integer CONFIG_VERSION_W = m1_axis_source_pkg::M1_DEFAULT_CONFIG_VERSION_W
) (
    input logic clk,
    input logic rst,
    input logic cfg_commit_i,
    input logic start_i,
    input logic stop_i,
    input logic error_clear_i,
    input logic [2:0] shadow_mode_i,
    input logic [DATA_W-1:0] shadow_fixed_value_i,
    input logic [DATA_W-1:0] shadow_counter_init_i,
    input logic [PRBS_W-1:0] shadow_prbs_seed_i,
    input logic [$clog2(MAX_PACKET_WORDS+1)-1:0] shadow_packet_words_i,
    input logic shadow_continuous_i,
    input logic [CONFIG_VERSION_W-1:0] shadow_config_version_i,
    output logic [DATA_W-1:0] m_axis_tdata,
    output logic m_axis_tvalid,
    input logic m_axis_tready,
    output logic m_axis_tlast,
    output logic commit_accept_o,
    output logic config_apply_o,
    output logic commit_conflict_o,
    output logic pending_valid_o,
    output logic active_config_valid_o,
    output logic [CONFIG_VERSION_W-1:0] active_config_version_o,
    output logic busy_o,
    output logic idle_o,
    output logic stop_pending_o,
    output logic [PACKET_SEQ_W-1:0] packet_seq_o,
    output logic [63:0] total_transfer_count_o,
    output logic [$clog2(MAX_PACKET_WORDS+1)-1:0] last_completed_words_o,
    output logic [m1_axis_source_pkg::M1_ERROR_BITS-1:0] sticky_error_o,
    output logic [ERROR_COUNT_W-1:0] error_count_o,
    output logic [7:0] last_error_code_o
);
    logic [m1_axis_source_pkg::M1_ERROR_BITS-1:0] error_events;

    m1_packet_source #(
        .DATA_W(DATA_W),.MAX_PACKET_WORDS(MAX_PACKET_WORDS),.PRBS_W(PRBS_W),
        .PACKET_SEQ_W(PACKET_SEQ_W),.CONFIG_VERSION_W(CONFIG_VERSION_W)
    ) u_source (
        .clk(clk),.rst(rst),.cfg_commit_i(cfg_commit_i),.start_i(start_i),.stop_i(stop_i),
        .mode_i(shadow_mode_i),.fixed_value_i(shadow_fixed_value_i),
        .counter_init_i(shadow_counter_init_i),.prbs_seed_i(shadow_prbs_seed_i),
        .packet_words_i(shadow_packet_words_i),.continuous_i(shadow_continuous_i),
        .config_version_i(shadow_config_version_i),.m_axis_tdata(m_axis_tdata),
        .m_axis_tvalid(m_axis_tvalid),.m_axis_tready(m_axis_tready),.m_axis_tlast(m_axis_tlast),
        .commit_accept_o(commit_accept_o),.config_apply_o(config_apply_o),
        .commit_conflict_o(commit_conflict_o),.pending_valid_o(pending_valid_o),
        .active_config_valid_o(active_config_valid_o),.active_config_version_o(active_config_version_o),
        .busy_o(busy_o),.idle_o(idle_o),.stop_pending_o(stop_pending_o),.packet_seq_o(packet_seq_o),
        .total_transfer_count_o(total_transfer_count_o),.last_completed_words_o(last_completed_words_o),
        .error_events_o(error_events)
    );

    m1_status_error #(.ERROR_COUNT_W(ERROR_COUNT_W)) u_status (
        .clk(clk),.rst(rst),.error_clear_i(error_clear_i),.error_events_i(error_events),
        .sticky_error_o(sticky_error_o),.error_count_o(error_count_o),
        .last_error_code_o(last_error_code_o)
    );
endmodule
