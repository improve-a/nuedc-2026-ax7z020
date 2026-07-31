`timescale 1ns/1ps

module m5m7_bypass_measurement_chain (
    input wire clk,input wire rst_n,input wire clear_i,
    input wire s_valid,output wire s_ready,input wire signed [17:0] s_data,input wire [63:0] s_sample_index,
    input wire [1:0] s_source_id,input wire [31:0] s_m3_config_version,input wire [31:0] s_m4_config_version,
    input wire [63:0] capture_id_i,input wire [15:0] profile_id_i,input wire [31:0] config_version_i,
    output wire record_valid_o,input wire record_ready_i,output wire [1023:0] record_o
);
    wire a_valid,a_ready,a_last;wire signed [17:0] a_data;wire [63:0] a_frame,a_index,a_capture;
    wire [15:0] a_profile;wire [31:0] a_config,a_error,a_drop,a_count,a_m3,a_m4;wire [1:0] a_source;
    m4_to_m5_adapter u_adapter(.clk(clk),.rst_n(rst_n),.clear_i(clear_i),.s_valid(s_valid),.s_ready(s_ready),
        .s_data(s_data),.s_sample_index(s_sample_index),.s_source_id(s_source_id),.s_m3_config_version(s_m3_config_version),
        .s_m4_config_version(s_m4_config_version),.capture_id_i(capture_id_i),.upstream_overflow_event_i(1'b0),
        .upstream_drop_event_i(1'b0),.active_profile_id_i(profile_id_i),.active_config_version_i(config_version_i),
        .frame_length_i(16'd1024),.m_valid(a_valid),.m_ready(a_ready),.m_data(a_data),.m_last(a_last),
        .m_frame_id(a_frame),.m_profile_id(a_profile),.m_config_version(a_config),.m_sample_index(a_index),
        .m_capture_id(a_capture),.m_source_id(a_source),.m_m3_config_version(a_m3),.m_m4_config_version(a_m4),
        .m_error_flags(a_error),.drop_count_o(a_drop),.valid_sample_count_o(a_count));

    wire [271:0] a_user={a_error,a_capture,a_index,a_config,a_profile,a_frame};
    wire b_valid,b_ready,b_last;wire [17:0] b_data;wire [271:0] b_user;
    m5_stream_bypass #(.DATA_WIDTH(18),.USER_WIDTH(272)) u_bypass(.clk(clk),.rst_n(rst_n),.clear_i(clear_i),
        .s_valid(a_valid),.s_ready(a_ready),.s_data(a_data),.s_last(a_last),.s_user(a_user),
        .m_valid(b_valid),.m_ready(b_ready),.m_data(b_data),.m_last(b_last),.m_user(b_user));

    wire w_valid,w_ready,w_last,w_overflow;wire signed [23:0] w_i,w_q;wire [9:0] w_index;
    m6_window_wrapper u_window(.clk(clk),.rst_n(rst_n),.clear_i(clear_i),.hann_enable_i(1'b1),
        .s_valid(b_valid),.s_ready(b_ready),.s_i({{4{b_data[17]}},b_data}),.s_q(22'sd0),.s_last(b_last),
        .m_valid(w_valid),.m_ready(w_ready),.m_i(w_i),.m_q(w_q),.m_last(w_last),.sample_index_o(w_index),.overflow_o(w_overflow));

    wire f_valid,f_ready,f_last,f_overflow,f_error;wire signed [23:0] f_real,f_imag;wire [9:0] f_bin;wire [7:0] f_exp;
    m6_fft_wrapper u_fft(.clk(clk),.rst_n(rst_n),.clear_i(clear_i),.s_valid(w_valid),.s_ready(w_ready),
        .s_i(w_i),.s_q(w_q),.s_last(w_last),.m_valid(f_valid),.m_ready(f_ready),.m_real(f_real),.m_imag(f_imag),
        .m_last(f_last),.bin_index_o(f_bin),.block_exponent_o(f_exp),.overflow_o(f_overflow),.protocol_error_o(f_error));

    wire g_valid,g_ready,g_last;wire [48:0] g_metric;wire [9:0] g_bin;
    m6_magnitude_squared u_mag(.clk(clk),.rst_n(rst_n),.clear_i(clear_i),.s_valid(f_valid),.s_ready(f_ready),
        .s_real(f_real),.s_imag(f_imag),.s_bin(f_bin),.s_last(f_last),.m_valid(g_valid),.m_ready(g_ready),
        .m_metric(g_metric),.m_bin(g_bin),.m_last(g_last));

    wire p_valid,p_ready,p_boundary,p_ambiguous;wire [9:0] p_k;wire [48:0] p_left,p_peak,p_right;
    wire signed [49:0] p_num;wire signed [50:0] p_den;
    m6_peak_neighbor_capture u_peak(.clk(clk),.rst_n(rst_n),.clear_i(clear_i),.exclude_dc_i(1'b1),
        .search_low_bin_i(10'd1),.search_high_bin_i(10'd511),.s_valid(g_valid),.s_ready(g_ready),
        .s_metric(g_metric),.s_bin(g_bin),.s_last(g_last),.peak_valid_o(p_valid),.peak_ready_i(p_ready),
        .k_peak_o(p_k),.metric_left_o(p_left),.metric_peak_o(p_peak),.metric_right_o(p_right),
        .peak_at_boundary_o(p_boundary),.peak_ambiguous_o(p_ambiguous),.numerator_a_minus_c_o(p_num),
        .denominator_a_minus_2b_plus_c_o(p_den));

    logic [63:0] frame_q,capture_q,last_index_q;logic [15:0] profile_q;logic [31:0] config_q,error_q;logic [7:0] exponent_q;
    always_ff @(posedge clk) begin
        if(!rst_n||clear_i)begin frame_q<=0;capture_q<=0;last_index_q<=0;profile_q<=0;config_q<=0;error_q<=0;exponent_q<=0;end
        else begin
            if(b_valid&&b_ready)begin
                last_index_q<=b_user[175:112];
                if(b_user[121:112]==0)begin frame_q<=b_user[63:0];profile_q<=b_user[79:64];config_q<=b_user[111:80];capture_q<=b_user[239:176];error_q<=b_user[271:240];end
            end
            if(f_valid&&f_ready)exponent_q<=f_exp;
        end
    end
    assign p_ready=!record_valid_o||record_ready_i;
    m7_result_record u_record(.clk(clk),.rst_n(rst_n),.clear_i(clear_i),.capture_i(p_valid&&p_ready),
        .frame_id_i(frame_q),.profile_id_i(profile_q),.config_version_i(config_q),
        .status_flags_i({28'd0,p_ambiguous,p_boundary,f_error,w_overflow}),.error_flags_i(error_q|{30'd0,f_overflow,w_overflow}),
        .fs_effective_hz_i(64'd50000000),.fundamental_frequency_mhz_i(64'hFFFFFFFFFFFFFFFF),
        .fundamental_amplitude_q31_i(32'sh80000000),.fundamental_phase_q29_i(32'sh80000000),
        .rms_q31_i(32'sh80000000),.dc_q31_i(32'sh80000000),.harmonic_amplitudes_q31_i({5{32'h80000000}}),
        .thd_ppm_i(32'hFFFFFFFF),.decision_i({22'd0,p_k}),.sample_counter_i(last_index_q),.capture_id_i(capture_q),
        .valid_sample_count_i(32'd1024),.drop_count_i(a_drop),.fft_block_exponent_i(exponent_q),
        .fft_scaling_schedule_i(16'd0),.window_mode_i(8'd1),.decimation_profile_i(8'd0),
        .record_valid_o(record_valid_o),.record_ready_i(record_ready_i),.record_o(record_o));
    wire unused=^{a_source,a_m3,a_m4,a_count,w_index,p_left,p_peak,p_right,p_num,p_den};
endmodule
