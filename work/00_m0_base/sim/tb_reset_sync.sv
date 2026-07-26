`timescale 1ns/1ps

module tb_reset_sync;
    logic clk_a=0, clk_b=0;
    logic arst_a=1, arst_b=1;
    logic rst_a, rst_b;
    always #3.5 clk_a=~clk_a;
    always #5.5 clk_b=~clk_b;
    reset_sync a(.clk(clk_a),.async_reset_request(arst_a),.reset_o(rst_a));
    reset_sync b(.clk(clk_b),.async_reset_request(arst_b),.reset_o(rst_b));

    initial begin
        #1;
        if(!rst_a || !rst_b) $fatal(1,"asynchronous assertion failed");
        #8.2 arst_a=0;
        #1.3;
        if(!rst_a) $fatal(1,"reset released combinationally");
        repeat(2) @(posedge clk_a);
        #0.1;
        if(rst_a) $fatal(1,"reset A did not synchronously release");
        if(!rst_b) $fatal(1,"domain B depended on A");
        #2 arst_a=1;
        #0.1 if(!rst_a) $fatal(1,"second async assertion failed");
        #4 arst_a=0;
        repeat(2) @(posedge clk_a);
        #0.1 if(rst_a) $fatal(1,"second release failed");
        #1 arst_b=0;
        repeat(2) @(posedge clk_b);
        #0.1 if(rst_b) $fatal(1,"reset B release failed");
        begin integer pass_fd; pass_fd=$fopen("m0_test.pass","w"); $fdisplay(pass_fd,"PASS"); $fclose(pass_fd); end
        $display("TB_RESET_SYNC_PASS");
        $finish;
    end
endmodule
