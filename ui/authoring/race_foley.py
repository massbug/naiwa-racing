"""Offline edits of the Sound takes in foley/. Times refer to the mono masters.
Use the legacy render as an underlay for wheel load and material resonance.
"""
from pathlib import Path

import numpy as np
from scipy import signal
from scipy.io import wavfile

RATE = 32000


def frame(t):
    return round(t * RATE)


def unit(x):
    return x / max(1e-8, np.sqrt(np.mean(x*x)))


def read(p):
    rate, x = wavfile.read(p)
    assert rate == RATE and x.dtype == np.int16
    return x.astype(float) if x.ndim == 1 else x.mean(axis=1)


def cut(x, a, b, rate=1., hi=10500, lo=55):
    x = x[frame(a):frame(b)]
    filt = signal.butter(3, (lo/rate, min(14800, hi/rate)), fs=RATE, btype='band', output='sos')
    x = signal.sosfilt(filt, x)
    if rate != 1.:
        x = np.interp(np.arange(0, len(x)-1, rate), np.arange(len(x)), x)
    return unit(x)


def join(x, seconds):
    # Equal-power overlap. The wrap itself is two adjacent source samples.
    n = frame(seconds)
    a = np.linspace(0., np.pi/2, n)
    return np.r_[x[n:-n], np.cos(a)*x[-n:] + np.sin(a)*x[:n]]


def render(folder, bank, prefixes):
    src = {p.stem: read(p) for p in (Path(__file__).parent / 'foley').glob('*.wav')}
    field = Path(__file__).parent / 'field'
    variants = {}

    def selected(name):
        return not prefixes or name.startswith(tuple(prefixes))

    def save(name, x, loop=False):
        bank[name] = loop
        x -= x.mean()
        if loop:
            # Put the seam in a low-slope region of the already continuous loop.
            i = np.argmin(np.abs(np.diff(x[:800])))
            x = np.roll(x, -i-1)
            x = .78*np.tanh(unit(x)*.204)
            x *= min(.155/np.std(x), .83/np.max(abs(x)))
        else:
            n = min(frame(.046), len(x)//5)
            x[:24] *= np.linspace(0, 1, 24)
            x[-n:] *= np.linspace(1, 0, n)**2
            # Preserve attack dynamics. Control rare, very narrow click peaks.
            x = .82*np.tanh(x*min(.20/np.std(x), 2.0/np.max(abs(x))))
        wavfile.write(folder / (name+'.wav'), RATE, np.round(x*32767).astype(np.int16))

    def bed(name, take, start, end, rate, hi, body, overlap=.26):
        if not selected(name):
            return
        dry = cut(src[take], start, end, rate, hi)
        # Keep the low wheel resonance, leaving the transients to the new take.
        base = cut(read(folder / (name+'.wav')), 0, len(dry)/RATE, hi=930)
        save(name, join(dry + body*base, overlap), True)

    bed('tin', 'tin', .34, 3.93, .91, 4400, .71)
    bed('skiff', 'skiff', .16, 4.28, .86, 3700, .83)
    bed('cart', 'basket', 1.17, 5.49, 1.06, 4900, .51)
    bed('latex', 'latex', .22, 4.28, .92, 5200, .54)
    bed('chair', 'chair', 1.15, 4.28, .97, 6500, .58)
    bed('tarmac', 'tires', .16, 4.41, 1., 6700, .44)
    bed('scrub', 'skid', 1.12, 4.16, .94, 6300, .39)
    bed('coast', 'chair', .76, 4.28, 1.13, 4400, .68)

    def layer(key, a=0, b=9, rate=1., gain=1., at=0., hi=10000):
        x = src[key] if key in src else read(field / (key+'.wav'))
        y = cut(x, a, b, rate, hi)
        # Scale layers by peak and energy together so a tiny click will not
        # overwhelm a long, low-pressure tail.
        y *= gain / np.sqrt(np.max(abs(y)))
        n = min(len(y)//6, frame(.028))
        y[:24] *= np.linspace(0, 1, 24)
        y[-n:] *= np.linspace(1, 0, n)
        return frame(at), y

    def cue(key, duration, *parts, index=0):
        name = key + ('_'+str(index+1) if index else '')
        if index:
            variants.setdefault(key, [key]).append(name)
        if not selected(name):
            return
        x = np.zeros(frame(duration))
        for at, y in parts:
            target = x[at:at+len(y)]
            target += y[:len(target)]
        save(name, x)

    L = layer
    cue('select', .105, L('switches', .781, .94, .84, hi=6900))
    cue('start', .29, L('switches', 2.8, 3.05, .78), L('chair', 4.49, 4.77, .81, .6, .047))
    cue('count', .302, L('switches', 4.517, 4.83, .68, hi=6200))
    cue('go', .66, L('switches', 7.078, 8.25, .66, hi=3600), L('air', 4.54, 5.09, 1., .43))
    cue('fly', .73, L('air', .23, 1.41, 1.45, hi=5400))
    cue('mist', .86, L('tin', 7.036, 7.98, .96, .75), L('air', 7.028, 7.39, .61, 1., .04))
    cue('soda_open', .44, L('cart', 5.517, 5.93, .97), L('air', 8.11, 8.36, .76, .52, .043))
    cue('dash', .91, L('chair', 4.49, 5.83, 1.37), L('air', .29, 1.57, 1.48, .83, .02))
    # Near the line only. Use the distant spectators at launch, then a
    # wider group reaction and a gentle, distant tail over the finish camera.
    for name, a, b, rate, blend in [('applause', 4.24, 6.46, .97, .72),
                                    ('cheer', 2.33, 5.76, 1., .83)]:
        if selected(name):
            x = cut(src['spectators'], a, b, rate, hi=7100, lo=180)
            x = unit(np.tanh(x*.42))
            x[:frame(.092)] *= np.linspace(0., 1., frame(.092))
            x[-frame(blend):] *= np.linspace(1., 0., frame(blend))**2
            save(name, x)

    for i, (start, snap, throw, pop, speed) in enumerate([
        (.252, 4.54, .32, 4.874, 1.), (2.111, 5.335, 2.15, 5.122, .91),
        (4.482, 6.035, 3.71, 5.276, 1.09)
    ]):
        thud = L('impact', start, start+.227, speed, hi=4700)
        cue('hit', .31, thud, L('crack', rate=speed, gain=.36, at=.012), index=i)
        cue('wall', .43, thud, L('tires', 5.1, 5.52, speed, .49, .017),
            L('grit', rate=speed, gain=.34, at=.05), index=i)
        rear = L('impact', 7., 7.23, .85*speed, .46, .094, 1300)
        cue('land_asphalt', .39, thud, rear, L('tires', .95, 1.24, speed, .27), index=i)
        cue('land_dirt', .45, L('impact', start, start+.23, .81*speed, .67, hi=980),
            rear, L('bog', rate=speed, gain=.76), L('grit', rate=speed, gain=.48, at=.043), index=i)
        cue('sling', .241, L('tin', snap, snap+.22), L('cut', rate=1.35, gain=.47), index=i)
        cue('whip', .34, L('lasso', throw, throw+.28, .79), L('twist', rate=speed, gain=.39, at=.057), index=i)
        cue('soda', .264, L('cart', [1., 1.81, 4.165][i], [1.13, 1.95, 4.3][i], .79),
            L('foil', rate=speed, gain=.33), L('air', 7.04, 7.25, 1.24*speed, .59), index=i)
        cue('bubble', .169, L('latex', pop, pop+.15, speed),
            L('spatter', rate=1.18*speed, gain=.29), index=i)
        cue('splash', .332, L('latex', 7.024+.008*i, 7.43, speed),
            L(['splat','wash','glob'][i], rate=speed, gain=.52), index=i)
        # A pair of muzzles is one voice. Offset the second recoil slightly.
        a, b = (.719, 4.887) if i != 1 else (4.887, .719)
        cue('burst', .51, L('cannon', a, a+.62, speed), L('cannon', b, b+.53, 1.1, .59, .032+.007*i),
            L('skiff', [4.48, 4.87, 6.97][i], 7.6, speed, .4, .076), index=i)
        cue('boost', .59, L('air', .656, 1.46, 1.31*speed, hi=5400),
            L('air', 8.11, 8.42, .72*speed, .82), L('impact', start, start+.18, speed, .75, hi=720), index=i)
        cue('drift_release', .44, L('tires', 4.497, 4.99, 1.26*speed, hi=5400),
            L('air', 7.03, 7.4, .93*speed, .69, .05), index=i)
        cue('scuff', .23, L('tires', 5.03+i*.12, 5.41+i*.12, speed, hi=5300),
            L('skid', 6.58, 6.91, speed, .51), index=i)
    return variants
