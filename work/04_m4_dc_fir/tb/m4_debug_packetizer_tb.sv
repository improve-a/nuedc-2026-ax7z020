`timescale 1ns/1ps
module m4_debug_packetizer_tb;
    reg clk=0;always #5 clk=~clk;reg rst=1,start=0,abort=0,producer_active=0,producer_done=0,fatal_in=0,drain_empty=0;
    reg [13:0] requested=0;reg sample_valid=0;reg signed [17:0] sample_data=0;wire sample_ready;
    wire [31:0] tdata;wire [3:0] tkeep;wire tvalid,tlast;reg tready=0;wire busy,done,fatal;wire [7:0] error;wire [13:0] sent;
    integer cycle=0,accepted=0,received=0,errors=0,consecutive=0,max_consecutive=0,fd,expected_base=-32,expected_count=64;string report_path;reg [32:0] held_axis;
    m4_debug_packetizer #(.MAX_SAMPLES(8192),.COUNT_W(14)) dut(.clk(clk),.rst(rst),.start_i(start),.abort_i(abort),.requested_samples_i(requested),.producer_active_i(producer_active),.producer_done_i(producer_done),.fatal_in_i(fatal_in),.drain_empty_i(drain_empty),.sample_valid_i(sample_valid),.sample_data_i(sample_data),.sample_ready_o(sample_ready),.m_axis_tdata(tdata),.m_axis_tkeep(tkeep),.m_axis_tvalid(tvalid),.m_axis_tready(tready),.m_axis_tlast(tlast),.busy_o(busy),.done_o(done),.fatal_o(fatal),.error_code_o(error),.samples_sent_o(sent));
    always @(posedge clk) begin
        cycle=cycle+1;
        if(sample_valid&&sample_ready) begin accepted=accepted+1;sample_data<=sample_data+1;end
        if(tvalid&&tready) begin
            if($signed(tdata)!==(expected_base+received)) begin $display("PACKET_DATA_MISMATCH i=%0d got=%0d",received,$signed(tdata));errors=errors+1;end
            if(tlast!==(received==expected_count-1)) errors=errors+1;
            received=received+1;consecutive=consecutive+1;if(consecutive>max_consecutive)max_consecutive=consecutive;
        end else if(tready) consecutive=0;
    end
    initial begin
        if(!$value$plusargs("REPORT_PATH=%s",report_path))report_path="m4_debug_packetizer_observed.txt";
        repeat(4)@(posedge clk);@(negedge clk);rst=0;requested=64;sample_data=-32;start=1;tready=1;
        @(negedge clk);start=0;producer_active=1;sample_valid=1;
        wait(accepted==64);@(negedge clk);sample_valid=0;producer_active=0;producer_done=1;drain_empty=1;
        wait(done);@(posedge clk);
        if(received!=64||sent!=64||fatal||error!=0||max_consecutive<63)errors=errors+1;
        // A second packet with bounded output stalls proves stable hold and recovery.
        @(negedge clk);producer_done=0;drain_empty=0;requested=16;sample_data=100;start=1;tready=1;accepted=0;received=0;expected_base=100;expected_count=16;
        @(negedge clk);start=0;producer_active=1;sample_valid=1;
        repeat(6)@(negedge clk);tready=0;@(posedge clk);#1;held_axis={tlast,tdata};
        repeat(8)begin @(posedge clk);#1;if(!tvalid||{tlast,tdata}!==held_axis)errors=errors+1;end
        tready=1;wait(accepted==16);@(negedge clk);sample_valid=0;producer_active=0;producer_done=1;drain_empty=1;wait(done);@(posedge clk);
        if(received!=16||sent!=16||fatal||error!=0)errors=errors+1;
        fd=$fopen(report_path,"w");$fdisplay(fd,"ERRORS=%0d",errors);$fdisplay(fd,"FIRST_PACKET_MAX_CONSECUTIVE=%0d",max_consecutive);
        if(errors==0)begin $fdisplay(fd,"PACKETIZER_ONE_SAMPLE_PER_CLOCK_PASS=1");$fdisplay(fd,"PACKETIZER_BACKPRESSURE_TLAST_PASS=1");$display("M4_PACKETIZER_RTL_PASS");end
        else begin $fdisplay(fd,"M4_PACKETIZER_RTL_PASS=0");$fatal(1,"packetizer errors=%0d",errors);end
        $fclose(fd);$finish;
    end
endmodule
