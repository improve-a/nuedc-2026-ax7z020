`timescale 1ns/1ps

module m4_stream_subsystem #(
    parameter integer C_S_AXI_DATA_WIDTH = 32,
    parameter integer C_S_AXI_ADDR_WIDTH = 16,
    parameter integer MAX_SAMPLES = 8192
) (
    input  wire S_AXI_ACLK,
    input  wire S_AXI_ARESETN,
    input  wire [C_S_AXI_ADDR_WIDTH-1:0] S_AXI_AWADDR,input wire [2:0] S_AXI_AWPROT,input wire S_AXI_AWVALID,output wire S_AXI_AWREADY,
    input  wire [C_S_AXI_DATA_WIDTH-1:0] S_AXI_WDATA,input wire [(C_S_AXI_DATA_WIDTH/8)-1:0] S_AXI_WSTRB,input wire S_AXI_WVALID,output wire S_AXI_WREADY,
    output wire [1:0] S_AXI_BRESP,output wire S_AXI_BVALID,input wire S_AXI_BREADY,
    input  wire [C_S_AXI_ADDR_WIDTH-1:0] S_AXI_ARADDR,input wire [2:0] S_AXI_ARPROT,input wire S_AXI_ARVALID,output wire S_AXI_ARREADY,
    output wire [C_S_AXI_DATA_WIDTH-1:0] S_AXI_RDATA,output wire [1:0] S_AXI_RRESP,output wire S_AXI_RVALID,input wire S_AXI_RREADY,

    input  wire signed [15:0] S_AXIS_CANONICAL_TDATA,
    input  wire [63:0] S_AXIS_CANONICAL_SAMPLE_INDEX,
    input  wire [1:0] S_AXIS_CANONICAL_SOURCE_ID,
    input  wire [31:0] S_AXIS_CANONICAL_M3_CONFIG_VERSION,
    input  wire S_AXIS_CANONICAL_TVALID,
    output wire S_AXIS_CANONICAL_TREADY,

    input  wire capture_start_i,
    input  wire capture_abort_i,
    input  wire soft_reset_i,
    input  wire [$clog2(MAX_SAMPLES+1)-1:0] requested_samples_i,
    input  wire producer_active_i,
    input  wire producer_done_i,
    input  wire producer_fatal_i,

    output wire [31:0] M_AXIS_PACKET_TDATA,
    output wire [3:0] M_AXIS_PACKET_TKEEP,
    output wire M_AXIS_PACKET_TVALID,
    input  wire M_AXIS_PACKET_TREADY,
    output wire M_AXIS_PACKET_TLAST,
    output wire packetizer_busy_o,
    output wire packetizer_done_o,
    output wire packetizer_fatal_o,
    output wire [7:0] packetizer_error_o,
    output wire [$clog2(MAX_SAMPLES+1)-1:0] samples_sent_o,
    output wire m4_irq_o
);
    wire local_reset_n = S_AXI_ARESETN && !soft_reset_i;
    wire [1:0] active_mode;
    wire [31:0] config_version;
    wire algorithm_clear, status_clear;
    wire pipe_s_ready, pipe_m_valid, pipe_m_ready;
    wire signed [17:0] pipe_m_data;
    wire [63:0] pipe_m_index;
    wire [1:0] pipe_m_source;
    wire [31:0] pipe_m3, pipe_m4;
    wire dc_unsettled, fir_unsettled, m4_unsettled, dc_overflow, sat_pos, sat_neg, pipeline_idle;
    wire debug_valid, debug_drop;
    wire signed [17:0] debug_data;
    wire [63:0] debug_index;
    wire canonical_valid = S_AXIS_CANONICAL_TVALID && packetizer_busy_o;
    assign S_AXIS_CANONICAL_TREADY = packetizer_busy_o && pipe_s_ready;
    wire input_fire = canonical_valid && pipe_s_ready;
    wire input_stall = canonical_valid && !pipe_s_ready;
    wire output_fire = pipe_m_valid && pipe_m_ready;
    wire subsystem_idle = pipeline_idle && !packetizer_busy_o && !M_AXIS_PACKET_TVALID;
    reg producer_fatal_q;
    wire producer_fatal_event = producer_fatal_i && !producer_fatal_q;
    always @(posedge S_AXI_ACLK) begin
        if (!local_reset_n) producer_fatal_q <= 1'b0;
        else producer_fatal_q <= producer_fatal_i;
    end

    m4_dsp_pipeline pipeline (
        .clk(S_AXI_ACLK), .rst_n(local_reset_n), .algorithm_state_clear(algorithm_clear),
        .status_clear(status_clear), .mode(active_mode),
        .input_stream_stopped(!producer_active_i && !S_AXIS_CANONICAL_TVALID),
        .s_valid(canonical_valid), .s_ready(pipe_s_ready), .s_data(S_AXIS_CANONICAL_TDATA),
        .s_sample_index(S_AXIS_CANONICAL_SAMPLE_INDEX), .s_source_id(S_AXIS_CANONICAL_SOURCE_ID),
        .s_m3_config_version(S_AXIS_CANONICAL_M3_CONFIG_VERSION), .s_m4_config_version(config_version),
        .m_valid(pipe_m_valid), .m_ready(pipe_m_ready), .m_data(pipe_m_data),
        .m_sample_index(pipe_m_index), .m_source_id(pipe_m_source),
        .m_m3_config_version(pipe_m3), .m_m4_config_version(pipe_m4),
        .m_dc_unsettled(dc_unsettled), .m_fir_unsettled(fir_unsettled),
        .m_m4_unsettled(m4_unsettled), .m_dc_state_overflow(dc_overflow),
        .m_output_sat_pos(sat_pos), .m_output_sat_neg(sat_neg), .m4_idle(pipeline_idle),
        .debug_valid(debug_valid), .debug_ready(1'b1), .debug_data(debug_data),
        .debug_sample_index(debug_index), .debug_drop_event(debug_drop)
    );

    m4_debug_packetizer #(.MAX_SAMPLES(MAX_SAMPLES)) packetizer (
        .clk(S_AXI_ACLK), .rst(!local_reset_n), .start_i(capture_start_i), .abort_i(capture_abort_i),
        .requested_samples_i(requested_samples_i), .producer_active_i(producer_active_i),
        .producer_done_i(producer_done_i), .fatal_in_i(producer_fatal_i), .drain_empty_i(pipeline_idle),
        .sample_valid_i(pipe_m_valid), .sample_data_i(pipe_m_data), .sample_ready_o(pipe_m_ready),
        .m_axis_tdata(M_AXIS_PACKET_TDATA), .m_axis_tkeep(M_AXIS_PACKET_TKEEP),
        .m_axis_tvalid(M_AXIS_PACKET_TVALID), .m_axis_tready(M_AXIS_PACKET_TREADY),
        .m_axis_tlast(M_AXIS_PACKET_TLAST), .busy_o(packetizer_busy_o), .done_o(packetizer_done_o),
        .fatal_o(packetizer_fatal_o), .error_code_o(packetizer_error_o), .samples_sent_o(samples_sent_o)
    );

    m4_ctrl_regs_axi regs (
        .S_AXI_ACLK(S_AXI_ACLK), .S_AXI_ARESETN(local_reset_n),
        .S_AXI_AWADDR(S_AXI_AWADDR), .S_AXI_AWPROT(S_AXI_AWPROT), .S_AXI_AWVALID(S_AXI_AWVALID), .S_AXI_AWREADY(S_AXI_AWREADY),
        .S_AXI_WDATA(S_AXI_WDATA), .S_AXI_WSTRB(S_AXI_WSTRB), .S_AXI_WVALID(S_AXI_WVALID), .S_AXI_WREADY(S_AXI_WREADY),
        .S_AXI_BRESP(S_AXI_BRESP), .S_AXI_BVALID(S_AXI_BVALID), .S_AXI_BREADY(S_AXI_BREADY),
        .S_AXI_ARADDR(S_AXI_ARADDR), .S_AXI_ARPROT(S_AXI_ARPROT), .S_AXI_ARVALID(S_AXI_ARVALID), .S_AXI_ARREADY(S_AXI_ARREADY),
        .S_AXI_RDATA(S_AXI_RDATA), .S_AXI_RRESP(S_AXI_RRESP), .S_AXI_RVALID(S_AXI_RVALID), .S_AXI_RREADY(S_AXI_RREADY),
        .m4_idle_i(subsystem_idle), .packetizer_busy_i(packetizer_busy_o), .pipeline_unsettled_i(m4_unsettled),
        .input_fire_i(input_fire), .input_stall_i(input_stall),
        .input_overflow_event_i(producer_fatal_event), .input_drop_event_i(producer_fatal_event),
        .output_fire_i(output_fire), .output_sat_pos_event_i(output_fire && sat_pos),
        .output_sat_neg_event_i(output_fire && sat_neg), .debug_drop_event_i(debug_drop),
        .active_mode_o(active_mode), .config_version_o(config_version),
        .algorithm_state_clear_o(algorithm_clear), .status_clear_o(status_clear), .irq_o(m4_irq_o)
    );
    wire unused_debug = ^{debug_valid,debug_data,debug_index,pipe_m_index,pipe_m_source,pipe_m3,pipe_m4,dc_unsettled,fir_unsettled,dc_overflow};
endmodule
