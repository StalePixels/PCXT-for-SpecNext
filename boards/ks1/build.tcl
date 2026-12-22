# PCXT for SpecNext: KS1 (Issue 2) build, ISE 14.7.
# SPDX-License-Identifier: GPL-3.0-or-later
#
#   xtclsh boards/ks1/build.tcl [-t cost-table] [source-list]
#
# The source list is rtl/files.txt unless another is given. The cost table is
# the start point of the placer, 1 to 100, and 1 unless another is given. When
# timing is not met, another cost table can give a placement that meets it.
#
# Makes the project build/ks1/ise/ks1.xise, runs it to a bitstream, and puts
# core.bit and the reports in build/ks1/. The project stays there and opens in
# ISE Project Navigator. The build fails when a timing constraint is not met.

set here    [file normalize [file dirname [info script]]]
set out_dir [file normalize [file join $here .. .. build ks1]]

set cost_table 1
if {[lindex $argv 0] eq "-t"} {
   set cost_table [lindex $argv 1]
   set argv [lrange $argv 2 end]
}
if {![string is integer -strict $cost_table] || $cost_table < 1 || $cost_table > 100} {
   puts "the cost table must be a number from 1 to 100"
   exit 2
}

file delete -force $out_dir

# xtclsh can crash when it exits after a project run, with all of its output
# complete. The project therefore has a process of its own, and the files that
# it leaves decide the result, not its exit code.
set command [concat [list exec [info nameofexecutable] \
      [file join $here project.tcl] $cost_table] $argv [list >@stdout 2>@stderr]]
if {[catch $command message]} { puts "ISE process: $message" }

if {![file exists [file join $out_dir core.bit]]} {
   puts "ks1 build failed: no bitstream"
   exit 1
}
set handle [open [file join $out_dir place_route.rpt] r]
set report [read $handle]
close $handle
if {![string match "*All constraints were met.*" $report]} {
   puts "ks1 timing not met: see [file join $out_dir timing.rpt]"
   exit 1
}
exit 0
