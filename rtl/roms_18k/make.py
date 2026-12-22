#!/usr/bin/env python3
"""Writes the contents of the ROMs in rtl/roms_18k.v from the upstream files.

rtl/roms_18k/make.py

Run it again when upstream/pcxt changes one of the three files. Every file but
spi2ide_low.hex holds its contents more than once, so that the ROM needs an
18 Kbit block RAM.
"""
import pathlib
import re

HERE = pathlib.Path(__file__).resolve().parent
HW = HERE.parent.parent / "upstream/pcxt/HW"


def table(path, pattern, bases, size):
    """The words of a ROM, 0 where the upstream file gives no value."""
    words = [0] * size
    for address, value in re.findall(pattern, (HW / path).read_text()):
        words[int(address, bases[0])] = int(value, bases[1])
    return words


def write(name, words, digits):
    text = "".join(f"{word:0{digits}x}\n" for word in words)
    (HERE / name).write_text(text)


exp = table("jtopl/hdl/jtopl_exprom.v", r"explut_jt51\[8'd(\d+)\] = 10'd(\d+)", (10, 10), 256)
logsin = table("jtopl/hdl/jtopl_logsin.v", r"sinelut\[\s*8'd(\d+)\s*\]\s*=\s*12'h(\w+)", (10, 16), 256)
spi2ide = table("KFPC-XT/HDL/KFMMC/HDL/KFMMC_SPI2IDE_ROM.v",
                r"11'h(\w+): data_out = 12'h(\w+)", (16, 16), 2048)

write("exprom.hex", exp * 4, 3)
write("logsin.hex", logsin * 4, 3)
write("spi2ide_low.hex", [word & 0x1FF for word in spi2ide], 3)
write("spi2ide_high.hex", [word >> 9 for word in spi2ide] * 2, 1)
