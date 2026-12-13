"""Freeze or apply the M3 shader profile. No scene, script or executable is imported from it."""
import argparse
import hashlib
import io
from pathlib import Path
import plistlib
import re
import struct
import sys
import tarfile

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / "tools"))
from metal_catalog import (DIRECTORY, Zstd, assemble, at, catalog, ensure, load,
                           pad, sha, stage_data, u, variants)

PROFILE = HERE / "godot-4.7.2-apple9.tar.xz"
NAME = re.compile(r"[a-zA-Z0-9_]+/[0-9a-f]{64}/[0-9a-f]{40}\.metal\.cache")
PROFILE_HASH = "be87fe376b60d04c08bf02d2179dd7b566824d8acd29a84d16352525a4bae2de"
GROUPS = 150
COUNT = 1429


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


def freeze(pack, target):
    zstd = Zstd()
    files, _, _ = catalog(pack)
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
            info = tarfile.TarInfo(name)
            info.size = len(raw)
            archive.addfile(info, io.BytesIO(raw))
    print(target.name, hashlib.sha256(target.read_bytes()).hexdigest())


def apply_profile(app):
    ensure(hashlib.sha256(PROFILE.read_bytes()).hexdigest() == PROFILE_HASH,
           "Unexpected M3 profile digest")
    zstd = Zstd()
    extra = {}
    total = 0
    # Never extract files or accept links. Read only the expected Metal records.
    with tarfile.open(PROFILE, "r:xz") as archive:
        for item in archive:
            key = DIRECTORY + item.name
            ensure(item.isfile() and NAME.fullmatch(item.name) and key not in extra)
            ensure(0 < item.size < 128 * 1024 * 1024 and len(extra) < GROUPS)
            data = archive.extractfile(item).read()
            total += sum(1 for _ in variants(data))
            extra[key] = transcode(zstd, data, True)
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
    parser.add_argument("--freeze", type=Path, help="Create an archive from a tested M3 export")
    args = parser.parse_args()
    if args.freeze:
        freeze(next((args.app / "Contents/Resources").glob("*.pck")), args.freeze)
    else:
        apply_profile(args.app)
