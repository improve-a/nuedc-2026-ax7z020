`timescale 1ns/1ps
module tb_m5m7_bypass_chain;
    logic clk=0;always #5 clk=~clk;logic rst_n=0,clear=0,sv=0,rr=1;logic signed[17:0]sd;logic[63:0]idx;wire sr,rv;wire[1023:0]record;integer i;
    m5m7_bypass_measurement_chain dut(.clk(clk),.rst_n(rst_n),.clear_i(clear),.s_valid(sv),.s_ready(sr),.s_data(sd),
        .s_sample_index(idx),.s_source_id(2'd1),.s_m3_config_version(32'd3),.s_m4_config_version(32'd4),
        .capture_id_i(64'd77),.profile_id_i(16'd11),.config_version_i(32'd12),.record_valid_o(rv),.record_ready_i(rr),.record_o(record));
    initial begin #500000;$display("M5M7_BYPASS_RTL_FAIL timeout");$finish;end
    initial begin sd=0;idx=0;repeat(4)@(posedge clk);rst_n=1;repeat(3)@(posedge clk);
        for(i=0;i<1024;i=i+1)begin @(negedge clk);sv=1;idx=i;sd=(i==100)?18'sd100000:18'sd10;while(!sr)@(negedge clk);@(posedge clk);end
        @(negedge clk);sv=0;wait(rv);#1;
        if(record[31:0]!==32'h4D353752||record[127:64]!==64'd0||record[143:128]!==16'd11||record[191:160]!==32'd12||record[863:800]!==64'd77||record[735:704]!==32'd100)
            $display("M5M7_BYPASS_RTL_FAIL record=%h",record);
        else $display("M5M7_BYPASS_RTL_PASS");$finish;
    end
endmodule

