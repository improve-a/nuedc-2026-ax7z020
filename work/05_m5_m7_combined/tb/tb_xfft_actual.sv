`timescale 1ns/1ps
module tb_xfft_actual;
    logic clk=0;always #5 clk=~clk;logic rst_n=0,clear=0,sv=0,mr=1,sl=0;logic signed[23:0]si,sq;
    wire sr,mv,ml,ov,err;wire signed[23:0]re_out,im_out;wire[9:0]bin;wire[7:0]exp;
    m6_fft_wrapper dut(.clk(clk),.rst_n(rst_n),.clear_i(clear),.s_valid(sv),.s_ready(sr),.s_i(si),.s_q(sq),.s_last(sl),
        .m_valid(mv),.m_ready(mr),.m_real(re_out),.m_imag(im_out),.m_last(ml),.bin_index_o(bin),
        .block_exponent_o(exp),.overflow_o(ov),.protocol_error_o(err));
    integer cycle=0,first_in=-1,last_in=-1,first_out=-1,in_count=0,out_count=0,errors=0,i;
    always @(posedge clk)begin
        cycle=cycle+1;
        if(sv&&sr)begin if(first_in<0)first_in=cycle;last_in=cycle;in_count=in_count+1;end
        if(mv&&mr)begin
            if(first_out<0)first_out=cycle;
            if(bin!==out_count[9:0]||re_out!==24'sd1||im_out!==24'sd0)errors=errors+1;
            if(ml!==(out_count==1023))errors=errors+1;
            out_count=out_count+1;
        end
    end
    initial begin #1000000;$display("M5M7_FFT_ACTUAL_SIM_FAIL timeout");$finish;end
    initial begin si=0;sq=0;repeat(6)@(posedge clk);rst_n=1;repeat(4)@(posedge clk);
        for(i=0;i<1024;i=i+1)begin @(negedge clk);sv=1;si=(i==0)?24'sd1:24'sd0;sq=0;sl=(i==1023);while(!sr)@(negedge clk);@(posedge clk);end
        @(negedge clk);sv=0;sl=0;wait(out_count==1024);#1;
        $display("FFT_LATENCY_CYCLES=%0d",first_out-first_in);
        $display("FFT_INPUT_SPAN_CYCLES=%0d",last_in-first_in+1);
        $display("FFT_INPUTS=%0d FFT_OUTPUTS=%0d FFT_BLOCK_EXP=%0d",in_count,out_count,exp);
        if(errors==0&&!ov&&!err&&in_count==1024&&(last_in-first_in+1)==1024)$display("M5M7_FFT_ACTUAL_SIM_PASS");
        else $display("M5M7_FFT_ACTUAL_SIM_FAIL errors=%0d ov=%0d protocol=%0d",errors,ov,err);
        $finish;
    end
endmodule
