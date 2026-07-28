`timescale 1ns/1ps

module tb_m3_dma_source_mux;
    logic clk = 0;
    logic rst = 1;
    always #5 clk = ~clk;

    logic select_req_i, m1_idle_i, adc_idle_i, dma_active_i;
    logic [31:0] s0_tdata_i, s1_tdata_i;
    logic [3:0] s0_tkeep_i, s1_tkeep_i;
    logic s0_tvalid_i, s1_tvalid_i, s0_tlast_i, s1_tlast_i;
    logic s0_tready_o, s1_tready_o;
    logic [31:0] m_tdata_o;
    logic [3:0] m_tkeep_o;
    logic m_tvalid_o, m_tready_i, m_tlast_o;
    logic active_select_o, packet_active_o, switch_reject_o;

    m3_dma_source_mux dut (.*);

    task automatic beat0(input [31:0] d, input bit last);
        begin
            @(negedge clk); s0_tdata_i=d; s0_tvalid_i=1; s0_tlast_i=last;
            do @(posedge clk); while (!s0_tready_o);
            @(negedge clk); s0_tvalid_i=0; s0_tlast_i=0;
        end
    endtask

    task automatic beat1(input [31:0] d, input bit last);
        begin
            @(negedge clk); s1_tdata_i=d; s1_tvalid_i=1; s1_tlast_i=last;
            do @(posedge clk); while (!s1_tready_o);
            @(negedge clk); s1_tvalid_i=0; s1_tlast_i=0;
        end
    endtask

    initial begin
        select_req_i=0; m1_idle_i=1; adc_idle_i=1; dma_active_i=0;
        s0_tdata_i=0; s1_tdata_i=0; s0_tkeep_i=4'hf; s1_tkeep_i=4'hf;
        s0_tvalid_i=0; s1_tvalid_i=0; s0_tlast_i=0; s1_tlast_i=0;
        m_tready_i=1;
        repeat(4) @(posedge clk); rst=0; @(posedge clk);
        if (active_select_o !== 0) $fatal(1,"reset selection is not M1");

        fork beat0(32'h1000_0001,0); join
        m1_idle_i=0;
        @(negedge clk); select_req_i=1;
        beat0(32'h1000_0002,1);
        if (active_select_o !== 0) $fatal(1,"selection changed inside M1 packet");
        if (!switch_reject_o) $fatal(1,"unsafe switch was not reported");

        m1_idle_i=1; adc_idle_i=1; dma_active_i=0;
        @(posedge clk); @(posedge clk);
        if (active_select_o !== 1) $fatal(1,"idle switch to ADC failed");

        s0_tdata_i=32'hbad0_bad0; s0_tvalid_i=1; s0_tlast_i=1;
        beat1(32'ha5a5_5a5a,1);
        if (s0_tready_o !== 0) $fatal(1,"unselected M1 received ready");
        s0_tvalid_i=0;

        dma_active_i=1; select_req_i=0;
        repeat(2) @(posedge clk);
        if (active_select_o !== 1) $fatal(1,"selection changed while DMA active");
        dma_active_i=0; repeat(2) @(posedge clk);
        if (active_select_o !== 0) $fatal(1,"idle switch back to M1 failed");

        $display("M3_DMA_SOURCE_MUX_PASS");
        $finish;
    end

    always @(posedge clk) if (!rst && m_tvalid_o && !m_tready_i) begin
        logic [36:0] hold_value;
        hold_value = {m_tdata_o,m_tkeep_o,m_tlast_o};
        @(posedge clk);
        if (m_tvalid_o && !m_tready_i && {m_tdata_o,m_tkeep_o,m_tlast_o} !== hold_value)
            $fatal(1,"mux output changed under stall");
    end
endmodule
