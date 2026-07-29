`timescale 1ns/1ps

module g_fft_config_gate (
    input  wire        aclk,
    input  wire        aresetn,
    input  wire [47:0] s_axis_tdata,
    input  wire        s_axis_tvalid,
    output wire        s_axis_tready,
    input  wire        s_axis_tlast,
    output wire [47:0] m_axis_tdata,
    output wire        m_axis_tvalid,
    input  wire        m_axis_tready,
    output wire        m_axis_tlast,
    output wire [7:0]  m_axis_config_tdata,
    output wire        m_axis_config_tvalid,
    input  wire        m_axis_config_tready
);
    reg configured;
    // bit 0 = forward transform.  All scale/exponent handling is BFP.
    assign m_axis_config_tdata  = 8'h01;
    // Configure on demand when the first sample of a new frame is present;
    // this produces exactly one configuration transfer per data frame.
    assign m_axis_config_tvalid = aresetn && !configured && s_axis_tvalid;
    assign m_axis_tdata  = s_axis_tdata;
    assign m_axis_tvalid = aresetn && configured && s_axis_tvalid;
    assign m_axis_tlast  = s_axis_tlast;
    assign s_axis_tready = aresetn && configured && m_axis_tready;
    always @(posedge aclk) begin
        if (!aresetn)
            configured <= 1'b0;
        else begin
            if (m_axis_config_tvalid && m_axis_config_tready)
                configured <= 1'b1;
            if (m_axis_tvalid && m_axis_tready && m_axis_tlast)
                configured <= 1'b0;
        end
    end
endmodule
