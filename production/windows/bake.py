"""Bake the startup shaders of an exported Godot 4.7.2 game on Windows.

Only DXIL shader containers go in the PCK. D3D12 driver pipeline caches
are specific to the runner's GPU and must never be distributed.
"""
import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import struct
import sys
import tempfile
import time
import zipfile
import zlib

import offscreen

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools"))
from metal_catalog import DIRECTORY, assemble, at, catalog, ensure, load, pad, variants

NAME = re.compile(r"[a-zA-Z0-9_]+/[0-9a-f]{64}/[0-9a-f]{40}\.d3d12\.cache")
SCENE = "SceneForwardClusteredShaderRD"
CACHE = Path("Godot/app_userdata/奶蛙飞车/shader_cache")
PROJECT = Path(__file__).resolve().parents[2]
DEFAULT_CACHE = PROJECT / ".godot/naiwa-shaders"
EXPORTED_SCENE = re.compile(r"\.godot/exported/\d+/export-([0-9a-f]{32})-(launch|rally)\.scn")
NON_RENDERING = {"runtime/records.gdc", "race/handling.gdc", "ui/dashboard.gdc",
                 "ui/paddock.gdc", "ui/pit_stop.gdc", "ui/sound_bank.gdc"}


def digest(path):
    result = hashlib.sha256()
    with path.open("rb") as stream:
        for chunk in iter(lambda: stream.read(1024 * 1024), b""):
            result.update(chunk)
    return result.hexdigest()


def template_digest(exe):
    # Godot rewrites the PE resource section, checksum and file offsets to
    # stamp the icon and version. Hash the actual engine sections instead.
    try:
        with exe.open("rb") as stream:
            header = stream.read(64)
            ensure(header[:2] == b"MZ")
            stream.seek(at(header, 60))
            coff = stream.read(24)
            ensure(coff[:6] == b"PE\0\0\x64\x86")  # AMD64
            count, optional = struct.unpack_from("<H12xH", coff, 6)
            ensure(1 <= count <= 96)
            stream.seek(optional, 1)
            table = stream.read(40 * count)
            result = hashlib.sha256(coff[:6])
            has_code = False
            for offset in range(0, 40 * count, 40):
                name, virtual_size, size, pos = struct.unpack_from("<8sI4xII", table, offset)
                if name.rstrip(b"\0") == b".rsrc":
                    continue
                ensure(size <= 256 * 1024 * 1024)
                stream.seek(pos)
                content = stream.read(size)
                ensure(len(content) == size)
                has_code |= name.rstrip(b"\0") == b".text" and size > 0
                result.update(struct.pack("<8s2I", name, virtual_size, size))
                result.update(content)
            ensure(has_code)
            return result.digest()
    except (ValueError, struct.error):
        return bytes.fromhex(digest(exe))


def stable_scene(blob):
    # Godot 4.7.2 assigns fresh local resource and node IDs when packing
    # our text scenes. Ignore only those two fields for hashing. Leave the
    # actual export untouched and fall back to raw bytes on unknown layouts.
    ids = struct.pack("<II", 5, 9) + b"node_ids\0" + struct.pack("<I", 32)
    connections = struct.pack("<II", 5, 11) + b"conn_count\0"
    resource = re.search(rb"local://PackedScene_([a-z0-9]{5})\0", blob)
    if not (blob.startswith(b"RSRC") and resource and blob.count(ids) == 1):
        return blob
    pos = blob.index(ids) + len(ids)
    if pos + 4 > len(blob):
        return blob
    end = pos + 4 + 4 * at(blob, pos)
    if not blob.startswith(connections, end) or resource.end() > pos:
        return blob
    return (blob[:resource.start(1)] + bytes(5) + blob[resource.end(1):pos + 4]
            + bytes(end - pos - 4) + blob[end:])


def game_entries(pack):
    files, _, _ = catalog(pack)
    with pack.open("rb") as stream:
        for name, entry in sorted(files.items()):
            ensure(not name.startswith(DIRECTORY), "Expected a fresh, unbaked export")
            _, length, checksum = entry
            if EXPORTED_SCENE.fullmatch(name):
                checksum = hashlib.md5(stable_scene(load(stream, entry))).digest()
            yield name, name.encode() + b"\0" + struct.pack("<Q", length) + checksum


def cache_key(exe, game_hash=None):
    # The exported PCK already contains the configured project, all imported
    # materials, includes, scene data and compiled scripts. Never key only on
    # *.gdshader: this game also creates shaders and materials from GDScript.
    key = hashlib.sha256(b"naiwa-dxil-v1/forward_plus/x86_64")
    key.update(template_digest(exe))
    runtime = [*exe.parent.glob("*.dll"), *(exe.parent / "x86_64").glob("*.dll")]
    for path in sorted(runtime):
        key.update(path.relative_to(exe.parent).as_posix().encode() + b"\0")
        key.update(bytes.fromhex(digest(path)))
    for code in (Path(__file__), Path(offscreen.__file__), Path(sys.modules["metal_catalog"].__file__)):
        key.update(bytes.fromhex(digest(code)))
    for name, entry in game_entries(exe.with_suffix(".pck")):
        if game_hash is not None:
            game_hash.update(entry)
        if name.endswith((".oggvorbisstr", ".sample", ".wav.import", ".ogg.import")):
            continue
        if name in NON_RENDERING:
            # Reclassify these pure gameplay/layout scripts if they start
            # controlling materials. Missing source is a conservative miss.
            source = PROJECT / name[:-1]
            if source.is_file() and not re.search(
                    r"shader|material|rendering|viewport|compositor|mesh|particles|\.t?res\b|\.t?scn\b",
                    source.read_text(encoding="utf-8"), re.I):
                continue
        key.update(entry)
    return key.hexdigest()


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
            try:
                data = zstd.decompress(data)
            except zstd.ZstdError as error:
                raise ValueError("Invalid compressed DXIL") from error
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
    ensure(after["scene_cache_reads"] > 0 and before["scene_cache_writes"] > 0 and
           after["scene_cache_writes"] == after["scene_cache_misses"] == 0,
           f"Fresh profile did not load baked Forward+ shaders: {after}")


def restore(path, key):
    # Only accept a complete capture that passed a real second-profile probe.
    # No executable, PCK, driver pipeline data or user profile is restored.
    if not path.is_file():
        return None
    try:
        with zipfile.ZipFile(path) as archive:
            items = archive.infolist()
            ensure(1 < len(items) <= 4096 and len({i.filename for i in items}) == len(items))
            ensure(all(i.compress_type == zipfile.ZIP_STORED for i in items)
                   and sum(i.file_size for i in items) < 512 * 1024 * 1024)
            ensure(archive.getinfo("capture.json").file_size <= 65536)
            capture = json.loads(archive.read("capture.json"))
            ensure(capture["key"] == key)
            groups = {}
            for item in items:
                if item.filename == "capture.json":
                    continue
                ensure(NAME.fullmatch(item.filename) and 0 < item.file_size <= 128 * 1024 * 1024)
                groups[DIRECTORY + item.filename] = archive.read(item)
            ensure(capture["shader_sha256"] == shader_digest(groups))
            ensure(capture["groups"] == len(groups) and capture["variants"] == inspect(groups))
            verify_hits(capture["base"], capture["baked"])
            return groups, capture
    except (OSError, ValueError, TypeError, KeyError, IndexError, struct.error,
            zipfile.BadZipFile, RuntimeError, EOFError) as error:
        print(f"Rejected DXIL cache, collecting again: {error}", file=sys.stderr)
        return None


def shader_digest(groups):
    h = hashlib.sha256()
    for name, blob in sorted(groups.items()):
        h.update(name.encode() + b"\0" + hashlib.sha256(blob).digest())
    return h.hexdigest()


def store_capture(path, groups, report):
    path.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=path.parent) as tmp:
        target = Path(tmp) / "capture.zip"
        with zipfile.ZipFile(target, "w") as archive:
            archive.writestr("capture.json", json.dumps(report))
            for name, blob in sorted(groups.items()):
                archive.writestr(name[len(DIRECTORY):], blob)
        os.replace(target, path)


def bake(exe, cache_dir=None):
    start = time.monotonic()
    pack = exe.with_suffix(".pck")
    game_hash = hashlib.sha256()
    key = cache_key(exe, game_hash)
    path = cache_dir / key / "capture.zip" if cache_dir else None
    cached = restore(path, key) if path else None
    print(f"DXIL cache {'HIT' if cached else 'MISS'} {key}", flush=True)
    with tempfile.TemporaryDirectory(dir=exe.parent, prefix="dxil-") as tmp:
        work = Path(tmp)
        if cached:
            groups, capture = cached
            count = capture["variants"]
        else:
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
        report = dict(key=key, groups=len(groups), variants=count, shader_sha256=shader_digest(groups),
                      game_catalog_sha256=game_hash.hexdigest(),
                      extra_bytes=candidate.stat().st_size - pack.stat().st_size)
        if cached:
            # Never label the previous capture's timings as a new measurement.
            report.update(cache="hit", launches=0, prior_base=capture["base"])
        else:
            # The release template rejects --main-pack. Run an identical EXE
            # next to the candidate with all its optional D3D12 runtime DLLs.
            shutil.copyfile(exe, work / exe.name)
            for dll in exe.parent.glob("*.dll"):
                shutil.copyfile(dll, work / dll.name)
            if (exe.parent / "x86_64").is_dir():
                shutil.copytree(exe.parent / "x86_64", work / "x86_64")
            after = probe(work / exe.name, work / "baked")
            verify_hits(before, after)
            report.update(cache="miss", launches=2, base=before, baked=after)
            if path:
                try:
                    store_capture(path, groups, report)
                except OSError as error:
                    print(f"Could not persist DXIL cache: {error}", file=sys.stderr)
        os.replace(candidate, pack)
        report.update(pack_sha256=digest(pack), elapsed_s=round(time.monotonic() - start, 3))
        return report


def measure(exe, kind, reference):
    """Launch one downloaded artifact once, on a new runner, without repacking."""
    reference = json.loads(reference.read_text(encoding="utf-8"))
    baseline = reference.get("base") or reference["prior_base"]
    if kind == "baked":
        ensure(digest(exe.with_suffix(".pck")) == reference["pack_sha256"], "Wrong test PCK")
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
    parser.add_argument("--cache-key", action="store_true", help="Print the exact shader input key and exit")
    parser.add_argument("--cache-dir", type=Path,
                        default=Path(os.environ.get("NAIWA_SHADER_CACHE", DEFAULT_CACHE)) / "dxil")
    parser.add_argument("--measure", choices=("base", "baked"), help="Measure only, without modifying the PCK")
    parser.add_argument("--reference", type=Path, help="Bake report for the same build")
    args = parser.parse_args()
    if bool(args.measure) != bool(args.reference):
        parser.error("--measure and --reference must be used together")
    exe = args.exe.resolve(strict=True)
    if args.cache_key:
        print(cache_key(exe))
        sys.exit(0)
    report = measure(exe, args.measure, args.reference) if args.measure else bake(exe, args.cache_dir)
    result = json.dumps(report, indent=2)
    if args.report:
        args.report.write_text(result + "\n", encoding="utf-8")
    print(result)
