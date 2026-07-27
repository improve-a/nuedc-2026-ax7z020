`timescale 1ns/1ps

(* use_dsp = "no" *) module an9767_test_source (
    input  logic        clk_i,
    input  logic        rst_i,
    input  logic        init_done_i,
    input  logic        config_commit_i,
    input  logic [2:0]  config_mode_i,
    input  logic [13:0] config_fixed_code_i,
    input  logic [13:0] config_low_code_i,
    input  logic [13:0] config_high_code_i,
    input  logic [31:0] config_half_period_i,
    input  logic [13:0] config_ramp_min_i,
    input  logic [13:0] config_ramp_max_i,
    input  logic [13:0] config_ramp_step_i,
    input  logic [31:0] config_ramp_divider_i,
    input  logic [13:0] config_sine_amplitude_i,
    input  logic [31:0] config_phase_step_i,
    input  logic        start_i,
    input  logic        stop_i,
    input  logic        force_mid_i,
    output logic [13:0] sample_code_o,
    output logic        running_o,
    output logic        dynamic_active_o,
    output logic [2:0]  active_mode_o,
    output logic [13:0] active_fixed_code_o,
    output logic [13:0] active_low_code_o,
    output logic [13:0] active_high_code_o,
    output logic [31:0] config_version_o,
    output logic [31:0] update_counter_o,
    output logic [31:0] error_status_o,
    output logic        config_accept_o,
    output logic        config_reject_o,
    output logic        error_event_o,
    output logic [7:0]  error_code_o
);
    logic [31:0] active_half_period_q,active_ramp_divider_q,active_phase_step_q;
    logic [13:0] active_ramp_min_q,active_ramp_max_q,active_ramp_step_q,active_sine_amplitude_q;
    logic [31:0] half_count_q,ramp_div_count_q,phase_q;
    logic config_valid;
    logic signed [9:0] sine_value;
    // The 16-entry reference LUT and small amplitude scale run at 50 MHz.
    // Fabric implementation avoids an unpipelined DSP48 in this control-rate path.
    (* use_dsp = "no" *) logic signed [24:0] sine_product;
    logic signed [24:0] sine_sum;
    logic [13:0] sine_code;

    function automatic logic signed [9:0] sine_reference(input logic [3:0] index);
        begin
            case(index)
                4'h0:sine_reference=10'sd0;    4'h1:sine_reference=10'sd98;
                4'h2:sine_reference=10'sd181;  4'h3:sine_reference=10'sd237;
                4'h4:sine_reference=10'sd256;  4'h5:sine_reference=10'sd237;
                4'h6:sine_reference=10'sd181;  4'h7:sine_reference=10'sd98;
                4'h8:sine_reference=10'sd0;    4'h9:sine_reference=-10'sd98;
                4'ha:sine_reference=-10'sd181; 4'hb:sine_reference=-10'sd237;
                4'hc:sine_reference=-10'sd256; 4'hd:sine_reference=-10'sd237;
                4'he:sine_reference=-10'sd181; default:sine_reference=-10'sd98;
            endcase
        end
    endfunction

    always_comb begin
        config_valid=1'b0;
        case(config_mode_i)
            m3_pkg::DAC_MODE_FIXED_MID:
                config_valid=(config_fixed_code_i==m3_pkg::DAC_MID);
            m3_pkg::DAC_MODE_TWO_LEVEL:
                config_valid=(config_low_code_i>=m3_pkg::DAC_SAFE_MIN)&&
                    (config_high_code_i<=m3_pkg::DAC_SAFE_MAX)&&(config_low_code_i<config_high_code_i)&&
                    (config_half_period_i!=0);
            m3_pkg::DAC_MODE_RAMP:
                config_valid=(config_ramp_min_i>=m3_pkg::DAC_SAFE_MIN)&&
                    (config_ramp_max_i<=m3_pkg::DAC_SAFE_MAX)&&(config_ramp_min_i<config_ramp_max_i)&&
                    (config_ramp_step_i!=0)&&
                    (config_ramp_step_i<=(config_ramp_max_i-config_ramp_min_i))&&(config_ramp_divider_i!=0);
            m3_pkg::DAC_MODE_SINE_LUT:
                config_valid=(config_sine_amplitude_i<=14'h0100)&&(config_phase_step_i!=0);
            default:config_valid=1'b0;
        endcase
        sine_value=sine_reference(phase_q[31:28]);
        sine_product=$signed(sine_value)*$signed({1'b0,active_sine_amplitude_q});
        sine_sum=25'sd8192+(sine_product>>>8);
        sine_code=sine_sum[13:0];
    end

    assign dynamic_active_o=running_o&&(active_mode_o!=m3_pkg::DAC_MODE_FIXED_MID);

    always_ff @(posedge clk_i) begin
        if(rst_i) begin
            active_mode_o<=m3_pkg::DAC_MODE_FIXED_MID;
            active_fixed_code_o<=m3_pkg::DAC_MID;
            active_low_code_o<=14'h1ff0;active_high_code_o<=14'h2010;
            active_half_period_q<=32'd5000;
            active_ramp_min_q<=m3_pkg::DAC_SAFE_MIN;active_ramp_max_q<=m3_pkg::DAC_SAFE_MAX;
            active_ramp_step_q<=14'd1;active_ramp_divider_q<=32'd5000;
            active_sine_amplitude_q<=14'h0010;active_phase_step_q<=32'd85899;
            sample_code_o<=m3_pkg::DAC_MID;running_o<=1'b0;config_version_o<=0;update_counter_o<=0;
            half_count_q<=0;ramp_div_count_q<=0;phase_q<=0;error_status_o<=0;
            config_accept_o<=0;config_reject_o<=0;error_event_o<=0;error_code_o<=m3_pkg::ERR_NONE;
        end else begin
            config_accept_o<=0;config_reject_o<=0;error_event_o<=0;
            if(force_mid_i) begin
                running_o<=0;sample_code_o<=m3_pkg::DAC_MID;update_counter_o<=0;
                half_count_q<=0;ramp_div_count_q<=0;phase_q<=0;
            end else if(stop_i) begin
                running_o<=0;sample_code_o<=m3_pkg::DAC_MID;update_counter_o<=0;
                half_count_q<=0;ramp_div_count_q<=0;phase_q<=0;
            end else if(config_commit_i) begin
                if(running_o) begin
                    config_reject_o<=1;error_event_o<=1;error_code_o<=m3_pkg::ERR_DAC_COMMIT_ACTIVE;
                    error_status_o[1]<=1;
                end else if(!config_valid) begin
                    config_reject_o<=1;error_event_o<=1;error_code_o<=m3_pkg::ERR_DAC_BAD_CONFIG;
                    error_status_o[0]<=1;sample_code_o<=m3_pkg::DAC_MID;
                end else begin
                    active_mode_o<=config_mode_i;active_fixed_code_o<=config_fixed_code_i;
                    active_low_code_o<=config_low_code_i;active_high_code_o<=config_high_code_i;
                    active_half_period_q<=config_half_period_i;active_ramp_min_q<=config_ramp_min_i;
                    active_ramp_max_q<=config_ramp_max_i;active_ramp_step_q<=config_ramp_step_i;
                    active_ramp_divider_q<=config_ramp_divider_i;active_sine_amplitude_q<=config_sine_amplitude_i;
                    active_phase_step_q<=config_phase_step_i;config_version_o<=config_version_o+1'b1;
                    sample_code_o<=m3_pkg::DAC_MID;half_count_q<=0;ramp_div_count_q<=0;phase_q<=0;
                    config_accept_o<=1;
                end
            end else if(start_i) begin
                if(running_o) begin
                    error_event_o<=1;error_code_o<=m3_pkg::ERR_DAC_START_ACTIVE;error_status_o[2]<=1;
                end else if(!init_done_i) begin
                    error_event_o<=1;error_code_o<=m3_pkg::ERR_DAC_START_NOT_READY;error_status_o[3]<=1;
                    sample_code_o<=m3_pkg::DAC_MID;
                end else begin
                    running_o<=1;update_counter_o<=0;half_count_q<=0;ramp_div_count_q<=0;phase_q<=0;
                    case(active_mode_o)
                        m3_pkg::DAC_MODE_TWO_LEVEL:sample_code_o<=active_low_code_o;
                        m3_pkg::DAC_MODE_RAMP:sample_code_o<=active_ramp_min_q;
                        default:sample_code_o<=m3_pkg::DAC_MID;
                    endcase
                end
            end else if(running_o) begin
                update_counter_o<=update_counter_o+1'b1;
                case(active_mode_o)
                    m3_pkg::DAC_MODE_FIXED_MID:sample_code_o<=m3_pkg::DAC_MID;
                    m3_pkg::DAC_MODE_TWO_LEVEL:begin
                        if(half_count_q==active_half_period_q-1'b1) begin
                            half_count_q<=0;
                            sample_code_o<=(sample_code_o==active_low_code_o)?active_high_code_o:active_low_code_o;
                        end else half_count_q<=half_count_q+1'b1;
                    end
                    m3_pkg::DAC_MODE_RAMP:begin
                        if(ramp_div_count_q==active_ramp_divider_q-1'b1) begin
                            ramp_div_count_q<=0;
                            if(({1'b0,sample_code_o}+{1'b0,active_ramp_step_q})>{1'b0,active_ramp_max_q})
                                sample_code_o<=active_ramp_min_q;
                            else sample_code_o<=sample_code_o+active_ramp_step_q;
                        end else ramp_div_count_q<=ramp_div_count_q+1'b1;
                    end
                    m3_pkg::DAC_MODE_SINE_LUT:begin
                        sample_code_o<=sine_code;phase_q<=phase_q+active_phase_step_q;
                    end
                    default:begin running_o<=0;sample_code_o<=m3_pkg::DAC_MID;end
                endcase
            end else sample_code_o<=m3_pkg::DAC_MID;
        end
    end
endmodule
