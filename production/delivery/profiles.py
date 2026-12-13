"""Build the offline performance section from the gameplay CSVs only."""
import csv, json, math, re
from pathlib import Path
def read(p):return json.loads(p.read_text())
def percentile(times,q):
 x=(len(times)-1)*q
 a,b=math.floor(x),math.ceil(x)
 return times[a]+(x-a)*(times[b]-times[a])
def sectors(p,record):
 def fmt(x):return round(float(x),2)
 with p.open(encoding='utf-8') as f:
  rows=[r for r in csv.DictReader(f) if int(r['phase'])]
 cells=[[] for j in range(96)]
 for a,b in zip(rows,rows[1:]):
  dt=(int(b['t_us'])-int(a['t_us']))/1000
  n=max(0,min(95,int(float(b['s'])//25)))
  cells[n].append((dt,b))
 assert len(rows)-1==record['frames']
 data=[]
 for n,cell in enumerate(cells):
  if not cell:raise ValueError(f'Incomplete race {p} at {25*n} m')
  dt=sorted(t for t,b in cell)
  _,worst=max(cell,key=lambda v:v[0])
  data.append(dict(m=fmt(percentile(dt,.5)),p=fmt(percentile(dt,.95)),w=fmt(dt[-1]),peak=fmt(worst['s']),v=round(3.6*float(worst['v'])),scale=round(100*float(worst['scale']),1),
              air=int(worst['air']),tunnel=int(worst['alt']),draws=int(worst['draws']),tris=int(worst['tris']),
              late=sum(t>100/3 for t in dt),count=len(dt)))
 assert sum(c['late'] for c in data)==record['over_33ms']
 assert abs(max(c['w'] for c in data)-record['worst_ms'])<.011
 return data
def profiles(r,preview=False):
 out=[]
 for key,folder,display in [('desktop','大窗口',''),('large','1080p','1920 × 1080'),('initial','810p','1440 × 810')]:
  path=r/'核验'/'性能'/folder
  if not path.exists() and key=='initial':
   path=path.with_name('默认窗口')
   folder=path.name
  s=path/'statistics.json'
  if key=='desktop' and not s.is_file():continue
  if preview and not s.is_file():continue
  series={q['name']:q for q in read(s)}
  stats=[]
  for group,name in [('high','高'),('ultra','极致'),('fast','流畅')]:
   for course,t in [('road','雪岭公路'),('grove','雾林速降')]:
    q=series[group+'-'+course]
    src=path/(q['name']+'.csv')
    run=read(src.with_suffix('.json'))
    assert run['finish']>0 and run['distance']>=2399 and not run['retired'] and run['gpu'].startswith('Apple M3')
    actual=' × '.join(re.findall(r'\d+',run['size']))
    if not display:display=actual
    assert display==actual,(display,actual,src)
    assert run['audio']=='CoreAudio' and not run['video'] and run['vsync']==1
    stats.append(dict(**q,level=name,track=t,csv=str(src.relative_to(r)),sectors=sectors(src,q)))
  count=sum(x['over_33ms'] for x in stats[:2])
  summary='高画质下，雪岭平均 %.2f FPS，雾林平均 %.2f FPS。两趟的 P95 分别为 %.2f 和 %.2f 毫秒，共有 %d 帧超过 33.33 毫秒。'%(stats[0]['fps'],stats[1]['fps'],stats[0]['p95_ms'],stats[1]['p95_ms'],count)
  out.append(dict(key=key,folder=folder,display=display,summary=summary,stats=stats,link=str(s.relative_to(r))))
 return out
