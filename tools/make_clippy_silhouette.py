#!/usr/bin/env python3
"""Draws the clippy_jumpscare sign's silhouette: Clippy's wire, without his eyes and brows, as a
human-sized black shape in three glitched frames side by side (Sprite3D hframes = 3).
The wire's path is traced from Godot/win95/office/assistant/clippy_rest.png, in its pixels.
Usage: make_clippy_silhouette.py out.png"""
import math
import random
import struct
import sys
import zlib

SCALE = 3  # texture pixels per pixel of clippy_rest.png
RADIUS = 1.6  # the wire's half width, in clippy_rest pixels
LEFT, TOP, WIDTH, HEIGHT = 29, 0, 32, 66  # the part of clippy_rest that the wire covers
PAD = 8  # room for the glitch's sideways shifts, in texture pixels
FRAMES = 3
INK = (8, 6, 10, 255)
STATIC = (70, 72, 80, 255)


def arc(cx, cy, rx, ry, start, end, steps=24):
    return [(cx + rx * math.cos(start + (end - start) * i / steps), cy + ry * math.sin(start + (end - start) * i / steps)) for i in range(steps + 1)]


# One wire, end to end, as a gem clip bends it; y grows downward.
PATH = (
    [(38.5, 29.5), (38.5, 43.0)]
    + arc(44.0, 43.0, 5.5, 5.5, math.pi, 0.0)  # the inner bend
    + [(50.0, 28.0), (51.5, 19.0), (53.0, 12.0)]
    + arc(45.75, 9.0, 7.25, 6.5, 0.0, -math.pi)  # over the top
    + [(37.5, 14.0), (34.5, 25.0), (34.5, 52.0)]
    + arc(44.5, 52.0, 9.75, 10.0, math.pi, 0.0)  # the outer bend
    + [(54.5, 31.0)]
)


def on_wire(x, y):
    for (ax, ay), (bx, by) in zip(PATH, PATH[1:]):
        dx, dy = bx - ax, by - ay
        t = max(0.0, min(1.0, ((x - ax) * dx + (y - ay) * dy) / (dx * dx + dy * dy or 1.0)))
        if math.hypot(x - ax - t * dx, y - ay - t * dy) <= RADIUS:
            return True
    return False


def shape():
    w, h = WIDTH * SCALE, HEIGHT * SCALE
    return [[on_wire(LEFT + (x + 0.5) / SCALE, TOP + (y + 0.5) / SCALE) for x in range(w)] for y in range(h)]


# One frame of the glitch: bands of rows slide sideways, a few rows drop out, one band shows static.
def glitch(mask, rng):
    h, w = len(mask), len(mask[0])
    shift = [0] * h
    for _ in range(rng.randint(4, 6)):
        y0, n = rng.randrange(h), rng.randint(2, 12)
        dx = rng.choice((-1, 1)) * rng.randint(2, PAD)
        for y in range(y0, min(h, y0 + n)):
            shift[y] = dx
    dropped = {rng.randrange(h) for _ in range(rng.randint(3, 6))}
    static_top = rng.randrange(h - 10)
    static = range(static_top, static_top + rng.randint(3, 8))
    frame = [[(0, 0, 0, 0)] * (w + 2 * PAD) for _ in range(h)]
    for y in range(h):
        if y in dropped:
            continue
        for x in range(w):
            if mask[y][x]:
                frame[y][x + PAD + shift[y]] = STATIC if y in static and rng.random() < 0.35 else INK
    return frame


def write_png(path, rows):
    h, w = len(rows), len(rows[0])
    raw = b"".join(b"\x00" + bytes(c for px in row for c in px) for row in rows)
    chunk = lambda tag, data: struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data))
    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0)) + chunk(b"IDAT", zlib.compress(raw, 9)) + chunk(b"IEND", b"")
    with open(path, "wb") as f:
        f.write(png)


def main():
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    rng = random.Random(356)
    mask = shape()
    frames = [glitch(mask, rng) for _ in range(FRAMES)]
    write_png(sys.argv[1], [sum((f[y] for f in frames), []) for y in range(len(mask))])


main()
