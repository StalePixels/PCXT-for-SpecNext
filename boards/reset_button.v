// PCXT for SpecNext: RESET button and the reset of the PC.
// SPDX-License-Identifier: GPL-3.0-or-later
//
// The method is that of shell_reset_button.vhd in the StalePixels FPGA
// Framework (GPL-3.0-or-later).
//
//   pc_reset  high until the clocks lock, while the button is down, and once
//             reboot is high
//   reboot    goes high, and stays high, when the button comes up after one
//             second or more
//
// A short press therefore resets the PC only. pc_reset rises without a clock
// when locked falls, and falls on a clk edge.
//
// button_debounce below is derived from debounce.vhd of the ZX Spectrum Next
// Project
// <https://gitlab.com/SpectrumNext/ZX_Spectrum_Next_FPGA/tree/master/cores>
// Copyright 2020 Alvin Albrecht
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

module reset_button #(
    parameter MS_TICKS = 16000      // clk periods in 1 ms, 32768 at most
) (
    input  wire clk,
    input  wire locked,
    input  wire button_n,           // board pin, low while pressed
    output wire ready,              // locked, two clk edges late
    output reg  pc_reset,
    output reg  reboot
);

    localparam [9:0] LONG_PRESS_MS = 10'd1000;

    initial begin
        pc_reset = 1'b1;
        reboot   = 1'b0;
    end

    // Two registers for each asynchronous input
    (* ASYNC_REG = "TRUE" *) reg lock_meta   = 1'b0;
    (* ASYNC_REG = "TRUE" *) reg lock_sync   = 1'b0;
    (* ASYNC_REG = "TRUE" *) reg button_meta = 1'b1;
    (* ASYNC_REG = "TRUE" *) reg button_sync = 1'b1;

    always @(posedge clk) begin
        lock_meta   <= locked;
        lock_sync   <= lock_meta;
        button_meta <= button_n;
        button_sync <= button_meta;
    end

    assign ready = lock_sync;

    // One tick per ms, and one per 10 ms for the second debounce stage
    reg [14:0] ms_count = 15'd0;
    reg [3:0]  db_count = 4'd0;
    reg        ms_tick  = 1'b0;
    reg        db_tick  = 1'b0;

    always @(posedge clk) begin
        ms_tick <= 1'b0;
        db_tick <= 1'b0;
        if (ms_count == MS_TICKS - 1) begin
            ms_count <= 15'd0;
            ms_tick  <= 1'b1;
            if (db_count == 4'd9) begin
                db_count <= 4'd0;
                db_tick  <= 1'b1;
            end else
                db_count <= db_count + 4'd1;
        end else
            ms_count <= ms_count + 15'd1;
    end

    // A filter of 16 clocks for noise, then 80 ms of steady level
    wire quiet_n;
    wire up;

    button_debounce #(.COUNTER_SIZE(4)) noise (
        .clk(clk), .enable(1'b1),    .in(button_sync), .out(quiet_n));

    button_debounce #(.COUNTER_SIZE(3)) bounce (
        .clk(clk), .enable(db_tick), .in(quiet_n),        .out(up));

    reg [9:0] held_ms = 10'd0;

    always @(posedge clk)
        if (!ready) begin
            held_ms <= 10'd0;
            reboot  <= 1'b0;
        end else if (up) begin
            held_ms <= 10'd0;
            if (held_ms == LONG_PRESS_MS)
                reboot <= 1'b1;
        end else if (ms_tick && held_ms != LONG_PRESS_MS)
            held_ms <= held_ms + 10'd1;

    // While up is high after a long press, held_ms is not zero until reboot
    // is high, so pc_reset has no gap between the two.
    always @(posedge clk or negedge locked)
        if (!locked)
            pc_reset <= 1'b1;
        else
            pc_reset <= !ready || !up || held_ms != 10'd0 || reboot;

endmodule

module button_debounce #(
    parameter COUNTER_SIZE = 4      // steady for 2**COUNTER_SIZE enables
) (
    input  wire clk,
    input  wire enable,
    input  wire in,
    output reg  out
);

    initial out = 1'b1;

    reg [1:0]            level = 2'b11;
    reg [COUNTER_SIZE:0] count = 0;

    always @(posedge clk) begin
        level <= {level[0], in};

        if (level[0] != level[1])
            count <= 0;
        else if (enable && !count[COUNTER_SIZE])
            count <= count + 1'b1;

        if (count[COUNTER_SIZE])
            out <= level[1];
    end

endmodule

`default_nettype wire
