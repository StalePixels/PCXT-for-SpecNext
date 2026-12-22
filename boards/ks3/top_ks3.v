// PCXT for SpecNext: board top for the ZX Spectrum Next KS3 (Issue 5), xc7a35t.
// SPDX-License-Identifier: GPL-3.0-or-later
//
// Port names and idle levels follow zxnext_top_issue5.vhd of the ZX Spectrum
// Next Project
// <https://gitlab.com/SpectrumNext/ZX_Spectrum_Next_FPGA/tree/master/cores>
// and shell_pins_pkg.vhd of the StalePixels FPGA Framework
// (GPL-3.0-or-later).
//
// Every pin of the board is a port, and this file drives or releases each
// one, so the build tool has no unused pin to choose a level for. An input pin
// that this core does not read is an output port here, always released.
// XADC_VP and XADC_VN are not ports: only an XADC primitive can use them.
//
// The firmware's core menu matches a flash slot by the first 16 characters of
// the design name in the bitstream, which is the name of this module.

`default_nettype none

module pcxt_next_ks3 (
    input  wire        clock_50_i,
    input  wire        btn_reset_n_i,

    // SRAM
    output wire [20:0] ram_addr_o,
    inout  wire [15:0] ram_data_io,
    output wire        ram_cs_n_o,
    output wire        ram_lb_n_o,
    output wire        ram_ub_n_o,
    output wire        ram_oe_n_o,
    output wire        ram_we_n_o,

    // PS/2: the first pair is clk and data, the second is pin 6 and pin 2
    inout  wire        ps2_clk_io,
    inout  wire        ps2_data_io,
    inout  wire        ps2_pin6_io,
    inout  wire        ps2_pin2_io,

    // SD cards
    output wire        sd_cs0_n_o,
    output wire        sd_cs1_n_o,
    output wire        sd_sclk_o,
    output wire        sd_mosi_o,
    input  wire        sd_miso_i,

    // VGA
    output wire [3:0]  rgb_r_o,
    output wire [3:0]  rgb_g_o,
    output wire [3:0]  rgb_b_o,
    output wire        hsync_o,
    output wire        vsync_o,
    output wire        vgaclk_o,
    output wire        vgaclkn_o,

    // HDMI
    output wire [3:0]  hdmi_p_o,
    output wire [3:0]  hdmi_n_o,

    // Audio and tape
    output wire        audioext_l_o,
    output wire        audioext_r_o,
    output wire        audioint_o,
    output wire        mic_port_o,
    output wire        ear_port_i,

    // Flash
    output wire        flash_cs_n_o,
    output wire        flash_sclk_o,
    output wire        flash_mosi_o,
    output wire        flash_wp_o,
    output wire        flash_hold_o,
    output wire        flash_miso_i,

    // Joysticks, buttons and matrix keyboard
    output wire        joyp1_i,
    output wire        joyp2_i,
    output wire        joyp3_i,
    output wire        joyp4_i,
    output wire        joyp6_i,
    output wire        joyp7_o,
    output wire        joyp9_i,
    output wire        joysel_o,
    output wire        btn_divmmc_n_i,
    output wire        btn_multiface_n_i,
    output wire [7:0]  keyb_row_o,
    output wire [6:0]  keyb_col_i,

    // Expansion bus
    output wire        bus_rst_n_io,
    output wire [15:0] bus_addr_o,
    output wire [7:0]  bus_data_io,
    output wire        bus_int_n_o,
    output wire        bus_ramcs_io,
    output wire        bus_clk35_o,
    output wire        bus_halt_n_o,
    output wire        bus_iorq_n_o,
    output wire        bus_m1_n_o,
    output wire        bus_mreq_n_o,
    output wire        bus_rd_n_io,
    output wire        bus_wr_n_o,
    output wire        bus_rfsh_n_o,
    output wire        bus_busack_n_o,
    output wire        bus_y_o,
    output wire        bus_p3_mtr_n_o,
    output wire        bus_p3_drd_n_o,
    output wire        bus_p3_dwr_n_o,
    output wire        bus_int_in_i,
    output wire        bus_nmi_n_i,
    output wire        bus_romcs_i,
    output wire        bus_wait_n_i,
    output wire        bus_busreq_n_i,
    output wire        bus_iorqula_n_i,

    // I2C, ESP and the accelerator header
    output wire        i2c_scl_io,
    output wire        i2c_sda_io,
    output wire        esp_gpio0_io,
    output wire        esp_gpio2_io,
    output wire        esp_tx_o,
    output wire        esp_rx_i,
    output wire        esp_cts_n_o,
    output wire        esp_rtr_n_i,
    output wire [27:0] accel_io,

    // Analogue and spare pins
    output wire        XADC_15P,
    output wire        XADC_15N,
    output wire        XADC_7P,
    output wire        XADC_7N,
    output wire        adc_control_o,
    output wire        extras_o,
    output wire        extras_2_io,
    output wire        extras_3_io
);

    // ---- Clocks, RESET button, reboot ------------------------------------

    wire clk_100;
    wire clk_50;
    wire clk_vga;
    wire clk_icap;
    wire clk_dac;
    wire locked;
    wire ready;
    wire pc_reset;
    wire start_reboot;

    pc_clocks clocks (
        .clk_50_i (clock_50_i),
        .clk_100  (clk_100),
        .clk_50   (clk_50),
        .clk_vga  (clk_vga),
        .clk_icap (clk_icap),
        .clk_dac  (clk_dac),
        .locked   (locked)
    );

    // clk_icap is 15.625 MHz.
    reset_button #(.MS_TICKS(15625)) button (
        .clk      (clk_icap),
        .locked   (locked),
        .button_n (btn_reset_n_i),
        .ready    (ready),
        .pc_reset (pc_reset),
        .reboot   (start_reboot)
    );

    reboot reboot_slot0 (
        .clk   (clk_icap),
        .reset (!ready),
        .start (start_reboot)
    );

    // ---- The PC ----------------------------------------------------------

    wire [19:0] sram_a;
    wire [15:0] sram_dout;
    wire [15:0] sram_din;
    wire        sram_doe;
    wire        ps2_a_clk_i;
    wire        ps2_a_dat_i;
    wire        ps2_b_clk_i;
    wire        ps2_b_dat_i;
    wire        ps2_a_clk_low;
    wire        ps2_a_dat_low;
    wire        ps2_b_clk_low;
    wire        ps2_b_dat_low;
    wire [5:0]  vga_r;
    wire [5:0]  vga_g;
    wire [5:0]  vga_b;
    wire        vga_hs;
    wire        vga_vs;
    wire        audio;

    pcxt_system pc (
        .clk_100       (clk_100),
        .clk_50        (clk_50),
        .clk_vga       (clk_vga),
        .reset         (pc_reset),
        .sram_a        (sram_a),
        .sram_dout     (sram_dout),
        .sram_doe      (sram_doe),
        .sram_din      (sram_din),
        .sram_ce4_n    (),
        .sram_ce_n     (ram_cs_n_o),
        .sram_lb_n     (ram_lb_n_o),
        .sram_ub_n     (ram_ub_n_o),
        .sram_oe_n     (ram_oe_n_o),
        .sram_we_n     (ram_we_n_o),
        .ps2_a_clk_i   (ps2_a_clk_i),
        .ps2_a_clk_low (ps2_a_clk_low),
        .ps2_a_dat_i   (ps2_a_dat_i),
        .ps2_a_dat_low (ps2_a_dat_low),
        .ps2_b_clk_i   (ps2_b_clk_i),
        .ps2_b_clk_low (ps2_b_clk_low),
        .ps2_b_dat_i   (ps2_b_dat_i),
        .ps2_b_dat_low (ps2_b_dat_low),
        .sd_cs_n       (sd_cs0_n_o),
        .sd_sclk       (sd_sclk_o),
        .sd_mosi       (sd_mosi_o),
        .sd_miso       (sd_miso_i),
        .vga_r         (vga_r),
        .vga_g         (vga_g),
        .vga_b         (vga_b),
        .vga_hs        (vga_hs),
        .vga_vs        (vga_vs),
        .audio         (audio)
    );

    // ---- SRAM ------------------------------------------------------------

    // One 2M x 16 chip. The PC addresses its lower half.
    assign ram_addr_o = {1'b0, sram_a};

    assign ram_data_io = sram_doe ? sram_dout : 16'bz;
    assign sram_din    = ram_data_io;

    // ---- PS/2 ------------------------------------------------------------

    // Open drain: a pin is pulled low or released, never driven high.
    assign ps2_clk_io  = ps2_a_clk_low ? 1'b0 : 1'bz;
    assign ps2_data_io = ps2_a_dat_low ? 1'b0 : 1'bz;
    assign ps2_pin6_io = ps2_b_clk_low ? 1'b0 : 1'bz;
    assign ps2_pin2_io = ps2_b_dat_low ? 1'b0 : 1'bz;

    assign ps2_a_clk_i = ps2_clk_io;
    assign ps2_a_dat_i = ps2_data_io;
    assign ps2_b_clk_i = ps2_pin6_io;
    assign ps2_b_dat_i = ps2_pin2_io;

    // ---- Video and audio -------------------------------------------------

    vga_dac dac (
        .clk_vga   (clk_vga),
        .clk_dac   (clk_dac),
        .r         (vga_r),
        .g         (vga_g),
        .b         (vga_b),
        .hs        (vga_hs),
        .vs        (vga_vs),
        .dac_r     (rgb_r_o),
        .dac_g     (rgb_g_o),
        .dac_b     (rgb_b_o),
        .dac_hs    (hsync_o),
        .dac_vs    (vsync_o),
        .dac_clk   (vgaclk_o),
        .dac_clk_n (vgaclkn_o)
    );

    // HDMI is not in use. All four pairs hold a steady logic 0, clock pair
    // included, so a display sees no signal. It is the level that
    // zxnext_top_issue2.vhd gives them when it is built without HDMI.
    OBUFDS hdmi_buf [3:0] (.I(1'b0), .O(hdmi_p_o), .OB(hdmi_n_o));

    assign audioext_l_o = audio;
    assign audioext_r_o = audio;
    assign audioint_o   = 1'b0;

    // ---- Pins at a fixed level -------------------------------------------

    assign sd_cs1_n_o     = 1'b1;   // the second card shares MISO
    assign flash_cs_n_o   = 1'b1;
    assign flash_sclk_o   = 1'b0;
    assign flash_mosi_o   = 1'b0;
    assign flash_wp_o     = 1'b0;   // write protected
    assign flash_hold_o   = 1'b1;
    assign mic_port_o     = 1'b0;
    assign joyp7_o        = 1'b1;
    assign joysel_o       = 1'b0;
    assign esp_tx_o       = 1'b1;   // serial line idle
    assign esp_cts_n_o    = 1'b1;

    assign bus_clk35_o    = 1'b1;
    assign bus_halt_n_o   = 1'b1;
    assign bus_iorq_n_o   = 1'b1;
    assign bus_m1_n_o     = 1'b1;
    assign bus_mreq_n_o   = 1'b1;
    assign bus_rd_n_io    = 1'b1;
    assign bus_wr_n_o     = 1'b1;
    assign bus_rfsh_n_o   = 1'b1;
    assign bus_busack_n_o = 1'b1;
    assign bus_y_o        = 1'b1;
    assign bus_p3_mtr_n_o = 1'b1;
    assign bus_p3_drd_n_o = 1'b1;
    assign bus_p3_dwr_n_o = 1'b1;

    // ---- Released pins ---------------------------------------------------

    // Each pin has an output buffer that is always off, so it stays at high
    // impedance with the pull resistor that the pin file gives it. The input
    // pins that this core does not read are here too: the tools trim an input
    // buffer that nothing reads, and an unused pin gets their default
    // pull-down.

    assign {
        keyb_row_o, bus_rst_n_io, bus_addr_o, bus_data_io, bus_int_n_o,
        bus_ramcs_io, i2c_scl_io, i2c_sda_io, esp_gpio0_io, esp_gpio2_io,
        accel_io, adc_control_o, extras_o, extras_2_io, extras_3_io,
        ear_port_i, flash_miso_i, joyp1_i, joyp2_i, joyp3_i, joyp4_i,
        joyp6_i, joyp9_i, btn_divmmc_n_i, btn_multiface_n_i, keyb_col_i,
        bus_int_in_i, bus_nmi_n_i, bus_romcs_i, bus_wait_n_i,
        bus_busreq_n_i, bus_iorqula_n_i, esp_rx_i, esp_rtr_n_i, XADC_15P,
        XADC_15N, XADC_7P, XADC_7N
    } = 100'bz;

endmodule

`default_nettype wire
