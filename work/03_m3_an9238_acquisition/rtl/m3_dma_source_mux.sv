`timescale 1ns/1ps

module m3_dma_source_mux (
    input  logic        clk,
    input  logic        rst,
    input  logic        select_req_i,
    input  logic        m1_idle_i,
    input  logic        adc_idle_i,
    input  logic        dma_active_i,

    input  logic [31:0] s0_tdata_i,
    input  logic [3:0]  s0_tkeep_i,
    input  logic        s0_tvalid_i,
    output logic        s0_tready_o,
    input  logic        s0_tlast_i,

    input  logic [31:0] s1_tdata_i,
    input  logic [3:0]  s1_tkeep_i,
    input  logic        s1_tvalid_i,
    output logic        s1_tready_o,
    input  logic        s1_tlast_i,

    output logic [31:0] m_tdata_o,
    output logic [3:0]  m_tkeep_o,
    output logic        m_tvalid_o,
    input  logic        m_tready_i,
    output logic        m_tlast_o,

    output logic        active_select_o,
    output logic        packet_active_o,
    output logic        switch_reject_o
);
    logic selected_last;
    logic selected_valid;
    logic selected_handshake;
    logic safe_to_switch;

    assign safe_to_switch = !packet_active_o && m1_idle_i && adc_idle_i && !dma_active_i;

    always_ff @(posedge clk) begin
        if (rst) begin
            active_select_o <= 1'b0;
            packet_active_o <= 1'b0;
            switch_reject_o <= 1'b0;
        end else begin
            if (select_req_i != active_select_o) begin
                if (safe_to_switch) begin
                    active_select_o <= select_req_i;
                    switch_reject_o <= 1'b0;
                end else begin
                    switch_reject_o <= 1'b1;
                end
            end else if (safe_to_switch) begin
                switch_reject_o <= 1'b0;
            end

            if (selected_handshake) begin
                if (selected_last)
                    packet_active_o <= 1'b0;
                else
                    packet_active_o <= 1'b1;
            end
        end
    end

    always_comb begin
        s0_tready_o = 1'b0;
        s1_tready_o = 1'b0;
        if (!active_select_o) begin
            m_tdata_o = s0_tdata_i;
            m_tkeep_o = s0_tkeep_i;
            m_tvalid_o = s0_tvalid_i;
            m_tlast_o = s0_tlast_i;
            s0_tready_o = m_tready_i;
        end else begin
            m_tdata_o = s1_tdata_i;
            m_tkeep_o = s1_tkeep_i;
            m_tvalid_o = s1_tvalid_i;
            m_tlast_o = s1_tlast_i;
            s1_tready_o = m_tready_i;
        end
    end

    assign selected_valid = active_select_o ? s1_tvalid_i : s0_tvalid_i;
    assign selected_last = active_select_o ? s1_tlast_i : s0_tlast_i;
    assign selected_handshake = selected_valid && m_tready_i;
endmodule
