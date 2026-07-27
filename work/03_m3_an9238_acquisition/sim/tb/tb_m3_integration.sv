`timescale 1ns/1ps

module tb_m3_integration;
    logic clk=0,resetn=0;
    always #10 clk=~clk;
    logic [15:0] awaddr;logic [2:0] awprot=0;logic awvalid,awready;
    logic [31:0] wdata;logic [3:0] wstrb;logic wvalid,wready;logic [1:0] bresp;logic bvalid,bready;
    logic [15:0] araddr;logic [2:0] arprot=0;logic arvalid,arready;logic [31:0] rdata;logic [1:0] rresp;logic rvalid,rready;
    logic [31:0] s1_data=0;logic [3:0] s1_keep=4'hf;logic s1_valid=0,s1_ready,s1_last=0;
    logic [31:0] m_data;logic [3:0] m_keep;logic m_valid,m_ready,m_last;
    logic [11:0] adc_data=0;logic adc_clk_o,irq,locked,busy;
    integer word_index;
    integer stage;

    m3_top dut(
        .S_AXI_ACLK(clk),.S_AXI_ARESETN(resetn),.S_AXI_AWADDR(awaddr),.S_AXI_AWPROT(awprot),.S_AXI_AWVALID(awvalid),.S_AXI_AWREADY(awready),
        .S_AXI_WDATA(wdata),.S_AXI_WSTRB(wstrb),.S_AXI_WVALID(wvalid),.S_AXI_WREADY(wready),.S_AXI_BRESP(bresp),.S_AXI_BVALID(bvalid),.S_AXI_BREADY(bready),
        .S_AXI_ARADDR(araddr),.S_AXI_ARPROT(arprot),.S_AXI_ARVALID(arvalid),.S_AXI_ARREADY(arready),.S_AXI_RDATA(rdata),.S_AXI_RRESP(rresp),.S_AXI_RVALID(rvalid),.S_AXI_RREADY(rready),
        .S_AXIS_M1_TDATA(s1_data),.S_AXIS_M1_TKEEP(s1_keep),.S_AXIS_M1_TVALID(s1_valid),.S_AXIS_M1_TREADY(s1_ready),.S_AXIS_M1_TLAST(s1_last),
        .M_AXIS_TDATA(m_data),.M_AXIS_TKEEP(m_keep),.M_AXIS_TVALID(m_valid),.M_AXIS_TREADY(m_ready),.M_AXIS_TLAST(m_last),
        .m1_busy_i(1'b0),.dma_active_i(1'b0),.adc_ad1_data_i(adc_data),.adc_ad1_clk_o(adc_clk_o),
        .m3_irq_o(irq),.dbg_mmcm_locked_o(locked),.dbg_busy_o(busy));

    task automatic wr(input [15:0] a,input [31:0] d);
        begin
            @(negedge clk);awaddr=a;awvalid=1;wdata=d;wstrb=4'hf;wvalid=1;bready=1;
            fork
                begin do @(posedge clk);while(!awready);@(negedge clk);awvalid=0;end
                begin do @(posedge clk);while(!wready);@(negedge clk);wvalid=0;end
            join
            wait(bvalid);if(bresp!=0)$fatal(1,"AXI write failed addr=%04x resp=%0d",a,bresp);
            @(posedge clk);@(negedge clk);bready=0;
        end
    endtask
    task automatic rd(input [15:0] a,output [31:0] d);
        begin
            @(negedge clk);araddr=a;arvalid=1;rready=1;
            do @(posedge clk);while(!arready);
            @(negedge clk);arvalid=0;wait(rvalid);d=rdata;
            if(rresp!=0)$fatal(1,"AXI read failed addr=%04x resp=%0d",a,rresp);
            @(posedge clk);@(negedge clk);rready=0;
        end
    endtask

    always @(negedge clk) begin
        if(!resetn)m_ready<=0;
        else m_ready<= (($time/10)%7!=1)&&(($time/10)%11!=3);
    end
    always @(posedge clk) if(resetn&&m_valid&&m_ready) begin
        if(m_data!=={16'((word_index*2)+1),16'(word_index*2)})
            $fatal(1,"integration data mismatch word=%0d got=%08x",word_index,m_data);
        if(m_keep!==4'hf)$fatal(1,"integration TKEEP mismatch");
        if(m_last!==(word_index==128))$fatal(1,"integration TLAST mismatch word=%0d",word_index);
        word_index<=word_index+1;
    end

    initial begin
        awaddr=0;awvalid=0;wdata=0;wstrb=0;wvalid=0;bready=0;araddr=0;arvalid=0;rready=0;m_ready=0;word_index=0;stage=0;
        repeat(10)@(posedge clk);resetn=1;
        stage=1;wait(locked);repeat(20)@(posedge clk);
        stage=2;
        wr(16'h0010,32'd1);       // COUNTER12
        wr(16'h0014,32'd0);       // RAW
        wr(16'h0018,32'd258);
        wr(16'h001c,32'd0);
        wr(16'h0028,32'd1);       // ADC source
        wr(16'h0030,32'h1);       // COMMIT
        stage=3;wait(dut.config_valid && dut.mux_select);repeat(5)@(posedge clk);
        wr(16'h0030,32'h2);       // START
        stage=4;wait(word_index==129);repeat(10)@(posedge clk);
        if(dut.packetizer_fatal||dut.capture_fatal_axi)$fatal(1,"integration fatal asserted");
        wr(16'h0030,32'h10);      // SNAPSHOT
        stage=5;wait(dut.snapshot_valid);repeat(4)@(posedge clk);
        begin
            logic [31:0] value;
            rd(16'h0060,value);if(value!=258)$fatal(1,"seen=%0d",value);
            rd(16'h0064,value);if(value!=258)$fatal(1,"enqueued=%0d",value);
            rd(16'h0068,value);if(value!=258)$fatal(1,"sent=%0d",value);
            rd(16'h006c,value);if(value!=0)$fatal(1,"dropped=%0d",value);
            rd(16'h005c,value);if(value!=1)$fatal(1,"packet sequence=%0d",value);
            rd(16'h0044,value);if(value!=0)$fatal(1,"fatal status=%08x",value);
        end
        stage=6;$display("M3_INTEGRATION_COUNTER_258_PASS");
        $finish;
    end

    initial begin
        #2_000_000;
        $display("TIMEOUT stage=%0d locked=%0b config=%0b pending=%0b mux=%0b words=%0d producer=%0b/%0b capture_fatal=%0b pkt_busy=%0b pkt_fatal=%0b fifo_empty=%0b wr_busy=%0b rd_busy=%0b",
            stage,locked,dut.config_valid,dut.commit_pending,dut.mux_select,word_index,
            dut.producer_active_axi,dut.producer_done_axi,dut.capture_fatal_axi,dut.packetizer_busy,
            dut.packetizer_fatal,dut.fifo_empty,dut.fifo_wr_busy,dut.fifo_rd_busy);
        $fatal(1,"integration timeout");
    end
endmodule
