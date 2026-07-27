`timescale 1ns/1ps

module tb_m3_an9767_integration;
    logic clk=0,resetn=0;
    always #10 clk=~clk;
    logic [15:0] awaddr;logic [2:0] awprot=0;logic awvalid,awready;
    logic [31:0] wdata;logic [3:0] wstrb;logic wvalid,wready;logic [1:0] bresp;logic bvalid,bready;
    logic [15:0] araddr;logic [2:0] arprot=0;logic arvalid,arready;logic [31:0] rdata;logic [1:0] rresp;logic rvalid,rready;
    logic [31:0] s1_data;logic [3:0] s1_keep=4'hf;logic s1_valid,s1_ready,s1_last;
    logic [31:0] m_data;logic [3:0] m_keep;logic m_valid,m_ready,m_last;
    logic [11:0] adc_data=0;logic adc_clk_o,irq,locked,busy;
    logic [13:0] dac1_data,dac2_data;logic dac1_clk,dac1_wrt,dac2_clk,dac2_wrt;
    integer adc_words,m1_words,toggles;logic [13:0] previous_dac;

    m3_top dut(
        .S_AXI_ACLK(clk),.S_AXI_ARESETN(resetn),.S_AXI_AWADDR(awaddr),.S_AXI_AWPROT(awprot),.S_AXI_AWVALID(awvalid),.S_AXI_AWREADY(awready),
        .S_AXI_WDATA(wdata),.S_AXI_WSTRB(wstrb),.S_AXI_WVALID(wvalid),.S_AXI_WREADY(wready),.S_AXI_BRESP(bresp),.S_AXI_BVALID(bvalid),.S_AXI_BREADY(bready),
        .S_AXI_ARADDR(araddr),.S_AXI_ARPROT(arprot),.S_AXI_ARVALID(arvalid),.S_AXI_ARREADY(arready),.S_AXI_RDATA(rdata),.S_AXI_RRESP(rresp),.S_AXI_RVALID(rvalid),.S_AXI_RREADY(rready),
        .S_AXIS_M1_TDATA(s1_data),.S_AXIS_M1_TKEEP(s1_keep),.S_AXIS_M1_TVALID(s1_valid),.S_AXIS_M1_TREADY(s1_ready),.S_AXIS_M1_TLAST(s1_last),
        .M_AXIS_TDATA(m_data),.M_AXIS_TKEEP(m_keep),.M_AXIS_TVALID(m_valid),.M_AXIS_TREADY(m_ready),.M_AXIS_TLAST(m_last),
        .m1_busy_i(1'b0),.dma_active_i(1'b0),.adc_ad1_data_i(adc_data),.adc_ad1_clk_o(adc_clk_o),
        .dac1_data_o(dac1_data),.dac1_clk_o(dac1_clk),.dac1_wrt_o(dac1_wrt),
        .dac2_data_o(dac2_data),.dac2_clk_o(dac2_clk),.dac2_wrt_o(dac2_wrt),
        .m3_irq_o(irq),.dbg_mmcm_locked_o(locked),.dbg_busy_o(busy));

    task automatic wr(input [15:0] a,input [31:0] d);
        begin
            @(negedge clk);awaddr=a;awvalid=1;wdata=d;wstrb=4'hf;wvalid=1;bready=1;
            fork
                begin do @(posedge clk);while(!awready);@(negedge clk);awvalid=0;end
                begin do @(posedge clk);while(!wready);@(negedge clk);wvalid=0;end
            join
            wait(bvalid);if(bresp!=0)$fatal(1,"AXI write failed addr=%04x",a);
            @(posedge clk);@(negedge clk);bready=0;
        end
    endtask
    task automatic rd(input [15:0] a,output [31:0] d);
        begin @(negedge clk);araddr=a;arvalid=1;rready=1;do @(posedge clk);while(!arready);
        @(negedge clk);arvalid=0;wait(rvalid);d=rdata;if(rresp!=0)$fatal(1,"AXI read failed");
        @(posedge clk);@(negedge clk);rready=0;end
    endtask

    always @(negedge clk) if(resetn)m_ready<=($urandom_range(0,3)!=0);else m_ready<=0;
    always @(posedge clk) if(resetn&&m_valid&&m_ready) begin
        if(dut.mux_select)adc_words<=adc_words+1;else m1_words<=m1_words+1;
    end
    always @(dac1_data)begin if(resetn&&dac1_data!=previous_dac)toggles=toggles+1;previous_dac=dac1_data;end

    initial begin
        logic [31:0] value;
        awaddr=0;awvalid=0;wdata=0;wstrb=0;wvalid=0;bready=0;araddr=0;arvalid=0;rready=0;
        s1_data=32'h1122_3344;s1_valid=0;s1_last=1;m_ready=0;adc_words=0;m1_words=0;toggles=0;previous_dac=14'h2000;
        repeat(10)@(posedge clk);resetn=1;wait(locked);wait(dut.dac_init_done);repeat(8)@(posedge clk);
        rd(16'h0000,value);if(value!=32'h0003_0002)$fatal(1,"M3 version mismatch %08x",value);
        if(dac1_data!==14'h2000||dac2_data!==14'h2000)$fatal(1,"DAC reset midpoint missing");

        wr(16'h0100,1);wr(16'h0108,14'h1ff0);wr(16'h010c,14'h2010);wr(16'h0110,3);
        wr(16'h0030,32'h0000_0100);wait(!dut.dac_cdc_busy_axi);repeat(8)@(posedge clk);
        wr(16'h0030,32'h0000_0200);wait(dut.dac_running);

        s1_valid=1;repeat(20)@(posedge clk);while(!s1_ready)@(posedge clk);s1_valid=0;
        repeat(10)@(posedge clk);if(m1_words<1)$fatal(1,"M1 default path disturbed by DAC");

        wr(16'h0010,1);wr(16'h0014,0);wr(16'h0018,16);wr(16'h001c,0);wr(16'h0028,1);wr(16'h0030,1);
        wait(dut.config_valid&&dut.mux_select);wr(16'h0030,2);wait(adc_words==8);repeat(10)@(posedge clk);
        if(toggles<4)$fatal(1,"DAC did not run concurrently with ADC capture");
        if(dut.fifo_overflow_count_adc!=0||dut.samples_dropped_adc!=0)$fatal(1,"DAC intruded on ADC FIFO accounting");

        wr(16'h0030,32'h0000_0400);repeat(6)@(posedge clk);
        if(dut.dac_running||dac1_data!==14'h2000||dac2_data!==14'h2000)$fatal(1,"DAC_STOP did not restore midpoint");
        wr(16'h0030,32'h10);wait(dut.snapshot_valid);repeat(3)@(posedge clk);
        rd(16'h0140,value);if(!value[0]||!value[1]||value[2])$fatal(1,"DAC snapshot status=%08x",value);
        rd(16'h0154,value);if(value!=0)$fatal(1,"DAC error status=%08x",value);
        $display("M3_AN9767_INTEGRATION_PASS");
        $finish;
    end
    initial begin #2_000_000;$fatal(1,"tb_m3_an9767_integration timeout");end
endmodule
