`timescale 1ns/1ps

module tb_adc_input_capture;
    localparam int MAX_SAMPLES=8192;
    localparam int COUNT_W=$clog2(MAX_SAMPLES+1);
    logic adc_clk=0, adc_rst=1;
    always #10 adc_clk=~adc_clk;
    logic start_i, abort_i;
    logic [1:0] source_mode_i;
    logic [COUNT_W-1:0] requested_samples_i, discard_count_i;
    logic [11:0] fixed_code_i, external_data_i;
    logic [30:0] prbs_seed_i;
    logic external_otr_i, fifo_full_i, fifo_overflow_i, fifo_wr_rst_busy_i;
    logic fifo_wr_en_o;
    logic [15:0] fifo_wr_data_o;
    logic producer_active_o, producer_done_o, fatal_o;
    logic [7:0] error_code_o;
    logic [COUNT_W-1:0] samples_seen_o, samples_enqueued_o, samples_dropped_o;
    logic [31:0] otr_count_o;
    logic [63:0] first_error_sample_o, sample_counter_o;
    logic [63:0] capture_start_counter_o, capture_end_counter_o;
    integer expected, writes;

    adc_input_capture #(.MAX_SAMPLES(MAX_SAMPLES)) dut (.*);

    always @(posedge adc_clk) begin
        if (adc_rst) begin expected<=0; writes<=0; end
        else if (start_i) expected<=0;
        else if (fifo_wr_en_o) begin
            if (fifo_wr_data_o !== expected[15:0])
                $fatal(1,"counter capture mismatch index=%0d got=%04x",expected,fifo_wr_data_o);
            expected <= expected+1;
            writes <= writes+1;
        end
    end

    initial begin
        start_i=0; abort_i=0; source_mode_i=m3_pkg::SOURCE_COUNTER12;
        requested_samples_i=16; discard_count_i=3; fixed_code_i=12'h555;
        external_data_i=12'h800; external_otr_i=0; prbs_seed_i=31'h1;
        fifo_full_i=0; fifo_overflow_i=0; fifo_wr_rst_busy_i=0;
        repeat(4) @(posedge adc_clk); adc_rst=0;
        @(negedge adc_clk); start_i=1; @(negedge adc_clk); start_i=0;
        wait(producer_done_o);
        // fifo_wr_en_o is a registered XPM input. The final pulse is sampled by
        // the FIFO and the scoreboard on the next rising edge.
        @(posedge adc_clk); @(negedge adc_clk);
        if (writes!=16 || samples_seen_o!=16 || samples_enqueued_o!=16 ||
            samples_dropped_o!=0 || fatal_o)
            $fatal(1,"positive capture mismatch writes=%0d seen=%0d enq=%0d drop=%0d fatal=%0b",
                   writes,samples_seen_o,samples_enqueued_o,samples_dropped_o,fatal_o);
        if ((capture_end_counter_o-capture_start_counter_o) < 16)
            $fatal(1,"capture timestamp interval too short");

        // A registered write rejected by XPM is reported one cycle later.
        // It must be latched in the ADC domain, not sampled directly by AXI.
        @(negedge adc_clk); abort_i=1; @(negedge adc_clk); abort_i=0;
        requested_samples_i=8; discard_count_i=0;
        @(negedge adc_clk); start_i=1; @(negedge adc_clk); start_i=0;
        repeat(2) @(posedge adc_clk); fifo_overflow_i=1;
        @(posedge adc_clk); fifo_overflow_i=0;
        wait(fatal_o);
        if (error_code_o!=m3_pkg::ERR_FIFO_OVERFLOW || samples_dropped_o==0 || producer_done_o)
            $fatal(1,"XPM overflow was not latched as ADC-domain fatal");

        // A full FIFO during the capture window is a fatal drop.
        @(negedge adc_clk); abort_i=1; @(negedge adc_clk); abort_i=0;
        requested_samples_i=8; discard_count_i=0;
        @(negedge adc_clk); start_i=1; @(negedge adc_clk); start_i=0;
        repeat(2) @(posedge adc_clk); fifo_full_i=1;
        @(posedge adc_clk); fifo_full_i=0;
        wait(producer_done_o || fatal_o);
        if (!fatal_o || samples_dropped_o==0 || error_code_o==0)
            $fatal(1,"FIFO-full drop was not fatal");
        if (first_error_sample_o >= 8) $fatal(1,"bad first error index");

        $display("M3_ADC_INPUT_CAPTURE_PASS");
        $finish;
    end
endmodule
