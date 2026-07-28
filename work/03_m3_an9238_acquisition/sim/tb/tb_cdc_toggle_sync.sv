`timescale 1ns/1ps

module tb_cdc_toggle_sync;
    logic src_clk=0,dest_clk=0,src_rst=1,dest_rst=1,src_pulse_i=0;
    logic src_toggle_o,dest_pulse_o;
    integer pulse_count=0;

    always #10 src_clk=~src_clk;
    always #9 dest_clk=~dest_clk;

    cdc_toggle_sync dut(.*);

    always @(posedge dest_clk) if(dest_pulse_o) pulse_count<=pulse_count+1;

    task automatic source_pulse;
        begin
            @(negedge src_clk);src_pulse_i=1;
            @(negedge src_clk);src_pulse_i=0;
        end
    endtask

    initial begin
        repeat(5)@(posedge src_clk);src_rst=0;
        repeat(5)@(posedge dest_clk);dest_rst=0;
        repeat(6)@(posedge dest_clk);

        source_pulse();
        wait(pulse_count==1);
        if(src_toggle_o!==1'b1)$fatal(1,"first source toggle missing");

        // Reproduce the hardware recovery condition: only the destination
        // domain is reset while the source toggle remains high.
        @(negedge dest_clk);dest_rst=1;
        repeat(4)@(posedge dest_clk);
        @(negedge dest_clk);dest_rst=0;
        repeat(12)@(posedge dest_clk);
        if(pulse_count!=1)$fatal(1,"destination reset created a phantom command");

        source_pulse();
        wait(pulse_count==2);
        if(src_toggle_o!==1'b0)$fatal(1,"post-reset source toggle missing");

        @(negedge dest_clk);dest_rst=1;
        repeat(4)@(posedge dest_clk);
        @(negedge dest_clk);dest_rst=0;
        repeat(12)@(posedge dest_clk);
        if(pulse_count!=2)$fatal(1,"low-level destination reset created a phantom command");

        source_pulse();
        wait(pulse_count==3);
        $display("M3_CDC_TOGGLE_ASYMMETRIC_RESET_PASS");
        $finish;
    end

    initial begin #100_000;$fatal(1,"tb_cdc_toggle_sync timeout");end
endmodule
