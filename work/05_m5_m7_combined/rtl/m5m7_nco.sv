`timescale 1ns/1ps

module m5m7_nco #(
    parameter integer PHASE_WIDTH = 32,
    parameter integer SIN_COS_WIDTH = 16,
    parameter integer LUT_ADDR_WIDTH = 8,
    parameter ROM_FILE = "work/05_m5_m7_combined/vectors/nco_sin_q15_256.hex"
) (
    input  wire clk,
    input  wire rst_n,
    input  wire clear_i,
    input  wire phase_load_i,
    input  wire [PHASE_WIDTH-1:0] phase_offset_i,
    input  wire [PHASE_WIDTH-1:0] phase_inc_i,
    input  wire sample_valid_i,
    output wire sample_ready_o,
    output logic nco_valid_o,
    input  wire nco_ready_i,
    output logic signed [SIN_COS_WIDTH-1:0] cos_o,
    output logic signed [SIN_COS_WIDTH-1:0] sin_o,
    output logic [PHASE_WIDTH-1:0] phase_o
);
    localparam integer LUT_DEPTH = 1 << LUT_ADDR_WIDTH;
    localparam integer QUARTER = 1 << (LUT_ADDR_WIDTH-2);
    (* rom_style = "block" *) logic signed [SIN_COS_WIDTH-1:0] sin_rom [0:LUT_DEPTH-1];
    logic [PHASE_WIDTH-1:0] phase_q;
    wire [LUT_ADDR_WIDTH-1:0] sin_address = phase_q[PHASE_WIDTH-1 -: LUT_ADDR_WIDTH];
    wire [LUT_ADDR_WIDTH-1:0] cos_address = sin_address + QUARTER;
    wire accept = sample_valid_i && sample_ready_o;

    initial $readmemh(ROM_FILE, sin_rom);

    assign sample_ready_o = !nco_valid_o || nco_ready_i;

    always_ff @(posedge clk) begin
        if (!rst_n) begin
            phase_q <= '0;
            phase_o <= '0;
            cos_o <= '0;
            sin_o <= '0;
            nco_valid_o <= 1'b0;
        end else if (clear_i) begin
            phase_q <= phase_offset_i;
            phase_o <= '0;
            cos_o <= '0;
            sin_o <= '0;
            nco_valid_o <= 1'b0;
        end else begin
            if (phase_load_i)
                phase_q <= phase_offset_i;
            if (sample_ready_o) begin
                nco_valid_o <= sample_valid_i;
                if (accept) begin
                    phase_o <= phase_q;
                    sin_o <= sin_rom[sin_address];
                    cos_o <= sin_rom[cos_address];
                    phase_q <= phase_q + phase_inc_i;
                end
            end
        end
    end
endmodule

