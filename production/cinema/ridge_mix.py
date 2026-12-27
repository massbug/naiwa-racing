"""Refresh sound on locked 60 fps gameplay picture without recoding the video.

The input directory should hold stereo 48 kHz WAVs from the corresponding
takes. Use the same input sequence, capture rate and game revision. Compare
the capture logs before replacing sound. See production/RIDGE.md.
"""
import argparse
from pathlib import Path
import re
import subprocess as sp

import numpy as np
from scipy.io import wavfile

from ridge import HANDLE, HZ, SAMPLES, SHOTS, probe

RATE = HZ * SAMPLES


def meter(file):
    result = sp.run(["ffmpeg", "-hide_banner", "-nostats", "-nostdin", "-xerror", "-i", file,
                     "-map", "0:a:0", "-af", "ebur128=peak=true:framelog=verbose", "-f", "null", "-"],
                    capture_output=True, check=True, text=True)
    level = float(re.search(r"I:\s+(-?[\d.]+) LUFS", result.stderr)[1])
    peak = float(re.search(r"Peak:\s+(-?[\d.]+) dBFS", result.stderr)[1])
    return level, peak


def picture_hash(path):
    return sp.check_output(["ffmpeg", "-v", "error", "-nostdin", "-xerror", "-i", path,
                            "-map", "0:v:0", "-c:v", "copy", "-f", "hash", "-"])


def edit(directory, shots):
    frames = sum(b-a for _, a, b in shots)
    track = np.zeros((frames*SAMPLES, 2), dtype='f8')
    cursor = 0
    width = HANDLE*SAMPLES
    # At each cut, cross-fade through two frames on either side. Both
    # sources are still in exact sample sync with their respective picture.
    fade = np.linspace(0., 1., 2*width)[:, None]
    for i, (key, a, b) in enumerate(shots):
        rate, data = wavfile.read(directory/(key+".wav"), mmap=True)
        lead = width if i else 0
        tail = width if i+1 < len(shots) else 0
        if (data.ndim != 2 or data.shape[1] != 2 or rate != RATE or data.dtype != np.int16
                or len(data) % SAMPLES or a*SAMPLES < lead or b*SAMPLES+tail > len(data)):
            raise ValueError(f"Unexpected sound format, length, or missing handles for {key}")
        run = (b-a)*SAMPLES
        insert = data[a*SAMPLES-lead:b*SAMPLES+tail].astype('f8')/32768
        if lead:
            insert[:2*lead] *= fade
        if tail:
            insert[-2*tail:] *= 1.-fade
        track[cursor-lead:cursor+run+tail] += insert
        cursor += run
    if cursor != len(track):
        raise ValueError("Unexpected start or end sample")
    for n, view in [(round(.06*RATE), track), (round(.28*RATE), track[::-1])]:
        view[:n] *= np.linspace(0., 1., n)[:, None]
    return track


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directory", type=Path)
    parser.add_argument("picture", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("--lap", choices=["pass", "trail"], help="Keep one continuous take")
    args = parser.parse_args()
    target = args.output
    wave = target.with_suffix(".wav")
    if target.suffix != ".mp4" or target.exists() or wave.exists():
        parser.error("Use a new output name ending in .mp4, with no corresponding WAV")
    frames = probe(args.picture)[0]
    shots = [(args.lap, 0, frames)] if args.lap else SHOTS
    track = edit(args.directory, shots)
    if frames*SAMPLES != len(track):
        raise ValueError("Picture does not match the edit")
    # A single gain adjustment. Do not level individual manoeuvres, soften
    # the leading edge of impacts or bring up background during airtime.
    wavfile.write(wave, RATE, np.rint(track*32767).astype("<i2"))
    level, peak = meter(wave)
    gain = min(-19.5-level, -2.15-peak)
    track *= 10**(gain/20)
    if not np.isfinite(track).all() or abs(track).max() >= 1.:
        raise ValueError("No headroom")
    wavfile.write(wave, RATE, np.rint(track*32767).astype("<i2"))
    sp.run(["ffmpeg", "-v", "error", "-nostdin", "-n", "-xerror", "-i", args.picture,
            "-i", wave, "-map", "0:v:0", "-map", "1:a:0", "-map_metadata", "0",
            "-c:v", "copy", "-c:a", "aac", "-b:a", "224k", "-ar", str(RATE),
            "-movflags", "+faststart", target], check=True)
    if probe(target)[0] != frames or picture_hash(args.picture) != picture_hash(target):
        raise ValueError("Video stream changed")
    for file in [wave, target]:
        loudness, sample_peak = meter(file)
        if sample_peak > -1.0:
            raise ValueError(f"Check encoded headroom in {file}")
        print(f"{file.name}  {frames} frames  {frames/HZ:.3f} s  {loudness} LUFS  {sample_peak} dBTP")


if __name__ == "__main__":
    main()
