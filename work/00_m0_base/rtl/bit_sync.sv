`timescale 1ns/1ps

module bit_sync #(
    parameter integer STAGES = 2
) (
    input  logic clk,
    input  logic reset_i,
    input  logic bit_i,
    output logic bit_o
);
    (* ASYNC_REG = "TRUE" *) logic [STAGES-1:0] sync_ff;

    initial begin
        if (STAGES < 2) $error("bit_sync requires STAGES >= 2");
    end

    always_ff @(posedge clk or posedge reset_i) begin
        if (reset_i)
            sync_ff <= '0;
        else
            sync_ff <= {sync_ff[STAGES-2:0], bit_i};
    end

    assign bit_o = sync_ff[STAGES-1];
endmodule
