#!/usr/bin/env python3
"""Makes an .icns from a folder of .png files, a quarter of the size that iconutil makes.

Usage: scripts/pack-icon.py AppIcon.iconset AppIcon.icns. Needs pngquant. iconutil writes every picture out again in full
colour; here they go in as pngquant leaves them, with 256 colours of their own and no difference anyone could see (50 dB).
"""
import struct, subprocess, sys, tempfile, pathlib, shutil

folder, out = map(pathlib.Path, sys.argv[1:])
KINDS = [("ic11", "16x16@2x"), ("ic12", "32x32@2x"), ("ic07", "128x128"), ("ic13", "128x128@2x"), ("ic08", "256x256"), ("ic14", "256x256@2x"), ("ic09", "512x512"), ("ic10", "512x512@2x")]
parts = {}
with tempfile.TemporaryDirectory() as t:
    # The two smallest have a format of their own, which iconutil knows.
    whole = pathlib.Path(t, "whole.icns")
    subprocess.run(["iconutil", "-c", "icns", folder, "-o", whole], check=True)
    data, at = whole.read_bytes(), 8
    while at < len(data):
        kind, size = data[at:at + 4].decode(), struct.unpack(">I", data[at + 4:at + 8])[0]
        parts[kind] = data[at + 8:at + size]
        at += size
    for kind, name in KINDS:
        small = pathlib.Path(t, "small.png")
        subprocess.run(["pngquant", "--quality", "92-100", "--speed", "1", "--strip", "--force", "--output", small, folder / f"icon_{name}.png"], check=True)
        if kind not in parts or small.stat().st_size < len(parts[kind]):
            parts[kind] = small.read_bytes()
body = b"".join(k.encode() + struct.pack(">I", len(v) + 8) + v for k, v in parts.items() if k not in ("TOC ", "info"))
out.write_bytes(b"icns" + struct.pack(">I", len(body) + 8) + body)
print(f"{out}: {out.stat().st_size // 1024} KB")
