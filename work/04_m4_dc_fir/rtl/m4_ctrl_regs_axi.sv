`timescale 1ns/1ps

module m4_ctrl_regs_axi #(
    parameter integer C_S_AXI_DATA_WIDTH = 32,
    parameter integer C_S_AXI_ADDR_WIDTH = 16
) (
    input  wire S_AXI_ACLK,
    input  wire S_AXI_ARESETN,
    input  wire [C_S_AXI_ADDR_WIDTH-1:0] S_AXI_AWADDR,
    input  wire [2:0] S_AXI_AWPROT,
    input  wire S_AXI_AWVALID,
    output wire S_AXI_AWREADY,
    input  wire [C_S_AXI_DATA_WIDTH-1:0] S_AXI_WDATA,
    input  wire [(C_S_AXI_DATA_WIDTH/8)-1:0] S_AXI_WSTRB,
    input  wire S_AXI_WVALID,
    output wire S_AXI_WREADY,
    output reg [1:0] S_AXI_BRESP,
    output reg S_AXI_BVALID,
    input  wire S_AXI_BREADY,
    input  wire [C_S_AXI_ADDR_WIDTH-1:0] S_AXI_ARADDR,
    input  wire [2:0] S_AXI_ARPROT,
    input  wire S_AXI_ARVALID,
    output wire S_AXI_ARREADY,
    output reg [C_S_AXI_DATA_WIDTH-1:0] S_AXI_RDATA,
    output reg [1:0] S_AXI_RRESP,
    output reg S_AXI_RVALID,
    input  wire S_AXI_RREADY,
    input  wire m4_idle_i,
    input  wire packetizer_busy_i,
    input  wire pipeline_unsettled_i,
    input  wire input_fire_i,
    input  wire input_stall_i,
    input  wire input_overflow_event_i,
    input  wire input_drop_event_i,
    input  wire output_fire_i,
    input  wire output_sat_pos_event_i,
    input  wire output_sat_neg_event_i,
    input  wire debug_drop_event_i,
    output reg [1:0] active_mode_o,
    output reg [31:0] config_version_o,
    output reg algorithm_state_clear_o,
    output reg status_clear_o,
    output wire irq_o
);
    localparam [31:0] VERSION = 32'h0004_0100;
    localparam [31:0] CAPABILITY = 32'h0001_3F3F;
    reg [31:0] shadow_control_q, active_control_q;
    reg [31:0] error_sticky_q;
    reg [31:0] commit_reject_count_q, input_overflow_count_q, input_drop_count_q;
    reg [31:0] input_stall_cycles_q, input_sample_count_q, output_sample_count_q;
    reg [31:0] output_sat_pos_count_q, output_sat_neg_count_q, debug_drop_count_q;
    reg [31:0] max_consecutive_stall_q, consecutive_stall_q;
    wire write_fire = S_AXI_AWVALID && S_AXI_WVALID && !S_AXI_BVALID;
    wire read_fire = S_AXI_ARVALID && !S_AXI_RVALID;
    wire command_write = write_fire && (S_AXI_AWADDR[15:0] == 16'h0014) && S_AXI_WSTRB[0];
    wire command_commit = command_write && S_AXI_WDATA[0];
    wire command_algorithm_clear = command_write && S_AXI_WDATA[1];
    wire command_status_clear = command_write && S_AXI_WDATA[2];
    wire control_busy = !m4_idle_i || packetizer_busy_i;
    wire commit_accept = command_commit && !control_busy;
    wire algorithm_clear_accept = command_algorithm_clear && !control_busy;
    wire command_reject = (command_commit || command_algorithm_clear) && control_busy;

    function automatic [31:0] sat_inc(input [31:0] value);
        sat_inc = (&value) ? value : value + 32'd1;
    endfunction

    function automatic [31:0] read_mux(input [15:0] address);
        begin
            case (address)
                16'h0000: read_mux = VERSION;
                16'h0004: read_mux = CAPABILITY;
                16'h0010: read_mux = shadow_control_q;
                16'h0018: read_mux = {24'd0,pipeline_unsettled_i,control_busy,packetizer_busy_i,m4_idle_i,4'd0};
                16'h001C: read_mux = config_version_o;
                16'h0020: read_mux = error_sticky_q;
                16'h0024: read_mux = commit_reject_count_q;
                16'h0028: read_mux = input_overflow_count_q;
                16'h002C: read_mux = input_drop_count_q;
                16'h0034: read_mux = input_stall_cycles_q;
                16'h0038: read_mux = input_sample_count_q;
                16'h003C: read_mux = output_sample_count_q;
                16'h0040: read_mux = output_sat_pos_count_q;
                16'h0044: read_mux = output_sat_neg_count_q;
                16'h0048: read_mux = debug_drop_count_q;
                16'h004C: read_mux = max_consecutive_stall_q;
                16'h0050: read_mux = active_control_q;
                16'h8000: read_mux = {debug_drop_count_q[15:0],output_sample_count_q[15:0]};
                default: read_mux = 32'd0;
            endcase
        end
    endfunction

    assign S_AXI_AWREADY = !S_AXI_BVALID && S_AXI_WVALID;
    assign S_AXI_WREADY = !S_AXI_BVALID && S_AXI_AWVALID;
    assign S_AXI_ARREADY = !S_AXI_RVALID;
    assign irq_o = |error_sticky_q;
    wire unused_prot = ^{S_AXI_AWPROT,S_AXI_ARPROT};

    always @(posedge S_AXI_ACLK) begin
        if (!S_AXI_ARESETN) begin
            S_AXI_BRESP <= 2'b00; S_AXI_BVALID <= 1'b0;
            S_AXI_RDATA <= 32'd0; S_AXI_RRESP <= 2'b00; S_AXI_RVALID <= 1'b0;
            shadow_control_q <= 32'd0; active_control_q <= 32'd0; active_mode_o <= 2'd0;
            config_version_o <= 32'd0; algorithm_state_clear_o <= 1'b0; status_clear_o <= 1'b0;
            error_sticky_q <= 32'd0; commit_reject_count_q <= 32'd0;
            input_overflow_count_q <= 32'd0; input_drop_count_q <= 32'd0;
            input_stall_cycles_q <= 32'd0; input_sample_count_q <= 32'd0;
            output_sample_count_q <= 32'd0; output_sat_pos_count_q <= 32'd0;
            output_sat_neg_count_q <= 32'd0; debug_drop_count_q <= 32'd0;
            max_consecutive_stall_q <= 32'd0; consecutive_stall_q <= 32'd0;
        end else begin
            algorithm_state_clear_o <= 1'b0;
            status_clear_o <= command_status_clear;
            if (S_AXI_BVALID && S_AXI_BREADY) S_AXI_BVALID <= 1'b0;
            if (write_fire) begin
                S_AXI_BVALID <= 1'b1; S_AXI_BRESP <= 2'b00;
                if (S_AXI_AWADDR[15:0] == 16'h0010) begin
                    if (S_AXI_WSTRB[0]) shadow_control_q[7:0] <= S_AXI_WDATA[7:0];
                    if (S_AXI_WSTRB[1]) shadow_control_q[15:8] <= S_AXI_WDATA[15:8];
                    if (S_AXI_WSTRB[2]) shadow_control_q[23:16] <= S_AXI_WDATA[23:16];
                    if (S_AXI_WSTRB[3]) shadow_control_q[31:24] <= S_AXI_WDATA[31:24];
                end
            end
            if (S_AXI_RVALID && S_AXI_RREADY) S_AXI_RVALID <= 1'b0;
            if (read_fire) begin
                S_AXI_RDATA <= read_mux(S_AXI_ARADDR[15:0]);
                S_AXI_RRESP <= 2'b00; S_AXI_RVALID <= 1'b1;
            end

            if (commit_accept) begin
                active_control_q <= shadow_control_q;
                if (active_mode_o != shadow_control_q[1:0]) begin
                    active_mode_o <= shadow_control_q[1:0];
                    config_version_o <= config_version_o + 32'd1;
                    algorithm_state_clear_o <= 1'b1;
                end
            end
            if (algorithm_clear_accept) algorithm_state_clear_o <= 1'b1;

            if (command_status_clear) begin
                error_sticky_q <= 32'd0; commit_reject_count_q <= 32'd0;
                input_overflow_count_q <= 32'd0; input_drop_count_q <= 32'd0;
                input_stall_cycles_q <= 32'd0; input_sample_count_q <= 32'd0;
                output_sample_count_q <= 32'd0; output_sat_pos_count_q <= 32'd0;
                output_sat_neg_count_q <= 32'd0; debug_drop_count_q <= 32'd0;
                max_consecutive_stall_q <= 32'd0; consecutive_stall_q <= 32'd0;
            end
            if (command_reject) begin error_sticky_q[0] <= 1'b1; commit_reject_count_q <= sat_inc(commit_reject_count_q); end
            if (input_overflow_event_i) begin error_sticky_q[1] <= 1'b1; input_overflow_count_q <= sat_inc(input_overflow_count_q); end
            if (input_drop_event_i) begin error_sticky_q[2] <= 1'b1; input_drop_count_q <= sat_inc(input_drop_count_q); end
            if (input_stall_i) begin
                error_sticky_q[3] <= 1'b1;
                input_stall_cycles_q <= sat_inc(input_stall_cycles_q);
                consecutive_stall_q <= sat_inc(consecutive_stall_q);
                if (sat_inc(consecutive_stall_q) > max_consecutive_stall_q)
                    max_consecutive_stall_q <= sat_inc(consecutive_stall_q);
            end else consecutive_stall_q <= 32'd0;
            if (input_fire_i) input_sample_count_q <= sat_inc(input_sample_count_q);
            if (output_fire_i) output_sample_count_q <= sat_inc(output_sample_count_q);
            if (output_sat_pos_event_i) output_sat_pos_count_q <= sat_inc(output_sat_pos_count_q);
            if (output_sat_neg_event_i) output_sat_neg_count_q <= sat_inc(output_sat_neg_count_q);
            if (debug_drop_event_i) debug_drop_count_q <= sat_inc(debug_drop_count_q);
        end
    end
endmodule
