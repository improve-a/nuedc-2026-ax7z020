`timescale 1ns/1ps

module m4_dsp_pipeline #(
    parameter integer DC_WARMUP_SAMPLES = 452704
) (
    input  wire clk,
    input  wire rst_n,
    input  wire algorithm_state_clear,
    input  wire status_clear,
    input  wire [1:0] mode,
    input  wire input_stream_stopped,
    input  wire s_valid,
    output wire s_ready,
    input  wire signed [15:0] s_data,
    input  wire [63:0] s_sample_index,
    input  wire [1:0] s_source_id,
    input  wire [31:0] s_m3_config_version,
    input  wire [31:0] s_m4_config_version,
    output wire m_valid,
    input  wire m_ready,
    output wire signed [17:0] m_data,
    output wire [63:0] m_sample_index,
    output wire [1:0] m_source_id,
    output wire [31:0] m_m3_config_version,
    output wire [31:0] m_m4_config_version,
    output wire m_dc_unsettled,
    output wire m_fir_unsettled,
    output wire m_m4_unsettled,
    output wire m_dc_state_overflow,
    output wire m_output_sat_pos,
    output wire m_output_sat_neg,
    output wire m4_idle,
    output wire debug_valid,
    input  wire debug_ready,
    output wire signed [17:0] debug_data,
    output wire [63:0] debug_sample_index,
    output wire debug_drop_event
);
    wire fmt_valid, fmt_ready;
    wire signed [15:0] fmt_data;
    wire [63:0] fmt_index;
    wire [1:0] fmt_source;
    wire [31:0] fmt_m3, fmt_m4;
    format_adapter format_stage (
        .clk(clk), .rst_n(rst_n), .clear(algorithm_state_clear),
        .s_valid(s_valid), .s_ready(s_ready), .s_data(s_data), .s_sample_index(s_sample_index),
        .s_source_id(s_source_id), .s_m3_config_version(s_m3_config_version),
        .s_m4_config_version(s_m4_config_version), .m_valid(fmt_valid), .m_ready(fmt_ready),
        .m_data(fmt_data), .m_sample_index(fmt_index), .m_source_id(fmt_source),
        .m_m3_config_version(fmt_m3), .m_m4_config_version(fmt_m4)
    );

    wire dc_valid, dc_ready;
    wire signed [16:0] dc_data;
    wire [63:0] dc_index;
    wire [1:0] dc_source;
    wire [31:0] dc_m3, dc_m4;
    wire dc_unsettled, dc_state_overflow, dc_sat_pos_unused, dc_sat_neg_unused;
    dc_blocker #(.DC_WARMUP_SAMPLES(DC_WARMUP_SAMPLES)) dc_stage (
        .clk(clk), .rst_n(rst_n), .algorithm_state_clear(algorithm_state_clear),
        .status_clear(status_clear), .enable(mode[0]), .s_valid(fmt_valid), .s_ready(fmt_ready),
        .s_data(fmt_data), .s_sample_index(fmt_index), .s_source_id(fmt_source),
        .s_m3_config_version(fmt_m3), .s_m4_config_version(fmt_m4),
        .m_valid(dc_valid), .m_ready(dc_ready), .m_data(dc_data), .m_sample_index(dc_index),
        .m_source_id(dc_source), .m_m3_config_version(dc_m3), .m_m4_config_version(dc_m4),
        .m_dc_unsettled(dc_unsettled), .m_state_overflow(dc_state_overflow),
        .m_output_sat_pos(dc_sat_pos_unused), .m_output_sat_neg(dc_sat_neg_unused)
    );

    wire fir_valid, fir_ready, fir_empty;
    wire signed [34:0] fir_data;
    wire [63:0] fir_index;
    wire [1:0] fir_source;
    wire [31:0] fir_m3, fir_m4;
    wire fir_dc_unsettled, fir_unsettled, fir_dc_overflow;
    fir_wrapper fir_stage (
        .clk(clk), .rst_n(rst_n), .algorithm_state_clear(algorithm_state_clear), .enable(mode[1]),
        .s_valid(dc_valid), .s_ready(dc_ready), .s_data(dc_data), .s_sample_index(dc_index),
        .s_source_id(dc_source), .s_m3_config_version(dc_m3), .s_m4_config_version(dc_m4),
        .s_dc_unsettled(dc_unsettled), .s_dc_state_overflow(dc_state_overflow),
        .m_valid(fir_valid), .m_ready(fir_ready), .m_data(fir_data), .m_sample_index(fir_index),
        .m_source_id(fir_source), .m_m3_config_version(fir_m3), .m_m4_config_version(fir_m4),
        .m_dc_unsettled(fir_dc_unsettled), .m_fir_unsettled(fir_unsettled),
        .m_dc_state_overflow(fir_dc_overflow), .inflight_empty(fir_empty)
    );

    post_scale_quantizer output_stage (
        .clk(clk), .rst_n(rst_n), .clear(algorithm_state_clear), .s_valid(fir_valid),
        .s_ready(fir_ready), .s_data(fir_data), .s_sample_index(fir_index),
        .s_source_id(fir_source), .s_m3_config_version(fir_m3), .s_m4_config_version(fir_m4),
        .s_dc_unsettled(fir_dc_unsettled), .s_fir_unsettled(fir_unsettled),
        .s_dc_state_overflow(fir_dc_overflow), .m_valid(m_valid), .m_ready(m_ready),
        .m_data(m_data), .m_sample_index(m_sample_index), .m_source_id(m_source_id),
        .m_m3_config_version(m_m3_config_version), .m_m4_config_version(m_m4_config_version),
        .m_dc_unsettled(m_dc_unsettled), .m_fir_unsettled(m_fir_unsettled),
        .m_m4_unsettled(m_m4_unsettled), .m_dc_state_overflow(m_dc_state_overflow),
        .m_output_sat_pos(m_output_sat_pos), .m_output_sat_neg(m_output_sat_neg)
    );

    wire main_fire = m_valid && m_ready;
    debug_tap_replica debug_tap (
        .clk(clk), .rst_n(rst_n), .clear(algorithm_state_clear),
        .main_fire(main_fire), .main_data(m_data), .main_sample_index(m_sample_index),
        .debug_valid(debug_valid), .debug_ready(debug_ready), .debug_data(debug_data),
        .debug_sample_index(debug_sample_index), .debug_drop_event(debug_drop_event)
    );

    assign m4_idle = input_stream_stopped && !fmt_valid && !dc_valid && fir_empty && !fir_valid && !m_valid;
endmodule
