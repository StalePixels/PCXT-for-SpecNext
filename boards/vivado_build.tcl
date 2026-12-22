# PCXT for SpecNext: the common part of the KS2 and KS3 builds.
# SPDX-License-Identifier: GPL-3.0-or-later
#
# boards/ks2/build.tcl and boards/ks3/build.tcl set board, part, bit_name and
# family_files, then source this file.
#
# Makes the project build/<board>/vivado/<board>.xpr, runs it to a bitstream,
# and puts the bitstream and the reports in build/<board>/. The project stays
# there and opens in the Vivado GUI. The build fails when timing is not met.

set top [file normalize [file join [file dirname [info script]] ..]]
source [file join $top boards source_list.tcl]

set list_file [file join $top rtl files.txt]
if {[llength $argv] > 0} { set list_file [file normalize [lindex $argv 0]] }
read_source_list $list_file $top

set design  pcxt_next_$board
set out_dir [file join $top build $board]
file delete -force $out_dir
file mkdir $out_dir

create_project $board [file join $out_dir vivado] -part $part
set_property target_language Verilog [current_project]

# The source list is in compile order. Vivado's own order would let the
# `default_nettype none of one upstream file reach files that need the default.
set_property source_mgmt_mode None [current_project]

# Synth 8-7080 reports that the design is too small for parallel synthesis. It
# is about synthesis run time, not about the design.
set_msg_config -id {Synth 8-7080} -new_severity INFO

# Synth 8-3917 reports each output port at a constant level. For the pins that
# the board tops hold at a fixed level on purpose, it becomes a note.
foreach port {audioint_o bus_ esp_ flash_ joyp7_o joysel_o mic_port_o
              sd_cs1_n_o {ram_addr_o[20]}} {
   set_msg_config -id {Synth 8-3917} -string "{has port $port}" -new_severity INFO
}

# Synth 8-4446 reports an instance with no output in use. The reboot module has
# no output, and its ICAPE2 has none that it needs.
set_msg_config -id {Synth 8-4446} -string "{top_$board.v}" -new_severity INFO
set_msg_config -id {Synth 8-4446} -string {{artix7/reboot.v}} -new_severity INFO

# Designutils 20-1567 reports each hold exception in the pin file. Synthesis
# does no hold analysis, and implementation reads the exception.
set_msg_config -id {Designutils 20-1567} -string {{-hold}} -new_severity INFO

set files $sources
foreach f $family_files { lappend files [file join $top family artix7 $f] }
lappend files [file join $top boards reset_button.v]
lappend files [file join $top boards $board top_$board.v]
add_files $files
if {[llength $data] > 0} {
   add_files $data
   set_property file_type {Memory File} [get_files $data]
}
if {[llength $includes] > 0} {
   set_property include_dirs $includes [current_fileset]
}
add_files -fileset constrs_1 [file join $top boards $board $board.xdc]
set_property top $design [current_fileset]

launch_runs impl_1 -to_step write_bitstream -jobs 4
wait_on_run impl_1

set synth_dir [get_property DIRECTORY [get_runs synth_1]]
set impl_dir  [get_property DIRECTORY [get_runs impl_1]]
foreach {from to} [list \
      [file join $synth_dir runme.log] synthesis.log \
      [file join $impl_dir runme.log]  implementation.log] {
   if {[file exists $from]} { file copy -force $from [file join $out_dir $to] }
}
if {[get_property PROGRESS [get_runs impl_1]] ne "100%"} {
   error "$board build failed: [get_property STATUS [get_runs impl_1]]"
}
file copy -force [file join $impl_dir $design.bit] [file join $out_dir $bit_name]
puts "bitstream: [file join $out_dir $bit_name]"

open_run impl_1
report_utilization    -file [file join $out_dir utilization.rpt]
report_io             -file [file join $out_dir pins.rpt]
report_drc            -file [file join $out_dir drc.rpt]
report_methodology    -file [file join $out_dir methodology.rpt]
report_cdc -details   -file [file join $out_dir cdc.rpt]
report_timing_summary -max_paths 10 -report_unconstrained \
                      -file [file join $out_dir timing.rpt]

set wns [get_property STATS.WNS [get_runs impl_1]]
set whs [get_property STATS.WHS [get_runs impl_1]]
puts "worst setup slack $wns ns, worst hold slack $whs ns"
close_project
if {$wns < 0 || $whs < 0} {
   error "$board timing not met: see [file join $out_dir timing.rpt]"
}
