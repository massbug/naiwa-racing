"""Previous Foley recipes. Normal command line builds use mountain_audio.py.

CC0 foley from field/provenance.json, resonators, granular impacts and
filtered stereo noise. See SOUND.md for attribution and licensing.
The game maps clips to position and velocity.
Slow beds use circular filters and wrap transient tails across the WAV seam.
Requirements: Python 3.9+, numpy and scipy. Use --legacy only to replay the
old recipes in a working copy. The game does not load their source material.
"""

import sys

if __name__ == "__main__":
    if "--legacy" not in sys.argv:
        from mountain_audio import main
        sys.exit(main())
    sys.argv.remove("--legacy")

import math, zlib, hashlib, json
from pathlib import Path
import numpy as np
from scipy.io import wavfile
from scipy import signal
from race_foley import render

UI = Path(__file__).resolve().parents[1]
FOLDER = UI / "sounds"
FOLDER.mkdir(exist_ok=True, parents=True)
RATE = 32000
TAU = 2 * math.pi
bank = {}
rng = np.random.default_rng(2156)


def uniform(a=0.0, b=1.0):
    return rng.uniform(a, b)


def choice(seq):
    return rng.choice(seq)


def rms(x):
    return float(np.sqrt(np.mean(x * x)))


def unit(x):
    return x / max(rms(x), 1.0e-10)


def times(seconds):
    return np.arange(round(RATE * seconds), dtype=float) / RATE


def wave(frequency, t, phase=0.0):
    return np.sin(TAU * (frequency * t if np.isscalar(frequency) else np.cumsum(frequency) / RATE) + phase)


def rise(t, duration):
    return np.clip(t / duration, 0.0, 1.0)


def envelope(t, attack, decay):
    return (1 - np.exp(-t / attack)) * np.exp(-t / decay)


def contour(t, *keys):
    return np.interp(t, keys[::2], keys[1::2])


def tilt(n, lo, hi, power=3.5):
    # Butterworth-like magnitude band in the circular FFT domain.
    raw = np.fft.rfft(rng.standard_normal(n))
    f = np.fft.rfftfreq(n, 1 / RATE)
    roll = np.sqrt((1 + (lo / np.maximum(0.01, f)) ** (2 * power)) * (1 + (f / hi) ** (2 * power)))
    raw[0] = 0.0
    return unit(np.fft.irfft(raw / roll, n=n))


def fine(n, lo=1200.0, hi=8300.0):
    return unit(
        signal.sosfilt(signal.butter(2, [lo, hi], fs=RATE, btype="band", output="sos"), rng.standard_normal(n))
    )


def pulse(dur, lo, hi, att=0.002, dec=0.029):
    t = times(dur)
    return fine(len(t), lo, hi) * envelope(t, att, dec)


def ring(freq, duration, decay, attack=0.0007, impact=0.018):
    t = times(duration)
    f = freq * (1.0 + impact * np.exp(-t / 0.008))
    return wave(f, t) * envelope(t, attack, decay)


def modal(freqs, dur, decay, speed=1.0, scatter=0.007, attack=0.0008, shape=0.74):
    t = times(dur)
    x = np.zeros_like(t)
    for i, pitch in enumerate(freqs):
        gain = (shape**i) * uniform(0.8, 1.15)
        x += gain * ring(
            pitch * speed * uniform(1.0 - scatter, 1.0 + scatter),
            dur,
            decay * uniform(0.64, 1.25) / (1.0 + 0.28 * i),
            attack,
        )
    return x


def shell(dur, kind=0, size=1.0, strike=1.0):
    """Clustered modes distributed across each piece of vibrating metal.
    A shared attack and a very short scraping tail keep the body resonances
    identifiable without turning every collision into a musical note."""
    t = times(dur)
    response = np.zeros_like(t)
    roots = [
        [139, 191, 272, 454, 676, 1032, 1240, 1681, 2580, 4230],
        [461, 662, 921, 1653, 2374, 3244, 3929, 4718, 6834],
        [311, 398, 615, 872, 1284, 1782, 2346, 3145, 4729],
    ][kind]
    release = [0.093, 0.037, 0.052][kind]
    for j, f0 in enumerate(roots):
        center = f0 * size
        for k in range(3):
            freq = center * uniform(0.94, 1.072)
            dec = release * uniform(0.46, 1.17) / (1.0 + 0.094 * j)
            wobble = uniform(0.002, 0.021) * np.exp(-t / 0.013)
            mode = wave(freq * (1.0 + wobble), t, uniform(-3.0, 3.0))
            response += uniform(0.18, 0.43) * mode * envelope(t, 0.00032, dec) * (0.951**j)
    contact = fine(len(t), 750, 9400) * envelope(t, 0.00021, 0.0091)
    flex = fine(len(t), 83, 1051) * envelope(t, 0.0006, 0.021)
    return response * 0.73 + strike * (0.69 * contact + 0.53 * flex)


def bubble(radius, dur, water=1.0):
    # Initial pressure pulse followed by a short rising liquid resonance.
    t = times(dur)
    f0 = 3.1 / max(radius, 0.00015)
    k = max(0.0032, 0.019 * radius / 0.002)
    freq = f0 * (1.0 + water * 0.18 * rise(t, k * 1.7))
    return wave(freq, t) * envelope(t, 0.00055, k)


def grain(dur=0.028, material=0):
    lo, hi = [(260, 3000), (1250, 9600), (1800, 12000), (580, 8200)][material]
    t = times(dur)
    n = fine(len(t), lo, hi)
    return n * envelope(t, 0.00025, dur * uniform(0.07, 0.26))


def creak(dur, pitch, tension=1.0):
    # A train of stick/slip impulses coupled into a resonant board.
    t = times(dur)
    u = t / dur
    src = uniform(25.0, 76.0) * tension
    rate = src * (0.62 + 0.56 * np.sin(np.pi * u) + 0.095 * wave(8.7, t) + 0.065 * wave(17.1, t))
    phase = np.cumsum(rate) / RATE
    ticks = np.r_[0.0, np.diff(np.floor(phase))]
    ticks *= 0.25 + 0.75 * rng.random(len(t))
    y = signal.lfilter([1], [1, -1.902, 0.918], ticks)
    out = 0.62 * unit(
        signal.sosfilt(signal.butter(2, [pitch, pitch * 1.28], fs=RATE, btype="band", output="sos"), y)
    )
    out += 0.28 * unit(
        signal.sosfilt(
            signal.butter(2, [pitch * 2.35, pitch * 2.8], fs=RATE, btype="band", output="sos"), ticks
        )
    )
    out += 0.21 * fine(len(t), pitch, pitch * 7.8)
    return out * np.sin(np.pi * u) ** 1.6


def bind(name, looped=False):
    global rng
    rng = np.random.default_rng(zlib.crc32(name.encode()) + 3467)
    bank[name] = looped
    return not sys.argv[1:] or any(name.startswith(prefix) for prefix in sys.argv[1:])


class Clip:
    def __init__(self, name, seconds, loop=False):
        self.key = name
        self.loop = loop
        self.t = times(seconds)
        self.n = len(self.t)
        self.length = self.n / RATE
        self.s = np.zeros((2, self.n))

    def pan(self, x, level=1.0, position=0.0):
        return (
            np.vstack((x * np.sqrt(np.clip(1.0 - position, 0, 2)), x * np.sqrt(np.clip(1.0 + position, 0, 2))))
            * level
        )

    def put(self, at, x, level=1.0, pan=0.0):
        off = round(at * RATE)
        data = self.pan(x, level, pan)
        if self.loop:
            off %= self.n
        if off >= self.n:
            return
        end = min(self.n, off + len(x))
        self.s[:, off:end] += data[:, : end - off]
        if self.loop and off + len(x) > self.n:
            tail = off + len(x) - self.n
            self.s[:, :tail] += data[:, -tail:]

    def layer(self, lo, hi, level=1.0, width=0.52, amp=1.0, slope=3.5):
        shared = tilt(self.n, lo, hi, slope)
        if width > 0:
            a = math.sqrt(1.0 - width**2)
            self.s += (
                level
                * amp
                * (shared * a + width * np.vstack([tilt(self.n, lo, hi, slope), tilt(self.n, lo, hi, slope)]))
            )
        else:
            self.s += level * amp * shared

    def physical(self):
        # Reinforce original effects at their actual point of contact.
        # Offsets are in seconds, independent of frame rate.
        extra = {
            "falls": [
                (0.0, "water", 1.9, 1.16, 0.0),
                (1.31, "creek", 1.8, 1.57, 0.0),
                (3.16, "water", 1.56, 0.85, 0.0),
            ],
            "rill": [
                (0.0, "creek", 1.25, 1.32, -0.19),
                (1.23, "creek", 0.96, 1.41, 0.56),
                (3.11, "splat", 0.36, 0.77, -0.72),
            ],
            "wall": [
                (0.0, "door", 1.36, 0.71, 0.0),
                (0.017, "steel", 1.19, 0.55, 0.0),
                (0.119, "scatter", 0.73, 0.87, 0.0),
            ],
            "hit": [
                (0.001, "slam", 1.15, 0.81, 0.0),
                (0.009, "foil", 0.62, 0.63, 0.0),
                (0.101, "rock", 0.41, 0.94, 0.0),
            ],
            "splash": [
                (0.0, "wash", 1.29, 1.37, -0.34),
                (0.012, "swell", 0.91, 0.89, 0.41),
                (0.082, "splat", 0.89, 1.13, 0.58),
            ],
            "fly": [(0.0, "rush", 0.74, 0.91, 0.36), (0.026, "veil", 0.81, 0.81, -0.51)],
            "boost": [
                (0.007, "cut", 0.77, 0.58, -0.39),
                (0.049, "gust", 1.06, 0.97, 0.09),
                (0.056, "rush", 0.68, 0.74, 0.65),
            ],
            "land_asphalt": [
                (0.0, "slam", 1.48, 0.77, -0.24),
                (0.041, "door", 0.89, 0.56, 0.32),
                (0.073, "pebble", 0.47, 0.91, -0.43),
            ],
            "land_dirt": [
                (0.0, "slam", 1.28, 0.61, -0.14),
                (0.019, "grit", 1.23, 0.71, 0.64),
                (0.042, "bog", 0.93, 0.69, -0.63),
                (0.157, "rock", 0.84, 1.13, 0.79),
            ],
            "gate": [
                (0.019, "snap", 1.36, 0.69, -0.44),
                (0.078, "crack", 1.65, 0.74, 0.48),
                (0.187, "plank", 0.94, 0.83, 0.16),
                (0.348, "knock", 0.91, 0.91, -0.62),
            ],
            "retire_tin": [
                (0.0, "door", 1.46, 0.66, -0.17),
                (0.011, "steel", 1.67, 0.44, 0.67),
                (0.055, "crush", 1.16, 0.78, 0.51),
                (0.202, "scatter", 1.15, 0.73, -0.71),
            ],
            "retire_skiff": [
                (0.006, "slam", 1.48, 0.68, -0.25),
                (0.02, "crack", 1.78, 0.59, 0.41),
                (0.066, "snap", 1.51, 0.49, -0.36),
                (0.184, "plank", 1.12, 0.68, 0.71),
                (0.542, "rub", 0.81, 0.61, -0.24),
                (0.962, "knock", 0.63, 0.72, 0.63),
            ],
            "retire_cart": [
                (0.0, "foil", 1.72, 0.64, 0.18),
                (0.079, "scatter", 1.24, 0.73, -0.57),
                (0.293, "roll", 1.37, 0.98, 0.71),
                (0.512, "jangle", 0.92, 0.79, -0.49),
            ],
            "retire_latex": [
                (0.016, "splat", 1.72, 0.66, -0.14),
                (0.079, "wash", 1.39, 0.84, -0.65),
                (0.186, "swell", 1.37, 0.71, 0.68),
                (0.882, "bubble", 0.57, 0.85, -0.34),
            ],
            "retire_chair": [
                (0.008, "spring", 1.46, 0.67, -0.21),
                (0.044, "bar", 1.24, 0.69, 0.18),
                (0.104, "bearing", 0.71, 1.36, -0.57),
                (0.286, "wire", 0.89, 0.84, 0.35),
            ],
            "soda": [(0.039, "splat", 0.64, 1.55, 0.21)],
            "bubble": [(0.006, "bubble", 0.96, 1.42, 0.0)],
            "whip": [(0.012, "cut", 1.12, 0.89, 0.0)],
            "burst": [(0.002, "slam", 0.97, 0.71, 0.0)],
            "block": [(0.006, "wire", 0.78, 0.66, 0.0)],
        }
        for args in extra.get(self.key, []):
            take(self, *args, duration=self.length)

    def save(self, target=0.157, peak=0.864, mono=False):
        self.physical()
        x = self.s.mean(axis=0) if mono else self.s.T
        x -= x.mean(axis=0)
        if self.loop:
            # Gentle saturator maintains a predictable RMS for heterogeneous beds.
            x = unit(x) * target
            x = np.tanh(x / peak) * peak
            x *= min(target / rms(x), peak / max(abs(x).max(), 1.0e-7))
        else:
            fade = rise(self.t, 0.0007) * rise(self.length - self.t, min(0.065, 0.17 * self.length))
            x *= fade if mono else fade[:, None]
            x = x / max(abs(x).max(), 1.0e-7)
            x = peak * np.tanh(x * 1.6) / np.tanh(1.6)
        x = np.clip(x, -0.99, 0.99)
        wavfile.write(FOLDER / (self.key + ".wav"), RATE, np.round(x * 32767).astype(np.int16))
        jump = abs(x[0] - x[-1]).max()
        print(
            "%-20s %5.2fs  %5.1fdBrms   %.2f peak   seam %.3f"
            % (self.key, self.length, 20 * math.log10(rms(x)), abs(x).max(), jump),
            flush=True,
        )


def ambient(name, wood):
    if not bind(name, True):
        return
    c = Clip(name, 17.6 if wood else 14.4, True)
    t = c.t
    flutter = np.clip(1.0 + 0.145 * tilt(c.n, 0.046, 0.43) + 0.063 * tilt(c.n, 1.6, 4.3), 0.44, 1.7)
    if wood:
        c.layer(57, 207, 0.48, 0.34, flutter)
        c.layer(141, 757, 0.38, 0.71, flutter)
        c.layer(650, 5350, 0.215, 0.89, flutter)
        c.layer(2290, 8680, 0.12, 0.94, flutter)
        # Rustling crowns and distant, irregular two-note bird calls.
        for i in range(27):
            at = uniform(0, c.length)
            s = times(uniform(0.47, 2.1))
            trem = 1 + 0.2 * wave(uniform(12, 23), s) + 0.15 * wave(6.4, s)
            leaf = np.sin(np.pi * s / s[-1]) ** 2 * trem * fine(len(s), 1100, 6700)
            c.put(at, leaf, uniform(0.06, 0.17), uniform(-0.9, 0.9))
        for start, pitch, pan in [
            (0.56, 2530, 0.63),
            (2.12, 3170, -0.4),
            (5.73, 2240, -0.72),
            (10.6, 2780, 0.7),
            (12.9, 3660, 0.1),
            (16.1, 2310, 0.52),
        ]:
            for offset, d, rel in [(0.0, 0.17, 0.82), (0.20, 0.084, 1.19), (0.32, 0.12, 1.04)]:
                p = times(d)
                u = p / d
                bend = 1 - 0.134 * u + 0.16 * np.sin(u * np.pi) + 0.016 * wave(28, p)
                tr = (wave(pitch * rel * bend, p) + 0.14 * wave(pitch * rel * 2 * bend, p)) * np.sin(
                    np.pi * u
                ) ** 1.18
                c.put(start + offset, tr, 0.137, pan)
                c.put(start + offset + 0.074, tr, 0.034, -pan * 0.5)
    else:
        c.layer(52, 150, 0.59, 0.28, flutter)
        c.layer(110, 443, 0.46, 0.66, flutter)
        c.layer(375, 940, 0.2, 0.71, flutter)
        c.layer(730, 4850, 0.145, 0.83, flutter)
        c.layer(3080, 7920, 0.077, 0.93, flutter)
        for at, pitch, pan in [(3.87, 1275, 0.39), (9.4, 1132, -0.67)]:
            p = times(0.85)
            u = p / 0.85
            tone = pitch * (1.0 + 0.11 * np.sin(u * np.pi) - 0.3 * u + 0.026 * wave(7.0, p))
            call = (wave(tone, p) + 0.27 * wave(tone * 2, p)) * np.sin(np.pi * u) ** 2
            c.put(at, call, 0.096, pan)
            c.put(at + 0.17, call, 0.034, -pan)
    c.save()


ambient("alpine", False)
ambient("grove", True)
# All recorded source material lives outside the runtime bank. Verify both
# provenance and bytes when printing the mixes. Never use a web service here.
FIELD = Path(__file__).parent / "field"
manifest = json.loads((FIELD / "provenance.json").read_text())
recordings = {}
for fname, meta in manifest.items():
    p = FIELD / fname
    if meta["license"] != "CC0-1.0" or hashlib.sha256(p.read_bytes()).hexdigest() != meta["pcm_file_sha256"]:
        raise ValueError("Unexpected foley source " + fname)
    hz, sample = wavfile.read(p)
    if hz != RATE or sample.ndim != 1 or len(sample) != meta["wav_frames"]:
        raise ValueError("Foley must be a single 32 kHz channel: " + fname)
    recordings[p.stem] = sample.astype(float) / 32768.0


def field(key, rate=1.0, lo=47.0, hi=9400.0, start=0.0, duration=None):
    """A short foley take, pitched to fit the mass of the object.
    Anti-alias before a speed-up and HPF recorded handling noise before
    combining it with the measured modes of the chassis.
    """
    source = recordings[key]
    a = round(start * RATE)
    end = len(source) if duration is None else min(len(source), a + round(duration * rate * RATE))
    src = source[a:end]
    if len(src) < 50:
        raise ValueError(f"Short cut {key}, start {start}")
    high = min(hi, 12800.0) / rate
    filt = signal.butter(3, [lo / rate, min(high, 14300.0)], fs=RATE, btype="band", output="sos")
    src = signal.sosfilt(filt, src)
    x = np.interp(np.arange(0, len(src) - 1, rate), np.arange(len(src)), src)
    t = np.arange(len(x)) / RATE
    x *= rise(t, 0.001 if a == 0 else 0.016) * rise(t[::-1], 0.018)
    # Keep true impulses, limit high-Q single sample spikes.
    return np.tanh(x / max(1.0e-6, np.percentile(abs(x), 99.5)))


def take(c, when, key, gain=1.0, rate=1.0, pan=0.0, **kwargs):
    c.put(when, field(key, rate, **kwargs), gain, pan)


def grains(c, keys, count, level, speed=(0.8, 1.27), band=(72.0, 9100.0), window=(0.048, 0.21), width=0.83):
    """Scatter asynchronous overlapping cuts, keeping their native pulse clusters."""
    for at in rng.uniform(0, c.length, count):
        key = choice(keys)
        dur = uniform(*window)
        rate = uniform(*speed)
        size = len(recordings[key]) / RATE
        start = uniform(0.0, max(0.0, size - dur * rate))
        x = field(key, rate, *band, start, dur)
        t = np.linspace(0, np.pi, len(x))
        c.put(at, x * np.sin(t) ** 0.62, level * uniform(0.46, 1.17), uniform(-width, width))


def shimmer(c, low, high, strength=0.2):
    return np.clip(1.0 + strength * tilt(c.n, low, high), 0.14, 2.08)


def flex(c, modes, level, spin, pan=0.0):
    # Each pass of bearing / wheel under load excites a different collection
    # of resonances. Phase fluctuations remain periodic across the file seam.
    t = c.t
    base = round(c.length * spin)
    phase = TAU * base * t / c.length + 0.036 * wave(3 / c.length, t) + 0.025 * wave(8 / c.length, t)
    env = shimmer(c, 0.46, 4.3, 0.21)
    for factor, gain in modes:
        c.put(0, np.sin(phase * factor + uniform(-3.0, 3.0)) * env, level * gain, pan)


# Real wheel recordings are the grain under the tread. Keep tyre bands separate
# from air, chassis clatter and acceleration so a jump can actually go quiet.
if bind("tarmac", True):
    c = Clip("tarmac", 7.23, True)
    tire = shimmer(c, 0.58, 2.7) * shimmer(c, 7.1, 23.0, 0.08)
    c.layer(52, 124, 0.42, 0.18, tire)
    c.layer(162, 202, 0.23, 0.46, tire, 11.0)
    c.layer(555, 864, 0.26, 0.76, tire, 8.0)
    c.layer(1540, 2710, 0.14, 0.71, tire)
    c.layer(3400, 7420, 0.064, 0.91, tire)
    for j in range(2):
        grains(
            c,
            ["drum", "bearing"],
            55,
            0.99,
            (0.82 + j * 0.35, 1.14 + j * 0.61),
            (60.0 + j * 160, 2410.0 + j * 3700),
            (0.16, 0.62),
        )
    grains(c, ["rock", "pebble", "leaf"], 48, 0.38, (0.74, 1.33), (530, 7100), (0.038, 0.104))
    # Two contacts, separated by ~1.48 m at the file reference speed.
    for at in rng.uniform(0, c.length, 14):
        for delta, mag in [(0, 0.88), (0.046, 0.58)]:
            c.put(
                at + delta,
                modal([84, 128, 194, 297, 564, 1064], 0.162, 0.032, uniform(0.76, 1.21)),
                mag,
                uniform(-0.64, 0.64),
            )
    c.save()
if bind("gravel", True):
    c = Clip("gravel", 7.87, True)
    tire = shimmer(c, 0.78, 3.3, 0.26)
    c.layer(56, 138, 0.45, 0.36, tire)
    c.layer(156, 419, 0.11, 0.72, tire)
    c.layer(887, 3160, 0.089, 0.85, tire)
    grains(c, ["drum", "hum", "bearing"], 110, 1.3, (0.73, 1.42), (69, 2600), (0.12, 0.38))
    grains(c, ["grit", "pebble", "rock", "drag", "snap"], 202, 1.05, (0.55, 1.46), (215, 7900), (0.065, 0.19))
    grains(c, ["leaf", "bog", "spatter", "splat"], 148, 0.74, (0.51, 1.36), (300, 8900), (0.04, 0.145))
    for at in rng.uniform(0, c.length, 80):
        c.put(at, pulse(0.14, 74, 314, 0.003, 0.025), uniform(0.42, 1.09), uniform(-0.87, 0.87))
    c.save()
if bind("timber", True):
    c = Clip("timber", 3.63, True)
    c.layer(76, 122, 0.39, 0.17, shimmer(c, 0.6, 4.1), 8.0)
    c.layer(210, 345, 0.21, 0.57)
    grains(c, ["plank", "knock", "rub", "snap"], 55, 0.54, (0.68, 1.36), (125, 5100))
    # Close-packed boards, a resonant cross-member every five planks.
    board_count = round(c.length * 34 / 0.39)
    for j in range(board_count):
        at = (j + uniform(-0.065, 0.065)) * c.length / board_count
        strength = uniform(0.19, 0.43) * (2.1 if j % 5 == 0 else 1)
        pitch = uniform(0.91, 1.12)
        for delta, pan, level in [(0.0, -0.38, 1.0), (0.041, 0.36, 0.69)]:
            plank = modal([73, 147, 254, 419, 705, 1440], 0.12, 0.029, pitch, attack=0.001)
            c.put(at + delta, plank, strength * level, pan)
            c.put(at + delta, grain(0.022, 0), strength * level * 0.25, pan)
    c.save()
if bind("spray", True):
    c = Clip("spray", 5.03, True)
    c.layer(156, 338, 0.24, 0.37, shimmer(c, 2.0, 8.0, 0.17))
    c.layer(1770, 6230, 0.19, 0.84, shimmer(c, 0.57, 4.3))
    grains(c, ["wash", "swell", "splat", "creek"], 121, 1.07, (0.81, 1.53), (148, 11100), (0.12, 0.39))
    grains(c, ["bog", "drag", "glob", "spatter"], 68, 0.79, (0.62, 1.21), (245, 6810))
    c.save()
if bind("scrub", True):
    c = Clip("scrub", 4.23, True)
    load = shimmer(c, 1.0, 5.0, 0.22)
    c.layer(182, 357, 0.68, 0.38, load)
    c.layer(494, 836, 0.39, 0.62, load)
    c.layer(886, 4000, 0.19, 0.81, load)
    grains(c, ["bearing", "drum", "drag"], 44, 0.82, (1.06, 1.83), (348, 6940), (0.14, 0.42))
    # A pair of slightly different slip velocities. Each lockup starts a new
    # stick-slip sequence. Tread resonances glide with the slip angle.
    for side, offset in [(-0.68, 0.0), (0.67, 0.203)]:
        for at in np.arange(0.0, c.length, 0.43):
            p = times(uniform(0.37, 0.91))
            u = p / p[-1]
            f = uniform(548, 883) * (
                1.0
                + 0.11 * np.sin(u * np.pi)
                + 0.021 * wave(7.7, p)
                + 0.008 * wave(41.0, p)
                + 0.027 * tilt(len(p), 17.0, 153.0)
            )
            howl = wave(f, p) + 0.29 * wave(f * 1.997, p) + 0.24 * wave(0.52 * f, p)
            c.put(at + offset, howl * np.sin(u * np.pi) ** 1.31, uniform(0.33, 0.68), side)
    c.save()
if bind("load", True):
    # A soft axle under tension. Both the filtered air and shaft phase
    # wrap continuously. No clutch clicks or tyre squeal on a held pedal.
    c = Clip("load", 9.73, True)
    c.layer(74, 127, 0.68, 0.21, shimmer(c, 0.24, 0.83, 0.064))
    c.layer(158, 248, 0.41, 0.38, shimmer(c, 0.42, 1.2, 0.057))
    c.layer(320, 590, 0.16, 0.59)
    flex(c, [(3, 0.44), (5, 0.46), (8, 0.27), (10, 0.13), (13, 0.07)], 0.43, 18.7)
    c.save()
if bind("coast", True):
    c = Clip("coast", 4.53, True)
    c.layer(66, 126, 0.34, 0.19, shimmer(c, 0.81, 3.1))
    c.layer(178, 357, 0.21, 0.49)
    grains(c, ["bearing", "roll"], 49, 0.61, (1.27, 1.86), (153, 3150), (0.12, 0.36))
    # Slightly offset one-way clutches on either side.
    for turns, pan in [(183, -0.55), (187, 0.51)]:
        for j in range(turns):
            at = (j + uniform(-0.13, 0.13)) * c.length / turns
            c.put(
                at,
                modal([302, 677, 1074, 1771, 3050, 4970], 0.039, 0.008, uniform(0.94, 1.06), shape=0.93),
                uniform(0.18, 0.61),
                pan,
            )
            c.put(at, grain(0.018, 1), uniform(0.06, 0.17), pan)
    c.save()

# Three distinct perspectives on the same airflow. No static full-band hiss.
if bind("wind", True):
    c = Clip("wind", 10.71, True)
    swell = shimmer(c, 0.24, 1.06, 0.22) * shimmer(c, 2.1, 8.6, 0.079)
    c.layer(91, 198, 0.64, 0.55, swell)
    c.layer(202, 449, 0.53, 0.77, swell)
    c.layer(487, 931, 0.29, 0.91, shimmer(c, 0.72, 2.7, 0.34))
    c.layer(1160, 2130, 0.147, 0.87, shimmer(c, 0.31, 1.03, 0.27))
    c.layer(2414, 7260, 0.098, 0.91, shimmer(c, 0.84, 4.6, 0.32))
    grains(c, ["veil", "rush", "gust"], 68, 0.83, (0.37, 0.92), (106, 6320), (0.18, 0.53))
    c.save()
if bind("pressure", True):
    c = Clip("pressure", 8.56, True)
    buffets = shimmer(c, 0.6, 3.2, 0.33) * shimmer(c, 4.3, 11.1, 0.17)
    c.layer(42, 84, 0.84, 0.23, buffets)
    c.layer(91, 134, 0.51, 0.37, buffets)
    c.layer(151, 263, 0.34, 0.73, shimmer(c, 0.82, 3.6, 0.29))
    c.layer(311, 619, 0.23, 0.83, shimmer(c, 0.71, 5.0, 0.29))
    c.layer(1182, 1788, 0.097, 0.91, shimmer(c, 0.6, 4.1, 0.36))
    grains(c, ["veil", "cut", "gust"], 61, 0.92, (0.4, 0.71), (55, 1810), (0.16, 0.57))
    c.save()
if bind("collar", True):
    c = Clip("collar", 6.67, True)
    # Cloth flutter near the two ears. The open face and seat shelter the
    # driver from most high-frequency noise, even during heavy buffeting.
    c.layer(121, 182, 0.42, 0.41, shimmer(c, 0.42, 2.7, 0.28), 7.0)
    c.layer(311, 509, 0.26, 0.89, shimmer(c, 0.64, 9.1, 0.37))
    c.layer(807, 917, 0.13, 0.86, shimmer(c, 0.93, 3.1, 0.38), 11.0)
    grains(c, ["rush", "veil", "leaf"], 89, 0.68, (0.52, 0.89), (131, 4790), (0.11, 0.33))
    for at in rng.uniform(0.0, c.length, 14):
        pan = choice([-1, 1]) * uniform(0.64, 0.95)
        decay = uniform(6.0, 14.0)
        for j in range(7):
            delta = j * uniform(0.023, 0.037)
            c.put(at + delta, pulse(0.098, 174, 791, 0.002, 0.021), 0.82 * np.exp(-delta * decay), pan)
    c.save()
if bind("surge", True):
    # The ignition cue owns the attack. Hold a broad, quiet slipstream
    # underneath it, without retriggering the recorded whoosh.
    c = Clip("surge", 8.39, True)
    c.layer(66, 168, 0.62, 0.32, shimmer(c, 0.26, 0.78, 0.069))
    c.layer(225, 485, 0.32, 0.76, shimmer(c, 0.43, 1.12, 0.081))
    c.layer(970, 3050, 0.094, 0.92, shimmer(c, 0.56, 1.74, 0.105))
    c.save()


def watercourse(name, falls):
    if not bind(name, True):
        return
    c = Clip(name, 4.72 if falls else 5.42, True)
    shape = np.clip(1.0 + 0.091 * tilt(c.n, 0.49, 3.56) + 0.063 * tilt(c.n, 6.5, 13.1), 0.44, 1.48)
    if falls:
        # Deep plunge pool roar. Localized to the right bank by the mixer.
        c.layer(58, 168, 0.51, 0.0, shape)
        c.layer(161, 542, 0.71, 0.0, shape)
        c.layer(414, 1463, 0.67, 0.0, shape)
        c.layer(1515, 4608, 0.42, 0.0, shape)
        c.layer(3533, 9210, 0.25, 0.0, shape)
        for at in rng.uniform(0, c.length, 33):
            c.put(at, pulse(0.61, 264, 1740, 0.031, 0.138), uniform(0.16, 0.39))
    else:
        c.layer(138, 317, 0.18, 0.48, shape)
        c.layer(393, 1760, 0.32, 0.77, shape)
        c.layer(1491, 3857, 0.24, 0.82, shape)
        c.layer(3900, 7910, 0.15, 0.86, shape)
    for i in range(1600 if falls else 978):
        at = uniform(0, c.length)
        r = uniform(0.00073, 0.0068)
        scale = uniform(0.08, 0.46) if falls else uniform(0.14, 0.91)
        pan = uniform(-0.91, 0.91)
        c.put(at, bubble(r, 0.089, uniform(0.51, 1.76)), scale, pan)
        if i % 7 == 0:
            c.put(at + 0.013, pulse(0.153, 512, 5210, 0.009, 0.033), scale * 0.68, pan)
    c.save(mono=falls)


watercourse("falls", True)
watercourse("rill", False)

BODIES = ["tin", "skiff", "cart", "latex", "chair"]
RESPONSES = [
    [118, 186, 268, 452, 792, 1210, 1868, 3380],
    [104, 156, 247, 319, 656, 1103, 2080],
    [218, 397, 739, 1190, 1670, 2270, 2912, 4032],
    [91, 143, 223, 372, 633, 901],
    [147, 281, 407, 807, 1381, 2530, 3649],
]


def body(idx):
    name = BODIES[idx]
    if not bind(name, True):
        return
    c = Clip(name, [8.14, 9.26, 7.84, 8.64, 8.35][idx], True)
    t = c.t
    pitch = RESPONSES[idx]
    # Rate at 30 m/s, quantised to whole turns for a seamless phase.
    rotations = round(c.length * 30 / (TAU * [0.262, 0.286, 0.166, 0.305, 0.364][idx]))
    freq = rotations / c.length
    beat = TAU * freq * t + 0.25 * wave(3.0 / c.length, t) + 0.17 * wave(7.0 / c.length, t)
    bearing = 1.0 + 0.22 * np.sin(beat) + 0.086 * np.sin(beat * 3.0 - 0.7) + 0.051 * np.sin(beat * 5.0 + 1.7)
    pressure = np.clip(1.0 + 0.12 * tilt(c.n, 0.36, 3.0) + 0.075 * tilt(c.n, 6.0, 17.0), 0.51, 1.48)
    c.layer(50, 159, 0.33, 0.0, pressure * bearing)
    c.layer(123, 424, 0.21, 0.0, pressure * bearing)
    c.layer(513, 1486, 0.085, 0.0, pressure)
    c.layer(1920, 5160, 0.045, 0.0, bearing)
    c.put(0, 0.072 * np.sin(beat * 6) + 0.092 * np.sin(beat * 4) + 0.036 * np.sin(beat * 8))
    if idx == 0:
        # Thin rolled steel. Two neighbouring cavity modes beat, and the
        # standing seams ring on sharp changes in wheel loading.
        c.layer(106, 127, 0.57, 0.0, pressure, 12.0)
        c.layer(239, 261, 0.37, 0.0, bearing, 23.0)
        c.layer(493, 558, 0.255, 0.0, pressure, 17.0)
        c.layer(1260, 1550, 0.13, 0.0, bearing, 10.0)
        for at in np.arange(0.0, c.length, 1.0 / freq):
            c.put(at, modal(pitch, 0.136, 0.068, 1.0, 0.008, 0.001, 0.77), uniform(0.13, 0.51))
        for at in rng.uniform(0, c.length, 26):
            c.put(at, shell(0.231, 0, uniform(0.92, 1.04), 0.77), uniform(0.56, 1.05))
            c.put(at, pulse(0.057, 1090, 7680, 0.00064, 0.013), uniform(0.17, 0.32))
            c.put(at + 0.027, modal(pitch[4:], 0.142, 0.053, uniform(0.87, 1.37)), 0.26)
    elif idx == 1:
        # Uneven contact between planks and ribs, with occasional rope rub.
        c.layer(84, 113, 0.44, 0.0, pressure, 7.0)
        c.layer(188, 205, 0.3, 0.0, bearing, 19.0)
        for at in rng.uniform(0, c.length, 54):
            c.put(
                at, modal(pitch, 0.151, 0.041, uniform(0.74, 1.25), 0.013, 0.00082, 0.73), uniform(0.54, 1.98)
            )
            c.put(at, grain(0.036, 0), uniform(0.14, 0.56))
        for at, p in [(0.23, 357.0), (1.68, 281.0), (2.85, 323.0), (4.44, 271.0), (5.67, 398.0)]:
            c.put(at, creak(uniform(0.18, 0.45), p, 0.95), uniform(0.31, 0.48))
            c.put(at + 0.078, creak(uniform(0.08, 0.22), p * 0.97, 1.27), uniform(0.1, 0.17))
    elif idx == 2:
        # Wire basket chatter, small pivoting casters and loose cans.
        c.layer(268, 314, 0.31, 0.0, pressure, 9.0)
        c.layer(737, 802, 0.12, 0.0, bearing, 18.0)
        c.layer(1587, 2220, 0.13, 0.0, bearing, 7.0)
        for at in np.arange(0, c.length, 1.0 / freq):
            c.put(
                at, modal(pitch, 0.092, 0.037, uniform(0.96, 1.05), 0.012, 0.00043, 0.87), uniform(0.13, 0.41)
            )
        for at in rng.uniform(0, c.length, 83):
            timbre = choice([1, 2, 3])
            level = uniform(0.17, 0.55)
            c.put(at, shell(0.144, 1, uniform(0.84, 1.21), 0.68), level)
            c.put(at, grain(0.019, 2), uniform(0.06, 0.22))
            c.put(
                at + 0.009, modal([427, 782, 915, 1741, 3493], 0.109, 0.026, uniform(0.97, 1.22)), level * 0.63
            )
            if timbre == 1:
                c.put(
                    at + 0.021,
                    modal([338, 1157, 1430, 2590], 0.09, 0.033, uniform(0.91, 1.09), shape=0.81),
                    level * 0.34,
                )
    elif idx == 3:
        c.layer(77, 144, 0.21, 0.0, pressure)
        # Water moves out of phase with the rubber skin.
        for at in rng.uniform(0, c.length, 29):
            p = times(uniform(0.15, 0.35))
            u = p / p[-1]
            root = uniform(81.0, 161.0) * (1.0 + 0.44 * wave(uniform(2.0, 5.0), p) + 0.09 * wave(11.0, p))
            wobble = (
                wave(root, p) + 0.28 * wave(root * 2.0, p) + 0.24 * fine(len(p), 312.0, 2090.0)
            ) * np.sin(u * np.pi) ** 1.4
            c.put(at, wobble, uniform(0.12, 0.42))
            c.put(at + 0.044, pulse(0.31, 346, 1810, 0.028, 0.086), uniform(0.24, 0.44))
            for j in range(7):
                c.put(at + uniform(0.0, 0.19), bubble(uniform(0.0013, 0.0058), 0.129), uniform(0.094, 0.61))
        for at in rng.uniform(0, c.length, 9):
            c.put(at, creak(uniform(0.12, 0.29), uniform(454, 712), 2.1), uniform(0.11, 0.19))
    elif idx == 4:
        # Two closely tuned rims and spoke flex, rolling much more quietly.
        c.layer(78, 90, 0.23, 0.0, pressure, 8.5)
        c.layer(256, 305, 0.155, 0.0, bearing, 9.0)
        c.put(0, 0.087 * np.sin(beat * 15) + 0.051 * np.sin(beat * 19) + 0.04 * np.sin(beat * 31))
        for j, at in enumerate(np.arange(0, c.length, 1.0 / freq)):
            c.put(at, modal(pitch[1:], 0.083, 0.023, 1.02, 0.006, 0.0004, 0.76), uniform(0.14, 0.54))
            if j % 2 == 0:
                c.put(at + 0.013, grain(0.018, 1), uniform(0.07, 0.18))
            if j % 3 == 0:
                c.put(
                    at + 0.007,
                    modal([548, 1731, 3462], 0.092, 0.041, uniform(0.96, 1.04)),
                    uniform(0.09, 0.28),
                )
        for phase in [0.138, 0.36, 0.63, 0.91]:
            for at in np.arange(phase / freq, c.length, 1.0 / freq):
                c.put(at, grain(0.016, 1), uniform(0.051, 0.17))
        for at in rng.uniform(0, c.length, 17):
            c.put(
                at,
                modal([416, 804, 1427, 2890, 3450], 0.19, 0.06, uniform(0.9, 1.1), 0.012, 0.00047),
                uniform(0.19, 0.45),
            )
        for at in [0.67, 2.11, 3.87, 4.19, 5.46]:
            p = times(uniform(0.076, 0.23))
            u = p / p[-1]
            f = uniform(742, 1225) * (1.0 + 0.06 * wave(6.0, p) + 0.03 * wave(19.0, p))
            c.put(at, wave(f, p) * np.sin(np.pi * u) ** 2, 0.27)
    # Capture the uneven physical material beneath the modal model. Sparse,
    # higher energy movements are performed live by the suspension voices.
    if idx == 0:
        grains(c, ["roll", "drum"], 38, 0.93, (0.49, 0.93), (102, 4140), (0.21, 0.58))
        grains(c, ["steel", "foil", "dent"], 23, 0.76, (0.48, 0.78), (129, 4470), (0.064, 0.22))
    elif idx == 1:
        grains(c, ["plank", "knock", "drum"], 63, 1.24, (0.55, 1.12), (53, 3000), (0.09, 0.32))
        grains(c, ["rub", "twist", "snap"], 29, 0.82, (0.53, 0.89), (210, 5100), (0.08, 0.21))
        # Three deep, loaded groans. A dry shearing fibre excites the hull,
        # the plank's response changes when the weight transfers.
        for at, key, rate in [(0.74, "rub", 0.57), (3.61, "twist", 0.68), (7.27, "rub", 0.49)]:
            raw = field(key, rate, 95.0, 6400.0)
            c.put(at, raw, 1.17)
            for f, g in [(118.0, 0.16), (184.0, 0.13), (297.0, 0.1), (653.0, 0.082), (1372.0, 0.063)]:
                b, a = signal.iirpeak(f, 8.1, fs=RATE)
                resonant = unit(signal.lfilter(b, a, np.r_[raw, np.zeros(2740)]))
                c.put(at + 0.003, resonant, g)
            take(c, at + 0.073, "knock", 0.59, rate * 1.39, lo=70.0, hi=2630.0)
    elif idx == 2:
        grains(c, ["bearing", "roll"], 46, 1.12, (1.1, 1.64), (93, 2130), (0.15, 0.55))
        grains(c, ["chain", "spring", "wire", "jangle"], 33, 0.58, (0.53, 0.92), (165, 6370), (0.068, 0.26))
    elif idx == 3:
        grains(c, ["swell", "glob", "bubble", "wash"], 44, 0.73, (0.61, 0.93), (90, 2870), (0.13, 0.31))
        grains(c, ["drag", "bog"], 18, 0.64, (0.48, 0.84), (256, 5600), (0.11, 0.23))
    else:
        grains(c, ["bearing", "drum"], 54, 1.08, (1.05, 1.48), (72, 3130), (0.19, 0.42))
        grains(c, ["spring", "bar", "wire"], 18, 0.35, (0.65, 0.94), (262, 7480), (0.09, 0.16))
        # Flexing spokes strum a small group of modes at the hub. Different
        # outlines on the two rims keep the ticking from turning into a buzz.
        for at in [0.4, 2.33, 4.62, 6.95]:
            for j in range(8):
                t0 = at + j * 0.047 + uniform(0.0, 0.004)
                c.put(
                    t0,
                    modal(
                        [427.0, 768.0, 1113.0, 1744.0, 2931.0], 0.084, 0.022, uniform(0.96, 1.04), shape=0.94
                    ),
                    0.25 * (1.0 - j * 0.065),
                )
                c.put(t0 + 0.002, grain(0.024, 1), 0.18 * (1.0 - j * 0.067))
    c.save(mono=True)


for i in range(5):
    body(i)


# ---- Short cues, directional whooshes and interaction sounds ----------------
def chime(c, at, f, length, level, pan=0.0):
    d = times(length)
    pitch = f * (1.0 + 0.005 * np.exp(-d / 0.011))
    body = (
        wave(pitch, d)
        + 0.31 * wave(pitch * 1.999, d)
        + 0.08 * wave(pitch * 3.004, d)
        + 0.041 * wave(pitch * 5.006, d)
    )
    body *= envelope(d, 0.0018, length * 0.244)
    c.put(at, body, level, pan)
    c.put(at, grain(0.026, 1), 0.17 * level, pan)


def sweep(c, at, dur, f0, f1, strength, pan=0.0, peak=0.32):
    p = times(dur)
    u = p / dur
    phase = f0 * (f1 / f0) ** u
    env = contour(u, 0.0, 0.0, peak * 0.47, 0.15, peak, 1.0, peak + (1.0 - peak) * 0.42, 0.24, 1.0, 0.0)
    air = wave(phase, p) + 0.22 * wave(phase * 2.06, p) + 0.081 * wave(phase * 3.17, p)
    c.put(at, air * env, strength, pan)


def passby(c, at, d, level, pan=0.0, bright=1.0, approach=0.41):
    p = times(d)
    u = p / d
    base = uniform(150.0, 312.0)
    center = approach
    env = np.exp(-(((u - center) / np.where(u < center, 0.185, 0.28)) ** 2))
    env *= rise(u, 0.093) * rise(1.0 - u, 0.17)
    rumble = (
        0.57 * fine(len(p), 52, 141)
        + 0.94 * fine(len(p), 146, 586)
        + 0.45 * bright * fine(len(p), 708, 2580)
        + 0.19 * bright * fine(len(p), 2510, 7010)
    )
    tone = wave(base * (1.37 - 0.66 * rise(u - 0.15, 0.67)), p)
    c.put(at, (rumble + 0.31 * tone) * env, level, pan)


def bass(c, at, level, pan=0.0, dec=0.081, start=138.0, end=44.0):
    p = times(min(c.length - at, dec * 7.0))
    if len(p) < 24:
        return
    f = (start - end) * np.exp(-p / 0.036) + end
    primary = wave(f, p) + 0.29 * wave(f * 1.81, p) + 0.11 * wave(f * 3.1, p)
    c.put(at, primary * envelope(p, 0.0018, dec), level, pan)


def burst(c, at, level, pan=0.0, d=0.37):
    c.put(at, pulse(d, 66, 342, 0.0014, d * 0.147), level, pan)
    c.put(at, pulse(d * 0.7, 472, 1907, 0.0007, d * 0.091), level * 0.47, pan)
    c.put(at, pulse(d * 0.7, 1430, 7400, 0.0004, d * 0.042), level * 0.31, pan)


def wet(c, at, level, d=0.58, pan=0.0):
    c.put(at, pulse(d, 238, 1225, 0.0035, d * 0.173), level, pan)
    c.put(at, pulse(d, 1200, 3760, 0.0067, d * 0.145), level * 0.64, pan)
    c.put(at, pulse(d, 2900, 9360, 0.012, d * 0.194), level * 0.44, pan)
    for j in range(71):
        pos = uniform(-0.74, 0.74)
        radius = uniform(0.00052, 0.0044)
        offset = uniform(0.0, 1.0) ** 1.71 * d * 0.84
        c.put(at + offset, bubble(radius, 0.109), level * uniform(0.08, 0.42) * math.exp(-offset * 3.0), pos)
        if j % 2:
            c.put(at + offset, grain(0.028, 3), level * 0.25 * math.exp(-offset * 3.0), pos)


def wood(c, at, level, d=0.65):
    for j in range(16):
        p = uniform(-0.87, 0.87)
        onset = d * uniform() ** 2
        amp = level * uniform(0.4, 1.06) * np.exp(-onset / d)
        rate = uniform(0.68, 1.54)
        c.put(at + onset, modal([189, 332, 586, 797, 1300], 0.14, 0.039, rate, shape=0.77), amp, p)
        c.put(at + onset, grain(0.049, 0), amp * 0.64, p)
        c.put(at + onset + 0.011, grain(0.036, 1), amp * 0.44, p)
        if j % 4 == 0:
            c.put(at + onset + 0.12, creak(0.097, 432.0, 1.3), amp * 0.28, p)


if bind("select"):
    c = Clip("select", 0.137)
    c.put(0.0, modal([410, 891, 1810, 3882], 0.085, 0.016), 0.33)
    c.put(0.004, pulse(0.058, 345, 2790, 0.00067, 0.006), 0.47)
    c.put(0.021, grain(0.028, 1), 0.26)
    c.put(0.024, modal([682, 1190, 2731, 3406], 0.098, 0.012), 0.174)
    bass(c, 0.0, 0.26, dec=0.013, start=276.0, end=101.0)
    c.save(peak=0.71, mono=True)
if bind("start"):
    c = Clip("start", 0.45)
    passby(c, 0.0, 0.31, 0.29, bright=0.6, approach=0.31)
    chime(c, 0.005, 587.33, 0.15, 0.46, -0.12)
    chime(c, 0.072, 880.0, 0.36, 0.57, 0.16)
    bass(c, 0.068, 0.71, dec=0.047, start=196.0, end=67.0)
    c.save(peak=0.78)
if bind("count"):
    c = Clip("count", 0.293)
    chime(c, 0.0, 587.33, 0.28, 0.57)
    chime(c, 0.0, 293.665, 0.14, 0.33)
    bass(c, 0.003, 0.5, dec=0.032, start=151.0, end=58.0)
    c.save(peak=0.72, mono=True)
if bind("go"):
    c = Clip("go", 0.762)
    chime(c, 0.001, 1174.66, 0.6, 0.56)
    chime(c, 0.012, 587.33, 0.7, 0.45)
    chime(c, 0.042, 1760.0, 0.48, 0.19, 0.18)
    bass(c, 0.0, 0.76, dec=0.087)
    passby(c, 0.03, 0.58, 0.15, bright=1.05)
    c.save()
if bind("line"):
    c = Clip("line", 2.14)
    bass(c, 0.0, 0.74, dec=0.127, start=154.0, end=55.0)
    for j, (at, f) in enumerate(
        [(0.0, 293.66), (0.115, 440.0), (0.221, 587.33), (0.445, 739.99), (0.493, 880.0), (0.596, 1174.66)]
    ):
        chime(c, at, f, 1.24, 0.43 if j < 3 else 0.315, -0.37 if j % 2 else 0.37)
        chime(c, at + 0.093, f * 0.999, 1.16, 0.12, 0.67 if j % 2 else -0.67)
    sweep(c, 0.0, 1.42, 103, 242, 0.17, peak=0.35)
    passby(c, 0.0, 0.97, 0.086, bright=1.36)
    c.save()

# A secondary impact set per vehicle, selected in response to load transfer,
# bumps and damage. Two separate takes plus small real-time pitch offsets.
material = [
    [("dent", "roll", 0.64), ("steel", "foil", 0.56)],
    [("knock", "twist", 0.91), ("snap", "plank", 0.78)],
    [("wire", "jangle", 0.71), ("spring", "chain", 0.82)],
    [("swell", "glob", 0.72), ("spatter", "bubble", 0.81)],
    [("bar", "spring", 0.73), ("door", "wire", 0.94)],
]
for i, pair in enumerate(material):
    for variant, (a, b, rate) in enumerate(pair):
        name = "flex_" + BODIES[i] + str(variant)
        if not bind(name):
            continue
        c = Clip(name, 0.57)
        c.put(0.0, modal(RESPONSES[i], 0.18, 0.041, uniform(0.88, 1.03), shape=0.71), 0.37)
        take(c, 0.003, a, 1.1, rate, duration=0.31)
        take(c, 0.032, b, 0.72, rate * 1.15, lo=143.0, duration=0.35)
        if i == 3:
            bass(c, 0.0, 0.69, dec=0.091, start=181.0, end=78.0)
            for j in range(12):
                c.put(uniform(0.02, 0.26), bubble(uniform(0.002, 0.008), 0.093), 0.38)
        elif i == 1:
            c.put(0.047, creak(0.24, 293.0, 1.3), 0.16)
        elif i != 0:
            c.put(0.041, shell(0.171, 2, 0.93, 0.68), 0.19)
        c.save(mono=True)

for name in ["pass", "draft", "trunk", "branch", "brush", "leaves"]:
    if not bind(name):
        continue
    overtaking = name in ("pass", "draft")
    dur = 0.79 if overtaking else 0.43
    c = Clip(name, dur)
    p = c.t
    # Precede closest approach, with the reflected wake trailing the source.
    center = 0.12 if overtaking else 0.068
    x = (p - center) / (0.067 if overtaking else 0.057)
    radial = x / np.sqrt(1.0 + x * x)
    amp = (1.0 + x * x) ** (-0.76) * rise(p, center * 0.44)
    f = (247.0 if name in ("pass", "trunk", "leaves") else 319.0) * (
        1.0 - (0.16 if overtaking else 0.27) * radial
    )
    voice = 0.33 * wave(f, p) + 0.12 * wave(f * 1.97, p) + 0.056 * wave(f * 3.2, p)
    air = 0.69 * fine(c.n, 79.0, 193.0) + 0.54 * fine(c.n, 216.0, 763.0) + 0.21 * fine(c.n, 1360.0, 5160.0)
    c.put(0, (air + voice) * amp)
    if overtaking:
        take(c, 0.023, "gust", 1.51, 0.83 if name == "pass" else 1.21, duration=0.67)
        take(c, 0.041, "rush", 1.14, 1.12)
        take(c, 0.038, "bearing", 0.64, 1.47, start=0.814, duration=0.49)
        bass(c, 0.063, 0.82, dec=0.089, start=178.0, end=48.0)
    elif name in ("trunk", "branch"):
        take(c, 0.002, "cut" if name == "trunk" else "veil", 1.31, 1.17 if name == "trunk" else 1.41)
        take(c, 0.062, "leaf", 0.47, 0.78)
        take(c, 0.086, "veil", 0.37, 1.67)
    else:
        take(c, 0.006, "rush", 0.93, 1.26)
        take(c, 0.047, "rock" if name == "brush" else "leaf", 0.74, 0.77)
        take(c, 0.081, "steel" if name == "brush" else "drag", 0.32, 0.69)
        for j in range(33):
            at = uniform(0.042, 0.36)
            c.put(at, grain(0.048, choice([1, 2, 3])), 0.52 * np.exp(-at * 5.1))
    c.save(mono=True)

for name in ["seam", "bridge", "stones", "loam", "spritz", "sheet", "lip", "vent", "portal", "scuff"]:
    if not bind(name):
        continue
    c = Clip(name, 0.77 if name in ["portal", "vent", "sheet"] else 0.53)
    if name in ["seam", "bridge"]:
        for at, level, p in [(0.0, 1.0, -0.21), (0.043, 0.76, 0.22), (0.112, 0.19, -0.12)]:
            bass(c, at, 0.97 * level, p, 0.042, 154.0, 54.0)
            c.put(at, modal([108, 181, 252, 477, 780], 0.18, 0.036), 0.51 * level, p)
            take(c, at, "knock" if name == "bridge" else "slam", level, 0.71, p, duration=0.22)
            take(c, at + 0.014, "plank" if name == "bridge" else "pebble", level * 0.56, 0.88, p)
    elif name in ["stones", "loam"]:
        take(c, 0, "grit" if name == "stones" else "drag", 1.0, 1.07)
        take(c, 0.063, "rock" if name == "stones" else "bog", 0.77, 0.89)
        take(c, 0.108, "pebble" if name == "stones" else "leaf", 0.84, 1.24)
        for j in range(24):
            at = uniform(0, 0.36)
            c.put(at, grain(0.038, choice([0, 1, 3])), 0.37 * np.exp(-at * 6.0))
    elif name in ["spritz", "sheet"]:
        take(c, 0.0, "swell" if name == "spritz" else "wash", 1.09, 1.38 if name == "spritz" else 1.17)
        take(c, 0.026, "spatter" if name == "spritz" else "splat", 0.84, 0.84)
        take(c, 0.091, "drag", 0.62, 1.27)
        c.put(0.015, pulse(0.41, 117, 546, 0.007, 0.077), 0.35)
        for j in range(27):
            c.put(uniform(0.04, 0.37), bubble(uniform(0.00091, 0.0038), 0.081), uniform(0.05, 0.17))
    elif name == "lip":
        take(c, 0.0, "slam", 0.77, 0.86)
        take(c, 0.02, "spring", 0.51, 0.63)
        bass(c, 0.0, 0.91, dec=0.048, start=146.0, end=64.0)
    elif name == "vent":
        take(c, 0.0, "rush", 1.21, 0.69)
        take(c, 0.061, "veil", 0.93, 0.79)
        c.put(0.021, pulse(0.58, 947, 4718, 0.013, 0.093), 0.43)
        c.put(0.04, pulse(0.63, 57, 318, 0.037, 0.132), 0.62)
        sweep(c, 0.021, 0.48, 339.0, 71.0, 0.31, peak=0.19)
    elif name == "portal":
        take(c, 0.0, "gust", 1.0, 0.77)
        passby(c, 0.0, 0.67, 0.75, bright=0.58, approach=0.29)
        bass(c, 0.073, 1.1, dec=0.17, start=97.0, end=37.0)
    else:
        # Short lateral chirp as the slip angle tips past the available grip.
        p = c.t
        phase = 692.0 * (1.0 + 0.18 * np.sin(7.0 * p) + 0.022 * wave(31.7, p) + 0.05 * tilt(c.n, 8.0, 107.0))
        squeal = wave(phase, p) + 0.34 * wave(phase * 2.0, p) + 0.19 * wave(phase * 0.5, p)
        c.put(0.0, squeal * envelope(p, 0.018, 0.093), 0.82)
        c.put(0.009, pulse(0.39, 430, 1930, 0.006, 0.091), 0.57)
        take(c, 0.025, "bearing", 0.66, 1.42, start=0.68, duration=0.36)
    c.save(mono=name not in ["vent", "portal", "seam", "bridge"])
if bind("boost"):
    c = Clip("boost", 1.28)
    bass(c, 0.0, 1.02, dec=0.193, start=129.0, end=41.0)
    burst(c, 0.0, 0.34, d=0.34)
    c.put(0.03, pulse(0.66, 110, 463, 0.037, 0.143), 0.57, -0.21)
    c.put(0.018, pulse(0.81, 693, 2517, 0.078, 0.206), 0.31, 0.35)
    c.put(0.04, pulse(0.93, 2801, 8650, 0.014, 0.164), 0.23, 0.16)
    sweep(c, 0.0, 0.89, 75.0, 324.0, 0.39, peak=0.33)
    sweep(c, 0.049, 1.12, 141.0, 631.0, 0.13, peak=0.33)
    sweep(c, 0.013, 0.78, 211.0, 834.0, 0.065, -0.21, peak=0.44)
    c.save()
if bind("fly"):
    c = Clip("fly", 0.73)
    bass(c, 0.0, 0.91, dec=0.057, start=165.0, end=54.0)
    c.put(0.0, modal([123, 195, 361, 927], 0.139, 0.033), 0.45)
    c.put(0.022, creak(0.21, 338.0, 1.39), 0.194, 0.28)
    c.put(0.041, pulse(0.61, 642, 2830, 0.041, 0.131), 0.29, -0.24)
    c.put(0.044, pulse(0.59, 69, 262, 0.029, 0.121), 0.51, 0.19)
    sweep(c, 0.035, 0.54, 259.0, 107.0, 0.31, peak=0.18)
    c.save()
for road in ["asphalt", "dirt"]:
    name = "land_" + road
    if not bind(name):
        continue
    c = Clip(name, 0.87)
    for at, power, side in [(0.0, 1.0, -0.29), (0.047, 0.62, 0.33), (0.124, 0.23, -0.06)]:
        bass(c, at, power * 1.61, side, 0.081, 150.0, 43.0)
        burst(c, at, power * 0.74, side, 0.41 if road == "asphalt" else 0.31)
        c.put(at + 0.007, modal([92, 132, 237, 553, 839], 0.235, 0.057), power * 0.5, side)
    c.put(0.054, creak(0.162, 315.0, 1.58), 0.23, 0.44)
    if road == "dirt":
        for i in range(67):
            u = uniform(0.0, 1.0)
            c.put(
                0.03 + 0.615 * u**2,
                grain(0.057, choice([0, 1, 3])),
                uniform(0.27, 0.66) * (0.99 - 0.89 * u),
                uniform(-0.9, 0.9),
            )
        c.put(0.015, pulse(0.762, 756, 5103, 0.006, 0.145), 0.37, 0.18)
    else:
        c.put(0.06, pulse(0.62, 967, 3024, 0.003, 0.084), 0.18)
        c.put(0.01, ring(734.0, 0.09, 0.034), 0.17)
    c.save()
if bind("wall"):
    c = Clip("wall", 0.92)
    burst(c, 0.0, 0.82, d=0.37)
    bass(c, 0.0, 1.31, dec=0.073)
    c.put(0.008, modal([175, 387, 674, 1612, 2748], 0.44, 0.098, shape=0.77), 0.78)
    c.put(0.042, pulse(0.75, 350, 2600, 0.023, 0.147), 0.52)
    c.put(0.047, creak(0.38, 813.0, 2.48), 0.37)
    for at in rng.uniform(0.03, 0.62, 32):
        c.put(at, grain(0.042, choice([0, 1, 3])), uniform(0.08, 0.41))
    c.save(mono=True)
if bind("hit"):
    c = Clip("hit", 0.59)
    burst(c, 0.0, 0.65, d=0.34)
    bass(c, 0.0, 1.37, dec=0.074, start=196.0, end=53.0)
    c.put(0.0, modal([243, 622, 955, 1107], 0.27, 0.071), 0.64)
    c.put(0.056, modal([163, 371, 612], 0.19, 0.051), 0.28)
    sweep(c, 0.0, 0.24, 1564.0, 375.0, 0.18)
    c.save(mono=True)
if bind("gate"):
    c = Clip("gate", 1.43)
    bass(c, 0.0, 1.85, dec=0.127)
    burst(c, 0.0, 0.8, d=0.63)
    wood(c, 0.012, 0.67, 0.77)
    c.put(0.156, pulse(0.81, 69, 505, 0.036, 0.176), 0.44)
    c.save()
if bind("splash"):
    c = Clip("splash", 0.88)
    wet(c, 0.0, 0.38, 0.62, -0.32)
    wet(c, 0.036, 0.27, 0.48, 0.43)
    c.put(0.004, pulse(0.546, 84, 377, 0.022, 0.082), 0.79)
    c.put(0.091, pulse(0.572, 2049, 7516, 0.023, 0.112), 0.29, 0.18)
    for i in range(83):
        at = uniform(0.068, 0.52)
        c.put(
            at,
            bubble(uniform(0.00084, 0.0051), 0.094),
            uniform(0.08, 0.32) * np.exp(-at * 2.8),
            uniform(-0.91, 0.91),
        )
    c.s *= rise(c.t, 0.036)
    c.save()
if bind("mist"):
    c = Clip("mist", 0.98)
    c.put(0.0, pulse(0.96, 843, 4730, 0.021, 0.218), 0.63)
    c.put(0.022, pulse(0.89, 2900, 10200, 0.027, 0.251), 0.38)
    c.put(0.003, pulse(0.68, 128, 635, 0.009, 0.178), 0.6)
    c.put(0.0, modal([413, 960, 1656], 0.16, 0.023), 0.53)
    c.save()
if bind("soda"):
    c = Clip("soda", 0.54)
    c.put(0.0, modal([680, 1253, 2524, 3720], 0.22, 0.066), 0.55)
    c.put(0.022, pulse(0.46, 2160, 12430, 0.002, 0.091), 0.5)
    c.put(0.0, ring(438, 0.155, 0.033), 0.6)
    c.put(0.026, pulse(0.29, 183, 1645, 0.004, 0.054), 0.56)
    c.save(mono=True)
if bind("bubble"):
    c = Clip("bubble", 0.29)
    c.put(0.0, bubble(0.0082, 0.205), 0.87)
    c.put(0.006, bubble(0.0047, 0.21), 0.62)
    c.put(0.029, bubble(0.0022, 0.18), 0.27)
    c.put(0.001, pulse(0.21, 207, 3730, 0.002, 0.027), 0.43)
    c.save(mono=True)
if bind("whip"):
    c = Clip("whip", 0.52)
    passby(c, 0.0, 0.411, 0.45, bright=2.1, approach=0.34)
    sweep(c, 0.007, 0.29, 215.0, 1883.0, 0.25, peak=0.57)
    c.put(0.181, pulse(0.23, 680, 7610, 0.0005, 0.022), 0.71)
    c.put(0.193, modal([134, 381, 682, 942], 0.26, 0.059), 0.32)
    c.save(mono=True)
if bind("jam"):
    c = Clip("jam", 0.54)
    c.put(0.0, modal([151, 291, 678, 1257], 0.37, 0.091), 0.74)
    c.put(0.099, modal([213, 327, 715, 998], 0.28, 0.069), 0.36)
    c.put(0.052, pulse(0.4, 680, 6900, 0.015, 0.089), 0.33)
    sweep(c, 0.028, 0.44, 506.0, 104.0, 0.41, peak=0.25)
    c.save(mono=True)
if bind("burst"):
    c = Clip("burst", 0.76)
    bass(c, 0.0, 1.14, dec=0.102, start=146.0, end=47.0)
    burst(c, 0.0, 0.71, d=0.53)
    burst(c, 0.027, 0.53, d=0.49)
    c.put(0.007, modal([105, 231, 528, 817], 0.53, 0.073), 0.48)
    c.put(0.077, pulse(0.651, 48, 246, 0.013, 0.165), 0.35)
    c.save(mono=True)
if bind("block"):
    c = Clip("block", 0.42)
    c.put(0.0, modal([389, 816, 1090, 2370], 0.3, 0.027), 0.67)
    sweep(c, 0.0, 0.29, 1470.0, 620.0, 0.17, peak=0.28)
    passby(c, 0.0, 0.34, 0.42, bright=1.4, approach=0.24)
    c.save(mono=True)

# ---- Separate retirement signatures. All timings reference retirement age. --
CONTACT = [0.70, 0.54, 0.63, 0.58, 0.48]
SETTLE = [0.98, 0.75, 0.86, 0.85, 0.82]


def tumble(c, idx):
    body = BODIES[idx]
    base = RESPONSES[idx]
    burst(c, 0.0, 0.69, d=0.55)
    bass(c, 0.0, 1.1, dec=0.145, start=152.0, end=48.0)
    if body == "tin":
        c.put(0.0, shell(0.51, 0, 0.94, 1.12), 1.28)
        c.put(0.028, creak(0.31, 615.0, 1.74), 0.53)
        sweep(c, 0.045, 0.44, 547.0, 134.0, 0.39, peak=0.28)
        for at, power in [
            (0.16, 0.83),
            (0.41, 0.67),
            (0.58, 0.51),
            (0.77, 0.27),
            (0.88, 0.19),
            (1.05, 0.17),
            (1.13, 0.123),
        ]:
            c.put(at, shell(0.44, 0, uniform(0.86, 1.06), 1.3), power, 0.63)
            c.put(at, grain(0.068, 1), power * 0.72, 0.57)
        passby(c, 0.06, 0.59, 0.41, -0.3, 0.61, 0.37)
        c.put(0.13, pulse(0.69, 449, 5320, 0.036, 0.154), 0.32, 0.67)
        for i in range(31):
            c.put(uniform(0.08, 1.12), grain(0.026, choice([1, 3])), uniform(0.06, 0.24), uniform(-0.68, 0.81))
    elif body == "skiff":
        bass(c, 0.035, 1.91, dec=0.219, start=112, end=36.0)
        burst(c, 0.075, 0.94, d=1.08)
        c.put(0.047, pulse(1.23, 59, 313, 0.016, 0.325), 0.72)
        wood(c, 0.061, 0.8, 0.72)
        wood(c, 0.472, 0.38, 0.91)
        c.put(0.19, pulse(1.91, 379, 4180, 0.071, 0.59), 0.18, -0.51)
        for at in rng.uniform(0.32, 1.92, 98):
            c.put(at, grain(0.029, choice([0, 1, 2])), 0.21 * np.exp(-at * 0.86), uniform(-0.93, 0.93))
    elif body == "cart":
        c.put(0.0, shell(0.39, 2, 0.81, 1.19), 1.06)
        c.put(0.04, pulse(0.86, 540, 7600, 0.003, 0.22), 0.43)
        for j in range(11):
            at = uniform(0.08, 0.79)
            position = uniform(-0.92, 0.92)
            step = uniform(0.13, 0.28)
            pitch = uniform(0.71, 1.24)
            for power in [0.55, 0.36, 0.23, 0.16]:
                c.put(at, shell(0.15, 1, pitch, 1.09), power, position)
                c.put(at, grain(0.036, 2), power * 0.39, position)
                at += step
                step *= 0.71
    elif body == "latex":
        wet(c, 0.047, 0.63, 1.15)
        wet(c, 0.231, 0.61, 0.92, 0.49)
        for at in rng.uniform(0.014, 1.17, 28):
            pan = uniform(-0.93, 0.93)
            bass(c, at, 0.29, pan, 0.024, uniform(221.0, 521.0), uniform(96.0, 172.0))
            c.put(at, grain(0.041, 3), 0.79, pan)
            c.put(at + 0.011, bubble(uniform(0.0023, 0.0094), 0.22), 0.39, pan)
    elif body == "chair":
        c.put(0.005, shell(0.38, 2, 0.82, 1.3), 0.81)
        c.put(0.023, creak(0.37, 619.0, 1.97), 0.43, 0.22)
        c.put(0.053, pulse(0.59, 229, 3671, 0.011, 0.155), 0.48)
        sweep(c, 0.021, 0.43, 820.0, 612.0, 0.34, 0.45, 0.28)
        step = 0.225
        at = 0.227
        for j in range(15):
            c.put(at, shell(0.23, 2, uniform(0.97, 1.03), 1.27), 0.63 * 0.91**j, -0.58)
            c.put(at, grain(0.04, 1), 0.21 * 0.92**j, -0.46)
            at += step * uniform(0.92, 1.06)
            step *= 0.862
    at = CONTACT[idx]
    bass(c, at, 1.15, -0.16, 0.063, 143.0, 51.0)
    burst(c, at, 0.42, -0.19, 0.31)
    bass(c, SETTLE[idx], 0.39, -0.13, 0.037, 121.0, 69.0)
    c.put(at + 0.041, pulse(0.51, 381, 2060, 0.017, 0.089), 0.22, -0.28)


for i, body_name in enumerate(BODIES):
    name = "retire_" + body_name
    if bind(name):
        fx = Clip(name, 2.45 if i == 1 else 2.06)
        tumble(fx, i)
        fx.save()
# Rally toys. Short, isolated physical cues so the third cap can ring
# through the next turn without masking the engine or the tire noise.
if bind("cap_pick"):
    fx = Clip("cap_pick", .232)
    fx.put(0., bubble(.0048, .16), .86)
    fx.put(.008, modal([1417, 2436, 3209, 5110], .2, .047), .28)
    fx.put(.001, pulse(.048, 1930, 7960), .11)
    fx.save(peak=.72)

if bind("star_pick"):
    fx = Clip("star_pick", .523)
    fx.put(.0, bubble(.0036, .13), .73)
    fx.put(.014, modal([1163, 2104, 3225, 4114], .46, .13), .54)
    for i in range(5):
        fx.put(.024 + i * .022, bubble(.00295-.00031*i, .11), .37, uniform(-.44, .44))
    fx.save(peak=.74)

if bind("fizz_open"):
    fx = Clip("fizz_open", 1.045)
    fx.put(.0, modal([820, 2339, 2946, 3181, 6145], .27, .038), .73)
    fx.put(.012, pulse(.093, 700, 8000, .0006, .009), .86)
    bass(fx, .023, .79, dec=.133, start=196, end=52)
    fx.put(.028, pulse(.94, 2900, 8790, .006, .196), .39)
    fx.put(.043, pulse(.88, 125, 1310, .084, .226), .6)
    for i in range(55):
        t = uniform(.03, .62)
        fx.put(t, bubble(uniform(.0006, .0042), .13), .21 * math.exp(-t*3.), uniform(-.62,.62))
    fx.save()

if bind("citrus"):
    fx = Clip("citrus", .751)
    wet(fx, .0, .75, .6)
    bass(fx, .001, .46, dec=.106, start=263, end=68)
    fx.put(.016, pulse(.29, 663, 2650, .0023, .039), .64)
    fx.save()

if bind("pull_tab"):
    fx = Clip("pull_tab", .344)
    sweep(fx, .0, .27, 336., 1590., .36, peak=.65)
    fx.put(.114, modal([1725, 2147, 6055], .21, .06), .41)
    fx.save(peak=.74)

if bind("prize"):
    fx = Clip("prize", .846)
    fx.put(.0, modal([764, 1361, 2125, 3115, 4114], .67, .148), .46)
    fx.put(.052, bubble(.0039, .19), .58, .11)
    fx.put(.099, bubble(.0032, .16), .38, -.14)
    fx.put(.127, modal([1580, 2222, 3639, 5106], .688, .19), .35)
    fx.put(.019, pulse(.33, 1600, 8870, .028, .05), .23)
    fx.save(peak=.8)

variants = render(FOLDER, bank, sys.argv[1:])
if not sys.argv[1:]:
    gd = [
        "extends RefCounted",
        "",
        "## Preload PCM resources before the starting grid. Generated by sounddesign.py.",
        "const LOOPS := {",
    ]
    for looping in [True, False]:
        if not looping:
            gd += ["}", "const CUES := {"]
        for name, is_loop in bank.items():
            if is_loop == looping:
                gd += ['\t"%s": preload("res://ui/sounds/%s.wav"),' % (name, name)]
    gd += ["}", "const VARIANTS := {"]
    for key, names in variants.items():
        gd.append('\t"%s": %s,' % (key, json.dumps(names)))
    gd += ["}", ""]
    (UI / "sound_bank.gd").write_text("\n".join(gd))
