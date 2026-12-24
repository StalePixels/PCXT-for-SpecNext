# FreeDOS for the SD card

`build.py` makes `build/dos/freedos.zip`. Extract the zip into the root of the Next's SD card. The PC then starts FreeDOS from the card as drive C.

The core's boot ROM loads `KERNEL.SYS`, so the card needs no boot sector. `boot/README.md` says which cards it can start from.

## Build

```
dos/build.py
```

It needs Python 3 and nothing else. It downloads each package from a fixed address, checks its SHA-256, and stops if the value is wrong. It keeps the downloads in `build/dos/dl/`.

## What goes on the card

These two files must be in the root:

- `KERNEL.SYS`, because the boot ROM looks for it there.
- `FDCONFIG.SYS`, because the kernel looks for it there.

Everything else is in the folder `FREEDOS`:

| File | Use |
|---|---|
| `COMMAND.COM` | The command prompt |
| `AUTOEXEC.BAT` | Commands that run at each start |
| `USE!UMBS.SYS` | Makes the RAM from D0000h to EBFFFh available as UMB memory |
| `CTMOUSE.EXE` | Driver for a PS/2 mouse, or a serial mouse on COM1 |
| `ATTRIB.COM` | Shows and changes file attributes |
| `CHOICE.EXE` | Asks for a key in a batch file |
| `EDIT.EXE`, `EDIT.HLP` | Text editor and its help |
| `FIND.COM` | Finds text in files |
| `MEM.EXE` | Shows the memory in use |
| `MODE.COM` | Sets the screen and the serial port |
| `MORE.EXE` | Shows text one page at a time |
| `XCOPY.EXE` | Copies files and folders |
| `COPYING.TXT`, `SOURCES.TXT` | Licence, and where the source code is |

A program that changes `C:\AUTOEXEC.BAT` has no effect here. Make its changes in `C:\FREEDOS\AUTOEXEC.BAT`.

## Take care of the Next's files

DOS sees all the files on the card, and the Next needs them.

- Keep your DOS files in folders of their own.
- Do not rename, move or change the Next's files from DOS. DOS sees only their short names, and the long names are lost.
- Wait for the prompt before you reset the PC or remove the power.
- Do not add `FDISK`, `FORMAT`, `SYS`, `DEFRAG` or a disk repair tool. They can damage the card for the Next.

## EMS memory

The zip has no EMS driver. The driver for this hardware is Lo-tech's LTEMM, and its licence is not a free one.

You can add it yourself on a board with 2 MB or more:

1. Copy `upstream/pcxt/hdd/LTEMM-r01/LTEMM1MB.EXE` to `FREEDOS` on the card.
2. In `FDCONFIG.SYS`, add this line after the `USE!UMBS.SYS` line:

```
DEVICEHIGH=\FREEDOS\LTEMM1MB.EXE /P:C000 /X /N
```

Do not add it on a KS1 with 1 MB. That board has no EMS memory, but the driver still reports 1 MB, and programs that use it lose their data.

## 8086 programs only

The CPU is an 8088, and many FreeDOS programs need a later one. Check a program before you add it here.

- Most of the files are from the 8086 set of the FreeDOS 1.4 Floppy Edition.
- `KERNEL.SYS` is the 8086 FAT32 build of kernel 2046, from the kernel's own release. The Floppy Edition has kernel 2043, which has faults in how it writes to a full disk.
- `COMMAND.COM` is the "kswap" version from the FreeCOM release. The version in the Floppy Edition swaps to XMS memory, which an 8088 does not have.
- `CTMOUSE.EXE` is version 1.9. Version 2.1 beta 4, which is in FreeDOS 1.4, uses 80286 instructions.

## Licences

The programs are under the GPL, version 2, except `USE!UMBS.SYS`, which is in the public domain. If you publish the zip, publish the source packages listed in `SOURCES.TXT` with it.
