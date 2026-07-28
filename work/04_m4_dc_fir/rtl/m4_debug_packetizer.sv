`timescale 1ns/1ps

module m4_debug_packetizer #(
    parameter integer MAX_SAMPLES = 8192,
    parameter integer COUNT_W = $clog2(MAX_SAMPLES+1)
) (
    input  wire clk,
    input  wire rst,
    input  wire start_i,
    input  wire abort_i,
    input  wire [COUNT_W-1:0] requested_samples_i,
    input  wire producer_active_i,
    input  wire producer_done_i,
    input  wire fatal_in_i,
    input  wire drain_empty_i,
    input  wire sample_valid_i,
    input  wire signed [17:0] sample_data_i,
    output wire sample_ready_o,
    output reg [31:0] m_axis_tdata,
    output wire [3:0] m_axis_tkeep,
    output reg m_axis_tvalid,
    input  wire m_axis_tready,
    output reg m_axis_tlast,
    output reg busy_o,
    output reg done_o,
    output reg fatal_o,
    output reg [7:0] error_code_o,
    output reg [COUNT_W-1:0] samples_sent_o
);
    localparam [7:0] ERR_NONE = 8'h00;
    localparam [7:0] ERR_START_BUSY = 8'h02;
    localparam [7:0] ERR_BAD_COUNT = 8'h03;
    localparam [7:0] ERR_EXTERNAL_FATAL = 8'h08;
    localparam [7:0] ERR_PRODUCER_SHORT = 8'h0A;
    reg [COUNT_W-1:0] requested_q;
    reg [COUNT_W-1:0] accepted_q;
    reg producer_armed_q;
    wire axis_fire = m_axis_tvalid && m_axis_tready;
    // One-entry AXIS output register with same-cycle consume/refill.  Omitting
    // the m_axis_tready case here would insert a bubble after every word and
    // violate the 1-sample/clock realtime contract even when DMA is ready.
    assign sample_ready_o = busy_o && !fatal_o && (!m_axis_tvalid || m_axis_tready) && (accepted_q < requested_q);
    assign m_axis_tkeep = 4'hF;

    task automatic fail(input [7:0] code);
        begin
            fatal_o <= 1'b1;
            error_code_o <= code;
            busy_o <= 1'b0;
            m_axis_tvalid <= 1'b0;
            m_axis_tlast <= 1'b0;
        end
    endtask

    always @(posedge clk) begin
        if (rst) begin
            requested_q <= {COUNT_W{1'b0}};
            accepted_q <= {COUNT_W{1'b0}};
            producer_armed_q <= 1'b0;
            m_axis_tdata <= 32'd0;
            m_axis_tvalid <= 1'b0;
            m_axis_tlast <= 1'b0;
            busy_o <= 1'b0;
            done_o <= 1'b0;
            fatal_o <= 1'b0;
            error_code_o <= ERR_NONE;
            samples_sent_o <= {COUNT_W{1'b0}};
        end else begin
            done_o <= 1'b0;
            if (abort_i) begin
                requested_q <= {COUNT_W{1'b0}};
                accepted_q <= {COUNT_W{1'b0}};
                producer_armed_q <= 1'b0;
                m_axis_tvalid <= 1'b0;
                m_axis_tlast <= 1'b0;
                busy_o <= 1'b0;
                fatal_o <= 1'b0;
                error_code_o <= ERR_NONE;
                samples_sent_o <= {COUNT_W{1'b0}};
            end else if (start_i) begin
                if (busy_o || m_axis_tvalid)
                    fail(ERR_START_BUSY);
                else if ((requested_samples_i < 2) || requested_samples_i[0] || (requested_samples_i > MAX_SAMPLES))
                    fail(ERR_BAD_COUNT);
                else begin
                    requested_q <= requested_samples_i;
                    accepted_q <= {COUNT_W{1'b0}};
                    producer_armed_q <= 1'b0;
                    m_axis_tvalid <= 1'b0;
                    m_axis_tlast <= 1'b0;
                    busy_o <= 1'b1;
                    fatal_o <= 1'b0;
                    error_code_o <= ERR_NONE;
                    samples_sent_o <= {COUNT_W{1'b0}};
                end
            end else if (fatal_in_i && busy_o) begin
                fail(ERR_EXTERNAL_FATAL);
            end else begin
                if (busy_o && !producer_done_i)
                    producer_armed_q <= 1'b1;
                if (axis_fire) begin
                    m_axis_tvalid <= 1'b0;
                    samples_sent_o <= samples_sent_o + {{(COUNT_W-1){1'b0}},1'b1};
                    if (m_axis_tlast) begin
                        m_axis_tlast <= 1'b0;
                        busy_o <= 1'b0;
                        done_o <= 1'b1;
                    end
                end
                if (sample_valid_i && sample_ready_o) begin
                    m_axis_tdata <= {{14{sample_data_i[17]}}, sample_data_i};
                    m_axis_tlast <= ((accepted_q + {{(COUNT_W-1){1'b0}},1'b1}) == requested_q);
                    m_axis_tvalid <= 1'b1;
                    accepted_q <= accepted_q + {{(COUNT_W-1){1'b0}},1'b1};
                end
                if (busy_o && producer_armed_q && producer_done_i && drain_empty_i && !sample_valid_i &&
                    !m_axis_tvalid && (accepted_q < requested_q))
                    fail(ERR_PRODUCER_SHORT);
            end
        end
    end
    wire unused_producer_active = producer_active_i;
endmodule
