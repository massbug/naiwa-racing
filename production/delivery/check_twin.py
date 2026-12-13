"""Verify the paired master against viewport PNG samples on both sides."""
from pathlib import Path
import json,sys,csv,shutil,subprocess as sp
from PIL import Image
import numpy as np
from collect import read,dump
def verify(d):
 r=d/'release'
 dest=r/'核验'/'录制'/'动态对照'
 folders=[d/'movie'/('twin-'+c) for c in ['a','b']]
 spec=read(folders[1]/'twin.json')
 samples={}
 for side,p in enumerate(folders):
  info=read(p/'lap.json')
  assert info['current']==bool(side)
  for q,file in info['images']:
   c=next(c for c in spec['timeline'] if c['source']<=q<c['source']+c['count'])
   samples.setdefault(c['start']+(q-c['source']),[]).append(p/file)
  target=dest/('升级后' if side else '升级前')
  target.mkdir(exist_ok=True,parents=True)
  for f in ('lap.json','frame.csv','capture-check.json'):
   shutil.copy2(p/f,target/f)
 shutil.copy2(folders[0]/'reference.bin',dest/'reference.bin')
 shutil.copy2(folders[1]/'matched.csv',dest/'matched.csv')
 assert len(samples)==45 and all(len(v)==2 for v in samples.values())
 frames=list(csv.DictReader((dest/'matched.csv').open()))
 assert [int(v['output']) for v in frames]==list(range(spec['count']))
 g=r/spec['path']
 cmd=['ffmpeg','-nostdin','-loglevel','error','-xerror','-threads','3','-i',str(g)]
 w,h=spec['width'],spec['height']
 select="select='"+"+".join('eq(n,%d)'%i for i in sorted(samples))+"',crop=iw:%d:0:%d,scale=in_color_matrix=bt709:in_range=tv:out_range=full:flags=spline+accurate_rnd+full_chroma_int,format=rgb24"%(h,spec['matte'])
 ff=sp.Popen(cmd+['-an','-vf',select,'-filter_threads','1','-fps_mode','passthrough','-pix_fmt','rgb24','-f','rawvideo','pipe:1'],stdout=sp.PIPE)
 stats=[]
 overview=Image.new('RGB',(1800,9*170),'#091116')
 try:
  for n,frame in enumerate(sorted(samples)):
   block=ff.stdout.read(w*h*6)
   if len(block)!=w*h*6:raise ValueError('Missing packet '+str(frame))
   dual=np.frombuffer(block,np.uint8).reshape(h,w*2,3)
   for side,p in enumerate(samples[frame]):
    rgb=dual[:,side*w:(side+1)*w,:]
    ref=np.asarray(Image.open(p).convert('RGB')).astype('int16')
    mae=round(float(np.mean(np.abs(rgb-ref))),4)
    stats.append(dict(frame=frame,side=side,image=p.name,rgb_mean_absolute_error=mae))
    if mae>4.5:raise ValueError(str(stats[-1]))
    tab=Image.fromarray(rgb).resize((300,169),Image.Resampling.LANCZOS)
    if n%5 in (0,2,4):overview.paste(tab,((2*((n%5)//2)+side)*300,(n//5)*170))
  assert not ff.stdout.read(1) and ff.wait()==0
 finally:
  if ff.poll() is None:
   ff.terminate()
   ff.wait()
 audio=sp.check_output(cmd+['-vn','-ac','2','-ar','48000','-f','f32le','pipe:1'])
 samples=np.frombuffer(audio,dtype='<f4').reshape(-1,2).astype('float64')
 assert abs(len(samples)-spec['count']*800)<1500 and np.isfinite(samples).all()
 rms=np.sqrt(np.mean(samples*samples,axis=0))
 assert rms.min()>.001
 overview.save(d/'review'/'twin-master.jpg',quality=93)
 summary=dict(samples=stats,maximum_rgb_mae=max(p['rgb_mean_absolute_error'] for p in stats),stereo_rms=rms.tolist(),stereo_peak=np.max(np.abs(samples),axis=0).tolist())
 dump(dest/'decode.json',summary)
 dump(dest/'twin.json',spec)
 print('Master',spec['count'],'frames. Samples',len(stats),'peak RGB MAE',summary['maximum_rgb_mae'],'audio peaks',summary['stereo_peak'])
if __name__=='__main__':verify(Path(sys.argv[1]).resolve())
