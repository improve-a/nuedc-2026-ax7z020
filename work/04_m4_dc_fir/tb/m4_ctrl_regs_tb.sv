`timescale 1ns/1ps

module m4_ctrl_regs_tb;
    reg clk=0; always #5 clk=~clk;
    reg rst_n=0;
    reg [15:0] awaddr=0,araddr=0; reg [2:0] awprot=0,arprot=0;
    reg awvalid=0,wvalid=0,bready=0,arvalid=0,rready=0;
    reg [31:0] wdata=0; reg [3:0] wstrb=4'hf;
    wire awready,wready; wire [1:0] bresp,rresp; wire bvalid,arready,rvalid; wire [31:0] rdata;
    reg m4_idle=1,packet_busy=0,unsettled=0,input_fire=0,input_stall=0;
    reg input_overflow=0,input_drop=0,output_fire=0,sat_pos=0,sat_neg=0,debug_drop=0;
    wire [1:0] active_mode; wire [31:0] config_version; wire algorithm_clear,status_clear,irq;
    integer errors=0,algorithm_clear_pulses=0,status_clear_pulses=0,fd;
    string report_path;

    m4_ctrl_regs_axi dut(
        .S_AXI_ACLK(clk),.S_AXI_ARESETN(rst_n),.S_AXI_AWADDR(awaddr),.S_AXI_AWPROT(awprot),
        .S_AXI_AWVALID(awvalid),.S_AXI_AWREADY(awready),.S_AXI_WDATA(wdata),.S_AXI_WSTRB(wstrb),
        .S_AXI_WVALID(wvalid),.S_AXI_WREADY(wready),.S_AXI_BRESP(bresp),.S_AXI_BVALID(bvalid),.S_AXI_BREADY(bready),
        .S_AXI_ARADDR(araddr),.S_AXI_ARPROT(arprot),.S_AXI_ARVALID(arvalid),.S_AXI_ARREADY(arready),
        .S_AXI_RDATA(rdata),.S_AXI_RRESP(rresp),.S_AXI_RVALID(rvalid),.S_AXI_RREADY(rready),
        .m4_idle_i(m4_idle),.packetizer_busy_i(packet_busy),.pipeline_unsettled_i(unsettled),
        .input_fire_i(input_fire),.input_stall_i(input_stall),.input_overflow_event_i(input_overflow),
        .input_drop_event_i(input_drop),.output_fire_i(output_fire),.output_sat_pos_event_i(sat_pos),
        .output_sat_neg_event_i(sat_neg),.debug_drop_event_i(debug_drop),.active_mode_o(active_mode),
        .config_version_o(config_version),.algorithm_state_clear_o(algorithm_clear),.status_clear_o(status_clear),.irq_o(irq));

    always @(posedge clk) begin
        if(algorithm_clear) algorithm_clear_pulses=algorithm_clear_pulses+1;
        if(status_clear) status_clear_pulses=status_clear_pulses+1;
    end

    task axi_write(input [15:0] address,input [31:0] data);
        begin
            @(negedge clk); awaddr=address;wdata=data;awvalid=1;wvalid=1;bready=1;
            @(posedge clk); #1;
            @(negedge clk); awvalid=0;wvalid=0;
            while(!bvalid) @(posedge clk);
            @(negedge clk); bready=0;
        end
    endtask

    task axi_read_check(input [15:0] address,input [31:0] expected,input [31:0] mask);
        begin
            @(negedge clk); araddr=address;arvalid=1;rready=1;
            @(posedge clk); #1;
            @(negedge clk); arvalid=0;
            while(!rvalid) @(posedge clk);
            #1; if((rdata&mask)!==(expected&mask)) begin
                $display("CTRL_READ_MISMATCH address=%04x got=%08x expected=%08x mask=%08x",address,rdata,expected,mask);
                errors=errors+1;
            end
            @(negedge clk); rready=0;
        end
    endtask

    initial begin
        if(!$value$plusargs("REPORT_PATH=%s",report_path)) report_path="m4_ctrl_regs_observed.txt";
        repeat(4) @(posedge clk); @(negedge clk); rst_n=1;
        axi_read_check(16'h0000,32'h00040100,32'hffffffff);
        axi_read_check(16'h0018,32'h00000010,32'h000000f0);

        axi_write(16'h0010,32'h00000001);
        axi_write(16'h0014,32'h00000001);
        axi_read_check(16'h0050,32'h00000001,32'h00000003);
        axi_read_check(16'h001c,32'h00000001,32'hffffffff);

        @(negedge clk); input_fire=1;output_fire=1;input_stall=1;sat_pos=1;
        @(negedge clk); input_fire=0;output_fire=0;input_stall=0;sat_pos=0;
        axi_read_check(16'h0038,32'd1,32'hffffffff);
        axi_read_check(16'h003c,32'd1,32'hffffffff);
        axi_read_check(16'h0034,32'd1,32'hffffffff);
        axi_read_check(16'h0040,32'd1,32'hffffffff);
        axi_read_check(16'h0020,32'd8,32'hffffffff);
        if(!irq) errors=errors+1;
        axi_write(16'h0014,32'h00000004);

        m4_idle=0;packet_busy=1;
        axi_write(16'h0010,32'h00000002);
        axi_write(16'h0014,32'h00000001);
        axi_read_check(16'h0050,32'h00000001,32'h00000003);
        axi_read_check(16'h0024,32'd1,32'hffffffff);
        axi_read_check(16'h0020,32'd1,32'hffffffff);
        if(!irq) errors=errors+1;

        @(negedge clk); input_overflow=1;awaddr=16'h0014;wdata=32'h4;awvalid=1;wvalid=1;bready=1;
        @(posedge clk); #1;
        @(negedge clk); input_overflow=0;awvalid=0;wvalid=0;
        while(!bvalid) @(posedge clk);
        @(negedge clk); bready=0;
        axi_read_check(16'h0020,32'd2,32'hffffffff);
        axi_read_check(16'h0024,32'd0,32'hffffffff);
        axi_read_check(16'h0028,32'd1,32'hffffffff);

        m4_idle=1;packet_busy=0;
        axi_write(16'h0014,32'h00000001);
        axi_read_check(16'h0050,32'h00000002,32'h00000003);
        axi_read_check(16'h001c,32'h00000002,32'hffffffff);
        axi_write(16'h0014,32'h00000002);
        axi_write(16'h0014,32'h00000004);
        axi_read_check(16'h0020,32'd0,32'hffffffff);
        if(irq) errors=errors+1;
        if(algorithm_clear_pulses!=3) begin $display("ALGORITHM_CLEAR_PULSES got=%0d expected=3",algorithm_clear_pulses);errors=errors+1;end
        if(status_clear_pulses!=3) begin $display("STATUS_CLEAR_PULSES got=%0d expected=3",status_clear_pulses);errors=errors+1;end

        fd=$fopen(report_path,"w");
        $fdisplay(fd,"ERRORS=%0d",errors);
        $fdisplay(fd,"ALGORITHM_CLEAR_PULSES=%0d",algorithm_clear_pulses);
        $fdisplay(fd,"STATUS_CLEAR_PULSES=%0d",status_clear_pulses);
        if(errors==0) begin
            $fdisplay(fd,"M4_CONTROL_SHADOW_COMMIT_PASS=1");
            $fdisplay(fd,"M4_CONTROL_BUSY_REJECT_PASS=1");
            $fdisplay(fd,"M4_CONTROL_STATUS_CLEAR_PASS=1");
            $display("M4_CONTROL_REGS_PASS");
        end else begin $fdisplay(fd,"M4_CONTROL_REGS_PASS=0");$fatal(1,"control regression failed errors=%0d",errors);end
        $fclose(fd);$finish;
    end
endmodule
