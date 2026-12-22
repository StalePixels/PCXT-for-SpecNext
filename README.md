# PCXT for SpecNext

An 8088 PC/XT core for the ZX Spectrum Next. One source tree builds it for all three boards.

| Board | FPGA | Toolchain | Bitstream |
|---|---|---|---|
| KS1 (Issue 2) | `xc6slx16` | Xilinx ISE 14.7 | `core.bit` |
| KS2 (Issue 4) | `xc7a15tcsg324-1` | Vivado 2022.2 | `core2.bit` |
| KS3 (Issue 5) | `xc7a35tcsg324-2` | Vivado 2022.2 | `core3.bit` |

The PC reads and writes the whole SD card by sector, and shares the card's FAT32 filesystem with the Next.

## Source

`upstream/pcxt` is [PCXT for Spartan-6](https://github.com/spark2k06/PCXT_Xilinx_Spartan_6), as a submodule. It is never edited here. A file that needs a change for the Next has its own version in this repository, and the build uses that one.

```
git clone --recurse-submodules git@github.com:Xalior/PCXT-for-SpecNext.git
```

## Licence

GPL-3, the licence of the upstream core. See `LICENSE`.
