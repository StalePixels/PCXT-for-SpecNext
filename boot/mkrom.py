"""Joins the XTIDE BIOS and the boot ROM into the 16 KB image at EC000h.

mkrom.py <xtide.hex> <bootrom.bin> <output.hex>

The XTIDE BIOS goes in unchanged. The program stops when its image is not a
12 KB option ROM, or when it has anything in the 4 KB that the boot ROM uses.
"""
import sys

IMAGE_SIZE = 16384
XTIDE_SIZE = 12288
XTIDE_NAME = b"XTIDE Universal BIOS (XT)=-\0\0\0r625 "


def stop(text):
    sys.exit("mkrom.py: " + text)


def check_header(rom, size, name):
    if rom[:2] != b"\x55\xaa" or rom[2] * 512 != size:
        stop(f"{name} is not a {size} byte option ROM")


xtide_file, boot_file, out_file = sys.argv[1:]

with open(xtide_file) as f:
    words = f.read().split()
if any(len(w) != 2 for w in words):
    stop(f"{xtide_file} is not a list of bytes")
xtide = bytes(int(w, 16) for w in words)
if len(xtide) > IMAGE_SIZE:
    stop(f"{xtide_file} is larger than {IMAGE_SIZE} bytes")
if any(xtide[XTIDE_SIZE:]):
    stop(f"{xtide_file} uses the area of the boot ROM")
xtide = xtide[:XTIDE_SIZE]
check_header(xtide, XTIDE_SIZE, xtide_file)
if sum(xtide) % 256:
    stop(f"{xtide_file} has a wrong checksum")
if XTIDE_NAME not in xtide[:64]:
    stop(f"{xtide_file} is not XTIDE Universal BIOS r625 (XT)")

with open(boot_file, "rb") as f:
    boot = bytearray(f.read())
if len(boot) != IMAGE_SIZE - XTIDE_SIZE:
    stop(f"{boot_file} is not {IMAGE_SIZE - XTIDE_SIZE} bytes")
check_header(boot, len(boot), boot_file)
if boot[-1]:
    stop(f"{boot_file} has no room for the checksum")
boot[-1] = -sum(boot) % 256

image = xtide + boot
with open(out_file, "w", newline="\n") as f:
    for i in range(0, IMAGE_SIZE, 16):
        f.write(image[i:i + 16].hex(" ").upper() + "\n")

used = len(boot[:-1].rstrip(b"\0"))
print(f"{out_file}: boot ROM {used} bytes, {len(boot) - 1 - used} free")
