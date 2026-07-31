`timescale 1ns/1ps

module g_fir_input_adapter (
    input  wire        aclk,
    input  wire        aresetn,
    input  wire [31:0] s_axis_tdata,
    input  wire        s_axis_tvalid,
    output wire        s_axis_tready,
    input  wire        s_axis_tlast,
    output wire [23:0] m_axis_tdata,
    output wire        m_axis_tvalid,
    input  wire        m_axis_tready,
    output wire        m_axis_tlast
);
    // M4 packet words contain a sign-extended 18-bit standardized sample.
    // FIR Compiler is configured for a signed 18-bit input and exposes a
    // byte-rounded 24-bit AXIS port; the six upper bits are explicit sign bits.
    assign m_axis_tdata  = {{6{s_axis_tdata[17]}}, s_axis_tdata[17:0]};
    assign m_axis_tvalid = s_axis_tvalid && aresetn;
    assign m_axis_tlast  = s_axis_tlast;
    assign s_axis_tready = m_axis_tready && aresetn;
    wire unused_clock = aclk;
endmodule
