"""Bake MITYATA's engine layers from the four dry loops using Python 3.

No third-party packages or service are required. Run from the project root.
The dry recordings remain intact. Playback speeds are in vehicle_sound.gd.
"""
import math
from pathlib import Path
import random
import struct
import wave

ROOT = Path(__file__).resolve().parents[1] / "assets" / "audio"
RATE = 24000
COUNT = RATE * 2
TAU = math.tau
# Firing order accents, valve train, intake resonance, combustion roughness.
PROFILES = {
    "s1": ((1.0, .94, 1.03, .90), 1750, 705, .15),
    "toyota_mark2": ((1.0, .97, .99, .95, 1.0, .97), 1180, 380, .065),
    "lada_2106": ((1.0, .64, .94, .72), 1280, 315, .34),
    "lada_2107": ((.92, .86, 1.0, .89), 2330, 495, .21),
}


def read(path):
    with wave.open(str(path), "rb") as f:
        assert (f.getframerate(), f.getnchannels(), f.getsampwidth()) == (RATE, 1, 2)
        return [v[0] / 32768 for v in struct.iter_unpack("<h", f.readframes(f.getnframes()))]


def write(name, signal):
    # Oscillators and source textures complete a whole number of cycles.
    mean = sum(signal) / len(signal)
    scale = .26 / math.sqrt(sum((x-mean)**2 for x in signal) / len(signal))
    pcm = [round(30000 * math.tanh(scale * (x-mean))) for x in signal]
    path = ROOT / (name + ".wav")
    with wave.open(str(path), "wb") as f:
        f.setparams((1, 2, RATE, 0, "NONE", "NONE"))
        f.writeframes(struct.pack("<%dh" % len(pcm), *pcm))
    print(path.name, "peak", max(map(abs, pcm)), "seam", abs(pcm[0]-pcm[-1]))


def filtered(samples, freq):
    gain = 1 - math.exp(-TAU * freq / RATE)
    y = 0.0
    out = []
    for value in samples[-800:] + samples:
        y += gain * (value - y)
        out.append(y)
    return out[800:]


def layer(name, loaded):
    accents, valve, intake, roughness = PROFILES[name]
    cylinders = len(accents)
    source = read(ROOT / (name + "_engine.wav"))
    extra = Path(__file__).parent / "engine_sources" / (name + ".wav")
    texture = None
    if extra.exists():
        raw = read(extra)
        # Keep the induction growl at high revs and only its mechanical
        # detail at idle. The older four has prominent valve clatter.
        cutoff = (155 if loaded else 680) if cylinders == 6 else 165
        bass = filtered(raw, cutoff)
        texture = [v-b for v, b in zip(raw, bass)]
        level = math.sqrt(sum(x*x for x in texture) / len(texture))
        texture = [x/level for x in texture]
    # Use the dry source's upper band for timing-chain and induction texture.
    low = filtered(source, 270 if loaded else 430)
    high = filtered(source, 3700 if loaded else 1850)
    band = [a-b for a, b in zip(high, low)]
    rms = math.sqrt(sum(x*x for x in band) / len(band))
    speed = (4500 if loaded else 1500) / 120
    resonance = intake if loaded else valve
    result = []
    for i in range(COUNT):
        t = i / RATE
        drift = .06 * math.sin(TAU*2*t) + .038 * math.sin(TAU*5.5*t)
        crank = t * speed + drift * roughness * (.24 if loaded else 1)
        firing = crank * cylinders
        cylinder = math.floor(firing)
        strength = accents[cylinder % cylinders]
        phase = firing - cylinder
        angle = TAU * firing
        # The pressure pulse has a fast front and a longer exhaust tail.
        pulse = math.exp(-phase*5.8) * math.sin(TAU*phase*1.35)
        edge = math.sin(TAU*phase*resonance/(speed*cylinders)) * math.exp(-phase*5)
        pos = i * len(band) / COUNT
        idx = int(pos)
        grain = (band[idx] + (pos-idx)*(band[(idx+1) % len(band)]-band[idx])) / rms
        if name == "toyota_mark2":
            voice = .42*math.sin(2*TAU*crank) + .91*math.sin(angle) + .33*math.sin(2*angle+.48)
            voice += strength*(1.9*pulse + .78*edge) + grain*(.21+.23*pulse)
            if loaded:
                voice += .26*math.sin(3*angle+.8) + .17*math.sin(5*angle+.9)
                voice += .21*math.sin(1.5*angle+.4) + grain*(.13+.16*pulse)
        elif name == "s1":
            voice = .8*math.sin(angle) + .54*math.sin(2*angle+.7) + .32*math.sin(4*angle+1.1)
            voice += strength*(1.9*pulse + 1.05*edge) + grain*(.35+.25*pulse)
        elif name == "lada_2106":
            voice = .60*math.sin(2*TAU*crank) + .25*math.sin(TAU*crank) + .37*math.sin(angle)
            voice += strength*(3.3*pulse + 1.25*edge) + grain*(.22+.24*pulse)
        else:
            voice = .73*math.sin(angle) + .44*math.sin(3*angle+.64) + .20*math.sin(5*angle)
            voice += strength*(1.7*pulse + 1.12*edge) + grain*(.33+.14*pulse)
        if texture:
            if name == "toyota_mark2":
                voice += texture[i] * (1.1 if loaded else .32)
            elif name == "lada_2106":
                voice += texture[(i*(2 if loaded else 1)) % COUNT] * (.76 if loaded else 1.36)
        result.append(voice)
    return result


def turbine():
    # Band-limited air for the turbo. Pitch and pressure are driven in game.
    rng = random.Random(7051)
    noise = [rng.uniform(-1, 1) for _ in range(COUNT)]
    low, high = filtered(noise, 1100), filtered(noise, 4200)
    return [(b-a)*min(1.0, i/16, (COUNT-i)/16) + .057*math.sin(TAU*1710*i/RATE+.4*math.sin(TAU*5*i/RATE))
            for i, (a, b) in enumerate(zip(low, high))]


if __name__ == "__main__":
    for key in PROFILES:
        write(key+"_idle", layer(key, False))
        write(key+"_load", layer(key, True))
    write("toyota_mark2_turbo", turbine())
