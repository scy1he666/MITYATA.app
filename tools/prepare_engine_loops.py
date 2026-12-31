"""Turns CC0 engine recordings into seamless 2-second loops for the game.

Sources (CC0, OpenGameArt, mirrored in zuujis-cc0/opengameart-sound-effect-11):
  engine_sound.mp3   by pauliuw  https://opengameart.org/content/engine-sounds2
  engine_sound_1.mp3 by pauliuw  https://opengameart.org/content/engine-sounds2
  loop_0.wav         by domasx2  https://opengameart.org/content/racing-car-engine-sound-loops

Usage (from the repository root), with the two .mp3 files in the current folder:
  pip install miniaudio numpy
  python3 tools/prepare_engine_loops.py engine_sound.mp3 engine_sound_1.mp3

The loop is cut from a steady section and crossfaded at the seam, then written
as 24 kHz mono 16-bit WAV into assets/audio/.
"""
import sys

import miniaudio
import numpy as np

RATE = 24000
LOOP_SECONDS = 2.0
START_SECONDS = 4.0  # skip the start-up transient
FADE_SECONDS = 0.15

OUTPUTS = {
    "engine_sound.mp3": "assets/audio/lada_2107_engine.wav",
    "engine_sound_1.mp3": "assets/audio/lada_2106_engine.wav",
    "loop_0.wav": "assets/audio/lada_2107_engine.wav",
}


def load(path):
    decoded = miniaudio.decode_file(path, output_format=miniaudio.SampleFormat.SIGNED16,
                                    nchannels=1, sample_rate=RATE)
    return np.frombuffer(decoded.samples, dtype=np.int16).astype(np.float64) / 32768.0


def make_loop(x):
    loop = int(LOOP_SECONDS * RATE)
    fade = int(FADE_SECONDS * RATE)
    start = int(START_SECONDS * RATE)
    body = x[start:start + loop + fade].copy()
    # Equal-power crossfade: the tail of the body blends into its head.
    t = np.linspace(0.0, np.pi / 2, fade)
    head = body[:fade] * np.sin(t) ** 2 + body[loop:loop + fade] * np.cos(t) ** 2
    out = body[:loop].copy()
    out[:fade] = head
    peak = np.max(np.abs(out))
    return out * (0.85 / peak)


def make_clip_loop(x):
    """Loops a short complete clip: its tail is crossfaded into its head."""
    fade = int(FADE_SECONDS * RATE)
    n = len(x) - fade
    t = np.linspace(0.0, np.pi / 2, fade)
    out = x[:n].copy()
    out[:fade] = x[n:n + fade] * np.cos(t) ** 2 + x[:fade] * np.sin(t) ** 2
    return out * (0.85 / np.max(np.abs(out)))


def write_wav(path, samples):
    import struct
    import wave
    pcm = (np.clip(samples, -1.0, 1.0) * 32767).astype(np.int16)
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(pcm.tobytes())
    print(path, "samples", len(pcm), "seam step", abs(int(pcm[0]) - int(pcm[-1])),
          "mean step", int(np.mean(np.abs(np.diff(pcm.astype(np.int32))))))


if __name__ == "__main__":
    for src in sys.argv[1:]:
        name = src.split("/")[-1]
        if name not in OUTPUTS:
            print("skip unknown file", name)
            continue
        if name.endswith(".wav"):
            write_wav(OUTPUTS[name], make_clip_loop(load(src)))
        else:
            write_wav(OUTPUTS[name], make_loop(load(src)))
