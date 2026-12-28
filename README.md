# PCXT for SpecNext

An 8088 PC/XT core for the ZX Spectrum Next. One source tree builds it for all three boards.

**[The core's page](https://www.stalepixels.com/fpga/pcxt/)** says how to install and use it. On a Next with [SPUN](https://spun.nextbestnetwork.com/catalogue/srufyr):

```
.spun get srufyr
```

| Board | FPGA | Toolchain | Bitstream |
|---|---|---|---|
| KS1 (Issue 2) | `xc6slx16` | Xilinx ISE 14.7 | `core.bit` |
| KS2 (Issue 4) | `xc7a15tcsg324-1` | Vivado 2022.2 | `core2.bit` |
| KS3 (Issue 5) | `xc7a35tcsg324-2` | Vivado 2022.2 | `core3.bit` |

The core has an 8088, CGA graphics, a PC speaker, AdLib and Tandy sound, a serial mouse on COM1, EMS memory on a board with 2 MB, and a hard disk. The disk is the Next's SD card. The PC reads and writes the whole card by sector, and shares the card's FAT32 filesystem with the Next.

The PC runs on the shell of the StalePixels FPGA Framework. The shell gives it VGA, HDMI, the keyboards, the mouse port, the SRAM, the SD card and the menu. Sound goes to the analogue output, not to HDMI.

## Source

```
git clone --recurse-submodules https://github.com/StalePixels/PCXT-for-SpecNext.git
```

| Folder | Contents |
|---|---|
| `core/` | `core.ini`, the build description with the source list, and the timing constraints of the PC |
| `rtl/` | The parts of the PC that this project adds. `config.vh` has the build options |
| `boot/` | The ROM that starts FreeDOS from the SD card, and the script that writes the ROM files |
| `art/` | The core's picture in the Next's core menu, and the script that draws it (it needs Pillow) |
| `spun/` | The script that makes the package for SPUN, the Next's package manager |
| `docs/` | `design.md`: the limits of the design, with the reasons |
| `common/` | Submodule with the FreeDOS files and the FAT32 boot code, never edited here |
| `framework/` | Submodule with the shell, never edited here |
| `upstream/` | Submodules, never edited here |

`upstream/pcxt` is [PCXT for Spartan-6](https://github.com/spark2k06/PCXT_Xilinx_Spartan_6), from the branch `specnext` of [our fork](https://github.com/StalePixels/pcxt-chipset-for-SpecNext). The fork has the version of `Peripherals.v` for the Next. `upstream/freedos-kernel` is the [FreeDOS kernel](https://github.com/FDOS/kernel), from the same branch of [our fork](https://github.com/StalePixels/freedos-kernel-for-SpecNext), which adds a boot sector for the 8086.

The build options are in two files, `rtl/config.vh` and `upstream/pcxt/HW/KFPC-XT/HDL/config.vh`, because the tools look for the file beside the source that includes it. Keep them the same.

## Build

Run these commands from the top of the repository. The first and the last need Python 3. The others need the vendor tool's environment.

```
python3 framework/tools/shelltool.py prepare core
xtclsh framework/shell/boards/issue2/build.tcl core
vivado -mode batch -source framework/shell/boards/issue4/build.tcl -tclargs core
vivado -mode batch -source framework/shell/boards/issue5/build.tcl -tclargs core
python3 boot/romfiles.py core/build/out
```

`core/build/out/` then has everything for the core's folder on the SD card. A build ends with an error when timing is not met. `docs/design.md` says what to do then.

## SD card

The core's folder on the card is `/machines/pcxt/`. Copy the contents of `core/build/out/` into it:

| File | Use |
|---|---|
| `core.bit`, `core2.bit`, `core3.bit` | The bitstream of the board |
| `core.cfg` | Tells the Next firmware the name of the core and the ROM files to load |
| `xtide.bin`, `pcbios.bin` | The PC's two ROMs |
| `shell.cfg` | The shell's settings for the menu |
| `CREDITS.TXT`, `NOTICES.TXT` | The authors and licences of the parts. Keep them with the bitstreams |

`common/dos/build.py` makes `common/build/dos/freedos.zip`. Extract it into the root of the card, and the PC starts FreeDOS from it. `boot/README.md` says which cards the PC can start from, and [`common/dos/README.md`](https://github.com/StalePixels/dos-for-SpecNext/blob/main/dos/README.md) says what is in the zip.

DOS runs from the Next's own SD card, as drive C, and sees all the files on it.

### SPUN

`spun/build.py` makes `build/spun/pcxt-<version>.zip` from `core/build/out/` and the FreeDOS zip. In the package the core is in `pcxt.core/`, which SPUN installs to `/machines/pcxt/`. The FreeDOS zip is `bootdrive.zip`. It stays in the install directory, `/home/pcxt/`, and the user extracts it into the root of the card.

## Keyboard and mouse

A PS/2 keyboard and the Next's own keyboard both work, also at the same time. The Pause key of a PS/2 keyboard does nothing.

The Next's own keyboard types what is printed on its keys, for DOS with the US keyboard layout. SYMBOL SHIFT and a key give the symbol on that key. EXTEND is Ctrl and GRAPH is Alt. The README of `framework/` has the full layout, with the function keys, under PC symbols.

F12 changes the speed of the CPU. DOS never sees that key.

The keyboard and the mouse share the Next's PS/2 socket. The Next's `ps2` setting says which of its two ports is which.

## Buttons

- A short press of RESET restarts the PC. Hold RESET for a second and release it to go back to the Next.
- DRIVE opens the menu, with Resume, Reset core, Exit to Next and About. DRIVE again closes it.

## Licence

GPL-3, the licence of the upstream core. See `LICENSE`. [`boot/CREDITS.TXT`](boot/CREDITS.TXT) names the authors and licences of the parts, and where the PC BIOS and the XTIDE BIOS come from. The shell has its own licence, in [`framework/LICENSE`](framework/LICENSE).
