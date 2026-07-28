`timescale 1ns/1ps

module tb_adc_async_fifo #(
    parameter integer ADC_MHZ = 50
);
    localparam int DEPTH=8192;
    localparam int COUNT_W=$clog2(DEPTH+1);
    logic wr_clk=0, rd_clk=0, rst_i=1;
    real wr_half_ns;
    initial begin
        wr_half_ns = 500.0/ADC_MHZ;
        forever #(wr_half_ns) wr_clk=~wr_clk;
    end
    always #10 rd_clk=~rd_clk;

    logic wr_en_i;
    logic [15:0] wr_data_i;
    logic full_o, almost_full_o, overflow_o, wr_rst_busy_o;
    logic [COUNT_W-1:0] wr_data_count_o;
    logic rd_en_i;
    logic [15:0] rd_data_o;
    logic empty_o, rd_data_valid_o, underflow_o, rd_rst_busy_o;
    logic [COUNT_W-1:0] rd_data_count_o;
    integer write_value, read_value, read_count;

    adc_async_fifo #(.DEPTH(DEPTH)) dut (.*);

    initial begin
        wr_en_i=0; wr_data_i=0; rd_en_i=0;
        repeat(8) @(posedge wr_clk); rst_i=0;
        wait(!wr_rst_busy_o && !rd_rst_busy_o);
        fork
            begin
                for(write_value=0;write_value<512;write_value=write_value+1) begin
                    @(negedge wr_clk);
                    if (!full_o) begin wr_en_i=1; wr_data_i=write_value[15:0]; end
                    @(negedge wr_clk); wr_en_i=0;
                end
            end
            begin
                read_value=0; read_count=0;
                while(read_count<512) begin
                    @(negedge rd_clk);
                    rd_en_i = !empty_o && (($time/10)%7 != 2);
                    @(posedge rd_clk);
                    if (rd_en_i && rd_data_valid_o) begin
                        if (rd_data_o !== read_value[15:0])
                            $fatal(1,"FIFO order mismatch freq=%0d exp=%0d got=%0d",ADC_MHZ,read_value,rd_data_o);
                        read_value=read_value+1; read_count=read_count+1;
                    end
                end
                @(negedge rd_clk); rd_en_i=0;
            end
        join
        if (overflow_o || underflow_o || !empty_o)
            $fatal(1,"FIFO terminal flags incorrect freq=%0d",ADC_MHZ);

        // Random-phase-like asynchronous reset and busy exit.
        #3 rst_i=1; #137 rst_i=0;
        wait(!wr_rst_busy_o && !rd_rst_busy_o);
        if (!empty_o) $fatal(1,"FIFO not empty after reset freq=%0d",ADC_MHZ);

        $display("M3_ADC_ASYNC_FIFO_PASS ADC_MHZ=%0d",ADC_MHZ);
        $finish;
    end
endmodule

module tb_adc_async_fifo_47; tb_adc_async_fifo #(.ADC_MHZ(47)) u(); endmodule
module tb_adc_async_fifo_49; tb_adc_async_fifo #(.ADC_MHZ(49)) u(); endmodule
module tb_adc_async_fifo_50; tb_adc_async_fifo #(.ADC_MHZ(50)) u(); endmodule
module tb_adc_async_fifo_51; tb_adc_async_fifo #(.ADC_MHZ(51)) u(); endmodule
module tb_adc_async_fifo_53; tb_adc_async_fifo #(.ADC_MHZ(53)) u(); endmodule
