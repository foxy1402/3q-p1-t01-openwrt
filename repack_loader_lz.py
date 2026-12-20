#!/usr/bin/env python3
"""Repack the ath79 loader-okli uImage with a U-Boot-compatible LZMA stream.

Usage: repack_loader_lz.py <in-loader-uimage> <out-uimage>

The vendor U-Boot's LZMA decoder rejects the props byte (0x6d) produced by
the OpenWrt image build.  Re-encode the decompressed loader payload with
lc=3, lp=0, pb=2 (props 0x5d), dict 0x800000, explicit uncompressed size,
and rebuild the uImage header with the same load/entry/name/os/arch/type/comp.
"""
import hashlib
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
    (magic, hcrc, ts, size, load, ep, dcrc, os_, arch, typ, comp, name) = (
        struct.unpack(">IIIIIIIBBBB32s", d[:64])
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
    print("in", len(d), "payload", len(payload), "usize", len(raw),
          "props=0x%02x" % payload[0],
          "raw_sha256", hashlib.sha256(raw).hexdigest())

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
          hex(int.from_bytes(lz[5:13], "little")), "props=0x%02x" % lz[0])

    # deterministic: SOURCE_DATE_EPOCH when set, else the input's timestamp
    out_ts = int(os.environ.get("SOURCE_DATE_EPOCH", ts))
    nhdr = struct.pack(">IIIIIIIBBBB", 0x27051956, 0, out_ts,
                       len(lz), load, ep, 0, os_, arch, typ, comp)
    nhdr += name.ljust(32, b"\0")
    assert len(nhdr) == 64
    nhdr = nhdr[:24] + struct.pack(">I", crc32(lz)) + nhdr[28:]
    nhdr = nhdr[:4] + struct.pack(">I", crc32(nhdr)) + nhdr[8:]

    open(out_path, "wb").write(nhdr + lz)
    v = open(out_path, "rb").read()
    vh = struct.unpack(">IIIIIIIBBBB32s", v[:64])
    check = bytearray(v[:64]); check[4:8] = b"\0\0\0\0"
    assert crc32(bytes(check)) == vh[1], "header crc mismatch"
    assert crc32(v[64:64 + vh[3]]) == vh[6], "data crc mismatch"
    vdata = bytearray(v[64:64 + vh[3]]); vdata[5:13] = b"\xff" * 8
    vraw = lzma.decompress(bytes(vdata), format=lzma.FORMAT_ALONE)
    assert vraw == raw, "roundtrip mismatch"
    print("wrote", out_path, len(v), "verified OK")


if __name__ == "__main__":
    main()
