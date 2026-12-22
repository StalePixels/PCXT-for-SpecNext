# PCXT for SpecNext: the ISE project of the KS1 (Issue 2) build.
# SPDX-License-Identifier: GPL-3.0-or-later
#
# build.tcl runs this file with the cost table and the source list, and checks
# what it leaves in build/ks1/. core.bit is there only when ISE finished.

set here [file normalize [file dirname [info script]]]
set top  [file normalize [file join $here .. ..]]
source [file join $here .. source_list.tcl]

set list_file [file join $top rtl files.txt]
if {[llength $argv] > 1} { set list_file [file normalize [lindex $argv 1]] }
read_source_list $list_file $top

set design  pcxt_next_ks1
set out_dir [file join $top build ks1]
set ise_dir [file join $out_dir ise]
file mkdir $ise_dir
cd $ise_dir

project new ks1.xise
project set family  Spartan6
project set device  xc6slx16
project set package ftg256
project set speed   -2
project set "Preferred Language" Verilog
if {[llength $includes] > 0} {
   project set "Verilog Include Directories" [join $includes "|"]
}

# The SRAM timing in ks1.ucf needs the registers in the pads. The first line
# makes XST copy a pad register that also feeds logic, and the second makes MAP
# move the registers.
project set "Pack I/O Registers into IOBs" "Yes"
project set "Pack I/O Registers/Latches into IOBs" "For Inputs and Outputs"

foreach f [concat $sources [list \
      [file join $top family spartan6 pc_clocks.v] \
      [file join $top family spartan6 reboot.v] \
      [file join $top boards reset_button.v] \
      [file join $here top_ks1.v] \
      [file join $here ks1.ucf]]] {
   xfile add $f
}

# XST looks for memory files in the project folder.
foreach f $data { file copy -force $f $ise_dir }

project set top $design

# The highest efforts that ISE has for this part.
project set "Optimization Effort" High -process "Synthesize - XST"
project set "Placer Effort Level" High -process "Map"
project set "Placer Extra Effort" "Continue on Impossible" -process "Map"
project set "Starting Placer Cost Table (1-100)" [lindex $argv 0] -process "Map"
project set "Place & Route Effort Level (Overall)" High
project set "Extra Effort (Highest PAR level only)" "Continue on Impossible"

process run "Generate Programming File"
set status [process get "Generate Programming File" status]
project close

foreach {from to} [list \
      $design.syr         synthesis.rpt \
      $design.bld         translate.rpt \
      ${design}_map.mrp   map.rpt \
      $design.par         place_route.rpt \
      $design.pad         pins.rpt \
      $design.twr         timing.rpt \
      $design.bgn         bitgen.rpt] {
   if {[file exists $from]} { file copy -force $from [file join $out_dir $to] }
}

# "warnings" is a finished run that printed warnings.
if {$status ne "up_to_date" && $status ne "warnings"} {
   puts "ks1 build failed: Generate Programming File is $status"
   exit 1
}
file copy -force $design.bit [file join $out_dir core.bit]
puts "bitstream: [file join $out_dir core.bit]"
exit 0
