`timescale 1ns/1ps

module tb_m0_ctrl_regs;
    localparam logic [1:0] OKAY=2'b00, SLVERR=2'b10;
    logic clk=0, resetn=0;
    logic axi_ready=1, proc_ready=1, adc_ready=1, test_event=0;
    logic [31:0] control_o;
    logic [15:0] awaddr, araddr;
    logic [2:0] awprot, arprot;
    logic awvalid, awready, wvalid, wready, bvalid, bready;
    logic [31:0] wdata, rdata;
    logic [3:0] wstrb;
    logic [1:0] bresp, rresp;
    logic arvalid, arready, rvalid, rready;
    logic [31:0] rd, model_control;
    logic [1:0] resp;
    integer i, op, which, awd, wd, brd, rrd;
    logic [15:0] addr;
    logic [31:0] data, before_control;
    logic [3:0] strb;
    logic [15:0] mirrors [0:8];

    always #5 clk=~clk;

    m0_ctrl_regs_v1_0 dut(
        .axi_ready_i(axi_ready),.proc_ready_i(proc_ready),.adc_ready_i(adc_ready),
        .test_event_i(test_event),.control_o(control_o),
        .S_AXI_ACLK(clk),.S_AXI_ARESETN(resetn),
        .S_AXI_AWADDR(awaddr),.S_AXI_AWPROT(awprot),.S_AXI_AWVALID(awvalid),.S_AXI_AWREADY(awready),
        .S_AXI_WDATA(wdata),.S_AXI_WSTRB(wstrb),.S_AXI_WVALID(wvalid),.S_AXI_WREADY(wready),
        .S_AXI_BRESP(bresp),.S_AXI_BVALID(bvalid),.S_AXI_BREADY(bready),
        .S_AXI_ARADDR(araddr),.S_AXI_ARPROT(arprot),.S_AXI_ARVALID(arvalid),.S_AXI_ARREADY(arready),
        .S_AXI_RDATA(rdata),.S_AXI_RRESP(rresp),.S_AXI_RVALID(rvalid),.S_AXI_RREADY(rready));

    axi_lite_bfm bfm(.*,.aclk(clk));

    function automatic logic is_mapped(input logic [15:0] a);
        is_mapped = (a==16'h0000)||(a==16'h0004)||(a==16'h0008)||(a==16'h000C)||(a==16'h0010);
    endfunction

    function automatic logic [31:0] merge_wstrb(
        input logic [31:0] old_value, input logic [31:0] new_value, input logic [3:0] enables);
        integer j;
        begin
            merge_wstrb=old_value;
            for(j=0;j<4;j=j+1) if(enables[j]) merge_wstrb[j*8 +: 8]=new_value[j*8 +: 8];
        end
    endfunction

    task automatic expect_read(input logic [15:0] a, input logic [31:0] exp_data, input logic [1:0] exp_resp, input integer delay);
        begin
            bfm.axi_read(a,delay,rd,resp);
            if(resp!==exp_resp || rd!==exp_data)
                $fatal(1,"READ mismatch addr=%h expected=%h/%h actual=%h/%h",a,exp_data,exp_resp,rd,resp);
        end
    endtask

    task automatic expect_write(input logic [15:0] a,input logic [31:0] d,input logic [3:0] s,
                                input integer ad,input integer dd,input integer bd,input logic [1:0] exp_resp);
        begin
            bfm.axi_write(a,d,s,ad,dd,bd,resp);
            if(resp!==exp_resp)
                $fatal(1,"WRITE mismatch addr=%h data=%h strb=%h expected=%h actual=%h",a,d,s,exp_resp,resp);
        end
    endtask

    initial begin
        mirrors[0]=16'h0020; mirrors[1]=16'h0100; mirrors[2]=16'h1000; mirrors[3]=16'hFF00;
        mirrors[4]=16'h0104; mirrors[5]=16'h0108; mirrors[6]=16'h100C; mirrors[7]=16'hFF10; mirrors[8]=16'h0002;
        model_control=0;
        repeat(4) @(posedge clk); resetn=1; repeat(2) @(posedge clk);

        expect_read(16'h0000,32'h4D30_0001,OKAY,0);
        expect_read(16'h0004,32'h0000_0007,OKAY,2);
        expect_write(16'h0008,32'h1122_3344,4'hF,0,0,0,OKAY); model_control=32'h1122_3344;
        expect_read(16'h0008,model_control,OKAY,0);

        expect_write(16'h0008,32'h0000_00AA,4'b0001,0,3,1,OKAY); model_control=32'h1122_33AA;
        expect_write(16'h0008,32'h0000_BB00,4'b0010,4,0,2,OKAY); model_control=32'h1122_BBAA;
        expect_write(16'h0008,32'h00CC_0000,4'b0100,1,0,0,OKAY); model_control=32'h11CC_BBAA;
        expect_write(16'h0008,32'hDD00_0000,4'b1000,0,1,3,OKAY); model_control=32'hDDCC_BBAA;
        expect_read(16'h0008,model_control,OKAY,3);

        // A pending B response must block a second AW/W transaction.
        bfm.verify_b_blocks_second_write(
            16'h0008,32'hA5A5_5A5A,4'hF,16'h0008,32'hDEAD_BEEF,4'hF,3,resp);
        if(resp!==OKAY) $fatal(1,"B backpressure first response mismatch");
        model_control=32'hA5A5_5A5A;
        if(control_o!==model_control) $fatal(1,"first write did not commit before B backpressure test");
        expect_read(16'h0008,model_control,OKAY,0);
        $display("B_RESPONSE_BACKPRESSURE_REJECT_PASS");

        // A pending R response must block a second AR transaction.
        bfm.verify_r_blocks_second_read(16'h0008,16'h0000,3,data,resp);
        if(data!==model_control || resp!==OKAY) $fatal(1,"first read response mismatch before R backpressure test");
        expect_read(16'h0000,32'h4D30_0001,OKAY,0);
        $display("R_RESPONSE_BACKPRESSURE_REJECT_PASS");

        bfm.axi_read(16'h000C,4,rd,resp);
        if(resp!==OKAY) $fatal(1,"heartbeat response");
        data=rd; repeat(8) @(posedge clk);
        bfm.axi_read(16'h000C,0,rd,resp);
        if(resp!==OKAY || rd==data) $fatal(1,"heartbeat did not change");

        @(negedge clk); test_event=1; @(posedge clk); @(negedge clk); test_event=0; @(posedge clk);
        expect_read(16'h0010,32'h1,OKAY,0);
        expect_write(16'h0010,32'h0,4'h1,0,0,0,OKAY);
        expect_read(16'h0010,32'h1,OKAY,0);
        expect_write(16'h0010,32'h1,4'h0,0,0,0,OKAY);
        expect_read(16'h0010,32'h1,OKAY,0);
        expect_write(16'h0010,32'h1,4'h1,0,0,0,OKAY);
        expect_read(16'h0010,32'h0,OKAY,0);

        @(negedge clk); test_event=1; @(posedge clk); @(negedge clk); test_event=0; @(posedge clk);
        fork
            begin expect_write(16'h0010,32'h1,4'h1,0,3,2,OKAY); end
            begin
                wait(dut.u_axi.write_commit);
                test_event=1; @(posedge clk); @(negedge clk); test_event=0;
            end
        join
        expect_read(16'h0010,32'h1,OKAY,0);
        expect_write(16'h0010,32'h1,4'h1,0,0,0,OKAY);

        before_control=model_control;
        expect_write(16'h0000,32'hFFFF_FFFF,4'hF,0,4,2,OKAY);
        expect_write(16'h0004,32'hFFFF_FFFF,4'hF,3,0,0,OKAY);
        expect_write(16'h000C,32'hFFFF_FFFF,4'hF,0,0,4,OKAY);
        expect_read(16'h0008,before_control,OKAY,0);

        for(i=0;i<9;i=i+1) begin
            before_control=control_o;
            bfm.axi_read(mirrors[i],i%4,rd,resp);
            if(resp!==SLVERR || rd!==0) $fatal(1,"mirror READ accepted addr=%h data=%h resp=%h",mirrors[i],rd,resp);
            expect_write(mirrors[i],32'hCAFE_BABE,4'hF,i%3,(i+1)%4,i%2,SLVERR);
            if(control_o!==before_control) $fatal(1,"mirror WRITE side effect addr=%h",mirrors[i]);
        end
        $display("ADDRESS_MIRROR_TEST_PASS");

        for(i=0;i<250;i=i+1) begin
            op=$urandom_range(0,1); which=$urandom_range(0,10);
            case(which)
                0: addr=16'h0000; 1: addr=16'h0004; 2: addr=16'h0008;
                3: addr=16'h000C; 4: addr=16'h0010; 5: addr=16'h0100;
                6: addr=16'h1000; 7: addr=16'hFF00; 8: addr=16'h0020;
                9: addr=16'h0002; default: addr={$urandom} | 16'h0001;
            endcase
            data=$urandom; strb=$urandom_range(0,15);
            awd=$urandom_range(0,10); wd=$urandom_range(0,10);
            if($urandom_range(0,1)) begin integer t; t=awd; awd=wd; wd=t; end
            brd=$urandom_range(0,5); rrd=$urandom_range(0,5);
            if(op==0) begin
                before_control=model_control;
                bfm.axi_write(addr,data,strb,awd,wd,brd,resp);
                if((addr[1:0]!=0)||!is_mapped(addr)) begin
                    if(resp!==SLVERR) $fatal(1,"RANDOM WRITE response addr=%h",addr);
                end else begin
                    if(resp!==OKAY) $fatal(1,"RANDOM WRITE legal response addr=%h",addr);
                    if(addr==16'h0008) model_control=merge_wstrb(model_control,data,strb);
                end
                if(control_o!==model_control)
                    $fatal(1,"RANDOM CONTROL model addr=%h data=%h strb=%h expected=%h actual=%h",addr,data,strb,model_control,control_o);
            end else begin
                bfm.axi_read(addr,rrd,rd,resp);
                if((addr[1:0]!=0)||!is_mapped(addr)) begin
                    if(resp!==SLVERR || rd!==0) $fatal(1,"RANDOM READ unmapped addr=%h",addr);
                end else begin
                    if(resp!==OKAY) $fatal(1,"RANDOM READ legal response addr=%h",addr);
                    case(addr)
                        16'h0000: if(rd!==32'h4D30_0001) $fatal(1,"random VERSION");
                        16'h0004: if(rd!==32'h7) $fatal(1,"random STATUS");
                        16'h0008: if(rd!==model_control) $fatal(1,"random CONTROL expected=%h actual=%h",model_control,rd);
                        16'h0010: if(rd[31:1]!==0) $fatal(1,"random TEST_FLAGS reserved bits");
                        default: ; // HEARTBEAT is checked for response and held snapshot by the BFM.
                    endcase
                end
            end
        end
        $display("RANDOM_AXI_TEST_PASS transactions=250");

        @(negedge clk); resetn=0;
        @(posedge clk); @(negedge clk);
        if(control_o!==0) $fatal(1,"CONTROL reset value");
        resetn=1; repeat(3) @(posedge clk);
        expect_read(16'h0010,32'h0,OKAY,0);
        begin integer pass_fd; pass_fd=$fopen("m0_test.pass","w"); $fdisplay(pass_fd,"PASS"); $fclose(pass_fd); end
        $display("TB_M0_CTRL_REGS_PASS");
        $finish;
    end
endmodule
