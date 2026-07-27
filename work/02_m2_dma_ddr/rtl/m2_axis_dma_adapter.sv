`timescale 1ns/1ps

module m2_axis_dma_adapter (
    input  logic [31:0] m1_tdata_i,
    input  logic        m1_tvalid_i,
    output logic        m1_tready_o,
    input  logic        m1_tlast_i,
    output logic [31:0] dma_tdata_o,
    output logic [3:0]  dma_tkeep_o,
    output logic        dma_tvalid_o,
    input  logic        dma_tready_i,
    output logic        dma_tlast_o
);
    assign dma_tdata_o  = m1_tdata_i;
    assign dma_tkeep_o  = 4'b1111;
    assign dma_tvalid_o = m1_tvalid_i;
    assign m1_tready_o  = dma_tready_i;
    assign dma_tlast_o  = m1_tlast_i;
endmodule
