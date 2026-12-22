// PCXT for SpecNext: VGA output through the ADV7125 DAC of KS3.
// SPDX-License-Identifier: GPL-3.0-or-later
//
// The scheme is that of shell_top_issue5.vhd in the StalePixels FPGA
// Framework (GPL-3.0-or-later), which follows zxnext_top_issue5.vhd of the ZX
// Spectrum Next Project
// <https://gitlab.com/SpectrumNext/ZX_Spectrum_Next_FPGA/tree/master/cores>.
//
// The DAC takes 8 bits per colour. Each colour pin carries two of them per
// clock: bit N after the rising edge and bit N+4 after the falling edge.
// dac_clk_n clocks the low four bits into a latch on the board, and dac_clk
// clocks the DAC. The colour outputs run on clk_dac, which is clk_vga 3 ns
// late, for the hold time of the DAC.
//
// The DAC delays colour by one clock, so the syncs pass one more register.

`default_nettype none

module vga_dac (
    input  wire       clk_vga,
    input  wire       clk_dac,
    // From the PC, registered on clk_vga
    input  wire [5:0] r,
    input  wire [5:0] g,
    input  wire [5:0] b,
    input  wire       hs,
    input  wire       vs,
    // Pins
    output wire [3:0] dac_r,
    output wire [3:0] dac_g,
    output wire [3:0] dac_b,
    output wire       dac_hs,
    output wire       dac_vs,
    output wire       dac_clk,
    output wire       dac_clk_n
);

    reg hs_d = 1'b1;
    reg vs_d = 1'b1;

    always @(posedge clk_vga) begin
        hs_d <= hs;
        vs_d <= vs;
    end

    // Eight bits per colour, the top two repeated below the six. The falling
    // edge is about half a clock before the outputs on clk_dac read them.
    reg [23:0] rgb = 24'd0;

    always @(negedge clk_vga)
        rgb <= {r, r[5:4], g, g[5:4], b, b[5:4]};

    wire [11:0] low  = {rgb[19:16], rgb[11:8],  rgb[3:0]};
    wire [11:0] high = {rgb[23:20], rgb[15:12], rgb[7:4]};
    wire [11:0] pins;

    assign {dac_r, dac_g, dac_b} = pins;

    genvar i;
    generate
        for (i = 0; i < 12; i = i + 1) begin : colour
            ODDR #(.DDR_CLK_EDGE("SAME_EDGE"), .INIT(1'b0), .SRTYPE("SYNC")) out (
                .Q(pins[i]), .C(clk_dac), .CE(1'b1),
                .D1(low[i]), .D2(high[i]), .R(1'b0), .S(1'b0));
        end
    endgenerate

    ODDR #(.DDR_CLK_EDGE("SAME_EDGE"), .INIT(1'b1), .SRTYPE("SYNC")) hs_out (
        .Q(dac_hs), .C(clk_vga), .CE(1'b1),
        .D1(hs_d), .D2(hs_d), .R(1'b0), .S(1'b0));

    ODDR #(.DDR_CLK_EDGE("SAME_EDGE"), .INIT(1'b1), .SRTYPE("SYNC")) vs_out (
        .Q(dac_vs), .C(clk_vga), .CE(1'b1),
        .D1(vs_d), .D2(vs_d), .R(1'b0), .S(1'b0));

    ODDR #(.DDR_CLK_EDGE("SAME_EDGE"), .INIT(1'b1), .SRTYPE("SYNC")) clk_out (
        .Q(dac_clk), .C(clk_vga), .CE(1'b1),
        .D1(1'b1), .D2(1'b0), .R(1'b0), .S(1'b0));

    ODDR #(.DDR_CLK_EDGE("SAME_EDGE"), .INIT(1'b1), .SRTYPE("SYNC")) clk_n_out (
        .Q(dac_clk_n), .C(clk_vga), .CE(1'b1),
        .D1(1'b0), .D2(1'b1), .R(1'b0), .S(1'b0));

endmodule

`default_nettype wire
