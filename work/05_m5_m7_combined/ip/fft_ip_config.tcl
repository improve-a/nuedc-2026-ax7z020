proc m5m7_create_fft_ip {module_name} {
    create_ip -name xfft -vendor xilinx.com -library ip -version 9.1 -module_name $module_name
    set_property -dict [list \
        CONFIG.transform_length {1024} \
        CONFIG.implementation_options {pipelined_streaming_io} \
        CONFIG.input_width {24} \
        CONFIG.phase_factor_width {24} \
        CONFIG.scaling_options {block_floating_point} \
        CONFIG.rounding_modes {convergent_rounding} \
        CONFIG.output_ordering {natural_order} \
        CONFIG.throttle_scheme {nonrealtime} \
        CONFIG.xk_index {false} \
        CONFIG.aresetn {true}] [get_ips $module_name]
}

