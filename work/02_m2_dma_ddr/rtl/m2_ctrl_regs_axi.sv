`timescale 1ns/1ps

module m2_ctrl_regs_axi #(
    parameter integer C_S_AXI_DATA_WIDTH = 32,
    parameter integer C_S_AXI_ADDR_WIDTH = 16
) (
    output logic [2:0]  shadow_mode_o,
    output logic [31:0] shadow_fixed_value_o,
    output logic [31:0] shadow_counter_init_o,
    output logic [30:0] shadow_prbs_seed_o,
    output logic [12:0] shadow_packet_words_o,
    output logic        shadow_continuous_o,
    output logic [31:0] shadow_config_version_o,
    output logic cfg_commit_o,
    output logic start_o,
    output logic stop_o,
    output logic error_clear_o,
    output logic source_soft_reset_o,
    output logic status_snapshot_o,

    input logic commit_accept_i,
    input logic config_apply_i,
    input logic commit_conflict_i,
    input logic pending_valid_i,
    input logic active_config_valid_i,
    input logic [31:0] active_config_version_i,
    input logic busy_i,
    input logic idle_i,
    input logic stop_pending_i,
    input logic [31:0] packet_seq_i,
    input logic [63:0] total_transfer_count_i,
    input logic [12:0] last_completed_words_i,
    input logic [9:0] sticky_error_i,
    input logic [31:0] error_count_i,
    input logic [7:0] last_error_code_i,
    input logic source_reset_busy_i,

    input  logic S_AXI_ACLK,
    input  logic S_AXI_ARESETN,
    input  logic [C_S_AXI_ADDR_WIDTH-1:0] S_AXI_AWADDR,
    input  logic [2:0] S_AXI_AWPROT,
    input  logic S_AXI_AWVALID,
    output logic S_AXI_AWREADY,
    input  logic [C_S_AXI_DATA_WIDTH-1:0] S_AXI_WDATA,
    input  logic [(C_S_AXI_DATA_WIDTH/8)-1:0] S_AXI_WSTRB,
    input  logic S_AXI_WVALID,
    output logic S_AXI_WREADY,
    output logic [1:0] S_AXI_BRESP,
    output logic S_AXI_BVALID,
    input  logic S_AXI_BREADY,
    input  logic [C_S_AXI_ADDR_WIDTH-1:0] S_AXI_ARADDR,
    input  logic [2:0] S_AXI_ARPROT,
    input  logic S_AXI_ARVALID,
    output logic S_AXI_ARREADY,
    output logic [C_S_AXI_DATA_WIDTH-1:0] S_AXI_RDATA,
    output logic [1:0] S_AXI_RRESP,
    output logic S_AXI_RVALID,
    input  logic S_AXI_RREADY
);
    localparam logic [31:0] ID_VALUE = 32'h4D32_5A30;
    localparam logic [31:0] VERSION_VALUE = 32'h0002_0001;
    localparam logic [31:0] CAPABILITY_VALUE = 32'h0000_1F1F;
    localparam logic [1:0] AXI_OKAY = 2'b00;
    localparam logic [1:0] AXI_SLVERR = 2'b10;

    localparam logic [15:0] A_ID = 16'h0000;
    localparam logic [15:0] A_VERSION = 16'h0004;
    localparam logic [15:0] A_CAPABILITY = 16'h0008;
    localparam logic [15:0] A_COMMAND = 16'h000C;
    localparam logic [15:0] A_MODE = 16'h0010;
    localparam logic [15:0] A_FIXED = 16'h0014;
    localparam logic [15:0] A_COUNTER = 16'h0018;
    localparam logic [15:0] A_PRBS = 16'h001C;
    localparam logic [15:0] A_PACKET_WORDS = 16'h0020;
    localparam logic [15:0] A_OPTIONS = 16'h0024;
    localparam logic [15:0] A_CONFIG_VERSION = 16'h0028;
    localparam logic [15:0] A_LIVE_STATUS = 16'h002C;
    localparam logic [15:0] A_EVENT_FLAGS = 16'h0030;
    localparam logic [15:0] A_LIVE_STICKY = 16'h0034;
    localparam logic [15:0] A_LIVE_ERROR_COUNT = 16'h0038;
    localparam logic [15:0] A_LIVE_LAST_CODE = 16'h003C;
    localparam logic [15:0] A_SNAP_STATUS = 16'h0040;
    localparam logic [15:0] A_SNAP_ACTIVE_VERSION = 16'h0044;
    localparam logic [15:0] A_SNAP_PACKET_SEQ = 16'h0048;
    localparam logic [15:0] A_SNAP_TOTAL_LO = 16'h004C;
    localparam logic [15:0] A_SNAP_TOTAL_HI = 16'h0050;
    localparam logic [15:0] A_SNAP_LAST_COMPLETED = 16'h0054;
    localparam logic [15:0] A_SNAP_STICKY = 16'h0058;
    localparam logic [15:0] A_SNAP_ERROR_COUNT = 16'h005C;
    localparam logic [15:0] A_SNAP_LAST_CODE = 16'h0060;
    localparam logic [15:0] A_SNAP_EVENT_FLAGS = 16'h0064;
    localparam logic [15:0] A_SNAP_META = 16'h0068;

    logic [C_S_AXI_ADDR_WIDTH-1:0] awaddr_q;
    logic awaddr_valid_q;
    logic [31:0] wdata_q;
    logic [3:0] wstrb_q;
    logic wdata_valid_q;
    logic bvalid_q;
    logic [1:0] bresp_q;
    logic rvalid_q;
    logic [31:0] rdata_q;
    logic [1:0] rresp_q;

    logic [3:0] event_flags_q;
    logic [31:0] snap_status_q;
    logic [31:0] snap_active_version_q;
    logic [31:0] snap_packet_seq_q;
    logic [63:0] snap_total_q;
    logic [12:0] snap_last_completed_q;
    logic [9:0] snap_sticky_q;
    logic [31:0] snap_error_count_q;
    logic [7:0] snap_last_code_q;
    logic [3:0] snap_event_flags_q;
    logic snapshot_valid_q;
    logic [30:0] snapshot_sequence_q;

    logic write_commit;
    logic write_aligned;
    logic write_mapped;
    logic write_writable;
    logic write_ok;
    logic cmd_commit, cmd_start, cmd_stop, cmd_error_clear, cmd_soft_reset, cmd_snapshot;
    logic [3:0] event_clear_mask;
    logic [3:0] hw_events;
    integer byte_index;

    initial begin
        if (C_S_AXI_DATA_WIDTH != 32) $error("M2 control requires 32-bit AXI data");
        if (C_S_AXI_ADDR_WIDTH != 16) $error("M2 control requires 16-bit local address");
    end

    assign S_AXI_AWREADY = !awaddr_valid_q && !bvalid_q;
    assign S_AXI_WREADY = !wdata_valid_q && !bvalid_q;
    assign S_AXI_BVALID = bvalid_q;
    assign S_AXI_BRESP = bresp_q;
    assign S_AXI_ARREADY = !rvalid_q;
    assign S_AXI_RVALID = rvalid_q;
    assign S_AXI_RDATA = rdata_q;
    assign S_AXI_RRESP = rresp_q;

    assign write_commit = awaddr_valid_q && wdata_valid_q && !bvalid_q;
    assign write_aligned = (awaddr_q[1:0] == 2'b00);
    assign write_mapped = (awaddr_q[15:0] == A_ID) || (awaddr_q[15:0] == A_VERSION) ||
        (awaddr_q[15:0] == A_CAPABILITY) || (awaddr_q[15:0] == A_COMMAND) ||
        (awaddr_q[15:0] == A_MODE) || (awaddr_q[15:0] == A_FIXED) ||
        (awaddr_q[15:0] == A_COUNTER) || (awaddr_q[15:0] == A_PRBS) ||
        (awaddr_q[15:0] == A_PACKET_WORDS) || (awaddr_q[15:0] == A_OPTIONS) ||
        (awaddr_q[15:0] == A_CONFIG_VERSION) || (awaddr_q[15:0] == A_LIVE_STATUS) ||
        (awaddr_q[15:0] == A_EVENT_FLAGS) || (awaddr_q[15:0] == A_LIVE_STICKY) ||
        (awaddr_q[15:0] == A_LIVE_ERROR_COUNT) || (awaddr_q[15:0] == A_LIVE_LAST_CODE) ||
        (awaddr_q[15:0] == A_SNAP_STATUS) || (awaddr_q[15:0] == A_SNAP_ACTIVE_VERSION) ||
        (awaddr_q[15:0] == A_SNAP_PACKET_SEQ) || (awaddr_q[15:0] == A_SNAP_TOTAL_LO) ||
        (awaddr_q[15:0] == A_SNAP_TOTAL_HI) || (awaddr_q[15:0] == A_SNAP_LAST_COMPLETED) ||
        (awaddr_q[15:0] == A_SNAP_STICKY) || (awaddr_q[15:0] == A_SNAP_ERROR_COUNT) ||
        (awaddr_q[15:0] == A_SNAP_LAST_CODE) || (awaddr_q[15:0] == A_SNAP_EVENT_FLAGS) ||
        (awaddr_q[15:0] == A_SNAP_META);
    assign write_writable = (awaddr_q[15:0] == A_COMMAND) || (awaddr_q[15:0] == A_MODE) ||
        (awaddr_q[15:0] == A_FIXED) || (awaddr_q[15:0] == A_COUNTER) ||
        (awaddr_q[15:0] == A_PRBS) || (awaddr_q[15:0] == A_PACKET_WORDS) ||
        (awaddr_q[15:0] == A_OPTIONS) || (awaddr_q[15:0] == A_CONFIG_VERSION) ||
        (awaddr_q[15:0] == A_EVENT_FLAGS);
    assign write_ok = write_commit && write_aligned && write_mapped && write_writable;

    assign cmd_commit = write_ok && (awaddr_q[15:0] == A_COMMAND) && wstrb_q[0] && wdata_q[0];
    assign cmd_start = write_ok && (awaddr_q[15:0] == A_COMMAND) && wstrb_q[0] && wdata_q[1];
    assign cmd_stop = write_ok && (awaddr_q[15:0] == A_COMMAND) && wstrb_q[0] && wdata_q[2];
    assign cmd_error_clear = write_ok && (awaddr_q[15:0] == A_COMMAND) && wstrb_q[0] && wdata_q[3];
    assign cmd_soft_reset = write_ok && (awaddr_q[15:0] == A_COMMAND) && wstrb_q[0] && wdata_q[4];
    assign cmd_snapshot = write_ok && (awaddr_q[15:0] == A_COMMAND) && wstrb_q[0] && wdata_q[5];
    assign event_clear_mask = (write_ok && (awaddr_q[15:0] == A_EVENT_FLAGS) && wstrb_q[0]) ? wdata_q[3:0] : 4'b0000;
    assign hw_events = {cmd_stop, commit_conflict_i, config_apply_i, commit_accept_i};

    always_ff @(posedge S_AXI_ACLK) begin
        if (!S_AXI_ARESETN) begin
            awaddr_q <= '0;
            awaddr_valid_q <= 1'b0;
            wdata_q <= '0;
            wstrb_q <= '0;
            wdata_valid_q <= 1'b0;
            bvalid_q <= 1'b0;
            bresp_q <= AXI_OKAY;
            rvalid_q <= 1'b0;
            rdata_q <= '0;
            rresp_q <= AXI_OKAY;
            shadow_mode_o <= 3'd0;
            shadow_fixed_value_o <= 32'd0;
            shadow_counter_init_o <= 32'd0;
            shadow_prbs_seed_o <= 31'd1;
            shadow_packet_words_o <= 13'd1;
            shadow_continuous_o <= 1'b0;
            shadow_config_version_o <= 32'd0;
            event_flags_q <= 4'd0;
            snap_status_q <= 32'd0;
            snap_active_version_q <= 32'd0;
            snap_packet_seq_q <= 32'd0;
            snap_total_q <= 64'd0;
            snap_last_completed_q <= 13'd0;
            snap_sticky_q <= 10'd0;
            snap_error_count_q <= 32'd0;
            snap_last_code_q <= 8'd0;
            snap_event_flags_q <= 4'd0;
            snapshot_valid_q <= 1'b0;
            snapshot_sequence_q <= 31'd0;
            cfg_commit_o <= 1'b0;
            start_o <= 1'b0;
            stop_o <= 1'b0;
            error_clear_o <= 1'b0;
            source_soft_reset_o <= 1'b0;
            status_snapshot_o <= 1'b0;
        end else begin
            cfg_commit_o <= cmd_commit;
            start_o <= cmd_start;
            stop_o <= cmd_stop;
            error_clear_o <= cmd_error_clear;
            source_soft_reset_o <= cmd_soft_reset;
            status_snapshot_o <= cmd_snapshot;
            event_flags_q <= (event_flags_q & ~event_clear_mask) | hw_events;

            if (S_AXI_AWVALID && S_AXI_AWREADY) begin
                awaddr_q <= S_AXI_AWADDR;
                awaddr_valid_q <= 1'b1;
            end
            if (S_AXI_WVALID && S_AXI_WREADY) begin
                wdata_q <= S_AXI_WDATA;
                wstrb_q <= S_AXI_WSTRB;
                wdata_valid_q <= 1'b1;
            end

            if (write_commit) begin
                awaddr_valid_q <= 1'b0;
                wdata_valid_q <= 1'b0;
                bvalid_q <= 1'b1;
                bresp_q <= (write_aligned && write_mapped && write_writable) ? AXI_OKAY : AXI_SLVERR;
                if (write_ok) begin
                    case (awaddr_q[15:0])
                        A_MODE: for (byte_index=0; byte_index<4; byte_index=byte_index+1)
                            if (wstrb_q[byte_index]) shadow_mode_o <= wdata_q[2:0];
                        A_FIXED: for (byte_index=0; byte_index<4; byte_index=byte_index+1)
                            if (wstrb_q[byte_index]) shadow_fixed_value_o[byte_index*8 +: 8] <= wdata_q[byte_index*8 +: 8];
                        A_COUNTER: for (byte_index=0; byte_index<4; byte_index=byte_index+1)
                            if (wstrb_q[byte_index]) shadow_counter_init_o[byte_index*8 +: 8] <= wdata_q[byte_index*8 +: 8];
                        A_PRBS: for (byte_index=0; byte_index<4; byte_index=byte_index+1)
                            if (wstrb_q[byte_index]) begin
                                if (byte_index == 3) shadow_prbs_seed_o[30:24] <= wdata_q[30:24];
                                else shadow_prbs_seed_o[byte_index*8 +: 8] <= wdata_q[byte_index*8 +: 8];
                            end
                        A_PACKET_WORDS: begin
                            if (wstrb_q[0]) shadow_packet_words_o[7:0] <= wdata_q[7:0];
                            if (wstrb_q[1]) shadow_packet_words_o[12:8] <= wdata_q[12:8];
                        end
                        A_OPTIONS: if (wstrb_q[0]) shadow_continuous_o <= wdata_q[0];
                        A_CONFIG_VERSION: for (byte_index=0; byte_index<4; byte_index=byte_index+1)
                            if (wstrb_q[byte_index]) shadow_config_version_o[byte_index*8 +: 8] <= wdata_q[byte_index*8 +: 8];
                        default: begin end
                    endcase
                end
            end else if (bvalid_q && S_AXI_BREADY) begin
                bvalid_q <= 1'b0;
            end

            if (cmd_snapshot) begin
                snap_status_q <= {26'd0,source_reset_busy_i,stop_pending_i,active_config_valid_i,pending_valid_i,idle_i,busy_i};
                snap_active_version_q <= active_config_version_i;
                snap_packet_seq_q <= packet_seq_i;
                snap_total_q <= total_transfer_count_i;
                snap_last_completed_q <= last_completed_words_i;
                snap_sticky_q <= sticky_error_i;
                snap_error_count_q <= error_count_i;
                snap_last_code_q <= last_error_code_i;
                snap_event_flags_q <= event_flags_q;
                snapshot_valid_q <= 1'b1;
                snapshot_sequence_q <= snapshot_sequence_q + 1'b1;
            end

            if (S_AXI_ARVALID && S_AXI_ARREADY) begin
                rvalid_q <= 1'b1;
                if (S_AXI_ARADDR[1:0] != 2'b00) begin
                    rdata_q <= 32'd0;
                    rresp_q <= AXI_SLVERR;
                end else begin
                    rresp_q <= AXI_OKAY;
                    case (S_AXI_ARADDR[15:0])
                        A_ID: rdata_q <= ID_VALUE;
                        A_VERSION: rdata_q <= VERSION_VALUE;
                        A_CAPABILITY: rdata_q <= CAPABILITY_VALUE;
                        A_COMMAND: rdata_q <= 32'd0;
                        A_MODE: rdata_q <= {29'd0,shadow_mode_o};
                        A_FIXED: rdata_q <= shadow_fixed_value_o;
                        A_COUNTER: rdata_q <= shadow_counter_init_o;
                        A_PRBS: rdata_q <= {1'b0,shadow_prbs_seed_o};
                        A_PACKET_WORDS: rdata_q <= {19'd0,shadow_packet_words_o};
                        A_OPTIONS: rdata_q <= {31'd0,shadow_continuous_o};
                        A_CONFIG_VERSION: rdata_q <= shadow_config_version_o;
                        A_LIVE_STATUS: rdata_q <= {26'd0,source_reset_busy_i,stop_pending_i,active_config_valid_i,pending_valid_i,idle_i,busy_i};
                        A_EVENT_FLAGS: rdata_q <= {28'd0,event_flags_q};
                        A_LIVE_STICKY: rdata_q <= {22'd0,sticky_error_i};
                        A_LIVE_ERROR_COUNT: rdata_q <= error_count_i;
                        A_LIVE_LAST_CODE: rdata_q <= {24'd0,last_error_code_i};
                        A_SNAP_STATUS: rdata_q <= snap_status_q;
                        A_SNAP_ACTIVE_VERSION: rdata_q <= snap_active_version_q;
                        A_SNAP_PACKET_SEQ: rdata_q <= snap_packet_seq_q;
                        A_SNAP_TOTAL_LO: rdata_q <= snap_total_q[31:0];
                        A_SNAP_TOTAL_HI: rdata_q <= snap_total_q[63:32];
                        A_SNAP_LAST_COMPLETED: rdata_q <= {19'd0,snap_last_completed_q};
                        A_SNAP_STICKY: rdata_q <= {22'd0,snap_sticky_q};
                        A_SNAP_ERROR_COUNT: rdata_q <= snap_error_count_q;
                        A_SNAP_LAST_CODE: rdata_q <= {24'd0,snap_last_code_q};
                        A_SNAP_EVENT_FLAGS: rdata_q <= {28'd0,snap_event_flags_q};
                        A_SNAP_META: rdata_q <= {snapshot_sequence_q,snapshot_valid_q};
                        default: begin rdata_q <= 32'd0; rresp_q <= AXI_SLVERR; end
                    endcase
                end
            end else if (rvalid_q && S_AXI_RREADY) begin
                rvalid_q <= 1'b0;
            end
        end
    end

    wire unused_prot = ^S_AXI_AWPROT ^ ^S_AXI_ARPROT;
endmodule
