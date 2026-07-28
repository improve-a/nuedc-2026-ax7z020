`timescale 1ns/1ps

module tb_m5m7_fft;
    logic clk=0; always #5 clk=~clk;
    logic rst_n=0; integer errors=0;
    task automatic check(input logic condition,input [8*80-1:0] message);
        if(!condition)begin $display("FAIL: %0s",message);errors=errors+1;end
    endtask
    initial begin #300000; $display("M5M7_FFT_RTL_FAIL timeout"); $finish; end

    logic win_clear,win_hann,win_sv,win_mr,win_sl;
    logic signed [21:0] win_si,win_sq;
    wire win_sr,win_mv,win_ml,win_ov;
    wire signed [23:0] win_mi,win_mq;
    wire [9:0] win_idx;
    m6_window_wrapper u_window(.clk(clk),.rst_n(rst_n),.clear_i(win_clear),.hann_enable_i(win_hann),
        .s_valid(win_sv),.s_ready(win_sr),.s_i(win_si),.s_q(win_sq),.s_last(win_sl),.m_valid(win_mv),
        .m_ready(win_mr),.m_i(win_mi),.m_q(win_mq),.m_last(win_ml),.sample_index_o(win_idx),.overflow_o(win_ov));

    logic fft_clear,fft_sv,fft_mr,fft_sl;
    logic signed [23:0] fft_si,fft_sq;
    wire fft_sr,fft_mv,fft_ml,fft_ov,fft_err;
    wire signed [23:0] fft_mi,fft_mq;
    wire [9:0] fft_bin; wire [7:0] fft_exp;
    m6_fft_wrapper u_fft(.clk(clk),.rst_n(rst_n),.clear_i(fft_clear),.s_valid(fft_sv),.s_ready(fft_sr),
        .s_i(fft_si),.s_q(fft_sq),.s_last(fft_sl),.m_valid(fft_mv),.m_ready(fft_mr),
        .m_real(fft_mi),.m_imag(fft_mq),.m_last(fft_ml),.bin_index_o(fft_bin),
        .block_exponent_o(fft_exp),.overflow_o(fft_ov),.protocol_error_o(fft_err));

    logic mag_clear,mag_sv,mag_mr,mag_sl;
    logic signed [23:0] mag_real,mag_imag;logic [9:0] mag_bin_in;
    wire mag_sr,mag_mv,mag_ml;wire [48:0] mag_metric;wire [9:0] mag_bin_out;
    m6_magnitude_squared u_mag(.clk(clk),.rst_n(rst_n),.clear_i(mag_clear),.s_valid(mag_sv),.s_ready(mag_sr),
        .s_real(mag_real),.s_imag(mag_imag),.s_bin(mag_bin_in),.s_last(mag_sl),.m_valid(mag_mv),
        .m_ready(mag_mr),.m_metric(mag_metric),.m_bin(mag_bin_out),.m_last(mag_ml));

    logic peak_clear,peak_sv,peak_pr,peak_sl;logic [48:0] peak_metric;logic [9:0] peak_bin_in;
    wire peak_sr,peak_pv,peak_boundary,peak_ambiguous;wire [9:0] peak_k;
    wire [48:0] peak_left,peak_center,peak_right;wire signed [49:0] peak_num;wire signed [50:0] peak_den;
    m6_peak_neighbor_capture u_peak(.clk(clk),.rst_n(rst_n),.clear_i(peak_clear),.exclude_dc_i(1'b1),
        .search_low_bin_i(10'd1),.search_high_bin_i(10'd6),.s_valid(peak_sv),.s_ready(peak_sr),
        .s_metric(peak_metric),.s_bin(peak_bin_in),.s_last(peak_sl),.peak_valid_o(peak_pv),.peak_ready_i(peak_pr),
        .k_peak_o(peak_k),.metric_left_o(peak_left),.metric_peak_o(peak_center),.metric_right_o(peak_right),
        .peak_at_boundary_o(peak_boundary),.peak_ambiguous_o(peak_ambiguous),
        .numerator_a_minus_c_o(peak_num),.denominator_a_minus_2b_plus_c_o(peak_den));

    integer out_count; integer fft_count; integer i; logic [48:0] metrics[0:7];
    always @(posedge clk) if(win_mv&&win_mr) begin
        if(out_count==0)check(win_mi==0&&win_idx==0,"Hann first endpoint");
        if(out_count==512)check(win_mi>=999&&win_mi<=1000&&win_idx==512,"Hann center gain");
        if(out_count==1023)check(win_mi==0&&win_idx==1023&&win_ml,"Hann last endpoint and TLAST");
        check(!win_ov,"window overflow");out_count=out_count+1;
    end
    always @(posedge clk) if(fft_mv&&fft_mr) begin
        check(fft_mi==fft_count+11&&fft_mq==-fft_count-21,"FFT wrapper payload order");
        check(fft_bin==fft_count,"FFT natural bin counter");
        if(fft_count==2)check(fft_ml,"FFT TLAST");
        fft_count=fft_count+1;
    end

    initial begin
        metrics[0]=1;metrics[1]=2;metrics[2]=5;metrics[3]=10;metrics[4]=7;metrics[5]=3;metrics[6]=2;metrics[7]=1;
        win_clear=0;win_hann=1;win_sv=0;win_mr=1;win_sl=0;win_si=0;win_sq=0;
        fft_clear=0;fft_sv=0;fft_mr=1;fft_sl=0;fft_si=0;fft_sq=0;
        mag_clear=0;mag_sv=0;mag_mr=1;mag_sl=0;mag_real=0;mag_imag=0;mag_bin_in=0;
        peak_clear=0;peak_sv=0;peak_pr=1;peak_sl=0;peak_metric=0;peak_bin_in=0;
        repeat(4)@(posedge clk);rst_n=1;repeat(3)@(posedge clk);
        $display("FFT_STAGE=WINDOW");out_count=0;
        for(i=0;i<1024;i=i+1)begin
            @(negedge clk);win_sv=1;win_si=1000;win_sq=0;win_sl=(i==1023);
            while(!win_sr)@(negedge clk);
            @(posedge clk);
        end
        @(negedge clk);win_sv=0;win_sl=0;wait(out_count==1024);

        $display("FFT_STAGE=WRAPPER");fft_count=0;
        for(i=0;i<3;i=i+1)begin
            @(negedge clk);fft_sv=1;fft_si=i+11;fft_sq=-i-21;fft_sl=(i==2);
            while(!fft_sr)@(negedge clk);
            @(posedge clk);
        end
        @(negedge clk);fft_sv=0;fft_sl=0;wait(fft_count==3);
        check(!fft_ov&&!fft_err&&fft_exp==0,"FFT wrapper metadata/protocol");

        $display("FFT_STAGE=MAGNITUDE");
        @(negedge clk);mag_sv=1;mag_real=3;mag_imag=-4;mag_bin_in=9;mag_sl=1;
        @(posedge clk);@(negedge clk);mag_sv=0;wait(mag_mv);#1;
        check(mag_metric==25&&mag_bin_out==9&&mag_ml,"magnitude squared full precision");

        $display("FFT_STAGE=PEAK");
        for(i=0;i<8;i=i+1)begin
            @(negedge clk);peak_sv=1;peak_metric=metrics[i];peak_bin_in=i;peak_sl=(i==7);
            while(!peak_sr)@(negedge clk);@(posedge clk);
        end
        @(negedge clk);peak_sv=0;peak_sl=0;wait(peak_pv);#1;
        check(peak_k==3&&peak_left==5&&peak_center==10&&peak_right==7,"peak and three neighbors");
        check(!peak_boundary&&!peak_ambiguous&&peak_num==-2&&peak_den==-8,"peak flags numerator denominator");
        if(errors==0)$display("M5M7_FFT_RTL_PASS");else $display("M5M7_FFT_RTL_FAIL errors=%0d",errors);
        $finish;
    end
endmodule

