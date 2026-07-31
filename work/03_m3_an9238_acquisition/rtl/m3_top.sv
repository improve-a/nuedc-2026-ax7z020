`timescale 1ns/1ps

module m3_top #(
    parameter integer C_S_AXI_DATA_WIDTH=32,
    parameter integer C_S_AXI_ADDR_WIDTH=16,
    parameter integer MAX_SAMPLES=8192,
    parameter integer FIFO_DEPTH=8192,
    parameter integer M4_EXTERNAL_ENABLE=0
) (
    (* X_INTERFACE_INFO="xilinx.com:signal:clock:1.0 S_AXI_ACLK CLK",
       X_INTERFACE_PARAMETER="ASSOCIATED_BUSIF S_AXI:S_AXIS_M1:M_AXIS, ASSOCIATED_RESET S_AXI_ARESETN, FREQ_HZ 50000000" *)
    input logic S_AXI_ACLK,
    (* X_INTERFACE_INFO="xilinx.com:signal:reset:1.0 S_AXI_ARESETN RST",
       X_INTERFACE_PARAMETER="POLARITY ACTIVE_LOW" *)
    input logic S_AXI_ARESETN,
    input logic [C_S_AXI_ADDR_WIDTH-1:0] S_AXI_AWADDR,input logic [2:0] S_AXI_AWPROT,input logic S_AXI_AWVALID,output logic S_AXI_AWREADY,
    input logic [C_S_AXI_DATA_WIDTH-1:0] S_AXI_WDATA,input logic [(C_S_AXI_DATA_WIDTH/8)-1:0] S_AXI_WSTRB,input logic S_AXI_WVALID,output logic S_AXI_WREADY,
    output logic [1:0] S_AXI_BRESP,output logic S_AXI_BVALID,input logic S_AXI_BREADY,
    input logic [C_S_AXI_ADDR_WIDTH-1:0] S_AXI_ARADDR,input logic [2:0] S_AXI_ARPROT,input logic S_AXI_ARVALID,output logic S_AXI_ARREADY,
    output logic [C_S_AXI_DATA_WIDTH-1:0] S_AXI_RDATA,output logic [1:0] S_AXI_RRESP,output logic S_AXI_RVALID,input logic S_AXI_RREADY,

    input logic [31:0] S_AXIS_M1_TDATA,input logic [3:0] S_AXIS_M1_TKEEP,input logic S_AXIS_M1_TVALID,
    output logic S_AXIS_M1_TREADY,input logic S_AXIS_M1_TLAST,
    output logic [31:0] M_AXIS_TDATA,output logic [3:0] M_AXIS_TKEEP,output logic M_AXIS_TVALID,
    input logic M_AXIS_TREADY,output logic M_AXIS_TLAST,

    output logic [15:0] M_AXIS_M4_TDATA,output logic M_AXIS_M4_TVALID,input logic M_AXIS_M4_TREADY,
    output logic [63:0] M_AXIS_M4_SAMPLE_INDEX,output logic [1:0] M_AXIS_M4_SOURCE_ID,
    output logic [31:0] M_AXIS_M4_M3_CONFIG_VERSION,
    input logic [31:0] S_AXIS_M4_PACKET_TDATA,input logic [3:0] S_AXIS_M4_PACKET_TKEEP,
    input logic S_AXIS_M4_PACKET_TVALID,output logic S_AXIS_M4_PACKET_TREADY,input logic S_AXIS_M4_PACKET_TLAST,
    input logic m4_packetizer_busy_i,input logic m4_packetizer_done_i,input logic m4_packetizer_fatal_i,
    input logic [7:0] m4_packetizer_error_i,input logic [$clog2(MAX_SAMPLES+1)-1:0] m4_samples_sent_i,
    output logic m4_capture_start_o,output logic m4_capture_abort_o,output logic m4_soft_reset_o,
    output logic [$clog2(MAX_SAMPLES+1)-1:0] m4_requested_samples_o,output logic m4_producer_active_o,
    output logic m4_producer_done_o,output logic m4_producer_fatal_o,

    input logic m1_busy_i,input logic dma_active_i,
    input logic [11:0] adc_ad1_data_i,
    output logic adc_ad1_clk_o,
    output logic [13:0] dac1_data_o,
    output logic dac1_clk_o,
    output logic dac1_wrt_o,
    output logic [13:0] dac2_data_o,
    output logic dac2_clk_o,
    output logic dac2_wrt_o,
    output logic m3_irq_o,
    output logic dbg_mmcm_locked_o,
    output logic dbg_busy_o
);
    localparam integer COUNT_W=$clog2(MAX_SAMPLES+1);
    localparam integer FIFO_COUNT_W=$clog2(FIFO_DEPTH+1);
    localparam integer SNAP_W=470+3*COUNT_W;
    logic adc_clk,mmcm_locked,adc_rst,adc_lock_rst,soft_reset_adc;
    logic [7:0] soft_reset_count_q;
    logic soft_reset_active;
    logic shadow_format,shadow_dma;logic [1:0] shadow_source;logic [31:0] shadow_count,shadow_discard;
    logic [11:0] shadow_fixed;logic [30:0] shadow_prbs;
    logic cmd_commit,cmd_start,cmd_abort,cmd_soft_reset,cmd_snapshot;
    logic [2:0] shadow_dac_mode;logic [13:0] shadow_dac_fixed,shadow_dac_low,shadow_dac_high;
    logic [31:0] shadow_dac_half;logic [13:0] shadow_dac_ramp_min,shadow_dac_ramp_max,shadow_dac_ramp_step;
    logic [31:0] shadow_dac_ramp_div;logic [13:0] shadow_dac_sine_amp;logic [31:0] shadow_dac_phase_step;
    logic cmd_dac_commit,cmd_dac_start,cmd_dac_stop,cmd_dac_force_mid;
    logic [31:0] fatal_status,error_count;logic [7:0] last_error_code;
    logic snapshot_valid,snapshot_busy;logic [SNAP_W-1:0] snapshot_data;
    logic [SNAP_W-1:0] adc_snapshot_data;

    logic cap_start_adc,cap_abort_adc,pkt_start_axi,pkt_abort_axi;
    logic [1:0] active_source_adc,active_source_axi;logic active_format_adc,active_format_axi;
    logic [31:0] active_count_adc,active_count_axi,active_discard_adc;logic [11:0] active_fixed_adc;
    logic [30:0] active_prbs_adc;logic active_dma_axi,config_valid,commit_pending;
    logic [31:0] active_version;logic producer_active_adc,producer_done_adc,capture_fatal_adc;
    logic producer_active_axi,producer_done_axi,capture_fatal_axi;logic [2:0] controller_errors;logic [7:0] controller_error_code;

    logic fifo_wr_en,fifo_full,fifo_almost_full,fifo_overflow,fifo_wr_busy;
    logic [15:0] fifo_wr_data,fifo_rd_data,formatted_sample;
    logic [FIFO_COUNT_W-1:0] fifo_wr_count,fifo_rd_count;
    logic fifo_rd_en,fifo_empty,fifo_data_valid,fifo_underflow,fifo_rd_busy;
    logic [65:0] meta_wr_data,meta_rd_data;
    logic meta_full,meta_almost_full,meta_overflow,meta_wr_busy,meta_empty,meta_data_valid,meta_underflow,meta_rd_busy;
    logic [FIFO_COUNT_W-1:0] meta_wr_count,meta_rd_count;
    logic [COUNT_W-1:0] samples_seen_adc,samples_enqueued_adc,samples_dropped_adc;
    logic [31:0] otr_count_adc;logic [63:0] first_error_adc,sample_counter_adc,capture_start_adc,capture_end_adc;
    logic [FIFO_COUNT_W-1:0] fifo_hwm_adc;logic [31:0] fifo_overflow_count_adc;

    logic [31:0] adc_axis_tdata;logic [3:0] adc_axis_tkeep;logic adc_axis_tvalid,adc_axis_tready,adc_axis_tlast;
    logic [31:0] legacy_axis_tdata;logic [3:0] legacy_axis_tkeep;logic legacy_axis_tvalid,legacy_axis_tready,legacy_axis_tlast;
    logic legacy_packetizer_busy,legacy_packetizer_done,legacy_packetizer_fatal;logic [7:0] legacy_packetizer_error;
    logic [COUNT_W-1:0] legacy_samples_sent;
    logic legacy_fifo_ready;
    logic packetizer_busy,packetizer_done,packetizer_fatal;logic [7:0] packetizer_error;
    logic [COUNT_W-1:0] samples_sent_axi;logic mux_select,mux_packet_active,mux_reject;
    logic [31:0] packet_sequence_q,fifo_read_count_q;
    logic [31:0] error_events;logic [7:0] error_code;
    logic capture_fatal_prev_q,packetizer_fatal_prev_q,mux_reject_prev_q;
    logic [31:0] status_word;

    logic dac_commit_adc,dac_start_adc,dac_stop_adc,dac_force_mid_adc,dac_cdc_busy_axi,dac_cdc_busy_reject_axi;
    logic [2:0] dac_cfg_mode_adc;logic [13:0] dac_cfg_fixed_adc,dac_cfg_low_adc,dac_cfg_high_adc;
    logic [31:0] dac_cfg_half_adc;logic [13:0] dac_cfg_ramp_min_adc,dac_cfg_ramp_max_adc,dac_cfg_ramp_step_adc;
    logic [31:0] dac_cfg_ramp_div_adc;logic [13:0] dac_cfg_sine_amp_adc;logic [31:0] dac_cfg_phase_step_adc;
    logic [13:0] dac_source_code,dac_active_code,dac_active_fixed,dac_active_low,dac_active_high;
    logic [2:0] dac_active_mode;logic dac_running,dac_dynamic_active,dac_init_done,dac_safe_mid;
    logic [31:0] dac_config_version,dac_update_counter,dac_error_status;
    logic dac_config_accept,dac_config_reject,dac_error_adc,dac_error_axi;
    logic [7:0] dac_error_code_adc,dac_error_code_axi;

    adc_clocking u_clocking(.ref_clk_i(S_AXI_ACLK),.reset_i(!S_AXI_ARESETN),
        .adc_capture_clk_o(adc_clk),.adc_forward_clk_o(adc_ad1_clk_o),.locked_o(mmcm_locked));
    assign soft_reset_active=(soft_reset_count_q!=0);
    always_ff @(posedge S_AXI_ACLK) begin
        if(!S_AXI_ARESETN)soft_reset_count_q<=0;
        else if(cmd_soft_reset)soft_reset_count_q<=8'd32;
        else if(soft_reset_count_q!=0)soft_reset_count_q<=soft_reset_count_q-1'b1;
    end
    // MMCM LOCKED is the sole asynchronous assertion source. The AXI reset
    // resets the MMCM, while the software reset level crosses synchronously;
    // this avoids a multi-input LUT driving asynchronous reset pins.
    adc_reset_sync u_adc_reset(.clk_i(adc_clk),.lock_i(mmcm_locked),.reset_o(adc_lock_rst));
    xpm_cdc_single #(.DEST_SYNC_FF(2),.INIT_SYNC_FF(1),.SIM_ASSERT_CHK(0),.SRC_INPUT_REG(1)) u_soft_reset_cdc(
        .src_clk(S_AXI_ACLK),.src_in(soft_reset_active),.dest_clk(adc_clk),.dest_out(soft_reset_adc));
    assign adc_rst=adc_lock_rst||soft_reset_adc;

    an9767_ctrl_cdc u_dac_ctrl_cdc(
        .axi_clk_i(S_AXI_ACLK),.axi_rst_i(!S_AXI_ARESETN),.dac_clk_i(adc_clk),.dac_rst_i(adc_rst),
        .command_commit_i(cmd_dac_commit),.command_start_i(cmd_dac_start),.command_stop_i(cmd_dac_stop),
        .command_force_mid_i(cmd_dac_force_mid),.shadow_mode_i(shadow_dac_mode),.shadow_fixed_code_i(shadow_dac_fixed),
        .shadow_low_code_i(shadow_dac_low),.shadow_high_code_i(shadow_dac_high),.shadow_half_period_i(shadow_dac_half),
        .shadow_ramp_min_i(shadow_dac_ramp_min),.shadow_ramp_max_i(shadow_dac_ramp_max),
        .shadow_ramp_step_i(shadow_dac_ramp_step),.shadow_ramp_divider_i(shadow_dac_ramp_div),
        .shadow_sine_amplitude_i(shadow_dac_sine_amp),.shadow_phase_step_i(shadow_dac_phase_step),
        .dac_config_commit_o(dac_commit_adc),.dac_start_o(dac_start_adc),.dac_stop_o(dac_stop_adc),
        .dac_force_mid_o(dac_force_mid_adc),.dac_mode_o(dac_cfg_mode_adc),.dac_fixed_code_o(dac_cfg_fixed_adc),
        .dac_low_code_o(dac_cfg_low_adc),.dac_high_code_o(dac_cfg_high_adc),.dac_half_period_o(dac_cfg_half_adc),
        .dac_ramp_min_o(dac_cfg_ramp_min_adc),.dac_ramp_max_o(dac_cfg_ramp_max_adc),
        .dac_ramp_step_o(dac_cfg_ramp_step_adc),.dac_ramp_divider_o(dac_cfg_ramp_div_adc),
        .dac_sine_amplitude_o(dac_cfg_sine_amp_adc),.dac_phase_step_o(dac_cfg_phase_step_adc),
        .axi_commit_busy_o(dac_cdc_busy_axi),.axi_commit_busy_reject_o(dac_cdc_busy_reject_axi));

    an9767_test_source u_dac_source(
        .clk_i(adc_clk),.rst_i(adc_rst),.init_done_i(dac_init_done),.config_commit_i(dac_commit_adc),
        .config_mode_i(dac_cfg_mode_adc),.config_fixed_code_i(dac_cfg_fixed_adc),.config_low_code_i(dac_cfg_low_adc),
        .config_high_code_i(dac_cfg_high_adc),.config_half_period_i(dac_cfg_half_adc),
        .config_ramp_min_i(dac_cfg_ramp_min_adc),.config_ramp_max_i(dac_cfg_ramp_max_adc),
        .config_ramp_step_i(dac_cfg_ramp_step_adc),.config_ramp_divider_i(dac_cfg_ramp_div_adc),
        .config_sine_amplitude_i(dac_cfg_sine_amp_adc),.config_phase_step_i(dac_cfg_phase_step_adc),
        .start_i(dac_start_adc),.stop_i(dac_stop_adc),.force_mid_i(dac_force_mid_adc),
        .sample_code_o(dac_source_code),.running_o(dac_running),.dynamic_active_o(dac_dynamic_active),
        .active_mode_o(dac_active_mode),.active_fixed_code_o(dac_active_fixed),.active_low_code_o(dac_active_low),
        .active_high_code_o(dac_active_high),.config_version_o(dac_config_version),.update_counter_o(dac_update_counter),
        .error_status_o(dac_error_status),.config_accept_o(dac_config_accept),.config_reject_o(dac_config_reject),
        .error_event_o(dac_error_adc),.error_code_o(dac_error_code_adc));

    an9767_dac1_interface u_dac_interface(
        .dac_clk_i(adc_clk),.dac_rst_i(adc_rst),.source_code_i(dac_source_code),.dynamic_active_i(dac_dynamic_active),
        .dac1_data_o(dac1_data_o),.dac1_clk_o(dac1_clk_o),.dac1_wrt_o(dac1_wrt_o),
        .dac2_data_o(dac2_data_o),.dac2_clk_o(dac2_clk_o),.dac2_wrt_o(dac2_wrt_o),
        .init_done_o(dac_init_done),.safe_mid_active_o(dac_safe_mid),.active_code_o(dac_active_code));

    xpm_cdc_array_single #(.DEST_SYNC_FF(2),.INIT_SYNC_FF(1),.SIM_ASSERT_CHK(0),.SRC_INPUT_REG(1),.WIDTH(8)) u_dac_error_code_cdc(
        .src_clk(adc_clk),.src_in(dac_error_code_adc),.dest_clk(S_AXI_ACLK),.dest_out(dac_error_code_axi));
    xpm_cdc_pulse #(.DEST_SYNC_FF(3),.INIT_SYNC_FF(1),.REG_OUTPUT(1),.RST_USED(1),.SIM_ASSERT_CHK(0)) u_dac_error_event_cdc(
        .src_clk(adc_clk),.src_pulse(dac_error_adc),.dest_clk(S_AXI_ACLK),.src_rst(adc_rst),
        .dest_rst(!S_AXI_ARESETN),.dest_pulse(dac_error_axi));

    m3_capture_controller u_controller(
        .axi_clk(S_AXI_ACLK),.axi_rst(!S_AXI_ARESETN),.adc_clk(adc_clk),.adc_rst(adc_rst),
        .command_commit_i(cmd_commit),.command_start_i(cmd_start),.command_stop_abort_i(cmd_abort),.command_soft_reset_i(cmd_soft_reset),
        .shadow_source_mode_i(shadow_source),.shadow_capture_format_i(shadow_format),.shadow_sample_count_i(shadow_count),
        .shadow_discard_count_i(shadow_discard),.shadow_fixed_code_i(shadow_fixed),.shadow_prbs_seed_i(shadow_prbs),.shadow_dma_source_i(shadow_dma),
        .producer_active_adc_i(producer_active_adc),.producer_done_adc_i(producer_done_adc),.fatal_adc_i(capture_fatal_adc),
        .packetizer_busy_axi_i(packetizer_busy),
        .capture_start_adc_o(cap_start_adc),.capture_abort_adc_o(cap_abort_adc),.active_source_mode_adc_o(active_source_adc),
        .active_capture_format_adc_o(active_format_adc),.active_sample_count_adc_o(active_count_adc),
        .active_discard_count_adc_o(active_discard_adc),.active_fixed_code_adc_o(active_fixed_adc),.active_prbs_seed_adc_o(active_prbs_adc),
        .packetizer_start_axi_o(pkt_start_axi),.packetizer_abort_axi_o(pkt_abort_axi),.active_config_version_axi_o(active_version),
        .active_source_mode_axi_o(active_source_axi),.active_capture_format_axi_o(active_format_axi),.active_sample_count_axi_o(active_count_axi),
        .active_dma_source_axi_o(active_dma_axi),.config_valid_axi_o(config_valid),.commit_pending_axi_o(commit_pending),
        .producer_active_axi_o(producer_active_axi),.producer_done_axi_o(producer_done_axi),.fatal_adc_axi_o(capture_fatal_axi),
        .error_events_axi_o(controller_errors),.error_code_axi_o(controller_error_code));

    adc_input_capture #(.MAX_SAMPLES(MAX_SAMPLES)) u_capture(
        .adc_clk(adc_clk),.adc_rst(adc_rst),.start_i(cap_start_adc),.abort_i(cap_abort_adc),
        .source_mode_i(active_source_adc),.requested_samples_i(active_count_adc[COUNT_W-1:0]),
        .discard_count_i(active_discard_adc[COUNT_W-1:0]),.fixed_code_i(active_fixed_adc),.prbs_seed_i(active_prbs_adc),
        .external_data_i(adc_ad1_data_i),.external_otr_i(1'b0),.fifo_full_i(fifo_full||meta_full),.fifo_overflow_i(fifo_overflow||meta_overflow),.fifo_wr_rst_busy_i(fifo_wr_busy||meta_wr_busy),
        .fifo_wr_en_o(fifo_wr_en),.fifo_wr_data_o(fifo_wr_data),.producer_active_o(producer_active_adc),.producer_done_o(producer_done_adc),
        .fatal_o(capture_fatal_adc),.error_code_o(),.samples_seen_o(samples_seen_adc),.samples_enqueued_o(samples_enqueued_adc),
        .samples_dropped_o(samples_dropped_adc),.otr_count_o(otr_count_adc),.first_error_sample_o(first_error_adc),
        .sample_counter_o(sample_counter_adc),.capture_start_counter_o(capture_start_adc),.capture_end_counter_o(capture_end_adc));

    adc_async_fifo #(.DEPTH(FIFO_DEPTH)) u_fifo(
        .rst_i(!S_AXI_ARESETN||soft_reset_active||!mmcm_locked),.wr_clk(adc_clk),.wr_en_i(fifo_wr_en),.wr_data_i(fifo_wr_data),
        .full_o(fifo_full),.almost_full_o(fifo_almost_full),.overflow_o(fifo_overflow),.wr_rst_busy_o(fifo_wr_busy),.wr_data_count_o(fifo_wr_count),
        .rd_clk(S_AXI_ACLK),.rd_en_i(fifo_rd_en),.rd_data_o(fifo_rd_data),.empty_o(fifo_empty),.rd_data_valid_o(fifo_data_valid),
        .underflow_o(fifo_underflow),.rd_rst_busy_o(fifo_rd_busy),.rd_data_count_o(fifo_rd_count));

    assign meta_wr_data={sample_counter_adc-64'd1,active_source_adc};
    adc_async_fifo #(.DATA_WIDTH(66),.DEPTH(FIFO_DEPTH)) u_meta_fifo(
        .rst_i(!S_AXI_ARESETN||soft_reset_active||!mmcm_locked),.wr_clk(adc_clk),.wr_en_i(fifo_wr_en),.wr_data_i(meta_wr_data),
        .full_o(meta_full),.almost_full_o(meta_almost_full),.overflow_o(meta_overflow),.wr_rst_busy_o(meta_wr_busy),.wr_data_count_o(meta_wr_count),
        .rd_clk(S_AXI_ACLK),.rd_en_i(fifo_rd_en),.rd_data_o(meta_rd_data),.empty_o(meta_empty),.rd_data_valid_o(meta_data_valid),
        .underflow_o(meta_underflow),.rd_rst_busy_o(meta_rd_busy),.rd_data_count_o(meta_rd_count));

    sample_format u_format(.sample_i(fifo_rd_data),.format_signed_i(active_format_axi),.sample_o(formatted_sample));
    adc_debug_packetizer #(.MAX_SAMPLES(MAX_SAMPLES)) u_legacy_packetizer(
        .clk(S_AXI_ACLK),.rst(!S_AXI_ARESETN||soft_reset_active),.start_i(pkt_start_axi),.abort_i(pkt_abort_axi),
        .requested_samples_i(active_count_axi[COUNT_W-1:0]),.producer_active_i(producer_active_axi),.producer_done_i(producer_done_axi),
        .fatal_in_i(capture_fatal_axi),.fifo_sample_valid_i(!fifo_empty&&fifo_data_valid),.fifo_sample_data_i(formatted_sample),
        .fifo_sample_ready_o(legacy_fifo_ready),.m_axis_tdata(legacy_axis_tdata),.m_axis_tkeep(legacy_axis_tkeep),.m_axis_tvalid(legacy_axis_tvalid),
        .m_axis_tready(legacy_axis_tready),.m_axis_tlast(legacy_axis_tlast),.busy_o(legacy_packetizer_busy),.done_o(legacy_packetizer_done),
        .fatal_o(legacy_packetizer_fatal),.error_code_o(legacy_packetizer_error),.samples_sent_o(legacy_samples_sent));

    assign M_AXIS_M4_TDATA=formatted_sample;
    assign M_AXIS_M4_TVALID=!fifo_empty&&fifo_data_valid&&!meta_empty&&meta_data_valid;
    assign M_AXIS_M4_SAMPLE_INDEX=meta_rd_data[65:2];
    assign M_AXIS_M4_SOURCE_ID=meta_rd_data[1:0];
    assign M_AXIS_M4_M3_CONFIG_VERSION=active_version;
    assign fifo_rd_en=M4_EXTERNAL_ENABLE ? (M_AXIS_M4_TVALID&&M_AXIS_M4_TREADY) : legacy_fifo_ready;
    assign packetizer_busy=M4_EXTERNAL_ENABLE ? m4_packetizer_busy_i : legacy_packetizer_busy;
    assign packetizer_done=M4_EXTERNAL_ENABLE ? m4_packetizer_done_i : legacy_packetizer_done;
    assign packetizer_fatal=M4_EXTERNAL_ENABLE ? m4_packetizer_fatal_i : legacy_packetizer_fatal;
    assign packetizer_error=M4_EXTERNAL_ENABLE ? m4_packetizer_error_i : legacy_packetizer_error;
    assign samples_sent_axi=M4_EXTERNAL_ENABLE ? m4_samples_sent_i : legacy_samples_sent;
    assign adc_axis_tdata=M4_EXTERNAL_ENABLE ? S_AXIS_M4_PACKET_TDATA : legacy_axis_tdata;
    assign adc_axis_tkeep=M4_EXTERNAL_ENABLE ? S_AXIS_M4_PACKET_TKEEP : legacy_axis_tkeep;
    assign adc_axis_tvalid=M4_EXTERNAL_ENABLE ? S_AXIS_M4_PACKET_TVALID : legacy_axis_tvalid;
    assign adc_axis_tlast=M4_EXTERNAL_ENABLE ? S_AXIS_M4_PACKET_TLAST : legacy_axis_tlast;
    assign S_AXIS_M4_PACKET_TREADY=M4_EXTERNAL_ENABLE ? adc_axis_tready : 1'b0;
    assign legacy_axis_tready=M4_EXTERNAL_ENABLE ? 1'b0 : adc_axis_tready;

    assign m4_capture_start_o=pkt_start_axi;
    assign m4_capture_abort_o=pkt_abort_axi;
    assign m4_soft_reset_o=soft_reset_active;
    assign m4_requested_samples_o=active_count_axi[COUNT_W-1:0];
    assign m4_producer_active_o=producer_active_axi;
    assign m4_producer_done_o=producer_done_axi;
    assign m4_producer_fatal_o=capture_fatal_axi;

    m3_dma_source_mux u_mux(
        .clk(S_AXI_ACLK),.rst(!S_AXI_ARESETN),.select_req_i(active_dma_axi),.m1_idle_i(!m1_busy_i),
        .adc_idle_i(!packetizer_busy&&!producer_active_axi),.dma_active_i(dma_active_i),
        .s0_tdata_i(S_AXIS_M1_TDATA),.s0_tkeep_i(S_AXIS_M1_TKEEP),.s0_tvalid_i(S_AXIS_M1_TVALID),.s0_tready_o(S_AXIS_M1_TREADY),.s0_tlast_i(S_AXIS_M1_TLAST),
        .s1_tdata_i(adc_axis_tdata),.s1_tkeep_i(adc_axis_tkeep),.s1_tvalid_i(adc_axis_tvalid),.s1_tready_o(adc_axis_tready),.s1_tlast_i(adc_axis_tlast),
        .m_tdata_o(M_AXIS_TDATA),.m_tkeep_o(M_AXIS_TKEEP),.m_tvalid_o(M_AXIS_TVALID),.m_tready_i(M_AXIS_TREADY),.m_tlast_o(M_AXIS_TLAST),
        .active_select_o(mux_select),.packet_active_o(mux_packet_active),.switch_reject_o(mux_reject));

    always_ff @(posedge adc_clk) begin
        if(adc_rst)begin fifo_hwm_adc<=0;fifo_overflow_count_adc<=0;end
        else begin
            if(fifo_wr_count>fifo_hwm_adc)fifo_hwm_adc<=fifo_wr_count;
            if(fifo_overflow)fifo_overflow_count_adc<=fifo_overflow_count_adc+1'b1;
        end
    end
    always_ff @(posedge S_AXI_ACLK) begin
        if(!S_AXI_ARESETN||soft_reset_active)begin packet_sequence_q<=0;fifo_read_count_q<=0;end
        else begin
            if(packetizer_done)packet_sequence_q<=packet_sequence_q+1'b1;
            if(fifo_rd_en&&!fifo_empty&&fifo_data_valid)fifo_read_count_q<=fifo_read_count_q+1'b1;
        end
    end

    assign adc_snapshot_data={dac_update_counter,dac_config_version,dac_error_status,dac_active_code,dac_active_mode,
        dac_dynamic_active,dac_running,dac_safe_mid,dac_init_done,5'd0,samples_seen_adc,samples_enqueued_adc,samples_dropped_adc,
        fifo_wr_count,fifo_hwm_adc,fifo_overflow_count_adc,otr_count_adc,first_error_adc,
        sample_counter_adc,capture_start_adc,capture_end_adc};
    cdc_snapshot #(.WIDTH(SNAP_W)) u_snapshot(.src_clk(adc_clk),.src_rst(adc_rst),.src_data_i(adc_snapshot_data),
        .dst_clk(S_AXI_ACLK),.dst_rst(!S_AXI_ARESETN),.dst_request_i(cmd_snapshot),.dst_busy_o(snapshot_busy),
        .dst_valid_o(snapshot_valid),.dst_data_o(snapshot_data));

    always_ff @(posedge S_AXI_ACLK) begin
        if(!S_AXI_ARESETN)begin capture_fatal_prev_q<=0;packetizer_fatal_prev_q<=0;mux_reject_prev_q<=0;end
        else begin capture_fatal_prev_q<=capture_fatal_axi;packetizer_fatal_prev_q<=packetizer_fatal;mux_reject_prev_q<=mux_reject;end
    end
    always_comb begin
        error_events=0;error_events[2:0]=controller_errors;
        error_events[3]=capture_fatal_axi&&!capture_fatal_prev_q;
        error_events[4]=packetizer_fatal&&!packetizer_fatal_prev_q;
        error_events[5]=mux_reject&&!mux_reject_prev_q;
        error_events[6]=dac_error_axi;
        error_events[7]=dac_cdc_busy_reject_axi;
        if(controller_errors!=0)error_code=controller_error_code;
        else if(dac_error_axi)error_code=dac_error_code_axi;
        else if(dac_cdc_busy_reject_axi)error_code=m3_pkg::ERR_DAC_CDC_BUSY;
        else if(packetizer_fatal&&!packetizer_fatal_prev_q)error_code=packetizer_error;
        else if(capture_fatal_axi&&!capture_fatal_prev_q)error_code=m3_pkg::ERR_EXTERNAL_FATAL;
        else if(mux_reject&&!mux_reject_prev_q)error_code=m3_pkg::ERR_COMMIT_ACTIVE;
        else error_code=m3_pkg::ERR_NONE;
    end
    assign status_word={19'd0,soft_reset_active,capture_fatal_axi,packetizer_fatal,mux_select,commit_pending,config_valid,
                        fifo_rd_busy,fifo_wr_busy,mmcm_locked,producer_done_axi,producer_active_axi,packetizer_busy,
                        (!packetizer_busy&&!producer_active_axi)};

    m3_ctrl_regs u_regs(
        .shadow_source_mode_o(shadow_source),.shadow_capture_format_o(shadow_format),.shadow_sample_count_o(shadow_count),
        .shadow_discard_count_o(shadow_discard),.shadow_fixed_code_o(shadow_fixed),.shadow_prbs_seed_o(shadow_prbs),.shadow_dma_source_o(shadow_dma),
        .command_commit_o(cmd_commit),.command_start_o(cmd_start),.command_stop_abort_o(cmd_abort),.command_soft_reset_o(cmd_soft_reset),
        .command_snapshot_o(cmd_snapshot),.shadow_dac_mode_o(shadow_dac_mode),.shadow_dac_fixed_code_o(shadow_dac_fixed),
        .shadow_dac_low_code_o(shadow_dac_low),.shadow_dac_high_code_o(shadow_dac_high),.shadow_dac_half_period_o(shadow_dac_half),
        .shadow_dac_ramp_min_o(shadow_dac_ramp_min),.shadow_dac_ramp_max_o(shadow_dac_ramp_max),
        .shadow_dac_ramp_step_o(shadow_dac_ramp_step),.shadow_dac_ramp_divider_o(shadow_dac_ramp_div),
        .shadow_dac_sine_amplitude_o(shadow_dac_sine_amp),.shadow_dac_phase_step_o(shadow_dac_phase_step),
        .command_dac_commit_o(cmd_dac_commit),.command_dac_start_o(cmd_dac_start),.command_dac_stop_o(cmd_dac_stop),
        .command_dac_force_mid_o(cmd_dac_force_mid),.snapshot_capture_i(snapshot_valid),.error_events_i(error_events),.error_code_i(error_code),
        .fatal_status_o(fatal_status),.error_count_o(error_count),.last_error_code_o(last_error_code),.status_i(status_word),
        .active_config_version_i(active_version),.active_source_mode_i(active_source_axi),.active_capture_format_i(active_format_axi),
        .active_sample_count_i(active_count_axi),.active_dma_source_i(active_dma_axi),.packet_sequence_i(packet_sequence_q),
        .samples_seen_i({{(32-COUNT_W){1'b0}},snapshot_data[347+3*COUNT_W:348+2*COUNT_W]}),
        .samples_enqueued_i({{(32-COUNT_W){1'b0}},snapshot_data[347+2*COUNT_W:348+COUNT_W]}),
        .samples_sent_i({{(32-COUNT_W){1'b0}},samples_sent_axi}),
        .samples_dropped_i({{(32-COUNT_W){1'b0}},snapshot_data[347+COUNT_W:348]}),
        .fifo_level_i({{(32-FIFO_COUNT_W){1'b0}},fifo_rd_count}),.fifo_high_watermark_i({{(32-FIFO_COUNT_W){1'b0}},snapshot_data[333:320]}),
        .fifo_write_count_i({{(32-FIFO_COUNT_W){1'b0}},snapshot_data[347:334]}),.fifo_read_count_i(fifo_read_count_q),
        .fifo_overflow_count_i(snapshot_data[319:288]),.otr_count_i(snapshot_data[287:256]),
        .first_error_sample_i(snapshot_data[255:192]),.sample_counter_i(snapshot_data[191:128]),
        .capture_start_counter_i(snapshot_data[127:64]),.capture_end_counter_i(snapshot_data[63:0]),
        .dac_status_i({dac_cdc_busy_axi,snapshot_data[356+3*COUNT_W],snapshot_data[355+3*COUNT_W],snapshot_data[354+3*COUNT_W],snapshot_data[353+3*COUNT_W]}),
        .dac_active_mode_i(snapshot_data[359+3*COUNT_W:357+3*COUNT_W]),.dac_active_code_i(snapshot_data[373+3*COUNT_W:360+3*COUNT_W]),
        .dac_config_version_i(snapshot_data[437+3*COUNT_W:406+3*COUNT_W]),.dac_update_counter_i(snapshot_data[469+3*COUNT_W:438+3*COUNT_W]),
        .dac_error_status_i(snapshot_data[405+3*COUNT_W:374+3*COUNT_W]),
        .S_AXI_ACLK(S_AXI_ACLK),.S_AXI_ARESETN(S_AXI_ARESETN),.S_AXI_AWADDR(S_AXI_AWADDR),.S_AXI_AWPROT(S_AXI_AWPROT),
        .S_AXI_AWVALID(S_AXI_AWVALID),.S_AXI_AWREADY(S_AXI_AWREADY),.S_AXI_WDATA(S_AXI_WDATA),.S_AXI_WSTRB(S_AXI_WSTRB),
        .S_AXI_WVALID(S_AXI_WVALID),.S_AXI_WREADY(S_AXI_WREADY),.S_AXI_BRESP(S_AXI_BRESP),.S_AXI_BVALID(S_AXI_BVALID),.S_AXI_BREADY(S_AXI_BREADY),
        .S_AXI_ARADDR(S_AXI_ARADDR),.S_AXI_ARPROT(S_AXI_ARPROT),.S_AXI_ARVALID(S_AXI_ARVALID),.S_AXI_ARREADY(S_AXI_ARREADY),
        .S_AXI_RDATA(S_AXI_RDATA),.S_AXI_RRESP(S_AXI_RRESP),.S_AXI_RVALID(S_AXI_RVALID),.S_AXI_RREADY(S_AXI_RREADY));

    assign m3_irq_o=packetizer_done||dac_error_axi||dac_cdc_busy_reject_axi||(|fatal_status);
    assign dbg_mmcm_locked_o=mmcm_locked;
    assign dbg_busy_o=packetizer_busy||producer_active_axi||commit_pending||snapshot_busy||dac_cdc_busy_axi||dac_running;
endmodule
