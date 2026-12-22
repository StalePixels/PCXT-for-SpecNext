#!/bin/sh
# Assembles the boot sector into build/boot/. Needs NASM, or set NASM to a command that runs it.
# Run it from the top of the repository.
set -e
mkdir -p build/boot
${NASM:-nasm} -f bin -i upstream/freedos-kernel/boot/ -i upstream/freedos-kernel/hdr/ \
  -DXCPU=86 -Werror -o build/boot/boot32lb86.bin boot/boot32lb86.asm
