`timescale 1ns/1ps

// Simulation-only AD9238 abstraction: rising-edge conversion, seven-cycle
// latency, and configurable clock-to-data delay/skew in the documented 2..6 ns
// range. Codes are offset binary.
module ad9238_behavioral_model #(
    parameter integer MODE = 0,       // 0 counter, 1 fixed, 2 sine, 3 random
    parameter integer FIXED_CODE = 12'h800,
    parameter integer TPD_PS = 4000,
    parameter integer DATA_SKEW_PS = 0,
    parameter integer STARTUP_CYCLES = 0
) (
    input  logic clk_i,
    input  logic rst_i,
    output logic [11:0] data_o,
    output logic otr_o
);
    logic [11:0] pipe [0:6];
    integer cycle_count;
    integer i;
    real angle;
    integer code;
    logic [31:0] random_state;

    function automatic [11:0] next_code(input integer n);
        real value;
        begin
            case (MODE)
                1: next_code = FIXED_CODE[11:0];
                2: begin
                    value = 2048.0 + 1500.0*$sin(6.283185307179586*(n%64)/64.0);
                    next_code = $rtoi(value);
                end
                3: next_code = random_state[11:0];
                default: next_code = n[11:0];
            endcase
        end
    endfunction

    always @(posedge clk_i or posedge rst_i) begin
        if (rst_i) begin
            cycle_count <= 0;
            random_state <= 32'h1ace_b00c;
            for (i=0;i<7;i=i+1) pipe[i] <= 12'h800;
            data_o <= 12'h800;
            otr_o <= 1'b0;
        end else begin
            cycle_count <= cycle_count + 1;
            random_state <= {random_state[30:0],random_state[31]^random_state[21]^random_state[1]^random_state[0]};
            pipe[0] <= (cycle_count < STARTUP_CYCLES) ? 12'h800 : next_code(cycle_count-STARTUP_CYCLES);
            for (i=1;i<7;i=i+1) pipe[i] <= pipe[i-1];
            data_o <= #(TPD_PS+DATA_SKEW_PS) pipe[6];
            otr_o <= #(TPD_PS+DATA_SKEW_PS) 1'b0;
        end
    end
endmodule
