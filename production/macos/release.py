"""Release four verified packages from one Actions run."""
from hashlib import sha256
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile
import time
from portable import ANDROID, WINDOWS, verify_android
from uuid import UUID

REPO = "massbug/naiwa-racing"
HERE = Path(__file__).resolve().parent
VERSION = r"(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)"
PRODUCTS = ("m3", "universal")
CHECKSUMS = "SHA256SUMS.txt"


def require(ok, message):
    if not ok:
        raise ValueError(message)


def gh(*args):
    return subprocess.check_output(["gh", *args], text=True).strip()


def api(path):
    return json.loads(gh("api", f"repos/{REPO}/{path}"))


def pages(path):
    result = gh("api", f"repos/{REPO}/{path}?per_page=100", "--paginate", "--slurp")
    return [item for page in json.loads(result) for item in page]


def parse_version(raw):
    from_tag = raw.startswith("refs/tags/v")
    version = raw[len("refs/tags/v"):] if from_tag else raw.removeprefix("v")
    require(re.fullmatch(VERSION, version), "Expected a release version such as 2.0.1")
    return version, from_tag


def numbers(version):
    return tuple(map(int, version.split(".")))


def tag_commit(version):
    return next((t["commit"]["sha"] for t in pages("tags") if t["name"] == "v" + version), None)


def check_tag(version, commit, from_tag):
    target = tag_commit(version)
    require(target == commit or (not from_tag and target is None),
            "Version tag is missing or points to a different commit")


def permalink(run):
    return f"https://github.com/{REPO}/actions/runs/{run}"


def existing(version, commit, run):
    """Never replace an existing release, move a tag, or adopt another draft."""
    draft = None
    for release in pages("releases"):
        tag = release["tag_name"]
        if tag == "v" + version:
            require(release["draft"] and release["author"]["login"] == "github-actions[bot]"
                    and release["target_commitish"] == commit
                    and permalink(run) + ")" in (release["body"] or "") and draft is None,
                    f"{tag} already exists. Use a new version.")
            draft = release
        if not release["draft"] and not release["prerelease"] and re.fullmatch("v" + VERSION, tag):
            require(numbers(version) > numbers(tag[1:]), f"Choose a newer version than {tag}")
    return draft


def signed_source(version, run):
    """Only the final upload may have failed. Require the original signing jobs."""
    source = api("actions/runs/" + run)
    require(source["head_branch"] == "main" and source["path"] == ".github/workflows/macos.yml"
            and source["event"] == "workflow_dispatch" and source["conclusion"] == "failure"
            and source["display_title"].endswith(" · release · " + version), "Wrong original release")
    jobs = api("actions/runs/" + run + "/jobs?per_page=100")["jobs"]
    required = {"Developer ID · m3", "Developer ID · universal",
                "windows / Bake and verify startup shaders on Windows",
                "android / Godot 4.7.2 · Android arm64 unsigned release",
                "Godot 4.7.2 · test and export", "Stage draft for the locally signed Android package"}
    require(required <= {j["name"] for j in jobs if j["conclusion"] == "success"}
            and {j["name"] for j in jobs if j["conclusion"] not in ("skipped", "success")}
            == {"Publish verified macOS, Windows and Android packages"}, "Incomplete signed build")
    return source


def publication_pin(version):
    pin = json.loads((HERE / "approved-publication.json").read_text())
    require(pin["version"] == version and re.fullmatch(r"[1-9]\d*", pin["run"])
            and re.fullmatch(r"[1-9]\d*", pin["attempt"])
            and all(re.fullmatch("[0-9a-f]{64}", pin[k]) for k in
                    PRODUCTS + ("windows", "android", "game", "payload")), "Invalid publication pin")
    source = signed_source(version, pin["run"])
    require(source["head_sha"] == pin["commit"], "Unexpected build commit")
    check_tag(version, pin["commit"], False)
    return pin


def prepare(env):
    version, from_tag = parse_version(env["REQUESTED_VERSION"])
    mode = env["MODE"]
    require(mode in ("build", "release", "verify", "repair", "resume"), "Unknown action")
    if mode == "release":
        check_tag(version, env["GITHUB_SHA"], from_tag)
        existing(version, env["GITHUB_SHA"], env["GITHUB_RUN_ID"])
    with open(env["GITHUB_OUTPUT"], "a") as out:
        if mode == "resume":
            require(not from_tag, "Resume expects a release version")
            print("pin=" + json.dumps(publication_pin(version), separators=(",", ":")), file=out)
        if mode == "repair":
            # No user-selected signing input. Pin both ZIPs and game digest
            # from a reviewed main-branch export before retrying packaging.
            pin = json.loads((HERE / "approved-export.json").read_text())
            require(pin["version"] == version and not from_tag, "No approved export for this version")
            require(all(re.fullmatch("[0-9a-f]{64}", pin[k]) for k in PRODUCTS + ("game",)),
                    "Invalid export hash")
            print("pin=" + json.dumps(pin, separators=(",", ":")), file=out)
        print("version=" + version, file=out)
        print("from_tag=" + str(from_tag).lower(), file=out)
    print(f"{mode} v{version} at {env['GITHUB_SHA']}")


def digest(path):
    h = sha256()
    with path.open("rb") as source:
        for block in iter(lambda: source.read(1024 * 1024), b""):
            h.update(block)
    return h.hexdigest()


def filenames():
    return [f"NaiwaRacing-macOS-{p}.dmg" for p in PRODUCTS]


def sums(hashes):
    return "".join(f"{hashes[name]}  {name}\n" for name in sorted(hashes) if name != CHECKSUMS)


def verify_pair(root, version, commit, run, expected=None):
    """Return only the two known DMGs and checksums. Never publish CI internals."""
    files, hashes, reports = {}, {}, []
    for product, filename in zip(PRODUCTS, filenames()):
        folder = root / product
        require(not folder.is_symlink() and {p.name for p in folder.iterdir()} ==
                {filename, CHECKSUMS, "receipt.json"}, f"Unexpected {product} artifact")
        require(all(not p.is_symlink() and p.is_file() for p in folder.iterdir()),
                "Expected regular files")
        report = json.loads((folder / "receipt.json").read_text())
        require(report["repository"] == REPO and report["source_sha"] == commit
                and report["workflow"] == str(run) and report["product"] == product
                and report["dmg"] == filename and report["build"] == version,
                f"{product} build provenance mismatch")
        # The original 2.0.0 export used 2.0 as its short version.
        require(report["version"] == version or (expected is None and version == "2.0.0"
                and report["version"] == "2.0"), "Short version mismatch")
        require(report["notarization"] == "Accepted" and UUID(report["notarization_id"]).int,
                f"{product} notarization was not accepted")
        require(report["shader_variants"] > 0 if product == "m3" else report["shader_variants"] == 0,
                "Incorrect Metal profile")
        if expected:
            for key, value in expected.items():
                require(value and report[key] == value, f"{key} mismatch")
        path = folder / filename
        sha = digest(path)
        require(sha == report["sha256"] and (folder / CHECKSUMS).read_text() == f"{sha}  {filename}\n",
                f"{filename} checksum mismatch")
        files[filename] = path
        hashes[filename] = sha
        reports.append(report)
    a, b = reports
    for key in ["team_id", "signing_certificate_sha1", "game_sha256", "game_files", "architectures"]:
        require(a[key] == b[key], f"Installers differ in {key}")
    require(a["notarization_id"] != b["notarization_id"], "Two distinct submissions required")
    checksum_file = root / CHECKSUMS
    checksum_file.write_bytes(sums(hashes).encode("ascii"))
    files[CHECKSUMS] = checksum_file
    hashes[CHECKSUMS] = digest(checksum_file)
    return files, hashes


def verify_remote(release, hashes, partial=False):
    seen = set()
    for asset in release["assets"]:
        name = asset["name"]
        require(name not in seen and name in hashes, "Duplicate or unexpected release attachment")
        require(asset["state"] == "uploaded" and asset["size"] > 0 and
                asset["digest"] == "sha256:" + hashes[name], f"GitHub digest mismatch for {name}")
        seen.add(name)
    require(partial or seen == set(hashes), "The release is incomplete")
    return seen


def wait_for_draft(version, commit, run, draft_id=None, hashes=None):
    """The release list may lag a successful create or upload by a few seconds."""
    for delay in (0, 1, 2, 4, 8, 15):
        if delay:
            time.sleep(delay)
        draft = existing(version, commit, run)
        if draft is None:
            continue
        require(draft_id is None or draft["id"] == draft_id, "Draft identity changed")
        if hashes is None or verify_remote(draft, hashes, partial=True) == set(hashes):
            return draft
    raise ValueError("GitHub did not return the expected draft and attachments")


def stage(env):
    version, commit, run = env["VERSION"], env["GITHUB_SHA"], env["GITHUB_RUN_ID"]
    from_tag = env["FROM_TAG"] == "true"
    tag = "v" + version
    check_tag(version, commit, from_tag)
    if not existing(version, commit, run):
        body = (HERE / "release.md").read_text().replace("@RUN_ID@", run)
        body = body.replace("@ASSETS@", f"https://github.com/{REPO}/releases/download/{tag}")
        gh("release", "create", tag, "--repo", REPO, "--draft", "--target", commit,
           "--title", "奶家国度", "--notes", body)
    wait_for_draft(version, commit, run)
    print("Upload the signed Android package to the draft for", tag)


def signed_apk(version, commit, run, root, expected):
    # Only accept the signed APK on the draft reserved by this exact run.
    for attempt in range(41):
        draft = existing(version, commit, run)
        require(draft, "Draft not found")
        asset = next((a for a in draft["assets"] if a["name"] == ANDROID), None)
        if asset and asset["state"] == "uploaded":
            break
        if attempt == 40:
            raise ValueError("Sign the Android artifact, attach it to this draft and rerun failed jobs")
        print("Waiting for the locally signed Android package", flush=True)
        time.sleep(15)
    path = root / ANDROID
    with path.open("xb") as target:
        subprocess.run(["gh", "api", f"repos/{REPO}/releases/assets/{int(asset['id'])}",
                        "-H", "Accept: application/octet-stream"], stdout=target, check=True)
    verify_android(path, expected)
    return draft, digest(path)


def publish(env):
    version, commit, run = env["VERSION"], env["GITHUB_SHA"], env["GITHUB_RUN_ID"]
    pin = publication_pin(version) if env.get("MODE") == "resume" else None
    if pin:
        commit, run = pin["commit"], pin["run"]
        require(env["SOURCE_RUN"] == run and env["ATTEMPT"] == pin["attempt"], "Wrong source artifacts")
        # Draft releases are hidden from the read-only prepare job.
        original = existing(version, commit, run)
        require(original and original["id"] == pin["draft"], "Wrong draft for this build")
        env = dict(env, GAME_SHA256=pin["game"], WINDOWS_SHA256=pin["windows"], ANDROID_PAYLOAD=pin["payload"])
    from_tag = env["FROM_TAG"] == "true"
    tag = "v" + version
    root = Path(env["RUNNER_TEMP"]) / "signed"
    files, hashes = verify_pair(root, version, commit, run, {
        "game_sha256": env["GAME_SHA256"], "team_id": env["EXPECTED_TEAM"],
        "signing_certificate_sha1": env["EXPECTED_CERT"].upper(),
    })
    check_tag(version, commit, from_tag)
    files[WINDOWS] = root / WINDOWS
    hashes[WINDOWS] = digest(files[WINDOWS])
    require(hashes[WINDOWS] == env["WINDOWS_SHA256"], "Windows archive mismatch")
    draft, hashes[ANDROID] = signed_apk(version, commit, run, root, env["ANDROID_PAYLOAD"])
    if pin:
        require(draft["id"] == pin["draft"] and hashes[ANDROID] == pin["android"]
                and all(hashes[filename] == pin[p] for p, filename in zip(PRODUCTS, filenames())),
                "Signed files differ from the approved publication")
    files[CHECKSUMS].write_bytes(sums(hashes).encode("ascii"))
    hashes[CHECKSUMS] = digest(files[CHECKSUMS])
    present = verify_remote(draft, hashes, partial=True)
    for name, path in files.items():
        if name not in present:
            gh("release", "upload", tag, "--repo", REPO, str(path))
    wait_for_draft(version, commit, run, draft["id"], hashes)
    check_tag(version, commit, from_tag)
    notes = []
    if pin:
        link = f'[发布验证记录]({permalink(env["GITHUB_RUN_ID"])})'
        notes = ["--notes", link + "\n\n" + draft["body"]]
    gh("release", "edit", tag, "--repo", REPO, "--target", commit, *notes, "--draft=false", "--latest")
    live = api("releases/tags/" + tag)
    require(live["id"] == draft["id"] and not live["draft"] and not live["prerelease"],
            "Published release does not match the draft")
    check_tag(version, commit, True)
    verify_remote(live, hashes)
    print(live["html_url"])
    with open(env["GITHUB_STEP_SUMMARY"], "a") as out:
        print(f"[{tag}]({live['html_url']}) · `{commit}`\n\n```\n{sums(hashes)}```", file=out)


def signing_source(version, body):
    """A packaging repair signs a previous export. Its commit owns the tag."""
    runs = re.findall(re.escape(permalink("")) + r"(\d+)\)", body)
    require(runs, "Release does not link its signing run")
    run = runs[0]
    meta = api("actions/runs/" + run)
    commit = meta["head_sha"]
    require(meta["conclusion"] == "success" and meta["path"] == ".github/workflows/macos.yml"
            and meta["head_branch"] == "main", "Not a successful macOS signing run")
    expected = None
    if " · resume · " in meta["display_title"]:
        require(meta["display_title"].endswith(" · resume · " + version)
                and len(runs) == 2 and runs[1] != run, "Missing or ambiguous original release")
        run = runs[1]
        meta = signed_source(version, run)
        commit = meta["head_sha"]
    elif " · repair · " in meta["display_title"]:
        require(meta["display_title"].endswith(" · repair · " + version)
                and len(runs) == 2 and runs[1] != run, "Missing or ambiguous original export")
        source = api("actions/runs/" + runs[1])
        require(source["path"] == meta["path"] and source["head_branch"] == "main"
                and source["display_title"].endswith(" · release · " + version),
                "Wrong original workflow or version")
        jobs = api("actions/runs/" + runs[1] + "/jobs?per_page=100")["jobs"]
        require(any(job["name"].endswith(" · test and export") and job["conclusion"] == "success"
                    for job in jobs), "Original export did not succeed")
        expected = {"source_workflow": runs[1], "signing_sha": commit}
        commit = source["head_sha"]
    check_tag(version, commit, True)
    return run, meta, commit, expected


def audit(version):
    """Read-only verification, including the original artifacts while retained."""
    live = api("releases/tags/v" + version)
    require(not live["draft"] and not live["prerelease"], "Not a public release")
    run, meta, commit, expected = signing_source(version, live["body"])
    with tempfile.TemporaryDirectory() as tmp:
        root = Path(tmp)
        # Verify public downloads independently of GitHub's own metadata.
        names = [*filenames(), WINDOWS, ANDROID, CHECKSUMS]
        if version == "2.0.0":
            # The first release gained extra attachments after its Mac-only manifest.
            names = [*filenames(), CHECKSUMS]
            live = {**live, "assets": [a for a in live["assets"] if a["name"] in names]}
        for name in names:
            gh("release", "download", "v" + version, "--repo", REPO, "--dir", str(root),
               "--pattern", name)
        hashes = {name: digest(root / name) for name in names}
        if ANDROID in names:
            print("Verified downloads for Windows and Android.")
        require((root / CHECKSUMS).read_text() == sums(hashes), "Public checksums do not match")
        verify_remote(live, hashes)
        artifacts = api(f"actions/runs/{run}/artifacts?per_page=100")["artifacts"]
        active = {a["name"] for a in artifacts if not a["expired"]}
        pairs = [k for k in range(1, meta["run_attempt"] + 1)
                 if all(f"NaiwaRacing-macOS-{p}-{k}" in active for p in PRODUCTS)]
        if pairs:
            for product in PRODUCTS:
                gh("run", "download", run, "--repo", REPO, "--dir", str(root / product),
                   "--name", f"NaiwaRacing-macOS-{product}-{max(pairs)}")
            _, original = verify_pair(root, version, commit, run, expected)
            require(all(hashes[n] == original[n] for n in filenames()), "Public DMGs differ from the signing job")
            print("Both Apple receipts and both original signing artifacts match the release.")
        else:
            print("Signing artifacts unavailable. Checked public files and source tag only.")
    print(f"v{version} {commit} {permalink(run)}\n{sums(hashes)}")


if __name__ == "__main__":
    env = os.environ
    require(env.get("GITHUB_REPOSITORY") == REPO and env.get("GITHUB_ACTIONS") == "true"
            and env.get("GITHUB_REF") == "refs/heads/main"
            and env.get("GITHUB_EVENT_NAME") == "workflow_dispatch", "Run on main in GitHub Actions")
    if sys.argv[1:] == ["prepare"]:
        prepare(env)
    else:
        require(re.fullmatch(VERSION, env["VERSION"]), "Invalid version")
        if sys.argv[1:] == ["stage"]:
            stage(env)
        elif sys.argv[1:] == ["publish"]:
            publish(env)
        elif sys.argv[1:] == ["audit"]:
            audit(env["VERSION"])
        else:
            raise ValueError("Choose prepare, stage, publish or audit")
