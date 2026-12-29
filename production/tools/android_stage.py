"""Prepare an isolated Godot project with mobile texture import settings."""
import argparse
from pathlib import Path
import re
import shutil

# Legacy terrain maps superseded by Stage.material and Grove.replaces.
UNUSED = {
    "summits.jpg", "crown.webp", "extra1.webp", "extra2.webp",
    "asphalt_02_diff.jpg", "asphalt_02_nor_gl.jpg",
    "forest_ground_04_diff.jpg", "forest_ground_04_nor_gl.jpg",
    "aerial_grass_rock_nor_gl.jpg", "brown_mud_leaves_01_diff.jpg",
}


def ignore(directory, names):
    skipped = {name for name in names if (Path(directory) / name / ".gdignore").exists()}
    if Path(directory).parts[-2:] == ("landscape", "textures"):
        skipped.update(UNUSED)
        skipped.update(name + ".import" for name in UNUSED)
    return skipped


def stage(root, target, *, full=False, unsigned=False):
    target.mkdir()
    for path in root.iterdir():
        if path.name in ("ui", "landscape", "race", "runtime", "vehicles", "licenses"):
            shutil.copytree(path, target / path.name, ignore=None if full else ignore)
        elif path.name in ("project.godot", "export_presets.cfg", "icon.svg", "icon.svg.import",
                          "launch.tscn", "rally.tscn"):
            shutil.copy2(path, target / path.name)

    if unsigned:
        preset = target / "export_presets.cfg"
        text, count = re.subn(r"(?m)^package/signed=(true|false)$", "package/signed=false",
                              preset.read_text())
        if count != 1:
            raise ValueError("Expected one Android signing setting")
        preset.write_text(text)

    if full:
        return
    for path in (target / "landscape").rglob("*.import"):
        settings = path.read_text()
        if 'importer="texture"' not in settings:
            continue
        # Keep the panoramic view, printed signs and large coverage maps sharp.
        wide = (path.parent.name in ("alpine", "printed", "grove")
                or path.name.endswith(".hdr.import")
                or path.name in {"watershed.png.import", "resurfaced.png.import"})
        limit = 2048 if wide else 1024
        settings = re.sub(r"(?m)^process/size_limit=0$", f"process/size_limit={limit}", settings)
        path.write_text(settings)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("target", type=Path)
    parser.add_argument("--full", action="store_true")
    parser.add_argument("--unsigned", action="store_true")
    stage(Path(__file__).resolve().parents[2], **vars(parser.parse_args()))
