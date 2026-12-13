"""Check every decoded frame against the original wall-clock viewport buffers.

Use area averages to compare the two at 320x180. A separate check_film pass
compares selected frames at full resolution and tests encoded audio levels.
Source checksums here cover the exact P7 file, including its ASCII header.
Run after encoding and before reclaiming the raw capture scratch space.
"""
import csv
import hashlib
import json
from pathlib import Path
import subprocess as sp
import sys

import cv2
import numpy as np

from collect import FILMS, read


def audio(path):
    data = sp.check_output([
        'ffmpeg', '-v', 'error', '-nostdin', '-xerror', '-i', str(path),
        '-vn', '-ar', '48000', '-ac', '2', '-f', 'f32le', 'pipe:1',
    ])
    return np.frombuffer(data, dtype='<f4').reshape(-1, 2)


def audio_check(source, movie):
    # MP4 samples can end with a partial AAC frame. Compare the shared portion
    # at zero lag, without aligning the waveforms or normalizing their gain.
    before, after = audio(source), audio(movie)
    n = min(len(before), len(after))
    assert abs(len(before) - len(after)) < 4096 and n > 48000
    stats = []
    for channel in range(2):
        x = before[:n, channel].astype(np.float64)
        y = after[:n, channel].astype(np.float64)
        rms = np.sqrt(np.mean(x * x))
        error = np.sqrt(np.mean((x - y) ** 2))
        ratio = float(np.mean(x*y) / (rms * np.sqrt(np.mean(y*y))))
        assert rms > .0001 and ratio > .94, (channel, rms, ratio)
        stats.append(dict(channel=channel, normalized_dot=round(ratio, 7),
                          rms_error=round(float(error), 7)))
    return dict(rate=48000, compared_stereo_samples=n, before=len(before), after=len(after), levels=stats)


def check(root, i):
    assert 1 <= i <= 3
    tag, title = FILMS[i][:2]
    game = root / 'movie' / tag
    proof = root / 'release' / '核验' / '录制' / tag
    movie = root / 'release' / '影片' / (title + '.mp4')
    raw = read(game / 'lap.json')
    enc = read(game / 'encode.json')
    frames = list(csv.DictReader((game / 'clock.csv').open()))
    assert len(frames) == raw['count'] == raw['writer']['saved'] == enc['images']
    assert not raw['writer']['dropped'] and enc['time_error_ms'] < 2
    size = (enc['video']['width'], enc['video']['height'])
    assert size == (1920, 1080)
    head = ('P7\nWIDTH %d\nHEIGHT %d\nDEPTH 4\nMAXVAL 255\n'
            'TUPLTYPE RGB_ALPHA\nENDHDR\n' % size).encode()
    filt = ('scale=w=320:h=180:in_color_matrix=bt709:in_range=tv:out_range=full:'
            'flags=area+accurate_rnd+full_chroma_int,format=rgb24')
    ff = sp.Popen(['ffmpeg', '-v', 'error', '-nostdin', '-xerror', '-threads', '3',
                   '-i', str(movie), '-an', '-vf', filt, '-filter_threads', '1',
                   '-fps_mode', 'passthrough', '-enc_time_base:v', '1:60000',
                   '-f', 'rawvideo', 'pipe:1'], stdout=sp.PIPE)
    rows = []
    try:
        for n, frame in enumerate(frames):
            assert int(frame['step']) == n and frame['image'] == 'w%06d' % n
            rgb = ff.stdout.read(320*180*3)
            assert len(rgb) == 320*180*3, (tag, n)
            decoded = np.frombuffer(rgb, np.uint8).reshape(180, 320, 3)
            pam = (game / (frame['image'] + '.pam')).read_bytes()
            assert pam.startswith(head)
            pixels = np.frombuffer(pam, np.uint8, offset=len(head)).reshape(1080, 1920, 4)
            ref = cv2.resize(pixels, (320, 180), interpolation=cv2.INTER_AREA)
            mae = float(np.mean(np.abs(ref[:, :, :3].astype(np.int16) - decoded)))
            rows.append([n, int(frame['wall_us']), hashlib.sha256(pam).hexdigest(), round(mae, 5)])
            if (n + 1) % 1200 == 0:
                print(tag, n+1, 'compared', flush=True)
        assert ff.stdout.read(1) == b'' and ff.wait() == 0
    finally:
        if ff.poll() is None:
            ff.terminate()
            ff.wait()
    errors = np.asarray([v[-1] for v in rows])
    stats = dict(count=len(rows), source_files='SHA-256 of PAM', area=[320, 180],
                 rgb_mae=float(np.round(errors.mean(), 6)), worst_mae=float(errors.max()),
                 worst_frame=int(errors.argmax()), unique_sha256=len(set(v[2] for v in rows)),
                 audio=audio_check(game / 'clock.wav', movie))
    print(tag, stats, flush=True)
    assert stats['worst_mae'] < 4., stats
    with (proof / 'sequence.csv').open('w', newline='') as f:
        table = csv.writer(f)
        table.writerow(['frame', 'wall_us', 'source_sha256', 'area_rgb_mae'])
        table.writerows(rows)
    (proof / 'sequence.json').write_text(json.dumps(stats, indent=2)+'\n')


if __name__ == '__main__':
    cv2.setNumThreads(1)
    for idx in sys.argv[2:] or (1, 2, 3):
        check(Path(sys.argv[1]), int(idx))
