`timescale 1ns/1ps

module m0_test_event_gen #(
    parameter integer EVENT_DELAY_CYCLES = 32
) (
    input  wire axi_clk,
    input  wire axi_reset,
    output reg  test_event_o
);
    reg [31:0] delay_count;
    reg fired;

    initial begin
        if (EVENT_DELAY_CYCLES < 1) $error("EVENT_DELAY_CYCLES must be >= 1");
    end

    always @(posedge axi_clk or posedge axi_reset) begin
        if (axi_reset) begin
            delay_count  <= 32'h0000_0000;
            fired        <= 1'b0;
            test_event_o <= 1'b0;
        end else begin
            test_event_o <= 1'b0;
            if (!fired) begin
                if (delay_count == EVENT_DELAY_CYCLES-1) begin
                    test_event_o <= 1'b1;
                    fired        <= 1'b1;
                end else begin
                    delay_count <= delay_count + 1'b1;
                end
            end
        end
    end
endmodule
