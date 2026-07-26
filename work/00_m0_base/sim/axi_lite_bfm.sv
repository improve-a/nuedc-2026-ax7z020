`timescale 1ns/1ps

module axi_lite_bfm (
    input  logic aclk,
    output logic [15:0] awaddr,
    output logic [2:0] awprot,
    output logic awvalid,
    input  logic awready,
    output logic [31:0] wdata,
    output logic [3:0] wstrb,
    output logic wvalid,
    input  logic wready,
    input  logic [1:0] bresp,
    input  logic bvalid,
    output logic bready,
    output logic [15:0] araddr,
    output logic [2:0] arprot,
    output logic arvalid,
    input  logic arready,
    input  logic [31:0] rdata,
    input  logic [1:0] rresp,
    input  logic rvalid,
    output logic rready
);
    localparam integer WATCHDOG_CYCLES = 200;

    initial begin
        awaddr='0; awprot='0; awvalid=0;
        wdata='0; wstrb='0; wvalid=0; bready=0;
        araddr='0; arprot='0; arvalid=0; rready=0;
    end

    task automatic axi_write(
        input logic [15:0] addr,
        input logic [31:0] data,
        input logic [3:0] strb,
        input integer aw_delay,
        input integer w_delay,
        input integer bready_delay,
        output logic [1:0] resp
    );
        begin
            fork
                begin
                    integer aw_cycles;
                    repeat (aw_delay) @(posedge aclk);
                    awaddr <= addr; awvalid <= 1'b1;
                    aw_cycles=0;
                    do begin
                        @(posedge aclk); aw_cycles=aw_cycles+1;
                        if(aw_cycles>WATCHDOG_CYCLES) $fatal(1,"WRITE AW watchdog addr=%h",addr);
                    end while(!awready);
                    awvalid <= 1'b0;
                end
                begin
                    integer w_cycles;
                    repeat (w_delay) @(posedge aclk);
                    wdata <= data; wstrb <= strb; wvalid <= 1'b1;
                    w_cycles=0;
                    do begin
                        @(posedge aclk); w_cycles=w_cycles+1;
                        if(w_cycles>WATCHDOG_CYCLES) $fatal(1,"WRITE W watchdog addr=%h data=%h strb=%h",addr,data,strb);
                    end while(!wready);
                    wvalid <= 1'b0;
                end
            join
            begin : wait_b
            integer cycles;
            cycles=0;
            while(!bvalid) begin
                @(posedge aclk); cycles=cycles+1;
                if(cycles>WATCHDOG_CYCLES) $fatal(1,"WRITE B watchdog addr=%h",addr);
            end
            resp = bresp;
            repeat (bready_delay) begin
                @(posedge aclk);
                if(!bvalid || bresp!==resp) $fatal(1,"B response not held addr=%h",addr);
            end
            bready <= 1'b1;
            @(posedge aclk);
            bready <= 1'b0;
            @(posedge aclk);
            end
        end
    endtask

    task automatic axi_read(
        input logic [15:0] addr,
        input integer rready_delay,
        output logic [31:0] data,
        output logic [1:0] resp
    );
        integer cycles;
        logic [31:0] held_data;
        logic [1:0] held_resp;
        begin
            araddr <= addr; arvalid <= 1'b1;
            cycles=0;
            do begin
                @(posedge aclk); cycles=cycles+1;
                if(cycles>WATCHDOG_CYCLES) $fatal(1,"READ AR watchdog addr=%h",addr);
            end while(!arready);
            arvalid <= 1'b0;
            cycles=0;
            while(!rvalid) begin
                @(posedge aclk); cycles=cycles+1;
                if(cycles>WATCHDOG_CYCLES) $fatal(1,"READ R watchdog addr=%h",addr);
            end
            held_data=rdata; held_resp=rresp;
            repeat (rready_delay) begin
                @(posedge aclk);
                if(!rvalid || rdata!==held_data || rresp!==held_resp)
                    $fatal(1,"R snapshot not held addr=%h expected=%h/%h actual=%h/%h",addr,held_data,held_resp,rdata,rresp);
            end
            data=held_data; resp=held_resp;
            rready <= 1'b1;
            @(posedge aclk);
            rready <= 1'b0;
            @(posedge aclk);
        end
    endtask
endmodule
