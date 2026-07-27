`timescale 1ns/1ps

module m2_assertions (
    input logic clk,
    input logic rst,
    input logic [31:0] tdata,
    input logic [3:0] tkeep,
    input logic tvalid,
    input logic tready,
    input logic tlast,
    output logic [31:0] failure_count_o
);
    logic stalled_q;
    logic [31:0] data_q;
    logic [3:0] keep_q;
    logic last_q;
    always_ff @(posedge clk or posedge rst) begin
        if (rst) begin
            stalled_q<=0; data_q<=0; keep_q<=0; last_q<=0; failure_count_o<=0;
        end else begin
            if (tvalid && tkeep != 4'hF) begin
                failure_count_o <= failure_count_o + 1'b1;
                $error("M2 assertion TKEEP not all ones");
            end
            if (stalled_q && (!tvalid || tdata!==data_q || tkeep!==keep_q || tlast!==last_q)) begin
                failure_count_o <= failure_count_o + 1'b1;
                $error("M2 assertion stalled beat changed");
            end
            stalled_q <= tvalid && !tready;
            if (tvalid && !tready) begin data_q<=tdata; keep_q<=tkeep; last_q<=tlast; end
        end
    end
endmodule
