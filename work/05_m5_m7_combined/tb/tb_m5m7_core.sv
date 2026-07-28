`timescale 1ns/1ps

module tb_m5m7_core;
    logic clk = 0;
    always #5 clk = ~clk;
    logic rst_n = 0;
    integer errors = 0;
    task automatic check(input logic condition, input [8*80-1:0] message);
        if (!condition) begin $display("FAIL: %0s", message); errors = errors + 1; end
    endtask
    initial begin
        #200000;
        $display("M5M7_CORE_RTL_FAIL timeout");
        $finish;
    end

    logic nco_clear, nco_phase_load, nco_s_valid, nco_ready;
    logic [31:0] nco_phase_offset, nco_phase_inc;
    wire nco_s_ready, nco_valid;
    wire signed [15:0] nco_cos, nco_sin;
    wire [31:0] nco_phase;
    m5m7_nco u_nco(.clk(clk),.rst_n(rst_n),.clear_i(nco_clear),.phase_load_i(nco_phase_load),
        .phase_offset_i(nco_phase_offset),.phase_inc_i(nco_phase_inc),.sample_valid_i(nco_s_valid),
        .sample_ready_o(nco_s_ready),.nco_valid_o(nco_valid),.nco_ready_i(nco_ready),
        .cos_o(nco_cos),.sin_o(nco_sin),.phase_o(nco_phase));

    logic mix_clear, mix_s_valid, mix_ready, mix_last;
    logic signed [17:0] mix_data;
    logic signed [15:0] mix_cos, mix_sin;
    wire mix_s_ready, mix_valid, mix_out_last, mix_overflow;
    wire signed [19:0] mix_i, mix_q;
    m5_iq_mixer u_mixer(.clk(clk),.rst_n(rst_n),.clear_i(mix_clear),.s_valid(mix_s_valid),.s_ready(mix_s_ready),
        .s_data(mix_data),.s_cos(mix_cos),.s_sin(mix_sin),.s_last(mix_last),.m_valid(mix_valid),
        .m_ready(mix_ready),.m_i(mix_i),.m_q(mix_q),.m_last(mix_out_last),.overflow_o(mix_overflow));

    logic bp_clear,bp_s_valid,bp_m_ready,bp_s_last;
    logic [7:0] bp_s_data,bp_s_user;
    wire bp_s_ready,bp_m_valid,bp_m_last;
    wire [7:0] bp_m_data,bp_m_user;
    m5_stream_bypass #(.DATA_WIDTH(8),.USER_WIDTH(8)) u_bypass(.clk(clk),.rst_n(rst_n),.clear_i(bp_clear),
        .s_valid(bp_s_valid),.s_ready(bp_s_ready),.s_data(bp_s_data),.s_last(bp_s_last),.s_user(bp_s_user),
        .m_valid(bp_m_valid),.m_ready(bp_m_ready),.m_data(bp_m_data),.m_last(bp_m_last),.m_user(bp_m_user));

    logic dec_clear,dec_profile,dec_s_valid,dec_m_ready,dec_s_last;
    logic signed [19:0] dec_s_i,dec_s_q;
    wire dec_s_ready,dec_m_valid,dec_m_last,dec_warmup,dec_overflow;
    wire signed [21:0] dec_m_i,dec_m_q;
    m5_decimator_wrapper u_decimator(.clk(clk),.rst_n(rst_n),.clear_i(dec_clear),.profile_decim4_i(dec_profile),
        .s_valid(dec_s_valid),.s_ready(dec_s_ready),.s_i(dec_s_i),.s_q(dec_s_q),.s_last(dec_s_last),
        .m_valid(dec_m_valid),.m_ready(dec_m_ready),.m_i(dec_m_i),.m_q(dec_m_q),.m_last(dec_m_last),
        .warm_up_invalid_o(dec_warmup),.overflow_o(dec_overflow));

    integer nco_count;
    integer dec_count;
    logic signed [15:0] exp_cos [0:7];
    logic signed [15:0] exp_sin [0:7];
    initial begin
        exp_cos[0]=32767; exp_sin[0]=0;
        exp_cos[1]=23170; exp_sin[1]=23170;
        exp_cos[2]=0; exp_sin[2]=32767;
        exp_cos[3]=-23170; exp_sin[3]=23170;
        exp_cos[4]=-32768; exp_sin[4]=0;
        exp_cos[5]=-23170; exp_sin[5]=-23170;
        exp_cos[6]=0; exp_sin[6]=-32768;
        exp_cos[7]=23170; exp_sin[7]=-23170;
        nco_clear=0;nco_phase_load=0;nco_s_valid=0;nco_ready=1;nco_phase_offset=0;nco_phase_inc=32'h20000000;
        mix_clear=0;mix_s_valid=0;mix_ready=1;mix_last=0;mix_data=0;mix_cos=0;mix_sin=0;
        bp_clear=0;bp_s_valid=0;bp_m_ready=1;bp_s_last=0;bp_s_data=0;bp_s_user=0;
        dec_clear=0;dec_profile=0;dec_s_valid=0;dec_m_ready=1;dec_s_last=0;dec_s_i=0;dec_s_q=0;
        repeat(4) @(posedge clk); rst_n=1; @(posedge clk);

        $display("CORE_STAGE=NCO");
        nco_count=0; nco_s_valid=1;
        while(nco_count<8) begin
            @(posedge clk); #1;
            if(nco_valid) begin
                check(nco_cos===exp_cos[nco_count] && nco_sin===exp_sin[nco_count],"NCO Q1.15 sequence");
                nco_count=nco_count+1;
            end
        end
        nco_s_valid=0;

        $display("CORE_STAGE=MIXER");
        @(negedge clk); mix_s_valid=1;mix_data=1000;mix_cos=23170;mix_sin=23170;mix_last=1;
        @(posedge clk); @(negedge clk); mix_s_valid=0;
        wait(mix_valid); #1;
        check(mix_i==707 && mix_q==-707 && mix_out_last && !mix_overflow,"I/Q mixer sign rounding and last");

        $display("CORE_STAGE=BYPASS");
        @(negedge clk); bp_m_ready=0;bp_s_valid=1;bp_s_data=8'h12;bp_s_user=8'h34;bp_s_last=1;
        @(posedge clk); @(negedge clk); bp_s_valid=0;
        repeat(3) begin @(posedge clk); #1; check(bp_m_valid&&bp_m_data==8'h12&&bp_m_user==8'h34&&bp_m_last,"bypass stall stability"); end
        @(negedge clk); bp_m_ready=1; @(posedge clk);

        $display("CORE_STAGE=DECIMATOR_BYPASS");
        @(negedge clk); dec_s_valid=1;dec_s_i=123;dec_s_q=-45;dec_s_last=1;
        @(posedge clk); @(negedge clk); dec_s_valid=0;
        wait(dec_m_valid); #1; check(dec_m_i==123&&dec_m_q==-45&&dec_m_last&&!dec_overflow,"decimator bypass");
        @(posedge clk);
        $display("CORE_STAGE=DECIMATOR_R4");
        @(negedge clk);dec_clear=1;@(posedge clk);@(negedge clk);dec_clear=0;dec_profile=1;dec_count=0;
        repeat(8) begin
            @(negedge clk); dec_s_valid=1;dec_s_i=1000;dec_s_q=0;dec_s_last=0;
            @(posedge clk); #1; if(dec_m_valid) begin dec_count=dec_count+1;check(dec_warmup,"decimator warmup flag");end
        end
        @(negedge clk); dec_s_valid=0;
        while(dec_count<2) begin @(posedge clk); #1; if(dec_m_valid) dec_count=dec_count+1; end
        check(dec_count==2,"decimator R=4 output count");

        if(errors==0) $display("M5M7_CORE_RTL_PASS"); else $display("M5M7_CORE_RTL_FAIL errors=%0d",errors);
        $finish;
    end
endmodule
