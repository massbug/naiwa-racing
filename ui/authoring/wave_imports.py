from pathlib import Path
import re

root = Path(__file__).resolve().parents[1]
declarations = (root / "sound_bank.gd").read_text().split("const CUES")[0]
for p in (root / "sounds").glob("*.wav.import"):
    k = p.name.split(".")[0]
    loop = '"' + k + '"' in declarations
    data = re.sub(r"compress/mode=\d+", "compress/mode=0", p.read_text())
    data = re.sub(r"edit/loop_mode=\d+", "edit/loop_mode=" + ("2" if loop else "1"), data)
    if p.read_text() != data:
        p.write_text(data)
