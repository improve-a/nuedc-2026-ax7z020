`timescale 1ns/1ps

module m5m7_config_bank #(
    parameter integer CONFIG_WIDTH = 160
) (
    input  wire clk,
    input  wire rst_n,
    input  wire [CONFIG_WIDTH-1:0] shadow_config_i,
    input  wire apply_i,
    input  wire idle_i,
    input  wire frame_boundary_i,
    output logic [CONFIG_WIDTH-1:0] active_config_o,
    output logic [31:0] config_version_o,
    output logic apply_accept_o,
    output logic apply_reject_o
);
    always_ff @(posedge clk) begin
        if (!rst_n) begin
            active_config_o <= '0;
            config_version_o <= '0;
            apply_accept_o <= 1'b0;
            apply_reject_o <= 1'b0;
        end else begin
            apply_accept_o <= 1'b0;
            apply_reject_o <= 1'b0;
            if (apply_i) begin
                if (idle_i || frame_boundary_i) begin
                    active_config_o <= shadow_config_i;
                    config_version_o <= config_version_o + 1'b1;
                    apply_accept_o <= 1'b1;
                end else begin
                    apply_reject_o <= 1'b1;
                end
            end
        end
    end
endmodule

