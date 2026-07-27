`timescale 1ns/1ps

module m2_stream_subsystem #(
    parameter integer C_S_AXI_DATA_WIDTH = 32,
    parameter integer C_S_AXI_ADDR_WIDTH = 16
) (
    (* X_INTERFACE_INFO = "xilinx.com:signal:clock:1.0 S_AXI_ACLK CLK",
       X_INTERFACE_PARAMETER = "ASSOCIATED_BUSIF S_AXI:M_AXIS, ASSOCIATED_RESET S_AXI_ARESETN" *)
    input logic S_AXI_ACLK,
    (* X_INTERFACE_INFO = "xilinx.com:signal:reset:1.0 S_AXI_ARESETN RST",
       X_INTERFACE_PARAMETER = "POLARITY ACTIVE_LOW" *)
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
    input logic S_AXI_RREADY,

    (* X_INTERFACE_INFO = "xilinx.com:interface:axis:1.0 M_AXIS TDATA" *) output logic [31:0] M_AXIS_TDATA,
    (* X_INTERFACE_INFO = "xilinx.com:interface:axis:1.0 M_AXIS TKEEP" *) output logic [3:0] M_AXIS_TKEEP,
    (* X_INTERFACE_INFO = "xilinx.com:interface:axis:1.0 M_AXIS TVALID" *) output logic M_AXIS_TVALID,
    (* X_INTERFACE_INFO = "xilinx.com:interface:axis:1.0 M_AXIS TREADY" *) input logic M_AXIS_TREADY,
    (* X_INTERFACE_INFO = "xilinx.com:interface:axis:1.0 M_AXIS TLAST",
       X_INTERFACE_PARAMETER = "XIL_INTERFACENAME M_AXIS, TDATA_NUM_BYTES 4, HAS_TKEEP 1, HAS_TLAST 1" *)
    output logic M_AXIS_TLAST,

    output logic dbg_busy_o,
    output logic dbg_stop_pending_o,
    output logic [31:0] dbg_packet_seq_o,
    output logic dbg_source_reset_o
);
    logic [2:0] shadow_mode;
    logic [31:0] shadow_fixed;
    logic [31:0] shadow_counter;
    logic [30:0] shadow_prbs;
    logic [12:0] shadow_words;
    logic shadow_continuous;
    logic [31:0] shadow_version;
    logic cfg_commit, start, stop, error_clear, soft_reset, snapshot;
    logic source_reset, source_reset_busy;
    logic [31:0] m1_tdata;
    logic m1_tvalid, m1_tready, m1_tlast;
    logic commit_accept, config_apply, commit_conflict;
    logic pending_valid, active_valid;
    logic [31:0] active_version;
    logic busy, idle, stop_pending;
    logic [31:0] packet_seq;
    logic [63:0] total_count;
    logic [12:0] last_words;
    logic [9:0] sticky_error;
    logic [31:0] error_count;
    logic [7:0] last_error_code;

    m2_ctrl_regs_axi u_ctrl (
        .shadow_mode_o(shadow_mode),.shadow_fixed_value_o(shadow_fixed),
        .shadow_counter_init_o(shadow_counter),.shadow_prbs_seed_o(shadow_prbs),
        .shadow_packet_words_o(shadow_words),.shadow_continuous_o(shadow_continuous),
        .shadow_config_version_o(shadow_version),.cfg_commit_o(cfg_commit),.start_o(start),
        .stop_o(stop),.error_clear_o(error_clear),.source_soft_reset_o(soft_reset),
        .status_snapshot_o(snapshot),.commit_accept_i(commit_accept),.config_apply_i(config_apply),
        .commit_conflict_i(commit_conflict),.pending_valid_i(pending_valid),
        .active_config_valid_i(active_valid),.active_config_version_i(active_version),
        .busy_i(busy),.idle_i(idle),.stop_pending_i(stop_pending),.packet_seq_i(packet_seq),
        .total_transfer_count_i(total_count),.last_completed_words_i(last_words),
        .sticky_error_i(sticky_error),.error_count_i(error_count),.last_error_code_i(last_error_code),
        .source_reset_busy_i(source_reset_busy),.S_AXI_ACLK(S_AXI_ACLK),
        .S_AXI_ARESETN(S_AXI_ARESETN),.S_AXI_AWADDR(S_AXI_AWADDR),.S_AXI_AWPROT(S_AXI_AWPROT),
        .S_AXI_AWVALID(S_AXI_AWVALID),.S_AXI_AWREADY(S_AXI_AWREADY),.S_AXI_WDATA(S_AXI_WDATA),
        .S_AXI_WSTRB(S_AXI_WSTRB),.S_AXI_WVALID(S_AXI_WVALID),.S_AXI_WREADY(S_AXI_WREADY),
        .S_AXI_BRESP(S_AXI_BRESP),.S_AXI_BVALID(S_AXI_BVALID),.S_AXI_BREADY(S_AXI_BREADY),
        .S_AXI_ARADDR(S_AXI_ARADDR),.S_AXI_ARPROT(S_AXI_ARPROT),.S_AXI_ARVALID(S_AXI_ARVALID),
        .S_AXI_ARREADY(S_AXI_ARREADY),.S_AXI_RDATA(S_AXI_RDATA),.S_AXI_RRESP(S_AXI_RRESP),
        .S_AXI_RVALID(S_AXI_RVALID),.S_AXI_RREADY(S_AXI_RREADY)
    );

    m2_source_reset_ctrl u_source_reset (
        .clk(S_AXI_ACLK),.hard_reset_i(!S_AXI_ARESETN),.soft_reset_pulse_i(soft_reset),
        .source_reset_o(source_reset),.source_reset_busy_o(source_reset_busy)
    );

    m1_top u_m1 (
        .clk(S_AXI_ACLK),.rst(source_reset),.cfg_commit_i(cfg_commit),.start_i(start),
        .stop_i(stop),.error_clear_i(error_clear),.shadow_mode_i(shadow_mode),
        .shadow_fixed_value_i(shadow_fixed),.shadow_counter_init_i(shadow_counter),
        .shadow_prbs_seed_i(shadow_prbs),.shadow_packet_words_i(shadow_words),
        .shadow_continuous_i(shadow_continuous),.shadow_config_version_i(shadow_version),
        .m_axis_tdata(m1_tdata),.m_axis_tvalid(m1_tvalid),.m_axis_tready(m1_tready),
        .m_axis_tlast(m1_tlast),.commit_accept_o(commit_accept),.config_apply_o(config_apply),
        .commit_conflict_o(commit_conflict),.pending_valid_o(pending_valid),
        .active_config_valid_o(active_valid),.active_config_version_o(active_version),
        .busy_o(busy),.idle_o(idle),.stop_pending_o(stop_pending),.packet_seq_o(packet_seq),
        .total_transfer_count_o(total_count),.last_completed_words_o(last_words),
        .sticky_error_o(sticky_error),.error_count_o(error_count),.last_error_code_o(last_error_code)
    );

    m2_axis_dma_adapter u_adapter (
        .m1_tdata_i(m1_tdata),.m1_tvalid_i(m1_tvalid),.m1_tready_o(m1_tready),
        .m1_tlast_i(m1_tlast),.dma_tdata_o(M_AXIS_TDATA),.dma_tkeep_o(M_AXIS_TKEEP),
        .dma_tvalid_o(M_AXIS_TVALID),.dma_tready_i(M_AXIS_TREADY),.dma_tlast_o(M_AXIS_TLAST)
    );

    assign dbg_busy_o = busy;
    assign dbg_stop_pending_o = stop_pending;
    assign dbg_packet_seq_o = packet_seq;
    assign dbg_source_reset_o = source_reset;

    wire unused_snapshot = snapshot;
endmodule
