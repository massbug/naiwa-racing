"""Cut the two live laps, camera samples and in-game demo into a 42 s preview.

Usage: python3 production/cinema/ridge.py DIRECTORY OUTPUT.mp4
The six original Godot movies must be 60 Hz, with their own 48 kHz stereo mix.
Frame numbers are zero-based with exclusive out points. No retiming.
"""
import json
import subprocess as sp
import sys
from pathlib import Path

SHOTS = [
    ("pass", 10, 118),       # Garage
    ("reel", 25, 155),       # Grid
    ("low", 279, 562),       # Launch
    ("pass", 562, 788),      # First jump
    ("sunset", 788, 972),    # Warm light through the same bend
    ("reel", 631, 776),      # Driver
    ("cockpit", 447, 838),   # Cannons and bridge
    ("trail", 2121, 2452),   # Overtake, double jump
    ("sunset", 1928, 2176),  # Upper cable station
    ("pass", 2097, 2374),    # Tunnel
    ("pass", 2800, 2997),    # Finish
]
HZ, SAMPLES, HANDLE = 60, 800, 2


def probe(file):
    streams = json.loads(sp.check_output(["ffprobe", "-v", "error", "-of", "json",
                                         "-show_streams", file]))["streams"]
    video = next(s for s in streams if s["codec_type"] == "video")
    audio = next(s for s in streams if s["codec_type"] == "audio")
    if (video["width"], video["height"], video["r_frame_rate"],
            audio["channels"], audio["sample_rate"]) != (1920, 1080, "60/1", 2, "48000"):
        raise ValueError(f"Unexpected movie format in {file}")
    return int(video["nb_frames"]), int(audio["nb_frames"])


def cut(directory, output):
    if output.exists():
        raise FileExistsError(output)
    sources = {key: directory / (key + ".avi") for key, _, _ in SHOTS}
    lengths = {key: probe(movie) for key, movie in sources.items()}
    args = ["ffmpeg", "-v", "error", "-xerror", "-nostdin", "-n"]
    filters = []
    mix = "a0"
    frames = 0
    for i, (key, start, end) in enumerate(SHOTS):
        # The video cuts instantly. Leave overlapping sound on each side
        # for 1/15 s of crossfade, without shifting any in-game event.
        lead = HANDLE if i else 0
        tail = HANDLE if i + 1 < len(SHOTS) else 0
        count = end - start
        frames += count
        length, samples = lengths[key]
        if start < lead or end + tail > length or samples != length * SAMPLES:
            raise ValueError(f"Short or unsynchronised take: {key}")
        args += ["-ss", f"{(start-lead)/HZ:.8f}", "-t", f"{(count+lead+tail+2)/HZ:.8f}",
                 "-threads", "1", "-i", sources[key]]
        filters += [
            f"[{i}:v]trim=start_frame={lead}:end_frame={lead+count},setpts=PTS-STARTPTS,"
            f"setsar=1,scale=in_range=full:in_color_matrix=bt601:out_color_matrix=bt709:"
            f"out_range=tv,format=yuv420p[v{i}]",
            f"[{i}:a]atrim=end_sample={(count+lead+tail)*SAMPLES},asetpts=PTS-STARTPTS[a{i}]",
        ]
        if i:
            filters.append(f"[{mix}][a{i}]acrossfade=ns={2*HANDLE*SAMPLES}[m{i}]")
            mix = f"m{i}"
    labels = "".join(f"[v{i}]" for i in range(len(SHOTS)))
    filters += [
        f"{labels}concat=n={len(SHOTS)}:v=1:a=0,setpts=N/({HZ}*TB)[v]",
        f"[{mix}]afade=t=in:d=0.06,afade=t=out:st={frames/HZ-.28}:d=0.28[a]",
    ]
    args += ["-filter_complex_threads", "2", "-filter_complex", ";".join(filters),
             "-map", "[v]", "-map", "[a]", "-map_metadata", "-1",
             "-metadata", "title=奶蛙飞车 · 雪岭公路与雾林速降",
             "-metadata", "comment=Godot 4.7.2 · 实机演示与测试驾驶 · 原速剪辑",
             "-c:v", "libx264", "-preset", "veryfast", "-threads", "3", "-crf", "17.8",
             "-g", "120", "-pix_fmt", "yuv420p", "-r", "60", "-color_primaries", "bt709",
             "-color_trc", "bt709", "-colorspace", "bt709", "-c:a", "aac", "-b:a", "224k",
             "-ar", "48000", "-movflags", "+faststart", output]
    sp.run(args, check=True)
    if probe(output)[0] != frames:
        raise ValueError("Unexpected output frame count")
    print(f"{output}: {frames} frames, {frames/HZ:.3f} s")


if __name__ == "__main__":
    cut(Path(sys.argv[1]), Path(sys.argv[2]))
