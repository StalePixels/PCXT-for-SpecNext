// PCXT for SpecNext: build options, the same for every board.
// SPDX-License-Identifier: GPL-3.0-or-later
//
// Included inside pcxt_system and PERIPHERALS.

// ROM images, loaded into block RAM when the FPGA is configured
`define ROM_BIOS   "pcxt31.hex"      // 8 KB at FE000h
`define XTIDE_BIOS "xtide_boot.hex"  // XTIDE BIOS and boot ROM, 16 KB at EC000h

// Let the PC write to the ROM areas
// `define BIOS_WRITABLE

// Sound and mouse. Each one can be left out on its own.
`define SOUND_ADLIB
`define SOUND_TANDY
`define MOUSE_COM1

// Refuse every IDE command that writes to the SD card
// `define SD_WRITE_BLOCK

localparam
    VIDEO_OPTION = 1'b1,    // start in 0: 15 kHz RGB, 1: 31 kHz VGA
    TURBO_MODE   = 1'b0;    // start with turbo 0: off, 1: on

// Where the Next firmware leaves its settings: the PAGE,OFFSET of the
// config= line in core.cfg. The byte address is PAGE * 16384 + OFFSET, and it
// must be a multiple of 64.
localparam [20:0]
    SETTINGS_ADDR = {7'd31, 14'd0};
