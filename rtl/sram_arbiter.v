// PCXT for SpecNext: shares one 16-bit asynchronous SRAM between the CGA
// display and the CPU.
// SPDX-License-Identifier: GPL-3.0-or-later
//
// Runs at 100 MHz. Every output pin comes from a register.
//
//   Read slot,  30 ns   address and output enable on; data taken at the end
//   Write slot, 40 ns   10 ns address setup, 20 ns write enable low, 10 ns hold
//
// A slot that has started always finishes, also when a reset comes. After a write slot, a read slot
// turns its output enable on 10 ns late, so that the FPGA has released the
// data pins before the SRAM drives them. A write slot drives the data pins
// 10 ns after its start for the same reason.
//
// Display timing. The CGA raises vid_fetch every 16 clk_vga periods, which is
// 56 clk periods, and changes vid_a on the same edge. It takes the character
// two clk_vga periods (70 ns) after that edge. vid_q is ready within 50 ns:
// at most 10 ns to sample vid_fetch, 10 ns to reach the pins, 30 ns to read.
// To keep the pins free at that moment, no CPU slot starts in the 40 ns before
// the next fetch is due, or before the first fetch.

`default_nettype none

module sram_arbiter (
    input  wire        clk,         // 100 MHz
    input  wire        reset,       // synchronous to clk, 50 ns or longer

    // Display. vid_fetch and vid_a are clk_vga signals from the same PLL.
    input  wire        vid_fetch,   // high for longer than one clk period per fetch
    input  wire [20:1] vid_a,       // held until vid_q is ready
    output reg  [15:0] vid_q,       // {attribute, character}, held until the next fetch

    // CPU. A command is a level, with a gap of at least one clk period before
    // the next. cpu_a and cpu_d are valid from the start of the command. A
    // write can end before cpu_done and still completes, but the command after
    // it must then last until cpu_done.
    input  wire        cpu_rd,
    input  wire        cpu_wr,
    input  wire [20:0] cpu_a,
    input  wire [7:0]  cpu_d,
    output reg  [15:0] cpu_q,       // the word that holds the byte, held until the next CPU read
    output reg         cpu_done,    // this command's slot has finished; cleared when the command ends

    // SRAM pins
    output reg  [19:0] sram_a,
    output reg  [15:0] sram_dout,
    output reg         sram_doe,
    input  wire [15:0] sram_din,
    output reg  [3:0]  sram_ce4_n,
    output reg         sram_ce_n,
    output reg         sram_lb_n,
    output reg         sram_ub_n,
    output reg         sram_oe_n,
    output reg         sram_we_n
);

    initial begin
        sram_doe   = 1'b0;
        sram_ce4_n = 4'b1111;
        sram_ce_n  = 1'b1;
        sram_oe_n  = 1'b1;
        sram_we_n  = 1'b1;
    end

    // The last clk edge at which a CPU slot can start is 52 edges after the
    // start of a display slot. since_vid is 51 when that edge arrives.
    localparam [5:0] LAST_START = 6'd51;

    // ---- Requests --------------------------------------------------------

    reg vid_s;
    reg vid_seen;
    always @(posedge clk)
        if (reset) begin
            vid_s    <= 1'b0;
            vid_seen <= 1'b0;
        end else begin
            vid_s    <= vid_fetch;
            vid_seen <= vid_s;
        end
    wire vid_start = vid_s & ~vid_seen;

    reg [20:0] cpu_a_r;
    reg [7:0]  cpu_d_r;
    reg        cpu_wr_r;
    reg        cpu_busy;        // a command is held in the registers above
    reg        cpu_started;     // and its slot has started
    reg        cpu_armed;       // the command line has been idle since that command
    wire       cpu_cmd = cpu_rd | cpu_wr;

    // ---- Slots -----------------------------------------------------------

    localparam [1:0] IDLE = 2'd0, VIDEO = 2'd1, CPU_READ = 2'd2, CPU_WRITE = 2'd3;

    reg [1:0] slot      = IDLE;
    reg [1:0] step      = 2'd0;
    reg [5:0] since_vid = 6'd63;

    wire slot_end  = (slot == CPU_WRITE) ? (step == 2'd3) :
                     (slot != IDLE) && (step == 2'd2);
    wire pins_free = (slot == IDLE) | slot_end;
    wire cpu_start = pins_free & ~vid_start & cpu_busy & ~cpu_started &
                     (since_vid <= LAST_START);
    wire cpu_end   = slot_end & (slot != VIDEO);

    // A reset clears the requests above, so no slot starts while it lasts.
    always @(posedge clk) begin
        step <= step + 2'd1;
        if (since_vid != 6'd63)
            since_vid <= since_vid + 6'd1;
        if (pins_free) begin
            step <= 2'd0;
            slot <= IDLE;
            if (vid_start) begin
                slot      <= VIDEO;
                since_vid <= 6'd0;
            end else if (cpu_start)
                slot <= cpu_wr_r ? CPU_WRITE : CPU_READ;
        end
    end

    // ---- CPU command and answer ------------------------------------------

    always @(posedge clk)
        if (!cpu_busy) begin
            cpu_a_r  <= cpu_a;
            cpu_d_r  <= cpu_d;
            cpu_wr_r <= cpu_wr;
        end

    always @(posedge clk)
        if (reset) begin
            cpu_busy    <= 1'b0;
            cpu_started <= 1'b0;
            cpu_armed   <= 1'b0;
            cpu_done    <= 1'b0;
        end else begin
            if (!cpu_cmd) begin
                cpu_armed <= 1'b1;
                cpu_done  <= 1'b0;
            end
            if (cpu_start)
                cpu_started <= 1'b1;
            if (cpu_end) begin
                cpu_busy    <= 1'b0;
                cpu_started <= 1'b0;
                // A command that ended early must not answer the next one.
                cpu_done    <= cpu_cmd & ~cpu_armed;
            end else if (!cpu_busy && cpu_armed && cpu_cmd) begin
                cpu_busy  <= 1'b1;
                cpu_armed <= 1'b0;
            end
        end

    always @(posedge clk) begin
        if (slot_end && slot == VIDEO)
            vid_q <= sram_din;
        if (slot_end && slot == CPU_READ)
            cpu_q <= sram_din;
    end

    // ---- Pins ------------------------------------------------------------

    always @(posedge clk)
        if (pins_free) begin
            sram_doe  <= 1'b0;
            sram_we_n <= 1'b1;
            if (vid_start) begin
                sram_a     <= vid_a;
                sram_ce4_n <= vid_a[20] ? 4'b0011 : 4'b1100;
                sram_ce_n  <= 1'b0;
                sram_lb_n  <= 1'b0;
                sram_ub_n  <= 1'b0;
                sram_oe_n  <= (slot == CPU_WRITE);
            end else if (cpu_start) begin
                sram_a     <= cpu_a_r[20:1];
                sram_dout  <= {cpu_d_r, cpu_d_r};
                sram_ce_n  <= 1'b0;
                if (cpu_wr_r) begin
                    sram_ce4_n <= ~(4'b0001 << {cpu_a_r[20], cpu_a_r[0]});
                    sram_lb_n  <= cpu_a_r[0];
                    sram_ub_n  <= ~cpu_a_r[0];
                    sram_oe_n  <= 1'b1;
                end else begin
                    sram_ce4_n <= cpu_a_r[20] ? 4'b0011 : 4'b1100;
                    sram_lb_n  <= 1'b0;
                    sram_ub_n  <= 1'b0;
                    sram_oe_n  <= (slot == CPU_WRITE);
                end
            end else begin
                sram_ce4_n <= 4'b1111;
                sram_ce_n  <= 1'b1;
                sram_oe_n  <= 1'b1;
            end
        end else if (slot == CPU_WRITE) begin
            sram_doe  <= 1'b1;
            sram_we_n <= (step == 2'd2);
        end else
            sram_oe_n <= 1'b0;

endmodule

`default_nettype wire
