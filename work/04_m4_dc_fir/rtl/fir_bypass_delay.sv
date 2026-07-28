`timescale 1ns/1ps

module fir_bypass_delay #(
    parameter integer DEPTH = 41
) (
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
    input  wire s_dc_state_overflow,
    output wire m_valid,
    input  wire m_ready,
    output wire signed [34:0] m_data,
    output wire [63:0] m_sample_index,
    output wire [1:0] m_source_id,
    output wire [31:0] m_m3_config_version,
    output wire [31:0] m_m4_config_version,
    output wire m_dc_unsettled,
    output wire m_dc_state_overflow,
    output wire empty
);
    reg [DEPTH-1:0] valid_q;
    reg [DEPTH-1:0] ready_c;
    reg signed [34:0] data_q [0:DEPTH-1];
    reg [63:0] sample_index_q [0:DEPTH-1];
    reg [1:0] source_id_q [0:DEPTH-1];
    reg [31:0] m3_version_q [0:DEPTH-1];
    reg [31:0] m4_version_q [0:DEPTH-1];
    reg dc_unsettled_q [0:DEPTH-1];
    reg dc_state_overflow_q [0:DEPTH-1];
    integer i;

    always @* begin
        ready_c[DEPTH-1] = !valid_q[DEPTH-1] || m_ready;
        for (i = DEPTH-2; i >= 0; i = i - 1)
            ready_c[i] = !valid_q[i] || ready_c[i+1];
    end

    assign s_ready = ready_c[0];
    assign m_valid = valid_q[DEPTH-1];
    assign m_data = data_q[DEPTH-1];
    assign m_sample_index = sample_index_q[DEPTH-1];
    assign m_source_id = source_id_q[DEPTH-1];
    assign m_m3_config_version = m3_version_q[DEPTH-1];
    assign m_m4_config_version = m4_version_q[DEPTH-1];
    assign m_dc_unsettled = dc_unsettled_q[DEPTH-1];
    assign m_dc_state_overflow = dc_state_overflow_q[DEPTH-1];
    assign empty = (valid_q == {DEPTH{1'b0}});

    always @(posedge clk) begin
        if (!rst_n || clear) begin
            valid_q <= {DEPTH{1'b0}};
        end else begin
            if (ready_c[0]) begin
                valid_q[0] <= s_valid;
                if (s_valid) begin
                    data_q[0] <= s_data;
                    sample_index_q[0] <= s_sample_index;
                    source_id_q[0] <= s_source_id;
                    m3_version_q[0] <= s_m3_config_version;
                    m4_version_q[0] <= s_m4_config_version;
                    dc_unsettled_q[0] <= s_dc_unsettled;
                    dc_state_overflow_q[0] <= s_dc_state_overflow;
                end
            end
            for (i = 1; i < DEPTH; i = i + 1) begin
                if (ready_c[i]) begin
                    valid_q[i] <= valid_q[i-1];
                    if (valid_q[i-1]) begin
                        data_q[i] <= data_q[i-1];
                        sample_index_q[i] <= sample_index_q[i-1];
                        source_id_q[i] <= source_id_q[i-1];
                        m3_version_q[i] <= m3_version_q[i-1];
                        m4_version_q[i] <= m4_version_q[i-1];
                        dc_unsettled_q[i] <= dc_unsettled_q[i-1];
                        dc_state_overflow_q[i] <= dc_state_overflow_q[i-1];
                    end
                end
            end
        end
    end
endmodule
