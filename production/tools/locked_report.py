"""Check locked camera reconstructions against production/tools/baseline.json.
Optional --controls and --publish make a relocatable collection of original PNGs.
"""
import argparse,json,csv,hashlib,struct,shutil
from pathlib import Path
TOOLS=Path(__file__).resolve().parent
KEYS='eye rotation fov s v u height time retire_age track mode camera driver scale viewport quality air out'.split()
def check(path):
 with path.open('rb') as f:
  hdr=f.read(24)
  assert hdr[:8]==b'\x89PNG\r\n\x1a\n' and struct.unpack('>2I',hdr[16:24])==(1920,1080),path
 return hashlib.sha256(path.read_bytes()).hexdigest()
def run(new_folder,controls,publish):
 if controls:
  baseline=json.loads((controls/'shots.json').read_text())
 else:
  baseline=json.loads((TOOLS/'baseline.json').read_text())
 updated=json.loads((new_folder/'shots.json').read_text())
 assert set(updated).issubset(baseline)
 records=[]
 for label,u in sorted(updated.items()):
  b=baseline[label]
  assert u.get('locked') and u['viewport']=='(1920, 1080)' and u['scale']==1. and u['quality']==0
  for key in KEYS:
   assert u.get(key)==b.get(key),(label,key,u.get(key),b.get(key))
  source='菜单' if u['mode']=='menu' else '游戏内演示' if u['mode']=='reel' else '赛道定点' if label.startswith(('pine','road','tunnel')) else '驾驶回放'
  delta=u['clock']-b['clock']
  record=dict(key=label,source=source,track=u.get('track',''),s=u.get('s',''),mps=u.get('v',''),y=u.get('height',''),air=u.get('air',''),
   lens=u['eye'],orientation=u['rotation'],fov=u['fov'],near=u['near'],clock_delta=round(delta,6))
  for code,base in [('前',controls),('后',new_folder)]:
   if base is None:continue
   png=base/(label+'.png')
   record['sha256_'+('before' if code=='前' else 'after')]=check(png)
   if publish:
    sub=publish/('升级'+code)
    sub.mkdir(parents=True,exist_ok=True)
    dest=sub/png.name
    if not dest.exists() or check(dest)!=record['sha256_'+('before' if code=='前' else 'after')]:shutil.copyfile(png,dest)
  records.append(record)
 if publish:
  assert controls
  with (publish/'机位与原图校验.csv').open('w',encoding='utf-8-sig',newline='') as f:
   cw=csv.DictWriter(f,fieldnames=list(records[0]))
   cw.writeheader()
   cw.writerows(records)
  for src,fil in [(controls,'旧版'),(new_folder,'新版')]:
   shutil.copy2(src/'shots.json',publish/(fil+'采样.json'))
  shutil.copy2(controls/'lenses.bin',publish/'lenses.bin')
 print(len(records),'cameras matched. Different global clock:',[(r['key'],r['clock_delta']) for r in records if r['clock_delta']])
if __name__=='__main__':
 parser=argparse.ArgumentParser(description=__doc__)
 parser.add_argument('renders',type=Path)
 parser.add_argument('--controls',type=Path)
 parser.add_argument('--publish',type=Path)
 arg=parser.parse_args()
 run(arg.renders,arg.controls,arg.publish)
