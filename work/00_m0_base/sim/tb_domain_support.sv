`timescale 1ns/1ps

module tb_domain_support;
    logic axi_clk=0, proc_clk=0, adc_clk=0;
    logic axi_reset=1, system_reset_request=1;
    logic axi_ready, proc_ready_sync, adc_ready_sync, proc_reset, adc_reset;
    always #5 axi_clk=~axi_clk;
    always #7 proc_clk=~proc_clk;
    always #11 adc_clk=~adc_clk;
    m0_domain_support dut(
        .axi_clk(axi_clk),.proc_clk(proc_clk),.adc_clk(adc_clk),
        .axi_reset(axi_reset),.system_reset_request(system_reset_request),
        .axi_ready_o(axi_ready),.proc_ready_sync_o(proc_ready_sync),
        .adc_ready_sync_o(adc_ready_sync),.proc_reset_o(proc_reset),.adc_reset_o(adc_reset));

    initial begin
        #13.2 axi_reset=0; system_reset_request=0;
        @(posedge axi_clk); #0.1 if(axi_ready) $fatal(1,"axi_ready early at cycle 1");
        @(posedge axi_clk); #0.1 if(!axi_ready) $fatal(1,"axi_ready absent after cycle 2");
        wait(proc_ready_sync && adc_ready_sync);
        if(proc_reset || adc_reset) $fatal(1,"domain reset still asserted after ready");
        #3 system_reset_request=1;
        #0.1 if(!proc_reset || !adc_reset) $fatal(1,"domain reset async assertion failed");
        repeat(2) @(posedge axi_clk); #0.1;
        if(proc_ready_sync || adc_ready_sync) $fatal(1,"synchronized ready did not clear");
        system_reset_request=0;
        wait(proc_ready_sync && adc_ready_sync);
        #1 axi_reset=1;
        #0.1 if(axi_ready || proc_ready_sync || adc_ready_sync) $fatal(1,"axi-domain ready reset failed");
        begin integer pass_fd; pass_fd=$fopen("m0_test.pass","w"); $fdisplay(pass_fd,"PASS"); $fclose(pass_fd); end
        $display("TB_DOMAIN_SUPPORT_PASS");
        $finish;
    end
endmodule
