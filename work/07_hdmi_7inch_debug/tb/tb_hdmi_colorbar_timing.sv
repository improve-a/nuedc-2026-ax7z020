`timescale 1ns/1ps

module tb_hdmi_colorbar_timing;
    localparam int HA=8, HF=2, HS=2, HB=2;
    localparam int VA=4, VF=1, VS=1, VB=1;
    localparam int HT=HA+HF+HS+HB;
    localparam int VT=VA+VF+VS+VB;
    logic clk=0, resetn=0;
    logic [23:0] rgb;
    logic de,hsync,vsync,frame_toggle;
    int cycles=0, de_count=0, hs_count=0, vs_count=0;
    logic initial_toggle;

    always #5 clk = ~clk;

    hdmi_colorbar_timing #(
        .H_ACTIVE(HA),.H_FRONT(HF),.H_SYNC(HS),.H_BACK(HB),
        .V_ACTIVE(VA),.V_FRONT(VF),.V_SYNC(VS),.V_BACK(VB),
        .HSYNC_POSITIVE(1),.VSYNC_POSITIVE(1)
    ) dut (
        .pixel_clk_i(clk),.resetn_i(resetn),.rgb_o(rgb),.de_o(de),
        .hsync_o(hsync),.vsync_o(vsync),.frame_toggle_o(frame_toggle)
    );

    initial begin
        repeat (3) @(posedge clk);
        resetn <= 1;
        @(posedge clk);
        initial_toggle = frame_toggle;
        repeat (HT*VT) begin
            @(negedge clk);
            cycles++;
            if (de) de_count++;
            if (hsync) hs_count++;
            if (vsync) vs_count++;
        end
        if (cycles != HT*VT) $fatal(1,"cycle count mismatch");
        if (de_count != HA*VA) $fatal(1,"active-video count mismatch: %0d",de_count);
        if (hs_count != HS*VT) $fatal(1,"hsync count mismatch: %0d",hs_count);
        if (vs_count != VS*HT) $fatal(1,"vsync count mismatch: %0d",vs_count);
        if (frame_toggle == initial_toggle) $fatal(1,"frame toggle did not change");
        $display("HDMI_TIMING_SIM_PASS htotal=%0d vtotal=%0d active=%0d",HT,VT,de_count);
        $finish;
    end
endmodule
