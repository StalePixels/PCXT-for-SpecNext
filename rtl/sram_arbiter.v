// PCXT for SpecNext: shares one 16-bit asynchronous SRAM between the CGA
// display and the CPU.
// SPDX-License-Identifier: GPL-3.0-or-later
//
// Runs at 100 MHz and decides who goes next. The shell's SRAM port has the pins
// and their timing. A read takes 30 ns and a write 40 ns.
//
// The port:
//
//   sram_ready   1 when a request at this clk edge starts an access
//   sram_req     start an access with sram_we, sram_addr, sram_be, sram_wdata
//   sram_done    high for one clk period when an access has ended. sram_rdata
//                is valid with it.
//
// sram_ready comes in the last clk period of an access, and sram_done in the
// one after it. That can be the first period of the next access, so sram_done
// belongs to the owner of one period ago.
//
// An access that has started always finishes, also when a reset comes.
//
// Display timing. The CGA raises vid_fetch every 16 clk_vga periods, which is
// 56 clk periods, and changes vid_a on the same edge. It takes the character
// two clk_vga periods (70 ns) after that edge. The longest way there:
//
//   10 ns   sample vid_fetch
//   10 ns   the address reaches the pad registers
//   30 ns   read
//   10 ns   the port gives the word on
//   -----
//   60 ns   vid_q is ready, 10 ns before the CGA takes it
//
// To keep the port free at that moment, no CPU access starts in the 40 ns
// before the next fetch is due, or before the first fetch.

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
    output reg         cpu_done,    // this command's access has ended; cleared when the command ends

    // SRAM port
    input  wire        sram_ready,
    output wire        sram_req,
    output wire        sram_we,
    output wire [19:0] sram_addr,   // word address
    output wire [1:0]  sram_be,     // write byte enables
    output wire [15:0] sram_wdata,
    input  wire        sram_done,
    input  wire [15:0] sram_rdata
);

    // The last clk edge at which a CPU access can start is 52 edges after the
    // start of a display access. since_vid is 51 when that edge arrives.
    localparam [5:0] LAST_START = 6'd51;

    // ---- Requests --------------------------------------------------------

    reg vid_s    = 1'b0;
    reg vid_seen = 1'b0;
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
    reg        cpu_busy    = 1'b0;  // a command is held in the registers above
    reg        cpu_started = 1'b0;  // and its access has started
    reg        cpu_armed   = 1'b0;  // the command line has been idle since that command
    wire       cpu_cmd = cpu_rd | cpu_wr;

    // ---- Accesses --------------------------------------------------------

    reg       owner_vid   = 1'b0;   // the access in progress is the display's
    reg       owner_vid_d = 1'b0;   // and one clk period ago
    reg [5:0] since_vid   = 6'd63;

    wire cpu_start = sram_ready & ~vid_start & cpu_busy & ~cpu_started &
                     (since_vid <= LAST_START);
    wire vid_end   = sram_done & owner_vid_d;
    wire cpu_end   = sram_done & ~owner_vid_d;

    assign sram_req   = vid_start | cpu_start;
    assign sram_we    = ~vid_start & cpu_wr_r;
    assign sram_addr  = vid_start ? vid_a : cpu_a_r[20:1];
    assign sram_be    = {cpu_a_r[0], ~cpu_a_r[0]};
    assign sram_wdata = {cpu_d_r, cpu_d_r};

    // A reset clears the requests above, so no access starts while it lasts.
    always @(posedge clk) begin
        owner_vid_d <= owner_vid;
        if (since_vid != 6'd63)
            since_vid <= since_vid + 6'd1;
        if (sram_ready & sram_req) begin
            owner_vid <= vid_start;
            if (vid_start)
                since_vid <= 6'd0;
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
        if (vid_end)
            vid_q <= sram_rdata;
        if (cpu_end && !cpu_wr_r)
            cpu_q <= sram_rdata;
    end

endmodule

`default_nettype wire
