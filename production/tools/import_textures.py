"""Set repeatable Godot import flags on the terrain materials."""
from pathlib import Path
import sys,re
root=Path(__file__).resolve().parents[2]
src=(root/'landscape'/'textures'/'asphalt_02_diff.jpg.import').read_text().split('[params]')[-1]
for arg in sys.argv[1:] or ['landscape/materials']:
 for f in sorted((root/arg).iterdir()):
  if f.suffix not in ['.jpg','.png','.webp','.hdr','.exr']: continue
  imp=f.with_name(f.name+'.import')
  if imp.exists(): t=imp.read_text()
  else:t='[remap]\n\nimporter="texture"\ntype="CompressedTexture2D"\n\n[deps]\n\n[params]'+src
  def val(key,v):
   global t
   t=re.sub('^'+re.escape(key)+'=.*$',key+'='+str(v),t,flags=re.M)
  # Keep height data in B and do not infer a normal map from the name.
  vram=not f.suffix in ['.hdr','.exr'] and f.stem not in ('weather','haze','watershed','resurfaced')
  val('compress/mode',2 if vram else 0)
  val('compress/high_quality','true' if vram else 'false')
  val('compress/normal_map',2)
  val('mipmaps/generate','true')
  val('detect_3d/compress_to',0)
  val('process/fix_alpha_border','false')
  imp.write_text(t)
