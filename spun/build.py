#!/usr/bin/env python3
"""Makes the SPUN package, build/spun/pcxt-<version>.zip.

spun/build.py [<core folder> [<FreeDOS zip>]]

<core folder> has the files for /machines/pcxt, and is core/build/out unless
another is given. <FreeDOS zip> is common/build/dos/freedos.zip unless another is
given, and common/dos/build.py makes that one.

SPUN has names of its own in the root of a package:

    pcxt.core/      goes to /machines/pcxt/
    everything else stays in the install directory, which is /home/pcxt
    unless the user chooses another: bootdrive.zip, the FreeDOS files for the
    root of the card, and README.TXT
"""
import pathlib
import re
import sys
import zipfile

HERE = pathlib.Path(__file__).resolve().parent
TOP = HERE.parent
CORE_FILES = ("core.bit", "core2.bit", "core3.bit", "core.cfg", "shell.cfg",
              "xtide.bin", "pcbios.bin", "CREDITS.TXT", "NOTICES.TXT", "core.nxi")
LIMIT = 4 * 1024 * 1024         # of a package on SPUN

core = pathlib.Path(sys.argv[1]) if len(sys.argv) > 1 else TOP / "core" / "build" / "out"
dos = pathlib.Path(sys.argv[2]) if len(sys.argv) > 2 else TOP / "common" / "build" / "dos" / "freedos.zip"
text = (TOP / "core" / "core.ini").read_text()
version = re.search(r"^version = (\S+)$", text, re.M)[1]

files = {f"pcxt.core/{name}": core / name for name in CORE_FILES}
files["bootdrive.zip"] = dos
files["README.TXT"] = HERE / "README.TXT"
missing = [str(path) for path in files.values() if not path.is_file()]
if missing:
    sys.exit("spun/build.py: missing " + ", ".join(missing))
if not (HERE / "README.TXT").read_text().isascii():
    sys.exit("spun/build.py: README.TXT must be plain ASCII")

out = TOP / "build" / "spun" / f"pcxt-{version}.zip"
out.parent.mkdir(parents=True, exist_ok=True)
with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED, compresslevel=9) as package:
    for name, path in files.items():
        info = zipfile.ZipInfo(name, (2026, 1, 1, 0, 0, 0))
        info.compress_type = zipfile.ZIP_DEFLATED
        info.external_attr = 0o644 << 16
        package.writestr(info, path.read_bytes())
if out.stat().st_size > LIMIT:
    sys.exit(f"spun/build.py: {out.name} is larger than 4 MB")
print(out)
