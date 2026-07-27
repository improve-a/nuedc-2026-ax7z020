`timescale 1ns/1ps

module an9767_dac1_interface (
    input  logic        dac_clk_i,
    input  logic        dac_rst_i,
    input  logic [13:0] source_code_i,
    input  logic        dynamic_active_i,
    output logic [13:0] dac1_data_o,
    output logic        dac1_clk_o,
    output logic        dac1_wrt_o,
    output logic [13:0] dac2_data_o,
    output logic        dac2_clk_o,
    output logic        dac2_wrt_o,
    output logic        init_done_o,
    output logic        safe_mid_active_o,
    output logic [13:0] active_code_o
);
    (* IOB="TRUE" *) logic [13:0] dac1_data_q=14'h2000;
    (* IOB="TRUE" *) logic [13:0] dac2_data_q=14'h2000;
    logic [2:0] init_count_q;

    always_ff @(negedge dac_clk_i) begin
        if(dac_rst_i) begin
            dac1_data_q<=m3_pkg::DAC_MID;dac2_data_q<=m3_pkg::DAC_MID;
        end else begin
            dac1_data_q<=(init_done_o&&dynamic_active_i)?source_code_i:m3_pkg::DAC_MID;
            dac2_data_q<=m3_pkg::DAC_MID;
        end
    end

    always_ff @(posedge dac_clk_i) begin
        if(dac_rst_i) begin init_count_q<=0;init_done_o<=0;end
        else if(!init_done_o) begin
            if(init_count_q==4)begin init_done_o<=1;init_count_q<=init_count_q;end
            else init_count_q<=init_count_q+1'b1;
        end
    end

    ODDR #(.DDR_CLK_EDGE("SAME_EDGE"),.INIT(1'b0),.SRTYPE("ASYNC")) u_dac1_clk_oddr(
        .Q(dac1_clk_o),.C(dac_clk_i),.CE(1'b1),.D1(1'b1),.D2(1'b0),.R(dac_rst_i),.S(1'b0));
    ODDR #(.DDR_CLK_EDGE("SAME_EDGE"),.INIT(1'b0),.SRTYPE("ASYNC")) u_dac1_wrt_oddr(
        .Q(dac1_wrt_o),.C(dac_clk_i),.CE(1'b1),.D1(1'b1),.D2(1'b0),.R(dac_rst_i),.S(1'b0));
    ODDR #(.DDR_CLK_EDGE("SAME_EDGE"),.INIT(1'b0),.SRTYPE("ASYNC")) u_dac2_clk_oddr(
        .Q(dac2_clk_o),.C(dac_clk_i),.CE(1'b1),.D1(1'b1),.D2(1'b0),.R(dac_rst_i),.S(1'b0));
    ODDR #(.DDR_CLK_EDGE("SAME_EDGE"),.INIT(1'b0),.SRTYPE("ASYNC")) u_dac2_wrt_oddr(
        .Q(dac2_wrt_o),.C(dac_clk_i),.CE(1'b1),.D1(1'b1),.D2(1'b0),.R(dac_rst_i),.S(1'b0));

    assign dac1_data_o=dac1_data_q;
    assign dac2_data_o=dac2_data_q;
    assign active_code_o=dac1_data_q;
    assign safe_mid_active_o=init_done_o&&!dynamic_active_i&&(dac1_data_q==m3_pkg::DAC_MID)&&
        (dac2_data_q==m3_pkg::DAC_MID);
endmodule
