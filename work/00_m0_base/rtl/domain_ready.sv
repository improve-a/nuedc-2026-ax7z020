`timescale 1ns/1ps

module domain_ready #(
    parameter integer RUN_CYCLES = 2
) (
    input  logic clk,
    input  logic reset_i,
    output logic ready_o
);
    localparam integer COUNT_WIDTH = (RUN_CYCLES <= 1) ? 1 : $clog2(RUN_CYCLES);
    logic [COUNT_WIDTH-1:0] run_count;

    initial begin
        if (RUN_CYCLES < 2) $error("domain_ready requires RUN_CYCLES >= 2");
    end

    always_ff @(posedge clk or posedge reset_i) begin
        if (reset_i) begin
            run_count <= '0;
            ready_o   <= 1'b0;
        end else if (!ready_o) begin
            if (run_count == RUN_CYCLES-1) begin
                ready_o <= 1'b1;
            end else begin
                run_count <= run_count + 1'b1;
            end
        end
    end
endmodule
