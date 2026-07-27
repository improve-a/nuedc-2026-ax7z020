`timescale 1ns/1ps

module adc_async_fifo #(
    parameter integer DATA_WIDTH = 16,
    parameter integer DEPTH = 8192,
    parameter integer COUNT_W = $clog2(DEPTH+1)
) (
    input  logic                   rst_i,
    input  logic                   wr_clk,
    input  logic                   wr_en_i,
    input  logic [DATA_WIDTH-1:0]  wr_data_i,
    output logic                   full_o,
    output logic                   almost_full_o,
    output logic                   overflow_o,
    output logic                   wr_rst_busy_o,
    output logic [COUNT_W-1:0]     wr_data_count_o,

    input  logic                   rd_clk,
    input  logic                   rd_en_i,
    output logic [DATA_WIDTH-1:0]  rd_data_o,
    output logic                   empty_o,
    output logic                   rd_data_valid_o,
    output logic                   underflow_o,
    output logic                   rd_rst_busy_o,
    output logic [COUNT_W-1:0]     rd_data_count_o
);
    logic prog_full, prog_empty, almost_empty, wr_ack;
    logic sbiterr, dbiterr;

    xpm_fifo_async #(
        .FIFO_MEMORY_TYPE("block"),
        .ECC_MODE("no_ecc"),
        .RELATED_CLOCKS(0),
        // Vivado 2019.1's optional checker reports a false SLEEP_CHECK when
        // sleep is tied low. Protocol properties are checked by the M3 TB.
        .SIM_ASSERT_CHK(0),
        .FIFO_WRITE_DEPTH(DEPTH),
        .WRITE_DATA_WIDTH(DATA_WIDTH),
        .WR_DATA_COUNT_WIDTH(COUNT_W),
        .PROG_FULL_THRESH(DEPTH-12),
        .FULL_RESET_VALUE(0),
        // Enable overflow/prog-full/write-count/almost-full and
        // underflow/prog-empty/read-count/data-valid (bit 12).
        .USE_ADV_FEATURES("170F"),
        .READ_MODE("fwft"),
        .FIFO_READ_LATENCY(0),
        .READ_DATA_WIDTH(DATA_WIDTH),
        .RD_DATA_COUNT_WIDTH(COUNT_W),
        .PROG_EMPTY_THRESH(10),
        .DOUT_RESET_VALUE("0"),
        .CDC_SYNC_STAGES(2),
        .WAKEUP_TIME(0)
    ) u_fifo (
        .sleep(1'b0),.rst(rst_i),
        .wr_clk(wr_clk),.wr_en(wr_en_i),.din(wr_data_i),
        .full(full_o),.prog_full(prog_full),.wr_data_count(wr_data_count_o),
        .overflow(overflow_o),.wr_rst_busy(wr_rst_busy_o),
        .almost_full(almost_full_o),.wr_ack(wr_ack),
        .rd_clk(rd_clk),.rd_en(rd_en_i),.dout(rd_data_o),.empty(empty_o),
        .prog_empty(prog_empty),.rd_data_count(rd_data_count_o),
        .underflow(underflow_o),.rd_rst_busy(rd_rst_busy_o),
        .almost_empty(almost_empty),.data_valid(rd_data_valid_o),
        .injectsbiterr(1'b0),.injectdbiterr(1'b0),.sbiterr(sbiterr),.dbiterr(dbiterr)
    );
endmodule
