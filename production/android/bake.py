"""Prepare the pinned Godot 4.7.2 Forward Mobile SPIR-V library for an unsigned APK.

The cold path is offline too. Only a maintainer refreshing the library needs
to run a renderer. Godot selects compatible records by its own group and
source hashes. Device-specific files/vulkan/pipelines.* never enter the APK.
"""
import argparse
import hashlib
import io
import json
import lzma
import os
from pathlib import Path
import struct
import sys
import tempfile
import time
import zipfile

import apk

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / "tools"))
from metal_catalog import at, ensure, pad, variants

PROFILE = HERE / "godot-4.7.2-mobile.zip.xz"
PROFILE_HASH = "9e9ef160a4f489163453b4f7a2070b11ed792d7cf31119a38c33a0209cc10b31"
PREPARED_HASH = "aacf173f533f298dc0dabc68e483b074137abb27bd88d7c9868b58fe231b2801"
ENGINE_HASH = "6b1cbfa830c7f6addec89bb5a4a444be53b3527472668fede03ca8637e040198"
SCENE = "SceneForwardMobileShaderRD"
# Older captures stopped before Stage.prime reached the finish banner.
# Keep landscape/timing.gdshader in both groups even if other shaders change.
FINISH = "61970b5855ca070ada60ef91ac1a944012974954.vulkan.cache"
GROUPS = {
    "fp16": "d62fbfd5b17269ffddb9a426006ac3f57e497a0754625bd6193e29bf42f3f7a4",
    "fp32": "0b29cc6ea6cfaa58f144aec3d20d7c3fa5b696129d5226c504f79c81095f6462",
}
DEFAULT_CACHE = HERE.parents[1] / ".godot/naiwa-shaders"


def digest(data):
    return hashlib.sha256(data).hexdigest()


def check_shader(data):
    # RenderingShaderContainer v2 + RenderingShaderContainerVulkan v1.
    ensure(len(data) >= 84 and data[:16] == struct.pack("<4sI4sI", b"GRSC", 2, b"SPVC", 1),
           "Expected Godot Vulkan reflection")
    stages = at(data, 16)
    ensure(0 < stages <= 5 and stages == at(data, 72), "Invalid shader stage count")
    offset = 84 + pad(at(data, 76))
    for _ in range(at(data, 60)):
        offset += 4 + 20 * at(data, offset)
    offset += 16 * at(data, 32) + 4 * stages
    for _ in range(stages):
        stage, size, flags, raw = struct.unpack_from("<4I", data, offset)
        offset += 16
        ensure(stage <= 4 and 0 < size <= raw and flags in (0x10000, 0x10001),
               "Invalid SMOL-V stage")
        magic = b"\x28\xb5\x2f\xfd" if flags & 1 else b"LOMS"
        ensure(data[offset:offset + 4] == magic, "Invalid Vulkan code payload")
        offset += pad(size)
    ensure(offset == len(data), "Invalid Vulkan container length")


def inspect(records):
    scenes = {name: set() for name in GROUPS}
    total = 0
    for key, data in records.items():
        ensure(apk.NAME.fullmatch(key), "Only Vulkan shader records are allowed")
        kind, group, version = key.split("/")
        if kind == SCENE:
            ensure(group in GROUPS.values(), "Unexpected mobile shader group")
            for name, expected in GROUPS.items():
                if group == expected:
                    scenes[name].add(version)
        active = 0
        for shader in variants(data):
            if shader:  # Zero-length slots are disabled variants.
                check_shader(shader)
                active += 1
        ensure(active, f"Empty shader group: {key}")
        total += active
    ensure(len(scenes["fp16"]) >= 49 and scenes["fp16"] == scenes["fp32"],
           "Expected matching FP16 and FP32 mobile scene coverage")
    ensure(FINISH in scenes["fp16"], "Missing finish banner shader from the Android profile")
    return {"records": len(records), "variants": total,
            "scenes": {name: len(keys) for name, keys in scenes.items()}}


def canonical(data):
    # The 64-bit ReflectionData ends with 4 bytes of C++ struct padding.
    # Godot serializes these uninitialized bytes. Scrub only that padding
    # before comparing captures. Keep all reflection fields and code intact.
    clean = bytearray(data)
    offset = 12
    for shader in variants(data):
        offset += 4
        if shader:
            check_shader(shader)
            clean[offset + 80:offset + 84] = bytes(4)
        offset += len(shader)
    return bytes(clean)


def freeze(directories, target):
    """Input roots are shader_cache directories from clean Android release runs."""
    records = {}
    for directory in directories:
        for file in sorted(directory.rglob("*.vulkan.cache")):
            key = file.relative_to(directory).as_posix()
            data = canonical(file.read_bytes())
            ensure(records.setdefault(key, data) == data, f"Conflicting records: {key}")
    print(inspect(records))
    buffer = io.BytesIO()
    with zipfile.ZipFile(buffer, "w") as archive:
        for key, data in sorted(records.items()):
            archive.writestr(zipfile.ZipInfo(key), data)
    ready = buffer.getvalue()
    compressed = lzma.compress(ready)
    target.write_bytes(compressed)
    print("PROFILE_HASH", digest(compressed))
    print("PREPARED_HASH", digest(ready))


def prepare(source, cache):
    # Both digests are pinned outside the CI cache. Never extract a restored
    # archive or trust a manifest from the archive itself.
    compressed = source.read_bytes()
    ensure(digest(compressed) == PROFILE_HASH, "Incorrect Android shader profile")
    ready = None
    try:
        if cache.stat().st_size <= 32 * 1024 * 1024:
            blob = cache.read_bytes()
            if digest(blob) == PREPARED_HASH:
                ready = blob
    except OSError:
        pass
    hit = ready is not None
    if not hit:
        ready = lzma.decompress(compressed)
        ensure(digest(ready) == PREPARED_HASH, "Incorrect decoded profile")
    with zipfile.ZipFile(io.BytesIO(ready)) as archive:
        records = {key: archive.read(key) for key in archive.namelist()}
        ensure(len(records) == len(archive.infolist()), "Duplicate shader record")
    report = inspect(records)
    if not hit:
        try:
            cache.parent.mkdir(parents=True, exist_ok=True)
            with tempfile.TemporaryDirectory(dir=cache.parent) as work:
                temp = Path(work) / "profile.zip"
                temp.write_bytes(ready)
                temp.replace(cache)
        except OSError as error:
            print(f"Could not persist Vulkan cache: {error}", file=sys.stderr)
    report.update(cache="hit" if hit else "miss", shader_sha256=PREPARED_HASH)
    return records, report


def bake(base, target, cache_root):
    start = time.monotonic()
    with zipfile.ZipFile(base) as archive:
        engine = archive.read("lib/arm64-v8a/libgodot_android.so")
        ensure(digest(engine) == ENGINE_HASH, "Expected the Godot 4.7.2 arm64 release template")
    records, report = prepare(PROFILE, cache_root / "vulkan" / (PREPARED_HASH + ".zip"))
    report["prepare_ms"] = round((time.monotonic() - start) * 1000)
    apk.inject(base, target, records)
    report.update(launches=0, added_bytes=target.stat().st_size - base.stat().st_size,
                  total_ms=round((time.monotonic() - start) * 1000))
    return report


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("target", type=Path)
    mode = parser.add_mutually_exclusive_group(required=True)
    mode.add_argument("--base", type=Path)
    mode.add_argument("--freeze", nargs="+", type=Path)
    parser.add_argument("--report", type=Path)
    args = parser.parse_args()
    if args.freeze:
        freeze(args.freeze, args.target)
    else:
        result = bake(args.base, args.target, Path(os.environ.get("NAIWA_SHADER_CACHE", DEFAULT_CACHE)))
        print(json.dumps(result))
        if args.report:
            args.report.write_text(json.dumps(result, indent=2) + "\n")
