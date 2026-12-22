# PCXT for SpecNext: reads the shared source list, for the ISE and the Vivado
# builds.
# SPDX-License-Identifier: GPL-3.0-or-later
#
# read_source_list <list> <top> sets three variables in the caller:
#
#   sources    HDL files to compile
#   data       files that $readmemh and $readmemb load, after a [data] line
#   includes   include folders, after an [include] line
#
# The list has one path per line, from the top of the repository. A # starts a
# comment.

proc read_source_list {list_file top} {
   upvar 1 sources sources data data includes includes
   set sources  {}
   set data     {}
   set includes {}
   set section  sources

   set handle [open $list_file r]
   set text [read $handle]
   close $handle

   foreach line [split $text "\n"] {
      regsub {#.*$} $line {} line
      set line [string trim $line]
      if {$line eq ""} { continue }
      if {$line eq "\[data\]"}    { set section data;     continue }
      if {$line eq "\[include\]"} { set section includes; continue }
      set path [file normalize [file join $top $line]]
      if {![file exists $path]} { error "$list_file: no such file: $line" }
      lappend $section $path
   }
}
