`timescale 1ns/1ps

module tb_m2_ctrl_regs;
    logic clk=0, resetn=0;
    always #5 clk=~clk;
    logic [15:0] awaddr; logic [2:0] awprot; logic awvalid,awready;
    logic [31:0] wdata; logic [3:0] wstrb; logic wvalid,wready;
    logic [1:0] bresp; logic bvalid,bready;
    logic [15:0] araddr; logic [2:0] arprot; logic arvalid,arready;
    logic [31:0] rdata; logic [1:0] rresp; logic rvalid,rready;
    logic [2:0] mode; logic [31:0] fixedv,counterv,versionv;
    logic [30:0] prbs; logic [12:0] words; logic continuous;
    logic commit,start,stop,clear,soft_cmd,snapshot;
    logic commit_accept=0,config_apply=0,commit_conflict=0,pending=0,active=0,busy=0,idle=1,stop_pending=0;
    logic [31:0] active_version=0,packet_seq=0,error_count=0;
    logic [63:0] total=0; logic [12:0] last_words=0; logic [9:0] sticky=0;
    logic [7:0] last_code=0; logic reset_busy=0;
    integer pulse_commit=0,pulse_start=0,pulse_stop=0,pulse_clear=0,pulse_soft=0,pulse_snapshot=0;
    integer i,seed; logic [31:0] q,ref_fixed,ref_counter,signature,lfsr;
    logic advance_live=0;

    m2_axi_lite_bfm bfm(.*);
    m2_ctrl_regs_axi dut(
        .shadow_mode_o(mode),.shadow_fixed_value_o(fixedv),.shadow_counter_init_o(counterv),
        .shadow_prbs_seed_o(prbs),.shadow_packet_words_o(words),.shadow_continuous_o(continuous),
        .shadow_config_version_o(versionv),.cfg_commit_o(commit),.start_o(start),.stop_o(stop),
        .error_clear_o(clear),.source_soft_reset_o(soft_cmd),.status_snapshot_o(snapshot),
        .commit_accept_i(commit_accept),.config_apply_i(config_apply),.commit_conflict_i(commit_conflict),
        .pending_valid_i(pending),.active_config_valid_i(active),.active_config_version_i(active_version),
        .busy_i(busy),.idle_i(idle),.stop_pending_i(stop_pending),.packet_seq_i(packet_seq),
        .total_transfer_count_i(total),.last_completed_words_i(last_words),.sticky_error_i(sticky),
        .error_count_i(error_count),.last_error_code_i(last_code),.source_reset_busy_i(reset_busy),
        .S_AXI_ACLK(clk),.S_AXI_ARESETN(resetn),.S_AXI_AWADDR(awaddr),.S_AXI_AWPROT(awprot),
        .S_AXI_AWVALID(awvalid),.S_AXI_AWREADY(awready),.S_AXI_WDATA(wdata),.S_AXI_WSTRB(wstrb),
        .S_AXI_WVALID(wvalid),.S_AXI_WREADY(wready),.S_AXI_BRESP(bresp),.S_AXI_BVALID(bvalid),
        .S_AXI_BREADY(bready),.S_AXI_ARADDR(araddr),.S_AXI_ARPROT(arprot),.S_AXI_ARVALID(arvalid),
        .S_AXI_ARREADY(arready),.S_AXI_RDATA(rdata),.S_AXI_RRESP(rresp),.S_AXI_RVALID(rvalid),.S_AXI_RREADY(rready));

    always @(posedge clk) if(resetn) begin
        if(commit) pulse_commit<=pulse_commit+1; if(start) pulse_start<=pulse_start+1;
        if(stop) pulse_stop<=pulse_stop+1; if(clear) pulse_clear<=pulse_clear+1;
        if(soft_cmd) pulse_soft<=pulse_soft+1; if(snapshot) pulse_snapshot<=pulse_snapshot+1;
        if(advance_live) begin
            total <= total + 64'h00000001_00000003;
            packet_seq <= packet_seq + 1;
        end
    end

    initial begin
        bfm.init(); seed=$urandom;
        ref_fixed=0; ref_counter=0; signature=0; lfsr=seed;
        repeat(4) @(posedge clk); resetn=1; repeat(3) @(posedge clk);
        bfm.read(16'h0000,0,2'b00,q); if(q!==32'h4D325A30) $fatal(1,"ID");
        bfm.read(16'h001C,5,2'b00,q); if(q!==1) $fatal(1,"PRBS reset");
        bfm.write(16'h0014,32'h11223344,4'hF,0,3,7,2'b00); ref_fixed=32'h11223344;
        bfm.write(16'h0014,32'hAA00CC00,4'b1010,4,0,0,2'b00); ref_fixed=32'hAA22CC44;
        bfm.read(16'h0014,4,2'b00,q); if(q!==ref_fixed) $fatal(1,"WSTRB %h",q);
        bfm.write(16'h000C,32'h0000003F,4'h1,0,0,12,2'b00);
        repeat(3) @(posedge clk);
        if(pulse_commit!=1||pulse_start!=1||pulse_stop!=1||pulse_clear!=1||pulse_soft!=1||pulse_snapshot!=1)
            $fatal(1,"W1P repeated/missing %0d %0d %0d %0d %0d %0d",pulse_commit,pulse_start,pulse_stop,pulse_clear,pulse_soft,pulse_snapshot);
        active_version=32'h89ABCDEF; last_words=13'd4096; sticky=10'h155; error_count=32'h12345678; last_code=8'h0A;
        total=64'h1122334455667788; packet_seq=32'hCAFEBABE; busy=1; idle=0; active=1;
        bfm.write(16'h000C,32'h20,4'h1,0,0,0,2'b00);
        advance_live=1;
        total=64'hDEADBEEF01234567; packet_seq=0; active_version=0; last_words=0;
        bfm.read(16'h004C,2,2'b00,q); if(q!==32'h55667788) $fatal(1,"snap lo %h",q);
        bfm.read(16'h0050,2,2'b00,q); if(q!==32'h11223344) $fatal(1,"snap hi %h",q);
        bfm.read(16'h0048,0,2'b00,q); if(q!==32'hCAFEBABE) $fatal(1,"snap seq");
        bfm.read(16'h0044,0,2'b00,q); if(q!==32'h89ABCDEF) $fatal(1,"snap version");
        bfm.write(16'h0002,0,4'hF,0,0,0,2'b10);
        bfm.read(16'h0070,0,2'b10,q);

        for(i=0;i<500;i=i+1) begin
            lfsr={lfsr[30:0],lfsr[31]^lfsr[21]^lfsr[1]^lfsr[0]};
            if(lfsr[0]) begin
                if(lfsr[1]) begin
                    bfm.write(16'h0014,lfsr,4'hF,lfsr[3:2],lfsr[5:4],lfsr[7:6],2'b00);
                    ref_fixed=lfsr;
                end else begin
                    bfm.write(16'h0018,lfsr,4'hF,lfsr[3:2],lfsr[5:4],lfsr[7:6],2'b00);
                    ref_counter=lfsr;
                end
            end else begin
                bfm.read(lfsr[1]?16'h0014:16'h0018,lfsr[3:2],2'b00,q);
                if(q!==(lfsr[1]?ref_fixed:ref_counter)) $fatal(1,"random ref i=%0d",i);
                signature={signature[30:0],signature[31]^q[0]^lfsr[8]};
            end
        end
        $display("M2B_CTRL_SIGNATURE seed=%08x signature=%08x",seed,signature);
        $display("M2B_CTRL_REGS_PASS");
        $display("M2B_RANDOM_REGRESSION_PASS");
        $finish;
    end
endmodule
