"""Version the export presets and verify the Windows and Android release files."""
import hashlib
import os
from pathlib import Path
import re
import subprocess
import sys
import zipfile

WINDOWS = "NaiwaRacing-Windows-x86_64.zip"
ANDROID = "NaiwaRacing-Android-arm64-release.apk"
# Public certificate fingerprint of the v2.0.0 release APK, never the debug key.
CERTIFICATE = "d36fc74d01f3718197debc610f9d607a54d8b8b6d7112332a518f216f27af205"


def stamp(path, version):
    if not re.fullmatch(r"(0|[1-9][0-9]{0,4})\.(0|[1-9][0-9]?)\.(0|[1-9][0-9]?)", version):
        raise ValueError("Expected major.minor.patch with minor and patch below 100")
    major, minor, patch = map(int, version.split("."))
    if major > 65535:
        raise ValueError("Version too large")
    data = path.read_text()
    for key, value in {
        "version/code": str(major * 10000 + minor * 100 + patch),
        "version/name": f'"{version}"',
        "application/product_version": f'"{version}.0"',
        "application/file_version": f'"{version}.0"',
    }.items():
        data, count = re.subn(r"(?m)^" + re.escape(key) + r"=.*$", key + "=" + value, data)
        if count != 1:
            raise ValueError(f"Expected one {key} field")
    path.write_text(data)


def payload(path):
    # APK v2/v3 signing and zipalign change offsets, but must leave the complete
    # list of names and their decompressed contents unchanged.
    result = hashlib.sha256()
    with zipfile.ZipFile(path) as archive:
        names = archive.namelist()
        if len(names) != len(set(names)) or not {"AndroidManifest.xml", "classes.dex"} <= set(names):
            raise ValueError("Invalid APK entries")
        for name in sorted(names):
            with archive.open(name) as source:
                h = hashlib.sha256()
                for chunk in iter(lambda: source.read(1024 * 1024), b""):
                    h.update(chunk)
            result.update(name.encode("utf-8") + b"\0" + h.digest())
    return result.hexdigest()


def verify_android(path, expected):
    sdk = Path(os.environ["ANDROID_HOME"]) / "build-tools"
    tools = max((p for p in sdk.iterdir() if re.fullmatch(r"\d+\.\d+\.\d+", p.name)),
                key=lambda p: tuple(map(int, p.name.split("."))))
    certs = subprocess.check_output([tools / "apksigner", "verify", "--print-certs", path], text=True)
    # Build Tools 37 switched from numbered signers to scheme labels. Newer
    # versions also print the SDK range. Count every certificate before
    # matching labels so an unfamiliar second signer cannot be ignored.
    lines = [line for line in certs.splitlines() if "certificate SHA-256" in line]
    signer = r"(?:Signer #1|V3\.0 Signer:(?: \(minSdkVersion=[0-9]+, maxSdkVersion=[0-9]+\))?)"
    if len(lines) != 1 or not re.fullmatch(signer + " certificate SHA-256 digest: " + CERTIFICATE, lines[0]):
        raise ValueError("Wrong Android release signing certificate")
    if payload(path) != expected:
        raise ValueError("APK differs from the unsigned build in this run")


if __name__ == "__main__":
    if sys.argv[1] == "stamp":
        stamp(Path("export_presets.cfg"), sys.argv[2])
    elif sys.argv[1] == "payload":
        print(payload(Path(sys.argv[2])))
    else:
        raise ValueError("Choose stamp or payload")
