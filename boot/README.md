# How the PC boots

The PC starts FreeDOS from the FAT32 partition of the Next's SD card. The boot code is in a ROM of the PC. The card needs `KERNEL.SYS` in its root folder and no boot code of its own. The ROM never writes to the card.

## What the card needs

- A size above 504 MB. The XTIDE BIOS gives LBA reads only for cards of that size.
- A partition table. FreeDOS finds no drive on a card with FAT32 from sector 0.
- A FAT32 partition of type 0Ch or 0Bh. The active flag is not needed.
- `KERNEL.SYS`, the FreeDOS FAT32 kernel for the 8086. It can be anywhere on the card, in one piece or in many.

With more than one partition, the ROM uses the one that FreeDOS calls C:. That is the first active primary partition with a FAT type. When none is active, it is the first one with a FAT type. FreeDOS reads `CONFIG.SYS` from C:, so the kernel has to come from the same partition. When C: is a FAT16 partition, the ROM shows a message and does not boot.

When something is missing, the ROM says what it is. A key press then restarts the PC and tries again.

The XTIDE BIOS shows its hotkeys for four seconds before the boot. Whatever is chosen there, the ROM boots from the SD card.

## The ROM image

The boot ROM is in a 16 KB ROM at EC000h. `xtide_boot.hex` is its image:

| Address | Size | Content |
|---|---|---|
| EC000h | 12 KB | XTIDE Universal BIOS r625, unchanged, from `upstream/pcxt/HW/common/xtide.hex` |
| EF000h | 4 KB | The boot ROM, `bootrom.asm` |

The system BIOS looks for a ROM at every 2 KB from C0000h to FDFFFh. It accepts one that starts with 55h AAh and has bytes that add up to 0, over the length in its third byte.

The boot ROM works with these two BIOS images only. The comment at the top of `bootrom.asm` says how it takes over from the XTIDE BIOS.

`boot/build.sh` makes `xtide_boot.hex` again. Run it from the top of the repository. It needs Python 3 and NASM. A build of the core does not need NASM, because the image is in the repository.

## Where the ROMs come from

The PC has two ROMs, this one and the PC BIOS, 8 KB at FE000h. They are files in the core's folder on the SD card. `boot/romfiles.py` writes them:

| File | Size | Page | PC address |
|---|---|---|---|
| `xtide.bin` | 16 KB | 8 | EC000h |
| `pcbios.bin` | 8 KB | 9 | FE000h |

This is what happens at the start:

1. The Next firmware reads the `resource=` lines of `core.cfg` and loads each file into a 16 KB page of the SRAM. Then it starts the core.
2. The core copies both files to their PC addresses and checks them, while the PC is in reset.
3. The shell reads its settings from the SD card and gives the card to the PC. The PC then starts.

The core copies the files only once after the FPGA starts. The PC uses the pages as its own RAM afterwards, so a short RESET keeps the copies and does not read the pages again. No program can write to the two ROM areas.

The check finds a missing file and most damaged ones. The bytes of each file must add up to 0. `xtide.bin` has to start with 55h AAh, and `pcbios.bin` needs a far jump, EAh, at 1FF0h. A sum of one byte misses about one in 256 random errors. When a file is not right, the PC stays in reset and the first line of the screen says so. Look for these causes:

- `core.cfg` is not from this core and has no `resource=` lines.
- A ROM file is damaged.
- The core did not start from the Next firmware.

When a file is not on the card at all, the Next firmware shows ERROR and does not start the core.

The pages have to be below 16. The original board has a floating address line, so pages 16 to 31 can lose their contents while the FPGA loads a new core. `core/core.ini` and `rtl/start_sequencer.v` both have the page numbers.

## The boot sector

`upstream/freedos-kernel/boot/boot32lb86.asm` is FreeDOS's FAT32 LBA boot sector for the 8086. FreeDOS's own version needs a 386. The PC does not need it on an SD card with the boot ROM in the PC. It is for a disk that has to boot on an 8088 with only an XTIDE BIOS.

`boot/build.sh` makes it too, as `build/boot/boot32lb86.bin`. The boot sector and the ROM share their FAT32 code, `common/third_party/freedos-kernel/boot/fat32lba.inc`.

Do not run the FreeDOS `SYS` on the SD card. The ROM does not need it, and it replaces the partition's boot sector.

## Licence

The boot sector, the ROM and their shared code are under the GPL, version 2 or newer, as in FreeDOS.

The first 12 KB of `xtide_boot.hex` are the XTIDE Universal BIOS r625, copyright 2009-2010 by Tomi Tilli and 2011-2023 by the XTIDE Universal BIOS Team. It is under the GPL, version 2 or newer. Its source is at <https://www.xtideuniversalbios.org/>, revision 625.
