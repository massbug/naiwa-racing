"""Sign a verified, single-executable Godot export on an ephemeral macOS runner."""
import base64
from contextlib import contextmanager
import json
import os
from pathlib import Path
import re
import secrets
import shlex
import subprocess as sp
import tempfile
import time

from verify_bundle import APP, PRODUCTS, digest, verify

HERE = Path(__file__).resolve().parent
G2_SHA = "f16cd3c54c7f83cea4bf1a3e6a0819c8aaa8e4a1528fd144715f350643d2df3a"


def require(ok, message):
    if not ok:
        raise RuntimeError(message)


def command(*args, label=None):
    # Never log arguments or raw security/notarytool diagnostics. Some contain
    # passwords, identifiers or API request details.
    proc = sp.run(args, capture_output=True, text=True, errors="replace")
    if proc.returncode:
        raise RuntimeError(f"{label or args[0]} failed (exit {proc.returncode})")
    return proc.stdout + proc.stderr


def take(name, pattern=None):
    value = os.environ.pop("APPLE_" + name, "")
    require(value and (not pattern or re.fullmatch(pattern, value)), "Check APPLE_" + name)
    return value


@contextmanager
def apple_identity(temp, p12, password, fingerprint, team, intermediate):
    original = shlex.split(command("security", "list-keychains", "-d", "user"))
    store = temp / "ephemeral.keychain-db"
    secret = secrets.token_hex(32)
    cert = temp / "identity.p12"
    cert.write_bytes(base64.b64decode("".join(p12.split()), validate=True))
    command("security", "create-keychain", "-p", secret, store, label="Keychain creation")
    try:
        command("security", "set-keychain-settings", "-lut", "7200", store)
        command("security", "unlock-keychain", "-p", secret, store)
        command("security", "list-keychains", "-d", "user", "-s", store, *original)
        command("security", "import", intermediate, "-k", store, label="Developer ID G2")
        command("security", "import", cert, "-P", password, "-k", store, "-T",
                "/usr/bin/codesign", label="Developer ID identity import")
        cert.unlink()
        identities = command("security", "find-identity", "-v", "-p", "codesigning", store)
        valid = [line for line in identities.splitlines()
                 if fingerprint in line.upper() and "Developer ID Application:" in line
                 and f"({team})" in line]
        require(len(valid) == 1, "Expected one valid Developer ID Application for this team")
        command("security", "set-key-partition-list", "-S", "apple-tool:,apple:,codesign:",
                "-s", "-k", secret, store, label="Key access")
        yield store
    finally:
        try:
            command("security", "list-keychains", "-d", "user", "-s", *original)
        finally:
            command("security", "delete-keychain", store)


def sign(path, keychain, identity, team, bundle):
    options = ["--options", "runtime"] if bundle else ["--identifier", "com.naiwa.racing.dmg"]
    command("codesign", "--force", "--timestamp", "--keychain", keychain, "--sign",
            identity, *options, path, label="Developer ID signing")
    command("codesign", "--verify", "--strict", "--all-architectures", path)
    for arch in (["arm64", "x86_64"] if bundle else [None]):
        flags = ["--architecture", arch] if arch else []
        sig = command("codesign", "--display", "--verbose=4", *flags, path)
        require("Authority=Developer ID Application:" in sig and
                f"TeamIdentifier={team}" in sig.splitlines() and "Timestamp=" in sig,
                "Expected trusted timestamp and Developer ID Application")
        require(not bundle or ("runtime" in sig and "Identifier=com.naiwa.racing" in sig.splitlines()),
                "Hardened runtime or identifier missing")


def notarize(dmg, key, key_id, issuer):
    args = ["--key", key, "--key-id", key_id, "--issuer", issuer, "--output-format", "json"]
    def call(action, target):
        p = sp.run(["xcrun", "notarytool", action, target, *args],
                   capture_output=True, text=True)
        if p.returncode:
            raise RuntimeError(f"Apple notarytool {action} failed (exit {p.returncode})")
        return json.loads(p.stdout)
    receipt = call("submit", dmg)
    uid = receipt["id"]
    require(re.fullmatch("[0-9A-Fa-f-]{36}", uid), "Invalid submission ID")
    print(f"Apple notarization submitted. {uid}", flush=True)
    start = time.monotonic()
    errors = 0
    while time.monotonic() - start < 3600:
        try:
            status = call("info", uid)["status"]
            errors = 0
        except (RuntimeError, ValueError, KeyError):
            errors += 1
            if errors > 4:
                raise
            time.sleep(20)
            continue
        if status == "Accepted":
            print("Apple accepted the submission.", flush=True)
            return uid
        require(status == "In Progress", f"Apple returned {status}. Review submission {uid}.")
        time.sleep(25)
    raise RuntimeError("Notarization timeout. Inspect submission " + uid)


def staple(path):
    for attempt in range(6):
        try:
            command("xcrun", "stapler", "staple", path, label="Stapling")
            command("xcrun", "stapler", "validate", path, label="Ticket verification")
            return
        except RuntimeError:
            if attempt == 5:
                raise
            time.sleep(15)


def main():
    os.umask(0o077)
    env = os.environ
    require(env.get("GITHUB_REPOSITORY") == "massbug/naiwa-racing"
            and env.get("GITHUB_REF") == "refs/heads/main"
            and env.get("GITHUB_EVENT_NAME") == "workflow_dispatch"
            and env.get("GITHUB_ACTIONS") == "true", "Use the main-branch signing workflow")
    src = env.get("BUILD_COMMIT") or env["GITHUB_SHA"]
    product = env["PRODUCT"]
    require(product in PRODUCTS and re.fullmatch("[0-9a-f]{40}", src), "Bad product or revision")
    root = Path(env["RUNNER_TEMP"])
    app = root / "verified" / (APP + ".app")
    result = root / "deliver"
    result.mkdir()
    dmg = result / ("NaiwaRacing-macOS-" + product + ".dmg")
    intermediate = root / "DeveloperIDG2CA.cer"
    require(digest(intermediate) == G2_SHA, "Unexpected Apple intermediate")
    p12 = take("CERTIFICATE_P12_BASE64")
    password = take("CERTIFICATE_PASSWORD")
    secret = take("API_PRIVATE_KEY")
    key_id = take("API_KEY_ID", r"[A-Z0-9]{10}")
    issuer = take("API_ISSUER_ID", r"[0-9a-fA-F-]{36}")
    team = take("TEAM_ID", r"[A-Z0-9]{10}")
    identity = take("SIGNING_IDENTITY", r"[0-9A-Fa-f]{40}").upper()
    require(secret.strip().startswith("-----BEGIN PRIVATE KEY-----"), "Invalid App Store Connect key")
    report = verify(app, product)
    require(report["game_sha256"] == env["GAME_SHA256"], "Unexpected game revision")
    require(report["build"] == report["version"] == env["RELEASE_VERSION"],
            "Unexpected application version")
    print("Verified game assets and bundle. Signing the app and installer.", flush=True)
    with tempfile.TemporaryDirectory(prefix="rally-identity-", dir=root) as tmp:
        temp = Path(tmp)
        with apple_identity(temp, p12, password, identity, team, intermediate) as chain:
            sign(app, chain, identity, team, True)
            sp.run(["/bin/bash", HERE / "package_dmg.sh", app, dmg], check=True, timeout=480)
            sign(dmg, chain, identity, team, False)
        key = temp / "AuthKey.p8"
        key.write_text(secret.strip() + "\n")
        submission = notarize(dmg, key, key_id, issuer)
        key.unlink()
    staple(dmg)
    command("codesign", "--verify", "--strict", dmg)
    command("spctl", "--assess", "--type", "open", "--context", "context:primary-signature",
            "--verbose=4", dmg, label="Gatekeeper DMG assessment")
    mount = root / "installed-image"
    mount.mkdir()
    command("hdiutil", "attach", dmg, "-nobrowse", "-noautoopen", "-readonly", "-mountpoint", mount)
    try:
        installed = mount / app.name
        command("codesign", "--verify", "--deep", "--strict", "--all-architectures", installed)
        command("spctl", "--assess", "--type", "execute", "--verbose=4", installed,
                label="Gatekeeper app assessment")
        require(verify(installed, product) == report, "Installed content mismatch")
    finally:
        command("hdiutil", "detach", mount)
    report.update(source_sha=src, repository=env["GITHUB_REPOSITORY"], team_id=team,
                  signing_certificate_sha1=identity, notarization_id=submission,
                  notarization="Accepted", dmg=dmg.name, sha256=digest(dmg),
                  workflow=env["GITHUB_RUN_ID"])
    if env.get("BUILD_RUN"):
        report.update(source_workflow=env["BUILD_RUN"], signing_sha=env["GITHUB_SHA"])
    (result / "receipt.json").write_text(json.dumps(report, indent=2) + "\n")
    (result / "SHA256SUMS.txt").write_text(f"{report['sha256']}  {dmg.name}\n")
    for file in result.iterdir():
        file.chmod(0o644)
    print(f"Verified the mounted DMG on Gatekeeper. SHA-256 {report['sha256']}")


if __name__ == "__main__":
    main()
