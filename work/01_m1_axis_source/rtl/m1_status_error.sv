`timescale 1ns/1ps

module m1_status_error #(
    parameter integer ERROR_COUNT_W = m1_axis_source_pkg::M1_DEFAULT_ERROR_COUNT_W
) (
    input logic clk,
    input logic rst,
    input logic error_clear_i,
    input logic [m1_axis_source_pkg::M1_ERROR_BITS-1:0] error_events_i,
    output logic [m1_axis_source_pkg::M1_ERROR_BITS-1:0] sticky_error_o,
    output logic [ERROR_COUNT_W-1:0] error_count_o,
    output logic [7:0] last_error_code_o
);
    import m1_axis_source_pkg::*;

    function automatic logic [7:0] highest_error_code(input logic [M1_ERROR_BITS-1:0] events);
        begin
            if (events[ERR_INTERNAL_STATE_BIT]) highest_error_code = ERR_INTERNAL_STATE;
            else if (events[ERR_INTERNAL_COUNT_BIT]) highest_error_code = ERR_INTERNAL_COUNT;
            else if (events[ERR_COMMIT_CONFLICT_BIT]) highest_error_code = ERR_COMMIT_CONFLICT;
            else if (events[ERR_CFG_MODE_BIT]) highest_error_code = ERR_CFG_MODE;
            else if (events[ERR_CFG_PACKET_RANGE_BIT]) highest_error_code = ERR_CFG_PACKET_RANGE;
            else if (events[ERR_CFG_PACKET_ZERO_BIT]) highest_error_code = ERR_CFG_PACKET_ZERO;
            else if (events[ERR_CFG_PRBS_ZERO_BIT]) highest_error_code = ERR_CFG_PRBS_ZERO;
            else if (events[ERR_START_BUSY_BIT]) highest_error_code = ERR_START_BUSY;
            else if (events[ERR_START_NO_ACTIVE_BIT]) highest_error_code = ERR_START_NO_ACTIVE;
            else if (events[ERR_STOP_ILLEGAL_BIT]) highest_error_code = ERR_STOP_ILLEGAL;
            else highest_error_code = ERR_NONE;
        end
    endfunction

    initial if (ERROR_COUNT_W < 1) $error("m1_status_error requires ERROR_COUNT_W >= 1");

    always_ff @(posedge clk or posedge rst) begin
        if (rst) begin
            sticky_error_o <= {M1_ERROR_BITS{1'b0}};
            error_count_o <= {ERROR_COUNT_W{1'b0}};
            last_error_code_o <= ERR_NONE;
        end else if (|error_events_i) begin
            sticky_error_o <= error_clear_i ? error_events_i : (sticky_error_o | error_events_i);
            if (error_clear_i)
                error_count_o <= {{(ERROR_COUNT_W-1){1'b0}},1'b1};
            else if (!(&error_count_o))
                error_count_o <= error_count_o + 1'b1;
            last_error_code_o <= highest_error_code(error_events_i);
        end else if (error_clear_i) begin
            sticky_error_o <= {M1_ERROR_BITS{1'b0}};
            error_count_o <= {ERROR_COUNT_W{1'b0}};
            last_error_code_o <= ERR_NONE;
        end
    end
endmodule
