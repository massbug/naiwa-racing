"""Regenerate the OFL-licensed Chinese text fonts from the existing art sources."""

from pathlib import Path
from fontTools.ttLib import TTFont
from fontTools import subset

game = Path(__file__).resolve().parents[2]
base = Path(__file__).resolve().parent / "fonts"
chars = set(
    "".join(p.read_text(encoding="utf-8") for d in ("ui", "race", "runtime") for p in (game / d).glob("*.gd"))
)
chars.update((Path(__file__).resolve().parent / "extra_glyphs.txt").read_text(encoding="utf-8").strip())
chars.update(chr(i) for i in range(32, 127))
for n, weight in [(500, 500), (800, 900)]:
    f = TTFont(base / f"noto-sans-sc-chinese-simplified-{weight}-normal.woff")
    f.flavor = None
    print(n, "missing: ", "".join(sorted(c for c in chars if ord(c) not in f.getBestCmap() and ord(c) > 127)))
    opts = subset.Options()
    opts.name_IDs = ["*"]
    opts.name_languages = ["*"]
    sub = subset.Subsetter(options=opts)
    sub.populate(text="".join(chars))
    sub.subset(f)
    f.save(game / "ui" / f"Rally{n}.ttf")
