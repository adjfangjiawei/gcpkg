#!/usr/bin/env python3
"""Generate a minimal valid 2x2 RGBA QOI image for testing qoiconv CLI."""
import struct
import sys


def write_sample_qoi(path: str) -> None:
    # QOI header: magic "qoif", width=2, height=2, channels=4, colorspace=0 (sRGB)
    header = b"qoif" + struct.pack(">IIBB", 2, 2, 4, 0)
    # 4 explicit RGBA pixels (tag 0xFF + r,g,b,a)
    pixels = [
        (255, 0, 0, 255),
        (0, 255, 0, 255),
        (0, 0, 255, 255),
        (255, 255, 0, 255),
    ]
    body = b"".join(bytes([0xFF, r, g, b, a]) for (r, g, b, a) in pixels)
    trailer = b"\x00\x00\x00\x00\x00\x00\x00\x01"
    with open(path, "wb") as f:
        f.write(header + body + trailer)


if __name__ == "__main__":
    write_sample_qoi(sys.argv[1])
