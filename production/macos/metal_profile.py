"""Freeze or apply the M3 shader profile. No scene, script or executable is imported from it."""
import argparse
import hashlib
import io
import os
from pathlib import Path
import plistlib
import re
import struct
import sys
import tarfile
import tempfile
import time
import zipfile

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / "tools"))
from metal_catalog import (DIRECTORY, Zstd, assemble, at, catalog, ensure, load,
                           pad, sha, stage_data, u, variants)

PROFILE = HERE / "godot-4.7.2-apple9.tar.xz"
NAME = re.compile(r"[a-zA-Z0-9_]+/[0-9a-f]{64}/[0-9a-f]{40}\.metal\.cache")
PROFILE_HASH = "269063db55ac08721026e7a3f4bb6e71ff639b6efe85a563bc7ba3aef2821d9d"
# Pin the actual bytes shipped in the universal PCK. Never trust a digest
# supplied alongside a restored cache. --freeze reports both pins.
PREPARED_HASH = "3d75e5e6f808e0d340b4d030ead63c93d034ff1dcace5dbd510cb6b6b0432699"
GROUPS = 168
COUNT = 1694
OPTIONAL = DIRECTORY + "apple9.zip"


def transcode(zstd, group, compress):
    # Store each Godot stage uncompressed inside one solid XZ archive. This
    # removes repeated MSL/LLVM blocks. Restore Godot's Zstd payloads on export.
    out = bytearray(group[:12])
    for variant in variants(group):
        result = bytearray()
        if variant:
            ensure(at(variant, 88) == 1009 and at(variant, 104) == 40000 and
                   at(variant, 108) == 260000, "Expected Apple9 / Metal 4 / macOS 26")
            for offset, blob, descriptor, fields in stage_data(variant):
                if not result:
                    result.extend(variant[:offset])
                code, flags, size, _, _, digest, src_len, lib_len = fields
                ensure(0 < src_len < size < 16 * 1024 * 1024 and lib_len > 4)
                data = zstd.expand(blob, size) if flags else blob
                ensure(len(data) == size and sha(data[:src_len]) == digest)
                ensure(data[src_len:src_len + 4] == b"MTLB", "Missing Metal library")
                ensure(b"/Users/" not in data and b"/private/var/" not in data)
                packed = zstd.pack(data) if compress else data
                result.extend(struct.pack("<4I", code, len(packed), int(compress), size))
                result.extend(packed + bytes(pad(len(packed)) - len(packed)) + descriptor)
        out.extend(u(len(result)) + result)
    return bytes(out)


def packed_profile(groups):
    payload = io.BytesIO()
    with zipfile.ZipFile(payload, "w") as archive:
        for key, data in sorted(groups.items()):
            archive.writestr(zipfile.ZipInfo(key), data)
    return payload.getvalue()


def freeze(pack, target):
    zstd = Zstd()
    files, _, _ = catalog(pack)
    groups = {}
    with pack.open("rb") as stream, tarfile.open(target, "x:xz", preset=6,
                                                 format=tarfile.USTAR_FORMAT) as archive:
        for key, entry in sorted(files.items()):
            if not key.startswith(DIRECTORY):
                continue
            name = key[len(DIRECTORY):]
            ensure(NAME.fullmatch(name))
            original = load(stream, entry)
            raw = transcode(zstd, original, False)
            ensure(transcode(zstd, raw, True) == original, "Profile did not round trip")
            groups[key] = original
            info = tarfile.TarInfo(name)
            info.size = len(raw)
            archive.addfile(info, io.BytesIO(raw))
    print(target.name, hashlib.sha256(target.read_bytes()).hexdigest())
    print("PREPARED_HASH", sha(packed_profile(groups)).hex())


def prepare(source):
    zstd = Zstd()
    extra = {}
    total = 0
    # Never extract files or accept links. Read only the expected Metal records.
    with tarfile.open(fileobj=io.BytesIO(source), mode="r:xz") as archive:
        for item in archive:
            key = DIRECTORY + item.name
            ensure(item.isfile() and NAME.fullmatch(item.name) and key not in extra)
            ensure(0 < item.size < 128 * 1024 * 1024 and len(extra) < GROUPS)
            data = archive.extractfile(item).read()
            total += sum(1 for _ in variants(data))
            extra[key] = transcode(zstd, data, True)
    ensure(len(extra) == GROUPS and total == COUNT, "Incomplete M3 profile")
    return packed_profile(extra)


def prepared_profile():
    started = time.perf_counter()
    source = PROFILE.read_bytes()
    ensure(sha(source).hex() == PROFILE_HASH, "Unexpected M3 profile digest")
    # Only the pinned profile is transcoded here. Game data is always read
    # from the new Godot export. No game packs or bundles are cached.
    root = Path(os.environ.get("NAIWA_SHADER_CACHE") or HERE.parents[1] / ".godot/naiwa-shaders")
    path = root / "metal" / (PROFILE_HASH + ".zip")
    try:
        if path.is_file() and not path.is_symlink() and path.stat().st_size < 256 * 1024 * 1024:
            payload = path.read_bytes()
            if sha(payload).hex() == PREPARED_HASH:
                report_cache("hit", started)
                return payload
            print("Invalid Metal cache, rebuilding from the pinned profile.", file=sys.stderr)
    except OSError as error:
        print(f"Cannot read Metal cache: {error}", file=sys.stderr)
    payload = prepare(source)
    # A different Zstd encoder may produce valid, non-identical bytes. Allow
    # the verified source conversion as before, but never reuse an unpinned ZIP.
    saved = False
    if sha(payload).hex() != PREPARED_HASH:
        print("Unrecognized compressed profile. Skipping Metal cache write.", file=sys.stderr)
    else:
        try:
            path.parent.mkdir(parents=True, exist_ok=True)
            with tempfile.TemporaryDirectory(dir=path.parent) as tmp:
                candidate = Path(tmp) / path.name
                candidate.write_bytes(payload)
                os.replace(candidate, path)
                saved = True
        except OSError as error:
            print(f"Cannot store Metal cache: {error}", file=sys.stderr)
    report_cache("miss", started, saved)
    return payload


def report_cache(status, started, saved=False):
    message = f"Metal cache {status} in {time.perf_counter()-started:.3f}s"
    print(message, flush=True)
    if __name__ == "__main__" and os.getenv("GITHUB_OUTPUT"):
        with open(os.environ["GITHUB_OUTPUT"], "a") as output:
            print(f"metal={message}", file=output)
            if saved:
                print("save_metal=yes", file=output)


def apply_profile(app, universal=None):
    payload = prepared_profile()
    if universal:
        # Godot opens files at .godot/shader_cache/* before any game script
        # runs. Keep the Apple9 cache invisible until the device check in
        # launch.gd, and mount it in memory without modifying user://.
        portable, = (universal / "Contents/Resources").glob("*.pck")
        assemble(portable, {OPTIONAL: payload}, False, archive=OPTIONAL)
        if app is None:
            return
    with zipfile.ZipFile(io.BytesIO(payload)) as archive:
        extra = {entry.filename: archive.read(entry) for entry in archive.infolist()}
    total = sum(1 for data in extra.values() for _ in variants(data))
    ensure(len(extra) == GROUPS and total == COUNT, "Incomplete M3 profile")
    pack, = (app / "Contents/Resources").glob("*.pck")
    assemble(pack, extra, False)
    path = app / "Contents/Info.plist"
    info = plistlib.loads(path.read_bytes())
    ensure(info["CFBundleIdentifier"] == "com.naiwa.racing")
    for arch in ("x86_64", "arm64"):
        info["LSMinimumSystemVersionByArchitecture"][arch] = "26.0"
    path.write_bytes(plistlib.dumps(info, sort_keys=False))
    print(f"Apple9 profile validated. {total} variants across {len(extra)} groups.")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("app", type=Path)
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--freeze", type=Path, help="Create an archive from a tested M3 export")
    mode.add_argument("--universal", type=Path, help="Also install a device-gated profile in this plain export")
    mode.add_argument("--portable-only", action="store_true", help="Install only the conditional profile")
    args = parser.parse_args()
    if args.freeze:
        freeze(next((args.app / "Contents/Resources").glob("*.pck")), args.freeze)
    elif args.portable_only:
        apply_profile(None, args.app)
    else:
        apply_profile(args.app, args.universal)
