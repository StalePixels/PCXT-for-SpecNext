-- PCXT for SpecNext: the PC as a core of the FPGA framework's shell.
-- SPDX-License-Identifier: GPL-3.0-or-later
--
-- clk(0) is 28.571 MHz for the display and every shell signal but the SRAM
-- port, clk(1) is 100 MHz for the CPU and the SRAM port, and clk(2) is 50 MHz
-- for the chipset. They come from one PLL.
--
-- The PC stays in reset until the shell gives it the SD card. The SD card
-- controller is part of the PC, so it is idle for the same time.

library ieee;
use ieee.std_logic_1164.all;

use work.core_build_pkg.all;

entity core_top is
   port (
      clk    : in  std_logic_vector(CORE_CLOCKS - 1 downto 0);
      reset  : in  std_logic;

      ce_pix : out std_logic;
      R      : out std_logic_vector(7 downto 0);
      G      : out std_logic_vector(7 downto 0);
      B      : out std_logic_vector(7 downto 0);
      HSync  : out std_logic;
      VSync  : out std_logic;
      HBlank : out std_logic;
      VBlank : out std_logic;

      AUDIO_L : out std_logic_vector(15 downto 0);
      AUDIO_R : out std_logic_vector(15 downto 0);
      AUDIO_S : out std_logic;

      joystick_0 : in  std_logic_vector(31 downto 0);
      joystick_1 : in  std_logic_vector(31 downto 0);
      ps2_key    : in  std_logic_vector(10 downto 0);
      keyb_row   : out std_logic_vector(7 downto 0);
      keyb_col   : in  std_logic_vector(6 downto 0);
      nmi_press  : in  std_logic;
      settings   : in  std_logic_vector(4 downto 0);

      ioctl_download : in  std_logic;
      ioctl_index    : in  std_logic_vector(7 downto 0);
      ioctl_addr     : in  std_logic_vector(26 downto 0);
      ioctl_dout     : in  std_logic_vector(7 downto 0);
      ioctl_wr       : in  std_logic;
      ioctl_wait     : out std_logic;

      sram_ready : in  std_logic;
      sram_req   : out std_logic;
      sram_we    : out std_logic;
      sram_addr  : out std_logic_vector(20 downto 0);
      sram_be    : out std_logic_vector(1 downto 0);
      sram_din   : out std_logic_vector(15 downto 0);
      sram_done  : in  std_logic;
      sram_dout  : in  std_logic_vector(15 downto 0);

      sd_grant : in  std_logic;
      sd_cs_n  : out std_logic;
      sd_sclk  : out std_logic;
      sd_mosi  : out std_logic;
      sd_miso  : in  std_logic;

      ps2_b_clk_i   : in  std_logic;
      ps2_b_dat_i   : in  std_logic;
      ps2_b_clk_low : out std_logic;
      ps2_b_dat_low : out std_logic
   );
end entity;

architecture rtl of core_top is

   component pc_core is
      port (
         clk_100       : in  std_logic;
         clk_50        : in  std_logic;
         clk_vga       : in  std_logic;
         reset         : in  std_logic;
         hold          : in  std_logic;
         sram_ready    : in  std_logic;
         sram_req      : out std_logic;
         sram_we       : out std_logic;
         sram_addr     : out std_logic_vector(19 downto 0);
         sram_be       : out std_logic_vector(1 downto 0);
         sram_wdata    : out std_logic_vector(15 downto 0);
         sram_done     : in  std_logic;
         sram_rdata    : in  std_logic_vector(15 downto 0);
         key_event     : in  std_logic_vector(10 downto 0);
         mouse_clk_i   : in  std_logic;
         mouse_clk_low : out std_logic;
         mouse_dat_i   : in  std_logic;
         mouse_dat_low : out std_logic;
         sd_cs_n       : out std_logic;
         sd_sclk       : out std_logic;
         sd_mosi       : out std_logic;
         sd_miso       : in  std_logic;
         cga_r         : out std_logic_vector(5 downto 0);
         cga_g         : out std_logic_vector(5 downto 0);
         cga_b         : out std_logic_vector(5 downto 0);
         cga_hs        : out std_logic;
         cga_vs_n      : out std_logic;
         cga_hblank    : out std_logic;
         cga_vblank    : out std_logic;
         cga_fetch     : out std_logic;
         cga_tandy_16  : out std_logic;
         audio         : out std_logic_vector(14 downto 0)
      );
   end component;

   component pc_video is
      port (
         clk_vga      : in  std_logic;
         cga_fetch    : in  std_logic;
         cga_tandy_16 : in  std_logic;
         cga_hs       : in  std_logic;
         cga_vs_n     : in  std_logic;
         cga_hblank   : in  std_logic;
         cga_vblank   : in  std_logic;
         ce_pix       : out std_logic;
         hsync        : out std_logic;
         vsync        : out std_logic;
         hblank       : out std_logic;
         vblank       : out std_logic
      );
   end component;

   signal hold         : std_logic;
   signal cga_r        : std_logic_vector(5 downto 0);
   signal cga_g        : std_logic_vector(5 downto 0);
   signal cga_b        : std_logic_vector(5 downto 0);
   signal cga_hs       : std_logic;
   signal cga_vs_n     : std_logic;
   signal cga_hblank   : std_logic;
   signal cga_vblank   : std_logic;
   signal cga_fetch    : std_logic;
   signal cga_tandy_16 : std_logic;
   signal sample       : std_logic_vector(14 downto 0);
   signal sound        : std_logic_vector(15 downto 0);

begin

   hold <= not sd_grant;

   pc : pc_core
   port map (
      clk_100       => clk(1),
      clk_50        => clk(2),
      clk_vga       => clk(0),
      reset         => reset,
      hold          => hold,
      sram_ready    => sram_ready,
      sram_req      => sram_req,
      sram_we       => sram_we,
      sram_addr     => sram_addr(19 downto 0),
      sram_be       => sram_be,
      sram_wdata    => sram_din,
      sram_done     => sram_done,
      sram_rdata    => sram_dout,
      key_event     => ps2_key,
      mouse_clk_i   => ps2_b_clk_i,
      mouse_clk_low => ps2_b_clk_low,
      mouse_dat_i   => ps2_b_dat_i,
      mouse_dat_low => ps2_b_dat_low,
      sd_cs_n       => sd_cs_n,
      sd_sclk       => sd_sclk,
      sd_mosi       => sd_mosi,
      sd_miso       => sd_miso,
      cga_r         => cga_r,
      cga_g         => cga_g,
      cga_b         => cga_b,
      cga_hs        => cga_hs,
      cga_vs_n      => cga_vs_n,
      cga_hblank    => cga_hblank,
      cga_vblank    => cga_vblank,
      cga_fetch     => cga_fetch,
      cga_tandy_16  => cga_tandy_16,
      audio         => sample
   );

   sram_addr(20) <= '0';

   video : pc_video
   port map (
      clk_vga      => clk(0),
      cga_fetch    => cga_fetch,
      cga_tandy_16 => cga_tandy_16,
      cga_hs       => cga_hs,
      cga_vs_n     => cga_vs_n,
      cga_hblank   => cga_hblank,
      cga_vblank   => cga_vblank,
      ce_pix       => ce_pix,
      hsync        => HSync,
      vsync        => VSync,
      hblank       => HBlank,
      vblank       => VBlank
   );

   R <= cga_r & cga_r(5 downto 4);
   G <= cga_g & cga_g(5 downto 4);
   B <= cga_b & cga_b(5 downto 4);

   -- the PC's sample is offset binary
   sound   <= (not sample(14)) & sample(13 downto 0) & '0';
   AUDIO_L <= sound;
   AUDIO_R <= sound;
   AUDIO_S <= '1';

   -- the PC uses the event view only, and no download port
   keyb_row   <= (others => '1');
   ioctl_wait <= '0';

end architecture;
