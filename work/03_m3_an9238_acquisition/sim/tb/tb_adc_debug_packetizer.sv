`timescale 1ns/1ps

module tb_adc_debug_packetizer;
    localparam int MAX_SAMPLES = 8192;
    logic clk=0, rst=1;
    always #10 clk=~clk;

    logic start_i, abort_i;
    logic [13:0] requested_samples_i;
    logic producer_active_i, producer_done_i, fatal_in_i;
    logic fifo_sample_valid_i;
    logic [15:0] fifo_sample_data_i;
    logic fifo_sample_ready_o;
    logic [31:0] m_axis_tdata;
    logic [3:0] m_axis_tkeep;
    logic m_axis_tvalid, m_axis_tready, m_axis_tlast;
    logic busy_o, done_o, fatal_o;
    logic [7:0] error_code_o;
    logic [13:0] samples_sent_o;
    integer next_sample, expected_word, handshakes;
    bit insert_empty;

    adc_debug_packetizer #(.MAX_SAMPLES(MAX_SAMPLES)) dut (.*);

    always_comb begin
        fifo_sample_valid_i = producer_active_i && !insert_empty;
        fifo_sample_data_i = next_sample[15:0];
    end

    always @(posedge clk) begin
        if (rst) next_sample <= 0;
        else if (fifo_sample_valid_i && fifo_sample_ready_o) next_sample <= next_sample + 1;
    end

    always @(posedge clk) begin
        if (rst) begin expected_word<=0; handshakes<=0; end
        else if (m_axis_tvalid && m_axis_tready) begin
            if (m_axis_tdata !== {16'((expected_word*2)+1),16'(expected_word*2)})
                $fatal(1,"packet data mismatch word=%0d got=%08x",expected_word,m_axis_tdata);
            if (m_axis_tkeep !== 4'hf) $fatal(1,"TKEEP mismatch");
            if (m_axis_tlast !== (expected_word == 7)) $fatal(1,"TLAST mismatch word=%0d",expected_word);
            expected_word <= expected_word + 1;
            handshakes <= handshakes + 1;
        end
    end

    initial begin
        start_i=0; abort_i=0; requested_samples_i=0; producer_active_i=0;
        producer_done_i=0; fatal_in_i=0; m_axis_tready=0; insert_empty=0;
        repeat(4) @(posedge clk); rst=0;

        // Invalid odd request must fail without producing an AXIS word.
        @(negedge clk); requested_samples_i=3; start_i=1;
        @(negedge clk); start_i=0;
        repeat(2) @(posedge clk);
        if (!fatal_o || error_code_o==0) $fatal(1,"odd request accepted");

        // Abort/reset clears the transaction-local fatal and starts a legal packet.
        @(negedge clk); abort_i=1; @(negedge clk); abort_i=0;
        requested_samples_i=16; producer_active_i=1; producer_done_i=0;
        @(negedge clk); start_i=1; @(negedge clk); start_i=0;

        // A temporary empty while producer remains active is legal.
        repeat(3) @(posedge clk);
        insert_empty=1; repeat(7) @(posedge clk);
        if (fatal_o) $fatal(1,"transient empty caused fatal");
        insert_empty=0;

        // Random-like downstream stalls. Output must stay stable.
        repeat(80) begin
            @(negedge clk); m_axis_tready = (($time/10)%5 != 1);
            if (next_sample >= 16) begin producer_active_i=0; producer_done_i=1; end
            if (done_o) break;
        end
        m_axis_tready=1;
        wait(done_o);
        if (handshakes != 8 || samples_sent_o != 16 || fatal_o)
            $fatal(1,"legal packet completion mismatch hs=%0d sent=%0d fatal=%0b",handshakes,samples_sent_o,fatal_o);

        $display("M3_PACKETIZER_TRANSIENT_EMPTY_AND_STALL_PASS");
        $finish;
    end

    logic [36:0] stalled_value;
    always @(posedge clk) begin
        if (!rst && m_axis_tvalid && !m_axis_tready) begin
            stalled_value <= {m_axis_tdata,m_axis_tkeep,m_axis_tlast};
            @(posedge clk);
            if (m_axis_tvalid && !m_axis_tready && {m_axis_tdata,m_axis_tkeep,m_axis_tlast} !== stalled_value)
                $fatal(1,"packetizer output changed under stall");
        end
    end
endmodule
