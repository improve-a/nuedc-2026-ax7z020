`timescale 1ns/1ps

module tb_an9767_test_source;
    logic clk=0,rst=1,init_done=0;
    always #10 clk=~clk;
    logic cfg_commit,start,stop,force_mid;
    logic [2:0] cfg_mode;
    logic [13:0] cfg_fixed,cfg_low,cfg_high,cfg_ramp_min,cfg_ramp_max,cfg_ramp_step,cfg_sine_amp;
    logic [31:0] cfg_half,cfg_ramp_div,cfg_phase_step;
    logic [13:0] code,active_fixed,active_low,active_high;
    logic [2:0] active_mode;
    logic running,dynamic_active,accept,reject,error_event;
    logic [7:0] error_code;
    logic [31:0] version,updates,error_status;
    integer accept_count,reject_count,error_count;
    logic [7:0] last_error_code;

    always @(posedge clk) begin
        if (accept) accept_count <= accept_count + 1;
        if (reject) reject_count <= reject_count + 1;
        if (error_event) begin
            error_count <= error_count + 1;
            last_error_code <= error_code;
        end
    end

    an9767_test_source dut(
        .clk_i(clk),.rst_i(rst),.init_done_i(init_done),
        .config_commit_i(cfg_commit),.config_mode_i(cfg_mode),.config_fixed_code_i(cfg_fixed),
        .config_low_code_i(cfg_low),.config_high_code_i(cfg_high),.config_half_period_i(cfg_half),
        .config_ramp_min_i(cfg_ramp_min),.config_ramp_max_i(cfg_ramp_max),.config_ramp_step_i(cfg_ramp_step),
        .config_ramp_divider_i(cfg_ramp_div),.config_sine_amplitude_i(cfg_sine_amp),.config_phase_step_i(cfg_phase_step),
        .start_i(start),.stop_i(stop),.force_mid_i(force_mid),.sample_code_o(code),.running_o(running),
        .dynamic_active_o(dynamic_active),.active_mode_o(active_mode),.active_fixed_code_o(active_fixed),
        .active_low_code_o(active_low),.active_high_code_o(active_high),.config_version_o(version),
        .update_counter_o(updates),.error_status_o(error_status),.config_accept_o(accept),
        .config_reject_o(reject),.error_event_o(error_event),.error_code_o(error_code));

    task automatic pulse(input integer which);
        begin
            @(negedge clk);
            cfg_commit=(which==0);start=(which==1);stop=(which==2);force_mid=(which==3);
            @(negedge clk);cfg_commit=0;start=0;stop=0;force_mid=0;
        end
    endtask

    task automatic defaults;
        begin
            cfg_mode=3'd0;cfg_fixed=14'h2000;cfg_low=14'h1ff0;cfg_high=14'h2010;cfg_half=2;
            cfg_ramp_min=14'h1f00;cfg_ramp_max=14'h2100;cfg_ramp_step=14'h0040;cfg_ramp_div=2;
            cfg_sine_amp=14'h0100;cfg_phase_step=32'h1000_0000;
        end
    endtask

    task automatic commit_ok;
        integer accept_before;
        integer reject_before;
        begin
            accept_before=accept_count;
            reject_before=reject_count;
            pulse(0);@(posedge clk);#1;
            if(accept_count!=accept_before+1||reject_count!=reject_before)
                $fatal(1,"valid config commit not accepted mode=%0d",cfg_mode);
        end
    endtask

    task automatic stop_and_check;
        begin
            pulse(2);repeat(2)@(posedge clk);
            if(running||code!==14'h2000)$fatal(1,"stop did not restore midpoint code=%04x",code);
        end
    endtask

    task automatic check_two_level(input [13:0] lo,input [13:0] hi);
        integer n;
        logic [13:0] expected;
        begin
            cfg_mode=3'd1;cfg_low=lo;cfg_high=hi;cfg_half=2;commit_ok();pulse(1);
            if(code!==lo)$fatal(1,"two-level first code mismatch got=%04x",code);
            for(n=0;n<12;n=n+1) begin
                @(negedge clk);
                expected=((((n+1)/2)%2)==0)?lo:hi;
                if(code!==expected)$fatal(1,"two-level half-period mismatch n=%0d got=%04x exp=%04x",n,code,expected);
            end
            stop_and_check();
        end
    endtask

    function automatic logic [13:0] expected_sine(input integer index);
        begin
            case(index%16)
                0:expected_sine=14'h2000; 1:expected_sine=14'h2062;
                2:expected_sine=14'h20b5; 3:expected_sine=14'h20ed;
                4:expected_sine=14'h2100; 5:expected_sine=14'h20ed;
                6:expected_sine=14'h20b5; 7:expected_sine=14'h2062;
                8:expected_sine=14'h2000; 9:expected_sine=14'h1f9e;
                10:expected_sine=14'h1f4b;11:expected_sine=14'h1f13;
                12:expected_sine=14'h1f00;13:expected_sine=14'h1f13;
                14:expected_sine=14'h1f4b;default:expected_sine=14'h1f9e;
            endcase
        end
    endfunction

    integer k;
    integer event_before,reject_before;
    logic [13:0] ramp_expected;
    initial begin
        cfg_commit=0;start=0;stop=0;force_mid=0;
        accept_count=0;reject_count=0;error_count=0;last_error_code='0;
        defaults();
        repeat(4)@(posedge clk);rst=0;repeat(2)@(posedge clk);
        if(code!==14'h2000||running||active_mode!==3'd0)$fatal(1,"reset default is not FIXED_MID");

        event_before=error_count;pulse(1);@(posedge clk);#1;
        if(error_count!=event_before+1||last_error_code!=m3_pkg::ERR_DAC_START_NOT_READY)
            $fatal(1,"start-before-init not rejected");
        init_done=1;

        cfg_mode=3'd0;commit_ok();pulse(1);repeat(6)@(posedge clk);
        if(code!==14'h2000)$fatal(1,"FIXED_MID moved code=%04x",code);
        event_before=error_count;pulse(1);@(posedge clk);#1;
        if(error_count!=event_before+1||last_error_code!=m3_pkg::ERR_DAC_START_ACTIVE)
            $fatal(1,"repeated start not rejected");
        stop_and_check();

        check_two_level(14'h1ff0,14'h2010);
        check_two_level(14'h1fc0,14'h2040);
        check_two_level(14'h1f00,14'h2100);

        cfg_mode=3'd2;cfg_ramp_min=14'h1f00;cfg_ramp_max=14'h2100;cfg_ramp_step=14'h0040;cfg_ramp_div=1;
        commit_ok();pulse(1);
        ramp_expected=14'h1f00;
        for(k=0;k<20;k=k+1) begin
            @(negedge clk);
            if(({1'b0,ramp_expected}+15'h0040)>15'h2100)ramp_expected=14'h1f00;
            else ramp_expected=ramp_expected+14'h0040;
            if(code!==ramp_expected)$fatal(1,"ramp step/bound mismatch n=%0d got=%04x exp=%04x",k,code,ramp_expected);
        end
        stop_and_check();

        cfg_mode=3'd3;cfg_sine_amp=14'h0100;cfg_phase_step=32'h1000_0000;commit_ok();pulse(1);
        for(k=0;k<32;k=k+1) begin
            @(negedge clk);
            if(code<14'h1f00||code>14'h2100)$fatal(1,"sine escaped safe window code=%04x",code);
            if(code!==expected_sine(k))$fatal(1,"independent sine reference mismatch n=%0d got=%04x exp=%04x",k,code,expected_sine(k));
        end

        @(negedge clk);force_mid=1;start=1;cfg_commit=1;
        @(negedge clk);force_mid=0;start=0;cfg_commit=0;repeat(2)@(posedge clk);
        if(running||code!==14'h2000)$fatal(1,"force_mid did not win priority");

        cfg_mode=3'd1;cfg_low=14'h1eff;cfg_high=14'h2010;
        reject_before=reject_count;event_before=error_count;pulse(0);@(posedge clk);#1;
        if(reject_count!=reject_before+1||error_count!=event_before+1||
           last_error_code!=m3_pkg::ERR_DAC_BAD_CONFIG||code!==14'h2000)
            $fatal(1,"unsafe-window commit not rejected");
        cfg_mode=3'd7;cfg_low=14'h1ff0;
        reject_before=reject_count;event_before=error_count;pulse(0);@(posedge clk);#1;
        if(reject_count!=reject_before+1||error_count!=event_before+1||
           last_error_code!=m3_pkg::ERR_DAC_BAD_CONFIG)$fatal(1,"illegal mode not rejected");

        defaults();cfg_mode=3'd1;commit_ok();pulse(1);
        reject_before=reject_count;event_before=error_count;pulse(0);@(posedge clk);#1;
        if(reject_count!=reject_before+1||error_count!=event_before+1||
           last_error_code!=m3_pkg::ERR_DAC_COMMIT_ACTIVE)$fatal(1,"commit while active not rejected");

        rst=1;repeat(3)@(posedge clk);rst=0;repeat(2)@(posedge clk);
        if(code!==14'h2000||running||version!==0||error_status!==0)$fatal(1,"soft reset state not deterministic");
        $display("M3_AN9767_TEST_SOURCE_PASS");
        $finish;
    end

    initial begin #500_000;$fatal(1,"tb_an9767_test_source timeout");end
endmodule
