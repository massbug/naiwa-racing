"""Validate the two native Godot bundles without loading their executables."""
import hashlib
import io
import json
from pathlib import Path
import plistlib
import subprocess
import sys
import zipfile

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools"))
from metal_profile import COUNT, GROUPS, NAME, OPTIONAL
from metal_catalog import DIRECTORY, catalog, ensure, load, variants, valid

APP = "奶家国度"
EXECUTABLE = "奶蛙飞车"
PRODUCTS = ("universal", "m3")
FILES = {"Info.plist", "PkgInfo", "MacOS/" + EXECUTABLE, "Resources/" + EXECUTABLE + ".pck",
         "Resources/icon.icns", "Resources/PrivacyInfo.xcprivacy", "_CodeSignature/CodeResources"}


def digest(path):
    key = hashlib.sha256()
    with path.open("rb") as source:
        for block in iter(lambda: source.read(1024 * 1024), b""):
            key.update(block)
    return key.hexdigest()


def verify_optional(data):
    with zipfile.ZipFile(io.BytesIO(data)) as archive:
        names = archive.namelist()
        ensure(len(names) == len(set(names)) == GROUPS, "Incomplete conditional Metal profile")
        count = 0
        for item in archive.infolist():
            key = item.filename
            ensure(key.startswith(DIRECTORY) and NAME.fullmatch(key[len(DIRECTORY):])
                   and item.compress_type == zipfile.ZIP_STORED and 0 < item.file_size < 128 * 1024 * 1024,
                   "Unexpected file in conditional Metal profile")
            for shader in variants(archive.read(item)):
                ensure(valid(shader), "Invalid Metal shader")
                count += 1
        ensure(count == COUNT, "Wrong conditional Metal variant count")
        return count


def verify(app, product):
    check = app / "Contents"
    ensure(product in PRODUCTS and not app.is_symlink() and app.name == APP + ".app")
    ensure(all(not item.is_symlink() and (item.is_file() or item.is_dir())
               for item in app.rglob("*")), "Unexpected symbolic link or device")
    ensure({f.relative_to(app).as_posix() for f in app.rglob("*") if f.is_file()} ==
           {"Contents/" + f for f in FILES}, "Unexpected application contents")
    info = plistlib.loads((check / "Info.plist").read_bytes())
    ensure(info["CFBundleIdentifier"] == "com.naiwa.racing" and
           info["CFBundleName"] == APP and info["CFBundleDisplayName"] == APP and
           info["CFBundleExecutable"] == EXECUTABLE and info["CFBundlePackageType"] == "APPL")
    cpu = subprocess.check_output(["lipo", "-archs", check / "MacOS" / EXECUTABLE], text=True).split()
    minimum = info["LSMinimumSystemVersionByArchitecture"]
    expected = {"arm64": 26, "x86_64": 26} if product == "m3" else {"arm64": 13, "x86_64": 11}
    ensure(set(cpu) == set(expected) and all(float(minimum[k]) == v for k, v in expected.items()),
           "Wrong architecture or platform")
    pack = check / "Resources" / (EXECUTABLE + ".pck")
    entries = catalog(pack)[0]
    ensure({"project.binary", "rally.tscn.remap", "launch.tscn.remap",
            "runtime/main.gdc", "ui/summit.ogg.import"} <= entries.keys(), "Wrong game")
    groups = count = files = optional = 0
    signature = hashlib.sha256()
    with pack.open("rb") as stream:
        for key, value in sorted(entries.items()):
            data = load(stream, value)
            if key == OPTIONAL:
                ensure(product == "universal")
                optional = verify_optional(data)
            elif key.startswith(DIRECTORY):
                groups += 1
                for shader in variants(data):
                    ensure(valid(shader), "Invalid shader")
                    count += 1
            else:
                signature.update(key.encode("utf8") + b"\0" + hashlib.sha256(data).digest())
                files += 1
    ensure((groups, count) == ((GROUPS, COUNT) if product == "m3" else (0, 0)), "Wrong Metal profile")
    subprocess.run(["codesign", "--verify", "--strict", "--all-architectures", app], check=True)
    return {**({"conditional_variants": optional} if optional else {}),
            "game_sha256": signature.hexdigest(), "game_files": files,
            "version": info["CFBundleShortVersionString"], "build": info["CFBundleVersion"],
            "architectures": sorted(cpu), "minimum_macos": minimum, "product": product,
            "shader_groups": groups, "shader_variants": count, "pack_sha256": digest(pack)}


if __name__ == "__main__":
    root = Path(sys.argv[1])
    reports = [verify(root / p / (APP + ".app"), p) for p in PRODUCTS]
    ensure(reports[0].get("conditional_variants") == COUNT, "Missing conditional profile")
    ensure(reports[0]["game_sha256"] == reports[1]["game_sha256"], "Game assets do not match")
    print(json.dumps(reports, indent=2))
