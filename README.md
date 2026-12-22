# PCXT for SpecNext

An 8088 PC/XT core for the ZX Spectrum Next. One source tree builds it for all three boards.

| Board | FPGA | Toolchain | Bitstream |
|---|---|---|---|
| KS1 (Issue 2) | `xc6slx16` | Xilinx ISE 14.7 | `core.bit` |
| KS2 (Issue 4) | `xc7a15tcsg324-1` | Vivado 2022.2 | `core2.bit` |
| KS3 (Issue 5) | `xc7a35tcsg324-2` | Vivado 2022.2 | `core3.bit` |

The PC reads and writes the whole SD card by sector, and shares the card's FAT32 filesystem with the Next.

## Source

```
git clone --recurse-submodules git@github.com:Xalior/PCXT-for-SpecNext.git
```

| Folder | Contents |
|---|---|
| `rtl/` | The PC, shared by all boards. `files.txt` is the one source list, and `config.vh` has the build options |
| `family/` | Clocks and the reboot to the Next, for Spartan-6 and for Artix-7 |
| `boards/` | The top level, pin file and build script of each board |
| `boot/` | The ROM that starts FreeDOS from the SD card |
| `dos/` | The script that makes the FreeDOS zip for the SD card |
| `machines/pcxt/` | `core.cfg`, for the core's folder on the SD card |
| `upstream/` | Submodules, never edited here |

`upstream/pcxt` is [PCXT for Spartan-6](https://github.com/spark2k06/PCXT_Xilinx_Spartan_6). A file that needs a change for the Next has its own version in `rtl/` or `family/`, and the build uses that one.

## Build

Run the script of the board from the top of the repository, with the vendor tool's environment loaded:

```
xtclsh boards/ks1/build.tcl
vivado -mode batch -source boards/ks2/build.tcl
vivado -mode batch -source boards/ks3/build.tcl
```

The bitstream and the reports go to `build/<board>/`. The build fails when timing is not met.

## SD card

The core's folder on the card is `/machines/pcxt/`. It holds the bitstream of the board and `core.cfg`.

`dos/build.py` makes `build/dos/freedos.zip`. Extract it into the root of the card, and the PC starts FreeDOS from it. `boot/README.md` says which cards the PC can start from, and `dos/README.md` says what is in the zip.

DOS can write to every file on the card, the Next's own files included. Use a copy of your card.

## Buttons

A short press of RESET restarts the PC. Hold RESET for a second and release it to go back to the Next.

## Licence

GPL-3, the licence of the upstream core. See `LICENSE`.
