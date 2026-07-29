`timescale 1ns/1ps

module m3_ctrl_regs #(
    parameter integer C_S_AXI_DATA_WIDTH=32,
    parameter integer C_S_AXI_ADDR_WIDTH=16
) (
    output logic [1:0]  shadow_source_mode_o,
    output logic        shadow_capture_format_o,
    output logic [31:0] shadow_sample_count_o,
    output logic [31:0] shadow_discard_count_o,
    output logic [11:0] shadow_fixed_code_o,
    output logic [30:0] shadow_prbs_seed_o,
    output logic        shadow_dma_source_o,
    output logic        command_commit_o,
    output logic        command_start_o,
    output logic        command_stop_abort_o,
    output logic        command_soft_reset_o,
    output logic        command_snapshot_o,
    output logic [2:0]  shadow_dac_mode_o,
    output logic [13:0] shadow_dac_fixed_code_o,
    output logic [13:0] shadow_dac_low_code_o,
    output logic [13:0] shadow_dac_high_code_o,
    output logic [31:0] shadow_dac_half_period_o,
    output logic [13:0] shadow_dac_ramp_min_o,
    output logic [13:0] shadow_dac_ramp_max_o,
    output logic [13:0] shadow_dac_ramp_step_o,
    output logic [31:0] shadow_dac_ramp_divider_o,
    output logic [13:0] shadow_dac_sine_amplitude_o,
    output logic [31:0] shadow_dac_phase_step_o,
    output logic        command_dac_commit_o,
    output logic        command_dac_start_o,
    output logic        command_dac_stop_o,
    output logic        command_dac_force_mid_o,
    input  logic        snapshot_capture_i,

    input  logic [31:0] error_events_i,
    input  logic [7:0]  error_code_i,
    output logic [31:0] fatal_status_o,
    output logic [31:0] error_count_o,
    output logic [7:0]  last_error_code_o,

    input logic [31:0] status_i,
    input logic [31:0] active_config_version_i,
    input logic [1:0]  active_source_mode_i,
    input logic        active_capture_format_i,
    input logic [31:0] active_sample_count_i,
    input logic        active_dma_source_i,
    input logic [31:0] packet_sequence_i,
    input logic [31:0] samples_seen_i,
    input logic [31:0] samples_enqueued_i,
    input logic [31:0] samples_sent_i,
    input logic [31:0] samples_dropped_i,
    input logic [31:0] fifo_level_i,
    input logic [31:0] fifo_high_watermark_i,
    input logic [31:0] fifo_write_count_i,
    input logic [31:0] fifo_read_count_i,
    input logic [31:0] fifo_overflow_count_i,
    input logic [31:0] otr_count_i,
    input logic [63:0] first_error_sample_i,
    input logic [63:0] sample_counter_i,
    input logic [63:0] capture_start_counter_i,
    input logic [63:0] capture_end_counter_i,
    input logic [4:0]  dac_status_i,
    input logic [2:0]  dac_active_mode_i,
    input logic [13:0] dac_active_code_i,
    input logic [31:0] dac_config_version_i,
    input logic [31:0] dac_update_counter_i,
    input logic [31:0] dac_error_status_i,

    input logic S_AXI_ACLK,
    input logic S_AXI_ARESETN,
    input logic [C_S_AXI_ADDR_WIDTH-1:0] S_AXI_AWADDR,
    input logic [2:0] S_AXI_AWPROT,
    input logic S_AXI_AWVALID,
    output logic S_AXI_AWREADY,
    input logic [C_S_AXI_DATA_WIDTH-1:0] S_AXI_WDATA,
    input logic [(C_S_AXI_DATA_WIDTH/8)-1:0] S_AXI_WSTRB,
    input logic S_AXI_WVALID,
    output logic S_AXI_WREADY,
    output logic [1:0] S_AXI_BRESP,
    output logic S_AXI_BVALID,
    input logic S_AXI_BREADY,
    input logic [C_S_AXI_ADDR_WIDTH-1:0] S_AXI_ARADDR,
    input logic [2:0] S_AXI_ARPROT,
    input logic S_AXI_ARVALID,
    output logic S_AXI_ARREADY,
    output logic [C_S_AXI_DATA_WIDTH-1:0] S_AXI_RDATA,
    output logic [1:0] S_AXI_RRESP,
    output logic S_AXI_RVALID,
    input logic S_AXI_RREADY
);
    localparam logic [1:0] OKAY=2'b00, SLVERR=2'b10;
    localparam logic [15:0] A_VERSION=16'h0000,A_CAP=16'h0004;
    localparam logic [15:0] A_SOURCE=16'h0010,A_FORMAT=16'h0014,A_COUNT=16'h0018,A_DISCARD=16'h001c;
    localparam logic [15:0] A_FIXED=16'h0020,A_PRBS=16'h0024,A_DMA_SOURCE=16'h0028;
    localparam logic [15:0] A_COMMAND=16'h0030,A_ERROR_W1C=16'h0034;
    localparam logic [15:0] A_STATUS=16'h0040,A_FATAL=16'h0044,A_ACTIVE_VERSION=16'h0048,A_ACTIVE_SOURCE=16'h004c;
    localparam logic [15:0] A_ACTIVE_FORMAT=16'h0050,A_ACTIVE_COUNT=16'h0054,A_ACTIVE_DMA=16'h0058,A_PACKET_SEQ=16'h005c;
    localparam logic [15:0] A_SEEN=16'h0060,A_ENQUEUED=16'h0064,A_SENT=16'h0068,A_DROPPED=16'h006c;
    localparam logic [15:0] A_FIFO_LEVEL=16'h0070,A_FIFO_HWM=16'h0074,A_FIFO_WR=16'h0078,A_FIFO_RD=16'h007c;
    localparam logic [15:0] A_FIFO_OVF=16'h0080,A_OTR=16'h0084,A_ERROR_COUNT=16'h0088,A_LAST_ERROR=16'h008c;
    localparam logic [15:0] A_FIRST_LO=16'h0090,A_FIRST_HI=16'h0094,A_SAMPLE_LO=16'h0098,A_SAMPLE_HI=16'h009c;
    localparam logic [15:0] A_START_LO=16'h00a0,A_START_HI=16'h00a4,A_END_LO=16'h00a8,A_END_HI=16'h00ac;
    localparam logic [15:0] A_SNAPSHOT_GENERATION=16'h00b0;
    localparam logic [15:0] A_DAC_MODE=16'h0100,A_DAC_FIXED=16'h0104,A_DAC_LOW=16'h0108,A_DAC_HIGH=16'h010c;
    localparam logic [15:0] A_DAC_HALF=16'h0110,A_DAC_RAMP_MIN=16'h0114,A_DAC_RAMP_MAX=16'h0118,A_DAC_RAMP_STEP=16'h011c;
    localparam logic [15:0] A_DAC_RAMP_DIV=16'h0120,A_DAC_SINE_AMP=16'h0124,A_DAC_PHASE_STEP=16'h0128;
    localparam logic [15:0] A_DAC_STATUS=16'h0140,A_DAC_ACTIVE_MODE=16'h0144,A_DAC_ACTIVE_CODE=16'h0148;
    localparam logic [15:0] A_DAC_CONFIG_VERSION=16'h014c,A_DAC_UPDATE_COUNTER=16'h0150,A_DAC_ERROR_STATUS=16'h0154;

    logic [15:0] awaddr_q;
    logic aw_valid_q;
    logic [31:0] wdata_q;
    logic [3:0] wstrb_q;
    logic w_valid_q;
    logic bvalid_q;
    logic [1:0] bresp_q;
    logic rvalid_q;
    logic [31:0] rdata_q;
    logic [1:0] rresp_q;
    logic write_aligned,write_mapped,write_writable,write_ok;
    logic [31:0] clear_mask;
    logic [31:0] snap_status_q,snap_active_version_q,snap_packet_sequence_q;
    logic [1:0] snap_active_source_q;
    logic snap_active_format_q,snap_active_dma_q;
    logic [31:0] snap_active_count_q;
    logic [31:0] snap_seen_q,snap_enqueued_q,snap_sent_q,snap_dropped_q;
    logic [31:0] snap_fifo_level_q,snap_fifo_hwm_q,snap_fifo_wr_q,snap_fifo_rd_q,snap_fifo_ovf_q,snap_otr_q;
    logic [63:0] snap_first_q,snap_sample_q,snap_start_q,snap_end_q;
    logic [4:0] snap_dac_status_q;
    logic [2:0] snap_dac_active_mode_q;
    logic [13:0] snap_dac_active_code_q;
    logic [31:0] snap_dac_config_version_q,snap_dac_update_counter_q,snap_dac_error_status_q;
    logic [31:0] snapshot_generation_q;
    integer i;

    wire write_commit = aw_valid_q && w_valid_q && !bvalid_q;
    assign write_aligned=(awaddr_q[1:0]==0);
    assign write_mapped = (awaddr_q==A_VERSION)||(awaddr_q==A_CAP)||(awaddr_q==A_SOURCE)||(awaddr_q==A_FORMAT)||
        (awaddr_q==A_COUNT)||(awaddr_q==A_DISCARD)||(awaddr_q==A_FIXED)||(awaddr_q==A_PRBS)||(awaddr_q==A_DMA_SOURCE)||
        (awaddr_q==A_COMMAND)||(awaddr_q==A_ERROR_W1C)||(awaddr_q==A_STATUS)||(awaddr_q==A_FATAL)||
        (awaddr_q==A_ACTIVE_VERSION)||(awaddr_q==A_ACTIVE_SOURCE)||(awaddr_q==A_ACTIVE_FORMAT)||(awaddr_q==A_ACTIVE_COUNT)||
        (awaddr_q==A_ACTIVE_DMA)||(awaddr_q==A_PACKET_SEQ)||(awaddr_q==A_SEEN)||(awaddr_q==A_ENQUEUED)||(awaddr_q==A_SENT)||
        (awaddr_q==A_DROPPED)||(awaddr_q==A_FIFO_LEVEL)||(awaddr_q==A_FIFO_HWM)||(awaddr_q==A_FIFO_WR)||(awaddr_q==A_FIFO_RD)||
        (awaddr_q==A_FIFO_OVF)||(awaddr_q==A_OTR)||(awaddr_q==A_ERROR_COUNT)||(awaddr_q==A_LAST_ERROR)||(awaddr_q==A_FIRST_LO)||
        (awaddr_q==A_FIRST_HI)||(awaddr_q==A_SAMPLE_LO)||(awaddr_q==A_SAMPLE_HI)||(awaddr_q==A_START_LO)||(awaddr_q==A_START_HI)||
        (awaddr_q==A_END_LO)||(awaddr_q==A_END_HI)||(awaddr_q==A_SNAPSHOT_GENERATION)||
        (awaddr_q==A_DAC_MODE)||(awaddr_q==A_DAC_FIXED)||(awaddr_q==A_DAC_LOW)||(awaddr_q==A_DAC_HIGH)||
        (awaddr_q==A_DAC_HALF)||(awaddr_q==A_DAC_RAMP_MIN)||(awaddr_q==A_DAC_RAMP_MAX)||(awaddr_q==A_DAC_RAMP_STEP)||
        (awaddr_q==A_DAC_RAMP_DIV)||(awaddr_q==A_DAC_SINE_AMP)||(awaddr_q==A_DAC_PHASE_STEP)||
        (awaddr_q==A_DAC_STATUS)||(awaddr_q==A_DAC_ACTIVE_MODE)||(awaddr_q==A_DAC_ACTIVE_CODE)||
        (awaddr_q==A_DAC_CONFIG_VERSION)||(awaddr_q==A_DAC_UPDATE_COUNTER)||(awaddr_q==A_DAC_ERROR_STATUS);
    assign write_writable=(awaddr_q==A_SOURCE)||(awaddr_q==A_FORMAT)||(awaddr_q==A_COUNT)||(awaddr_q==A_DISCARD)||
        (awaddr_q==A_FIXED)||(awaddr_q==A_PRBS)||(awaddr_q==A_DMA_SOURCE)||(awaddr_q==A_COMMAND)||(awaddr_q==A_ERROR_W1C)||
        (awaddr_q==A_DAC_MODE)||(awaddr_q==A_DAC_FIXED)||(awaddr_q==A_DAC_LOW)||(awaddr_q==A_DAC_HIGH)||
        (awaddr_q==A_DAC_HALF)||(awaddr_q==A_DAC_RAMP_MIN)||(awaddr_q==A_DAC_RAMP_MAX)||(awaddr_q==A_DAC_RAMP_STEP)||
        (awaddr_q==A_DAC_RAMP_DIV)||(awaddr_q==A_DAC_SINE_AMP)||(awaddr_q==A_DAC_PHASE_STEP);
    assign write_ok=write_commit&&write_aligned&&write_mapped&&write_writable;
    assign clear_mask=(write_ok&&(awaddr_q==A_ERROR_W1C)) ? {
        wstrb_q[3]?wdata_q[31:24]:8'h00,wstrb_q[2]?wdata_q[23:16]:8'h00,
        wstrb_q[1]?wdata_q[15:8]:8'h00,wstrb_q[0]?wdata_q[7:0]:8'h00} : 32'h0;

    assign S_AXI_AWREADY=!aw_valid_q&&!bvalid_q;
    assign S_AXI_WREADY=!w_valid_q&&!bvalid_q;
    assign S_AXI_BVALID=bvalid_q; assign S_AXI_BRESP=bresp_q;
    assign S_AXI_ARREADY=!rvalid_q; assign S_AXI_RVALID=rvalid_q;
    assign S_AXI_RDATA=rdata_q; assign S_AXI_RRESP=rresp_q;

    always_ff @(posedge S_AXI_ACLK) begin
        if(!S_AXI_ARESETN) begin
            awaddr_q<=0;aw_valid_q<=0;wdata_q<=0;wstrb_q<=0;w_valid_q<=0;bvalid_q<=0;bresp_q<=OKAY;
            rvalid_q<=0;rdata_q<=0;rresp_q<=OKAY;
            shadow_source_mode_o<=m3_pkg::SOURCE_EXTERNAL;shadow_capture_format_o<=m3_pkg::FORMAT_RAW;
            shadow_sample_count_o<=32'd2;shadow_discard_count_o<=0;shadow_fixed_code_o<=12'h800;
            shadow_prbs_seed_o<=31'h1;shadow_dma_source_o<=m3_pkg::DMA_SOURCE_M1;
            command_commit_o<=0;command_start_o<=0;command_stop_abort_o<=0;command_soft_reset_o<=0;command_snapshot_o<=0;
            shadow_dac_mode_o<=m3_pkg::DAC_MODE_FIXED_MID;shadow_dac_fixed_code_o<=m3_pkg::DAC_MID;
            shadow_dac_low_code_o<=14'h1ff0;shadow_dac_high_code_o<=14'h2010;shadow_dac_half_period_o<=32'd5000;
            shadow_dac_ramp_min_o<=m3_pkg::DAC_SAFE_MIN;shadow_dac_ramp_max_o<=m3_pkg::DAC_SAFE_MAX;
            shadow_dac_ramp_step_o<=14'd1;shadow_dac_ramp_divider_o<=32'd5000;
            shadow_dac_sine_amplitude_o<=14'h0010;shadow_dac_phase_step_o<=32'd85899;
            command_dac_commit_o<=0;command_dac_start_o<=0;command_dac_stop_o<=0;command_dac_force_mid_o<=0;
            fatal_status_o<=0;error_count_o<=0;last_error_code_o<=0;
            snap_status_q<=0;snap_active_version_q<=0;snap_active_source_q<=0;snap_active_format_q<=0;snap_active_count_q<=0;
            snap_active_dma_q<=0;snap_packet_sequence_q<=0;snap_seen_q<=0;snap_enqueued_q<=0;snap_sent_q<=0;snap_dropped_q<=0;
            snap_fifo_level_q<=0;snap_fifo_hwm_q<=0;snap_fifo_wr_q<=0;snap_fifo_rd_q<=0;snap_fifo_ovf_q<=0;snap_otr_q<=0;
            snap_first_q<=0;snap_sample_q<=0;snap_start_q<=0;snap_end_q<=0;snapshot_generation_q<=0;
            snap_dac_status_q<=0;snap_dac_active_mode_q<=m3_pkg::DAC_MODE_FIXED_MID;snap_dac_active_code_q<=m3_pkg::DAC_MID;
            snap_dac_config_version_q<=0;snap_dac_update_counter_q<=0;snap_dac_error_status_q<=0;
        end else begin
            command_commit_o<=write_ok&&(awaddr_q==A_COMMAND)&&wstrb_q[0]&&wdata_q[0];
            command_start_o<=write_ok&&(awaddr_q==A_COMMAND)&&wstrb_q[0]&&wdata_q[1];
            command_stop_abort_o<=write_ok&&(awaddr_q==A_COMMAND)&&wstrb_q[0]&&wdata_q[2];
            command_soft_reset_o<=write_ok&&(awaddr_q==A_COMMAND)&&wstrb_q[0]&&wdata_q[3];
            command_snapshot_o<=write_ok&&(awaddr_q==A_COMMAND)&&wstrb_q[0]&&wdata_q[4];
            command_dac_commit_o<=write_ok&&(awaddr_q==A_COMMAND)&&wstrb_q[1]&&wdata_q[8];
            command_dac_start_o<=write_ok&&(awaddr_q==A_COMMAND)&&wstrb_q[1]&&wdata_q[9];
            command_dac_stop_o<=write_ok&&(awaddr_q==A_COMMAND)&&wstrb_q[1]&&wdata_q[10];
            command_dac_force_mid_o<=write_ok&&(awaddr_q==A_COMMAND)&&wstrb_q[1]&&wdata_q[11];
            fatal_status_o <= (fatal_status_o & ~clear_mask) | error_events_i;
            if(|error_events_i) begin error_count_o<=error_count_o+1'b1; last_error_code_o<=error_code_i; end

            if(S_AXI_AWVALID&&S_AXI_AWREADY) begin awaddr_q<=S_AXI_AWADDR;aw_valid_q<=1;end
            if(S_AXI_WVALID&&S_AXI_WREADY) begin wdata_q<=S_AXI_WDATA;wstrb_q<=S_AXI_WSTRB;w_valid_q<=1;end
            if(write_commit) begin
                aw_valid_q<=0;w_valid_q<=0;bvalid_q<=1;bresp_q<=(write_aligned&&write_mapped&&write_writable)?OKAY:SLVERR;
                if(write_ok) case(awaddr_q)
                    A_SOURCE:if(wstrb_q[0])shadow_source_mode_o<=wdata_q[1:0];
                    A_FORMAT:if(wstrb_q[0])shadow_capture_format_o<=wdata_q[0];
                    A_COUNT:begin
                        if(wstrb_q[0])shadow_sample_count_o[7:0]<=wdata_q[7:0];if(wstrb_q[1])shadow_sample_count_o[15:8]<=wdata_q[15:8];
                        if(wstrb_q[2])shadow_sample_count_o[23:16]<=wdata_q[23:16];if(wstrb_q[3])shadow_sample_count_o[31:24]<=wdata_q[31:24];
                    end
                    A_DISCARD:begin
                        if(wstrb_q[0])shadow_discard_count_o[7:0]<=wdata_q[7:0];if(wstrb_q[1])shadow_discard_count_o[15:8]<=wdata_q[15:8];
                        if(wstrb_q[2])shadow_discard_count_o[23:16]<=wdata_q[23:16];if(wstrb_q[3])shadow_discard_count_o[31:24]<=wdata_q[31:24];
                    end
                    A_FIXED:begin if(wstrb_q[0])shadow_fixed_code_o[7:0]<=wdata_q[7:0];if(wstrb_q[1])shadow_fixed_code_o[11:8]<=wdata_q[11:8];end
                    A_PRBS:begin
                        if(wstrb_q[0])shadow_prbs_seed_o[7:0]<=wdata_q[7:0];if(wstrb_q[1])shadow_prbs_seed_o[15:8]<=wdata_q[15:8];
                        if(wstrb_q[2])shadow_prbs_seed_o[23:16]<=wdata_q[23:16];if(wstrb_q[3])shadow_prbs_seed_o[30:24]<=wdata_q[30:24];
                    end
                    A_DMA_SOURCE:if(wstrb_q[0])shadow_dma_source_o<=wdata_q[0];
                    A_DAC_MODE:if(wstrb_q[0])shadow_dac_mode_o<=wdata_q[2:0];
                    A_DAC_FIXED:begin if(wstrb_q[0])shadow_dac_fixed_code_o[7:0]<=wdata_q[7:0];if(wstrb_q[1])shadow_dac_fixed_code_o[13:8]<=wdata_q[13:8];end
                    A_DAC_LOW:begin if(wstrb_q[0])shadow_dac_low_code_o[7:0]<=wdata_q[7:0];if(wstrb_q[1])shadow_dac_low_code_o[13:8]<=wdata_q[13:8];end
                    A_DAC_HIGH:begin if(wstrb_q[0])shadow_dac_high_code_o[7:0]<=wdata_q[7:0];if(wstrb_q[1])shadow_dac_high_code_o[13:8]<=wdata_q[13:8];end
                    A_DAC_HALF:begin
                        if(wstrb_q[0])shadow_dac_half_period_o[7:0]<=wdata_q[7:0];if(wstrb_q[1])shadow_dac_half_period_o[15:8]<=wdata_q[15:8];
                        if(wstrb_q[2])shadow_dac_half_period_o[23:16]<=wdata_q[23:16];if(wstrb_q[3])shadow_dac_half_period_o[31:24]<=wdata_q[31:24];
                    end
                    A_DAC_RAMP_MIN:begin if(wstrb_q[0])shadow_dac_ramp_min_o[7:0]<=wdata_q[7:0];if(wstrb_q[1])shadow_dac_ramp_min_o[13:8]<=wdata_q[13:8];end
                    A_DAC_RAMP_MAX:begin if(wstrb_q[0])shadow_dac_ramp_max_o[7:0]<=wdata_q[7:0];if(wstrb_q[1])shadow_dac_ramp_max_o[13:8]<=wdata_q[13:8];end
                    A_DAC_RAMP_STEP:begin if(wstrb_q[0])shadow_dac_ramp_step_o[7:0]<=wdata_q[7:0];if(wstrb_q[1])shadow_dac_ramp_step_o[13:8]<=wdata_q[13:8];end
                    A_DAC_RAMP_DIV:begin
                        if(wstrb_q[0])shadow_dac_ramp_divider_o[7:0]<=wdata_q[7:0];if(wstrb_q[1])shadow_dac_ramp_divider_o[15:8]<=wdata_q[15:8];
                        if(wstrb_q[2])shadow_dac_ramp_divider_o[23:16]<=wdata_q[23:16];if(wstrb_q[3])shadow_dac_ramp_divider_o[31:24]<=wdata_q[31:24];
                    end
                    A_DAC_SINE_AMP:begin if(wstrb_q[0])shadow_dac_sine_amplitude_o[7:0]<=wdata_q[7:0];if(wstrb_q[1])shadow_dac_sine_amplitude_o[13:8]<=wdata_q[13:8];end
                    A_DAC_PHASE_STEP:begin
                        if(wstrb_q[0])shadow_dac_phase_step_o[7:0]<=wdata_q[7:0];if(wstrb_q[1])shadow_dac_phase_step_o[15:8]<=wdata_q[15:8];
                        if(wstrb_q[2])shadow_dac_phase_step_o[23:16]<=wdata_q[23:16];if(wstrb_q[3])shadow_dac_phase_step_o[31:24]<=wdata_q[31:24];
                    end
                    default:begin end
                endcase
            end else if(bvalid_q&&S_AXI_BREADY)bvalid_q<=0;

            if(snapshot_capture_i) begin
                snap_status_q<=status_i;snap_active_version_q<=active_config_version_i;snap_active_source_q<=active_source_mode_i;
                snap_active_format_q<=active_capture_format_i;snap_active_count_q<=active_sample_count_i;snap_active_dma_q<=active_dma_source_i;
                snap_packet_sequence_q<=packet_sequence_i;snap_seen_q<=samples_seen_i;snap_enqueued_q<=samples_enqueued_i;
                snap_sent_q<=samples_sent_i;snap_dropped_q<=samples_dropped_i;snap_fifo_level_q<=fifo_level_i;
                snap_fifo_hwm_q<=fifo_high_watermark_i;snap_fifo_wr_q<=fifo_write_count_i;snap_fifo_rd_q<=fifo_read_count_i;
                snap_fifo_ovf_q<=fifo_overflow_count_i;snap_otr_q<=otr_count_i;snap_first_q<=first_error_sample_i;
                snap_sample_q<=sample_counter_i;snap_start_q<=capture_start_counter_i;snap_end_q<=capture_end_counter_i;
                snap_dac_status_q<=dac_status_i;snap_dac_active_mode_q<=dac_active_mode_i;snap_dac_active_code_q<=dac_active_code_i;
                snap_dac_config_version_q<=dac_config_version_i;snap_dac_update_counter_q<=dac_update_counter_i;
                snap_dac_error_status_q<=dac_error_status_i;
                snapshot_generation_q<=snapshot_generation_q+1'b1;
            end

            if(S_AXI_ARVALID&&S_AXI_ARREADY) begin
                rvalid_q<=1;rresp_q<=OKAY;
                if(S_AXI_ARADDR[1:0]!=0) begin rdata_q<=0;rresp_q<=SLVERR;end else case(S_AXI_ARADDR)
                    A_VERSION:rdata_q<=m3_pkg::M3_VERSION;
                    A_CAP:rdata_q<=32'h0000_7f0f;
                    A_SOURCE:rdata_q<={30'd0,shadow_source_mode_o};A_FORMAT:rdata_q<={31'd0,shadow_capture_format_o};
                    A_COUNT:rdata_q<=shadow_sample_count_o;A_DISCARD:rdata_q<=shadow_discard_count_o;
                    A_FIXED:rdata_q<={20'd0,shadow_fixed_code_o};A_PRBS:rdata_q<={1'b0,shadow_prbs_seed_o};
                    A_DMA_SOURCE:rdata_q<={31'd0,shadow_dma_source_o};A_COMMAND:rdata_q<=0;
                    A_DAC_MODE:rdata_q<={29'd0,shadow_dac_mode_o};A_DAC_FIXED:rdata_q<={18'd0,shadow_dac_fixed_code_o};
                    A_DAC_LOW:rdata_q<={18'd0,shadow_dac_low_code_o};A_DAC_HIGH:rdata_q<={18'd0,shadow_dac_high_code_o};
                    A_DAC_HALF:rdata_q<=shadow_dac_half_period_o;A_DAC_RAMP_MIN:rdata_q<={18'd0,shadow_dac_ramp_min_o};
                    A_DAC_RAMP_MAX:rdata_q<={18'd0,shadow_dac_ramp_max_o};A_DAC_RAMP_STEP:rdata_q<={18'd0,shadow_dac_ramp_step_o};
                    A_DAC_RAMP_DIV:rdata_q<=shadow_dac_ramp_divider_o;A_DAC_SINE_AMP:rdata_q<={18'd0,shadow_dac_sine_amplitude_o};
                    A_DAC_PHASE_STEP:rdata_q<=shadow_dac_phase_step_o;
                    A_ERROR_W1C:rdata_q<=0;A_STATUS:rdata_q<=snap_status_q;A_FATAL:rdata_q<=fatal_status_o;
                    A_ACTIVE_VERSION:rdata_q<=snap_active_version_q;A_ACTIVE_SOURCE:rdata_q<={30'd0,snap_active_source_q};
                    A_ACTIVE_FORMAT:rdata_q<={31'd0,snap_active_format_q};A_ACTIVE_COUNT:rdata_q<=snap_active_count_q;
                    A_ACTIVE_DMA:rdata_q<={31'd0,snap_active_dma_q};A_PACKET_SEQ:rdata_q<=snap_packet_sequence_q;
                    A_SEEN:rdata_q<=snap_seen_q;A_ENQUEUED:rdata_q<=snap_enqueued_q;A_SENT:rdata_q<=snap_sent_q;A_DROPPED:rdata_q<=snap_dropped_q;
                    A_FIFO_LEVEL:rdata_q<=snap_fifo_level_q;A_FIFO_HWM:rdata_q<=snap_fifo_hwm_q;A_FIFO_WR:rdata_q<=snap_fifo_wr_q;
                    A_FIFO_RD:rdata_q<=snap_fifo_rd_q;A_FIFO_OVF:rdata_q<=snap_fifo_ovf_q;A_OTR:rdata_q<=snap_otr_q;
                    A_ERROR_COUNT:rdata_q<=error_count_o;A_LAST_ERROR:rdata_q<={24'd0,last_error_code_o};
                    A_FIRST_LO:rdata_q<=snap_first_q[31:0];A_FIRST_HI:rdata_q<=snap_first_q[63:32];
                    A_SAMPLE_LO:rdata_q<=snap_sample_q[31:0];A_SAMPLE_HI:rdata_q<=snap_sample_q[63:32];
                    A_START_LO:rdata_q<=snap_start_q[31:0];A_START_HI:rdata_q<=snap_start_q[63:32];
                    A_END_LO:rdata_q<=snap_end_q[31:0];A_END_HI:rdata_q<=snap_end_q[63:32];
                    A_SNAPSHOT_GENERATION:rdata_q<=snapshot_generation_q;
                    A_DAC_STATUS:rdata_q<={27'd0,snap_dac_status_q};A_DAC_ACTIVE_MODE:rdata_q<={29'd0,snap_dac_active_mode_q};
                    A_DAC_ACTIVE_CODE:rdata_q<={18'd0,snap_dac_active_code_q};A_DAC_CONFIG_VERSION:rdata_q<=snap_dac_config_version_q;
                    A_DAC_UPDATE_COUNTER:rdata_q<=snap_dac_update_counter_q;A_DAC_ERROR_STATUS:rdata_q<=snap_dac_error_status_q;
                    default:begin rdata_q<=0;rresp_q<=SLVERR;end
                endcase
            end else if(rvalid_q&&S_AXI_RREADY)rvalid_q<=0;
        end
    end

    initial begin
        if(C_S_AXI_DATA_WIDTH!=32||C_S_AXI_ADDR_WIDTH!=16)$error("M3 AXI-Lite width contract violated");
    end
    wire unused_prot=^S_AXI_AWPROT^ ^S_AXI_ARPROT;
endmodule
