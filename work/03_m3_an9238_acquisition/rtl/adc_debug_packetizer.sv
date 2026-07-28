`timescale 1ns/1ps

module adc_debug_packetizer #(
    parameter integer MAX_SAMPLES = 8192,
    parameter integer COUNT_W = $clog2(MAX_SAMPLES+1)
) (
    input  logic               clk,
    input  logic               rst,
    input  logic               start_i,
    input  logic               abort_i,
    input  logic [COUNT_W-1:0] requested_samples_i,
    input  logic               producer_active_i,
    input  logic               producer_done_i,
    input  logic               fatal_in_i,

    input  logic               fifo_sample_valid_i,
    input  logic [15:0]        fifo_sample_data_i,
    output logic               fifo_sample_ready_o,

    output logic [31:0]        m_axis_tdata,
    output logic [3:0]         m_axis_tkeep,
    output logic               m_axis_tvalid,
    input  logic               m_axis_tready,
    output logic               m_axis_tlast,

    output logic               busy_o,
    output logic               done_o,
    output logic               fatal_o,
    output logic [7:0]         error_code_o,
    output logic [COUNT_W-1:0] samples_sent_o
);
    logic [COUNT_W-1:0] requested_q;
    logic [COUNT_W-1:0] samples_accepted_q;
    logic [15:0] first_sample_q;
    logic half_full_q;
    logic fifo_take;
    logic axis_take;
    logic producer_armed_q;

    assign fifo_sample_ready_o = busy_o && !fatal_o && !m_axis_tvalid &&
                                 (samples_accepted_q < requested_q);
    assign fifo_take = fifo_sample_ready_o && fifo_sample_valid_i;
    assign axis_take = m_axis_tvalid && m_axis_tready;
    assign m_axis_tkeep = 4'hf;

    task automatic latch_fatal(input logic [7:0] code);
        begin
            fatal_o <= 1'b1;
            error_code_o <= code;
            m_axis_tvalid <= 1'b0;
            busy_o <= 1'b0;
            half_full_q <= 1'b0;
        end
    endtask

    always_ff @(posedge clk) begin
        if (rst) begin
            requested_q <= '0;
            samples_accepted_q <= '0;
            first_sample_q <= '0;
            half_full_q <= 1'b0;
            m_axis_tdata <= '0;
            m_axis_tvalid <= 1'b0;
            m_axis_tlast <= 1'b0;
            busy_o <= 1'b0;
            done_o <= 1'b0;
            fatal_o <= 1'b0;
            error_code_o <= 8'h00;
            samples_sent_o <= '0;
            producer_armed_q <= 1'b0;
        end else begin
            done_o <= 1'b0;

            if (abort_i) begin
                requested_q <= '0;
                samples_accepted_q <= '0;
                half_full_q <= 1'b0;
                m_axis_tvalid <= 1'b0;
                m_axis_tlast <= 1'b0;
                busy_o <= 1'b0;
                fatal_o <= 1'b0;
                error_code_o <= 8'h00;
                samples_sent_o <= '0;
                producer_armed_q <= 1'b0;
            end else if (start_i) begin
                if (busy_o || m_axis_tvalid) begin
                    latch_fatal(m3_pkg::ERR_START_WHILE_BUSY);
                end else if ((requested_samples_i < 2) || requested_samples_i[0] ||
                             (requested_samples_i > MAX_SAMPLES)) begin
                    latch_fatal(m3_pkg::ERR_BAD_SAMPLE_COUNT);
                end else begin
                    requested_q <= requested_samples_i;
                    samples_accepted_q <= '0;
                    samples_sent_o <= '0;
                    half_full_q <= 1'b0;
                    m_axis_tvalid <= 1'b0;
                    m_axis_tlast <= 1'b0;
                    busy_o <= 1'b1;
                    fatal_o <= 1'b0;
                    error_code_o <= 8'h00;
                    producer_armed_q <= 1'b0;
                end
            end else if (fatal_in_i && busy_o) begin
                latch_fatal(m3_pkg::ERR_EXTERNAL_FATAL);
            end else begin
                if (busy_o && !producer_done_i)
                    producer_armed_q <= 1'b1;
                if (axis_take) begin
                    m_axis_tvalid <= 1'b0;
                    samples_sent_o <= samples_sent_o + 2;
                    if (m_axis_tlast) begin
                        m_axis_tlast <= 1'b0;
                        busy_o <= 1'b0;
                        done_o <= 1'b1;
                    end
                end

                if (fifo_take) begin
                    if (!half_full_q) begin
                        first_sample_q <= fifo_sample_data_i;
                        half_full_q <= 1'b1;
                        samples_accepted_q <= samples_accepted_q + 1'b1;
                    end else begin
                        m_axis_tdata <= {fifo_sample_data_i,first_sample_q};
                        m_axis_tlast <= ((samples_accepted_q + 1'b1) == requested_q);
                        m_axis_tvalid <= 1'b1;
                        half_full_q <= 1'b0;
                        samples_accepted_q <= samples_accepted_q + 1'b1;
                    end
                end

                if (busy_o && producer_armed_q && producer_done_i && !fifo_sample_valid_i &&
                    !m_axis_tvalid && (samples_accepted_q < requested_q)) begin
                    if (half_full_q)
                        latch_fatal(m3_pkg::ERR_INCOMPLETE_WORD);
                    else
                        latch_fatal(m3_pkg::ERR_PRODUCER_SHORT);
                end
            end
        end
    end
    wire unused_producer_active = producer_active_i;
endmodule
