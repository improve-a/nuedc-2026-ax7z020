`timescale 1ns/1ps

module m6_window_wrapper #(
    parameter integer FFT_N = 1024,
    parameter integer INPUT_WIDTH = 22,
    parameter integer OUTPUT_WIDTH = 24,
    parameter integer COEF_WIDTH = 16,
    parameter COEF_FILE = "work/05_m5_m7_combined/vectors/hann_q15_1024.hex"
) (
    input  wire clk,
    input  wire rst_n,
    input  wire clear_i,
    input  wire hann_enable_i,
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
    output logic [$clog2(FFT_N)-1:0] sample_index_o,
    output logic overflow_o
);
    localparam integer PRODUCT_WIDTH = INPUT_WIDTH + COEF_WIDTH;
    (* rom_style = "block" *) logic signed [COEF_WIDTH-1:0] hann_rom [0:FFT_N-1];
    logic [$clog2(FFT_N)-1:0] index_q;
    logic signed [COEF_WIDTH-1:0] coefficient;
    logic signed [PRODUCT_WIDTH-1:0] i_product;
    logic signed [PRODUCT_WIDTH-1:0] q_product;
    logic signed [PRODUCT_WIDTH:0] i_wide;
    logic signed [PRODUCT_WIDTH:0] q_wide;
    wire signed [OUTPUT_WIDTH-1:0] i_quantized;
    wire signed [OUTPUT_WIDTH-1:0] q_quantized;
    wire i_overflow;
    wire q_overflow;
    wire accept = s_valid && s_ready;

    initial $readmemh(COEF_FILE, hann_rom);
    assign s_ready = !m_valid || m_ready;

    always_comb begin
        coefficient = hann_enable_i ? hann_rom[index_q] : 16'sh7FFF;
        i_product = $signed(s_i) * $signed(coefficient);
        q_product = $signed(s_q) * $signed(coefficient);
        i_wide = {i_product[PRODUCT_WIDTH-1], i_product};
        q_wide = {q_product[PRODUCT_WIDTH-1], q_product};
    end
    m5m7_round_sat #(.IN_WIDTH(PRODUCT_WIDTH+1), .OUT_WIDTH(OUTPUT_WIDTH), .RIGHT_SHIFT(15)) u_i_quantizer (
        .value_i(i_wide), .value_o(i_quantized), .overflow_o(i_overflow));
    m5m7_round_sat #(.IN_WIDTH(PRODUCT_WIDTH+1), .OUT_WIDTH(OUTPUT_WIDTH), .RIGHT_SHIFT(15)) u_q_quantizer (
        .value_i(q_wide), .value_o(q_quantized), .overflow_o(q_overflow));

    always_ff @(posedge clk) begin
        if (!rst_n || clear_i) begin
            index_q <= '0;
            m_valid <= 1'b0;
            m_i <= '0;
            m_q <= '0;
            m_last <= 1'b0;
            sample_index_o <= '0;
            overflow_o <= 1'b0;
        end else if (s_ready) begin
            m_valid <= s_valid;
            if (accept) begin
                m_i <= i_quantized;
                m_q <= q_quantized;
                m_last <= s_last;
                sample_index_o <= index_q;
                overflow_o <= i_overflow || q_overflow;
                index_q <= s_last || index_q == FFT_N-1 ? '0 : index_q + 1'b1;
            end
        end
    end
endmodule

