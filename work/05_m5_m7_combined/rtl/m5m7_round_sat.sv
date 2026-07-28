`timescale 1ns/1ps

module m5m7_round_sat #(
    parameter integer IN_WIDTH = 35,
    parameter integer OUT_WIDTH = 20,
    parameter integer RIGHT_SHIFT = 15
) (
    input  wire signed [IN_WIDTH-1:0] value_i,
    output logic signed [OUT_WIDTH-1:0] value_o,
    output logic overflow_o
);
    logic signed [IN_WIDTH:0] extended;
    logic signed [IN_WIDTH:0] magnitude;
    logic signed [IN_WIDTH:0] rounded;
    logic signed [IN_WIDTH:0] half_lsb;
    logic signed [IN_WIDTH:0] maximum;
    logic signed [IN_WIDTH:0] minimum;

    always_comb begin
        extended = {value_i[IN_WIDTH-1], value_i};
        half_lsb = '0;
        if (RIGHT_SHIFT > 0)
            half_lsb = $signed({{IN_WIDTH{1'b0}}, 1'b1}) <<< (RIGHT_SHIFT-1);
        if (RIGHT_SHIFT == 0) begin
            rounded = extended;
        end else if (extended >= 0) begin
            rounded = (extended + half_lsb) >>> RIGHT_SHIFT;
        end else begin
            magnitude = -extended;
            rounded = -((magnitude + half_lsb) >>> RIGHT_SHIFT);
        end
        maximum = ($signed({{IN_WIDTH{1'b0}}, 1'b1}) <<< (OUT_WIDTH-1)) - 1;
        minimum = -($signed({{IN_WIDTH{1'b0}}, 1'b1}) <<< (OUT_WIDTH-1));
        overflow_o = 1'b0;
        if (rounded > maximum) begin
            value_o = {1'b0, {(OUT_WIDTH-1){1'b1}}};
            overflow_o = 1'b1;
        end else if (rounded < minimum) begin
            value_o = {1'b1, {(OUT_WIDTH-1){1'b0}}};
            overflow_o = 1'b1;
        end else begin
            value_o = rounded[OUT_WIDTH-1:0];
        end
    end
endmodule

