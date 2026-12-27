"""Run the same 20 headless race checks in four isolated processes on CI."""
from concurrent.futures import ThreadPoolExecutor
from itertools import product
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile


def run(engine, project, home, part):
    profile = home / str(part)
    profile.mkdir()
    env = dict(os.environ, HOME=str(profile), CFFIXED_USER_HOME=str(profile))
    result = subprocess.run([engine, "--headless", "--audio-driver", "Dummy", "--path", project,
                             "--script", "res://race/check.gd", "--", "--ci-race-part=" + str(part)],
                            env=env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
    print(result.stdout, flush=True)
    if (result.returncode or "ERROR:" in result.stdout
            or f"Race part {part}. Failures: 0" not in result.stdout):
        raise RuntimeError(f"Race part {part} failed")
    return re.findall(r"^forest=(true|false) solo=(true|false) id=([0-4]) ", result.stdout, re.M)


def main(project):
    engine = os.environ["GODOT"]
    with tempfile.TemporaryDirectory() as tmp, ThreadPoolExecutor(max_workers=4) as workers:
        results = list(workers.map(lambda part: run(engine, project, Path(tmp), part), range(4)))
    expected = sorted(product(["true", "false"], ["true", "false"], "01234"))
    if sorted(case for group in results for case in group) != expected:
        raise RuntimeError("Incomplete or duplicated race coverage")
    print("20 race scenarios, controls and abilities. Failures: 0")


if __name__ == "__main__":
    main(Path(sys.argv[1]).resolve())
