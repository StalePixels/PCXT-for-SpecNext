// PCXT for SpecNext: the PC's keyboard port, on the key events of the shell.
// SPDX-License-Identifier: GPL-3.0-or-later
//
// The code table is the one of KFPS2KB_direct.v in PCXT for Spartan-6
// (KFPC-XT, MIT licence, Copyright (c) 2021 kitune-san; Peripherals.v has the
// licence text).
//
// key_event has the format of MiSTer's ps2_key: bit 10 changes at each event,
// bit 9 is 1 for a key that goes down, bit 8 is 1 for an E0 key, and bits 7:0
// are the set 2 code. The PC gets set 1 codes, one interrupt for each byte:
//
//   key down   code            E0 key down   E0, code
//   key up     code + 80h      E0 key up     E0, code + 80h
//
// The shell sends one event when a key goes down and one when it goes up, so
// the key repeat is made here: the last key that went down repeats after
// 0.5 s, 12 times a second, until it goes up or another key goes down.
//
// The shell can put events of Shift, Ctrl or Alt around a key, all in a few
// clocks. The queue has room for 63 events. When 48 wait, it takes no more keys
// that go down, so that there is always room for the ones that go up, and no
// key sticks. Each byte comes at least 1.3 ms after the PC has taken the one
// before it, about the time that a real keyboard needs.
//
// A Shift, Ctrl or Alt that goes down does not stop the repeat of another key.
//
// F12 changes the speed of the CPU when it goes up. The PC never sees it.

`default_nettype none

module pc_keyboard (
    input  wire        clock,           // 50 MHz
    input  wire        reset,
    input  wire        reset_keybord,   // the keyboard restarts and answers AAh
    input  wire        enable,          // 0: the PC holds the keyboard clock low
    input  wire        clear_keycode,
    input  wire [10:0] key_event,
    output reg         irq,
    output reg  [7:0]  keycode,
    output reg         turbo_mode
);

`include "config.vh"

    localparam [7:0] F12 = 8'h07;

    // Repeat times in ticks of 65536 clocks, 1.31 ms
    localparam [8:0] REPEAT_FIRST = 9'd381,     // 0.5 s
                     REPEAT_NEXT  = 9'd64;      // 84 ms

    function [6:0] set_1;
        input [6:0] code;
        case (code)
            7'h00: set_1 = 7'h7f; 7'h01: set_1 = 7'h43; 7'h02: set_1 = 7'h41; 7'h03: set_1 = 7'h3f;
            7'h04: set_1 = 7'h3d; 7'h05: set_1 = 7'h3b; 7'h06: set_1 = 7'h3c; 7'h07: set_1 = 7'h58;
            7'h08: set_1 = 7'h64; 7'h09: set_1 = 7'h44; 7'h0a: set_1 = 7'h42; 7'h0b: set_1 = 7'h40;
            7'h0c: set_1 = 7'h3e; 7'h0d: set_1 = 7'h0f; 7'h0e: set_1 = 7'h29; 7'h0f: set_1 = 7'h59;
            7'h10: set_1 = 7'h65; 7'h11: set_1 = 7'h38; 7'h12: set_1 = 7'h2a; 7'h13: set_1 = 7'h70;
            7'h14: set_1 = 7'h1d; 7'h15: set_1 = 7'h10; 7'h16: set_1 = 7'h02; 7'h17: set_1 = 7'h5a;
            7'h18: set_1 = 7'h66; 7'h19: set_1 = 7'h71; 7'h1a: set_1 = 7'h2c; 7'h1b: set_1 = 7'h1f;
            7'h1c: set_1 = 7'h1e; 7'h1d: set_1 = 7'h11; 7'h1e: set_1 = 7'h03; 7'h1f: set_1 = 7'h5b;
            7'h20: set_1 = 7'h67; 7'h21: set_1 = 7'h2e; 7'h22: set_1 = 7'h2d; 7'h23: set_1 = 7'h20;
            7'h24: set_1 = 7'h12; 7'h25: set_1 = 7'h05; 7'h26: set_1 = 7'h04; 7'h27: set_1 = 7'h5c;
            7'h28: set_1 = 7'h68; 7'h29: set_1 = 7'h39; 7'h2a: set_1 = 7'h2f; 7'h2b: set_1 = 7'h21;
            7'h2c: set_1 = 7'h14; 7'h2d: set_1 = 7'h13; 7'h2e: set_1 = 7'h06; 7'h2f: set_1 = 7'h5d;
            7'h30: set_1 = 7'h69; 7'h31: set_1 = 7'h31; 7'h32: set_1 = 7'h30; 7'h33: set_1 = 7'h23;
            7'h34: set_1 = 7'h22; 7'h35: set_1 = 7'h15; 7'h36: set_1 = 7'h07; 7'h37: set_1 = 7'h5e;
            7'h38: set_1 = 7'h6a; 7'h39: set_1 = 7'h72; 7'h3a: set_1 = 7'h32; 7'h3b: set_1 = 7'h24;
            7'h3c: set_1 = 7'h16; 7'h3d: set_1 = 7'h08; 7'h3e: set_1 = 7'h09; 7'h3f: set_1 = 7'h5f;
            7'h40: set_1 = 7'h6b; 7'h41: set_1 = 7'h33; 7'h42: set_1 = 7'h25; 7'h43: set_1 = 7'h17;
            7'h44: set_1 = 7'h18; 7'h45: set_1 = 7'h0b; 7'h46: set_1 = 7'h0a; 7'h47: set_1 = 7'h60;
            7'h48: set_1 = 7'h6c; 7'h49: set_1 = 7'h34; 7'h4a: set_1 = 7'h35; 7'h4b: set_1 = 7'h26;
            7'h4c: set_1 = 7'h27; 7'h4d: set_1 = 7'h19; 7'h4e: set_1 = 7'h0c; 7'h4f: set_1 = 7'h61;
            7'h50: set_1 = 7'h6d; 7'h51: set_1 = 7'h7d; 7'h52: set_1 = 7'h28; 7'h53: set_1 = 7'h74;
            7'h54: set_1 = 7'h1a; 7'h55: set_1 = 7'h0d; 7'h56: set_1 = 7'h62; 7'h57: set_1 = 7'h6e;
            7'h58: set_1 = 7'h3a; 7'h59: set_1 = 7'h36; 7'h5a: set_1 = 7'h1c; 7'h5b: set_1 = 7'h1b;
            7'h5c: set_1 = 7'h75; 7'h5d: set_1 = 7'h2b; 7'h5e: set_1 = 7'h63; 7'h5f: set_1 = 7'h76;
            7'h60: set_1 = 7'h55; 7'h61: set_1 = 7'h56; 7'h62: set_1 = 7'h77; 7'h63: set_1 = 7'h78;
            7'h64: set_1 = 7'h79; 7'h65: set_1 = 7'h7a; 7'h66: set_1 = 7'h0e; 7'h67: set_1 = 7'h7b;
            7'h68: set_1 = 7'h7c; 7'h69: set_1 = 7'h4f; 7'h6a: set_1 = 7'h7d; 7'h6b: set_1 = 7'h4b;
            7'h6c: set_1 = 7'h47; 7'h6d: set_1 = 7'h7e; 7'h6e: set_1 = 7'h7f; 7'h6f: set_1 = 7'h6f;
            7'h70: set_1 = 7'h52; 7'h71: set_1 = 7'h53; 7'h72: set_1 = 7'h50; 7'h73: set_1 = 7'h4c;
            7'h74: set_1 = 7'h4d; 7'h75: set_1 = 7'h48; 7'h76: set_1 = 7'h01; 7'h77: set_1 = 7'h45;
            7'h78: set_1 = 7'h57; 7'h79: set_1 = 7'h4e; 7'h7a: set_1 = 7'h51; 7'h7b: set_1 = 7'h4a;
            7'h7c: set_1 = 7'h37; 7'h7d: set_1 = 7'h49; 7'h7e: set_1 = 7'h46; 7'h7f: set_1 = 7'h54;
        endcase
    endfunction

    // ---- Queue -----------------------------------------------------------

    reg  [9:0] queue [0:63];
    reg  [5:0] wr = 6'd0;
    reg  [5:0] rd = 6'd0;
    reg        toggle = 1'b0;
    wire [9:0] head  = queue[rd];
    wire       empty = (rd == wr);
    wire [5:0] used  = wr - rd;
    wire       room  = (used[5:4] != 2'b11) || (!key_event[9] && used != 6'd63);
    wire       store = (key_event[10] != toggle) && room;

    always @(posedge clock)
        if (store)
            queue[wr] <= key_event[9:0];

    always @(posedge clock) begin
        toggle <= key_event[10];
        if (reset)
            wr <= 6'd0;
        else if (store)
            wr <= wr + 6'd1;
    end

    // ---- Repeat ----------------------------------------------------------

    reg  [15:0] prescale = 16'd0;
    reg         tick     = 1'b0;
    always @(posedge clock)
        {tick, prescale} <= {1'b0, prescale} + 17'd1;

    reg         held;               // held_key is down
    reg  [8:0]  held_key;
    reg  [8:0]  repeat_ticks;       // until the next repeat
    wire        repeat_due = held && (repeat_ticks == 9'd0);

    // ---- Bytes to the PC -------------------------------------------------

    // What goes out next: an event, or else the key that repeats. The byte after
    // an E0 comes from where the E0 came from.
    reg        e0_sent;
    reg        e0_queue;
    wire       from_queue = e0_sent ? e0_queue : !empty;
    wire [9:0] key    = from_queue ? head : {1'b1, held_key};
    wire       is_modifier = (key[7:0] == 8'h12) || (key[8:0] == 9'h059) ||
                             (key[7:0] == 8'h14) || (key[7:0] == 8'h11);
    wire       is_f12 = (key[8:0] == {1'b0, F12});

    reg  [1:0] gap;                 // ticks before the next byte can go
    wire       send = enable && !irq && (gap == 2'd0) && (!empty || repeat_due);
    wire       last = is_f12 || !key[8] || e0_sent;     // the last byte of the key

    always @(posedge clock)
        if (reset || reset_keybord) begin
            rd      <= reset ? 6'd0 : wr;
            irq     <= !reset;
            keycode <= reset ? 8'h00 : 8'haa;
            e0_sent <= 1'b0;
            gap     <= 2'd2;
            held    <= 1'b0;
            if (reset)
                turbo_mode <= TURBO_MODE;
        end else begin
            if (tick && gap != 2'd0)
                gap <= gap - 2'd1;
            if (tick && repeat_ticks != 9'd0)
                repeat_ticks <= repeat_ticks - 9'd1;
            if (clear_keycode) begin
                irq     <= 1'b0;
                keycode <= 8'h00;
                gap     <= 2'd2;
            end else if (send) begin
                if (!is_f12) begin
                    irq     <= 1'b1;
                    keycode <= last ? {~key[9], key[7] ? 7'h41 : set_1(key[6:0])} : 8'he0;
                end
                e0_sent  <= !last;
                e0_queue <= from_queue;
                if (last) begin
                    if (from_queue)
                        rd <= rd + 6'd1;
                    if (is_f12) begin
                        if (!key[9])
                            turbo_mode <= !turbo_mode;
                    end else if (key[9] && !is_modifier) begin
                        held         <= 1'b1;
                        held_key     <= key[8:0];
                        repeat_ticks <= from_queue ? REPEAT_FIRST : REPEAT_NEXT;
                    end else if (!key[9] && key[8:0] == held_key)
                        held <= 1'b0;
                end
            end
        end

endmodule

`default_nettype wire
