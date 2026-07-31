`timescale 1ns/1ps

module dc_blocker #(
    parameter integer DC_WARMUP_SAMPLES = 452704
) (
    input  wire         clk,
    input  wire         rst_n,
    input  wire         algorithm_state_clear,
    input  wire         status_clear,
    input  wire         enable,

    input  wire         s_valid,
    output wire         s_ready,
    input  wire signed [15:0] s_data,
    input  wire [63:0]  s_sample_index,
    input  wire [1:0]   s_source_id,
    input  wire [31:0]  s_m3_config_version,
    input  wire [31:0]  s_m4_config_version,

    output wire         m_valid,
    input  wire         m_ready,
    output wire signed [16:0] m_data,
    output wire [63:0]  m_sample_index,
    output wire [1:0]   m_source_id,
    output wire [31:0]  m_m3_config_version,
    output wire [31:0]  m_m4_config_version,
    output wire         m_dc_unsettled,
    output wire         m_state_overflow,
    output wire         m_output_sat_pos,
    output wire         m_output_sat_neg
);

    localparam integer WARMUP_W = (DC_WARMUP_SAMPLES < 1) ? 1 : $clog2(DC_WARMUP_SAMPLES + 1);
    localparam signed [35:0] MEAN_MAX = 36'sd8589934591;
    localparam signed [35:0] MEAN_MIN = -36'sd8589934592;
    localparam signed [35:0] OUT_MAX  = 36'sd65535;
    localparam signed [35:0] OUT_MIN  = -36'sd65536;

    reg signed [33:0] mean_q;
    reg [WARMUP_W-1:0] warmup_q;
    reg out_valid_q;
    reg signed [16:0] out_data_q;
    reg [63:0] out_sample_index_q;
    reg [1:0] out_source_id_q;
    reg [31:0] out_m3_config_version_q;
    reg [31:0] out_m4_config_version_q;
    reg out_dc_unsettled_q;
    reg out_state_overflow_q;
    reg out_sat_pos_q;
    reg out_sat_neg_q;

    reg signed [34:0] x_fixed_c;
    reg signed [34:0] error_c;
    reg signed [35:0] error_wide_c;
    reg signed [35:0] y_rounded_c;
    reg signed [35:0] delta_rounded_c;
    reg signed [35:0] mean_update_c;
    reg signed [33:0] mean_next_c;
    reg mean_overflow_c;
    reg signed [16:0] dc_data_c;
    reg dc_sat_pos_c;
    reg dc_sat_neg_c;

    wire in_fire = s_valid && s_ready;
    wire status_clear_unused = status_clear;

    assign s_ready = !out_valid_q || m_ready;
    assign m_valid = out_valid_q;
    assign m_data = out_data_q;
    assign m_sample_index = out_sample_index_q;
    assign m_source_id = out_source_id_q;
    assign m_m3_config_version = out_m3_config_version_q;
    assign m_m4_config_version = out_m4_config_version_q;
    assign m_dc_unsettled = out_dc_unsettled_q;
    assign m_state_overflow = out_state_overflow_q;
    assign m_output_sat_pos = out_sat_pos_q;
    assign m_output_sat_neg = out_sat_neg_q;

    always @* begin
        x_fixed_c = $signed({{19{s_data[15]}}, s_data}) <<< 16;
        error_c = x_fixed_c - $signed({mean_q[33], mean_q});
        error_wide_c = $signed({error_c[34], error_c});
        if (error_c[34] == 1'b0) begin
            y_rounded_c = (error_wide_c + 36'sd32768) >>> 16;
            delta_rounded_c = (error_wide_c + 36'sd32768) >>> 16;
        end else begin
            y_rounded_c = (error_wide_c + 36'sd32767) >>> 16;
            delta_rounded_c = (error_wide_c + 36'sd32767) >>> 16;
        end

        mean_update_c = $signed({{2{mean_q[33]}}, mean_q}) + delta_rounded_c;
        mean_overflow_c = 1'b0;
        if (mean_update_c > MEAN_MAX) begin
            mean_next_c = MEAN_MAX[33:0];
            mean_overflow_c = 1'b1;
        end else if (mean_update_c < MEAN_MIN) begin
            mean_next_c = MEAN_MIN[33:0];
            mean_overflow_c = 1'b1;
        end else begin
            mean_next_c = mean_update_c[33:0];
        end

        dc_sat_pos_c = 1'b0;
        dc_sat_neg_c = 1'b0;
        if (y_rounded_c > OUT_MAX) begin
            dc_data_c = 17'sd65535;
            dc_sat_pos_c = 1'b1;
        end else if (y_rounded_c < OUT_MIN) begin
            dc_data_c = -17'sd65536;
            dc_sat_neg_c = 1'b1;
        end else begin
            dc_data_c = y_rounded_c[16:0];
        end
    end

    always @(posedge clk) begin
        if (!rst_n) begin
            mean_q <= 34'sd0;
            warmup_q <= {WARMUP_W{1'b0}};
            out_valid_q <= 1'b0;
            out_data_q <= 17'sd0;
            out_sample_index_q <= 64'd0;
            out_source_id_q <= 2'd0;
            out_m3_config_version_q <= 32'd0;
            out_m4_config_version_q <= 32'd0;
            out_dc_unsettled_q <= 1'b0;
            out_state_overflow_q <= 1'b0;
            out_sat_pos_q <= 1'b0;
            out_sat_neg_q <= 1'b0;
        end else if (algorithm_state_clear) begin
            mean_q <= 34'sd0;
            warmup_q <= {WARMUP_W{1'b0}};
            out_valid_q <= 1'b0;
            out_dc_unsettled_q <= 1'b0;
            out_state_overflow_q <= 1'b0;
            out_sat_pos_q <= 1'b0;
            out_sat_neg_q <= 1'b0;
        end else if (s_ready) begin
            out_valid_q <= s_valid;
            if (in_fire) begin
                out_sample_index_q <= s_sample_index;
                out_source_id_q <= s_source_id;
                out_m3_config_version_q <= s_m3_config_version;
                out_m4_config_version_q <= s_m4_config_version;
                if (enable) begin
                    mean_q <= mean_next_c;
                    if (warmup_q < DC_WARMUP_SAMPLES[WARMUP_W-1:0])
                        warmup_q <= warmup_q + {{(WARMUP_W-1){1'b0}}, 1'b1};
                    out_data_q <= dc_data_c;
                    out_dc_unsettled_q <= (warmup_q < DC_WARMUP_SAMPLES[WARMUP_W-1:0]);
                    out_state_overflow_q <= mean_overflow_c;
                    out_sat_pos_q <= dc_sat_pos_c;
                    out_sat_neg_q <= dc_sat_neg_c;
                end else begin
                    out_data_q <= $signed({s_data[15], s_data});
                    out_dc_unsettled_q <= 1'b0;
                    out_state_overflow_q <= 1'b0;
                    out_sat_pos_q <= 1'b0;
                    out_sat_neg_q <= 1'b0;
                end
            end
        end
    end

endmodule
