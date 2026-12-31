"""Generates the engine loops for LADA 2107 and LADA 2106.

Run from the repository root: python3 tools/make_engine_sounds.py
Writes 1-second seamless loops at 24 kHz, mono, 16-bit. The loop is
periodic at 100 Hz, which is the firing rate of a four-cylinder engine at
3000 RPM. The game pitches the loop with rpm / 3000.
Every sound is synthesised here, so there are no third-party recordings.
"""
import math
import random
import struct
import wave

RATE = 24000
FUND = 100  # Hz, firing frequency at 3000 RPM

# Each car: harmonic amplitudes of the firing order, sub-harmonic, roughness, exhaust bark.
CARS = {
    "lada_2107": dict(seed=2107, harmonics=[0.42, 0.26, 0.10, 0.05, 0.07, 0.04, 0.02, 0.01],
                      sub=0.15, rough=0.10, bark=0.25),
    "lada_2106": dict(seed=2106, harmonics=[0.30, 0.22, 0.16, 0.10, 0.09, 0.06, 0.03, 0.02],
                      sub=0.12, rough=0.16, bark=0.30),
}


def render(p):
    rng = random.Random(p["seed"])
    # Periodic noise texture: random-phase partials on whole-Hz frequencies (7 Hz steps).
    partials = []
    for m in range(30, 171):
        partials.append((7 * m, rng.uniform(0.3, 1.0) / m ** 0.6, rng.uniform(0, math.tau)))
    samples = []
    peak = 1e-9
    for i in range(RATE):
        t = i / RATE
        ph = math.tau * FUND * t
        value = 0.0
        for h, amp in enumerate(p["harmonics"], start=1):
            value += amp * math.sin(h * ph + 0.3 * h * h)
        value += p["sub"] * math.sin(0.5 * ph + 0.4)
        bark = max(0.0, math.cos(ph)) ** 3
        value += p["bark"] * bark
        texture = 0.0
        for freq, amp, phase in partials:
            texture += amp * math.sin(math.tau * freq * t + phase)
        value += p["rough"] * texture / 10.0
        samples.append(value)
        peak = max(peak, abs(value))
    scale = 0.85 / peak
    return [int(max(-1.0, min(1.0, s * scale)) * 32767) for s in samples]


def write(name, data):
    path = f"assets/audio/{name}_engine.wav"
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(struct.pack("<%dh" % len(data), *data))
    # Seam check: the first and last samples should be close for a seamless loop.
    print(path, "samples", len(data), "seam step", abs(data[0] - data[-1]))


if __name__ == "__main__":
    for name, params in CARS.items():
        write(name, render(params))
