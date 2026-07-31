`timescale 1ns/1ps

module m5_stream_bypass #(
    parameter integer DATA_WIDTH = 18,
    parameter integer USER_WIDTH = 160
) (
    input  wire clk,
    input  wire rst_n,
    input  wire clear_i,
    input  wire s_valid,
    output wire s_ready,
    input  wire [DATA_WIDTH-1:0] s_data,
    input  wire s_last,
    input  wire [USER_WIDTH-1:0] s_user,
    output logic m_valid,
    input  wire m_ready,
    output logic [DATA_WIDTH-1:0] m_data,
    output logic m_last,
    output logic [USER_WIDTH-1:0] m_user
);
    assign s_ready = !m_valid || m_ready;
    always_ff @(posedge clk) begin
        if (!rst_n || clear_i) begin
            m_valid <= 1'b0;
            m_data <= '0;
            m_last <= 1'b0;
            m_user <= '0;
        end else if (s_ready) begin
            m_valid <= s_valid;
            if (s_valid) begin
                m_data <= s_data;
                m_last <= s_last;
                m_user <= s_user;
            end
        end
    end
endmodule

