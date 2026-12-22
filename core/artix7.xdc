# PCXT for SpecNext: the PC's own timing on the KS2 (Issue 4) and the KS3
# (Issue 5). The shell has the pins and the clocks.
#
# The display address leaves its clk_vga registers with the fetch signal. The
# arbiter samples the fetch signal on the next clk_100 edge, 5 ns later at the
# closest, and the shell's SRAM port loads the address one edge after that. The
# address therefore has 15 ns.
set clk_vga     [get_clocks -of_objects [get_pins clocks/pll/CLKOUT0]]
set sram_a_regs [get_cells -hierarchical -regexp -filter {NAME =~ {.*sram/(gen_\w+\.)?pin_(a|ce_n)_reg.*}}]
set_max_delay -from $clk_vga -to $sram_a_regs 15.000
