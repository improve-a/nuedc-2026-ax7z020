`timescale 1ns/1ps

module tb_g_stream_adapters;
    logic clk=0, resetn=0;
    always #5 clk=~clk;

    logic [39:0] fir_data; logic fir_valid, fir_ready, fir_last;
    logic [31:0] sample_data; logic sample_valid, sample_ready=1, sample_last;
    logic [47:0] fft_data; logic fft_valid, fft_ready, fft_last;
    logic frame_error;
    logic [47:0] gated_data; logic gated_valid, gated_ready=1, gated_last;
    logic [7:0] cfg_data; logic cfg_valid, cfg_ready=1;
    logic [31:0] raw_data; logic raw_valid, raw_ready, raw_last;
    logic [23:0] fir_input_data; logic fir_input_valid, fir_input_ready=1, fir_input_last;
    logic [47:0] pack_input_data; logic [7:0] pack_user; logic pack_valid, pack_ready, pack_last;
    logic [63:0] packed_data; logic packed_valid, packed_last; logic packed_ready=1;
    integer emitted=0, configs=0, i;

    g_fir_input_adapter input_adapter(
        .aclk(clk),.aresetn(resetn),.s_axis_tdata(raw_data),.s_axis_tvalid(raw_valid),
        .s_axis_tready(raw_ready),.s_axis_tlast(raw_last),.m_axis_tdata(fir_input_data),
        .m_axis_tvalid(fir_input_valid),.m_axis_tready(fir_input_ready),.m_axis_tlast(fir_input_last));

    g_fft_output_packer output_packer(
        .aclk(clk),.aresetn(resetn),.s_axis_tdata(pack_input_data),.s_axis_tuser(pack_user),
        .s_axis_tvalid(pack_valid),.s_axis_tready(pack_ready),.s_axis_tlast(pack_last),
        .m_axis_tdata(packed_data),.m_axis_tvalid(packed_valid),.m_axis_tready(packed_ready),
        .m_axis_tlast(packed_last));

    g_fir_output_fanout #(.WARMUP_OUTPUTS(4),.FRAME_SAMPLES(8)) fanout(
        .aclk(clk),.aresetn(resetn),.s_axis_tdata(fir_data),.s_axis_tvalid(fir_valid),
        .s_axis_tready(fir_ready),.s_axis_tlast(fir_last),
        .m_axis_sample_tdata(sample_data),.m_axis_sample_tvalid(sample_valid),
        .m_axis_sample_tready(sample_ready),.m_axis_sample_tlast(sample_last),
        .m_axis_fft_tdata(fft_data),.m_axis_fft_tvalid(fft_valid),
        .m_axis_fft_tready(fft_ready),.m_axis_fft_tlast(fft_last),.frame_error_o(frame_error));

    g_fft_config_gate gate(
        .aclk(clk),.aresetn(resetn),.s_axis_tdata(fft_data),.s_axis_tvalid(fft_valid),
        .s_axis_tready(fft_ready),.s_axis_tlast(fft_last),.m_axis_tdata(gated_data),
        .m_axis_tvalid(gated_valid),.m_axis_tready(gated_ready),.m_axis_tlast(gated_last),
        .m_axis_config_tdata(cfg_data),.m_axis_config_tvalid(cfg_valid),.m_axis_config_tready(cfg_ready));

    always @(posedge clk) begin
        if(cfg_valid&&cfg_ready) configs<=configs+1;
        if(sample_valid&&sample_ready) begin
            emitted<=emitted+1;
            if((emitted==7)!==sample_last) $fatal(1,"sample TLAST mismatch emitted=%0d",emitted);
        end
        if(gated_valid&&gated_ready) begin
            if(gated_data!==fft_data) $fatal(1,"FFT data changed");
            if(gated_last!==fft_last) $fatal(1,"FFT TLAST changed");
        end
    end

    task send(input integer value,input logic last);
        begin
            @(negedge clk); fir_data=$signed(value)<<<17; fir_valid=1; fir_last=last;
            do @(posedge clk); while(!fir_ready);
            @(negedge clk); fir_valid=0; fir_last=0;
        end
    endtask

    initial begin
        fir_data=0;fir_valid=0;fir_last=0;
        raw_data=32'h0002_0001;raw_valid=1;raw_last=1;
        pack_input_data=48'h1234_5678_9abc;pack_user=8'h5a;pack_valid=1;pack_last=1;
        repeat(4)@(posedge clk);resetn=1;
        #1;
        if(!raw_ready||!fir_input_valid||fir_input_data!==24'hfe0001||!fir_input_last)
            $fatal(1,"M4-to-G signed input adaptation failed data=%h",fir_input_data);
        if(!pack_ready||!packed_valid||packed_data!==64'h005a_1234_5678_9abc||!packed_last)
            $fatal(1,"FFT output packing failed data=%h",packed_data);
        raw_valid=0;pack_valid=0;
        // Insert a downstream stall and require both fanout branches to hold.
        fork begin repeat(7)@(posedge clk);sample_ready=0;repeat(3)@(posedge clk);sample_ready=1;end join_none
        for(i=0;i<12;i=i+1) send(i-6,i==11);
        repeat(10)@(posedge clk);
        if(emitted!=8||configs!=1||frame_error) $fatal(1,"counts emitted=%0d configs=%0d error=%0b",emitted,configs,frame_error);
        $display("G_STREAM_ADAPTERS_PASS emitted=%0d configs=%0d",emitted,configs);
        $finish;
    end
endmodule
