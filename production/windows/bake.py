"""Bake the startup shaders of an exported Godot 4.7.2 game on Windows.

Only DXIL shader containers go in the PCK. D3D12 driver pipeline caches
are specific to the runner's GPU and must never be distributed.
"""
import argparse
import json
import os
from pathlib import Path
import re
import shutil
import struct
import sys
import tempfile
import zlib

import offscreen

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools"))
from metal_catalog import DIRECTORY, assemble, at, catalog, ensure, load, pad, variants

NAME = re.compile(r"[a-zA-Z0-9_]+/[0-9a-f]{64}/[0-9a-f]{40}\.d3d12\.cache")
SCENE = "SceneForwardClusteredShaderRD"
CACHE = Path("Godot/app_userdata/奶蛙飞车/shader_cache")


def check_container(blob, required):
    # DXBC contains a header and a table of offsets to tagged chunks.
    ensure(len(blob) >= 32 and blob[:4] == b"DXBC" and at(blob, 24) == len(blob),
           "Invalid DirectX container")
    count = at(blob, 28)
    end = 32 + count * 4
    ensure(end <= len(blob), "Invalid DirectX chunk table")
    tags = set()
    for i in range(count):
        pos = at(blob, 32 + i * 4)
        ensure(end <= pos <= len(blob) - 8 and 0 < at(blob, pos + 4) <= len(blob) - pos - 8,
               "Invalid DirectX chunk")
        tags.add(bytes(blob[pos:pos + 4]))
    ensure(required in tags, f"Missing {required!r} chunk")


def valid(shader):
    # Match RenderingShaderContainer::from_bytes and the D3D12-specific
    # reflection extensions in drivers/d3d12/rendering_shader_container_d3d12.h.
    if not shader:
        return True  # A disabled variant slot. Godot recompiles on demand.
    ensure(len(shader) >= 96 and shader[:16] == struct.pack(
        "<4sIII", b"GRSC", 2, 0x43443344, 1), "Expected Godot D3D12 reflection")
    stages = at(shader, 16)
    ensure(0 < stages == at(shader, 72), "Invalid shader stage count")
    sets = at(shader, 60)
    offset = 96 + 16 * sets + pad(at(shader, 76))
    for _ in range(sets):
        offset += 4 + 44 * at(shader, offset)
    offset += 40 * at(shader, 32) + 4 * stages
    for _ in range(stages):
        stage, size, flags, raw_size = struct.unpack_from("<4I", shader, offset)
        ensure(stage <= 4 and flags in (0, 1) and 0 < size <= raw_size)
        data = shader[offset + 16:offset + 16 + size]
        if flags:
            from compression import zstd  # Windows runner uses Python 3.14.
            data = zstd.decompress(data)
        ensure(len(data) == raw_size, "Invalid DirectX shader length")
        check_container(data, b"DXIL")
        offset += 16 + pad(size)
    length = at(shader, offset)
    signature = shader[offset + 8:]
    ensure(len(signature) == length and zlib.crc32(signature) == at(shader, offset + 4),
           "Invalid D3D12 root signature")
    check_container(signature, b"RTS0")
    return True


def inspect(groups):
    count = 0
    for key, group in groups.items():
        ensure(key.startswith(DIRECTORY) and NAME.fullmatch(key[len(DIRECTORY):]), key)
        active = sum(1 for data in variants(group) if data and valid(data))
        ensure(active, f"No DXIL variants in {key}")
        count += active
    ensure(any(k.startswith(DIRECTORY + SCENE + "/") for k in groups),
           "Missing Forward+ scene shaders")
    return count


def probe(exe, profile):
    profile.mkdir()
    result = profile / "startup.json"
    log = profile / "startup.log"
    env = dict(os.environ, APPDATA=str(profile), LOCALAPPDATA=str(profile),
               NAIWA_STARTUP=result.as_posix(), NAIWA_TOUCH="0", NAIWA_TEST_HOME=profile.as_posix())
    args = [exe, "--rendering-driver", "d3d12", "--rendering-method",
            "forward_plus", "--audio-driver", "Dummy", "--resolution", "1440x810",
            "--disable-vsync", "--max-fps", "60", "--verbose",
            "--log-file", log, "--", "--startup-check"]
    try:
        print(f"Starting {profile.name} with an empty profile", flush=True)
        started_ns = offscreen.run(args, env, timeout=1200)
        data = json.loads(result.read_text(encoding="utf-8"))
        # The game closes this file at the first fully revealed frame, before
        # its post-measurement drain. Use the NTFS timestamp, not process exit.
        data["launch_to_visible_ms"] = round((result.stat().st_mtime_ns - started_ns) / 1_000_000)
        output = log.read_text(encoding="utf-8", errors="replace")
        ensure(data["driver"].lower() == "d3d12" and data["renderer"] == "forward_plus"
               and data["display"].lower() == "windows" and data["gpu"] and data["draws"] > 0
               and data["tutorial"] and data["quality"] == 1
               and 0 <= data["first_3d_ms"] <= data["total_ms"] <= data["visible_ms"]
               and "ERROR:" not in output, f"D3D12 startup failed: {data}")
        data["scene_cache_reads"] = output.count(f"Loading cache for shader {SCENE},")
        data["scene_cache_misses"] = output.count(f"Shader cache miss for {SCENE}/")
        written = list((profile / CACHE).glob("*/*/*.d3d12.cache"))
        data["cache_writes"] = len(written)
        data["scene_cache_writes"] = sum(p.parent.parent.name == SCENE for p in written)
        return data
    except Exception:
        if log.is_file():
            text = log.read_text(encoding="utf-8", errors="replace")
            errors = [line for line in text.splitlines() if "ERROR:" in line]
            print(text[:1000], *errors[:15], text[-3000:], sep="\n", file=sys.stderr)
        raise


def verify_hits(before, after):
    ensure(all(before[field] == after[field] for field in ("gpu", "resolution", "taa", "scale")),
           "Adapter or rendering settings changed between startup runs")
    # A shader compiled earlier in this very process can also log a cache
    # hit. Check the number of regenerated scene files in each fresh profile.
    ensure(after["scene_cache_reads"] > 0 and
           after["scene_cache_writes"] < before["scene_cache_writes"],
           f"Fresh profile did not load baked Forward+ shaders: {after}")


def bake(exe):
    pack = exe.with_suffix(".pck")
    files, _, _ = catalog(pack)
    ensure(not any(n.startswith(DIRECTORY) for n in files), "Expected a fresh, unbaked export")
    with tempfile.TemporaryDirectory(dir=exe.parent, prefix="dxil-") as tmp:
        work = Path(tmp)
        before = probe(exe, work / "base")
        print(json.dumps(before), flush=True)
        root = work / "base" / CACHE
        groups = {DIRECTORY + path.relative_to(root).as_posix(): path.read_bytes()
                  for path in root.glob("*/*/*.d3d12.cache")}
        count = inspect(groups)
        candidate = work / pack.name
        shutil.copyfile(pack, candidate)
        assemble(candidate, groups, False, validate_variant=valid)
        entries, _, _ = catalog(candidate)
        with candidate.open("rb") as f:
            ensure(all(load(f, entries[k]) == value for k, value in groups.items()),
                   "Packed shader data differs from the measured profile")
        # Official release templates reject --main-pack. Put the exact same
        # executable and optional runtime DLLs next to the candidate instead.
        shutil.copyfile(exe, work / exe.name)
        for dll in exe.parent.glob("*.dll"):
            shutil.copyfile(dll, work / dll.name)
        if (exe.parent / "x86_64").is_dir():
            shutil.copytree(exe.parent / "x86_64", work / "x86_64")
        after = probe(work / exe.name, work / "baked")
        verify_hits(before, after)
        report = dict(base=before, baked=after, groups=len(groups), variants=count,
                      extra_bytes=candidate.stat().st_size - pack.stat().st_size)
        os.replace(candidate, pack)
        return report


def measure(exe, kind, reference):
    """Launch one downloaded artifact once, on a new runner, without repacking."""
    baseline = json.loads(reference.read_text(encoding="utf-8"))["base"]
    with tempfile.TemporaryDirectory(prefix="cold-") as tmp:
        data = probe(exe, Path(tmp) / kind)
    if kind == "baked":
        verify_hits(baseline, data)
    else:
        ensure(data["scene_cache_writes"] > 0, "Expected an unbaked baseline")
    return data


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("exe", type=Path)
    parser.add_argument("--report", type=Path)
    parser.add_argument("--measure", choices=("base", "baked"), help="Measure only, without modifying the PCK")
    parser.add_argument("--reference", type=Path, help="Bake report for the same build")
    args = parser.parse_args()
    if bool(args.measure) != bool(args.reference):
        parser.error("--measure and --reference must be used together")
    exe = args.exe.resolve(strict=True)
    report = measure(exe, args.measure, args.reference) if args.measure else bake(exe)
    result = json.dumps(report, indent=2)
    if args.report:
        args.report.write_text(result + "\n", encoding="utf-8")
    print(result)
