"""Measure fresh game profiles against identical exported game data on Apple9.

The stock release executable cannot run --embedded. Use its PCK and the
matching Godot editor in game mode, keeping the macOS driver cache intact.
"""
import argparse
import json
import os
from pathlib import Path
import shutil
from statistics import median
import subprocess
import tempfile

from verify_bundle import APP, EXECUTABLE, verify
from metal_catalog import assemble, ensure
from metal_profile import COUNT


def run(engine, pack, folder, name):
    result = folder / (name + ".json")
    with tempfile.TemporaryDirectory(dir=folder) as home:
        for path in ("Application Support", "Logs"):
            (Path(home) / "Library" / path).mkdir(parents=True)
        env = dict(os.environ, HOME=home, CFFIXED_USER_HOME=home, NAIWA_TOUCH="0",
                   NAIWA_STARTUP=str(result), NAIWA_STARTUP_PNG="1")
        log = result.with_suffix(".log")
        with log.open("wb") as stream:
            subprocess.run([engine, "--embedded", "--debug", "--ignore-error-breaks",
                            "--rendering-method", "forward_plus", "--rendering-driver", "metal",
                            "--audio-driver", "Dummy", "--resolution", "1440x810",
                            "--disable-vsync", "--max-fps", "60", "--quit-after", "1800",
                            "--main-pack", pack, "--", "--startup-check"],
                           env=env, cwd=home, stdout=stream, stderr=subprocess.STDOUT,
                           check=True, timeout=1200)
        text = log.read_text()
        ensure("ERROR:" not in text and "Shutter unavailable" not in text, str(log))
        data = json.loads(result.read_text())
        ensure(data["display"] == "embedded" and data["driver"] == "metal" and data["draws"] > 0
               and data["renderer"] == "forward_plus" and data["quality"] == 1 and data["tutorial"]
               and data["taa"] and data["scale"] == 1 and data["resolution"] == "(1440, 810)"
               and data["first_3d_ms"] <= data["total_ms"] <= data["visible_ms"], data)
        files = list(Path(home).rglob("*.metal.cache"))
        data["new_groups"] = len(files)
        data["new_scene_groups"] = sum(f.parents[1].name == "SceneForwardClusteredShaderRD" for f in files)
        result.write_text(json.dumps(data, indent=2) + "\n")
        print(name, data["visible_ms"], "ms to visible scene,", data["new_scene_groups"],
              "new Forward+ shader groups", flush=True)
        return data


def compare(root, folder, rounds):
    engine = os.environ.get("GODOT", "/Applications/Godot.app/Contents/MacOS/Godot")
    ensure(subprocess.check_output([engine, "--version"], text=True).strip()
           == "4.7.2.stable.official.ed1daf0bf", "Expected the Godot 4.7.2 editor")
    packages = {}
    hashes = set()
    for kind in ("universal", "m3"):
        app = root / kind / (APP + ".app")
        report = verify(app, kind)
        hashes.add(report["game_sha256"])
        if kind == "universal":
            ensure(report.get("conditional_variants") == COUNT)
        packages[kind] = app / "Contents/Resources" / (EXECUTABLE + ".pck")
    ensure(len(hashes) == 1 and rounds > 0)
    folder.mkdir(parents=True, exist_ok=False)
    order = ["plain", "universal", "m3"]
    trials = {kind: [] for kind in order}
    with tempfile.TemporaryDirectory(dir=folder) as tmp:
        # Strip only the cache, without rebuilding or changing either app.
        packages["plain"] = Path(tmp) / "plain.pck"
        shutil.copyfile(packages["m3"], packages["plain"])
        assemble(packages["plain"], {}, False)
        for i in range(rounds):
            for kind in order:
                name = f"{kind}-{i+1}"
                data = run(engine, packages[kind], folder, name)
                ensure(data["conditional_metal"] == (kind == "universal"),
                       "This comparison requires Apple9 and macOS 26 or newer")
                trials[kind].append(data)
            order = order[1:] + order[:1]
    for plain, universal, m3 in zip(*(trials[k] for k in ("plain", "universal", "m3"))):
        ensure(plain["new_scene_groups"] > universal["new_scene_groups"] >= m3["new_scene_groups"] == 0,
               "Check Metal coverage of newly introduced scene materials")
    stats = {kind: {key: median(row[key] for row in samples)
                    for key in ("visible_ms", "total_ms", "first_3d_ms", "new_groups", "new_scene_groups")}
             for kind, samples in trials.items()}
    summary = dict(game_sha256=hashes.pop(), median=stats, trials=trials)
    (folder / "summary.json").write_text(json.dumps(summary, indent=2) + "\n")
    print(json.dumps(stats, indent=2))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("build", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("--rounds", type=int, default=3)
    args = parser.parse_args()
    compare(args.build.resolve(), args.output.resolve(), args.rounds)
