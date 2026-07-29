`timescale 1ns/1ps

module tb_capture_controller_negative;
    logic axi_clk=0,adc_clk=0,axi_rst=1,adc_rst=1;
    always #10 axi_clk=~axi_clk;
    always #9 adc_clk=~adc_clk;
    logic command_commit_i,command_start_i,command_stop_abort_i,command_soft_reset_i;
    logic [1:0] shadow_source_mode_i=1;logic shadow_capture_format_i=0;
    logic [31:0] shadow_sample_count_i=164160,shadow_discard_count_i=320;
    logic [11:0] shadow_fixed_code_i=12'h555;logic [30:0] shadow_prbs_seed_i=31'h1;
    logic shadow_dma_source_i=1,producer_active_adc_i=0,producer_done_adc_i=0,fatal_adc_i=0;
    logic packetizer_busy_axi_i=0;
    logic capture_start_adc_o,capture_abort_adc_o;logic [1:0] active_source_mode_adc_o;
    logic active_capture_format_adc_o;logic [31:0] active_sample_count_adc_o,active_discard_count_adc_o;
    logic [11:0] active_fixed_code_adc_o;logic [30:0] active_prbs_seed_adc_o;
    logic packetizer_start_axi_o,packetizer_abort_axi_o;logic [31:0] active_config_version_axi_o;
    logic [1:0] active_source_mode_axi_o;logic active_capture_format_axi_o;logic [31:0] active_sample_count_axi_o;
    logic active_dma_source_axi_o,config_valid_axi_o,commit_pending_axi_o;
    logic producer_active_axi_o,producer_done_axi_o,fatal_adc_axi_o;logic [2:0] error_events_axi_o;logic [7:0] error_code_axi_o;
    integer commit_errors,start_errors,start_pulses;

    m3_capture_controller dut(.*);

    always @(posedge axi_clk) if(!axi_rst) begin
        if(error_events_axi_o[0])commit_errors<=commit_errors+1;
        if(error_events_axi_o[1])start_errors<=start_errors+1;
        if(packetizer_start_axi_o)start_pulses<=start_pulses+1;
    end

    task automatic pulse_commit;
        begin @(negedge axi_clk);command_commit_i=1;@(negedge axi_clk);command_commit_i=0;end
    endtask
    task automatic pulse_start;
        begin @(negedge axi_clk);command_start_i=1;@(negedge axi_clk);command_start_i=0;end
    endtask

    initial begin
        command_commit_i=0;command_start_i=0;command_stop_abort_i=0;command_soft_reset_i=0;
        commit_errors=0;start_errors=0;start_pulses=0;
        repeat(5)@(posedge axi_clk);axi_rst=0;repeat(5)@(posedge adc_clk);adc_rst=0;

        pulse_commit();wait(config_valid_axi_o&&!commit_pending_axi_o);repeat(3)@(posedge axi_clk);
        if(active_config_version_axi_o!=1||!active_dma_source_axi_o||active_sample_count_axi_o!=164160||
           active_sample_count_adc_o!=164160||active_discard_count_adc_o!=320)
            $fatal(1,"extended count CDC commit failed");
        $display("G_M3_EXTENDED_COUNT_CDC_PASS count=%0d discard=%0d",active_sample_count_adc_o,active_discard_count_adc_o);

        packetizer_busy_axi_i=1;
        pulse_commit();repeat(3)@(posedge axi_clk);
        if(commit_errors!=1||active_config_version_axi_o!=1)$fatal(1,"commit while active was not rejected");
        pulse_start();repeat(3)@(posedge axi_clk);
        if(start_errors!=1||start_pulses!=0)$fatal(1,"start while packetizer busy was not rejected");

        packetizer_busy_axi_i=0;
        @(negedge axi_clk);command_commit_i=1;command_start_i=1;
        @(negedge axi_clk);command_commit_i=0;command_start_i=0;
        repeat(3)@(posedge axi_clk);
        if(commit_errors!=2||start_errors!=2||active_config_version_axi_o!=1||start_pulses!=0)
            $fatal(1,"combined commit/start was not rejected atomically");

        pulse_start();repeat(3)@(posedge axi_clk);
        if(start_pulses!=1)$fatal(1,"idle start was incorrectly rejected");

        $display("M3_CAPTURE_CONTROLLER_NEGATIVE_PASS");
        $finish;
    end
endmodule
