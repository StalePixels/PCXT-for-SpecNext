// PCXT for SpecNext: prepares the SRAM before the CPU starts.
// SPDX-License-Identifier: GPL-3.0-or-later
//
//   1. Copy the two ROM files from the pages where the Next firmware left them
//      to their PC addresses, and check them. When a file is wrong, write a
//      message to the text screen and stop there. The PC then stays in reset.
//   2. Test for memory above 1 MB.
//
// The PC uses the memory of the files as its own RAM. They are therefore copied
// only once after the FPGA is configured, and the copies outlast a reset. A
// reset in the middle of the copy starts the copy again.

`default_nettype none

module start_sequencer (
    input  wire        clk,         // 50 MHz
    input  wire        reset,

    // SRAM commands, one byte each. A command is a level that stays until done.
    output reg         rd,
    output reg         wr,
    output reg  [20:0] addr,        // follow op, which moves on only when the
    output reg  [7:0]  data,        // command ends
    input  wire [15:0] q,           // the word that holds the byte
    input  wire        done,

    output reg         finished,
    output reg         ems_present,
    output reg         tandy_bios   // the BIOS file is a Tandy BIOS
);

    // The test writes two different words above 1 MB before it reads the
    // first one. Without a chip there, the data pins keep the last value that
    // was on them, and one of the two words is wrong.
    localparam [20:0] TEST_A = 21'h100000, TEST_B = 21'h100002;

    // The ROM files (resource= in core.cfg) are in pages 8 and 9.
    // {FILE_PAGES, count} is the address of a byte in them:
    //   page 8, 16 KB   xtide.bin    goes to EC000h
    //   page 9,  8 KB   pcbios.bin   goes to FE000h
    // Use pages 0 to 15 only. The original board has a floating address line, so
    // pages 16 to 31 can lose their contents while the FPGA loads a new core.
    localparam [5:0] FILE_PAGES = 6'b000100;

    localparam [3:0] COPY_READ  = 4'd0,
                     COPY_WRITE = 4'd1,
                     MESSAGE    = 4'd2,
                     TEST       = 4'd3,
                     TEST_END   = 4'd8;

    reg [3:0]  op;
    reg [15:0] want;
    reg        is_wr;
    reg        ok;                  // the first compared word was right

    reg [14:0] count;
    reg [7:0]  rom_byte;
    reg [7:0]  sum;
    reg        bad;
    reg        roms_ready = 1'b0;
    wire [7:0] message_char;

    wire [7:0] sum_next = sum + rom_byte;
    wire       file_end = count[14] ? (count[12:0] == 13'h1fff) : (count[13:0] == 14'h3fff);
    wire       copy_end = file_end && count[14];
    wire       byte_bad = (count == 15'h0000 && rom_byte != 8'h55) ||
                          (count == 15'h0001 && rom_byte != 8'haa) ||
                          (count == 15'h5ff0 && rom_byte != 8'hea) ||
                          (file_end && sum_next != 8'h00);
    wire       copy_bad = bad || byte_bad;

    always @(*) begin
        is_wr = 1'b0;
        data  = 8'h00;
        want  = 16'h0000;
        case (op)
            COPY_READ:  addr = {FILE_PAGES, count};
            COPY_WRITE: begin
                addr  = count[14] ? {8'b0_1111_111, count[12:0]} : {7'b0_1110_11, count[13:0]};
                is_wr = 1'b1;
                data  = rom_byte;
            end
            MESSAGE: begin          // character, then attribute
                addr  = {9'b0_1011_1000, count[11:0]};
                is_wr = 1'b1;
                data  = count[0] ? 8'h07 : message_char;
            end
            4'd3:       begin addr = TEST_A;         is_wr = 1'b1; data = 8'ha5; end
            4'd4:       begin addr = TEST_A | 21'd1; is_wr = 1'b1; data = 8'h5a; end
            4'd5:       begin addr = TEST_B;         is_wr = 1'b1; data = 8'h5a; end
            4'd6:       begin addr = TEST_B | 21'd1; is_wr = 1'b1; data = 8'ha5; end
            4'd7:       begin addr = TEST_A; want = 16'h5aa5; end
            default:    begin addr = TEST_B; want = 16'ha55a; end       // TEST_END
        endcase
    end

    wire match = (q == want);

    always @(posedge clk)
        if (reset) begin
            op           <= roms_ready ? TEST : COPY_READ;
            rd           <= 1'b0;
            wr           <= 1'b0;
            ok           <= 1'b0;
            finished     <= 1'b0;
            ems_present  <= 1'b0;
        end else begin
            if (!finished) begin
                if (!rd && !wr) begin
                    rd <= !is_wr;
                    wr <= is_wr;
                end else if (done) begin
                    rd <= 1'b0;
                    wr <= 1'b0;
                    case (op)
                        COPY_READ:  op <= COPY_WRITE;
                        COPY_WRITE: op <= !copy_end ? COPY_READ : copy_bad ? MESSAGE : TEST;
                        MESSAGE:    ;           // again and again, until a reset
                        default:    op <= op + 4'd1;
                    endcase
                    if (op == 4'd7)
                        ok <= match;
                    if (op == TEST_END) begin
                        ems_present <= ok & match;
                        finished    <= 1'b1;
                    end
                end
            end
        end

    // ---- ROM files -------------------------------------------------------

    // The bytes of each file add up to 0. XTIDE starts with 55h AAh, and the
    // BIOS has a far jump, EAh, at FFFF0h. A sum alone would accept memory that
    // is all zeros. A BIOS that starts with 38h is a Tandy BIOS.
    //
    // roms_ready and tandy_bios have no reset, for the reason above.
    initial tandy_bios = 1'b0;
    always @(posedge clk)
        if (reset) begin
            count <= 15'd0;
            sum   <= 8'd0;
            bad   <= 1'b0;
        end else if (done && (rd || wr))
            case (op)
                COPY_READ:
                    rom_byte <= count[0] ? q[15:8] : q[7:0];
                COPY_WRITE: begin
                    count <= copy_end ? 15'd0 : count + 15'd1;
                    sum   <= file_end ? 8'd0 : sum_next;
                    bad   <= copy_bad;
                    if (count == 15'h4000)
                        tandy_bios <= (rom_byte == 8'h38);
                    if (copy_end && !copy_bad)
                        roms_ready <= 1'b1;
                end
                MESSAGE:
                    count <= count + 15'd1;
                default: ;
            endcase

    // ---- Message ---------------------------------------------------------

    // The CGA comes out of configuration in 80-column text with the display on,
    // and the CPU has never run, so writing the text is enough. It is the first
    // line. The rest of the 2048 characters are spaces.
    function [63:0] text;           // eight characters
        input [3:0] part;
        case (part)
            4'd0:    text = " No PC R";
            4'd1:    text = "OMs. The";
            4'd2:    text = " SD card";
            4'd3:    text = " needs c";
            4'd4:    text = "ore.cfg,";
            4'd5:    text = " pcbios.";
            4'd6:    text = "bin and ";
            4'd7:    text = "xtide.bi";
            4'd8:    text = "n of thi";
            4'd9:    text = "s core. ";
            default: text = "        ";
        endcase
    endfunction

    wire [63:0] text_part = text((count[11:8] == 4'd0) ? count[7:4] : 4'd15);
    assign message_char = text_part[{~count[3:1], 3'd0} +: 8];

endmodule

`default_nettype wire
