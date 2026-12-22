// PCXT for SpecNext: reboot to flash slot 0, Artix-7.
// SPDX-License-Identifier: GPL-3.0-or-later
//
// A rising edge of start makes the FPGA load the core in flash slot 0, the
// same one it loads at power-on. The flash chip is a 256 Mbit part that takes
// 32-bit addresses. WBSTAR holds the start address without its low 8 bits.
//
// clk must be 20 MHz or less.
//
// This file is derived from flashboot_256.vhd of the ZX Spectrum Next Project
// <https://gitlab.com/SpectrumNext/ZX_Spectrum_Next_FPGA/tree/master/cores>
// Copyright 2022 Alvin Albrecht and Fabio Belavenuto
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

    localparam [2:0] LAST = 3'd7;

    reg [2:0] step = 3'd0;

    always @(posedge clk)
        if (state != LOAD)
            step <= 3'd0;
        else if (step != LAST)
            step <= step + 3'd1;

    reg [31:0] word;

    always @*
        case (step)
            3'd0:    word = 32'hFFFFFFFF;   // dummy, not written
            3'd1:    word = 32'hAA995566;   // sync
            3'd2:    word = 32'h20000000;   // no operation
            3'd3:    word = 32'h30020001;   // write WBSTAR
            3'd4:    word = 32'h00000000;   //   start address, slot 0
            3'd5:    word = 32'h30008001;   // write CMD
            3'd6:    word = 32'h0000000F;   //   IPROG
            default: word = 32'h20000000;   // no operation
        endcase

    wire idle = (step == 3'd0);

    // ICAP takes each byte with its bits in reverse order.
    wire [31:0] swapped;
    genvar i;
    generate
        for (i = 0; i < 8; i = i + 1) begin : swap
            assign swapped[i]      = word[7 - i];
            assign swapped[i + 8]  = word[15 - i];
            assign swapped[i + 16] = word[23 - i];
            assign swapped[i + 24] = word[31 - i];
        end
    endgenerate

    ICAPE2 #(
        .ICAP_WIDTH ("X32")
    ) icap (
        .CLK   (clk),
        .CSIB  (idle),        // active low
        .RDWRB (idle),        // 0 = write
        .I     (swapped),
        .O     ()
    );

endmodule

`default_nettype wire
