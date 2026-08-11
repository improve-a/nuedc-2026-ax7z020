`timescale 1ns/1ps

module tb_m5m7_ddc;
    logic clk=0;always #5 clk=~clk;logic rst_n=0;integer errors=0;
    task automatic check(input logic condition,input [8*80-1:0] message);if(!condition)begin $display("FAIL: %0s",message);errors=errors+1;end endtask
    initial begin #300000;$display("M5M7_DDC_RTL_FAIL timeout");$finish;end
    logic clear,profile,sv,mr,sl;logic signed [17:0] sd;wire sr,mv,ml,warm,ov;wire signed [21:0] mi,mq;
    m5_ddc_chain u_chain(.clk(clk),.rst_n(rst_n),.clear_i(clear),.phase_inc_i(32'h20000000),.profile_decim4_i(profile),
        .s_valid(sv),.s_ready(sr),.s_data(sd),.s_last(sl),.m_valid(mv),.m_ready(mr),.m_i(mi),.m_q(mq),.m_last(ml),
        .warm_up_invalid_o(warm),.overflow_o(ov));
    logic signed [17:0] tone[0:7];integer i;integer out_count;integer sum_i;integer sum_q;integer stable_count;integer stable_sum_i;integer stable_sum_q;integer last_count;
    always @(posedge clk)if(mv&&mr)begin out_count=out_count+1;sum_i=sum_i+$signed(mi);sum_q=sum_q+$signed(mq);if(!warm)begin stable_count=stable_count+1;stable_sum_i=stable_sum_i+$signed(mi);stable_sum_q=stable_sum_q+$signed(mq);end if(ml)last_count=last_count+1;check(!ov,"DDC chain overflow");end
    initial begin
        tone[0]=1000;tone[1]=707;tone[2]=0;tone[3]=-707;tone[4]=-1000;tone[5]=-707;tone[6]=0;tone[7]=707;
        clear=0;profile=0;sv=0;mr=1;sl=0;sd=0;out_count=0;sum_i=0;sum_q=0;stable_count=0;stable_sum_i=0;stable_sum_q=0;last_count=0;
        repeat(4)@(posedge clk);@(negedge clk);rst_n=1;repeat(2)@(posedge clk);
        $display("DDC_STAGE=BYPASS_PROFILE");
        for(i=0;i<64;i=i+1)begin @(negedge clk);sv=1;sd=tone[i%8];sl=(i==63);while(!sr)@(negedge clk);@(posedge clk);@(negedge clk);sv=0;sl=0;if(i==20)begin mr=0;repeat(3)@(posedge clk);@(negedge clk);mr=1;end end
        @(negedge clk);sv=0;sl=0;wait(out_count==64);#1;
        check(sum_i>31000&&sum_i<33000&&sum_q>-100&&sum_q<100,"DDC bypass mean I/Q sign");check(last_count==1,"DDC bypass TLAST");

        $display("DDC_STAGE=DECIM4_PROFILE");@(negedge clk);clear=1;@(posedge clk);@(negedge clk);clear=0;profile=1;
        out_count=0;sum_i=0;sum_q=0;stable_count=0;stable_sum_i=0;stable_sum_q=0;last_count=0;
        for(i=0;i<256;i=i+1)begin @(negedge clk);sv=1;sd=tone[i%8];sl=(i==255);while(!sr)@(negedge clk);@(posedge clk);@(negedge clk);sv=0;sl=0;end
        @(negedge clk);sv=0;sl=0;wait(out_count==64);#1;
        check(stable_count>=56,"DDC decimator warmup completion");
        check(stable_sum_i/stable_count>490&&stable_sum_i/stable_count<510,"DDC decimated I DC level");
        check(stable_sum_q/stable_count>-3&&stable_sum_q/stable_count<3,"DDC decimated Q near zero");
        check(last_count==1,"DDC decimated TLAST");
        if(errors==0)$display("M5M7_DDC_RTL_PASS");else $display("M5M7_DDC_RTL_FAIL errors=%0d",errors);$finish;
    end
endmodule
