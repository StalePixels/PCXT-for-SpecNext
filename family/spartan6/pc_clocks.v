// PCXT for SpecNext: clocks for Spartan-6.
// SPDX-License-Identifier: GPL-3.0-or-later
//
// One PLL makes every clock from the 50 MHz board clock, with its VCO at
// 400 MHz. Because one PLL makes them, the edges of clk_100, clk_50 and
// clk_vga keep a fixed relation, and the tool times the paths between them.
//
//   clk_100   400 / 4   100 MHz
//   clk_50    400 / 8    50 MHz
//   clk_vga   400 / 14   28.571 MHz
//   clk_icap  400 / 25   16 MHz. ICAP_SPARTAN6 needs 20 MHz or less.
//   clk_dac   not made: this family's board has no video DAC clock

`default_nettype none

module pc_clocks (
    input  wire clk_50_i,
    output wire clk_100,
    output wire clk_50,
    output wire clk_vga,
    output wire clk_icap,
    output wire clk_dac,
    output wire locked
);

    wire clk_in;
    wire fb_pll;
    wire fb_buf;
    wire pll_100;
    wire pll_50;
    wire pll_vga;
    wire pll_icap;

    assign clk_dac = 1'b0;

    IBUFG in_buf (.I(clk_50_i), .O(clk_in));

    PLL_BASE #(
        .BANDWIDTH          ("OPTIMIZED"),
        .CLK_FEEDBACK       ("CLKFBOUT"),
        .COMPENSATION       ("SYSTEM_SYNCHRONOUS"),
        .CLKIN_PERIOD       (20.0),
        .REF_JITTER         (0.010),
        .DIVCLK_DIVIDE      (1),
        .CLKFBOUT_MULT      (8),
        .CLKFBOUT_PHASE     (0.0),
        .CLKOUT0_DIVIDE     (4),
        .CLKOUT0_PHASE      (0.0),
        .CLKOUT0_DUTY_CYCLE (0.5),
        .CLKOUT1_DIVIDE     (8),
        .CLKOUT1_PHASE      (0.0),
        .CLKOUT1_DUTY_CYCLE (0.5),
        .CLKOUT2_DIVIDE     (14),
        .CLKOUT2_PHASE      (0.0),
        .CLKOUT2_DUTY_CYCLE (0.5),
        .CLKOUT3_DIVIDE     (25),
        .CLKOUT3_PHASE      (0.0),
        .CLKOUT3_DUTY_CYCLE (0.5)
    ) pll (
        .CLKIN    (clk_in),
        .CLKFBIN  (fb_buf),
        .RST      (1'b0),
        .CLKFBOUT (fb_pll),
        .CLKOUT0  (pll_100),
        .CLKOUT1  (pll_50),
        .CLKOUT2  (pll_vga),
        .CLKOUT3  (pll_icap),
        .CLKOUT4  (),
        .CLKOUT5  (),
        .LOCKED   (locked)
    );

    BUFG fb_bufg   (.I(fb_pll),   .O(fb_buf));
    BUFG buf_100   (.I(pll_100),  .O(clk_100));
    BUFG buf_50    (.I(pll_50),   .O(clk_50));
    BUFG buf_vga   (.I(pll_vga),  .O(clk_vga));
    BUFG buf_icap  (.I(pll_icap), .O(clk_icap));

endmodule

`default_nettype wire
