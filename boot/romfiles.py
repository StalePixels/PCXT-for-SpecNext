#!/usr/bin/env python3
"""Writes the two ROM files that the core loads at the start.

boot/romfiles.py [<folder>]

Writes xtide.bin (16 KB) and pcbios.bin (8 KB) to <folder>, or to build/boot/.
CREDITS.TXT goes beside them. They go in the core's folder on the SD card, beside core.cfg. The program stops
when an image is not one that the core accepts.
"""
import pathlib
import sys

TOP = pathlib.Path(__file__).resolve().parent.parent

# file, image, size, and the bytes that rtl/start_sequencer.v looks for
FILES = (
    ("xtide.bin", "boot/xtide_boot.hex", 16384, 0, b"\x55\xaa"),
    ("pcbios.bin", "upstream/pcxt/HW/common/pcxt31.hex", 8192, 0x1FF0, b"\xea"),
)

out = pathlib.Path(sys.argv[1]) if len(sys.argv) > 1 else TOP / "build" / "boot"
out.mkdir(parents=True, exist_ok=True)

for name, image, size, mark_at, mark in FILES:
    data = bytes(int(word, 16) for word in (TOP / image).read_text().split())
    if len(data) != size:
        sys.exit(f"romfiles.py: {image} is not {size} bytes")
    if data[mark_at:mark_at + len(mark)] != mark or sum(data) % 256:
        sys.exit(f"romfiles.py: {image} is not a ROM that the core accepts")
    (out / name).write_bytes(data)
    print(out / name)

(out / "CREDITS.TXT").write_text((TOP / "boot" / "CREDITS.TXT").read_text())
