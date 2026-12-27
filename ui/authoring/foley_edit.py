"""Offline PCM editing for the mountain sound bank. Source time is in seconds.

All audio is cut from the verified Sound takes next to this file. Never use
the previous bank as input. Each loop is an integer number of periods of
each layer, with a crossfade at its own wrap point, before the layers sum.
"""
from __future__ import annotations

from dataclasses import dataclass
from fractions import Fraction
from functools import lru_cache
import hashlib
import json
from pathlib import Path

import numpy as np
from scipy import signal
from scipy.io import wavfile
from scipy.ndimage import uniform_filter1d

SOURCES = Path(__file__).resolve().parent / "mountain"
FILES = json.loads((SOURCES / "sources.json").read_text())["takes"]
RATE = 32000
MS = RATE // 1000


def db(amount):
    return 10.0 ** (amount / 20.0)


def rms(x):
    return np.sqrt(np.mean(x * x))


@lru_cache(maxsize=10)
def recording(take):
    file = SOURCES / (take + ".wav")
    spec = FILES[take]
    if hashlib.sha256(file.read_bytes()).hexdigest() != spec["sha256"]:
        raise ValueError("Changed source " + take)
    rate, x = wavfile.read(file)
    if rate != RATE or x.dtype != np.int16 or len(x) != round(RATE * spec["length"]):
        raise ValueError("Invalid audio format " + take)
    x = x.reshape(len(x), -1)
    if x.shape[1] != spec["channels"] or x.shape[1] not in (1, 2):
        raise ValueError("Invalid channel count " + take)
    return x.astype(np.float64) / 32768


def cut(take, start, end, lo, hi):
    track = recording(take)
    if not 0 <= start < end <= len(track) / RATE:
        raise ValueError(f"Outside {take}: {start} to {end}")
    x = track[round(start * RATE):round(end * RATE)]
    # Pad with a reflection so very quiet starts do not acquire a DC step.
    sos = signal.butter(3, (lo, hi), "bandpass", fs=RATE, output="sos")
    y = signal.sosfiltfilt(sos, x, axis=0, padlen=min(len(x)-1, 16*MS))
    if rms(y) < 1e-6:
        raise ValueError(f"Empty cut {take}: {start} to {end}")
    return y


def spatial(x, pan, width=1.):
    center = np.mean(x, axis=1)
    side = .5 * (x[:, 0] - x[:, -1]) * width
    return np.column_stack(((center+side)*np.sqrt(1-pan), (center-side)*np.sqrt(1+pan)))


def hottest(x, ms=30):
    power = np.mean(x*x, axis=1)
    return np.sqrt(uniform_filter1d(power, min(ms*MS, len(x)), mode="constant").max())


def ride(x, ms, ratio=.30, limit=5.0):
    """Restrain occasional sharp spikes while preserving material texture."""
    power = np.mean(x*x, axis=1)
    avg = uniform_filter1d(power, ms*MS, mode="wrap")
    rel = 10*np.log10(np.maximum(avg, 1.e-16) / np.mean(power))
    return x * db(np.clip(-ratio*rel, -limit, limit))[:, None]


@dataclass(frozen=True)
class Layer:
    take: str
    begin: float
    end: float
    gain: float = 0.
    lo: float = 65.
    hi: float = 9500.
    pan: float = 0.
    times: int = 1
    delay: float = 0.

    def loop(self, frames):
        x = cut(self.take, self.begin, self.end, self.lo, self.hi)
        x = ride(x, 230, .44, 7.)
        n = min(round(.37*RATE), len(x)//6)
        # Seam is between adjacent source samples, not between two fades
        # to silence. Even a quiet phase of the loop keeps its full width.
        a = np.linspace(0., np.pi*.5, n)[:, None]
        x[-n:] = x[-n:]*np.cos(a) + x[:n]*np.sin(a)
        x = x[n:]
        stretch = len(x)*self.times / frames
        if not .45 < stretch < 1.95:
            raise ValueError(f"Unexpected speed {stretch} for {self.take}")
        # The signal is now periodic. Fourier resampling maps each layer
        # to the exact loop duration without a rounding error at the seam.
        x = signal.resample(np.tile(x, (self.times, 1)), frames, axis=0)
        x = spatial(x, self.pan, .82)
        return np.roll(x, round(self.delay*RATE), axis=0) * (db(self.gain)/rms(x))


@dataclass(frozen=True)
class Hit:
    take: str
    begin: float
    end: float
    at: float = 0.
    gain: float = 0.
    speed: float = 1.
    lo: float = 65.
    hi: float = 11000.
    pan: float = 0.
    snap: bool = True
    decay: float = 0.

    def render(self):
        x = cut(self.take, self.begin, self.end, self.lo, self.hi)
        if self.snap:
            # The 1.5 ms pre-roll keeps the first click intact. Register
            # each layer at the onset, not at the loudest sample.
            p = uniform_filter1d(np.mean(x*x, axis=1), MS, mode="constant")
            audible = np.flatnonzero(p >= p.max() * .0025)
            x = x[max(0, audible[0]-48):audible[-1]+1+60*MS]
        if self.speed != 1.:
            ratio = Fraction(1./self.speed).limit_denominator(256)
            x = signal.resample_poly(x, ratio.numerator, ratio.denominator, axis=0)
        n = min(len(x)//5, 24 if self.snap else 11*MS)
        x[:n] *= np.sin(np.linspace(0., np.pi/2., n))[:, None]**2
        n = min(len(x)//3, 40*MS)
        x[-n:] *= np.cos(np.linspace(0., np.pi/2., n))[:, None]**2
        if self.decay > 0:
            x *= np.exp(-np.arange(len(x))/(RATE*self.decay))[:, None]
        x = spatial(x, self.pan, .78)
        return x * (db(self.gain)/hottest(x, 20))


def pcm(x, stereo):
    # Tape width only where it can survive the mono/speaker check. Point
    # sources are positioned at runtime rather than baked into one ear.
    if not stereo:
        x = x.mean(axis=1)
    peak = np.max(abs(x))
    if peak > .57:
        # Only the short transient peaks cross the soft knee.
        x = np.sign(x) * (np.minimum(np.abs(x), .57)
                         + .185*np.tanh(np.maximum(0., np.abs(x)-.57)/.185))
    if not np.all(np.isfinite(x)) or rms(x) < .003:
        raise ValueError("Empty or invalid audio")
    # A 32 kHz transient can peak between two samples after conversion to
    # the output rate. Leave headroom there as well as on the integer grid.
    true_peak = np.max(np.abs(signal.resample_poly(x, 4, 1, axis=0, padtype="wrap")))
    if true_peak > db(-1.7):
        x *= db(-1.7)/true_peak
    return np.rint(32767*x).astype("<i2")


def verify_pcm(key, data, loop):
    """Check the files after quantization, including the loop join and mono sum."""
    if data.dtype != np.int16 or data.size == 0:
        raise ValueError(f"Expected signed 16-bit PCM for {key}")
    x = data.reshape(len(data), -1).astype(np.float64) / 32768.
    if x.shape[1] not in (1, 2) or rms(x) < .003:
        raise ValueError(f"Invalid mix for {key}")
    if rms(x.mean(axis=1)) < rms(x) * db(-3.1):
        raise ValueError(f"Phase cancellation on mono playback for {key}")
    if loop:
        jump = abs(x[-1] - x[0])
        reference = np.quantile(abs(np.diff(x, axis=0)), .9999, axis=0)
        if np.any(jump > reference):
            raise ValueError(f"Audible step at loop seam for {key}")
    elif np.any(x[[0, -1]]):
        raise ValueError(f"Event must start and end at zero for {key}")
    pad = "wrap" if loop else "constant"
    peak = np.max(abs(signal.resample_poly(x, 4, 1, axis=0, padtype=pad)))
    if peak > db(-1.6):
        raise ValueError(f"Too little intersample headroom for {key}")


def bed(duration, *layers, stereo=True, level=-17.8):
    size = round(duration*RATE)
    x = sum(layer.loop(size) for layer in layers)
    x = ride(x, 110, .27, 4.)
    return pcm(x*db(level)/rms(x), stereo)


def event(duration, *hits, stereo=False, level=-13.5):
    n = round(duration*RATE)
    mix = np.zeros((n, 2))
    for hit in hits:
        x = hit.render()
        offset = round(hit.at*RATE)
        size = min(len(x), n-offset)
        if size <= 0:
            raise ValueError(f"Hit outside clip {hit}")
        mix[offset:offset+size] += x[:size]
    tail = min(n//4, 45*MS)
    mix[-tail:] *= np.cos(np.linspace(0., np.pi/2., tail))[:, None]**2
    return pcm(mix*db(level)/hottest(mix, 38), stereo)
