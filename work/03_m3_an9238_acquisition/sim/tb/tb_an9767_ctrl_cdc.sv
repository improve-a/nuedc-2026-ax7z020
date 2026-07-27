`timescale 1ns/1ps

module tb_an9767_ctrl_cdc;
    logic axi_clk=0,dac_clk=0,axi_rst=1,dac_rst=1;
    always #5 axi_clk=~axi_clk;
    always #7 dac_clk=~dac_clk;
    logic commit,start,stop,force_mid;
    logic [2:0] mode=0,mode_d;
    logic [13:0] fixed=14'h2000,low=14'h1ff0,high=14'h2010,rmin=14'h1f00,rmax=14'h2100,rstep=1,samp=14'h10;
    logic [13:0] fixed_d,low_d,high_d,rmin_d,rmax_d,rstep_d,samp_d;
    logic [31:0] half=5000,rdiv=5000,phase=85899,half_d,rdiv_d,phase_d;
    logic commit_d,start_d,stop_d,force_d,busy,reject;
    integer commit_count,start_count,stop_count,force_count,reject_count;

    always @(posedge axi_clk) begin
        if (reject) reject_count <= reject_count + 1;
    end

    an9767_ctrl_cdc dut(
        .axi_clk_i(axi_clk),.axi_rst_i(axi_rst),.dac_clk_i(dac_clk),.dac_rst_i(dac_rst),
        .command_commit_i(commit),.command_start_i(start),.command_stop_i(stop),.command_force_mid_i(force_mid),
        .shadow_mode_i(mode),.shadow_fixed_code_i(fixed),.shadow_low_code_i(low),.shadow_high_code_i(high),
        .shadow_half_period_i(half),.shadow_ramp_min_i(rmin),.shadow_ramp_max_i(rmax),.shadow_ramp_step_i(rstep),
        .shadow_ramp_divider_i(rdiv),.shadow_sine_amplitude_i(samp),.shadow_phase_step_i(phase),
        .dac_config_commit_o(commit_d),.dac_start_o(start_d),.dac_stop_o(stop_d),.dac_force_mid_o(force_d),
        .dac_mode_o(mode_d),.dac_fixed_code_o(fixed_d),.dac_low_code_o(low_d),.dac_high_code_o(high_d),
        .dac_half_period_o(half_d),.dac_ramp_min_o(rmin_d),.dac_ramp_max_o(rmax_d),
        .dac_ramp_step_o(rstep_d),.dac_ramp_divider_o(rdiv_d),.dac_sine_amplitude_o(samp_d),
        .dac_phase_step_o(phase_d),.axi_commit_busy_o(busy),.axi_commit_busy_reject_o(reject));

    always @(posedge dac_clk) begin
        if(commit_d)begin
            commit_count=commit_count+1;
            if({mode_d,fixed_d,low_d,high_d,half_d,rmin_d,rmax_d,rstep_d,rdiv_d,samp_d,phase_d}!==
               {mode,fixed,low,high,half,rmin,rmax,rstep,rdiv,samp,phase})$fatal(1,"CDC config was not atomic");
        end
        if(start_d)start_count=start_count+1;
        if(stop_d)stop_count=stop_count+1;
        if(force_d)force_count=force_count+1;
    end

    task automatic axi_pulse(input integer which);
        begin @(negedge axi_clk);commit=(which==0);start=(which==1);stop=(which==2);force_mid=(which==3);
        @(negedge axi_clk);commit=0;start=0;stop=0;force_mid=0;end
    endtask

    initial begin
        integer reject_before;
        commit=0;start=0;stop=0;force_mid=0;
        commit_count=0;start_count=0;stop_count=0;force_count=0;reject_count=0;
        repeat(6)@(posedge axi_clk);axi_rst=0;repeat(4)@(posedge dac_clk);dac_rst=0;
        mode=3;low=14'h1f20;high=14'h20e0;half=32'd1234;phase=32'h0123_4567;
        axi_pulse(0);
        wait(busy);reject_before=reject_count;axi_pulse(0);
        wait(!busy);repeat(4)@(posedge dac_clk);
        if(commit_count!=1||reject_count!=reject_before+1)
            $fatal(1,"commit CDC/reject count=%0d/%0d",commit_count,reject_count);

        mode=2;rmin=14'h1f10;rmax=14'h20f0;rstep=3;rdiv=77;
        axi_pulse(0);wait(!busy);repeat(3)@(posedge dac_clk);
        if(commit_count!=2||mode_d!=2||rdiv_d!=77)$fatal(1,"second atomic commit failed");

        axi_pulse(1);axi_pulse(2);axi_pulse(3);repeat(12)@(posedge dac_clk);
        if(start_count!=1||stop_count!=1||force_count!=1)$fatal(1,"command pulse CDC count mismatch");
        $display("M3_AN9767_CTRL_CDC_PASS");
        $finish;
    end
    initial begin #500_000;$fatal(1,"tb_an9767_ctrl_cdc timeout");end
endmodule
