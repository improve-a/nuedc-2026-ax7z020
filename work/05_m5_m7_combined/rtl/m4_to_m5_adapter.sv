`timescale 1ns/1ps

module m4_to_m5_adapter #(
    parameter integer M4_DATA_WIDTH = 18,
    parameter integer FRAME_LENGTH_DEFAULT = 1024
) (
    input  wire clk,
    input  wire rst_n,
    input  wire clear_i,
    input  wire s_valid,
    output wire s_ready,
    input  wire signed [M4_DATA_WIDTH-1:0] s_data,
    input  wire [63:0] s_sample_index,
    input  wire [1:0] s_source_id,
    input  wire [31:0] s_m3_config_version,
    input  wire [31:0] s_m4_config_version,
    input  wire [63:0] capture_id_i,
    input  wire upstream_overflow_event_i,
    input  wire upstream_drop_event_i,
    input  wire [15:0] active_profile_id_i,
    input  wire [31:0] active_config_version_i,
    input  wire [15:0] frame_length_i,
    output logic m_valid,
    input  wire m_ready,
    output logic signed [M4_DATA_WIDTH-1:0] m_data,
    output logic m_last,
    output logic [63:0] m_frame_id,
    output logic [15:0] m_profile_id,
    output logic [31:0] m_config_version,
    output logic [63:0] m_sample_index,
    output logic [63:0] m_capture_id,
    output logic [1:0] m_source_id,
    output logic [31:0] m_m3_config_version,
    output logic [31:0] m_m4_config_version,
    output logic [31:0] m_error_flags,
    output logic [31:0] drop_count_o,
    output logic [31:0] valid_sample_count_o
);
    logic [15:0] sample_count_q;
    logic [63:0] frame_id_q;
    logic [31:0] drop_count_q;
    logic overflow_sticky_q;
    wire [15:0] frame_length = frame_length_i == 0 ? FRAME_LENGTH_DEFAULT : frame_length_i;
    wire accept = s_valid && s_ready;
    wire is_last = sample_count_q == frame_length - 1'b1;

    // M4's bounded, buffered output is backpressure-capable. No ready is ever
    // propagated to the physical ADC; M3's audited async FIFO remains upstream.
    assign s_ready = !m_valid || m_ready;
    assign drop_count_o = drop_count_q;

    always_ff @(posedge clk) begin
        if (!rst_n || clear_i) begin
            sample_count_q <= '0;
            frame_id_q <= '0;
            drop_count_q <= '0;
            overflow_sticky_q <= 1'b0;
            valid_sample_count_o <= '0;
            m_valid <= 1'b0;
            m_data <= '0;
            m_last <= 1'b0;
            m_frame_id <= '0;
            m_profile_id <= '0;
            m_config_version <= '0;
            m_sample_index <= '0;
            m_capture_id <= '0;
            m_source_id <= '0;
            m_m3_config_version <= '0;
            m_m4_config_version <= '0;
            m_error_flags <= '0;
        end else begin
            if (upstream_drop_event_i && drop_count_q != 32'hFFFFFFFF)
                drop_count_q <= drop_count_q + 1'b1;
            if (upstream_overflow_event_i)
                overflow_sticky_q <= 1'b1;
            if (s_ready)
                m_valid <= s_valid;
            if (accept) begin
                m_data <= s_data;
                m_last <= is_last;
                m_frame_id <= frame_id_q;
                m_profile_id <= active_profile_id_i;
                m_config_version <= active_config_version_i;
                m_sample_index <= s_sample_index;
                m_capture_id <= capture_id_i;
                m_source_id <= s_source_id;
                m_m3_config_version <= s_m3_config_version;
                m_m4_config_version <= s_m4_config_version;
                m_error_flags <= {30'd0, (drop_count_q != 0) || upstream_drop_event_i, overflow_sticky_q || upstream_overflow_event_i};
                valid_sample_count_o <= is_last ? frame_length : valid_sample_count_o + 1'b1;
                if (is_last) begin
                    sample_count_q <= '0;
                    valid_sample_count_o <= '0;
                    frame_id_q <= frame_id_q + 1'b1;
                end else begin
                    sample_count_q <= sample_count_q + 1'b1;
                end
            end
        end
    end
endmodule

