// PCXT for SpecNext: reboot to flash slot 0, Spartan-6.
// SPDX-License-Identifier: GPL-3.0-or-later
//
// A rising edge of start makes the FPGA load the core in flash slot 0, the
// same one it loads at power-on. The flash chip is a 128 Mbit part that takes
// 24-bit addresses, read with the quad output command 6Bh.
//
// clk must be 20 MHz or less, the limit of ICAP_SPARTAN6.
//
// This file is derived from flashboot.vhd of the ZX Spectrum Next Project
// <https://gitlab.com/SpectrumNext/ZX_Spectrum_Next_FPGA/tree/master/cores>
// Copyright 2020 Fabio Belavenuto and Alvin Albrecht
//
// The ZX Spectrum Next FPGA source code is free software: you can
// redistribute it and/or modify it under the terms of the GNU General
// Public License as published by the Free Software Foundation, either
// version 3 of the License, or (at your option) any later version.
//
// The ZX Spectrum Next FPGA source code is distributed in the hope
// that it will be useful, but WITHOUT ANY WARRANTY; without even the
// implied warranty of MERCHANTABILITY or FITNESS FOR A PARTICULAR
// PURPOSE.  See the GNU General Public License for more details.
//
// You should have received a copy of the GNU General Public License
// along with the ZX Spectrum Next FPGA source code.  If not, see
// <https://www.gnu.org/licenses/>.

`default_nettype none

module reboot (
    input wire clk,
    input wire reset,
    input wire start
);

    localparam [1:0] WAIT_LOW  = 2'd0;
    localparam [1:0] WAIT_HIGH = 2'd1;
    localparam [1:0] LOAD      = 2'd2;

    reg [1:0] state = WAIT_LOW;

    always @(posedge clk)
        if (reset)
            state <= WAIT_LOW;
        else
            case (state)
                WAIT_LOW:  if (!start) state <= WAIT_HIGH;
                WAIT_HIGH: if (start)  state <= LOAD;
                LOAD:      state <= LOAD;
                default:   state <= WAIT_LOW;
            endcase

    // The first word repeats until the start, and the last word repeats
    // until the FPGA reloads.

    localparam [3:0] LAST = 4'd13;

    reg [3:0] step = 4'd0;

    always @(posedge clk)
        if (state != LOAD)
            step <= 4'd0;
        else if (step != LAST)
            step <= step + 4'd1;

    reg [15:0] word;

    always @*
        case (step)
            4'd0:    word = 16'hFFFF;   // dummy, not written
            4'd1:    word = 16'hAA99;   // sync
            4'd2:    word = 16'h5566;   // sync
            4'd3:    word = 16'h30A1;   // write CMD
            4'd4:    word = 16'h0000;   //   null
            4'd5:    word = 16'h3261;   // write GENERAL_1
            4'd6:    word = 16'h0000;   //   start address 15:0
            4'd7:    word = 16'h3281;   // write GENERAL_2
            4'd8:    word = 16'h6B00;   //   read command, start address 23:16
            4'd9:    word = 16'h3301;   // write MODE
            4'd10:   word = 16'h3100;   //   bitstream over SPI x4
            4'd11:   word = 16'h30A1;   // write CMD
            4'd12:   word = 16'h000E;   //   IPROG
            default: word = 16'h2000;   // no operation
        endcase

    wire idle = (step == 4'd0);

    // ICAP takes each byte with its bits in reverse order.
    wire [15:0] swapped;
    genvar i;
    generate
        for (i = 0; i < 8; i = i + 1) begin : swap
            assign swapped[i]     = word[7 - i];
            assign swapped[i + 8] = word[15 - i];
        end
    endgenerate

    ICAP_SPARTAN6 icap (
        .CLK   (clk),
        .CE    (idle),        // active low
        .WRITE (idle),        // 0 = write
        .I     (swapped),
        .BUSY  (),
        .O     ()
    );

endmodule

`default_nettype wire
