`timescale 1ns/1ps

module tb_m3_ctrl_regs;
    logic S_AXI_ACLK=0, S_AXI_ARESETN=0;
    always #10 S_AXI_ACLK=~S_AXI_ACLK;
    logic [15:0] S_AXI_AWADDR; logic [2:0] S_AXI_AWPROT; logic S_AXI_AWVALID; logic S_AXI_AWREADY;
    logic [31:0] S_AXI_WDATA; logic [3:0] S_AXI_WSTRB; logic S_AXI_WVALID; logic S_AXI_WREADY;
    logic [1:0] S_AXI_BRESP; logic S_AXI_BVALID; logic S_AXI_BREADY;
    logic [15:0] S_AXI_ARADDR; logic [2:0] S_AXI_ARPROT; logic S_AXI_ARVALID; logic S_AXI_ARREADY;
    logic [31:0] S_AXI_RDATA; logic [1:0] S_AXI_RRESP; logic S_AXI_RVALID; logic S_AXI_RREADY;
    logic [1:0] shadow_source_mode_o; logic shadow_capture_format_o;
    logic [31:0] shadow_sample_count_o, shadow_discard_count_o;
    logic [11:0] shadow_fixed_code_o; logic [30:0] shadow_prbs_seed_o; logic shadow_dma_source_o;
    logic command_commit_o, command_start_o, command_stop_abort_o, command_soft_reset_o, command_snapshot_o;
    logic [2:0] shadow_dac_mode_o;
    logic [13:0] shadow_dac_fixed_code_o,shadow_dac_low_code_o,shadow_dac_high_code_o;
    logic [31:0] shadow_dac_half_period_o;
    logic [13:0] shadow_dac_ramp_min_o,shadow_dac_ramp_max_o,shadow_dac_ramp_step_o;
    logic [31:0] shadow_dac_ramp_divider_o;
    logic [13:0] shadow_dac_sine_amplitude_o;
    logic [31:0] shadow_dac_phase_step_o;
    logic command_dac_commit_o,command_dac_start_o,command_dac_stop_o,command_dac_force_mid_o;
    wire snapshot_capture_i=command_snapshot_o;
    logic [31:0] fatal_status_o, error_count_o; logic [7:0] last_error_code_o;
    logic [31:0] error_events_i; logic [7:0] error_code_i;
    logic [31:0] status_i, active_config_version_i, packet_sequence_i;
    logic [1:0] active_source_mode_i; logic active_capture_format_i;
    logic [31:0] active_sample_count_i; logic active_dma_source_i;
    logic [31:0] samples_seen_i,samples_enqueued_i,samples_sent_i,samples_dropped_i;
    logic [31:0] fifo_level_i,fifo_high_watermark_i,fifo_write_count_i,fifo_read_count_i,fifo_overflow_count_i,otr_count_i;
    logic [63:0] first_error_sample_i,sample_counter_i,capture_start_counter_i,capture_end_counter_i;
    logic [4:0] dac_status_i;
    logic [2:0] dac_active_mode_i;
    logic [13:0] dac_active_code_i;
    logic [31:0] dac_config_version_i,dac_update_counter_i,dac_error_status_i;
    integer commit_pulses,start_pulses,snapshot_pulses;
    integer dac_commit_pulses,dac_start_pulses,dac_stop_pulses,dac_force_pulses;

    m3_ctrl_regs dut (.*);

    always @(posedge S_AXI_ACLK) if(S_AXI_ARESETN) begin
        if(command_commit_o) commit_pulses<=commit_pulses+1;
        if(command_start_o) start_pulses<=start_pulses+1;
        if(command_snapshot_o) snapshot_pulses<=snapshot_pulses+1;
        if(command_dac_commit_o) dac_commit_pulses<=dac_commit_pulses+1;
        if(command_dac_start_o) dac_start_pulses<=dac_start_pulses+1;
        if(command_dac_stop_o) dac_stop_pulses<=dac_stop_pulses+1;
        if(command_dac_force_mid_o) dac_force_pulses<=dac_force_pulses+1;
    end

    task automatic axi_write(input [15:0] a,input [31:0] d,input [3:0] s,input integer order,input [1:0] exp);
        begin
            S_AXI_BREADY=0;
            if(order==0) begin
                @(negedge S_AXI_ACLK); S_AXI_AWADDR=a; S_AXI_AWVALID=1;
                do @(posedge S_AXI_ACLK); while(!S_AXI_AWREADY);
                @(negedge S_AXI_ACLK); S_AXI_AWVALID=0;
                repeat(2) @(posedge S_AXI_ACLK);
                @(negedge S_AXI_ACLK); S_AXI_WDATA=d; S_AXI_WSTRB=s; S_AXI_WVALID=1;
                do @(posedge S_AXI_ACLK); while(!S_AXI_WREADY);
                @(negedge S_AXI_ACLK); S_AXI_WVALID=0;
            end else begin
                @(negedge S_AXI_ACLK); S_AXI_WDATA=d; S_AXI_WSTRB=s; S_AXI_WVALID=1;
                do @(posedge S_AXI_ACLK); while(!S_AXI_WREADY);
                @(negedge S_AXI_ACLK); S_AXI_WVALID=0;
                repeat(2) @(posedge S_AXI_ACLK);
                @(negedge S_AXI_ACLK); S_AXI_AWADDR=a; S_AXI_AWVALID=1;
                do @(posedge S_AXI_ACLK); while(!S_AXI_AWREADY);
                @(negedge S_AXI_ACLK); S_AXI_AWVALID=0;
            end
            wait(S_AXI_BVALID);
            repeat(3) begin @(posedge S_AXI_ACLK); if(!S_AXI_BVALID || S_AXI_BRESP!==exp) $fatal(1,"B channel unstable"); end
            @(negedge S_AXI_ACLK); S_AXI_BREADY=1; @(posedge S_AXI_ACLK); @(negedge S_AXI_ACLK); S_AXI_BREADY=0;
        end
    endtask

    task automatic axi_read(input [15:0] a,input [1:0] exp,input [31:0] data_exp,input bit check_data);
        logic [31:0] held;
        begin
            S_AXI_RREADY=0;
            @(negedge S_AXI_ACLK); S_AXI_ARADDR=a; S_AXI_ARVALID=1;
            do @(posedge S_AXI_ACLK); while(!S_AXI_ARREADY);
            @(negedge S_AXI_ACLK); S_AXI_ARVALID=0;
            wait(S_AXI_RVALID); held=S_AXI_RDATA;
            repeat(3) begin @(posedge S_AXI_ACLK); if(!S_AXI_RVALID || S_AXI_RRESP!==exp || S_AXI_RDATA!==held) $fatal(1,"R channel unstable"); end
            if(check_data && held!==data_exp) $fatal(1,"read mismatch addr=%04x got=%08x exp=%08x",a,held,data_exp);
            @(negedge S_AXI_ACLK); S_AXI_RREADY=1; @(posedge S_AXI_ACLK); @(negedge S_AXI_ACLK); S_AXI_RREADY=0;
        end
    endtask

    initial begin
        S_AXI_AWADDR=0;S_AXI_AWPROT=0;S_AXI_AWVALID=0;S_AXI_WDATA=0;S_AXI_WSTRB=0;S_AXI_WVALID=0;S_AXI_BREADY=0;
        S_AXI_ARADDR=0;S_AXI_ARPROT=0;S_AXI_ARVALID=0;S_AXI_RREADY=0;
        error_events_i=0;error_code_i=0;status_i=32'h12345678;active_config_version_i=9;packet_sequence_i=7;
        active_source_mode_i=1;active_capture_format_i=1;active_sample_count_i=258;active_dma_source_i=1;
        samples_seen_i=258;samples_enqueued_i=258;samples_sent_i=258;samples_dropped_i=0;
        fifo_level_i=3;fifo_high_watermark_i=200;fifo_write_count_i=258;fifo_read_count_i=255;fifo_overflow_count_i=0;otr_count_i=0;
        first_error_sample_i=64'h1122334455667788;sample_counter_i=64'h0102030405060708;
        capture_start_counter_i=64'h10;capture_end_counter_i=64'h20;
        dac_status_i=5'b10111;dac_active_mode_i=3;dac_active_code_i=14'h2055;
        dac_config_version_i=12;dac_update_counter_i=3456;dac_error_status_i=32'h00000100;
        commit_pulses=0;start_pulses=0;snapshot_pulses=0;
        dac_commit_pulses=0;dac_start_pulses=0;dac_stop_pulses=0;dac_force_pulses=0;
        repeat(5) @(posedge S_AXI_ACLK); S_AXI_ARESETN=1; repeat(2) @(posedge S_AXI_ACLK);

        axi_read(16'h0000,2'b00,32'h00030002,1);
        axi_write(16'h0010,32'h00000002,4'h1,0,2'b00);
        axi_write(16'h0018,32'h00000102,4'h3,1,2'b00);
        axi_write(16'h0020,32'h00000abc,4'h3,0,2'b00);
        axi_write(16'h0020,32'h00000500,4'h2,1,2'b00);
        axi_read(16'h0010,2'b00,32'h2,1);
        axi_read(16'h0018,2'b00,32'h102,1);
        axi_read(16'h0020,2'b00,32'h5bc,1);

        // G profile extends the capture contract beyond the historical 14-bit
        // 8192-sample limit.  Prove all four byte lanes and snapshot readback.
        axi_write(16'h0018,32'd164160,4'hf,0,2'b00);
        axi_write(16'h001c,32'd320,4'hf,1,2'b00);
        axi_read(16'h0018,2'b00,32'd164160,1);
        axi_read(16'h001c,2'b00,32'd320,1);
        active_sample_count_i=32'd164160;

        axi_write(16'h0030,32'h00000013,4'h1,1,2'b00);
        if(commit_pulses!=1 || start_pulses!=1 || snapshot_pulses!=1) $fatal(1,"W1P pulse count mismatch");

        // DAC shadow register byte enables and W1P commands share the existing AXI-Lite slave.
        axi_read(16'h0100,2'b00,32'h0,1);
        axi_read(16'h0104,2'b00,32'h2000,1);
        axi_write(16'h0100,32'h3,4'h1,0,2'b00);
        axi_write(16'h0108,32'h1f20,4'h3,1,2'b00);
        axi_write(16'h010c,32'h20e0,4'h3,0,2'b00);
        axi_write(16'h0110,32'h12345678,4'hf,1,2'b00);
        axi_write(16'h0128,32'h01234567,4'hf,0,2'b00);
        axi_read(16'h0100,2'b00,32'h3,1);
        axi_read(16'h0108,2'b00,32'h1f20,1);
        axi_read(16'h010c,2'b00,32'h20e0,1);
        axi_read(16'h0110,2'b00,32'h12345678,1);
        axi_read(16'h0128,2'b00,32'h01234567,1);
        axi_write(16'h0030,32'h00000f00,4'h2,1,2'b00);
        if(dac_commit_pulses!=1||dac_start_pulses!=1||dac_stop_pulses!=1||dac_force_pulses!=1)
            $fatal(1,"DAC W1P pulse count mismatch");

        @(negedge S_AXI_ACLK); error_events_i=32'h4; error_code_i=8'h55;
        @(posedge S_AXI_ACLK); @(negedge S_AXI_ACLK); error_events_i=0;
        axi_read(16'h0044,2'b00,32'h4,1);
        // Clear and assert the same event in the clear-commit cycle: new event wins.
        fork
            begin axi_write(16'h0034,32'h4,4'h1,0,2'b00); end
            begin wait(dut.write_commit); @(negedge S_AXI_ACLK); error_events_i=32'h4; error_code_i=8'h56; @(posedge S_AXI_ACLK); @(negedge S_AXI_ACLK); error_events_i=0; end
        join
        axi_read(16'h0044,2'b00,32'h4,1);

        axi_read(16'h0060,2'b00,32'd258,1);
        axi_read(16'h0054,2'b00,32'd164160,1);
        axi_read(16'h0090,2'b00,32'h55667788,1);
        axi_read(16'h00b0,2'b00,32'd1,1);
        axi_read(16'h0140,2'b00,32'h17,1);
        axi_read(16'h0144,2'b00,32'h3,1);
        axi_read(16'h0148,2'b00,32'h2055,1);
        axi_read(16'h014c,2'b00,32'd12,1);
        axi_read(16'h0150,2'b00,32'd3456,1);
        axi_read(16'h0154,2'b00,32'h00000100,1);
        axi_write(16'h0012,32'h0,4'hf,0,2'b10);
        axi_write(16'h0160,32'h0,4'hf,1,2'b10);
        axi_read(16'h0002,2'b10,0,0);
        axi_read(16'h0160,2'b10,0,0);

        $display("G_M3_EXTENDED_COUNT_REGS_PASS count=164160");
        $display("M3_CTRL_REGS_AXI_PASS");
        $finish;
    end
endmodule
