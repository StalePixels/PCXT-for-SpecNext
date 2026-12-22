#!/usr/bin/env python3
"""Downloads the FreeDOS packages, checks them, and makes build/dos/freedos.zip."""

import gzip
import hashlib
import io
import re
import struct
import urllib.request
import zipfile
from pathlib import Path

HERE = Path(__file__).resolve().parent
OUT = HERE.parent / "build" / "dos"
IBIBLIO = "https://www.ibiblio.org/pub/micro/pc-stuff/freedos/files"
GITHUB = "https://github.com/FDOS"

DOWNLOADS = {
    "floppy": (
        f"{IBIBLIO}/distributions/1.4/FD14-FloppyEdition.zip",
        "45b1fa7c52dd996c3bfa5e352ffcd410781b952a6ad629f15a4c9ec4bbaefc5a",
    ),
    "kernel": (
        f"{GITHUB}/kernel/releases/download/ke2046/ke2046_86f32.zip",
        "72bc3cf6a075cb2d91679687be3e726eff6f4dcbdd768faf958dd1b9f865c294",
    ),
    "freecom": (
        f"{GITHUB}/freecom/releases/download/com086/English.zip",
        "42093a00286f66bf922eebd8204a3b74b429f4c6973cd960ae1ab52ce80b4bd5",
    ),
    "ctmouse": (
        f"{IBIBLIO}/dos/mouse/1.9/ctmous19.zip",
        "fd54371ea41be20ef092f29c68abe112324a074a2e09e57289988869236f57bf",
    ),
    "umb": (
        "https://raw.githubusercontent.com/spark2k06/PCXT_Xilinx_Spartan_6/"
        "d3ed7165e28c0239703f19badbd1b302c40eb688/hdd/USE!UMBS.SYS",
        "662d48b31018aed153b3501085588e9fea97a8b7ca8b0926558aca3e573f278f",
    ),
}

# Name in the zip: (download, file in it). For the Floppy Edition the file is "package:path".
CONTENTS = {
    "KERNEL.SYS": ("kernel", "bin/kernel.sys"),
    "FREEDOS/COMMAND.COM": ("freecom", "kswap/command.com"),
    "FREEDOS/USE!UMBS.SYS": ("umb", None),
    "FREEDOS/CTMOUSE.EXE": ("ctmouse", "CTMOUSE.EXE"),
    "FREEDOS/ATTRIB.COM": ("floppy", "attrib:BIN/ATTRIB.COM"),
    "FREEDOS/CHOICE.EXE": ("floppy", "choice:BIN/CHOICE.EXE"),
    "FREEDOS/EDIT.EXE": ("floppy", "edit:BIN/EDIT.EXE"),
    "FREEDOS/EDIT.HLP": ("floppy", "edit:BIN/EDIT.HLP"),
    "FREEDOS/FIND.COM": ("floppy", "find:BIN/FIND.COM"),
    "FREEDOS/MEM.EXE": ("floppy", "mem:BIN/MEM.EXE"),
    "FREEDOS/MODE.COM": ("floppy", "mode:BIN/MODE.COM"),
    "FREEDOS/MORE.EXE": ("floppy", "more:BIN/MORE.EXE"),
    "FREEDOS/XCOPY.EXE": ("floppy", "xcopy:BIN/XCOPY.EXE"),
    "FREEDOS/COPYING.TXT": ("floppy", "kernel:DOC/KERNEL/COPYING"),
}

# Text files from this folder.
LOCAL = {
    "FDCONFIG.SYS": "FDCONFIG.SYS",
    "FREEDOS/AUTOEXEC.BAT": "AUTOEXEC.BAT",
    "FREEDOS/SOURCES.TXT": "SOURCES.TXT",
}


def fetch(name):
    """Returns the bytes of a download. A copy in build/dos/dl/ is used if its SHA-256 is right."""
    url, want = DOWNLOADS[name]
    path = OUT / "dl" / url.rsplit("/", 1)[1]
    if path.exists() and hashlib.sha256(path.read_bytes()).hexdigest() == want:
        return path.read_bytes()
    print("Downloading", url)
    request = urllib.request.Request(url, headers={"User-Agent": "Mozilla/5.0"})
    with urllib.request.urlopen(request, timeout=60) as reply:
        data = reply.read()
    got = hashlib.sha256(data).hexdigest()
    if got != want:
        raise SystemExit(f"{url}\n  SHA-256 is {got}\n  expected   {want}")
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(data)
    return data


def fat12_root(image):
    """Returns {name: bytes} for the root directory of a FAT12 floppy image."""
    sector, per_cluster, reserved, fats, entries = struct.unpack_from("<HBHBH", image, 11)
    fat_size = struct.unpack_from("<H", image, 22)[0]
    fat = image[reserved * sector :]
    root = (reserved + fats * fat_size) * sector
    data = root + entries * 32
    cluster_size = per_cluster * sector
    files = {}
    for at in range(root, data, 32):
        entry = image[at : at + 32]
        if entry[0] == 0:
            break
        if entry[0] == 0xE5 or entry[11] & 0x18:  # deleted, volume label, long name or folder
            continue
        cluster, size = struct.unpack_from("<HI", entry, 26)
        parts = []
        while 2 <= cluster < 0xFF0:
            start = data + (cluster - 2) * cluster_size
            parts.append(image[start : start + cluster_size])
            pair = struct.unpack_from("<H", fat, cluster * 3 // 2)[0]
            cluster = pair >> 4 if cluster & 1 else pair & 0xFFF
        name = entry[:8].decode("ascii").rstrip() + "." + entry[8:11].decode("ascii").rstrip()
        files[name.upper()] = b"".join(parts)[:size]
    return files


def slicer_signature(data):
    """The checksum that Slicer stores for each file."""
    value = 0
    for byte in data:
        value = ((value << 1 | value >> 31) & 0xFFFFFFFF) ^ byte
    return value


class FloppyEdition:
    """The Slicer archive that is split over the 1.44 MB disks of the FreeDOS Floppy Edition.

    An archive part is a list of chunks: a 16-bit type, a 32-bit size, then the data. The first
    part has a text header before them, which ends with 1Ah.
    """

    CATEGORY, FOLDER, FILE, VERIFY = 3, 4, 5, 6
    FILE_HEADER = "<iHIIHHIii"

    def __init__(self, data):
        parts = {}
        with zipfile.ZipFile(io.BytesIO(data)) as archive:
            for name in archive.namelist():
                if re.fullmatch(r"144m/x86DSK\d+\.img", name):
                    parts.update(fat12_root(archive.read(name)))
        names = sorted(parts, key=lambda n: -1 if n.endswith("SAF") else int(n[-3:]))
        self.files = {}
        folders, by_id, category = {}, {}, ""
        for name in names:
            part = parts[name]
            at = part.index(b"\x1a") + 1 if name.endswith("SAF") else 0
            while at + 6 <= len(part):
                kind, size = struct.unpack_from("<HI", part, at)
                if size < 6:
                    break
                body = part[at + 6 : at + size]
                at += size
                if kind == self.CATEGORY:
                    category = self.text(body, 0)
                elif kind == self.FOLDER:
                    folders[struct.unpack_from("<i", body)[0]] = self.text(body, 10)
                elif kind == self.FILE:
                    key, _, _, offset, packed, _, _, _, folder = struct.unpack_from(self.FILE_HEADER, body)
                    start = struct.calcsize(self.FILE_HEADER)
                    file_name = self.text(body, start)
                    if offset == 0:
                        path = (folders.get(folder, "") + "/" + file_name).replace("\\", "/").strip("/")
                        by_id[key] = {"packed": packed, "data": b""}
                        self.files[f"{category.split(',')[-1]}:{path}".upper()] = by_id[key]
                    if offset != len(by_id[key]["data"]):
                        raise SystemExit(f"Floppy Edition: a part of {file_name} is missing")
                    by_id[key]["data"] += body[start + len(file_name) + 1 :]
                elif kind == self.VERIFY:
                    key, signature = struct.unpack_from("<iI", body)
                    by_id[key]["signature"] = signature

    @staticmethod
    def text(body, start):
        return body[start : body.index(b"\0", start)].decode("cp437")

    def read(self, name):
        entry = self.files[name.upper()]
        if slicer_signature(entry["data"]) != entry["signature"]:
            raise SystemExit(f"Floppy Edition: {name} has a bad checksum")
        return gzip.decompress(entry["data"]) if entry["packed"] else entry["data"]


def main():
    downloads = {name: fetch(name) for name in DOWNLOADS}
    floppy = FloppyEdition(downloads["floppy"])
    files = {}
    for target, (source, name) in CONTENTS.items():
        if source == "floppy":
            files[target] = floppy.read(name)
        elif name is None:
            files[target] = downloads[source]
        else:
            with zipfile.ZipFile(io.BytesIO(downloads[source])) as archive:
                files[target] = archive.read(name)
    for target, name in LOCAL.items():
        # DOS text files have CR LF line ends.
        files[target] = b"\r\n".join((HERE / name).read_bytes().splitlines()) + b"\r\n"

    for target in files:
        for part in target.split("/"):
            if not re.fullmatch(r"[A-Z0-9!]{1,8}(\.[A-Z0-9]{1,3})?", part):
                raise SystemExit(f"{target} is not an 8.3 name")

    result = OUT / "freedos.zip"
    with zipfile.ZipFile(result, "w", zipfile.ZIP_DEFLATED, compresslevel=9) as archive:
        for target in sorted(files):
            info = zipfile.ZipInfo(target, (2026, 1, 1, 0, 0, 0))
            info.compress_type = zipfile.ZIP_DEFLATED
            info.external_attr = 0o644 << 16
            archive.writestr(info, files[target])
            print(f"{len(files[target]):7}  {target}")
    print(f"{result.stat().st_size:7}  {result.relative_to(HERE.parent)}")


if __name__ == "__main__":
    main()
