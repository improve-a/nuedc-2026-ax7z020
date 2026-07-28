`timescale 1ns/1ps

module xfft_m5m7 (
    input wire aclk,input wire aresetn,
    input wire [7:0] s_axis_config_tdata,input wire s_axis_config_tvalid,output wire s_axis_config_tready,
    input wire [47:0] s_axis_data_tdata,input wire s_axis_data_tvalid,output wire s_axis_data_tready,input wire s_axis_data_tlast,
    output wire [47:0] m_axis_data_tdata,output wire [7:0] m_axis_data_tuser,output wire m_axis_data_tvalid,
    input wire m_axis_data_tready,output wire m_axis_data_tlast,
    output wire event_frame_started,output wire event_tlast_unexpected,output wire event_tlast_missing,
    output wire event_status_channel_halt,output wire event_data_in_channel_halt,output wire event_data_out_channel_halt
);
    assign s_axis_config_tready=aresetn;
    assign s_axis_data_tready=m_axis_data_tready;
    assign m_axis_data_tdata=s_axis_data_tdata;
    assign m_axis_data_tuser=8'd0;
    assign m_axis_data_tvalid=s_axis_data_tvalid;
    assign m_axis_data_tlast=s_axis_data_tlast;
    assign event_frame_started=1'b0;assign event_tlast_unexpected=1'b0;assign event_tlast_missing=1'b0;
    assign event_status_channel_halt=1'b0;assign event_data_in_channel_halt=1'b0;assign event_data_out_channel_halt=1'b0;
    wire unused=aclk^s_axis_config_tdata[0]^s_axis_config_tvalid;
endmodule

