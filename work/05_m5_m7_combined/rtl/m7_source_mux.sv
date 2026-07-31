`timescale 1ns/1ps

module m7_source_mux #(
    parameter integer DATA_WIDTH = 24
) (
    input  wire [1:0] source_select_i,
    input  wire safe_mode_i,
    input  wire s0_valid,
    output logic s0_ready,
    input  wire signed [DATA_WIDTH-1:0] s0_data,
    input  wire s1_valid,
    output logic s1_ready,
    input  wire signed [DATA_WIDTH-1:0] s1_data,
    input  wire s2_valid,
    output logic s2_ready,
    input  wire signed [DATA_WIDTH-1:0] s2_data,
    output logic m_valid,
    input  wire m_ready,
    output logic signed [DATA_WIDTH-1:0] m_data,
    output logic invalid_select_o
);
    always_comb begin
        s0_ready = 1'b0;
        s1_ready = 1'b0;
        s2_ready = 1'b0;
        m_valid = 1'b0;
        m_data = '0;
        invalid_select_o = 1'b0;
        if (safe_mode_i) begin
            m_valid = 1'b1;
            m_data = '0;
        end else begin
            case (source_select_i)
                2'd0: begin m_valid = s0_valid; m_data = s0_data; s0_ready = m_ready; end
                2'd1: begin m_valid = s1_valid; m_data = s1_data; s1_ready = m_ready; end
                2'd2: begin m_valid = s2_valid; m_data = s2_data; s2_ready = m_ready; end
                default: begin m_valid = 1'b1; m_data = '0; invalid_select_o = 1'b1; end
            endcase
        end
    end
endmodule

