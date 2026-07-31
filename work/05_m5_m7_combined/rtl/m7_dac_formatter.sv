`timescale 1ns/1ps

module m7_dac_formatter #(
    parameter integer INPUT_WIDTH = 24,
    parameter integer GAIN_WIDTH = 18,
    parameter integer DAC_WIDTH = 14,
    parameter logic [DAC_WIDTH-1:0] SAFE_CODE = 14'h2000
) (
    input  wire clk,
    input  wire rst_n,
    input  wire enable_i,
    input  wire safe_mode_i,
    input  wire sample_valid_i,
    input  wire signed [INPUT_WIDTH-1:0] sample_i,
    input  wire signed [GAIN_WIDTH-1:0] gain_q15_i,
    input  wire [3:0] right_shift_i,
    output logic [DAC_WIDTH-1:0] dac_code_o,
    output logic overflow_o,
    output logic underrun_o,
    output logic safe_active_o
);
    localparam integer PRODUCT_WIDTH = INPUT_WIDTH + GAIN_WIDTH;
    logic signed [PRODUCT_WIDTH-1:0] product;
    logic signed [PRODUCT_WIDTH:0] extended;
    logic signed [PRODUCT_WIDTH:0] magnitude;
    logic signed [PRODUCT_WIDTH:0] half_lsb;
    logic signed [PRODUCT_WIDTH:0] rounded;
    logic signed [PRODUCT_WIDTH:0] maximum;
    logic signed [PRODUCT_WIDTH:0] minimum;
    logic signed [DAC_WIDTH-1:0] signed_code;
    logic overflow_comb;
    integer total_shift;

    always_comb begin
        product = $signed(sample_i) * $signed(gain_q15_i);
        extended = {product[PRODUCT_WIDTH-1], product};
        total_shift = 15 + right_shift_i;
        half_lsb = $signed({{PRODUCT_WIDTH{1'b0}}, 1'b1}) <<< (total_shift-1);
        if (extended >= 0)
            rounded = (extended + half_lsb) >>> total_shift;
        else begin
            magnitude = -extended;
            rounded = -((magnitude + half_lsb) >>> total_shift);
        end
        maximum = ($signed({{PRODUCT_WIDTH{1'b0}}, 1'b1}) <<< (DAC_WIDTH-1)) - 1;
        minimum = -($signed({{PRODUCT_WIDTH{1'b0}}, 1'b1}) <<< (DAC_WIDTH-1));
        overflow_comb = 1'b0;
        if (rounded > maximum) begin
            signed_code = {1'b0, {(DAC_WIDTH-1){1'b1}}};
            overflow_comb = 1'b1;
        end else if (rounded < minimum) begin
            signed_code = {1'b1, {(DAC_WIDTH-1){1'b0}}};
            overflow_comb = 1'b1;
        end else begin
            signed_code = rounded[DAC_WIDTH-1:0];
        end
    end

    always_ff @(posedge clk) begin
        if (!rst_n) begin
            dac_code_o <= SAFE_CODE;
            overflow_o <= 1'b0;
            underrun_o <= 1'b0;
            safe_active_o <= 1'b1;
        end else if (!enable_i || safe_mode_i || !sample_valid_i) begin
            dac_code_o <= SAFE_CODE;
            overflow_o <= 1'b0;
            underrun_o <= enable_i && !safe_mode_i && !sample_valid_i;
            safe_active_o <= 1'b1;
        end else begin
            dac_code_o <= $unsigned(signed_code) + SAFE_CODE;
            overflow_o <= overflow_comb;
            underrun_o <= 1'b0;
            safe_active_o <= 1'b0;
        end
    end
endmodule

