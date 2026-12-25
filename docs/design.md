# Design notes

These are the limits that the PC works within, and the reason for each one. The README says how to build it, `boot/README.md` how it boots, and `common/dos/README.md` what is on the card.

Facts about the Next's boards, the FPGA tools and the shell are in the README of `framework/`.

## Clocks

| Clock | Use |
|---|---|
| 100 MHz | CPU and SRAM port |
| 50 MHz | Chipset, sound, SD card controller, start sequencer |
| 28.571 MHz | CGA. A pixel of an 80-column line is two of these clocks |

One PLL makes all three, so their edges have a fixed relation. The build times the paths between them. A 28.571 MHz edge and an edge of the other two can be 5 ns apart, so a signal that crosses goes from register to register, with no logic between.

The 14.3 MHz bus clock of the CPU is not a real clock. It is a signal that passes through 50 MHz registers, and the CPU and the chipset look for its edges.

### Why the CPU needs 100 MHz

Do not lower this clock to meet timing.

- **Bus edges.** Through the 50 MHz registers, a high or low phase of the bus clock can be as short as 20 ns. After a falling edge, the bus unit of the CPU (`biu_max.v`) takes one clock to check READY and then waits for the rising edge. It has to be there two clocks after the falling edge. Two clocks fit in 20 ns at 100 MHz and not below. A slower CPU misses the edge and takes its data late.
- **Instruction times.** The microcode loads a delay for each instruction, and the bus unit counts it down in CPU clocks. A slower clock makes the instructions slower than on a real 8088.

### What limits the KS1

The slowest paths start at the microcode block RAM, go through the operand multiplexers and the adder of the CPU, and end at its registers. They are all inside `mcl86_eu_core.v`, an upstream file. A nearly full chip makes them longer, because the placer cannot keep the parts together.

The placement therefore decides if the KS1 meets timing. The placer starts from a cost table, a number from 1 to 100. Any change to the design, a comment excepted, can need another one:

1. Build with the present number.
2. When timing is not met, look at the failing paths in the timing report. Paths in our own files need a change there. A cost table does not help them for long.
3. When only the paths above fail, try other numbers. Several builds can run at the same time. Keep the number with the most slack.

The number is `cost_table` in `core/core.ini`.

### The CPU's data bus on the KS2

On the KS2 the longest path goes from the chipset to the CPU's data input, `ad_in_int_reg`. It crosses from 50 MHz to 100 MHz and has 10 ns. Do not give it two clocks. In a memory read the bus is still for 80 ns before the CPU takes the data, but in an I/O read it can be still for only 20 ns, and the input register uses 10 ns of that.

### Block RAM on the KS1

`rtl/roms_18k.v` replaces three small upstream ROMs. ISE puts ROMs of that size in 9 Kbit block RAMs, and their start-up contents are not defined on a Spartan-6. Those of an 18 Kbit block RAM are. A new ROM or a RAM with start-up contents needs the same care. The map report gives the number of `RAMB8BWER`, and only RAMs without start-up contents can be among them.

## SRAM

The display and the CPU share one 16-bit SRAM. `rtl/sram_arbiter.v` decides who goes next, and the SRAM port of the shell does the access. The port has the pins and their timing.

### The display deadline

The CGA asks for a word every 560 ns and takes the first byte 70 ns after it asks. It cannot wait. The longest way there is:

| Time | Step |
|---|---|
| 10 ns | The arbiter sees the request |
| 10 ns | The address reaches the registers in the pads |
| 30 ns | The SRAM reads |
| 10 ns | The port gives the word to the arbiter |
| 60 ns | The word is ready |

That leaves 10 ns. The port must be free when the request comes, so the arbiter starts no CPU access in the 40 ns before it. The longest access, a write, takes 40 ns. A port with more delay than this breaks the display.

### Why a write never has a moving address

A write lasts 40 ns. The address and the chip select change at its start, write enable goes low 10 ns later and high again after another 20 ns, and the address then holds for the last 10 ns. An access that has started always finishes, also when a display request or a reset comes. The address can therefore never change while write enable is low, and a write cannot reach a wrong cell.

## Memory map

| PC address | Content |
|---|---|
| 00000h to 9FFFFh | RAM |
| B8000h to BFFFFh | CGA memory |
| C0000h to CFFFFh | EMS page frame, four windows of 16 KB |
| D0000h to EBFFFh | RAM that DOS uses as UMB memory |
| EC000h to EFFFFh | XTIDE BIOS and boot ROM, 16 KB |
| FE000h to FFFFFh | PC BIOS, 8 KB |
| 100000h to 1FFFFFh of the SRAM | EMS memory, 64 pages of 16 KB. The CPU sees it only through the page frame |

The start sequencer looks for SRAM above 1 MB and turns EMS on only when it is there.

Both ROMs are in the SRAM, and `Peripherals.v` in `upstream/pcxt/HW/KFPC-XT/HDL/` refuses writes to them. It checks the SRAM address and not the CPU address, because the Tandy page registers can map B8000h into the ROM areas.

### Pages that the Next firmware fills

The Next firmware can load files into the first 512 KB of the SRAM, in pages of 16 KB, before it starts the core.

| Page | SRAM address | Content |
|---|---|---|
| 8 | 20000h | `xtide.bin` |
| 9 | 24000h | `pcbios.bin` |

Use pages 0 to 15 only. The original board has a floating address line, so pages 16 to 31 can lose their contents while the FPGA loads a new core.

These pages are part of the PC's RAM. `rtl/start_sequencer.v` takes what it needs from them before the CPU starts, once after the FPGA starts.

## SD card

- **Size.** The XTIDE BIOS gives LBA reads only for cards above 504 MB, and the boot ROM needs them. The disk interface has 28-bit sector addresses, so the PC reaches the first 128 GiB of a card.
- **Clock.** The card's clock is 6.25 MHz. The controller lowers the clock on one 50 MHz edge and the core takes the data 70 ns later. The FPGA's output, the card and the board, with a second card on the same lines, have to fit in that time. The next faster rate that the controller can make is 12.5 MHz. It leaves 30 ns, which is not enough.
- **Owner.** The shell uses the card first and then gives it to the PC. The PC stays in reset until then. The shell never takes the card back.

## FreeDOS

- The CPU is an 8088. Every program on the card has to be an 8086 build, the kernel and `COMMAND.COM` included.
- Do not run `SYS` on the card. The boot ROM loads `KERNEL.SYS` itself, and `SYS` replaces the boot sector of the Next's card.

## Submodules

`common/`, `framework/` and `upstream/` are never edited here. To change the shell, change it in its own repository, prove it there, and then move the pin of `framework/` to that commit. A changed upstream file goes to the branch `specnext` of our fork of its project, and the pin in `upstream/` moves to that commit.
