`timescale 1ns/1ps

module tb_cdc_snapshot;
    logic src_clk=0,dst_clk=0,src_rst=1,dst_rst=1;
    always #9.433 src_clk=~src_clk;
    always #10 dst_clk=~dst_clk;
    logic [127:0] src_data_i;
    logic dst_request_i,dst_busy_o,dst_valid_o;
    logic [127:0] dst_data_o;
    logic [127:0] expected;

    cdc_snapshot #(.WIDTH(128)) dut(.*);

    task automatic request_and_check(input [127:0] value);
        begin
            @(negedge src_clk);src_data_i=value;
            repeat(3) @(posedge src_clk);
            expected=value;
            @(negedge dst_clk);dst_request_i=1;
            @(negedge dst_clk);dst_request_i=0;
            wait(dst_valid_o);
            if(dst_data_o!==expected)$fatal(1,"snapshot torn got=%032x exp=%032x",dst_data_o,expected);
            @(posedge dst_clk);
        end
    endtask

    initial begin
        src_data_i=0;dst_request_i=0;
        repeat(5) @(posedge dst_clk);src_rst=0;dst_rst=0;
        request_and_check(128'h00112233445566778899aabbccddeeff);
        request_and_check(128'hfedcba98765432100123456789abcdef);
        @(negedge dst_clk);dst_request_i=1;@(negedge dst_clk);dst_request_i=0;
        wait(dst_busy_o);
        @(negedge dst_clk);dst_request_i=1;@(negedge dst_clk);dst_request_i=0;
        wait(dst_valid_o);
        if(dst_busy_o)$fatal(1,"snapshot busy stuck");
        $display("M3_CDC_SNAPSHOT_PASS");
        $finish;
    end
endmodule
