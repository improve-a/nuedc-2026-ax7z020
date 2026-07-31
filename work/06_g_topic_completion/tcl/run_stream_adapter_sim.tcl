set g [file normalize [file join [file dirname [info script]] ..]]
set out [file join $g generated sim_stream]
file delete -force $out
file mkdir $out
cd $out
set files [list \
    [file join $g rtl g_fir_input_adapter.sv] \
    [file join $g rtl g_fir_output_fanout.sv] \
    [file join $g rtl g_fft_config_gate.sv] \
    [file join $g rtl g_fft_output_packer.sv] \
    [file join $g tb tb_g_stream_adapters.sv]]
exec xvlog -sv {*}$files
exec xelab tb_g_stream_adapters -s tb_g_stream_adapters_sim
set result [exec xsim tb_g_stream_adapters_sim -runall]
puts $result
if {[string first {G_STREAM_ADAPTERS_PASS} $result] < 0} {error {stream adapter pass sentinel missing}}
puts {G_STREAM_ADAPTER_SIM_PASS}
