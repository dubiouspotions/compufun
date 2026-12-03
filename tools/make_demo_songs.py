#!/usr/bin/env python3
"""Writes CompuTrack's two test songs, original and synthesized here: ctdemo.mod, a 4-channel
ProTracker MOD (kick, snare, bass, square lead, hi-hat), and afterhrs.xm, a 5-channel FastTracker 2
XM. Between them they use every effect that moves the song's timing (Fxx speed and BPM, Dxx, Bxx,
E6x, EEx), so that the rendered OGGs check CompuTrack's row timing. Render them afterwards with
tools/render_modules.sh.
Usage: make_demo_songs.py Godot/tests/songs"""
import math
import os
import random
import struct
import sys

# ProTracker periods, finetune 0: C-1 to B-3.
PERIODS = [856, 808, 762, 720, 678, 640, 604, 570, 538, 508, 480, 453,
           428, 404, 381, 360, 339, 320, 302, 285, 269, 254, 240, 226,
           214, 202, 190, 180, 170, 160, 151, 143, 135, 127, 120, 113]
NAMES = ["C-", "C#", "D-", "D#", "E-", "F-", "F#", "G-", "G#", "A-", "A#", "B-"]
RATE = 8287  # Hz, the rate at which a MOD sample plays at C-2 (period 428)


def semitone(name):
    """'A-2' -> semitones above C-0."""
    return NAMES.index(name[:2]) + 12 * int(name[2])


def to_s8(samples):
    return bytes((max(-128, min(127, int(round(s * 127)))) & 0xFF) for s in samples)


# --- the samples, as floats in -1..1 ---

def kick():
    out, phase = [], 0.0
    for i in range(2200):
        t = i / RATE
        phase += 2 * math.pi * (45 + 110 * math.exp(-t * 28)) / RATE
        out.append(math.sin(phase) * math.exp(-t * 9))
    return out


def snare(rng):
    out = []
    for i in range(1800):
        t = i / RATE
        out.append(0.7 * rng.uniform(-1, 1) * math.exp(-t * 16) + 0.5 * math.sin(2 * math.pi * 185 * t) * math.exp(-t * 30))
    return out


def hihat(rng):
    out, last = [], 0.0
    for i in range(500):
        noise = rng.uniform(-1, 1)
        out.append((noise - last) * 0.6 * math.exp(-i / 90))  # the difference keeps the highs
        last = noise
    return out


def saw(cycle):
    return [0.8 * (2 * i / cycle - 1) for i in range(cycle)]


def square(cycle):
    return [0.6 if i < cycle // 2 else -0.6 for i in range(cycle)]


# --- ProTracker MOD ---

def mod_cell(sample=0, note=None, effect=0, param=0):
    period = PERIODS[semitone(note) - 12] if note else 0
    return bytes([(sample & 0xF0) | (period >> 8), period & 0xFF, ((sample & 0x0F) << 4) | effect, param])


def mod_pattern(rows):
    """rows: {row: {channel: (sample, note, effect, param)}} -> 1024 bytes."""
    out = bytearray()
    for row in range(64):
        for channel in range(4):
            out += mod_cell(*rows.get(row, {}).get(channel, (0, None, 0, 0)))
    return bytes(out)


def put(rows, row, channel, sample=0, note=None, effect=0, param=0):
    rows.setdefault(row, {})[channel] = (sample, note, effect, param)


KICK, SNARE, BASS, LEAD, HAT = 1, 2, 3, 4, 5
CHORDS = ["A-1", "F-1", "C-1", "G-1"]
LEAD_1 = [(0, "A-2"), (4, "C-3"), (8, "E-3"), (12, "D-3"), (16, "C-3"), (20, "A-2"), (24, "G-2"), (28, "A-2"),
          (32, "G-2"), (36, "E-2"), (40, "G-2"), (44, "C-3"), (48, "B-2"), (52, "G-2"), (56, "D-3"), (60, "B-2")]
LEAD_2 = [(0, "E-3"), (2, "D-3"), (4, "C-3"), (8, "A-2"), (16, "F-2"), (18, "A-2"), (20, "C-3"), (24, "F-3"),
          (32, "E-3"), (34, "C-3"), (36, "G-2"), (40, "E-2"), (48, "D-3"), (50, "B-2"), (52, "G-2"), (56, "B-2")]


def groove(lead=None):
    rows = {}
    for row in range(64):
        if row % 16 in (0, 10):
            put(rows, row, 0, KICK, "C-2")
        elif row % 8 == 4:
            put(rows, row, 0, SNARE, "C-2")
        if row % 2 == 0:
            put(rows, row, 3, HAT, "C-3", 0xC, 0x20 if row % 4 == 0 else 0x0C)
        chord = CHORDS[row // 16]
        if row % 16 in (0, 3, 6, 8, 11, 14):
            octave_up = row % 16 in (6, 14)
            note = chord[:2] + str(int(chord[2]) + (1 if octave_up else 0))
            put(rows, row, 1, BASS, note)
    for row, note in lead or []:
        put(rows, row, 2, LEAD, note)
    return rows


def write_mod(path):
    rng = random.Random(1995)
    samples = [
        ("kick", kick(), 64, 0, 0),
        ("snare", snare(rng), 48, 0, 0),
        ("saw bass", saw(64), 44, 0, 32),
        ("square lead", square(32), 30, 0, 16),
        ("hihat", hihat(rng), 40, 0, 0),
        ("", [], 0, 0, 0),
        ("CompuTrack demo song", [], 0, 0, 0),
        ("for CompuFun, 1995", [], 0, 0, 0),
    ]
    header = bytearray(b"CompuTrack demo".ljust(20, b"\0"))
    data = bytearray()
    for i in range(31):
        name, wave, volume, loop_start, loop_words = samples[i] if i < len(samples) else ("", [], 0, 0, 0)
        raw = to_s8(wave)
        if len(raw) % 2:
            raw += b"\0"
        header += name.encode("ascii").ljust(22, b"\0")
        header += struct.pack(">HBBHH", len(raw) // 2, 0, volume, loop_start, loop_words if loop_words else 1)
        data += raw

    p0 = groove()
    p1 = groove(LEAD_1)
    p2 = groove(LEAD_2)
    put(p2, 0, 3, HAT, "C-3", 0xF, 0x05)  # speed 5
    put(p2, 32, 3, HAT, "C-3", 0xD, 0x00)  # break to the next order's row 0
    p3 = groove(LEAD_1[:8])
    put(p3, 0, 2, LEAD, "A-2", 0xE, 0x60)  # loop start
    put(p3, 15, 2, 0, None, 0xE, 0x61)  # loop back once
    put(p3, 31, 2, 0, None, 0xE, 0xE1)  # this row lasts twice as long
    put(p3, 32, 3, HAT, "C-3", 0xF, 0x8C)  # 140 BPM
    put(p3, 32, 2, LEAD, "A-2")
    patterns = [p0, p1, p2, p3]
    orders = [0, 1, 2, 1, 3]

    header += bytes([len(orders), 127]) + bytes(orders).ljust(128, b"\0") + b"M.K."
    with open(path, "wb") as f:
        f.write(bytes(header) + b"".join(mod_pattern(p) for p in patterns) + bytes(data))


# --- FastTracker 2 XM ---

def xm_note(name):
    return semitone(name) + 1  # 1 is C-0


def xm_pattern(rows, count, channels):
    """rows: {row: {channel: (note, instrument, volume, effect, param)}}; 0 is empty in each field."""
    packed = bytearray()
    for row in range(count):
        for channel in range(channels):
            fields = rows.get(row, {}).get(channel, (0, 0, 0, 0, 0))
            flags = 0x80 | sum(1 << i for i, v in enumerate(fields) if v)
            packed.append(flags)
            packed += bytes(v for v in fields if v)
    return struct.pack("<IBHH", 9, 0, count, len(packed)) + bytes(packed)


def xm_instrument(name, wave, volume, loop, relative_note):
    raw = to_s8(wave)
    delta, last = bytearray(), 0
    for b in raw:
        delta.append((b - last) & 0xFF)
        last = b
    head = struct.pack("<I", 263) + name.encode("ascii").ljust(22, b"\0") + bytes([0]) + struct.pack("<H", 1)
    head += struct.pack("<I", 40) + bytes(96 + 48 + 48 + 14) + struct.pack("<HH", 0, 0)
    head = head.ljust(263, b"\0")
    sample = struct.pack("<III", len(raw), 0, len(raw) if loop else 0)
    sample += struct.pack("<BbBBbB", volume, 0, 1 if loop else 0, 0x80, relative_note, 0)
    sample += name.encode("ascii").ljust(22, b"\0")
    return head + sample + bytes(delta)


def write_xm(path):
    rng = random.Random(1996)
    channels = 5
    # At C-4 a sample plays at 8363 Hz; relative notes put the loops near the MOD's pitches.
    instruments = [
        ("kick", kick(), 64, False, 0),
        ("snare", snare(rng), 44, False, 0),
        ("saw bass", saw(64), 48, True, 0),
        ("square lead", square(32), 28, True, 0),
        ("hihat", hihat(rng), 36, False, 12),
    ]

    def groove_xm(rows_count, lead):
        rows = {}

        def cell(row, channel, note, instrument, volume=0, effect=0, param=0):
            rows.setdefault(row, {})[channel] = (xm_note(note) if note else 0, instrument, volume, effect, param)
        for row in range(rows_count):
            if row % 8 == 0:
                cell(row, 0, "C-4", 1)
            elif row % 8 == 4:
                cell(row, 1, "C-4", 2, 0x10 + 48)
            if row % 2 == 1:
                cell(row, 4, "C-4", 5, 0x10 + (40 if row % 4 == 1 else 20))
            chord = ["D-2", "A#1", "F-2", "C-2"][(row // 8) % 4]
            if row % 4 in (0, 3):
                cell(row, 2, chord, 3, 0x10 + 56)
        for row, note in lead:
            cell(row, 3, note, 4, 0x10 + 40)
        return rows, cell

    p0, _ = groove_xm(32, [(0, "D-4"), (4, "F-4"), (8, "A-4"), (14, "G-4"), (16, "F-4"), (20, "E-4"), (24, "C-4"), (28, "D-4")])
    p1, cell1 = groove_xm(32, [(0, "A-4"), (6, "G-4"), (8, "F-4"), (12, "D-4"), (16, "C-5"), (20, "A-4")])
    cell1(0, 3, "A-4", 4, 0x10 + 40, 0xF, 120)  # 120 BPM
    cell1(24, 4, None, 0, 0, 0xD, 0x08)  # break to the next order's row 8
    p2, cell2 = groove_xm(48, [(0, "D-4"), (8, "F-4"), (16, "A-4"), (24, "D-5"), (40, "A-4")])
    cell2(0, 4, None, 0, 0, 0xF, 3)  # speed 3
    cell2(47, 4, None, 0, 0, 0xB, 0)  # back to the start: the song ends there
    patterns = [(p0, 32), (p1, 32), (p2, 48)]
    orders = [0, 1, 0, 2]

    header = b"Extended Module: " + b"After hours".ljust(20, b"\0") + b"\x1a" + b"CompuTrack 1.0".ljust(20, b" ")
    header += struct.pack("<HIHHHHHHHH", 0x0104, 276, len(orders), 0, channels, len(patterns), len(instruments), 1, 4, 100)
    header += bytes(orders).ljust(256, b"\0")
    body = b"".join(xm_pattern(rows, count, channels) for rows, count in patterns)
    body += b"".join(xm_instrument(*i) for i in instruments)
    with open(path, "wb") as f:
        f.write(header + body)


def main():
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    write_mod(os.path.join(sys.argv[1], "ctdemo.mod"))
    write_xm(os.path.join(sys.argv[1], "afterhrs.xm"))


if __name__ == "__main__":
    main()
