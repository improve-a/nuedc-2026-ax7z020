`timescale 1ns/1ps

module tb_packetizer_negative;
    localparam int MAX_SAMPLES=8192,COUNT_W=$clog2(MAX_SAMPLES+1);
    logic clk=0,rst=1,start_i=0,abort_i=0;always #10 clk=~clk;
    logic [COUNT_W-1:0] requested_samples_i;logic producer_active_i=0,producer_done_i=0,fatal_in_i=0;
    logic fifo_sample_valid_i;logic [15:0] fifo_sample_data_i;logic fifo_sample_ready_o;
    logic [31:0] m_axis_tdata;logic [3:0] m_axis_tkeep;logic m_axis_tvalid,m_axis_tready=1,m_axis_tlast;
    logic busy_o,done_o,fatal_o;logic [7:0] error_code_o;logic [COUNT_W-1:0] samples_sent_o;
    integer provided,limit,handshakes;
    assign fifo_sample_valid_i=producer_active_i&&(provided<limit);
    assign fifo_sample_data_i=provided[15:0];
    adc_debug_packetizer #(.MAX_SAMPLES(MAX_SAMPLES))dut(.*);
    always @(posedge clk)begin
        if(rst)provided<=0;
        else if(fifo_sample_valid_i&&fifo_sample_ready_o)begin
            provided<=provided+1;
            if(provided+1==limit)begin producer_active_i<=0;producer_done_i<=1;end
        end
        if(!rst&&m_axis_tvalid&&m_axis_tready)handshakes<=handshakes+1;
    end
    task automatic abort_clear;
        begin @(negedge clk);abort_i=1;@(negedge clk);abort_i=0;repeat(2)@(posedge clk);end
    endtask
    task automatic start_count(input integer n,input integer supply);
        begin
            requested_samples_i=n;provided=0;limit=supply;producer_active_i=(supply>0);producer_done_i=(supply==0);
            @(negedge clk);start_i=1;@(negedge clk);start_i=0;
        end
    endtask
    task automatic invalid_count(input integer n);
        begin
            abort_clear();start_count(n,0);repeat(2)@(posedge clk);
            if(!fatal_o||m_axis_tvalid)$fatal(1,"invalid count %0d accepted",n);
        end
    endtask
    initial begin
        requested_samples_i=0;provided=0;limit=0;handshakes=0;
        repeat(5)@(posedge clk);rst=0;
        invalid_count(0);invalid_count(1);invalid_count(3);invalid_count(8193);

        abort_clear();start_count(16,16);repeat(2)@(posedge clk);
        @(negedge clk);start_i=1;@(negedge clk);start_i=0;repeat(2)@(posedge clk);
        if(!fatal_o||error_code_o!=m3_pkg::ERR_START_WHILE_BUSY)$fatal(1,"start while busy not rejected");

        abort_clear();start_count(16,6);wait(fatal_o);
        if(error_code_o!=m3_pkg::ERR_PRODUCER_SHORT)$fatal(1,"producer short code=%02x",error_code_o);

        abort_clear();m_axis_tready=0;handshakes=0;start_count(4,4);repeat(100)@(posedge clk);
        if(fatal_o||!m_axis_tvalid)$fatal(1,"long TREADY stall mishandled");
        m_axis_tready=1;wait(done_o);if(handshakes!=2)$fatal(1,"stall recovery words=%0d",handshakes);

        abort_clear();start_count(16,16);repeat(4)@(posedge clk);abort_clear();
        if(busy_o||fatal_o||m_axis_tvalid)$fatal(1,"abort did not return idle");

        start_count(2,2);wait(done_o);if(fatal_o||samples_sent_o!=2)$fatal(1,"post-abort recovery failed");
        $display("M3_PACKETIZER_NEGATIVE_AND_RECOVERY_PASS");$finish;
    end
    initial begin #500_000;$fatal(1,"packetizer negative timeout");end
endmodule
