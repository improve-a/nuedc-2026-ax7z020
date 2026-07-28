`timescale 1ns/1ps

module tb_an9767_dac1_interface;
    logic clk=0,rst=1,dynamic_active=0;
    always #10 clk=~clk;
    logic [13:0] source_code=14'h2000;
    logic [13:0] dac1_data,dac2_data,active_code;
    logic dac1_clk,dac1_wrt,dac2_clk,dac2_wrt,init_done,safe_mid;
    logic monitor_enable=0;
    realtime last_dac1_change;
    logic [13:0] hold_code;
    integer midpoint_load_edges=0;

    an9767_dac1_interface dut(
        .dac_clk_i(clk),.dac_rst_i(rst),.source_code_i(source_code),.dynamic_active_i(dynamic_active),
        .dac1_data_o(dac1_data),.dac1_clk_o(dac1_clk),.dac1_wrt_o(dac1_wrt),
        .dac2_data_o(dac2_data),.dac2_clk_o(dac2_clk),.dac2_wrt_o(dac2_wrt),
        .init_done_o(init_done),.safe_mid_active_o(safe_mid),.active_code_o(active_code));

    always @(dac1_data) last_dac1_change=$realtime;
    always @(posedge dac1_clk) begin
        if(!rst) begin
            if(dac1_wrt!==1'b1||dac2_clk!==1'b1||dac2_wrt!==1'b1)$fatal(1,"CLK/WRT rising edges not aligned");
            if(($realtime-last_dac1_change)<2.0)$fatal(1,"DATA setup below 2ns");
            hold_code=dac1_data;
            if(!init_done&&dac1_data===14'h2000&&dac2_data===14'h2000)
                midpoint_load_edges=midpoint_load_edges+1;
            fork begin #1.5;if(dac1_data!==hold_code)$fatal(1,"DATA hold below 1.5ns");end join_none
        end
    end
    always @(dac1_data or dac2_data or dac1_clk or dac1_wrt or dac2_clk or dac2_wrt)
        if(monitor_enable&&$isunknown({dac1_data,dac2_data,dac1_clk,dac1_wrt,dac2_clk,dac2_wrt}))
            $fatal(1,"DAC output contains X/Z");

    initial begin
        last_dac1_change=0;#1;monitor_enable=1;
        repeat(5)@(posedge clk);rst=0;
        wait(init_done);repeat(2)@(posedge clk);
        if(midpoint_load_edges<4)$fatal(1,"midpoint initialization load edges=%0d",midpoint_load_edges);
        if(dac1_data!==14'h2000||dac2_data!==14'h2000||!safe_mid)$fatal(1,"deterministic midpoint initialization failed");

        @(posedge clk);source_code<=14'h1ff0;dynamic_active<=1;
        @(negedge clk);#1;
        if(dac1_data!==14'h1ff0||dac2_data!==14'h2000)$fatal(1,"dynamic/DAC2 data handling failed");
        source_code<=14'h2010;
        @(negedge clk);#1;if(dac1_data!==14'h2010)$fatal(1,"DATA did not update on falling edge");
        @(posedge clk);#1;if(dac1_data!==14'h2010)$fatal(1,"DATA glitched at load edge");

        dynamic_active<=0;source_code<=14'h2000;
        @(negedge clk);#1;repeat(2)@(posedge clk);
        if(dac1_data!==14'h2000||!safe_mid)$fatal(1,"stop did not restore safe midpoint");

        rst=1;repeat(3)@(posedge clk);
        if(init_done||dac1_data!==14'h2000||dac2_data!==14'h2000)$fatal(1,"reset midpoint failed");
        rst=0;wait(init_done);
        $display("M3_AN9767_DAC1_INTERFACE_PASS");
        $finish;
    end
    initial begin #300_000;$fatal(1,"tb_an9767_dac1_interface timeout");end
endmodule
