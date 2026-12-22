// PCXT for SpecNext: three upstream ROMs, each in 18 Kbit block RAM.
// SPDX-License-Identifier: GPL-3.0-or-later
//
// On a Spartan-6 the start-up contents of a 9 Kbit block RAM are not defined
// (Xilinx XCN11014). ISE uses 9 Kbit block RAMs for ROMs that fit in them. The
// ROMs here hold their contents two or four times, which is too large for that.
// Every copy is the same, so the upper address bits can have any value. They
// repeat the lower ones, because ISE makes a ROM small again when they are
// constant. The modules have the names and the timing of the upstream ones:
//
//   jtopl_exprom, jtopl_logsin    tables of AdLib (JTOPL, GPL-3.0, Jose Tejada)
//   LDST_KFMMC_SPI2IDE_ROM        program of the SD card controller (KFMMC, MIT
//                                 licence, Copyright (c) 2021 kitune-san)
//
// rtl/roms_18k/make.py writes the contents from the upstream files.

`default_nettype none

module jtopl_exprom (
    input  wire [7:0]  addr,
    input  wire        clk,
    input  wire        cen,
    output reg  [9:0]  exp
);

    reg [9:0] rom [0:1023];
    initial $readmemh("exprom.hex", rom);

    always @(posedge clk)
        if (cen)
            exp <= rom[{addr[1:0], addr}];

endmodule

module jtopl_logsin (
    input  wire        clk,
    input  wire        cen,
    input  wire [7:0]  addr,
    output reg  [11:0] logsin
);

    reg [11:0] rom [0:1023];
    initial $readmemh("logsin.hex", rom);

    always @(posedge clk)
        if (cen)
            logsin <= rom[{addr[1:0], addr}];

endmodule

module LDST_KFMMC_SPI2IDE_ROM (
    input  wire        clock,
    input  wire [10:0] address,
    output wire [12:0] data_out
);

    // One 18 Kbit block RAM holds 2048 words of 9 bits, and another one the
    // other bits. Bit 12 is always 0.
    reg [8:0] rom_low  [0:2047];
    reg [2:0] rom_high [0:4095];
    reg [8:0] low;
    reg [2:0] high;
    initial $readmemh("spi2ide_low.hex", rom_low);
    initial $readmemh("spi2ide_high.hex", rom_high);

    always @(posedge clock) begin
        low  <= rom_low[address];
        high <= rom_high[{address[0], address}];
    end

    assign data_out = {1'b0, high, low};

endmodule

`default_nettype wire
