`timescale 1ns/1ps

module tb_m5m7_io;
    logic clk=0;always #5 clk=~clk;logic rst_n=0;integer errors=0;
    task automatic check(input logic condition,input [8*80-1:0] message);if(!condition)begin $display("FAIL: %0s",message);errors=errors+1;end endtask
    initial begin #200000;$display("M5M7_IO_RTL_FAIL timeout");$finish;end

    logic a_clear,a_sv,a_mr,a_ov,a_drop;logic signed [17:0] a_sd;logic [63:0] a_idx;
    wire a_sr,a_mv,a_ml;wire signed [17:0] a_md;wire [63:0] a_fid,a_midx,a_cap;wire [15:0] a_prof;
    wire [31:0] a_cfg,a_err,a_drops,a_count,a_m3,a_m4;wire [1:0] a_src;
    m4_to_m5_adapter u_adapter(.clk(clk),.rst_n(rst_n),.clear_i(a_clear),.s_valid(a_sv),.s_ready(a_sr),.s_data(a_sd),
        .s_sample_index(a_idx),.s_source_id(2'd2),.s_m3_config_version(32'd3),.s_m4_config_version(32'd4),
        .capture_id_i(64'd55),.upstream_overflow_event_i(a_ov),.upstream_drop_event_i(a_drop),
        .active_profile_id_i(16'd7),.active_config_version_i(32'd9),.frame_length_i(16'd4),
        .m_valid(a_mv),.m_ready(a_mr),.m_data(a_md),.m_last(a_ml),.m_frame_id(a_fid),.m_profile_id(a_prof),
        .m_config_version(a_cfg),.m_sample_index(a_midx),.m_capture_id(a_cap),.m_source_id(a_src),
        .m_m3_config_version(a_m3),.m_m4_config_version(a_m4),.m_error_flags(a_err),.drop_count_o(a_drops),.valid_sample_count_o(a_count));

    logic [159:0] shadow;logic cfg_apply,cfg_idle,cfg_boundary;wire [159:0] active;wire [31:0] cfg_version;wire cfg_accept,cfg_reject;
    m5m7_config_bank u_cfg(.clk(clk),.rst_n(rst_n),.shadow_config_i(shadow),.apply_i(cfg_apply),.idle_i(cfg_idle),
        .frame_boundary_i(cfg_boundary),.active_config_o(active),.config_version_o(cfg_version),.apply_accept_o(cfg_accept),.apply_reject_o(cfg_reject));

    logic rec_clear,rec_capture,rec_ready;wire rec_valid;wire [1023:0] rec_data;
    m7_result_record u_record(.clk(clk),.rst_n(rst_n),.clear_i(rec_clear),.capture_i(rec_capture),.frame_id_i(64'h1234),
        .profile_id_i(16'h22),.config_version_i(32'h33),.status_flags_i(32'h44),.error_flags_i(32'h55),
        .fs_effective_hz_i(64'd50000000),.fundamental_frequency_mhz_i(64'd123456789),
        .fundamental_amplitude_q31_i(32'sd100),.fundamental_phase_q29_i(-32'sd20),.rms_q31_i(32'sd70),.dc_q31_i(-32'sd3),
        .harmonic_amplitudes_q31_i(160'h0102030405060708090A0B0C0D0E0F1011121314),.thd_ppm_i(32'd123),.decision_i(32'hABC),
        .sample_counter_i(64'd999),.capture_id_i(64'd55),.valid_sample_count_i(32'd1024),.drop_count_i(32'd0),
        .fft_block_exponent_i(8'd4),.fft_scaling_schedule_i(16'h155),.window_mode_i(8'd1),.decimation_profile_i(8'd0),
        .record_valid_o(rec_valid),.record_ready_i(rec_ready),.record_o(rec_data));

    logic [1:0] mux_sel;logic mux_safe,mux_mr;wire mux_mv,mux_bad;wire signed [23:0] mux_md;wire r0,r1,r2;
    m7_source_mux u_mux(.source_select_i(mux_sel),.safe_mode_i(mux_safe),.s0_valid(1'b1),.s0_ready(r0),.s0_data(24'sd10),
        .s1_valid(1'b1),.s1_ready(r1),.s1_data(-24'sd20),.s2_valid(1'b1),.s2_ready(r2),.s2_data(24'sd30),
        .m_valid(mux_mv),.m_ready(mux_mr),.m_data(mux_md),.invalid_select_o(mux_bad));

    logic dac_enable,dac_safe,dac_valid;logic signed [23:0] dac_sample;wire [13:0] dac_code;wire dac_overflow,dac_underrun,dac_safe_active;
    m7_dac_formatter u_dac(.clk(clk),.rst_n(rst_n),.enable_i(dac_enable),.safe_mode_i(dac_safe),.sample_valid_i(dac_valid),
        .sample_i(dac_sample),.gain_q15_i(18'sd32768),.right_shift_i(4'd0),.dac_code_o(dac_code),
        .overflow_o(dac_overflow),.underrun_o(dac_underrun),.safe_active_o(dac_safe_active));

    integer accepted;integer i;logic [17:0] held_data;
    always @(posedge clk)if(a_mv&&a_mr)begin
        check(a_md==accepted,"adapter sample order");check(a_prof==7&&a_cfg==9&&a_cap==55&&a_m3==3&&a_m4==4,"adapter metadata");
        check(a_fid==(accepted/4),"adapter frame id");check(a_ml==((accepted%4)==3),"adapter frame boundary");accepted=accepted+1;
    end
    initial begin
        a_clear=0;a_sv=0;a_mr=1;a_ov=0;a_drop=0;a_sd=0;a_idx=0;
        shadow=0;cfg_apply=0;cfg_idle=0;cfg_boundary=0;rec_clear=0;rec_capture=0;rec_ready=1;
        mux_sel=0;mux_safe=0;mux_mr=1;dac_enable=0;dac_safe=0;dac_valid=0;dac_sample=0;
        repeat(4)@(posedge clk);@(negedge clk);rst_n=1;repeat(2)@(posedge clk);
        $display("IO_STAGE=CONFIG");@(negedge clk);shadow=160'h12345;cfg_idle=1;cfg_apply=1;@(posedge clk);#1;check(cfg_accept&&active==160'h12345&&cfg_version==1,"config idle apply");
        @(negedge clk);cfg_apply=0;cfg_idle=0;@(negedge clk);cfg_apply=1;@(posedge clk);#1;check(cfg_reject&&cfg_version==1,"config busy reject");
        @(negedge clk);cfg_apply=0;cfg_boundary=1;shadow=160'hABCDE;@(negedge clk);cfg_apply=1;@(posedge clk);#1;check(cfg_accept&&active==160'hABCDE&&cfg_version==2,"config boundary apply");
        @(negedge clk);cfg_apply=0;cfg_boundary=0;

        $display("IO_STAGE=ADAPTER");accepted=0;
        for(i=0;i<8;i=i+1)begin
            @(negedge clk);a_sv=1;a_sd=i;a_idx=100+i;a_ov=(i==5);a_drop=(i==6);
            while(!a_sr)@(negedge clk);@(posedge clk);
            @(negedge clk);a_sv=0;a_ov=0;a_drop=0;
            if(i==1)begin a_mr=0;held_data=a_md;repeat(3)begin @(posedge clk);#1;check(a_mv&&a_md==held_data,"adapter stall stability");end @(negedge clk);a_mr=1;end
        end
        @(negedge clk);a_sv=0;a_ov=0;a_drop=0;wait(accepted==8);#1;check(a_drops==1,"adapter drop observable");

        $display("IO_STAGE=RECORD");@(negedge clk);rec_capture=1;@(posedge clk);@(negedge clk);rec_capture=0;#1;
        check(rec_valid&&rec_data[31:0]==32'h4D353752&&rec_data[127:64]==64'h1234&&rec_data[143:128]==16'h22,"result record required fields");

        $display("IO_STAGE=MUX_DAC");mux_sel=1;#1;check(mux_mv&&mux_md==-20&&r1&&!mux_bad,"source mux select");mux_sel=3;#1;check(mux_bad&&mux_md==0,"source mux invalid safe zero");mux_safe=1;#1;check(mux_md==0&&!mux_bad,"source mux safe mode");
        check(dac_code==14'h2000,"DAC reset/disable safe code");
        @(negedge clk);dac_enable=1;dac_valid=1;dac_sample=-8192;@(posedge clk);#1;check(dac_code==14'h0000&&!dac_overflow&&!dac_safe_active,"DAC minimum");
        @(negedge clk);dac_sample=8191;@(posedge clk);#1;check(dac_code==14'h3FFF&&!dac_overflow,"DAC maximum");
        @(negedge clk);dac_sample=10000;@(posedge clk);#1;check(dac_code==14'h3FFF&&dac_overflow,"DAC positive saturation");
        @(negedge clk);dac_valid=0;@(posedge clk);#1;check(dac_code==14'h2000&&dac_underrun&&dac_safe_active,"DAC underrun safe code");
        @(negedge clk);dac_enable=0;@(posedge clk);#1;check(dac_code==14'h2000,"DAC disable safe code");
        if(errors==0)$display("M5M7_IO_RTL_PASS");else $display("M5M7_IO_RTL_FAIL errors=%0d",errors);$finish;
    end
endmodule
