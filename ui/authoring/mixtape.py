"""Master the original Sound performances. Optional, independent of WAV rebuild."""
from pathlib import Path
import argparse
import subprocess
import tempfile

import numpy as np
from scipy.io import wavfile
from scipy.signal import butter, sosfiltfilt, resample_poly

# session, resource, bars, tempo, trim (dB), stereo side gain, join (ms)
CUTS = (
    ("garage", "summit", 32, 99, -1.2, 1., 9),
    ("ridge", "downhill", 72, 140, -1.8, 1.19, 7),
    ("cedar", "timberline", 64, 132, -.5, 1.55, 5),
    ("redline", "redline", 48, 174, -1.65, 1., 8),
    ("switchback", "switchback", 56, 168, -.6, 1.07, 7),
    ("gold", "gold", 16, 112, -.25, 1.09, 9),
    ("replay", "replay", 16, 92, -.4, 1.04, 6),
)
UI = Path(__file__).resolve().parents[1]


def master(originals, temp, take, cue, bars, tempo, trim, width, join):
    rate, pcm = wavfile.read(originals / (take + ".wav"))
    n = round(rate * bars * 240 / tempo)
    overlap = round(rate * join / 1000)
    if rate != 48000 or pcm.dtype != np.int16 or pcm.shape[1] != 2 or len(pcm) <= n + overlap:
        raise ValueError(f"Unexpected source for {take}")
    music = pcm.astype(np.float64) / 32768
    # Reserve the bottom octave for suspension hits. Keep the bass centered.
    music = sosfiltfilt(butter(2, 32, 'high', fs=rate, output='sos'), music, axis=0)
    side = (music[:, 0] - music[:, 1]) * .5
    side = sosfiltfilt(butter(2, 155, 'high', fs=rate, output='sos'), side)
    music = music.mean(axis=1, keepdims=True) + width * side[:, None] * [1., -1.]
    music *= 10 ** (trim / 20)
    # Ride the quieter opening verse up to the first break, preserving fills.
    if take == 'ridge':
        music[:rate*28] *= np.interp(np.arange(rate*28) / rate,
                                     [0, 23, 28], [1.16, 1.16, 1.])[:, None]
    # Use the next downbeat as the pre-roll. The two sides of the actual
    # wrap are adjacent source samples. Never fade the kick to silence.
    a = np.linspace(0, np.pi/2, overlap)[:, None]
    music[:overlap] = music[:overlap] * np.sin(a)**2 + music[n:n+overlap] * np.cos(a)**2
    music = music[:n]
    if abs(music).max() > .90:
        raise ValueError(f"Insufficient headroom on {take}")
    ref = temp / (cue + ".wav")
    wavfile.write(ref, rate, np.rint(music * 32767).astype('<i2'))
    subprocess.run(["sox", str(ref), "-C", "6.5", str(UI / (cue + ".ogg"))], check=True)
    print(f"{cue}: {n/rate:.3f}s, {bars} bars, {tempo} bpm")


def impacts(originals):
    """Short accents from a single original studio effects performance."""
    rate, data = wavfile.read(originals / "punch.wav")
    assert rate == 48000
    x = data.mean(axis=1) / 32768.
    for cue, begin, end, attack, tail in [
        ("ratchet", .331, .87, .002, .08),
        ("afterburn", 1.91, 3.59, .017, .37),
        ("strike", 3.951, 4.48, .003, .085),
        ("slam", 5.967, 6.73, .003, .22),
        ("rebound", 6.736, 7.57, .006, .24),
        ("aircut", 10.38, 11.59, .095, .14),
        ("split", 11.781, 13.58, .036, .48),
    ]:
        y = x[round(begin*rate):round(end*rate)].copy()
        y = sosfiltfilt(butter(2, 46, 'high', fs=rate, output='sos'), y)
        fade = np.minimum(np.arange(len(y))/(rate*attack), np.arange(len(y))[::-1]/(rate*tail))
        y = resample_poly(y * np.sin(np.minimum(1.,fade)*np.pi*.5)**2, 2, 3)
        y *= .86/max(abs(y))
        wavfile.write(UI / "sounds" / (cue+".wav"), 32000, np.rint(y*32767).astype("<i2"))


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("originals", type=Path, help="Folder with the original Sound WAVs")
    args = parser.parse_args()
    impacts(args.originals)
    with tempfile.TemporaryDirectory() as scratch:
        for cut in CUTS:
            master(args.originals, Path(scratch), *cut)
