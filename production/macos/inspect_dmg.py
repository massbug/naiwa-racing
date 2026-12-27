"""Check a signed workflow artifact locally, then copy and staple its app for offline use."""
import argparse
from contextlib import contextmanager
import hashlib
import json
from pathlib import Path
import re
import subprocess as sp
import tempfile

from verify_bundle import APP, EXECUTABLE, PRODUCTS, digest, verify


def require(ok, message):
    if not ok:
        raise RuntimeError(message)


def run(*cmd, capture=False):
    return sp.run(cmd, check=True, text=True, stdout=sp.PIPE if capture else None,
                  stderr=sp.STDOUT if capture else None).stdout


@contextmanager
def mounted(image):
    point = Path(tempfile.mkdtemp(prefix="rally-verify-"))
    run("hdiutil", "attach", image, "-verify", "-readonly", "-nobrowse",
        "-noautoopen", "-mountpoint", point, "-quiet")
    try:
        yield point
    finally:
        run("hdiutil", "detach", point, "-quiet")
        point.rmdir()


def identity(path, fingerprint, team, bundle=False):
    run("codesign", "--verify", "--strict", "--deep", "--all-architectures", path)
    for arch in (["arm64", "x86_64"] if bundle else [None]):
        options = ["--architecture", arch] if arch else []
        desc = run("codesign", "-dv", "--verbose=4", *options, path, capture=True)
        require("Authority=Developer ID Application:" in desc and "Timestamp=" in desc
                and "TeamIdentifier=" + team in desc.splitlines(), "Wrong signing authority")
        if bundle:
            require("runtime" in desc and "Identifier=com.naiwa.racing" in desc.splitlines(),
                    "Runtime or bundle identifier mismatch")
        with tempfile.TemporaryDirectory() as temp:
            run("codesign", "--display", "--extract-certificates=" + str(Path(temp) / "leaf"),
                *options, path, capture=True)
            cert = (Path(temp) / "leaf0").read_bytes()
            require(hashlib.sha1(cert).hexdigest().upper() == fingerprint, "Certificate mismatch")


def inspect(folder, output, sha, expected_team=None, expected_identity=None):
    report = json.loads((folder / "receipt.json").read_text())
    kind = report["product"]
    require(kind in PRODUCTS and report["notarization"] == "Accepted" and
            report["repository"] == "massbug/naiwa-racing", "Unexpected receipt")
    require(report["source_sha"] == sha and re.fullmatch(r"[a-f0-9]{40}", sha),
            "The source revision does not match the expected workflow commit")
    team, cert = report["team_id"], report["signing_certificate_sha1"]
    require(not expected_team or team == expected_team, "Unexpected Apple team")
    require(not expected_identity or cert == expected_identity.upper(), "Unexpected certificate")
    dmg = folder / ("NaiwaRacing-macOS-" + kind + ".dmg")
    require(report["dmg"] == dmg.name and digest(dmg) == report["sha256"], "DMG digest mismatch")
    identity(dmg, cert, team)
    run("xcrun", "stapler", "validate", dmg)
    run("spctl", "--assess", "--type", "open", "--context", "context:primary-signature",
        "--verbose=4", dmg)
    output.mkdir(parents=True, exist_ok=True)
    copy = output / (APP + ".app")
    require(not copy.exists(), "Choose an empty output folder")
    with mounted(dmg) as disk:
        app = disk / copy.name
        actual = verify(app, kind)
        require(all(report[k] == v for k, v in actual.items()), "Bundle or PCK mismatch")
        require((disk / ".DS_Store").is_file() and (disk / "Applications").exists(),
                "The installation layout is missing")
        identity(app, cert, team, True)
        run("spctl", "--assess", "--type", "execute", "--verbose=4", app)
        run("ditto", app, copy)
    # A signed DMG carries its own ticket. The separately distributed ZIP
    # also needs an offline ticket on the extracted application.
    run("xcrun", "stapler", "staple", copy)
    run("xcrun", "stapler", "validate", copy)
    identity(copy, cert, team, True)
    run("spctl", "--assess", "--type", "execute", "--verbose=4", copy)
    require(digest(copy / "Contents/Resources" / (EXECUTABLE + ".pck")) == report["pack_sha256"],
            "PCK changed during copy")
    print("Verified", kind, sha, report["game_files"], "game files", report["notarization_id"])


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("artifact", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("--commit", required=True)
    parser.add_argument("--team")
    parser.add_argument("--fingerprint")
    args = parser.parse_args()
    inspect(args.artifact.resolve(), args.output.resolve(), args.commit, args.team, args.fingerprint)
