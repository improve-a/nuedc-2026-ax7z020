`timescale 1ns/1ps

module m3_capture_controller #(
    parameter integer CDC_TIMEOUT_CYCLES=1_000_000
) (
    input logic axi_clk,
    input logic axi_rst,
    input logic adc_clk,
    input logic adc_rst,
    input logic command_commit_i,
    input logic command_start_i,
    input logic command_stop_abort_i,
    input logic command_soft_reset_i,
    input logic [1:0] shadow_source_mode_i,
    input logic shadow_capture_format_i,
    input logic [31:0] shadow_sample_count_i,
    input logic [31:0] shadow_discard_count_i,
    input logic [11:0] shadow_fixed_code_i,
    input logic [30:0] shadow_prbs_seed_i,
    input logic shadow_dma_source_i,
    input logic producer_active_adc_i,
    input logic producer_done_adc_i,
    input logic fatal_adc_i,
    input logic packetizer_busy_axi_i,

    output logic capture_start_adc_o,
    output logic capture_abort_adc_o,
    output logic [1:0] active_source_mode_adc_o,
    output logic active_capture_format_adc_o,
    output logic [31:0] active_sample_count_adc_o,
    output logic [31:0] active_discard_count_adc_o,
    output logic [11:0] active_fixed_code_adc_o,
    output logic [30:0] active_prbs_seed_adc_o,
    output logic packetizer_start_axi_o,
    output logic packetizer_abort_axi_o,
    output logic [31:0] active_config_version_axi_o,
    output logic [1:0] active_source_mode_axi_o,
    output logic active_capture_format_axi_o,
    output logic [31:0] active_sample_count_axi_o,
    output logic active_dma_source_axi_o,
    output logic config_valid_axi_o,
    output logic commit_pending_axi_o,
    output logic producer_active_axi_o,
    output logic producer_done_axi_o,
    output logic fatal_adc_axi_o,
    output logic [2:0] error_events_axi_o,
    output logic [7:0] error_code_axi_o
);
    localparam integer CONFIG_W=111;
    logic [CONFIG_W-1:0] config_hold_q;
    logic config_send_q,config_received;
    logic [CONFIG_W-1:0] config_dest;
    logic config_dest_req,config_dest_ack_q;
    logic [31:0] timeout_count_q;
    logic start_src_toggle,abort_src_toggle;
    (* ASYNC_REG="TRUE" *) logic [1:0] producer_active_sync_q,producer_done_sync_q,fatal_sync_q;

    xpm_cdc_handshake #(
        .DEST_EXT_HSK(1),.DEST_SYNC_FF(2),.SRC_SYNC_FF(2),
        .INIT_SYNC_FF(1),.SIM_ASSERT_CHK(0),.WIDTH(CONFIG_W)
    ) u_config_cdc (
        .src_clk(axi_clk),.src_in(config_hold_q),.src_send(config_send_q),.src_rcv(config_received),
        .dest_clk(adc_clk),.dest_out(config_dest),.dest_req(config_dest_req),.dest_ack(config_dest_ack_q)
    );

    cdc_toggle_sync u_start_cdc(
        .src_clk(axi_clk),.src_rst(axi_rst),.src_pulse_i(packetizer_start_axi_o),.src_toggle_o(start_src_toggle),
        .dest_clk(adc_clk),.dest_rst(adc_rst),.dest_pulse_o(capture_start_adc_o));
    cdc_toggle_sync u_abort_cdc(
        .src_clk(axi_clk),.src_rst(axi_rst),.src_pulse_i(packetizer_abort_axi_o),.src_toggle_o(abort_src_toggle),
        .dest_clk(adc_clk),.dest_rst(adc_rst),.dest_pulse_o(capture_abort_adc_o));

    always_ff @(posedge adc_clk) begin
        if(adc_rst) begin
            config_dest_ack_q<=0;active_source_mode_adc_o<=m3_pkg::SOURCE_EXTERNAL;
            active_capture_format_adc_o<=m3_pkg::FORMAT_RAW;active_sample_count_adc_o<=32'd2;
            active_discard_count_adc_o<=0;active_fixed_code_adc_o<=12'h800;active_prbs_seed_adc_o<=31'h1;
        end else begin
            if(config_dest_req&&!config_dest_ack_q) begin
                active_source_mode_adc_o<=config_dest[110:109];
                active_capture_format_adc_o<=config_dest[108];
                active_sample_count_adc_o<=config_dest[107:76];
                active_discard_count_adc_o<=config_dest[75:44];
                active_fixed_code_adc_o<=config_dest[43:32];
                active_prbs_seed_adc_o<=config_dest[31:1];
                config_dest_ack_q<=1;
            end else if(!config_dest_req) config_dest_ack_q<=0;
        end
    end

    always_ff @(posedge axi_clk) begin
        if(axi_rst) begin
            config_hold_q<='0;config_send_q<=0;commit_pending_axi_o<=0;timeout_count_q<=0;
            packetizer_start_axi_o<=0;packetizer_abort_axi_o<=0;
            active_config_version_axi_o<=0;active_source_mode_axi_o<=m3_pkg::SOURCE_EXTERNAL;
            active_capture_format_axi_o<=m3_pkg::FORMAT_RAW;active_sample_count_axi_o<=32'd2;
            active_dma_source_axi_o<=m3_pkg::DMA_SOURCE_M1;config_valid_axi_o<=0;
            producer_active_sync_q<=0;producer_done_sync_q<=0;fatal_sync_q<=0;
            producer_active_axi_o<=0;producer_done_axi_o<=0;fatal_adc_axi_o<=0;
            error_events_axi_o<=0;error_code_axi_o<=m3_pkg::ERR_NONE;
        end else begin
            packetizer_start_axi_o<=0;packetizer_abort_axi_o<=0;error_events_axi_o<=0;
            producer_active_sync_q<={producer_active_sync_q[0],producer_active_adc_i};
            producer_done_sync_q<={producer_done_sync_q[0],producer_done_adc_i};
            fatal_sync_q<={fatal_sync_q[0],fatal_adc_i};
            producer_active_axi_o<=producer_active_sync_q[1];
            producer_done_axi_o<=producer_done_sync_q[1];
            fatal_adc_axi_o<=fatal_sync_q[1];

            if(command_commit_i) begin
                if(commit_pending_axi_o||config_send_q||config_received||producer_active_axi_o||
                   packetizer_busy_axi_i||command_start_i) begin
                    error_events_axi_o[0]<=1;error_code_axi_o<=m3_pkg::ERR_COMMIT_ACTIVE;
                end else begin
                    config_hold_q<={shadow_source_mode_i,shadow_capture_format_i,shadow_sample_count_i,
                                   shadow_discard_count_i,shadow_fixed_code_i,shadow_prbs_seed_i,shadow_dma_source_i};
                    config_send_q<=1;commit_pending_axi_o<=1;timeout_count_q<=0;
                end
            end
            if(commit_pending_axi_o) begin
                if(config_received) begin
                    config_send_q<=0;commit_pending_axi_o<=0;config_valid_axi_o<=1;
                    active_config_version_axi_o<=active_config_version_axi_o+1'b1;
                    active_source_mode_axi_o<=config_hold_q[110:109];active_capture_format_axi_o<=config_hold_q[108];
                    active_sample_count_axi_o<=config_hold_q[107:76];active_dma_source_axi_o<=config_hold_q[0];
                    timeout_count_q<=0;
                end else if(timeout_count_q<CDC_TIMEOUT_CYCLES)timeout_count_q<=timeout_count_q+1'b1;
                else begin error_events_axi_o[2]<=1;error_code_axi_o<=m3_pkg::ERR_CDC_TIMEOUT;end
            end
            if(!config_send_q&&!commit_pending_axi_o)timeout_count_q<=0;

            if(command_start_i) begin
                if(!config_valid_axi_o||commit_pending_axi_o||producer_active_axi_o||packetizer_busy_axi_i||command_commit_i||
                   (active_dma_source_axi_o!=m3_pkg::DMA_SOURCE_ADC)) begin
                    error_events_axi_o[1]<=1;error_code_axi_o<=m3_pkg::ERR_START_WHILE_BUSY;
                end else packetizer_start_axi_o<=1;
            end
            if(command_stop_abort_i||command_soft_reset_i)packetizer_abort_axi_o<=1;
        end
    end
endmodule
