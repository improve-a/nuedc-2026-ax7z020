`timescale 1ns/1ps

package m1_axis_source_pkg;
    localparam integer M1_DEFAULT_DATA_W           = 32;
    localparam integer M1_DEFAULT_MAX_PACKET_WORDS = 4096;
    localparam integer M1_DEFAULT_PRBS_W           = 31;
    localparam integer M1_DEFAULT_PACKET_SEQ_W     = 32;
    localparam integer M1_DEFAULT_ERROR_COUNT_W    = 32;
    localparam integer M1_DEFAULT_CONFIG_VERSION_W = 32;

    typedef enum logic [2:0] {
        M1_MODE_COUNTER = 3'd0,
        M1_MODE_FIXED   = 3'd1,
        M1_MODE_IMPULSE = 3'd2,
        M1_MODE_PRBS31  = 3'd3
    } m1_pattern_mode_t;

    localparam integer M1_ERROR_BITS = 10;
    localparam integer ERR_INTERNAL_STATE_BIT   = 0;
    localparam integer ERR_INTERNAL_COUNT_BIT   = 1;
    localparam integer ERR_COMMIT_CONFLICT_BIT  = 2;
    localparam integer ERR_CFG_MODE_BIT         = 3;
    localparam integer ERR_CFG_PACKET_RANGE_BIT = 4;
    localparam integer ERR_CFG_PACKET_ZERO_BIT  = 5;
    localparam integer ERR_CFG_PRBS_ZERO_BIT    = 6;
    localparam integer ERR_START_BUSY_BIT       = 7;
    localparam integer ERR_START_NO_ACTIVE_BIT  = 8;
    localparam integer ERR_STOP_ILLEGAL_BIT     = 9;

    typedef enum logic [7:0] {
        ERR_NONE             = 8'h00,
        ERR_INTERNAL_STATE   = 8'h01,
        ERR_INTERNAL_COUNT   = 8'h02,
        ERR_COMMIT_CONFLICT  = 8'h03,
        ERR_CFG_MODE         = 8'h04,
        ERR_CFG_PACKET_RANGE = 8'h05,
        ERR_CFG_PACKET_ZERO  = 8'h06,
        ERR_CFG_PRBS_ZERO    = 8'h07,
        ERR_START_BUSY       = 8'h08,
        ERR_START_NO_ACTIVE  = 8'h09,
        ERR_STOP_ILLEGAL     = 8'h0A
    } m1_error_code_t;

    function automatic logic [30:0] prbs31_next(input logic [30:0] state);
        prbs31_next = {state[29:0], state[30] ^ state[27]};
    endfunction
endpackage
