# FAT32 boot sector for an 8088

`boot32lb86.asm` is a version of FreeDOS's FAT32 LBA boot sector that uses only 8086 instructions. FreeDOS's own version needs a 386. It boots a FreeDOS kernel from anywhere on the card, above 8 GB included.

It needs a disk BIOS with INT 13h function 42h. The XTIDE BIOS in the PCXT core has it for cards larger than 504 MB.

Build it from the top of the repository with `boot/build.sh`. The result is `build/boot/boot32lb86.bin`.

Do not run the standard FreeDOS `SYS` on the card. It contains the 386 boot sector and writes that over this one.

The source is under the GPL, version 2 or newer, as in FreeDOS.
