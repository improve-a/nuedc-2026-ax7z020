`timescale 1ns/1ps

module m6_magnitude_squared #(
    parameter integer COMPONENT_WIDTH = 24,
    parameter integer METRIC_WIDTH = 2*COMPONENT_WIDTH+1,
    parameter integer BIN_WIDTH = 10
) (
    input  wire clk,
    input  wire rst_n,
    input  wire clear_i,
    input  wire s_valid,
    output wire s_ready,
    input  wire signed [COMPONENT_WIDTH-1:0] s_real,
    input  wire signed [COMPONENT_WIDTH-1:0] s_imag,
    input  wire [BIN_WIDTH-1:0] s_bin,
    input  wire s_last,
    output logic m_valid,
    input  wire m_ready,
    output logic [METRIC_WIDTH-1:0] m_metric,
    output logic [BIN_WIDTH-1:0] m_bin,
    output logic m_last
);
    logic signed [2*COMPONENT_WIDTH-1:0] real_product;
    logic signed [2*COMPONENT_WIDTH-1:0] imag_product;
    logic [METRIC_WIDTH-1:0] metric_full;
    wire accept = s_valid && s_ready;
    assign s_ready = !m_valid || m_ready;

    always_comb begin
        real_product = $signed(s_real) * $signed(s_real);
        imag_product = $signed(s_imag) * $signed(s_imag);
        metric_full = {1'b0, real_product} + {1'b0, imag_product};
    end

    always_ff @(posedge clk) begin
        if (!rst_n || clear_i) begin
            m_valid <= 1'b0;
            m_metric <= '0;
            m_bin <= '0;
            m_last <= 1'b0;
        end else if (s_ready) begin
            m_valid <= s_valid;
            if (accept) begin
                m_metric <= metric_full;
                m_bin <= s_bin;
                m_last <= s_last;
            end
        end
    end
endmodule

