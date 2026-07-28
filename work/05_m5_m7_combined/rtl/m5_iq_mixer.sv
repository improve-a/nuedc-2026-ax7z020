`timescale 1ns/1ps

module m5_iq_mixer #(
    parameter integer INPUT_WIDTH = 18,
    parameter integer SIN_COS_WIDTH = 16,
    parameter integer OUTPUT_WIDTH = 20
) (
    input  wire clk,
    input  wire rst_n,
    input  wire clear_i,
    input  wire s_valid,
    output wire s_ready,
    input  wire signed [INPUT_WIDTH-1:0] s_data,
    input  wire signed [SIN_COS_WIDTH-1:0] s_cos,
    input  wire signed [SIN_COS_WIDTH-1:0] s_sin,
    input  wire s_last,
    output logic m_valid,
    input  wire m_ready,
    output logic signed [OUTPUT_WIDTH-1:0] m_i,
    output logic signed [OUTPUT_WIDTH-1:0] m_q,
    output logic m_last,
    output logic overflow_o
);
    localparam integer PRODUCT_WIDTH = INPUT_WIDTH + SIN_COS_WIDTH;
    logic signed [PRODUCT_WIDTH-1:0] i_product;
    logic signed [PRODUCT_WIDTH-1:0] sin_product;
    logic signed [PRODUCT_WIDTH:0] i_wide;
    logic signed [PRODUCT_WIDTH:0] q_wide;
    wire signed [OUTPUT_WIDTH-1:0] i_quantized;
    wire signed [OUTPUT_WIDTH-1:0] q_quantized;
    wire i_overflow;
    wire q_overflow;
    wire accept = s_valid && s_ready;

    assign s_ready = !m_valid || m_ready;

    always_comb begin
        i_product = $signed(s_data) * $signed(s_cos);
        sin_product = $signed(s_data) * $signed(s_sin);
        i_wide = {i_product[PRODUCT_WIDTH-1], i_product};
        q_wide = -$signed({sin_product[PRODUCT_WIDTH-1], sin_product});
    end

    m5m7_round_sat #(.IN_WIDTH(PRODUCT_WIDTH+1), .OUT_WIDTH(OUTPUT_WIDTH), .RIGHT_SHIFT(15)) u_i_quantizer (
        .value_i(i_wide), .value_o(i_quantized), .overflow_o(i_overflow));
    m5m7_round_sat #(.IN_WIDTH(PRODUCT_WIDTH+1), .OUT_WIDTH(OUTPUT_WIDTH), .RIGHT_SHIFT(15)) u_q_quantizer (
        .value_i(q_wide), .value_o(q_quantized), .overflow_o(q_overflow));

    always_ff @(posedge clk) begin
        if (!rst_n || clear_i) begin
            m_valid <= 1'b0;
            m_i <= '0;
            m_q <= '0;
            m_last <= 1'b0;
            overflow_o <= 1'b0;
        end else if (s_ready) begin
            m_valid <= s_valid;
            if (accept) begin
                m_i <= i_quantized;
                m_q <= q_quantized;
                m_last <= s_last;
                overflow_o <= i_overflow || q_overflow;
            end
        end
    end
endmodule

