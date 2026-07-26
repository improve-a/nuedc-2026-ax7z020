`timescale 1ns/1ps

module reset_sync #(
    parameter integer STAGES = 2
) (
    input  logic clk,
    input  logic async_reset_request,
    output logic reset_o
);
    (* ASYNC_REG = "TRUE" *) logic [STAGES-1:0] sync_ff;

    initial begin
        if (STAGES < 2) $error("reset_sync requires STAGES >= 2");
    end

    always_ff @(posedge clk or posedge async_reset_request) begin
        if (async_reset_request)
            sync_ff <= '1;
        else
            sync_ff <= {sync_ff[STAGES-2:0], 1'b0};
    end

    assign reset_o = sync_ff[STAGES-1];
endmodule
