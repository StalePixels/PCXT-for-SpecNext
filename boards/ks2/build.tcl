# PCXT for SpecNext: KS2 (Issue 4) build, Vivado 2022.2.
# SPDX-License-Identifier: GPL-3.0-or-later
#
#   vivado -mode batch -source boards/ks2/build.tcl [-tclargs source-list]
#
# The source list is rtl/files.txt unless another is given.

set board        ks2
set part         xc7a15tcsg324-1
set bit_name     core2.bit
set family_files {pc_clocks.v reboot.v}
source [file join [file dirname [info script]] .. vivado_build.tcl]
