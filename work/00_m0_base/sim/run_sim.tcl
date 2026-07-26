# Vivado 2019.1 batch Tcl. Requires environment variable M0_RUN_ID.
set run_id $::env(M0_RUN_ID)
if {$run_id eq ""} { error "M0_RUN_ID is required" }
set m0_root [file normalize [file join [file dirname [info script]] ..]]
set run_root [file join $m0_root build runs $run_id]
if {![file exists [file join $run_root .m0_generated_directory]]} { error "Unsafe or missing M0 run directory: $run_root" }

proc run_one_sim {name top pass_marker sources run_root} {
    set project_dir [file join $run_root sim $name]
    create_project -force $name $project_dir -part xc7z020clg400-2
    add_files -norecurse $sources
    set_property top $top [get_filesets sim_1]
    update_compile_order -fileset sim_1
    set_property xsim.simulate.runtime all [get_filesets sim_1]
    set xsim_dir [file join $project_dir ${name}.sim sim_1 behav xsim]
    set pass_file [file join $xsim_dir m0_test.pass]
    if {[file exists $pass_file]} { file delete -force $pass_file }
    launch_simulation -simset sim_1 -mode behavioral
    if {![file exists $pass_file]} { error "Simulation did not create PASS sentinel: $pass_file" }
    puts "SIM_SENTINEL_PASS marker=$pass_marker file=$pass_file"
}

set rtl [file join $m0_root rtl]
set ip  [file join $m0_root ip_src]
set sim [file join $m0_root sim]
if {![info exists ::env(M0_SIM_CASE)]} { error "M0_SIM_CASE is required (reset_sync, domain_support, or ctrl_regs)" }
switch -- $::env(M0_SIM_CASE) {
    reset_sync {
        run_one_sim reset_sync tb_reset_sync TB_RESET_SYNC_PASS [list \
            [file join $rtl reset_sync.sv] [file join $sim tb_reset_sync.sv]] $run_root
    }
    domain_support {
        run_one_sim domain_support tb_domain_support TB_DOMAIN_SUPPORT_PASS [list \
            [file join $rtl reset_sync.sv] [file join $rtl bit_sync.sv] \
            [file join $rtl domain_ready.sv] [file join $rtl m0_domain_support.sv] \
            [file join $sim tb_domain_support.sv]] $run_root
    }
    ctrl_regs {
        run_one_sim ctrl_regs tb_m0_ctrl_regs TB_M0_CTRL_REGS_PASS [list \
            [file join $ip m0_ctrl_regs_axi.sv] [file join $ip m0_ctrl_regs_v1_0.sv] \
            [file join $sim axi_lite_bfm.sv] [file join $sim tb_m0_ctrl_regs.sv]] $run_root
    }
    default { error "Unknown M0_SIM_CASE=$::env(M0_SIM_CASE)" }
}
puts "RTL_SIM_CASE_PASS $::env(M0_SIM_CASE)"
