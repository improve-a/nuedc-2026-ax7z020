`timescale 1ns/1ps

module m0_ctrl_regs_axi #(
    parameter integer C_S_AXI_DATA_WIDTH = 32,
    parameter integer C_S_AXI_ADDR_WIDTH = 16
) (
    input  logic axi_ready_i,
    input  logic proc_ready_i,
    input  logic adc_ready_i,
    input  logic test_event_i,
    output logic [31:0] control_o,
    input  logic S_AXI_ACLK,
    input  logic S_AXI_ARESETN,
    input  logic [C_S_AXI_ADDR_WIDTH-1:0] S_AXI_AWADDR,
    input  logic [2:0] S_AXI_AWPROT,
    input  logic S_AXI_AWVALID,
    output logic S_AXI_AWREADY,
    input  logic [C_S_AXI_DATA_WIDTH-1:0] S_AXI_WDATA,
    input  logic [(C_S_AXI_DATA_WIDTH/8)-1:0] S_AXI_WSTRB,
    input  logic S_AXI_WVALID,
    output logic S_AXI_WREADY,
    output logic [1:0] S_AXI_BRESP,
    output logic S_AXI_BVALID,
    input  logic S_AXI_BREADY,
    input  logic [C_S_AXI_ADDR_WIDTH-1:0] S_AXI_ARADDR,
    input  logic [2:0] S_AXI_ARPROT,
    input  logic S_AXI_ARVALID,
    output logic S_AXI_ARREADY,
    output logic [C_S_AXI_DATA_WIDTH-1:0] S_AXI_RDATA,
    output logic [1:0] S_AXI_RRESP,
    output logic S_AXI_RVALID,
    input  logic S_AXI_RREADY
);
    localparam logic [31:0] VERSION_VALUE = 32'h4D30_0001;
    localparam logic [1:0] AXI_OKAY   = 2'b00;
    localparam logic [1:0] AXI_SLVERR = 2'b10;
    localparam logic [15:0] ADDR_VERSION    = 16'h0000;
    localparam logic [15:0] ADDR_STATUS     = 16'h0004;
    localparam logic [15:0] ADDR_CONTROL    = 16'h0008;
    localparam logic [15:0] ADDR_HEARTBEAT  = 16'h000C;
    localparam logic [15:0] ADDR_TEST_FLAGS = 16'h0010;

    logic [C_S_AXI_ADDR_WIDTH-1:0] awaddr_buf;
    logic awaddr_valid;
    logic [C_S_AXI_DATA_WIDTH-1:0] wdata_buf;
    logic [(C_S_AXI_DATA_WIDTH/8)-1:0] wstrb_buf;
    logic wdata_valid;
    logic bvalid_reg;
    logic [1:0] bresp_reg;
    logic rvalid_reg;
    logic [C_S_AXI_DATA_WIDTH-1:0] rdata_reg;
    logic [1:0] rresp_reg;
    logic [31:0] control_reg;
    logic [31:0] heartbeat;
    logic test_event_sticky;
    logic write_commit;
    logic write_addr_aligned;
    logic write_addr_mapped;
    logic write_is_test_flags;
    logic sw_clear_test_event;
    integer byte_index;

    initial begin
        if (C_S_AXI_DATA_WIDTH != 32) $error("M0 supports 32-bit AXI data only");
        if (C_S_AXI_ADDR_WIDTH != 16) $error("M0 requires exactly 16 AXI address bits");
    end

    assign S_AXI_AWREADY = !awaddr_valid && !bvalid_reg;
    assign S_AXI_WREADY  = !wdata_valid && !bvalid_reg;
    assign S_AXI_BVALID  = bvalid_reg;
    assign S_AXI_BRESP   = bresp_reg;
    assign S_AXI_ARREADY = !rvalid_reg;
    assign S_AXI_RVALID  = rvalid_reg;
    assign S_AXI_RDATA   = rdata_reg;
    assign S_AXI_RRESP   = rresp_reg;
    assign control_o     = control_reg;

    assign write_commit       = awaddr_valid && wdata_valid && !bvalid_reg;
    assign write_addr_aligned = (awaddr_buf[1:0] == 2'b00);
    assign write_addr_mapped  = (awaddr_buf[15:0] == ADDR_VERSION)   ||
                                (awaddr_buf[15:0] == ADDR_STATUS)    ||
                                (awaddr_buf[15:0] == ADDR_CONTROL)   ||
                                (awaddr_buf[15:0] == ADDR_HEARTBEAT) ||
                                (awaddr_buf[15:0] == ADDR_TEST_FLAGS);
    assign write_is_test_flags = (awaddr_buf[15:0] == ADDR_TEST_FLAGS);
    assign sw_clear_test_event = write_commit && write_addr_aligned &&
                                 write_is_test_flags && wstrb_buf[0] && wdata_buf[0];

    always_ff @(posedge S_AXI_ACLK) begin
        if (!S_AXI_ARESETN) begin
            awaddr_buf       <= '0;
            awaddr_valid     <= 1'b0;
            wdata_buf        <= '0;
            wstrb_buf        <= '0;
            wdata_valid      <= 1'b0;
            bvalid_reg       <= 1'b0;
            bresp_reg        <= AXI_OKAY;
            rvalid_reg       <= 1'b0;
            rdata_reg        <= '0;
            rresp_reg        <= AXI_OKAY;
            control_reg      <= 32'h0000_0000;
            heartbeat        <= 32'h0000_0000;
            test_event_sticky <= 1'b0;
        end else begin
            heartbeat <= heartbeat + 1'b1;
            test_event_sticky <= (test_event_sticky & ~sw_clear_test_event) | test_event_i;

            if (S_AXI_AWVALID && S_AXI_AWREADY) begin
                awaddr_buf   <= S_AXI_AWADDR;
                awaddr_valid <= 1'b1;
            end
            if (S_AXI_WVALID && S_AXI_WREADY) begin
                wdata_buf   <= S_AXI_WDATA;
                wstrb_buf   <= S_AXI_WSTRB;
                wdata_valid <= 1'b1;
            end

            if (write_commit) begin
                awaddr_valid <= 1'b0;
                wdata_valid  <= 1'b0;
                bvalid_reg   <= 1'b1;
                bresp_reg    <= (!write_addr_aligned || !write_addr_mapped) ? AXI_SLVERR : AXI_OKAY;
                if (write_addr_aligned && (awaddr_buf[15:0] == ADDR_CONTROL)) begin
                    for (byte_index = 0; byte_index < 4; byte_index = byte_index + 1)
                        if (wstrb_buf[byte_index])
                            control_reg[byte_index*8 +: 8] <= wdata_buf[byte_index*8 +: 8];
                end
            end else if (bvalid_reg && S_AXI_BREADY) begin
                bvalid_reg <= 1'b0;
            end

            if (S_AXI_ARVALID && S_AXI_ARREADY) begin
                rvalid_reg <= 1'b1;
                if (S_AXI_ARADDR[1:0] != 2'b00) begin
                    rdata_reg <= '0;
                    rresp_reg <= AXI_SLVERR;
                end else begin
                    case (S_AXI_ARADDR[15:0])
                        ADDR_VERSION: begin rdata_reg <= VERSION_VALUE; rresp_reg <= AXI_OKAY; end
                        ADDR_STATUS: begin rdata_reg <= {29'h0, adc_ready_i, proc_ready_i, axi_ready_i}; rresp_reg <= AXI_OKAY; end
                        ADDR_CONTROL: begin rdata_reg <= control_reg; rresp_reg <= AXI_OKAY; end
                        ADDR_HEARTBEAT: begin rdata_reg <= heartbeat; rresp_reg <= AXI_OKAY; end
                        ADDR_TEST_FLAGS: begin rdata_reg <= {31'h0, test_event_sticky}; rresp_reg <= AXI_OKAY; end
                        default: begin rdata_reg <= '0; rresp_reg <= AXI_SLVERR; end
                    endcase
                end
            end else if (rvalid_reg && S_AXI_RREADY) begin
                rvalid_reg <= 1'b0;
            end
        end
    end

    wire unused_prot = ^S_AXI_AWPROT ^ ^S_AXI_ARPROT;
endmodule
