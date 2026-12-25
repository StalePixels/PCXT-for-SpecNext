#!/bin/sh
# Assembles the boot ROM and the boot sector into build/boot/, and makes
# boot/xtide_boot.hex, the ROM image that the FPGA builds use.
# Needs Python 3 and NASM, or set NASM to a command that runs it.
# Run it from the top of the repository.
set -e
mkdir -p build/boot
${NASM:-nasm} -f bin -i boot/ -i upstream/freedos-kernel/boot/ -i upstream/freedos-kernel/hdr/ \
  -i common/third_party/freedos-kernel/boot/ -DXCPU=86 -Werror -o build/boot/boot32lb86.bin \
  upstream/freedos-kernel/boot/boot32lb86.asm
${NASM:-nasm} -f bin -i boot/ -i common/third_party/freedos-kernel/boot/ -Werror \
  -o build/boot/bootrom.bin boot/bootrom.asm
python3 boot/mkrom.py upstream/pcxt/HW/common/xtide.hex build/boot/bootrom.bin boot/xtide_boot.hex
