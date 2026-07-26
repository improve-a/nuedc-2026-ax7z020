`timescale 1ns/1ps

module m0_domain_support (
    input  wire axi_clk,
    input  wire proc_clk,
    input  wire adc_clk,
    input  wire axi_reset,
    (* X_INTERFACE_INFO = "xilinx.com:signal:reset:1.0 system_reset_request RST",
       X_INTERFACE_PARAMETER = "POLARITY ACTIVE_HIGH" *)
    input  wire system_reset_request,
    output wire axi_ready_o,
    output wire proc_ready_sync_o,
    output wire adc_ready_sync_o,
    output wire proc_reset_o,
    output wire adc_reset_o
);
    wire proc_ready_local;
    wire adc_ready_local;

    reset_sync u_proc_reset_sync (
        .clk(proc_clk),
        .async_reset_request(system_reset_request),
        .reset_o(proc_reset_o)
    );

    reset_sync u_adc_reset_sync (
        .clk(adc_clk),
        .async_reset_request(system_reset_request),
        .reset_o(adc_reset_o)
    );

    domain_ready u_axi_ready (
        .clk(axi_clk), .reset_i(axi_reset), .ready_o(axi_ready_o)
    );

    domain_ready u_proc_ready (
        .clk(proc_clk), .reset_i(proc_reset_o), .ready_o(proc_ready_local)
    );

    domain_ready u_adc_ready (
        .clk(adc_clk), .reset_i(adc_reset_o), .ready_o(adc_ready_local)
    );

    bit_sync u_proc_ready_to_axi (
        .clk(axi_clk), .reset_i(axi_reset),
        .bit_i(proc_ready_local), .bit_o(proc_ready_sync_o)
    );

    bit_sync u_adc_ready_to_axi (
        .clk(axi_clk), .reset_i(axi_reset),
        .bit_i(adc_ready_local), .bit_o(adc_ready_sync_o)
    );
endmodule
