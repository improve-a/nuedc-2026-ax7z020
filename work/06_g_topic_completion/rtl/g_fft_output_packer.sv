`timescale 1ns/1ps

module g_fft_output_packer (
    input  wire        aclk,
    input  wire        aresetn,
    input  wire [47:0] s_axis_tdata,
    input  wire [7:0]  s_axis_tuser,
    input  wire        s_axis_tvalid,
    output wire        s_axis_tready,
    input  wire        s_axis_tlast,
    output wire [63:0] m_axis_tdata,
    output wire        m_axis_tvalid,
    input  wire        m_axis_tready,
    output wire        m_axis_tlast
);
    // [47:0] complex XFFT result, [55:48] BFP exponent, [63:56] reserved.
    assign m_axis_tdata  = {8'd0, s_axis_tuser, s_axis_tdata};
    assign m_axis_tvalid = aresetn && s_axis_tvalid;
    assign m_axis_tlast  = s_axis_tlast;
    assign s_axis_tready = aresetn && m_axis_tready;
    wire unused_clock = aclk;
endmodule
