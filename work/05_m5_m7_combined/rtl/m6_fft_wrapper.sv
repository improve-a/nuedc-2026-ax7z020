`timescale 1ns/1ps

module m6_fft_wrapper #(
    parameter integer FFT_N = 1024,
    parameter integer DATA_WIDTH = 24
) (
    input  wire clk,
    input  wire rst_n,
    input  wire clear_i,
    input  wire s_valid,
    output wire s_ready,
    input  wire signed [DATA_WIDTH-1:0] s_i,
    input  wire signed [DATA_WIDTH-1:0] s_q,
    input  wire s_last,
    output wire m_valid,
    input  wire m_ready,
    output wire signed [DATA_WIDTH-1:0] m_real,
    output wire signed [DATA_WIDTH-1:0] m_imag,
    output wire m_last,
    output logic [$clog2(FFT_N)-1:0] bin_index_o,
    output wire [7:0] block_exponent_o,
    output wire overflow_o,
    output wire protocol_error_o
);
    logic config_valid_q;
    logic configured_q;
    wire config_ready;
    wire [47:0] fft_output_data;
    wire [7:0] fft_output_user;
    wire fft_input_ready;
    wire event_frame_started;
    wire event_tlast_unexpected;
    wire event_tlast_missing;
    wire event_status_channel_halt;
    wire event_data_in_channel_halt;
    wire event_data_out_channel_halt;

    assign s_ready = configured_q && fft_input_ready;
    assign m_real = fft_output_data[23:0];
    assign m_imag = fft_output_data[47:24];
    assign block_exponent_o = fft_output_user;
    assign overflow_o = 1'b0; // BFP profile reports block exponent, not OVF.
    assign protocol_error_o = event_tlast_unexpected || event_tlast_missing ||
        event_status_channel_halt || event_data_in_channel_halt || event_data_out_channel_halt;

    always_ff @(posedge clk) begin
        if (!rst_n || clear_i) begin
            config_valid_q <= 1'b1;
            configured_q <= 1'b0;
            bin_index_o <= '0;
        end else begin
            if (config_valid_q && config_ready) begin
                config_valid_q <= 1'b0;
                configured_q <= 1'b1;
            end
            if (m_valid && m_ready)
                bin_index_o <= m_last ? '0 : bin_index_o + 1'b1;
        end
    end

    xfft_m5m7 u_fft (
        .aclk(clk), .aresetn(rst_n && !clear_i),
        .s_axis_config_tdata(8'h01), .s_axis_config_tvalid(config_valid_q), .s_axis_config_tready(config_ready),
        .s_axis_data_tdata({s_q, s_i}), .s_axis_data_tvalid(s_valid && configured_q),
        .s_axis_data_tready(fft_input_ready), .s_axis_data_tlast(s_last),
        .m_axis_data_tdata(fft_output_data), .m_axis_data_tuser(fft_output_user),
        .m_axis_data_tvalid(m_valid), .m_axis_data_tready(m_ready), .m_axis_data_tlast(m_last),
        .event_frame_started(event_frame_started), .event_tlast_unexpected(event_tlast_unexpected),
        .event_tlast_missing(event_tlast_missing), .event_status_channel_halt(event_status_channel_halt),
        .event_data_in_channel_halt(event_data_in_channel_halt), .event_data_out_channel_halt(event_data_out_channel_halt)
    );
    wire unused_event = event_frame_started;
endmodule

