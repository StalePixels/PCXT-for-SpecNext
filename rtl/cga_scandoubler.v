// PCXT for SpecNext: takes the place of the upstream CGA's scan doubler. The
// shell doubles the lines, so this one has no line buffers.
// SPDX-License-Identifier: GPL-3.0-or-later

`default_nettype none

module cga_scandoubler (
    input  wire       clk,
    input  wire       line_reset,
    input  wire [3:0] video,
    output wire       dbl_hsync,
    output wire [3:0] dbl_video
);

    assign dbl_hsync = 1'b0;
    assign dbl_video = 4'd0;

endmodule

`default_nettype wire
