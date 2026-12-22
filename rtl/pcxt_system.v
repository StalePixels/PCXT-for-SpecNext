// PCXT for SpecNext: the PC, with no board or FPGA family code.
// SPDX-License-Identifier: GPL-3.0-or-later
//
// Replaces HW/system.v of PCXT for Spartan-6
// (https://github.com/spark2k06/PCXT_Xilinx_Spartan_6, GPL-3.0) and is derived
// from it.
//
// clk_100, clk_50 and clk_vga come from one PLL or MMCM. Paths between them
// are synchronous, and the build must time them.
//
// Before the CPU starts, a small sequencer reads the settings that the Next
// firmware left in the SRAM, then tests for memory above 1 MB.

`default_nettype none

module pcxt_system (
    input  wire        clk_100,
    input  wire        clk_50,
    input  wire        clk_vga,
    input  wire        reset,

    output wire [19:0] sram_a,
    output wire [15:0] sram_dout,
    output wire        sram_doe,
    input  wire [15:0] sram_din,
    output wire [3:0]  sram_ce4_n,
    output wire        sram_ce_n,
    output wire        sram_lb_n,
    output wire        sram_ub_n,
    output wire        sram_oe_n,
    output wire        sram_we_n,

    input  wire        ps2_a_clk_i,
    output wire        ps2_a_clk_low,
    input  wire        ps2_a_dat_i,
    output wire        ps2_a_dat_low,
    input  wire        ps2_b_clk_i,
    output wire        ps2_b_clk_low,
    input  wire        ps2_b_dat_i,
    output wire        ps2_b_dat_low,

    output wire        sd_cs_n,
    output wire        sd_sclk,
    output wire        sd_mosi,
    input  wire        sd_miso,

    output wire [5:0]  vga_r,
    output wire [5:0]  vga_g,
    output wire [5:0]  vga_b,
    output wire        vga_hs,
    output wire        vga_vs,

    output wire        audio
);

`include "config.vh"

    // ---- Resets ----------------------------------------------------------

    // Each reset starts and ends on an edge of its own clock, so that no block
    // RAM address and no SRAM pin moves between two edges.
    (* ASYNC_REG = "TRUE" *) reg rst_50_meta  = 1'b1;
    (* ASYNC_REG = "TRUE" *) reg rst_50       = 1'b1;
    (* ASYNC_REG = "TRUE" *) reg rst_100_meta = 1'b1;
    (* ASYNC_REG = "TRUE" *) reg rst_100      = 1'b1;
    always @(posedge clk_50) begin
        rst_50_meta <= reset;
        rst_50      <= rst_50_meta;
    end
    always @(posedge clk_100) begin
        rst_100_meta <= reset;
        rst_100      <= rst_100_meta;
    end

    // The PC stays in reset for 65536 clocks (1.3 ms), and until the
    // sequencer below has finished.
    reg [15:0] reset_count = 16'd0;
    reg        reset_pc    = 1'b1;
    reg        boot_done   = 1'b0;
    always @(posedge clk_50)
        if (rst_50) begin
            reset_count <= 16'd0;
            reset_pc    <= 1'b1;
        end else begin
            if (reset_count != 16'hffff)
                reset_count <= reset_count + 16'd1;
            reset_pc <= !(boot_done && reset_count == 16'hffff);
        end

    // ---- Clock enables and slow timing signals ---------------------------

    // cpu_phase is clk_vga / 2 = 14.29 MHz. The CPU and the chipset look for
    // its edges on their own clocks. pclk_vga is clk_vga / 12 = 2.38 MHz, for
    // the timer and the PS/2 ports.
    reg       cpu_phase = 1'b0;
    reg       pclk_vga  = 1'b0;
    reg [2:0] pclk_div  = 3'd0;
    always @(posedge clk_vga) begin
        cpu_phase <= ~cpu_phase;
        if (pclk_div == 3'd5) begin
            pclk_div <= 3'd0;
            pclk_vga <= ~pclk_vga;
        end else
            pclk_div <= pclk_div + 3'd1;
    end

    // Named clk_vga to clk_50 registers
    reg [2:0] cpu_phase_50 = 3'd0;
    reg [3:0] pclk_50      = 4'd0;
    always @(posedge clk_50) begin
        cpu_phase_50 <= {cpu_phase_50[1:0], cpu_phase};
        pclk_50      <= {pclk_50[2:0], pclk_vga};
    end
    wire clk_cpu = cpu_phase_50[2];
    wire pclk    = pclk_50[2];
    wire pclk_en = pclk_50[2] & ~pclk_50[3];

    // Sound chips, 3.58 MHz: 179 enables in 2500 clocks
    reg [11:0] opl_count = 12'd0;
    reg        cen_opl   = 1'b0;
    always @(posedge clk_50)
        if (opl_count >= 12'd2321) begin
            opl_count <= opl_count - 12'd2321;
            cen_opl   <= 1'b1;
        end else begin
            opl_count <= opl_count + 12'd179;
            cen_opl   <= 1'b0;
        end

    // UART, 14.815 MHz / 8: 14815 enables in 400000 clocks
    reg [18:0] uart_count = 19'd0;
    reg        cen_uart   = 1'b0;
    always @(posedge clk_50)
        if (uart_count >= 19'd385185) begin
            uart_count <= uart_count - 19'd385185;
            cen_uart   <= 1'b1;
        end else begin
            uart_count <= uart_count + 19'd14815;
            cen_uart   <= 1'b0;
        end

    // ---- SRAM ------------------------------------------------------------

    wire [20:0] pc_addr;
    wire [7:0]  pc_data;
    wire        pc_rd;
    wire        pc_wr;
    wire        vid_fetch;
    wire        vid_att;
    wire [20:1] vid_a;
    wire [15:0] vid_q;

    reg         boot_rd;
    reg         boot_wr;
    reg  [20:0] boot_addr;      // follow boot_op, which moves on only when the
    reg  [7:0]  boot_data;      // command ends

    wire [15:0] cpu_q;
    wire        cpu_done;

    // The CPU command, on its way from the chipset or the sequencer to clk_100.
    // The clk_50 registers give the chipset's address decode a full 20 ns.
    reg         cmd_rd = 1'b0;
    reg         cmd_wr = 1'b0;
    reg  [20:0] cmd_addr;
    reg  [7:0]  cmd_data;
    always @(posedge clk_50) begin
        cmd_rd   <= boot_done ? pc_rd   : boot_rd;
        cmd_wr   <= boot_done ? pc_wr   : boot_wr;
        cmd_addr <= boot_done ? pc_addr : boot_addr;
        cmd_data <= boot_done ? pc_data : boot_data;
    end

    sram_arbiter arbiter (
        .clk        (clk_100),
        .reset      (rst_100),
        .vid_fetch  (vid_fetch),
        .vid_a      (vid_a),
        .vid_q      (vid_q),
        .cpu_rd     (cmd_rd),
        .cpu_wr     (cmd_wr),
        .cpu_a      (cmd_addr),
        .cpu_d      (cmd_data),
        .cpu_q      (cpu_q),
        .cpu_done   (cpu_done),
        .sram_a     (sram_a),
        .sram_dout  (sram_dout),
        .sram_doe   (sram_doe),
        .sram_din   (sram_din),
        .sram_ce4_n (sram_ce4_n),
        .sram_ce_n  (sram_ce_n),
        .sram_lb_n  (sram_lb_n),
        .sram_ub_n  (sram_ub_n),
        .sram_oe_n  (sram_oe_n),
        .sram_we_n  (sram_we_n)
    );

    // The CPU waits until the slot of its own read or write has finished.
    wire pc_ready = ~(pc_rd | pc_wr) | cpu_done;

    // ---- Settings block and memory test ----------------------------------

    // The settings block of the Next firmware (core.cfg, config=):
    //   +1 scandoubler, 0 is 15 kHz    +3 PS/2 mode, 1 swaps the two ports
    //   +32 path of the core, which starts with /MACHINES/
    // It is read before the test writes anything. The PC then uses the same
    // memory, so the settings are taken only once after the FPGA is
    // configured, and they outlast a reset.
    //
    // The test writes two different words above 1 MB before it reads the
    // first one. Without a chip there, the data pins keep the last value that
    // was on them, and one of the two words is wrong.
    localparam [20:0] TEST_A = 21'h100000, TEST_B = 21'h100002;
    localparam [3:0]  LAST_OP = 4'd12;

    reg [3:0]  boot_op;
    reg [15:0] boot_want;
    reg        boot_ok;         // every compared word so far was right
    reg        boot_vga;
    reg        boot_swap;
    reg        settings_end;
    reg        ems_present;
    reg        boot_is_wr;

    always @(*) begin
        boot_is_wr     = 1'b0;
        boot_data = 8'h00;
        boot_want      = 16'h0000;
        case (boot_op)
            4'd0:    boot_addr = SETTINGS_ADDR;
            4'd1:    boot_addr = SETTINGS_ADDR | 21'd2;
            4'd2:    begin boot_addr = SETTINGS_ADDR | 21'd32; boot_want = {"M", "/"}; end
            4'd3:    begin boot_addr = SETTINGS_ADDR | 21'd34; boot_want = {"C", "A"}; end
            4'd4:    begin boot_addr = SETTINGS_ADDR | 21'd36; boot_want = {"I", "H"}; end
            4'd5:    begin boot_addr = SETTINGS_ADDR | 21'd38; boot_want = {"E", "N"}; end
            4'd6:    begin boot_addr = SETTINGS_ADDR | 21'd40; boot_want = {"/", "S"}; end
            4'd7:    begin boot_addr = TEST_A;         boot_is_wr = 1'b1; boot_data = 8'ha5; end
            4'd8:    begin boot_addr = TEST_A | 21'd1; boot_is_wr = 1'b1; boot_data = 8'h5a; end
            4'd9:    begin boot_addr = TEST_B;         boot_is_wr = 1'b1; boot_data = 8'h5a; end
            4'd10:   begin boot_addr = TEST_B | 21'd1; boot_is_wr = 1'b1; boot_data = 8'ha5; end
            4'd11:   begin boot_addr = TEST_A; boot_want = 16'h5aa5; end
            default: begin boot_addr = TEST_B; boot_want = 16'ha55a; end
        endcase
    end

    wire boot_match = (cpu_q == boot_want);

    always @(posedge clk_50)
        if (rst_50) begin
            boot_op      <= 4'd0;
            boot_rd      <= 1'b0;
            boot_wr      <= 1'b0;
            boot_ok      <= 1'b1;
            boot_vga     <= 1'b0;
            boot_swap    <= 1'b0;
            boot_done    <= 1'b0;
            settings_end <= 1'b0;
            ems_present  <= 1'b0;
        end else begin
            settings_end <= 1'b0;
            if (settings_end)
                boot_ok <= 1'b1;
            if (!boot_done) begin
                if (!boot_rd && !boot_wr) begin
                    boot_rd <= !boot_is_wr;
                    boot_wr <= boot_is_wr;
                end else if (cpu_done) begin
                    boot_rd <= 1'b0;
                    boot_wr <= 1'b0;
                    boot_op <= boot_op + 4'd1;
                    case (boot_op)
                        4'd0:    boot_vga  <= cpu_q[8];
                        4'd1:    boot_swap <= cpu_q[8];
                        4'd7, 4'd8, 4'd9, 4'd10: ;
                        default: boot_ok   <= boot_ok & boot_match;
                    endcase
                    if (boot_op == 4'd6)
                        settings_end <= 1'b1;
                    if (boot_op == LAST_OP) begin
                        ems_present <= boot_ok & boot_match;
                        boot_done   <= 1'b1;
                    end
                end
            end
        end

    // No reset on purpose: a reset must not lose the settings.
    reg settings_taken = 1'b0;
    reg ps2_swap       = 1'b0;
    reg start_vga      = VIDEO_OPTION;
    always @(posedge clk_50)
        if (settings_end && !settings_taken) begin
            settings_taken <= 1'b1;
            if (boot_ok) begin
                ps2_swap  <= boot_swap;
                start_vga <= boot_vga;
            end
        end

    // ---- PS/2 ports ------------------------------------------------------

    (* ASYNC_REG = "TRUE" *) reg ps2_a_clk_meta = 1'b1;
    (* ASYNC_REG = "TRUE" *) reg ps2_a_clk_sync = 1'b1;
    (* ASYNC_REG = "TRUE" *) reg ps2_a_dat_meta = 1'b1;
    (* ASYNC_REG = "TRUE" *) reg ps2_a_dat_sync = 1'b1;
    (* ASYNC_REG = "TRUE" *) reg ps2_b_clk_meta = 1'b1;
    (* ASYNC_REG = "TRUE" *) reg ps2_b_clk_sync = 1'b1;
    (* ASYNC_REG = "TRUE" *) reg ps2_b_dat_meta = 1'b1;
    (* ASYNC_REG = "TRUE" *) reg ps2_b_dat_sync = 1'b1;
    reg [3:0] ps2_in   = 4'hf;      // {b clock, b data, a clock, a data}
    always @(posedge clk_50) begin
        ps2_a_clk_meta <= ps2_a_clk_i;
        ps2_a_clk_sync <= ps2_a_clk_meta;
        ps2_a_dat_meta <= ps2_a_dat_i;
        ps2_a_dat_sync <= ps2_a_dat_meta;
        ps2_b_clk_meta <= ps2_b_clk_i;
        ps2_b_clk_sync <= ps2_b_clk_meta;
        ps2_b_dat_meta <= ps2_b_dat_i;
        ps2_b_dat_sync <= ps2_b_dat_meta;
        if (pclk_en)
            ps2_in <= {ps2_b_clk_sync, ps2_b_dat_sync, ps2_a_clk_sync, ps2_a_dat_sync};
    end

    wire kbd_clk_in, kbd_dat_in, mouse_clk_in, mouse_dat_in;
    assign {mouse_clk_in, mouse_dat_in, kbd_clk_in, kbd_dat_in} =
        ps2_swap ? {ps2_in[1:0], ps2_in[3:2]} : ps2_in;

    wire kbd_clk_out, kbd_dat_out, mouse_clk_out, mouse_dat_out;
    assign ps2_a_clk_low = ps2_swap ? ~mouse_clk_out : ~kbd_clk_out;
    assign ps2_a_dat_low = ps2_swap ? ~mouse_dat_out : ~kbd_dat_out;
    assign ps2_b_clk_low = ps2_swap ? ~kbd_clk_out   : ~mouse_clk_out;
    assign ps2_b_dat_low = ps2_swap ? ~kbd_dat_out   : ~mouse_dat_out;

    // ---- SD card ---------------------------------------------------------

    // The card changes MISO after SCLK falls, and the chipset takes it 40 ns
    // after that edge. This one register, close to the pin, takes it at 30 ns.
    reg sd_miso_r = 1'b1;
    always @(posedge clk_100)
        sd_miso_r <= sd_miso;

    // ---- CPU -------------------------------------------------------------

    wire [19:0] cpu_ad_out;
    wire [7:0]  cpu_data_out;
    wire [7:0]  cpu_data_in;
    wire [2:0]  cpu_status;
    wire        cpu_lock_n;
    wire        cpu_ready;
    wire        cpu_intr;
    wire        cpu_biu_done;
    wire        cpu_ale;
    wire        turbo;

    reg [19:0]  cpu_address;
    reg         turbo_mode;
    // cpu_ale lasts longer than one clk_50 period, and the CPU holds the address
    // for all of it.
    always @(posedge clk_50)
        if (cpu_ale)
            cpu_address <= cpu_ad_out;
    always @(posedge clk_100) begin
        // The speed changes between bus cycles only.
        if (reset_pc)
            turbo_mode <= TURBO_MODE;
        else if (cpu_biu_done)
            turbo_mode <= turbo;
    end

    i8088 cpu (
        .CORE_CLK   (clk_100),
        .CLK        (clk_cpu),
        .RESET      (reset_pc),
        .READY      (cpu_ready),
        .INTR       (cpu_intr),
        .NMI        (1'b0),
        .ad_out     (cpu_ad_out),
        .dout       (cpu_data_out),
        .din        (cpu_data_in),
        .lock_n     (cpu_lock_n),
        .s6_3_mux   (),
        .s2_s0_out  (cpu_status),
        .SEGMENT    (),
        .biu_done   (cpu_biu_done),
        .turbo_mode (turbo_mode)
    );

    // ---- Chipset ---------------------------------------------------------

    wire [7:0]  port_b_out;
    wire [7:0]  dip_switches = 8'b0010_1101;    // CGA, 80 columns
    wire        speaker_out;
    wire [15:0] adlib_out;
    wire [7:0]  tandy_out;
    wire [5:0]  cga_r, cga_g, cga_b;
    wire        cga_hs, cga_vs;

    // Peripherals.v lists the ports that carry other signals than their names
    // say: port_a_out, port_c_out, port_c_io, ioctl_addr, ioctl_data and
    // btn_green_n_i.
    CHIPSET chipset (
        .clock                           (clk_50),
        .cpu_clock                       (clk_cpu),
        .clk_sys                         (clk_50),
        .peripheral_clock                (pclk),
        .turbo                           (turbo),
        .reset                           (reset_pc),
        .cpu_address                     (cpu_address),
        .cpu_data_bus                    (cpu_data_out),
        .processor_status                (cpu_status),
        .processor_lock_n                (cpu_lock_n),
        .processor_transmit_or_receive_n (),
        .processor_ready                 (cpu_ready),
        .interrupt_to_cpu                (cpu_intr),
        .splashscreen                    (1'b0),
        .clk_vga_cga                     (clk_vga),
        .de_o                            (),
        .VGA_R                           (cga_r),
        .VGA_G                           (cga_g),
        .VGA_B                           (cga_b),
        .VGA_HSYNC                       (cga_hs),
        .VGA_VSYNC                       (cga_vs),
        .VGA_HBlank                      (),
        .VGA_VBlank                      (),
        .address                         (),
        .address_ext                     (20'hfffff),
        .address_direction               (),
        .data_bus                        (cpu_data_in),
        .data_bus_ext                    (8'hff),
        .data_bus_direction              (),
        .address_latch_enable            (cpu_ale),
        .io_channel_check                (1'b0),
        .io_channel_ready                (pc_ready),
        .interrupt_request               (8'd0),
        .io_read_n                       (),
        .io_read_n_ext                   (1'b1),
        .io_read_n_direction             (),
        .io_write_n                      (),
        .io_write_n_ext                  (1'b1),
        .io_write_n_direction            (),
        .memory_read_n                   (),
        .memory_read_n_ext               (1'b1),
        .memory_read_n_direction         (),
        .memory_write_n                  (),
        .memory_write_n_ext              (1'b1),
        .memory_write_n_direction        (),
        .dma_request                     (4'd0),
        .dma_acknowledge_n               (),
        .address_enable_n                (),
        .terminal_count_n                (),
        .timer_counter_out               (),
        .speaker_out                     (speaker_out),
        .port_a_out                      (vid_a[8:1]),
        .port_a_io                       (),
        .port_b_in                       (8'd0),
        .port_b_out                      (port_b_out),
        .port_b_io                       (),
        .port_c_in                       ({4'd0, port_b_out[3] ? dip_switches[7:4] : dip_switches[3:0]}),
        .port_c_out                      (vid_a[16:9]),
        .port_c_io                       ({pc_rd, pc_wr, vid_fetch, vid_att, vid_a[20:17]}),
        .ps2_clock                       (kbd_clk_in),
        .ps2_data                        (kbd_dat_in),
        .ps2_clock_out                   (kbd_clk_out),
        .ps2_data_out                    (kbd_dat_out),
        .ps2_mouseclk_in                 (mouse_clk_in),
        .ps2_mousedat_in                 (mouse_dat_in),
        .ps2_mouseclk_out                (mouse_clk_out),
        .ps2_mousedat_out                (mouse_dat_out),
        .joy_opts                        (5'd0),
        .joy0                            (32'd0),
        .joy1                            (32'd0),
        .joya0                           (16'd0),
        .joya1                           (16'd0),
        .clk_en_opl2                     (cen_opl),
        .jtopl2_snd_e                    (adlib_out),
        .adlibhide                       (1'b0),
        .tandy_snd_e                     (tandy_out),
        .tandy_16_gfx                    (),
        .ioctl_download                  (1'b0),
        .ioctl_index                     (8'd0),
        .ioctl_wr                        (1'b0),
        .ioctl_addr                      ({17'd0, cmd_addr[0] ? cpu_q[15:8] : cpu_q[7:0]}),
        .ioctl_data                      (vid_att ? vid_q[15:8] : vid_q[7:0]),
        .clk_uart                        (cen_uart),
        .uart_rx                         (1'b1),
        .uart_tx                         (),
        .uart_cts_n                      (1'b1),
        .uart_dcd_n                      (1'b1),
        .uart_dsr_n                      (1'b1),
        .uart_rts_n                      (),
        .uart_dtr_n                      (),
        .spi_clk                         (sd_sclk),
        .spi_cs                          (sd_cs_n),
        .spi_mosi                        (sd_mosi),
        .spi_miso                        (sd_miso_r),
        .xtctl                           (),
        .SRAM_ADDR                       (pc_addr),
        .SRAM_DATA                       (pc_data),
        .SRAM_WE_n                       (),
        .ems_enabled                     (ems_present),
        .ems_address                     (2'b00),           // C0000h
        .btn_green_n_i                   (start_vga == VIDEO_OPTION),
        .btn_yellow_n_i                  (1'b1)
    );

    // ---- Video -----------------------------------------------------------

    reg [19:0] vga_out = 20'd0;
    always @(posedge clk_vga)
        vga_out <= {cga_r, cga_g, cga_b, cga_hs, cga_vs};
    assign {vga_r, vga_g, vga_b, vga_hs, vga_vs} = vga_out;

    // ---- Audio -----------------------------------------------------------

    // Registers on the inputs keep the sound chips' logic out of the adder's
    // path. The sum is signed. The sample is offset binary, limited to its range.
    reg [15:0] adlib_r;
    reg [6:0]  tandy_r;         // the four Tandy channels add up to at most 124
    reg        speaker_r;
    reg [16:0] mix;
    reg [14:0] sample_50;
    reg [14:0] sample;          // clk_50 to clk_vga
    always @(posedge clk_50) begin
        adlib_r   <= adlib_out;
        tandy_r   <= tandy_out[6:0];
        speaker_r <= speaker_out;
        mix       <= {adlib_r[15], adlib_r} + {5'd0, tandy_r, 5'd0} + {4'd0, speaker_r, 12'd0};
        sample_50 <= (mix[16:14] == 3'b000 || mix[16:14] == 3'b111) ? {~mix[14], mix[13:0]} : {15{~mix[16]}};
    end

    // One-bit delta-sigma. level follows the average of the output.
    reg  [31:0] level = 32'd0;
    wire        audio_bit = (level[31:17] < sample);
    reg         audio_r = 1'b0;
    always @(posedge clk_vga) begin
        sample  <= sample_50;
        level   <= level - {7'd0, level[31:7]} + {6'd0, audio_bit, 25'd0};
        audio_r <= audio_bit;
    end
    assign audio = audio_r;

endmodule

`default_nettype wire
