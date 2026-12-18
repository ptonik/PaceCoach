#!/usr/bin/env python3
"""Render the three No Notes slashes on a dark tile for the CSP sidebar.

Pure standard library, no image packages needed:
    python3 tools/make_icon.py
"""

import math
import os
import struct
import zlib

SIZE = 128
BG = (16, 17, 18)
GOLD = (255, 213, 57)


def stripes(x, y):
    """Match the 37 by 20 mark on the session replay at small sizes."""
    unit = SIZE / 48
    top = SIZE / 2 - 10 * unit
    bottom = SIZE / 2 + 10 * unit
    # Undo the 8/20 shear, then measure perpendicular to each slanted edge.
    offset = x - (SIZE - 37 * unit) / 2 - (bottom - y) * 0.4
    across = min(abs(offset - (3.5 + 11 * i) * unit) for i in range(3))
    inside = min(y - top, bottom - y, (3.5 * unit - across) / math.hypot(1, 0.4))
    return max(0.0, min(1.0, inside + 0.5))


def rounded_alpha(x, y, radius):
    """Coverage of a rounded square filling the whole image."""
    cx = min(max(x, radius), SIZE - radius)
    cy = min(max(y, radius), SIZE - radius)
    d = math.hypot(x - cx, y - cy)
    return max(0.0, min(1.0, radius - d + 0.5))


def main():
    s = SIZE
    rows = []
    for y in range(SIZE):
        row = bytearray([0])
        for x in range(SIZE):
            fx, fy = x + 0.5, y + 0.5
            alpha = rounded_alpha(fx, fy, 0.2 * s)
            ink = stripes(fx, fy)
            r = BG[0] + (GOLD[0] - BG[0]) * ink
            g = BG[1] + (GOLD[1] - BG[1]) * ink
            b = BG[2] + (GOLD[2] - BG[2]) * ink
            row += bytes((int(r), int(g), int(b), int(alpha * 255)))
        rows.append(bytes(row))

    def chunk(kind, data):
        body = kind + data
        return struct.pack('>I', len(data)) + body + struct.pack('>I', zlib.crc32(body) & 0xFFFFFFFF)

    png = b'\x89PNG\r\n\x1a\n'
    png += chunk(b'IHDR', struct.pack('>IIBBBBB', SIZE, SIZE, 8, 6, 0, 0, 0))
    png += chunk(b'IDAT', zlib.compress(b''.join(rows), 9))
    png += chunk(b'IEND', b'')

    out = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'icon.png')
    with open(out, 'wb') as f:
        f.write(png)
    print('wrote', os.path.normpath(out), len(png), 'bytes')


if __name__ == '__main__':
    main()
