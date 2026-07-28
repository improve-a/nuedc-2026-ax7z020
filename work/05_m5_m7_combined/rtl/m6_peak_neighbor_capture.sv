`timescale 1ns/1ps

module m6_peak_neighbor_capture #(
    parameter integer FFT_N = 1024,
    parameter integer BIN_WIDTH = $clog2(FFT_N),
    parameter integer METRIC_WIDTH = 49
) (
    input  wire clk,
    input  wire rst_n,
    input  wire clear_i,
    input  wire exclude_dc_i,
    input  wire [BIN_WIDTH-1:0] search_low_bin_i,
    input  wire [BIN_WIDTH-1:0] search_high_bin_i,
    input  wire s_valid,
    output wire s_ready,
    input  wire [METRIC_WIDTH-1:0] s_metric,
    input  wire [BIN_WIDTH-1:0] s_bin,
    input  wire s_last,
    output logic peak_valid_o,
    input  wire peak_ready_i,
    output logic [BIN_WIDTH-1:0] k_peak_o,
    output logic [METRIC_WIDTH-1:0] metric_left_o,
    output logic [METRIC_WIDTH-1:0] metric_peak_o,
    output logic [METRIC_WIDTH-1:0] metric_right_o,
    output logic peak_at_boundary_o,
    output logic peak_ambiguous_o,
    output logic signed [METRIC_WIDTH:0] numerator_a_minus_c_o,
    output logic signed [METRIC_WIDTH+1:0] denominator_a_minus_2b_plus_c_o
);
    logic [METRIC_WIDTH-1:0] max_q, second_q, left_q, right_q, previous_q;
    logic [BIN_WIDTH-1:0] peak_bin_q;
    logic have_peak_q;
    logic [METRIC_WIDTH-1:0] max_n, second_n, left_n, right_n, previous_n;
    logic [BIN_WIDTH-1:0] peak_bin_n;
    logic have_peak_n;
    logic eligible;
    wire accept = s_valid && s_ready;
    assign s_ready = !peak_valid_o || peak_ready_i;

    always_comb begin
        max_n = max_q;
        second_n = second_q;
        left_n = left_q;
        right_n = right_q;
        previous_n = s_metric;
        peak_bin_n = peak_bin_q;
        have_peak_n = have_peak_q;
        if (s_bin == 0) begin
            max_n = '0;
            second_n = '0;
            left_n = '0;
            right_n = '0;
            peak_bin_n = '0;
            have_peak_n = 1'b0;
        end
        eligible = (s_bin >= search_low_bin_i) && (s_bin <= search_high_bin_i) && !(exclude_dc_i && s_bin == 0);
        if (eligible) begin
            if (!have_peak_n || s_metric > max_n) begin
                second_n = have_peak_n ? max_n : '0;
                max_n = s_metric;
                left_n = s_bin == 0 ? '0 : previous_q;
                right_n = '0;
                peak_bin_n = s_bin;
                have_peak_n = 1'b1;
            end else begin
                if (s_metric > second_n)
                    second_n = s_metric;
                if (have_peak_n && s_bin == peak_bin_n + 1'b1)
                    right_n = s_metric;
            end
        end else if (have_peak_n && s_bin == peak_bin_n + 1'b1) begin
            right_n = s_metric;
        end
    end

    always_ff @(posedge clk) begin
        if (!rst_n || clear_i) begin
            max_q <= '0;
            second_q <= '0;
            left_q <= '0;
            right_q <= '0;
            previous_q <= '0;
            peak_bin_q <= '0;
            have_peak_q <= 1'b0;
            peak_valid_o <= 1'b0;
            k_peak_o <= '0;
            metric_left_o <= '0;
            metric_peak_o <= '0;
            metric_right_o <= '0;
            peak_at_boundary_o <= 1'b0;
            peak_ambiguous_o <= 1'b0;
            numerator_a_minus_c_o <= '0;
            denominator_a_minus_2b_plus_c_o <= '0;
        end else begin
            if (peak_valid_o && peak_ready_i)
                peak_valid_o <= 1'b0;
            if (accept) begin
                max_q <= max_n;
                second_q <= second_n;
                left_q <= left_n;
                right_q <= right_n;
                previous_q <= previous_n;
                peak_bin_q <= peak_bin_n;
                have_peak_q <= have_peak_n;
                if (s_last) begin
                    peak_valid_o <= have_peak_n;
                    k_peak_o <= peak_bin_n;
                    metric_left_o <= left_n;
                    metric_peak_o <= max_n;
                    metric_right_o <= right_n;
                    peak_at_boundary_o <= peak_bin_n == search_low_bin_i || peak_bin_n == search_high_bin_i || peak_bin_n == 0 || peak_bin_n == FFT_N-1;
                    peak_ambiguous_o <= !have_peak_n || ({second_n, 7'd0} * 7'd100 >= {max_n, 7'd0} * 7'd95);
                    numerator_a_minus_c_o <= $signed({1'b0, left_n}) - $signed({1'b0, right_n});
                    denominator_a_minus_2b_plus_c_o <= $signed({2'b00, left_n}) - ($signed({2'b00, max_n}) <<< 1) + $signed({2'b00, right_n});
                end
            end
        end
    end
endmodule

