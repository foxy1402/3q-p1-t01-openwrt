#!/usr/bin/env python3
"""Repack an ath79 initramfs uImage with a U-Boot-compatible LZMA1 stream.

Usage: repack_initramfs_lz.py <in-initramfs-uimage> <out-uimage>

The OpenWrt build compresses the kernel/initramfs with LZMA properties that
U-Boot's unlzma rejects (props 0x6d).  Re-encode the uncompressed payload
with lc=3, lp=0, pb=2 (props 0x5d), dict 0x800000, explicit uncompressed
size, and wrap it back into an identical uImage header.
"""
import lzma
import struct
import os
import sys
import zlib


def crc32(data):
    return zlib.crc32(data) & 0xFFFFFFFF


def main():
    if len(sys.argv) != 3:
        print(__doc__)
        sys.exit(1)
    in_path, out_path = sys.argv[1:3]
    d = open(in_path, "rb").read()
    hdr = d[:64]
    (magic, hcrc, ts, size, load, ep, dcrc, os_, arch, typ, comp, name) = (
        struct.unpack(">IIIIIIIBBBB32s", hdr)
    )
    if magic != 0x27051956:
        raise SystemExit("not a uImage")
    payload = d[64:64 + size]
    if len(payload) != size:
        raise SystemExit("truncated uImage")
    trailing = d[64 + size:]
    if trailing.strip(b"\xff\x00"):
        raise SystemExit(f"{len(trailing)} unexpected trailing bytes; refusing to drop them")

    raw = lzma.decompress(payload, format=lzma.FORMAT_ALONE)
    print("in", len(d), "payload", len(payload),
          "usize", len(raw), "sha256", __import__("hashlib").sha256(raw).hexdigest())

    filters = [{
        "id": lzma.FILTER_LZMA1,
        "dict_size": 0x800000,
        "lc": 3,
        "lp": 0,
        "pb": 2,
    }]
    lz = lzma.compress(raw, format=lzma.FORMAT_ALONE, filters=filters)
    hdr13 = bytearray(lz[:13])
    if hdr13[0] != 0x5D:
        raise SystemExit("unexpected lzma props 0x%02x" % hdr13[0])
    if int.from_bytes(hdr13[5:13], "little") == 0xFFFFFFFFFFFFFFFF:
        hdr13[5:13] = len(raw).to_bytes(8, "little")
        lz = bytes(hdr13) + lz[13:]
    print("out lzma", len(lz), "usize field",
          hex(int.from_bytes(lz[5:13], "little")))

    # deterministic: SOURCE_DATE_EPOCH when set, else the input's timestamp
    out_ts = int(os.environ.get("SOURCE_DATE_EPOCH", ts))
    nhdr = struct.pack(">IIIIIIIBBBB", 0x27051956, 0, out_ts,
                       len(lz), load, ep, 0, os_, arch, typ, comp)
    nhdr += name.ljust(32, b"\0")
    assert len(nhdr) == 64
    nhdr = nhdr[:24] + struct.pack(">I", crc32(lz)) + nhdr[28:]
    nhdr = nhdr[:4] + struct.pack(">I", crc32(nhdr)) + nhdr[8:]

    open(out_path, "wb").write(nhdr + lz)

    # Verify by re-reading and decompressing
    v = open(out_path, "rb").read()
    vh = struct.unpack(">IIIIIIIBBBB32s", v[:64])
    check = bytearray(v[:64])
    check[4:8] = b"\0\0\0\0"
    assert crc32(bytes(check)) == vh[1], "header crc mismatch"
    assert crc32(v[64:64 + vh[3]]) == vh[6], "data crc mismatch"
    vraw_data = bytearray(v[64:64 + vh[3]])
    vraw_data[5:13] = b"\xff" * 8  # liblzma wants unknown size for alone streams
    vraw = lzma.decompress(bytes(vraw_data), format=lzma.FORMAT_ALONE)
    assert len(vraw) == int.from_bytes(v[64 + 5:64 + 13], "little"), "size mismatch"
    assert vraw == raw, "roundtrip mismatch"
    print("wrote", out_path, len(v), "verified OK")


if __name__ == "__main__":
    main()
