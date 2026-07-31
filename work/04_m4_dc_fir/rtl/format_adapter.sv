`timescale 1ns/1ps

module format_adapter (
    input  wire clk,
    input  wire rst_n,
    input  wire clear,
    input  wire s_valid,
    output wire s_ready,
    input  wire signed [15:0] s_data,
    input  wire [63:0] s_sample_index,
    input  wire [1:0] s_source_id,
    input  wire [31:0] s_m3_config_version,
    input  wire [31:0] s_m4_config_version,
    output wire m_valid,
    input  wire m_ready,
    output wire signed [15:0] m_data,
    output wire [63:0] m_sample_index,
    output wire [1:0] m_source_id,
    output wire [31:0] m_m3_config_version,
    output wire [31:0] m_m4_config_version
);
    reg valid_q;
    reg signed [15:0] data_q;
    reg [63:0] sample_index_q;
    reg [1:0] source_id_q;
    reg [31:0] m3_version_q, m4_version_q;
    assign s_ready = !valid_q || m_ready;
    assign m_valid = valid_q;
    assign m_data = data_q;
    assign m_sample_index = sample_index_q;
    assign m_source_id = source_id_q;
    assign m_m3_config_version = m3_version_q;
    assign m_m4_config_version = m4_version_q;
    always @(posedge clk) begin
        if (!rst_n || clear) begin
            valid_q <= 1'b0;
            data_q <= 16'sd0;
            sample_index_q <= 64'd0;
            source_id_q <= 2'd0;
            m3_version_q <= 32'd0;
            m4_version_q <= 32'd0;
        end else if (s_ready) begin
            valid_q <= s_valid;
            if (s_valid) begin
                data_q <= s_data;
                sample_index_q <= s_sample_index;
                source_id_q <= s_source_id;
                m3_version_q <= s_m3_config_version;
                m4_version_q <= s_m4_config_version;
            end
        end
    end
endmodule
