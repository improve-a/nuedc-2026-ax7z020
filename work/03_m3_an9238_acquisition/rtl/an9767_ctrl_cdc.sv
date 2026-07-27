`timescale 1ns/1ps

module an9767_ctrl_cdc (
    input  logic axi_clk_i,input logic axi_rst_i,input logic dac_clk_i,input logic dac_rst_i,
    input  logic command_commit_i,input logic command_start_i,input logic command_stop_i,input logic command_force_mid_i,
    input  logic [2:0] shadow_mode_i,input logic [13:0] shadow_fixed_code_i,
    input  logic [13:0] shadow_low_code_i,input logic [13:0] shadow_high_code_i,input logic [31:0] shadow_half_period_i,
    input  logic [13:0] shadow_ramp_min_i,input logic [13:0] shadow_ramp_max_i,input logic [13:0] shadow_ramp_step_i,
    input  logic [31:0] shadow_ramp_divider_i,input logic [13:0] shadow_sine_amplitude_i,input logic [31:0] shadow_phase_step_i,
    output logic dac_config_commit_o,output logic dac_start_o,output logic dac_stop_o,output logic dac_force_mid_o,
    output logic [2:0] dac_mode_o,output logic [13:0] dac_fixed_code_o,output logic [13:0] dac_low_code_o,
    output logic [13:0] dac_high_code_o,output logic [31:0] dac_half_period_o,output logic [13:0] dac_ramp_min_o,
    output logic [13:0] dac_ramp_max_o,output logic [13:0] dac_ramp_step_o,output logic [31:0] dac_ramp_divider_o,
    output logic [13:0] dac_sine_amplitude_o,output logic [31:0] dac_phase_step_o,
    output logic axi_commit_busy_o,output logic axi_commit_busy_reject_o
);
    localparam integer CONFIG_W=197;
    logic [CONFIG_W-1:0] config_hold_q,dest_config;
    logic src_send_q,src_rcv,dest_req;

    always_ff @(posedge axi_clk_i) begin
        if(axi_rst_i) begin
            src_send_q<=0;axi_commit_busy_reject_o<=0;
            config_hold_q<={m3_pkg::DAC_MODE_FIXED_MID,m3_pkg::DAC_MID,14'h1ff0,14'h2010,32'd5000,
                m3_pkg::DAC_SAFE_MIN,m3_pkg::DAC_SAFE_MAX,14'd1,32'd5000,14'h0010,32'd85899};
        end else begin
            axi_commit_busy_reject_o<=0;
            if(src_send_q&&src_rcv)src_send_q<=0;
            if(command_commit_i) begin
                if(src_send_q||src_rcv)axi_commit_busy_reject_o<=1;
                else begin
                    config_hold_q<={shadow_mode_i,shadow_fixed_code_i,shadow_low_code_i,shadow_high_code_i,
                        shadow_half_period_i,shadow_ramp_min_i,shadow_ramp_max_i,shadow_ramp_step_i,
                        shadow_ramp_divider_i,shadow_sine_amplitude_i,shadow_phase_step_i};
                    src_send_q<=1;
                end
            end
        end
    end
    assign axi_commit_busy_o=src_send_q||src_rcv;

    xpm_cdc_handshake #(.DEST_EXT_HSK(0),.DEST_SYNC_FF(2),.INIT_SYNC_FF(1),.SIM_ASSERT_CHK(0),
        .SRC_SYNC_FF(2),.WIDTH(CONFIG_W)) u_config_handshake(
        .src_clk(axi_clk_i),.src_in(config_hold_q),.src_send(src_send_q),.src_rcv(src_rcv),
        .dest_clk(dac_clk_i),.dest_out(dest_config),.dest_req(dest_req),.dest_ack(1'b0));

    assign dac_config_commit_o=dest_req&&!dac_rst_i;
    assign {dac_mode_o,dac_fixed_code_o,dac_low_code_o,dac_high_code_o,dac_half_period_o,
        dac_ramp_min_o,dac_ramp_max_o,dac_ramp_step_o,dac_ramp_divider_o,dac_sine_amplitude_o,
        dac_phase_step_o}=dest_config;

    xpm_cdc_pulse #(.DEST_SYNC_FF(2),.INIT_SYNC_FF(1),.REG_OUTPUT(1),.RST_USED(1),.SIM_ASSERT_CHK(0)) u_start(
        .src_clk(axi_clk_i),.src_pulse(command_start_i),.dest_clk(dac_clk_i),.src_rst(axi_rst_i),.dest_rst(dac_rst_i),.dest_pulse(dac_start_o));
    xpm_cdc_pulse #(.DEST_SYNC_FF(2),.INIT_SYNC_FF(1),.REG_OUTPUT(1),.RST_USED(1),.SIM_ASSERT_CHK(0)) u_stop(
        .src_clk(axi_clk_i),.src_pulse(command_stop_i),.dest_clk(dac_clk_i),.src_rst(axi_rst_i),.dest_rst(dac_rst_i),.dest_pulse(dac_stop_o));
    xpm_cdc_pulse #(.DEST_SYNC_FF(2),.INIT_SYNC_FF(1),.REG_OUTPUT(1),.RST_USED(1),.SIM_ASSERT_CHK(0)) u_force_mid(
        .src_clk(axi_clk_i),.src_pulse(command_force_mid_i),.dest_clk(dac_clk_i),.src_rst(axi_rst_i),.dest_rst(dac_rst_i),.dest_pulse(dac_force_mid_o));
endmodule
