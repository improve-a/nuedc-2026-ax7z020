`timescale 1ns/1ps

module tb_packetizer_length #(
    parameter integer LENGTH=2
);
    localparam int MAX_SAMPLES=8192;
    localparam int COUNT_W=$clog2(MAX_SAMPLES+1);
    logic clk=0,rst=1,start_i=0,abort_i=0;
    always #10 clk=~clk;
    logic [COUNT_W-1:0] requested_samples_i=LENGTH;
    logic producer_active_i=0,producer_done_i=0,fatal_in_i=0;
    logic fifo_sample_valid_i;logic [15:0] fifo_sample_data_i;logic fifo_sample_ready_o;
    logic [31:0] m_axis_tdata;logic [3:0] m_axis_tkeep;logic m_axis_tvalid,m_axis_tready=0,m_axis_tlast;
    logic busy_o,done_o,fatal_o;logic [7:0] error_code_o;logic [COUNT_W-1:0] samples_sent_o;
    integer next_sample,word_count;

    adc_debug_packetizer #(.MAX_SAMPLES(MAX_SAMPLES)) dut(.*);
    assign fifo_sample_valid_i=producer_active_i;
    assign fifo_sample_data_i=next_sample[15:0];

    always @(posedge clk) begin
        if(rst)next_sample<=0;
        else if(fifo_sample_valid_i&&fifo_sample_ready_o)begin
            next_sample<=next_sample+1;
            if(next_sample+1==LENGTH)begin producer_active_i<=0;producer_done_i<=1;end
        end
    end
    always @(negedge clk) if(!rst)m_axis_tready<=(($time/10)%9!=2)&&(($time/10)%13!=5);
    always @(posedge clk) if(!rst&&m_axis_tvalid&&m_axis_tready)begin
        if(m_axis_tdata!=={16'((word_count*2)+1),16'(word_count*2)})$fatal(1,"length %0d word %0d data %08x",LENGTH,word_count,m_axis_tdata);
        if(m_axis_tkeep!=4'hf||m_axis_tlast!==(word_count==(LENGTH/2-1)))$fatal(1,"length %0d sideband word %0d",LENGTH,word_count);
        word_count<=word_count+1;
    end
    initial begin
        next_sample=0;word_count=0;repeat(5)@(posedge clk);rst=0;
        producer_active_i=1;producer_done_i=0;
        @(negedge clk);start_i=1;@(negedge clk);start_i=0;
        wait(done_o);repeat(2)@(posedge clk);
        if(fatal_o||samples_sent_o!=LENGTH||word_count!=LENGTH/2)$fatal(1,"length %0d terminal mismatch",LENGTH);
        $display("M3_PACKETIZER_LENGTH_PASS LENGTH=%0d",LENGTH);$finish;
    end
    initial begin #1_000_000;$fatal(1,"length %0d timeout",LENGTH);end
endmodule

module tb_packetizer_length_2;tb_packetizer_length #(.LENGTH(2))u();endmodule
module tb_packetizer_length_4;tb_packetizer_length #(.LENGTH(4))u();endmodule
module tb_packetizer_length_16;tb_packetizer_length #(.LENGTH(16))u();endmodule
module tb_packetizer_length_258;tb_packetizer_length #(.LENGTH(258))u();endmodule
module tb_packetizer_length_1024;tb_packetizer_length #(.LENGTH(1024))u();endmodule
module tb_packetizer_length_4096;tb_packetizer_length #(.LENGTH(4096))u();endmodule
module tb_packetizer_length_8192;tb_packetizer_length #(.LENGTH(8192))u();endmodule
