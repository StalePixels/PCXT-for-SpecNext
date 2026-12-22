// PCXT for SpecNext: build options, the same for every board.
// SPDX-License-Identifier: GPL-3.0-or-later
//
// Included inside pc_core and the modules below it.

// Sound and mouse. Each one can be left out on its own.
`define SOUND_ADLIB
`define SOUND_TANDY
`define MOUSE_COM1

// Refuse every IDE command that writes to the SD card
// `define SD_WRITE_BLOCK

localparam
    TURBO_MODE   = 1'b0;    // start with turbo 0: off, 1: on
