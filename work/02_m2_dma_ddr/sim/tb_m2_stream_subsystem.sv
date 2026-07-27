`timescale 1ns/1ps

module tb_m2_stream_subsystem;
    logic clk=0,resetn=0;
    always #5 clk=~clk;
    logic [15:0] awaddr; logic [2:0] awprot; logic awvalid,awready;
    logic [31:0] wdata; logic [3:0] wstrb; logic wvalid,wready;
    logic [1:0] bresp; logic bvalid,bready;
    logic [15:0] araddr; logic [2:0] arprot; logic arvalid,arready;
    logic [31:0] rdata; logic [1:0] rresp; logic rvalid,rready;
    logic [31:0] tdata; logic [3:0] tkeep; logic tvalid,tready,tlast;
    logic dbg_busy,dbg_stop_pending,dbg_source_reset; logic [31:0] dbg_packet_seq;
    logic sink_ready; logic [2:0] ready_mode=0; logic sink_enable=0;
    logic manual_ready_enable=0,manual_ready=0;
    logic [31:0] assertion_failures;
    integer version=1,total_words=0,total_packets=0;
    integer lengths[0:11];

    assign tready = manual_ready_enable ? manual_ready : sink_ready;
    m2_axi_lite_bfm bfm(.*);
    m2_axis_sink_model sink(.clk(clk),.rst(!resetn),.mode_i(ready_mode),.enable_i(sink_enable),
        .seed_i(32'h6D2B79F5),.ready_o(sink_ready));
    m2_assertions assertions(.clk(clk),.rst(!resetn||dbg_source_reset),.tdata(tdata),.tkeep(tkeep),
        .tvalid(tvalid),.tready(tready),.tlast(tlast),.failure_count_o(assertion_failures));
    m2_stream_subsystem dut(
        .S_AXI_ACLK(clk),.S_AXI_ARESETN(resetn),.S_AXI_AWADDR(awaddr),.S_AXI_AWPROT(awprot),
        .S_AXI_AWVALID(awvalid),.S_AXI_AWREADY(awready),.S_AXI_WDATA(wdata),.S_AXI_WSTRB(wstrb),
        .S_AXI_WVALID(wvalid),.S_AXI_WREADY(wready),.S_AXI_BRESP(bresp),.S_AXI_BVALID(bvalid),
        .S_AXI_BREADY(bready),.S_AXI_ARADDR(araddr),.S_AXI_ARPROT(arprot),.S_AXI_ARVALID(arvalid),
        .S_AXI_ARREADY(arready),.S_AXI_RDATA(rdata),.S_AXI_RRESP(rresp),.S_AXI_RVALID(rvalid),
        .S_AXI_RREADY(rready),.M_AXIS_TDATA(tdata),.M_AXIS_TKEEP(tkeep),.M_AXIS_TVALID(tvalid),
        .M_AXIS_TREADY(tready),.M_AXIS_TLAST(tlast),.dbg_busy_o(dbg_busy),
        .dbg_stop_pending_o(dbg_stop_pending),.dbg_packet_seq_o(dbg_packet_seq),
        .dbg_source_reset_o(dbg_source_reset));

    function automatic [30:0] prbs_next(input [30:0] s);
        prbs_next={s[29:0],s[30]^s[27]};
    endfunction

    task automatic write_config(input integer mode,input integer words,input logic continuous,
                                input [31:0] fixedv,input [31:0] counterv,input [30:0] seed);
        logic [31:0] q;
        begin
            bfm.write(16'h0010,mode,4'hF,0,0,0,2'b00);
            bfm.write(16'h0014,fixedv,4'hF,0,0,0,2'b00);
            bfm.write(16'h0018,counterv,4'hF,0,0,0,2'b00);
            bfm.write(16'h001C,{1'b0,seed},4'hF,0,0,0,2'b00);
            bfm.write(16'h0020,words,4'hF,0,0,0,2'b00);
            bfm.write(16'h0024,continuous,4'hF,0,0,0,2'b00);
            bfm.write(16'h0028,version,4'hF,0,0,0,2'b00);
            bfm.write(16'h000C,32'h1,4'h1,0,0,0,2'b00);
            repeat(2) @(posedge clk);
            bfm.read(16'h002C,0,2'b00,q); if(!q[3]||!q[1]) $fatal(1,"config not active status=%h",q);
            version=version+1;
        end
    endtask

    task automatic run_single(input integer mode,input integer words,input integer rm);
        integer got,watchdog;
        logic [31:0] fixedv,counterv,expected;
        logic [30:0] seed,state;
        begin
            fixedv=32'hA5000000 ^ (mode<<16) ^ words;
            counterv=32'h10000000 ^ (mode<<20) ^ words;
            seed=31'h1234567 ^ words ^ mode; if(seed==0) seed=1;
            write_config(mode,words,0,fixedv,counterv,seed);
            ready_mode=rm; sink_enable=1; manual_ready_enable=0;
            bfm.write(16'h000C,32'h2,4'h1,0,0,0,2'b00);
            got=0; watchdog=0; state=seed;
            while(got<words) begin
                @(posedge clk); watchdog=watchdog+1; if(watchdog>200000) $fatal(1,"single watchdog mode=%0d words=%0d",mode,words);
                if(tvalid&&tready) begin
                    case(mode)
                        0: expected=counterv+got;
                        1: expected=fixedv;
                        2: expected=(got==0)?fixedv:0;
                        3: expected={1'b0,state};
                        default: expected=0;
                    endcase
                    if(tdata!==expected) $fatal(1,"single data mode=%0d words=%0d idx=%0d exp=%h got=%h",mode,words,got,expected,tdata);
                    if(tlast!==(got==words-1)) $fatal(1,"single TLAST mode=%0d words=%0d idx=%0d",mode,words,got);
                    if(mode==3) state=prbs_next(state);
                    got=got+1; total_words=total_words+1;
                end
            end
            total_packets=total_packets+1; repeat(2) @(posedge clk);
            if(dbg_busy) $fatal(1,"single did not idle");
        end
    endtask

    task automatic run_continuous(input integer mode,input integer words,input integer packets);
        integer got,watchdog,target_before_tail;
        logic [31:0] fixedv,counterv,expected;
        logic [30:0] seed,state;
        begin
            fixedv=32'h7FFF0001; counterv=32'h31415926; seed=31'h2468ACE1;
            write_config(mode,words,1,fixedv,counterv,seed);
            ready_mode=2; sink_enable=1; manual_ready_enable=0;
            bfm.write(16'h000C,32'h2,4'h1,0,0,0,2'b00);
            got=0; watchdog=0; state=seed; target_before_tail=packets*words-1;
            while(got<packets*words) begin
                @(posedge clk); watchdog=watchdog+1; if(watchdog>200000) $fatal(1,"continuous watchdog");
                if(tvalid&&tready) begin
                    case(mode)
                        0: expected=counterv+got;
                        1: expected=fixedv;
                        2: expected=((got%words)==0)?fixedv:0;
                        3: expected={1'b0,state};
                        default: expected=0;
                    endcase
                    if(tdata!==expected) $fatal(1,"continuous data mode=%0d idx=%0d exp=%h got=%h",mode,got,expected,tdata);
                    if(tlast!==((got%words)==words-1)) $fatal(1,"continuous TLAST idx=%0d",got);
                    if(mode==3) state=prbs_next(state);
                    got=got+1; total_words=total_words+1;
                    if(got==target_before_tail) begin
                        manual_ready_enable=1; manual_ready=0;
                        fork
                            begin
                                bfm.write(16'h000C,32'h4,4'h1,0,0,0,2'b00);
                                repeat(2) @(posedge clk);
                                if(!dbg_stop_pending) $fatal(1,"stop_pending not observed");
                                manual_ready=1;
                            end
                        join_none
                    end
                end
            end
            total_packets=total_packets+packets; repeat(4) @(posedge clk);
            manual_ready_enable=0;
            if(dbg_busy||dbg_stop_pending) $fatal(1,"continuous stop failed");
        end
    endtask

    task automatic run_soft_reset;
        integer got;
        begin
            write_config(0,17,0,0,32'hABC00000,1);
            ready_mode=0; sink_enable=1; manual_ready_enable=0;
            bfm.write(16'h000C,32'h2,4'h1,0,0,0,2'b00);
            got=0; while(got<3) begin @(posedge clk); if(tvalid&&tready) got=got+1; end
            manual_ready_enable=1; manual_ready=0;
            bfm.write(16'h000C,32'h10,4'h1,0,0,0,2'b00);
            wait(dbg_source_reset); wait(!dbg_source_reset); repeat(2) @(posedge clk);
            if(tvalid||dbg_busy) $fatal(1,"soft reset did not clear source");
            run_single(0,17,0);
            manual_ready_enable=0;
        end
    endtask

    integer m,j;
    initial begin
        lengths[0]=1; lengths[1]=2; lengths[2]=3; lengths[3]=4; lengths[4]=15; lengths[5]=16;
        lengths[6]=17; lengths[7]=255; lengths[8]=256; lengths[9]=257; lengths[10]=4095; lengths[11]=4096;
        bfm.init(); repeat(5) @(posedge clk); resetn=1; wait(!dbg_source_reset); repeat(3) @(posedge clk);
        for(m=0;m<4;m=m+1) for(j=0;j<12;j=j+1) run_single(m,lengths[j],j%4);
        run_continuous(0,17,3);
        run_continuous(3,17,3);
        run_continuous(2,15,3);
        run_soft_reset();
        if(assertion_failures!=0) $fatal(1,"assertion failures=%0d",assertion_failures);
        $display("M2B_AXIS_ADAPTER_PASS packets=%0d words=%0d",total_packets,total_words);
        $display("M2B_STREAM_SUBSYSTEM_PASS");
        $finish;
    end
endmodule
