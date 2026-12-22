// PCXT for SpecNext: the CGA's 15 kHz picture with the shell's video signals.
// SPDX-License-Identifier: GPL-3.0-or-later
//
// The shell takes the colour, blanking and syncs at each clk_vga edge with
// ce_pix at 1. In every mode it gets 640 x 200 pixels of a 912 x 262 frame, one
// pixel every two clocks. A picture 320 wide has each pixel twice.
//
// The CGA works in groups of 16 clocks, and fetch rises in clock 1 of each
// group. In 640 x 200 graphics each pixel is right only in the even clocks, so
// ce_pix is 1 in those. The other modes hold their pixels for longer.
//
// The blanking changes in clock 1. The colour of the first character comes out
// in clock 6, or in clock 10 in Tandy 16-colour graphics. The blanking is
// delayed to match.

`default_nettype none

module pc_video (
    input  wire clk_vga,

    input  wire cga_fetch,
    input  wire cga_tandy_16,
    input  wire cga_hs,
    input  wire cga_vs_n,
    input  wire cga_hblank,
    input  wire cga_vblank,

    output reg  ce_pix,
    output reg  hsync,          // active high
    output reg  vsync,          // active high
    output wire hblank,
    output wire vblank
);

    reg       fetch_d = 1'b0;
    reg [8:0] hblank_d;         // bit n is n + 1 clocks late
    reg [8:0] vblank_d;
    reg       tandy_16;

    initial ce_pix = 1'b0;

    always @(posedge clk_vga) begin
        fetch_d  <= cga_fetch;
        ce_pix   <= (cga_fetch & ~fetch_d) | ~ce_pix;
        hsync    <= cga_hs;
        vsync    <= ~cga_vs_n;
        hblank_d <= {hblank_d[7:0], cga_hblank};
        vblank_d <= {vblank_d[7:0], cga_vblank};
        tandy_16 <= cga_tandy_16;
    end

    assign hblank = tandy_16 ? hblank_d[8] : hblank_d[4];
    assign vblank = tandy_16 ? vblank_d[8] : vblank_d[4];

endmodule

`default_nettype wire
