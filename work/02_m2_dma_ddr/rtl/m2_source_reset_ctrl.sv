`timescale 1ns/1ps

module m2_source_reset_ctrl #(
    parameter integer HOLD_CYCLES = 4,
    parameter integer SYNC_STAGES = 2
) (
    input  logic clk,
    input  logic hard_reset_i,
    input  logic soft_reset_pulse_i,
    output logic source_reset_o,
    output logic source_reset_busy_o
);
    localparam integer HOLD_W = (HOLD_CYCLES <= 1) ? 1 : $clog2(HOLD_CYCLES);
    logic [HOLD_W-1:0] hold_count_q;
    logic soft_request_q;
    (* ASYNC_REG = "TRUE" *) logic [SYNC_STAGES-1:0] release_sync_q;
    wire combined_request = hard_reset_i | soft_request_q;

    initial begin
        if (HOLD_CYCLES < 2) $error("m2_source_reset_ctrl requires HOLD_CYCLES >= 2");
        if (SYNC_STAGES < 2) $error("m2_source_reset_ctrl requires SYNC_STAGES >= 2");
    end

    always_ff @(posedge clk or posedge hard_reset_i) begin
        if (hard_reset_i) begin
            hold_count_q <= '0;
            soft_request_q <= 1'b0;
        end else if (soft_reset_pulse_i) begin
            hold_count_q <= HOLD_CYCLES-1;
            soft_request_q <= 1'b1;
        end else if (soft_request_q) begin
            if (hold_count_q == 0) begin
                soft_request_q <= 1'b0;
            end else begin
                hold_count_q <= hold_count_q - 1'b1;
            end
        end
    end

    always_ff @(posedge clk or posedge combined_request) begin
        if (combined_request)
            release_sync_q <= '1;
        else
            release_sync_q <= {release_sync_q[SYNC_STAGES-2:0], 1'b0};
    end

    assign source_reset_o = release_sync_q[SYNC_STAGES-1];
    assign source_reset_busy_o = soft_request_q | source_reset_o;
endmodule
