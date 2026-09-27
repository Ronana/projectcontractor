#!/usr/bin/env python3
"""Generates the placeholder sound effects and music loops in assets/audio/.

Run from the repo root:  python3 tools/gen_placeholder_audio.py

To replace a placeholder, add a real .ogg with the same name next to it
(e.g. assets/audio/sfx/craft.ogg). AudioManager prefers .ogg over .wav.
"""
import math
import os
import random
import struct
import wave

RATE = 22050
random.seed(7)  # same output every run


def tone(freq, dur, vol=0.5, shape="sine", decay=6.0):
    """A decaying tone. shape: sine, square or noise."""
    out = []
    for i in range(int(RATE * dur)):
        t = i / RATE
        env = math.exp(-decay * t) * min(1.0, i / (RATE * 0.004))  # 4 ms attack
        phase = 2 * math.pi * freq * t
        if shape == "square":
            s = 1.0 if math.sin(phase) >= 0 else -1.0
        elif shape == "noise":
            s = random.uniform(-1.0, 1.0)
        else:
            s = math.sin(phase)
        out.append(s * env * vol)
    return out


def sweep(f0, f1, dur, vol=0.4, decay=3.0):
    """A tone gliding from f0 to f1 Hz."""
    out, phase = [], 0.0
    n = int(RATE * dur)
    for i in range(n):
        t = i / RATE
        phase += 2 * math.pi * (f0 + (f1 - f0) * i / n) / RATE
        env = math.exp(-decay * t) * min(1.0, i / (RATE * 0.004))
        out.append(math.sin(phase) * env * vol)
    return out


def seq(*parts):
    return [s for p in parts for s in p]


def mix(*parts):
    out = [0.0] * max(len(p) for p in parts)
    for p in parts:
        for i, s in enumerate(p):
            out[i] += s
    return out


def pad(freqs, dur, vol=0.08):
    """A soft chord that swells in and out over `dur` seconds."""
    out = []
    for i in range(int(RATE * dur)):
        t = i / RATE
        env = math.sin(math.pi * t / dur)
        out.append(sum(math.sin(2 * math.pi * f * t) for f in freqs) * env * vol)
    return out


def write(path, samples):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(b"".join(
            struct.pack("<h", int(max(-1.0, min(1.0, s)) * 32767)) for s in samples))


C4, E4, G4, A4, B4 = 261.63, 329.63, 392.00, 440.00, 493.88
C5, E5, G5, B5, E6 = 523.25, 659.25, 783.99, 987.77, 1318.51
F4, D4 = 349.23, 293.66

SFX = {
    "mine_hit":          mix(tone(0, 0.06, 0.30, "noise", 60), tone(140, 0.09, 0.60, "sine", 35)),
    "node_break":        mix(tone(0, 0.20, 0.35, "noise", 18), sweep(300, 90, 0.22, 0.5, 10)),
    "craft":             seq(tone(E5, 0.07, 0.40), tone(G5 * 1.12, 0.12, 0.40)),
    "stage_complete":    seq(tone(C5, 0.10, 0.35), tone(E5, 0.10, 0.35), tone(G5, 0.22, 0.40, decay=4)),
    "building_complete": seq(tone(C5, 0.09, 0.30), tone(E5, 0.09, 0.30), tone(G5, 0.09, 0.30),
                             mix(tone(C5, 0.8, 0.22, decay=2.5), tone(E5, 0.8, 0.18, decay=2.5),
                                 tone(G5, 0.8, 0.18, decay=2.5), tone(C5 * 2, 0.8, 0.12, decay=2.5))),
    "chest_open":        mix(sweep(220, 880, 0.30, 0.35, 3), tone(0, 0.12, 0.12, "noise", 25)),
    "level_up":          seq(tone(G4, 0.08, 0.35), tone(C5, 0.08, 0.35), tone(E5, 0.08, 0.35),
                             tone(G5, 0.30, 0.40, decay=3)),
    "button":            tone(1500, 0.025, 0.25, "sine", 120),
    "purchase_upgrade":  seq(tone(B5, 0.07, 0.35), tone(E6, 0.18, 0.35, decay=8)),
    "error":             seq(tone(220, 0.10, 0.25, "square", 10), tone(165, 0.16, 0.25, "square", 10)),
}

# 8-second loops: C - G - Am - F, two seconds per chord.
CHORDS = [(C4, E4, G4), (G4, B4, D4 * 2), (A4, C5, E5), (F4, A4, C5)]
main = []
for chord in CHORDS:
    for step in range(8):  # eighth notes at 120 bpm
        main += tone(chord[step % 3] * (2 if step >= 4 else 1), 0.25, 0.16, decay=5)
calm = seq(*(pad(chord, 2.0) for chord in CHORDS))

MUSIC = {"music_main": main, "music_calm": calm}

if __name__ == "__main__":
    for name, samples in SFX.items():
        write(f"assets/audio/sfx/{name}.wav", samples)
    for name, samples in MUSIC.items():
        write(f"assets/audio/music/{name}.wav", samples)
    print(f"wrote {len(SFX)} sound effects and {len(MUSIC)} music loops")
