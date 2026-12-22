# How the PC boots

The PC starts FreeDOS from the FAT32 partition of the Next's SD card. The boot code is in a ROM in the core. The card needs `KERNEL.SYS` in its root folder and no boot code of its own. The ROM never writes to the card.

## What the card needs

- A size above 504 MB. The XTIDE BIOS gives LBA reads only for cards of that size.
- A partition table. FreeDOS finds no drive on a card with FAT32 from sector 0.
- A FAT32 partition of type 0Ch or 0Bh. The active flag is not needed.
- `KERNEL.SYS`, the FreeDOS FAT32 kernel for the 8086. It can be anywhere on the card, in one piece or in many.

With more than one partition, the ROM uses the one that FreeDOS calls C:. That is the first active primary partition with a FAT type. When none is active, it is the first one with a FAT type. FreeDOS reads `CONFIG.SYS` from C:, so the kernel has to come from the same partition. When C: is a FAT16 partition, the ROM shows a message and does not boot.

When something is missing, the ROM says what it is. A key press then restarts the PC and tries again.

The XTIDE BIOS shows its hotkeys for four seconds before the boot. Whatever is chosen there, the ROM boots from the SD card.

## The ROM image

The core has 16 KB of block RAM at EC000h. `xtide_boot.hex` fills it:

| Address | Size | Content |
|---|---|---|
| EC000h | 12 KB | XTIDE Universal BIOS r625, unchanged, from `upstream/pcxt/HW/common/xtide.hex` |
| EF000h | 4 KB | The boot ROM, `bootrom.asm` |

The system BIOS looks for a ROM at every 2 KB from C0000h to FDFFFh. It accepts one that starts with 55h AAh and has bytes that add up to 0, over the length in its third byte.

The boot ROM works with these two BIOS images only. The comment at the top of `bootrom.asm` says how it takes over from the XTIDE BIOS.

`boot/build.sh` makes `xtide_boot.hex` again. Run it from the top of the repository. It needs Python 3 and NASM. The FPGA builds need neither, because the image is in the repository.

## The boot sector

`boot32lb86.asm` is FreeDOS's FAT32 LBA boot sector for the 8086. FreeDOS's own version needs a 386. The PC does not need it on an SD card with the boot ROM in the core. It is for a disk that has to boot on an 8088 with only an XTIDE BIOS.

`boot/build.sh` makes it too, as `build/boot/boot32lb86.bin`. The boot sector and the ROM share their FAT32 code, `fat32lba.inc`.

Do not run the FreeDOS `SYS` on the SD card. The ROM does not need it, and it replaces the partition's boot sector.

## Licence

The boot sector, the ROM and their shared code are under the GPL, version 2 or newer, as in FreeDOS.
