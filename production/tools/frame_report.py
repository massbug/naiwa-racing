"""Summarize unmodified Godot wall-clock traces. Do not average instant FPS."""
from pathlib import Path
import sys,json,numpy as np
def percentile(x,q):return float(np.percentile(x,q))
def stats(p,details=False):
 a=np.genfromtxt(p,delimiter=',',names=True)
 full=a
 moving=a[a['phase']==1]
 if len(moving)<3:return
 dt=np.diff(moving['t_us'])*.001
 road=moving[1:]
 p50,p95,p99=np.percentile(dt,[50,95,99])
 cold=np.diff(a[a['phase']==0]['t_us'])*.001
 metrics=dict(name=p.stem,seconds=round(dt.sum()/1e3,3),frames=len(dt),fps=round(1000/dt.mean(),2),
   median_ms=round(float(p50),2),p95_ms=round(float(p95),2),p99_ms=round(float(p99),2),worst_ms=round(float(dt.max()),2),max_countdown_ms=round(float(cold.max()),2) if len(cold) else None,
   over_20ms=int((dt>20).sum()),over_33ms=int((dt>1000/30).sum()),over_50ms=int((dt>50).sum()),mean_tris=int(road['tris'].mean()),mean_draws=int(road['draws'].mean()),
   peak_vram_mb=round(road['vram_mb'].max(),2),min_scale=round(road['scale'].min(),3),mean_scale=round(road['scale'].mean(),3),max_scale=round(road['scale'].max(),3),
   median_cpu_ms=round(percentile(road['cpu_ms'],50),3),median_gpu_ms=round(percentile(road['gpu_ms'],50),3) if road['gpu_ms'].max() else None,
   pipeline_draws=int(road['draw'][-1]-road['draw'][0]),pipeline_specializations=int(road['specialization'][-1]-road['specialization'][0]))
 print('{name:<15s} {fps:5.1f} fps  {median_ms:5.2f} /{p95_ms:5.2f} /{p99_ms:5.2f} /{worst_ms:7.2f}ms   cpu {median_cpu_ms:4.1f}  {over_33ms:3d} slow, {mean_draws:4d} draws, {mean_tris:7d} tris, scale {mean_scale:.3f}, GPU {median_gpu_ms}, pipelines {pipeline_draws}/{pipeline_specializations}'.format(**metrics))
 if details:
  for i in np.argsort(dt)[-5:][::-1]:
   n=road[i]
   print('  %6.1fm: %6.2f ms CPU %.2f  draw %d   mesh %d  PSO %d:%d:%d'%(n['s'],dt[i],n['cpu_ms'],n['draws'],n['tris'],n['surface'],n['draw'],n['specialization']))
 return metrics
if __name__=='__main__':
 for folder in sys.argv[1:]:
  if folder.startswith('-'):continue
  root=Path(folder)
  values=[stats(p,'--details' in sys.argv) for p in sorted(root.glob('*.csv'))]
  if '--save' in sys.argv:(root/'statistics.json').write_text(json.dumps(values,indent=2))
