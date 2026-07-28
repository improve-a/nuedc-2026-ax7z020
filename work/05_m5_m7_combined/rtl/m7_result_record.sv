`timescale 1ns/1ps

module m7_result_record #(
    parameter integer RECORD_WIDTH = 1024
) (
    input  wire clk,
    input  wire rst_n,
    input  wire clear_i,
    input  wire capture_i,
    input  wire [63:0] frame_id_i,
    input  wire [15:0] profile_id_i,
    input  wire [31:0] config_version_i,
    input  wire [31:0] status_flags_i,
    input  wire [31:0] error_flags_i,
    input  wire [63:0] fs_effective_hz_i,
    input  wire [63:0] fundamental_frequency_mhz_i,
    input  wire signed [31:0] fundamental_amplitude_q31_i,
    input  wire signed [31:0] fundamental_phase_q29_i,
    input  wire signed [31:0] rms_q31_i,
    input  wire signed [31:0] dc_q31_i,
    input  wire [159:0] harmonic_amplitudes_q31_i,
    input  wire [31:0] thd_ppm_i,
    input  wire [31:0] decision_i,
    input  wire [63:0] sample_counter_i,
    input  wire [63:0] capture_id_i,
    input  wire [31:0] valid_sample_count_i,
    input  wire [31:0] drop_count_i,
    input  wire [7:0] fft_block_exponent_i,
    input  wire [15:0] fft_scaling_schedule_i,
    input  wire [7:0] window_mode_i,
    input  wire [7:0] decimation_profile_i,
    output logic record_valid_o,
    input  wire record_ready_i,
    output logic [RECORD_WIDTH-1:0] record_o
);
    logic [RECORD_WIDTH-1:0] packed_record;
    always_comb begin
        packed_record = '0;
        packed_record[31:0] = 32'h4D353752; // "M57R"
        packed_record[47:32] = 16'h0100;
        packed_record[63:48] = 16'd128;
        packed_record[127:64] = frame_id_i;
        packed_record[143:128] = profile_id_i;
        packed_record[191:160] = config_version_i;
        packed_record[223:192] = status_flags_i;
        packed_record[255:224] = error_flags_i;
        packed_record[319:256] = fs_effective_hz_i;
        packed_record[383:320] = fundamental_frequency_mhz_i;
        packed_record[415:384] = fundamental_amplitude_q31_i;
        packed_record[447:416] = fundamental_phase_q29_i;
        packed_record[479:448] = rms_q31_i;
        packed_record[511:480] = dc_q31_i;
        packed_record[671:512] = harmonic_amplitudes_q31_i;
        packed_record[703:672] = thd_ppm_i;
        packed_record[735:704] = decision_i;
        packed_record[799:736] = sample_counter_i;
        packed_record[863:800] = capture_id_i;
        packed_record[895:864] = valid_sample_count_i;
        packed_record[927:896] = drop_count_i;
        packed_record[935:928] = fft_block_exponent_i;
        packed_record[951:936] = fft_scaling_schedule_i;
        packed_record[959:952] = window_mode_i;
        packed_record[967:960] = decimation_profile_i;
    end
    always_ff @(posedge clk) begin
        if (!rst_n || clear_i) begin
            record_valid_o <= 1'b0;
            record_o <= '0;
        end else begin
            if (record_valid_o && record_ready_i)
                record_valid_o <= 1'b0;
            if (capture_i && (!record_valid_o || record_ready_i)) begin
                record_o <= packed_record;
                record_valid_o <= 1'b1;
            end
        end
    end
endmodule

