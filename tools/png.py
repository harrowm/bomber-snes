#!/usr/bin/env python3
"""ppm -> png, scaled: png.py in.ppm out.png [sx sy]"""
import sys, zlib, struct
d = open(sys.argv[1], 'rb').read()
hdr, rest = d.split(b'\n255\n', 1)
w, h = map(int, hdr.split(b'\n')[1].split())
sx, sy = (int(sys.argv[3]), int(sys.argv[4])) if len(sys.argv) > 4 else (4, 3)
rows = []
for y in range(h):
    row = bytearray()
    for x in range(w):
        row += rest[(y*w+x)*3:(y*w+x)*3+3] * sx
    rows += [b'\0' + bytes(row)] * sy
def ch(t, b):
    return struct.pack('>I', len(b)) + t + b + struct.pack('>I', zlib.crc32(t + b))
open(sys.argv[2], 'wb').write(b'\x89PNG\r\n\x1a\n' + ch(b'IHDR', struct.pack('>IIBBBBB', w*sx, h*sy, 8, 2, 0, 0, 0)) + ch(b'IDAT', zlib.compress(b''.join(rows))) + ch(b'IEND', b''))
