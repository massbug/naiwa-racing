"""Offline chapter navigation and frame-linked driving information.

Take the real-time sample times from the game's capture clock. Encode verified
each against its presentation timestamp. Fixed captures use their author's
60 Hz timebase. Information stays outside the video image.
"""
import csv
import json
from itertools import groupby


def rows(folder, name):
    with (folder / name).open(encoding="utf8") as f:
        return list(csv.DictReader(f))


def shown_view(f, index):
    """Match chase.gd's grid and finish overrides, leaving the CSV unchanged."""
    if f["state"] in ("finish", "results"):
        return 5
    if float(f["count"]) > 0:
        return 4 if index in (1, 3, 5, 7) and float(f["count"]) > 1.58 else 0
    return int(f["camera_or_clip"])


def guide(root, tag, index, frame_count):
    folder = root / tag
    if index == 0:
        edit = json.loads((folder / "edit.json").read_text())
        labels = {
            "peaks": "雪岭", "soy": "五位车手", "marshal": "发车",
            "spring": "雾林", "reel": "交锋", "switchback": "隧道", "banner": "冲线",
        }
        cues = []
        for cut in edit:
            key, start = cut["key"], cut["begin"]
            if key == "switchback" and "reel" in labels:
                continue
            if key in labels:
                cues.append([start, labels.pop(key)])
        assert not labels and edit[-1]["end"] == frame_count
        return dict(chapters=cues, count=frame_count)
    samples = rows(folder, "frame.csv")
    assert len(samples) == frame_count
    if index in (4, 8):
        key = "driver" if index == 8 else "camera_or_clip"
        names = (["奶鼠", "奶粉", "奶蛙", "豆奶", "奶蛋"] if index == 8 else
                 ["五车", "追击", "木船", "购物车", "水球", "烟幕", "铁罐", "近道", "冲线"])
        clips = [[int(next(g)["step"]), names[int(i)]] for i, g in groupby(samples, lambda f: f[key])]
        assert len(clips) == (5 if index == 8 else 9)
        return dict(chapters=clips, count=frame_count)
    live = index <= 3
    if live:
        stamps = [int(v["wall_us"]) for v in rows(folder, "clock.csv")]
        assert len(stamps) == frame_count and all(a < b for a, b in zip(stamps, stamps[1:]))
    else:
        stamps = [round(i*1e6/60) for i in range(frame_count)]
    values = []
    for i, f in enumerate(samples):
        assert int(f["step"]) == i
        # State code, air, tunnel and the internal viewport scale come from
        # the corresponding draw. Never derive a speed from movie timestamps.
        state = (4 if f["state"] == "results" else 3 if f["state"] == "finish" else
                 2 if f["air"] == "1" else 1 if float(f["count"]) > 0. else 0)
        values.append([stamps[i], round(float(f["s"])*100), round(float(f["v"])*36),
                       shown_view(f, index), round(float(f["scale"])*1000),
                       state, int(f["tunnel"]), round(float(f["fov"])*10)])
    marks = {
        1: [(0, "发车"), (174, "跳台"), (312, "瀑布弯"), (659, "林间加速"),
            (1360, "跃出山谷"), (2210, "末段腾空"), (2390, "冲线")],
        2: [(0, "发车"), (165, "林道起跳"), (297, "木桥"), (605, "树荫"),
            (1016, "溪谷"), (1173, "飞跃"), (2230, "下坡")],
        3: [(0, "发车"), (101, "侧前方"), (252, "贴地"), (503, "驾驶舱"),
            (1160, "追车"), (1615, "分岔"), (1751, "隧道"), (2187, "出洞")],
    }[index if live else index - 4]
    chapters = []
    for m, text in marks:
        start = next(i for i, v in enumerate(values) if v[1] >= 100*m)
        chapters.append([start, text])
    assert chapters[0][0] == 0 and all(a[0] < b[0] for a, b in zip(chapters, chapters[1:]))
    return dict(chapters=chapters, count=frame_count, samples=values, live=live,
                trace="核验/录制/" + tag + "/frame.csv")
