"""Add Vulkan assets to an unsigned Godot 4.7.2 Android export before zipalign."""
import copy
import hashlib
from pathlib import Path
import re
import struct
import tempfile
import zipfile


INDEX = "assets/assets.sparsepck"
CACHE = ".godot/shader_cache/"
PREFIX = "assets/" + CACHE
NAME = re.compile(r"[A-Za-z0-9_]+/[0-9a-f]{64}/[0-9a-f]{40}\.vulkan\.cache")
REQUIRED = {INDEX, "assets/project.binary", "AndroidManifest.xml", "classes.dex",
            "lib/arm64-v8a/libgodot_android.so"}
# PCK v4, Godot 4.7.2, PACK_REL_FILEBASE | PACK_SPARSE_BUNDLE, unencrypted.
HEADER = struct.pack("<4s5IQQ", b"GDPC", 4, 4, 7, 2, 6, 0, 104)
ENTRY = struct.Struct("<QQ16sI")


def _unsigned(archive):
    names = set(archive.namelist())
    if len(names) != len(archive.infolist()) or not REQUIRED <= names:
        raise ValueError("Expected a Godot arm64 APK without duplicate entries")
    # Android v2/v3 signatures end immediately before the ZIP central directory.
    archive.fp.seek(archive.start_dir - 16)
    if archive.fp.read(16) == b"APK Sig Block 42" or any(
            re.fullmatch(r"META-INF/[^/]+\.(SF|RSA|DSA|EC)", name, re.I) for name in names):
        raise ValueError("Expected an unsigned APK")
    return names


def _entries(data):
    if not data.startswith(HEADER) or len(data) < 108:
        raise ValueError("Expected an unencrypted Godot 4.7.2 Android sparse PCK")
    count, = struct.unpack_from("<I", data, 104)
    offset = 108
    entries = {}
    for _ in range(count):
        if offset + 4 > len(data):
            raise ValueError("Truncated sparse PCK")
        length, = struct.unpack_from("<I", data, offset)
        offset += 4
        if not length or length % 4 or offset + length + ENTRY.size > len(data):
            raise ValueError("Invalid sparse PCK entry")
        name = data[offset:offset + length].rstrip(b"\0").decode("utf-8")
        offset += length
        pos, size, digest, flags = ENTRY.unpack_from(data, offset)
        offset += ENTRY.size
        if pos or flags or not name or "\0" in name or name in entries:
            raise ValueError(f"Invalid sparse PCK path, flags or offset: {name}")
        entries[name] = (size, digest)
    if offset != len(data):
        raise ValueError("Trailing sparse PCK data")
    return entries


def _extend(archive, records):
    names = _unsigned(archive)
    data = bytearray(archive.read(INDEX))
    entries = _entries(data)
    if any(k.startswith(PREFIX) for k in names) or any(k.startswith(CACHE) for k in entries):
        raise ValueError("Expected a fresh APK without baked shaders")
    if not records:
        raise ValueError("No Vulkan shader cache files")
    # Godot opens the directory via DirAccessPack before reading any shader.
    # Loose ZIP assets alone would be invisible to this directory lookup.
    struct.pack_into("<I", data, 104, len(entries) + len(records))
    for key, blob in sorted(records.items()):
        if not NAME.fullmatch(key) or not blob:
            raise ValueError(f"Invalid Vulkan shader cache entry: {key}")
        path = (CACHE + key).encode("ascii")
        path += bytes(-len(path) % 4)
        data.extend(struct.pack("<I", len(path)) + path)
        data.extend(ENTRY.pack(0, len(blob), hashlib.md5(blob).digest(), 0))
    return data


def verify(source: Path, target: Path, records: dict[str, bytes]):
    """Check both the sparse directory and every asset, independent of ZIP offsets."""
    with zipfile.ZipFile(source) as base, zipfile.ZipFile(target) as baked:
        expected = _extend(base, records)
        names = _unsigned(baked)
        if names != set(base.namelist()) | {PREFIX + key for key in records}:
            raise ValueError("Unexpected changes to the APK file list")
        if baked.read(INDEX) != expected:
            raise ValueError("Incorrect sparse PCK metadata")
        indexed = _entries(expected)
        if any("assets/" + name not in names for name in indexed):
            raise ValueError("Missing indexed APK asset")
        for key, blob in records.items():
            if baked.read(PREFIX + key) != blob:
                raise ValueError(f"Wrong Vulkan shader bytes: {key}")
        for info in base.infolist():
            name = info.filename
            other = baked.getinfo(name)
            if info.compress_type != other.compress_type:
                raise ValueError(f"APK compression changed: {name}")
            if name == INDEX:
                continue
            if info.file_size != other.file_size:
                raise ValueError(f"APK file size changed: {name}")
            meta = indexed.get(name[7:]) if name.startswith("assets/") else None
            with base.open(info) as old, baked.open(other) as new:
                digest = hashlib.md5()
                for chunk in iter(lambda: old.read(1024 * 1024), b""):
                    if new.read(len(chunk)) != chunk:
                        raise ValueError(f"APK contents changed: {name}")
                    if meta:
                        digest.update(chunk)
                if meta and meta != (info.file_size, digest.digest()):
                    raise ValueError(f"Invalid original sparse PCK metadata: {name}")


def inject(source: Path, target: Path, records: dict[str, bytes]):
    """Publish only a verified candidate. Never change the source APK."""
    if source.resolve() == target.resolve():
        raise ValueError("Keep the unbaked APK separate")
    with tempfile.TemporaryDirectory(dir=target.parent) as folder:
        candidate = Path(folder) / "candidate.apk"
        with zipfile.ZipFile(source) as base, candidate.open("wb") as out:
            index = _extend(base, records)
            infos = sorted(base.infolist(), key=lambda item: item.header_offset)
            split = infos.index(base.getinfo(INDEX))
            # The exporter puts the sparse directory near the very end. Copy
            # everything before it verbatim, including native libraries and
            # their alignment. Rewrite only the index, small tail and ZIP TOC.
            remaining = infos[split].header_offset
            base.fp.seek(0)
            while remaining:
                chunk = base.fp.read(min(remaining, 1024 * 1024))
                if not chunk:
                    raise ValueError("Truncated APK")
                out.write(chunk)
                remaining -= len(chunk)
            with zipfile.ZipFile(out, "w", allowZip64=False) as baked:
                baked.filelist.extend(infos[:split])
                baked.NameToInfo.update((info.filename, info) for info in infos[:split])
                baked.comment = base.comment
                for info in infos[split:]:
                    baked.writestr(copy.copy(info), index if info.filename == INDEX else base.read(info))
                for key, blob in sorted(records.items()):
                    # Already compressed by Godot. zipalign will align stored assets.
                    baked.writestr(zipfile.ZipInfo(PREFIX + key), blob)
        verify(source, candidate, records)
        candidate.replace(target)
