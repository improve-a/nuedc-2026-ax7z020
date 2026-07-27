`timescale 1ns/1ps

module m2_axi_lite_bfm (
    input logic clk,
    output logic [15:0] awaddr,
    output logic [2:0] awprot,
    output logic awvalid,
    input logic awready,
    output logic [31:0] wdata,
    output logic [3:0] wstrb,
    output logic wvalid,
    input logic wready,
    input logic [1:0] bresp,
    input logic bvalid,
    output logic bready,
    output logic [15:0] araddr,
    output logic [2:0] arprot,
    output logic arvalid,
    input logic arready,
    input logic [31:0] rdata,
    input logic [1:0] rresp,
    input logic rvalid,
    output logic rready
);
    task automatic init;
        begin
            awaddr=0; awprot=0; awvalid=0; wdata=0; wstrb=0; wvalid=0;
            bready=0; araddr=0; arprot=0; arvalid=0; rready=0;
        end
    endtask

    task automatic write(input logic [15:0] addr, input logic [31:0] data,
                         input logic [3:0] strb, input integer aw_delay,
                         input integer w_delay, input integer b_delay,
                         input logic [1:0] expected_resp);
        integer n;
        begin
            fork
                begin
                    repeat(aw_delay) @(posedge clk);
                    @(negedge clk); awaddr=addr; awvalid=1;
                    n=0; while (!(awvalid && awready)) begin @(posedge clk); n=n+1; if(n>200) $fatal(1,"BFM AW timeout"); end
                    @(negedge clk); awvalid=0;
                end
                begin
                    repeat(w_delay) @(posedge clk);
                    @(negedge clk); wdata=data; wstrb=strb; wvalid=1;
                    n=0; while (!(wvalid && wready)) begin @(posedge clk); n=n+1; if(n>200) $fatal(1,"BFM W timeout"); end
                    @(negedge clk); wvalid=0;
                end
            join
            repeat(b_delay) @(posedge clk);
            @(negedge clk); bready=1;
            n=0; while (!bvalid) begin @(posedge clk); n=n+1; if(n>200) $fatal(1,"BFM B timeout"); end
            if (bresp !== expected_resp) $fatal(1,"BFM BRESP addr=%h exp=%b got=%b",addr,expected_resp,bresp);
            @(posedge clk); @(negedge clk); bready=0;
        end
    endtask

    task automatic read(input logic [15:0] addr, input integer r_delay,
                        input logic [1:0] expected_resp, output logic [31:0] data);
        integer n;
        begin
            @(negedge clk); araddr=addr; arvalid=1;
            n=0; while (!(arvalid && arready)) begin @(posedge clk); n=n+1; if(n>200) $fatal(1,"BFM AR timeout"); end
            @(negedge clk); arvalid=0;
            repeat(r_delay) @(posedge clk);
            @(negedge clk); rready=1;
            n=0; while (!rvalid) begin @(posedge clk); n=n+1; if(n>200) $fatal(1,"BFM R timeout"); end
            data=rdata;
            if (rresp !== expected_resp) $fatal(1,"BFM RRESP addr=%h exp=%b got=%b",addr,expected_resp,rresp);
            @(posedge clk); @(negedge clk); rready=0;
        end
    endtask
endmodule
