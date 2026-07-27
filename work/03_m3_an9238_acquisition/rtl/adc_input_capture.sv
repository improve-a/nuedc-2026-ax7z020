`timescale 1ns/1ps

module adc_input_capture #(
    parameter integer MAX_SAMPLES = 8192,
    parameter integer COUNT_W = $clog2(MAX_SAMPLES+1)
) (
    input  logic               adc_clk,
    input  logic               adc_rst,
    input  logic               start_i,
    input  logic               abort_i,
    input  logic [1:0]         source_mode_i,
    input  logic [COUNT_W-1:0] requested_samples_i,
    input  logic [COUNT_W-1:0] discard_count_i,
    input  logic [11:0]        fixed_code_i,
    input  logic [30:0]        prbs_seed_i,
    input  logic [11:0]        external_data_i,
    input  logic               external_otr_i,
    input  logic               fifo_full_i,
    input  logic               fifo_overflow_i,
    input  logic               fifo_wr_rst_busy_i,

    output logic               fifo_wr_en_o,
    output logic [15:0]        fifo_wr_data_o,
    output logic               producer_active_o,
    output logic               producer_done_o,
    output logic               fatal_o,
    output logic [7:0]         error_code_o,
    output logic [COUNT_W-1:0] samples_seen_o,
    output logic [COUNT_W-1:0] samples_enqueued_o,
    output logic [COUNT_W-1:0] samples_dropped_o,
    output logic [31:0]        otr_count_o,
    output logic [63:0]        first_error_sample_o,
    output logic [63:0]        sample_counter_o,
    output logic [63:0]        capture_start_counter_o,
    output logic [63:0]        capture_end_counter_o
);
    logic [COUNT_W-1:0] requested_q;
    logic [COUNT_W-1:0] discard_remaining_q;
    logic [11:0] source_sample;
    logic source_advance;
    logic source_start;
    logic source_otr;
    logic sample_event;
    (* IOB="TRUE" *) logic [11:0] external_data_q;
    (* IOB="TRUE" *) logic external_otr_q;

    assign source_start = start_i && !producer_active_o;
    assign sample_event = producer_active_o && (discard_remaining_q == 0);
    assign source_advance = sample_event;
    assign source_otr = (source_mode_i == m3_pkg::SOURCE_EXTERNAL) ? external_otr_q : 1'b0;

    adc_test_source u_test_source (
        .clk(adc_clk),.rst(adc_rst),.start_i(source_start),
        .advance_i(source_advance),.mode_i(source_mode_i),
        .external_data_i(external_data_q),.fixed_code_i(fixed_code_i),
        .prbs_seed_i(prbs_seed_i),.sample_o(source_sample)
    );

    always_ff @(posedge adc_clk) begin
        if (adc_rst) begin
            external_data_q <= 12'h800;
            external_otr_q <= 1'b0;
            requested_q <= '0;
            discard_remaining_q <= '0;
            fifo_wr_en_o <= 1'b0;
            fifo_wr_data_o <= '0;
            producer_active_o <= 1'b0;
            producer_done_o <= 1'b0;
            fatal_o <= 1'b0;
            error_code_o <= m3_pkg::ERR_NONE;
            samples_seen_o <= '0;
            samples_enqueued_o <= '0;
            samples_dropped_o <= '0;
            otr_count_o <= '0;
            first_error_sample_o <= {64{1'b1}};
            sample_counter_o <= '0;
            capture_start_counter_o <= '0;
            capture_end_counter_o <= '0;
        end else begin
            external_data_q <= external_data_i;
            external_otr_q <= external_otr_i;
            sample_counter_o <= sample_counter_o + 1'b1;
            fifo_wr_en_o <= 1'b0;

            if (abort_i) begin
                producer_active_o <= 1'b0;
                producer_done_o <= 1'b0;
                fatal_o <= 1'b0;
                error_code_o <= m3_pkg::ERR_NONE;
                discard_remaining_q <= '0;
            end else if (fifo_overflow_i) begin
                // XPM reports overflow one write clock after the rejected
                // registered write request. Latch the failure in this domain;
                // the existing fatal synchronizer carries it to AXI safely.
                producer_active_o <= 1'b0;
                producer_done_o <= 1'b0;
                fatal_o <= 1'b1;
                error_code_o <= m3_pkg::ERR_FIFO_OVERFLOW;
                samples_dropped_o <= samples_dropped_o + 1'b1;
                if (samples_enqueued_o != 0)
                    samples_enqueued_o <= samples_enqueued_o - 1'b1;
                if (samples_dropped_o == 0)
                    first_error_sample_o <= (samples_seen_o == 0) ? 0 : samples_seen_o - 1'b1;
                capture_end_counter_o <= sample_counter_o;
            end else if (start_i) begin
                if (producer_active_o) begin
                    producer_active_o <= 1'b0;
                    producer_done_o <= 1'b0;
                    fatal_o <= 1'b1;
                    error_code_o <= m3_pkg::ERR_START_WHILE_BUSY;
                    first_error_sample_o <= samples_seen_o;
                    capture_end_counter_o <= sample_counter_o;
                end else if ((requested_samples_i < 2) || requested_samples_i[0] ||
                             (requested_samples_i > MAX_SAMPLES)) begin
                    producer_done_o <= 1'b0;
                    fatal_o <= 1'b1;
                    error_code_o <= m3_pkg::ERR_BAD_SAMPLE_COUNT;
                    first_error_sample_o <= 0;
                end else begin
                    requested_q <= requested_samples_i;
                    discard_remaining_q <= discard_count_i;
                    producer_active_o <= 1'b1;
                    producer_done_o <= 1'b0;
                    fatal_o <= 1'b0;
                    error_code_o <= m3_pkg::ERR_NONE;
                    samples_seen_o <= '0;
                    samples_enqueued_o <= '0;
                    samples_dropped_o <= '0;
                    otr_count_o <= '0;
                    first_error_sample_o <= {64{1'b1}};
                    capture_start_counter_o <= sample_counter_o;
                end
            end else if (producer_active_o) begin
                if (discard_remaining_q != 0) begin
                    discard_remaining_q <= discard_remaining_q - 1'b1;
                end else begin
                    samples_seen_o <= samples_seen_o + 1'b1;
                    if(source_otr) otr_count_o <= otr_count_o + 1'b1;
                    fifo_wr_data_o <= {3'b000,source_otr,source_sample};

                    if (fifo_full_i || fifo_wr_rst_busy_i) begin
                        samples_dropped_o <= samples_dropped_o + 1'b1;
                        if (samples_dropped_o == 0)
                            first_error_sample_o <= samples_seen_o;
                        producer_active_o <= 1'b0;
                        producer_done_o <= 1'b0;
                        fatal_o <= 1'b1;
                        error_code_o <= fifo_full_i ? m3_pkg::ERR_FIFO_OVERFLOW :
                                                      m3_pkg::ERR_SAMPLE_DROPPED;
                        capture_end_counter_o <= sample_counter_o;
                    end else begin
                        fifo_wr_en_o <= 1'b1;
                        samples_enqueued_o <= samples_enqueued_o + 1'b1;
                        if ((samples_seen_o + 1'b1) == requested_q) begin
                            producer_active_o <= 1'b0;
                            producer_done_o <= 1'b1;
                            capture_end_counter_o <= sample_counter_o;
                        end
                    end
                end
            end
        end
    end
endmodule
