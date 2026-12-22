"""Rebuild the looping sizzles and one-shot celebration boom with no external samples."""
from array import array
from pathlib import Path
from math import exp, pi, sin, tanh
import json
import random
import sys
import wave

rate = 24000
root = Path(__file__).resolve().parents[1] / "Sources/FuseArt.xcassets"


def synthesize(name, seconds, clicks, brightness, crackle):
    rng = random.Random(name)
    count = seconds * rate
    samples = []
    slow = fast = air = 0
    # Two band-limited beds, modulated by a slowly drifting noise envelope.
    for i in range(count):
        white = rng.uniform(-1, 1)
        slow += 0.12 * (white - slow)
        fast += brightness * (white - fast)
        air += 0.0009 * (white - air)
        drift = 0.72 + 0.12 * sin(6*pi*i/count) + 0.07 * sin(16*pi*i/count)
        samples.append((fast - slow) * (drift + 3*air))
    # Short damped grains, with occasional clusters and different resonances.
    for _ in range(seconds * clicks):
        start = rng.randrange(count)
        decay = rng.uniform(0.0018, 0.013)
        freq = rng.uniform(1150, 5900)
        gain = crackle * (0.15 + rng.random()**3)
        for j in range(int(decay * 6 * rate)):
            t = j / rate
            envelope = min(1, j / 5) * exp(-t / decay)
            tone = sin(2*pi*freq*t) * 0.42 + rng.uniform(-1, 1)
            samples[(start+j) % count] += envelope * tone * gain
    # Crossfade the texture across the loop boundary.
    overlap = rate // 4
    for i in range(overlap):
        angle = pi * i / (2 * overlap)
        samples[i] = samples[i]*sin(angle) + samples[i-overlap]*sin(pi/2-angle)
    samples = samples[:-overlap]
    rms = (sum(s*s for s in samples)/len(samples))**0.5
    gain = min(0.048/rms, 0.54/max(map(abs, samples)))
    write(name, samples, gain, "tv")


def explosion():
    # A short pressure wave, a pitched thump audible on phone speakers,
    # then a handful of scattered sparks and soft, diffuse reflections.
    rng = random.Random("FuseBoom")
    count = int(1.45 * rate)
    samples = []
    low = mid = high = 0
    for i in range(count):
        t = i / rate
        white = rng.uniform(-1, 1)
        low += 0.028 * (white-low)
        mid += 0.16 * (white-mid)
        high += 0.58 * (white-high)
        wave = 2*pi*(61*t + 5.2*(1-exp(-t/0.046)))
        body = sin(wave) + 0.42*sin(2.03*wave) + 0.19*sin(3.1*wave)
        hit = body*exp(-t/0.16) + 1.9*(high-mid)*exp(-t/0.038)
        rumble = 4.3*low*exp(-t/0.32) + 1.8*(mid-low)*exp(-t/0.22)
        samples.append(min(1, t/0.003) * (hit + rumble))
    for _ in range(32):
        start = int(rate * rng.uniform(0.045,0.62))
        gain = rng.uniform(0.06,0.37)*exp(-start/rate/0.42)
        for i in range(880):
            samples[start+i] += gain*rng.uniform(-1,1)*min(1,i/9)*exp(-i/135)
    for i in range(count-1,-1,-1):
        echo = sum(samples[i-j]*gain for j,gain in [(1421,.19),(2677,.12),(4580,.08)] if i >= j)
        samples[i] = tanh((samples[i]+echo)*0.95)*min(1,(count-1-i)/(rate*.18))
    write("FuseBoom", samples, 0.72, "universal")


def write(name, samples, gain, idiom):
    pcm = array('h', (round(s*gain*32767) for s in samples))
    if sys.byteorder != 'little':
        pcm.byteswap()
    folder = root / (name + ".dataset")
    folder.mkdir(exist_ok=True)
    with wave.open(str(folder / (name + ".wav")), "wb") as output:
        output.setparams((1,2,rate,0,"NONE","not compressed"))
        output.writeframes(pcm.tobytes())
    contents = {"data":[{"filename":name+".wav","idiom":idiom}],
                "info":{"author":"xcode","version":1}}
    (folder / "Contents.json").write_text(json.dumps(contents, indent=2)+"\n")


if __name__ == "__main__":
    explosion()
    synthesize("FuseHiss", 13, 16, 0.50, 0.30)
    synthesize("FuseCrackle", 15, 36, 0.34, 0.86)
    synthesize("FuseFizz", 11, 95, 0.81, 0.74)
