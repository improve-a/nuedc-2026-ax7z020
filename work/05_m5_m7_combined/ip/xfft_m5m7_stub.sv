(* black_box = "true" *) module xfft_m5m7 (
    input  wire aclk,
    input  wire aresetn,
    input  wire [7:0] s_axis_config_tdata,
    input  wire s_axis_config_tvalid,
    output wire s_axis_config_tready,
    input  wire [47:0] s_axis_data_tdata,
    input  wire s_axis_data_tvalid,
    output wire s_axis_data_tready,
    input  wire s_axis_data_tlast,
    output wire [47:0] m_axis_data_tdata,
    output wire [7:0] m_axis_data_tuser,
    output wire m_axis_data_tvalid,
    input  wire m_axis_data_tready,
    output wire m_axis_data_tlast,
    output wire event_frame_started,
    output wire event_tlast_unexpected,
    output wire event_tlast_missing,
    output wire event_status_channel_halt,
    output wire event_data_in_channel_halt,
    output wire event_data_out_channel_halt
);
endmodule

