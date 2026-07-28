`timescale 1ns/1ps

package m3_pkg;
    localparam int M3_VERSION = 32'h0003_0002;
    localparam int M3_MAX_SAMPLES = 8192;
    localparam int M3_SAMPLE_COUNT_W = $clog2(M3_MAX_SAMPLES+1);

    localparam logic [1:0] SOURCE_EXTERNAL = 2'd0;
    localparam logic [1:0] SOURCE_COUNTER12 = 2'd1;
    localparam logic [1:0] SOURCE_FIXED12   = 2'd2;
    localparam logic [1:0] SOURCE_PRBS31    = 2'd3;

    localparam logic FORMAT_RAW    = 1'b0;
    localparam logic FORMAT_SIGNED = 1'b1;

    localparam logic DMA_SOURCE_M1  = 1'b0;
    localparam logic DMA_SOURCE_ADC = 1'b1;

    localparam logic [2:0] DAC_MODE_FIXED_MID = 3'd0;
    localparam logic [2:0] DAC_MODE_TWO_LEVEL = 3'd1;
    localparam logic [2:0] DAC_MODE_RAMP      = 3'd2;
    localparam logic [2:0] DAC_MODE_SINE_LUT  = 3'd3;
    localparam logic [13:0] DAC_SAFE_MIN = 14'h1f00;
    localparam logic [13:0] DAC_MID      = 14'h2000;
    localparam logic [13:0] DAC_SAFE_MAX = 14'h2100;

    localparam logic [7:0] ERR_NONE              = 8'h00;
    localparam logic [7:0] ERR_BAD_SAMPLE_COUNT  = 8'h01;
    localparam logic [7:0] ERR_START_WHILE_BUSY  = 8'h02;
    localparam logic [7:0] ERR_FIFO_OVERFLOW     = 8'h03;
    localparam logic [7:0] ERR_SAMPLE_DROPPED    = 8'h04;
    localparam logic [7:0] ERR_PRODUCER_SHORT    = 8'h05;
    localparam logic [7:0] ERR_COUNT_OVERRUN     = 8'h06;
    localparam logic [7:0] ERR_INCOMPLETE_WORD   = 8'h07;
    localparam logic [7:0] ERR_COMMIT_ACTIVE     = 8'h08;
    localparam logic [7:0] ERR_CDC_TIMEOUT       = 8'h09;
    localparam logic [7:0] ERR_EXTERNAL_FATAL    = 8'h0a;
    localparam logic [7:0] ERR_DAC_BAD_CONFIG     = 8'h20;
    localparam logic [7:0] ERR_DAC_COMMIT_ACTIVE  = 8'h21;
    localparam logic [7:0] ERR_DAC_START_ACTIVE   = 8'h22;
    localparam logic [7:0] ERR_DAC_START_NOT_READY= 8'h23;
    localparam logic [7:0] ERR_DAC_CDC_BUSY        = 8'h24;
endpackage
