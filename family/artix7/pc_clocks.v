// PCXT for SpecNext: clocks for Artix-7.
// SPDX-License-Identifier: GPL-3.0-or-later
//
// One MMCM makes every clock from the 50 MHz board clock, with its VCO at
// 1000 MHz. Because one MMCM makes them, the edges of clk_100, clk_50 and
// clk_vga keep a fixed relation, and the tool times the paths between them.
//
//   clk_100   1000 / 10  100 MHz
//   clk_50    1000 / 20   50 MHz
//   clk_vga   1000 / 35   28.571 MHz
//   clk_icap  1000 / 64   15.625 MHz. The reboot logic needs 20 MHz or less.
//   clk_dac   1000 / 35   28.571 MHz, 3 ns after clk_vga, for the KS3 video
//                         DAC. The phase step is 45 / 35 degrees, and 24
//                         steps are 30.857 degrees, 3 ns.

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
    wire fb_mmcm;
    wire fb_buf;
    wire mmcm_100;
    wire mmcm_50;
    wire mmcm_vga;
    wire mmcm_icap;
    wire mmcm_dac;

    IBUF in_buf (.I(clk_50_i), .O(clk_in));

    MMCME2_BASE #(
        .BANDWIDTH          ("OPTIMIZED"),
        .CLKIN1_PERIOD      (20.000),
        .REF_JITTER1        (0.010),
        .STARTUP_WAIT       ("FALSE"),
        .DIVCLK_DIVIDE      (1),
        .CLKFBOUT_MULT_F    (20.000),
        .CLKFBOUT_PHASE     (0.000),
        .CLKOUT0_DIVIDE_F   (10.000),
        .CLKOUT0_PHASE      (0.000),
        .CLKOUT0_DUTY_CYCLE (0.500),
        .CLKOUT1_DIVIDE     (20),
        .CLKOUT1_PHASE      (0.000),
        .CLKOUT1_DUTY_CYCLE (0.500),
        .CLKOUT2_DIVIDE     (35),
        .CLKOUT2_PHASE      (0.000),
        .CLKOUT2_DUTY_CYCLE (0.500),
        .CLKOUT3_DIVIDE     (64),
        .CLKOUT3_PHASE      (0.000),
        .CLKOUT3_DUTY_CYCLE (0.500),
        .CLKOUT4_DIVIDE     (35),
        .CLKOUT4_PHASE      (30.857),
        .CLKOUT4_DUTY_CYCLE (0.500)
    ) mmcm (
        .CLKIN1    (clk_in),
        .CLKFBIN   (fb_buf),
        .RST       (1'b0),
        .PWRDWN    (1'b0),
        .CLKFBOUT  (fb_mmcm),
        .CLKFBOUTB (),
        .CLKOUT0   (mmcm_100),
        .CLKOUT0B  (),
        .CLKOUT1   (mmcm_50),
        .CLKOUT1B  (),
        .CLKOUT2   (mmcm_vga),
        .CLKOUT2B  (),
        .CLKOUT3   (mmcm_icap),
        .CLKOUT3B  (),
        .CLKOUT4   (mmcm_dac),
        .CLKOUT5   (),
        .CLKOUT6   (),
        .LOCKED    (locked)
    );

    BUFG fb_bufg  (.I(fb_mmcm),   .O(fb_buf));
    BUFG buf_100  (.I(mmcm_100),  .O(clk_100));
    BUFG buf_50   (.I(mmcm_50),   .O(clk_50));
    BUFG buf_vga  (.I(mmcm_vga),  .O(clk_vga));
    BUFG buf_icap (.I(mmcm_icap), .O(clk_icap));
    BUFG buf_dac  (.I(mmcm_dac),  .O(clk_dac));

endmodule

`default_nettype wire
