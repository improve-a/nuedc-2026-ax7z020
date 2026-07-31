`timescale 1ns/1ps

module m5_ddc_chain #(
    parameter integer INPUT_WIDTH = 18,
    parameter integer MIX_WIDTH = 20,
    parameter integer OUTPUT_WIDTH = 22
) (
    input  wire clk,
    input  wire rst_n,
    input  wire clear_i,
    input  wire [31:0] phase_inc_i,
    input  wire profile_decim4_i,
    input  wire s_valid,
    output wire s_ready,
    input  wire signed [INPUT_WIDTH-1:0] s_data,
    input  wire s_last,
    output wire m_valid,
    input  wire m_ready,
    output wire signed [OUTPUT_WIDTH-1:0] m_i,
    output wire signed [OUTPUT_WIDTH-1:0] m_q,
    output wire m_last,
    output wire warm_up_invalid_o,
    output wire overflow_o
);
    wire nco_valid;
    wire nco_ready;
    wire signed [15:0] nco_cos;
    wire signed [15:0] nco_sin;
    logic signed [INPUT_WIDTH-1:0] sample_q;
    logic sample_last_q;
    logic sample_valid_q;
    wire mixer_valid;
    wire mixer_ready;
    wire signed [MIX_WIDTH-1:0] mixer_i;
    wire signed [MIX_WIDTH-1:0] mixer_q;
    wire mixer_last;
    wire mixer_overflow;
    wire decimator_overflow;

    m5m7_nco u_nco (
        .clk(clk), .rst_n(rst_n), .clear_i(clear_i), .phase_load_i(1'b0), .phase_offset_i(32'd0),
        .phase_inc_i(phase_inc_i), .sample_valid_i(s_valid), .sample_ready_o(s_ready),
        .nco_valid_o(nco_valid), .nco_ready_i(nco_ready), .cos_o(nco_cos), .sin_o(nco_sin), .phase_o());

    assign nco_ready = mixer_ready;
    always_ff @(posedge clk) begin
        if (!rst_n || clear_i) begin
            sample_q <= '0;
            sample_last_q <= 1'b0;
            sample_valid_q <= 1'b0;
        end else if (s_ready) begin
            sample_valid_q <= s_valid;
            if (s_valid) begin
                sample_q <= s_data;
                sample_last_q <= s_last;
            end
        end
    end

    wire decimator_ready;
    m5_iq_mixer #(.INPUT_WIDTH(INPUT_WIDTH), .OUTPUT_WIDTH(MIX_WIDTH)) u_mixer (
        .clk(clk), .rst_n(rst_n), .clear_i(clear_i), .s_valid(nco_valid && sample_valid_q),
        .s_ready(mixer_ready), .s_data(sample_q), .s_cos(nco_cos), .s_sin(nco_sin), .s_last(sample_last_q),
        .m_valid(mixer_valid), .m_ready(decimator_ready), .m_i(mixer_i), .m_q(mixer_q), .m_last(mixer_last), .overflow_o(mixer_overflow));

    m5_decimator_wrapper #(.INPUT_WIDTH(MIX_WIDTH), .OUTPUT_WIDTH(OUTPUT_WIDTH)) u_decimator (
        .clk(clk), .rst_n(rst_n), .clear_i(clear_i), .profile_decim4_i(profile_decim4_i),
        .s_valid(mixer_valid), .s_ready(decimator_ready), .s_i(mixer_i), .s_q(mixer_q), .s_last(mixer_last),
        .m_valid(m_valid), .m_ready(m_ready), .m_i(m_i), .m_q(m_q), .m_last(m_last),
        .warm_up_invalid_o(warm_up_invalid_o), .overflow_o(decimator_overflow));
    assign overflow_o = mixer_overflow || decimator_overflow;
endmodule
