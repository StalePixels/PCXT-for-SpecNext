# PCXT for SpecNext: KS3 (Issue 5) build, Vivado 2022.2.
# SPDX-License-Identifier: GPL-3.0-or-later
#
#   vivado -mode batch -source boards/ks3/build.tcl [-tclargs source-list]
#
# The source list is rtl/files.txt unless another is given.

set board        ks3
set part         xc7a35tcsg324-2
set bit_name     core3.bit
set family_files {pc_clocks.v reboot.v vga_dac.v}
source [file join [file dirname [info script]] .. vivado_build.tcl]
