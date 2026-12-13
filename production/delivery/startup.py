"""Turn CoreAudio --switch-check runs into a reproducible offline A/B panel."""
import argparse
import csv
import json
from pathlib import Path
import shutil
from statistics import median
import wave

import numpy as np


def inspect_run(folder, name, title, target):
    doc = json.loads((folder/'keys.json').read_text())
    assert doc['release'] and doc['driver'] == 'metal' and doc['audio'] == 'CoreAudio'
    assert doc['device'].startswith('Apple M3')
    events = doc['markers']
    frames = doc['frames']
    assert all(a[1] < b[1] for a,b in zip(frames, frames[1:]))
    times = {label: t for t,label,_ in events}
    assert events[1][1:] == ['menu','1']
    boot = [row for row in frames if row[3] == 'boot']
    switches = []
    for i,(t, label, key) in enumerate(events):
        if not label.startswith('switch '):
            continue
        following = next(row for row in frames if row[3] == label)
        assert events[i+1][1] == 'returned' and events[i+2][1] == 'presented'
        assert key == ('E' if len(switches)%2 == 0 else 'Q')
        assert t <= events[i+1][0] <= following[1] <= events[i+2][0]
        switches.append(dict(key=key, offset=round((t-times['initialize'])/1e6, 5),
                             first_ms=round((following[1]-t)/1000, 3),
                             handler_ms=round((events[i+1][0]-t)/1000, 3)))
    assert len(switches) == 12
    src = folder/'monitor.wav'
    with wave.open(str(src), 'rb') as wav:
        sr = wav.getframerate()
        assert wav.getnchannels() == 2 and wav.getsampwidth() == 2 and sr == 48000
        audio = np.frombuffer(wav.readframes(wav.getnframes()), dtype='<i2').astype(np.float32)
    audio = audio.reshape(-1,2) / 32768.0
    seconds = len(audio)/sr
    assert abs(seconds-(times['end']-times['initialize'])/1e6) < .25
    peak = np.abs(audio).max(axis=1)
    onset = np.flatnonzero(peak > .001)[0]/sr
    # Peak envelope of 10 ms PCM blocks, log amplitude from -60 to 0 dB.
    chunk = sr//100
    points = peak[:(len(peak)//chunk)*chunk].reshape(-1,chunk).max(axis=1)
    envelope = np.rint(100*np.clip(1+np.log10(np.maximum(points,1e-6))/3,0,1)).astype(int)
    def stamp(key):
        return round((times[key]-times['initialize'])/1e6,5)
    quiet = peak[round((stamp('mute')+.22)*sr):round((stamp('unmute')-.12)*sr)]
    assert quiet.size and peak.max() > .01
    desc = dict(name=name,title=title,size=doc['size'],gpu=doc['device'],duration=round(seconds,4),
                menu_ms=round(times['menu']/1000,3),loading_ms=round((times['menu']-times['initialize'])/1000,3),
                freeze_ms=round(max(row[2] for row in boot)/1000,3),
                ticks_ms=round(times['initialize']/1000,3),onset_ms=round(onset*1000,2),
                switches=switches,median_ms=round(median(v['first_ms'] for v in switches),3),
                mute=stamp('mute'),unmute=stamp('unmute'),start=stamp('start'),
                muted_peak=float(quiet.max()),wave=envelope.tolist())
    if target:
        dest = target/'核验'/'启动与切换'/name
        dest.mkdir(exist_ok=True,parents=True)
        shutil.copyfile(src,dest/'monitor.wav')
        shutil.copyfile(folder/'keys.json',dest/'keys.json')
        desc['audio'] = (dest/'monitor.wav').relative_to(target).as_posix()
        desc['raw'] = (dest/'keys.json').relative_to(target).as_posix()
        with (dest/'switch.csv').open('w',newline='') as out:
            writer = csv.DictWriter(out,fieldnames=list(switches[0]))
            writer.writeheader()
            writer.writerows(switches)
    print(title,doc['size'],'engine menu / boot worst / audio onset / first E / median / slowest [ms]',
          desc['menu_ms'],desc['freeze_ms'],desc['onset_ms'],switches[0]['first_ms'],
          desc['median_ms'],max(x['first_ms'] for x in switches),'quiet peak',desc['muted_peak'])
    return desc


def collect(before, after, desktop=None, target=None):
    runs = [inspect_run(before,'before','修复前',target),inspect_run(after,'after','新版',target)]
    assert runs[0]['size'] == runs[1]['size'] == '(1440, 810)'
    if desktop:
        runs.append(inspect_run(desktop,'desktop','新版大窗口',target))
    if target:
        out=target/'核验'/'启动与切换'/'summary.json'
        out.write_text(json.dumps(runs,ensure_ascii=False,indent=1)+'\n')


if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('before',type=Path)
    parser.add_argument('after',type=Path)
    parser.add_argument('--desktop',type=Path)
    parser.add_argument('--target',type=Path)
    collect(**vars(parser.parse_args()))
