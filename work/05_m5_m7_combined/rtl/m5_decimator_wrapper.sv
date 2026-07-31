`timescale 1ns/1ps

module m5_decimator_wrapper #(
    parameter integer INPUT_WIDTH = 20,
    parameter integer OUTPUT_WIDTH = 22,
    parameter integer COEF_WIDTH = 18,
    parameter integer COEF_FRAC = 17,
    parameter integer TAPS = 31,
    parameter integer ACC_WIDTH = 44,
    parameter COEF_FILE = "work/05_m5_m7_combined/vectors/decim4_lpf_q17.hex"
) (
    input  wire clk,
    input  wire rst_n,
    input  wire clear_i,
    input  wire profile_decim4_i,
    input  wire s_valid,
    output wire s_ready,
    input  wire signed [INPUT_WIDTH-1:0] s_i,
    input  wire signed [INPUT_WIDTH-1:0] s_q,
    input  wire s_last,
    output logic m_valid,
    input  wire m_ready,
    output logic signed [OUTPUT_WIDTH-1:0] m_i,
    output logic signed [OUTPUT_WIDTH-1:0] m_q,
    output logic m_last,
    output logic warm_up_invalid_o,
    output logic overflow_o
);
    (* rom_style = "distributed" *) logic signed [COEF_WIDTH-1:0] coeff [0:TAPS-1];
    logic signed [INPUT_WIDTH-1:0] i_delay [0:TAPS-2];
    logic signed [INPUT_WIDTH-1:0] q_delay [0:TAPS-2];
    logic [1:0] phase_q;
    logic [$clog2(TAPS+1)-1:0] warmup_count_q;
    logic signed [ACC_WIDTH-1:0] i_product_q [0:31];
    logic signed [ACC_WIDTH-1:0] q_product_q [0:31];
    logic signed [ACC_WIDTH-1:0] i_sum1_q [0:15];
    logic signed [ACC_WIDTH-1:0] q_sum1_q [0:15];
    logic signed [ACC_WIDTH-1:0] i_sum2_q [0:7];
    logic signed [ACC_WIDTH-1:0] q_sum2_q [0:7];
    logic signed [ACC_WIDTH-1:0] i_sum3_q [0:3];
    logic signed [ACC_WIDTH-1:0] q_sum3_q [0:3];
    logic signed [ACC_WIDTH-1:0] i_sum4_q [0:1];
    logic signed [ACC_WIDTH-1:0] q_sum4_q [0:1];
    logic signed [ACC_WIDTH-1:0] i_final_q;
    logic signed [ACC_WIDTH-1:0] q_final_q;
    logic [5:0] valid_pipe_q;
    logic [5:0] last_pipe_q;
    logic [5:0] profile_pipe_q;
    logic [5:0] warmup_pipe_q;
    logic signed [INPUT_WIDTH-1:0] bypass_i_pipe_q [0:5];
    logic signed [INPUT_WIDTH-1:0] bypass_q_pipe_q [0:5];
    integer tap_seq;
    integer tree_index;
    wire signed [OUTPUT_WIDTH-1:0] i_filtered;
    wire signed [OUTPUT_WIDTH-1:0] q_filtered;
    wire i_overflow;
    wire q_overflow;
    wire emit = !profile_decim4_i || phase_q == 2'd3;
    wire advance = !m_valid || m_ready;
    wire accept = s_valid && s_ready;

    initial $readmemh(COEF_FILE, coeff);
    initial if (TAPS != 31) $error("m5_decimator_wrapper balanced tree requires TAPS=31");
    assign s_ready = advance;

    m5m7_round_sat #(.IN_WIDTH(ACC_WIDTH), .OUT_WIDTH(OUTPUT_WIDTH), .RIGHT_SHIFT(COEF_FRAC)) u_i_quantizer (
        .value_i(i_final_q), .value_o(i_filtered), .overflow_o(i_overflow));
    m5m7_round_sat #(.IN_WIDTH(ACC_WIDTH), .OUT_WIDTH(OUTPUT_WIDTH), .RIGHT_SHIFT(COEF_FRAC)) u_q_quantizer (
        .value_i(q_final_q), .value_o(q_filtered), .overflow_o(q_overflow));

    always_ff @(posedge clk) begin
        if (!rst_n || clear_i) begin
            m_valid <= 1'b0;
            m_i <= '0;
            m_q <= '0;
            m_last <= 1'b0;
            warm_up_invalid_o <= 1'b0;
            overflow_o <= 1'b0;
            phase_q <= '0;
            warmup_count_q <= '0;
            valid_pipe_q <= '0;
            last_pipe_q <= '0;
            profile_pipe_q <= '0;
            warmup_pipe_q <= '0;
            for (tap_seq = 0; tap_seq < TAPS-1; tap_seq = tap_seq + 1) begin
                i_delay[tap_seq] <= '0;
                q_delay[tap_seq] <= '0;
            end
            for (tree_index = 0; tree_index < 32; tree_index = tree_index + 1) begin
                i_product_q[tree_index] <= '0;
                q_product_q[tree_index] <= '0;
            end
            for (tree_index = 0; tree_index < 16; tree_index = tree_index + 1) begin
                i_sum1_q[tree_index] <= '0;
                q_sum1_q[tree_index] <= '0;
            end
            for (tree_index = 0; tree_index < 8; tree_index = tree_index + 1) begin
                i_sum2_q[tree_index] <= '0;
                q_sum2_q[tree_index] <= '0;
            end
            for (tree_index = 0; tree_index < 4; tree_index = tree_index + 1) begin
                i_sum3_q[tree_index] <= '0;
                q_sum3_q[tree_index] <= '0;
            end
            for (tree_index = 0; tree_index < 2; tree_index = tree_index + 1) begin
                i_sum4_q[tree_index] <= '0;
                q_sum4_q[tree_index] <= '0;
            end
            for (tree_index = 0; tree_index < 6; tree_index = tree_index + 1) begin
                bypass_i_pipe_q[tree_index] <= '0;
                bypass_q_pipe_q[tree_index] <= '0;
            end
            i_final_q <= '0;
            q_final_q <= '0;
        end else if (advance) begin
            m_valid <= valid_pipe_q[5];
            if (valid_pipe_q[5]) begin
                m_i <= profile_pipe_q[5] ? i_filtered : {{(OUTPUT_WIDTH-INPUT_WIDTH){bypass_i_pipe_q[5][INPUT_WIDTH-1]}}, bypass_i_pipe_q[5]};
                m_q <= profile_pipe_q[5] ? q_filtered : {{(OUTPUT_WIDTH-INPUT_WIDTH){bypass_q_pipe_q[5][INPUT_WIDTH-1]}}, bypass_q_pipe_q[5]};
                m_last <= last_pipe_q[5];
                warm_up_invalid_o <= warmup_pipe_q[5];
                overflow_o <= profile_pipe_q[5] && (i_overflow || q_overflow);
            end

            valid_pipe_q <= {valid_pipe_q[4:0], accept && emit};
            last_pipe_q <= {last_pipe_q[4:0], s_last};
            profile_pipe_q <= {profile_pipe_q[4:0], profile_decim4_i};
            warmup_pipe_q <= {warmup_pipe_q[4:0], profile_decim4_i && (warmup_count_q < TAPS-1)};
            for (tree_index = 5; tree_index > 0; tree_index = tree_index - 1) begin
                bypass_i_pipe_q[tree_index] <= bypass_i_pipe_q[tree_index-1];
                bypass_q_pipe_q[tree_index] <= bypass_q_pipe_q[tree_index-1];
            end
            bypass_i_pipe_q[0] <= s_i;
            bypass_q_pipe_q[0] <= s_q;

            for (tree_index = 0; tree_index < 16; tree_index = tree_index + 1) begin
                i_sum1_q[tree_index] <= i_product_q[2*tree_index] + i_product_q[2*tree_index+1];
                q_sum1_q[tree_index] <= q_product_q[2*tree_index] + q_product_q[2*tree_index+1];
            end
            for (tree_index = 0; tree_index < 8; tree_index = tree_index + 1) begin
                i_sum2_q[tree_index] <= i_sum1_q[2*tree_index] + i_sum1_q[2*tree_index+1];
                q_sum2_q[tree_index] <= q_sum1_q[2*tree_index] + q_sum1_q[2*tree_index+1];
            end
            for (tree_index = 0; tree_index < 4; tree_index = tree_index + 1) begin
                i_sum3_q[tree_index] <= i_sum2_q[2*tree_index] + i_sum2_q[2*tree_index+1];
                q_sum3_q[tree_index] <= q_sum2_q[2*tree_index] + q_sum2_q[2*tree_index+1];
            end
            for (tree_index = 0; tree_index < 2; tree_index = tree_index + 1) begin
                i_sum4_q[tree_index] <= i_sum3_q[2*tree_index] + i_sum3_q[2*tree_index+1];
                q_sum4_q[tree_index] <= q_sum3_q[2*tree_index] + q_sum3_q[2*tree_index+1];
            end
            i_final_q <= i_sum4_q[0] + i_sum4_q[1];
            q_final_q <= q_sum4_q[0] + q_sum4_q[1];

            if (accept) begin
                for (tap_seq = TAPS-2; tap_seq > 0; tap_seq = tap_seq - 1) begin
                    i_delay[tap_seq] <= i_delay[tap_seq-1];
                    q_delay[tap_seq] <= q_delay[tap_seq-1];
                end
                i_delay[0] <= s_i;
                q_delay[0] <= s_q;
                if (warmup_count_q < TAPS)
                    warmup_count_q <= warmup_count_q + 1'b1;
                phase_q <= profile_decim4_i ? phase_q + 1'b1 : 2'd0;
                i_product_q[0] <= $signed(s_i) * $signed(coeff[0]);
                q_product_q[0] <= $signed(s_q) * $signed(coeff[0]);
                for (tap_seq = 1; tap_seq < TAPS; tap_seq = tap_seq + 1) begin
                    i_product_q[tap_seq] <= $signed(i_delay[tap_seq-1]) * $signed(coeff[tap_seq]);
                    q_product_q[tap_seq] <= $signed(q_delay[tap_seq-1]) * $signed(coeff[tap_seq]);
                end
                i_product_q[31] <= '0;
                q_product_q[31] <= '0;
            end
        end
    end
endmodule
