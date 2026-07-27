`timescale 1ns/1ps

module m2_axis_sink_model (
    input logic clk,
    input logic rst,
    input logic [2:0] mode_i,
    input logic enable_i,
    input logic [31:0] seed_i,
    output logic ready_o
);
    logic [31:0] lfsr_q;
    logic [7:0] cycle_q;
    always_ff @(posedge clk or posedge rst) begin
        if (rst) begin lfsr_q<=seed_i; cycle_q<=0; ready_o<=0; end
        else begin
            cycle_q <= cycle_q + 1'b1;
            lfsr_q <= {lfsr_q[30:0],lfsr_q[31]^lfsr_q[21]^lfsr_q[1]^lfsr_q[0]};
            if (!enable_i) ready_o <= 1'b0;
            else case(mode_i)
                3'd0: ready_o <= 1'b1;
                3'd1: ready_o <= (cycle_q % 5) < 3;
                3'd2: ready_o <= lfsr_q[0] | lfsr_q[3];
                3'd3: ready_o <= (cycle_q[7:0] >= 8'd64);
                default: ready_o <= 1'b0;
            endcase
        end
    end
endmodule
