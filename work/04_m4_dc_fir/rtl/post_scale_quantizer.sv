`timescale 1ns/1ps

module post_scale_quantizer (
    input  wire clk,
    input  wire rst_n,
    input  wire clear,
    input  wire s_valid,
    output wire s_ready,
    input  wire signed [34:0] s_data,
    input  wire [63:0] s_sample_index,
    input  wire [1:0] s_source_id,
    input  wire [31:0] s_m3_config_version,
    input  wire [31:0] s_m4_config_version,
    input  wire s_dc_unsettled,
    input  wire s_fir_unsettled,
    input  wire s_dc_state_overflow,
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
    output wire m_output_sat_neg
);
    localparam signed [35:0] OUT_MAX = 36'sd131071;
    localparam signed [35:0] OUT_MIN = -36'sd131072;
    reg valid_q;
    reg signed [17:0] data_q;
    reg [63:0] sample_index_q;
    reg [1:0] source_id_q;
    reg [31:0] m3_version_q, m4_version_q;
    reg dc_unsettled_q, fir_unsettled_q, dc_state_overflow_q;
    reg sat_pos_q, sat_neg_q;
    reg signed [35:0] wide_c, rounded_c;
    reg signed [17:0] quantized_c;
    reg sat_pos_c, sat_neg_c;

    assign s_ready = !valid_q || m_ready;
    assign m_valid = valid_q;
    assign m_data = data_q;
    assign m_sample_index = sample_index_q;
    assign m_source_id = source_id_q;
    assign m_m3_config_version = m3_version_q;
    assign m_m4_config_version = m4_version_q;
    assign m_dc_unsettled = dc_unsettled_q;
    assign m_fir_unsettled = fir_unsettled_q;
    assign m_m4_unsettled = dc_unsettled_q || fir_unsettled_q;
    assign m_dc_state_overflow = dc_state_overflow_q;
    assign m_output_sat_pos = sat_pos_q;
    assign m_output_sat_neg = sat_neg_q;

    always @* begin
        wide_c = $signed({s_data[34], s_data});
        if (s_data[34] == 1'b0)
            rounded_c = (wide_c + 36'sd65536) >>> 17;
        else
            rounded_c = (wide_c + 36'sd65535) >>> 17;
        sat_pos_c = 1'b0;
        sat_neg_c = 1'b0;
        if (rounded_c > OUT_MAX) begin
            quantized_c = 18'sd131071;
            sat_pos_c = 1'b1;
        end else if (rounded_c < OUT_MIN) begin
            quantized_c = -18'sd131072;
            sat_neg_c = 1'b1;
        end else begin
            quantized_c = rounded_c[17:0];
        end
    end

    always @(posedge clk) begin
        if (!rst_n || clear) begin
            valid_q <= 1'b0;
            data_q <= 18'sd0;
            sample_index_q <= 64'd0;
            source_id_q <= 2'd0;
            m3_version_q <= 32'd0;
            m4_version_q <= 32'd0;
            dc_unsettled_q <= 1'b0;
            fir_unsettled_q <= 1'b0;
            dc_state_overflow_q <= 1'b0;
            sat_pos_q <= 1'b0;
            sat_neg_q <= 1'b0;
        end else if (s_ready) begin
            valid_q <= s_valid;
            if (s_valid) begin
                data_q <= quantized_c;
                sample_index_q <= s_sample_index;
                source_id_q <= s_source_id;
                m3_version_q <= s_m3_config_version;
                m4_version_q <= s_m4_config_version;
                dc_unsettled_q <= s_dc_unsettled;
                fir_unsettled_q <= s_fir_unsettled;
                dc_state_overflow_q <= s_dc_state_overflow;
                sat_pos_q <= sat_pos_c;
                sat_neg_q <= sat_neg_c;
            end
        end
    end
endmodule
