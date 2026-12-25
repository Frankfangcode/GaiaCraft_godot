"""Deterministic, original dive cue: soft bell, filtered water swell, sparse bubbles."""
import math
import random
import struct
import wave
from pathlib import Path

RATE = 22050
DURATION = 5.2
rng = random.Random(724)
low = 0.0
samples = []
for i in range(int(RATE * DURATION)):
    t = i / RATE
    low += 0.055 * (rng.uniform(-1, 1) - low)
    water = math.exp(-((t - 1.5) / 0.62) ** 2) * low * 0.24
    value = water
    for onset, hz in [(0.02, 523.25), (0.18, 783.99), (0.34, 1046.50)]:
        age = t - onset
        if age >= 0:
            envelope = min(1, age * 80) * math.exp(-age * 4.7)
            value += (math.sin(2 * math.pi * hz * age) + 0.15 * math.sin(2 * math.pi * hz * 2 * age)) * envelope * 0.045
    for onset, hz in [(1.1, 650), (1.45, 970), (1.94, 720), (2.42, 1100), (2.95, 880)]:
        age = t - onset
        if 0 <= age <= 0.3:
            envelope = math.sin(min(1, age / 0.3) * math.pi) * math.exp(-age * 16)
            value += math.sin(2 * math.pi * (hz * age + 1100 * age * age)) * envelope * 0.04
    samples.append(max(-1, min(1, value)))
path = Path(__file__).resolve().parents[2] / "assets/audio/dive.wav"
with wave.open(str(path), "wb") as audio:
    audio.setparams((1, 2, RATE, len(samples), "NONE", "not compressed"))
    audio.writeframes(b"".join(struct.pack("<h", round(sample * 32767)) for sample in samples))
print(f"{path}: {DURATION}s, peak {20*math.log10(max(map(abs, samples))):.1f} dBFS")
