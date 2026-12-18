#!/usr/bin/env python3
"""Prepare 3Q P1-T01 permanent-flash payloads from the OpenWrt build.

Usage: make_install_chunks.py <sysupgrade.bin> <loader.uImage> <outdir>

Writes:
  fwconcat0.bin  0x530000 bytes -> flash 0x050000 (mtd "fwconcat0")
  fwconcat1.bin  0x0f0000 bytes -> flash 0x590000 (mtd "fwconcat1")
  fwconcat2.bin  0x150000 bytes -> flash 0x690000 (mtd "fwconcat2")
  loader.bin     0x010000 bytes -> flash 0x580000 (mtd "loader")
  manifest.txt
"""
import hashlib
import os
import struct
import sys

FWCONCAT0_SIZE = 0x530000
FWCONCAT1_SIZE = 0x0F0000
FWCONCAT2_SIZE = 0x150000
TOTAL_SIZE = FWCONCAT0_SIZE + FWCONCAT1_SIZE + FWCONCAT2_SIZE
LOADER_SIZE = 0x10000


def sha256(data):
    return hashlib.sha256(data).hexdigest()


def parse_uimage(data):
    if len(data) < 64:
        return None
    magic, hcrc, timestamp, size, load, ep, dcrc, os_, arch, typ, comp, name = (
        struct.unpack(">IIIIIIIBBBB32s", data[:64])
    )
    if magic != 0x27051956:
        return {"magic": f"0x{magic:08x}", "valid": False}
    return {
        "valid": True,
        "hcrc": f"0x{hcrc:08x}",
        "size": f"0x{size:08x}",
        "load": f"0x{load:08x}",
        "entry": f"0x{ep:08x}",
        "dcrc": f"0x{dcrc:08x}",
        "comp": comp,
        "name": name.split(b"\0", 1)[0].decode("latin1"),
        "total_size": f"0x{64 + size:x}",
    }


def main():
    if len(sys.argv) != 4:
        print(__doc__)
        sys.exit(1)
    sysup_path, loader_path, outdir = sys.argv[1:4]
    os.makedirs(outdir, exist_ok=True)

    sysup = open(sysup_path, "rb").read()
    if len(sysup) > TOTAL_SIZE:
        raise SystemExit(
            f"sysupgrade image too large: 0x{len(sysup):x} > 0x{TOTAL_SIZE:x}"
        )

    parts = []
    specs = [
        ("fwconcat0.bin", 0, FWCONCAT0_SIZE, 0x050000),
        ("fwconcat1.bin", FWCONCAT0_SIZE, FWCONCAT1_SIZE, 0x590000),
        ("fwconcat2.bin", FWCONCAT0_SIZE + FWCONCAT1_SIZE, FWCONCAT2_SIZE, 0x690000),
    ]
    for name, offset, size, flash_off in specs:
        chunk = sysup[offset:offset + size]
        if len(chunk) < size:
            chunk = chunk + b"\xff" * (size - len(chunk))
        path = os.path.join(outdir, name)
        open(path, "wb").write(chunk)
        parts.append((name, flash_off, size, sha256(chunk)))

    loader = open(loader_path, "rb").read()
    info = parse_uimage(loader)
    if not info or not info["valid"]:
        raise SystemExit(f"{loader_path} is not a valid uImage: {info}")
    if len(loader) > LOADER_SIZE:
        raise SystemExit(f"loader too large: 0x{len(loader):x}")
    loader_padded = loader + b"\xff" * (LOADER_SIZE - len(loader))
    lpath = os.path.join(outdir, "loader.bin")
    open(lpath, "wb").write(loader_padded)
    parts.append(("loader.bin", 0x580000, LOADER_SIZE, sha256(loader_padded)))

    lines = [
        f"sysupgrade: {os.path.basename(sysup_path)} size=0x{len(sysup):x} "
        f"({len(sysup)} bytes) sha256={sha256(sysup)}",
        f"loader uImage: {info}",
        "",
        "file            flash_off  size      sha256",
    ]
    for name, flash_off, size, digest in parts:
        lines.append(f"{name:<15} 0x{flash_off:06x}  0x{size:06x} {digest}")
    manifest = "\n".join(lines) + "\n"
    open(os.path.join(outdir, "manifest.txt"), "w").write(manifest)
    with open(os.path.join(outdir, "sha256sum.txt"), "w") as f:
        for name, _flash_off, _size, digest in parts:
            f.write(f"{digest}  {name}\n")
    print(manifest)


if __name__ == "__main__":
    main()
