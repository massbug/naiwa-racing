"""Summarize independent first launches downloaded from the same Actions run."""
import json
from pathlib import Path
from statistics import median
import sys


def summarize(directory):
    samples = {}
    for kind in ("base", "baked"):
        samples[kind] = [
            json.loads((directory / f"cold-{kind}-{i}" / "sample.json").read_text(encoding="utf-8"))
            for i in range(1, 4)
        ]
    first = samples["base"][0]
    settings = ("driver", "renderer", "gpu", "resolution", "quality", "scale", "taa")
    for rows in samples.values():
        for row in rows:
            if any(row[k] != first[k] for k in settings):
                raise ValueError("Different adapters or graphics settings, cannot compare samples")
            if row["launch_to_visible_ms"] < row["visible_ms"] - 20:
                raise ValueError("Process and engine clocks disagree")
    if max(row["scene_cache_writes"] for row in samples["baked"]) >= min(
            row["scene_cache_writes"] for row in samples["base"]):
        raise ValueError("Baked samples did not consistently reduce scene compilation")

    print("### Windows release · cold start")
    print(f"Three new hosts per package, one launch each. {first['gpu']}, "
          f"{first['driver']}, {first['renderer']}, {first['resolution']}, "
          f"quality {first['quality']}, scale {first['scale']}, TAA {first['taa']}.")
    print("Software adapters do not predict timing on player GPUs.\n")
    print("| Metric | Base samples | Baked samples | Base median | Baked median |")
    print("| --- | --- | --- | ---: | ---: |")
    for name, field in (
        ("Process to full tutorial (ms)", "launch_to_visible_ms"),
        ("Engine to first 3D frame (ms)", "total_ms"),
        ("First 3D frame only (ms)", "first_3d_ms"),
        ("Scene variants read", "scene_cache_reads"),
        ("Scene cache misses", "scene_cache_misses"),
        ("Scene cache files created", "scene_cache_writes"),
        ("All shader cache files created", "cache_writes"),
    ):
        base, baked = ([r[field] for r in rows] for rows in samples.values())
        print(f"| {name} | {', '.join(map(str, base))} | {', '.join(map(str, baked))} "
              f"| {median(base)} | {median(baked)} |")


if __name__ == "__main__":
    summarize(Path(sys.argv[1]))
