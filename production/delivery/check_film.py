"""Decode all frames including B-frames, check the frame order and compare
representative decoded RGB frames with the untouched PNGs. For the trailer,
compare three frames per shot against the corresponding frame in Godot's
AVI plus the same title overlay. The MP4 is never used as its own source.
"""
import csv, json, math, sys, os, subprocess as sp
from pathlib import Path
import numpy as np
from PIL import Image
from collect import FILMS,read
def verify(d,i):
 tag,stem,*_=FILMS[i]
 r=d/'release'
 source=d/'movie'
 path=r/'影片'/(stem+'.mp4')
 name=tag if i else '宣传片'
 meta=r/'核验/录制'/name
 meta.mkdir(parents=True,exist_ok=True)
 probe=json.loads(sp.check_output(['ffprobe','-v','error','-show_entries','stream=codec_type,codec_name,width,height,color_space,color_range,channels,sample_rate,nb_frames,duration,avg_frame_rate','-of','json',str(path)]))
 v,a=probe['streams']
 w,h=v['width'],v['height']
 assert v['color_space']=='bt709' and v['codec_name']=='h264' and a['codec_name']=='aac'
 assert a['channels']==2 and int(a['sample_rate'])==48000
 assert abs(float(v['duration'])-float(a['duration']))<.1
 if i in (1,2,3):assert read(source/tag/'lap.json')['canvas']==str((w,h))
 else:assert (w,h)==(1920,1080)
 scene={}
 if i:
  assert int(v['nb_frames'])==read(source/tag/'lap.json')['count']
  if i<4:
   import csv
   clock=list(csv.DictReader((source/tag/'clock.csv').open()))
  for file in (r/'核验/索引').glob('*.json'):
   for item in read(file):
    if item.get('video')==i:
     frame=int(Path(item['path']).stem.split('-')[-1]) if i<4 else round(item['offset']*60)
     if i<4:assert clock[frame]['step']==str(frame) and abs(float(clock[frame]['wall_us'])/1e6-item['offset'])<.00001
     scene[frame]=item['path']
 else:
  assert int(v['nb_frames'])==5760
  import cv2
  cv2.setNumThreads(1)
  sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'cinema'))
  from type_rally import lettering
  cuts=read(source/'score/edit.json')
  for key,cut in enumerate(cuts):
   n=cut['end']-cut['begin']
   for j in [min(20,n//5),n//2,n-6]:scene[cut['begin']+j]=(cut,key)
  thumb=Image.new('RGB',(4*352,math.ceil(len(cuts)/4)*198),'#13171b')
 order=sorted(scene)
 assert len(order)>0
 # libavutil limits recursive depth in filter expressions.
 def group(array):
  if len(array)<9:return '('+'+'.join('eq(n,%d)'%x for x in array)+')'
  half=len(array)//2
  return '('+group(array[:half])+'+'+group(array[half:])+')'
 select="select='"+group(order)+"',scale=in_color_matrix=bt709:in_range=tv:out_range=full:flags=spline+accurate_rnd+full_chroma_int,format=rgb24"
 pp=sp.Popen(['ffmpeg','-nostdin','-v','error','-xerror','-threads','2','-i',str(path),'-an','-vf',select,'-filter_threads','1','-fps_mode','passthrough','-pix_fmt','rgb24','-f','rawvideo','pipe:1'],stdout=sp.PIPE)
 checks=[]
 prev=None;cam=None
 try:
  for n in order:
   rgb=pp.stdout.read(w*h*3)
   assert len(rgb)==w*h*3,(tag,n,len(rgb))
   decoded=np.frombuffer(rgb,np.uint8).reshape(h,w,3)
   if i:
    orig=np.asarray(Image.open(r/scene[n]).convert('RGB'))
    label=scene[n]
   else:
    item,key=scene[n]
    j=n-item['begin']
    length=item['end']-item['begin']
    label=item['src']+'/'+item['key']+' '+str(item['first']+j)
    if prev!=item['src']:
     if cam is not None:cam.release()
     cam=cv2.VideoCapture(str(source/item['src']/'g.avi'));prev=item['src']
    cam.set(cv2.CAP_PROP_POS_FRAMES,item['first']+j)
    ok,frame=cam.read()
    assert ok
    orig=lettering(frame,item['key'],j,length,n)[:,:,::-1]
    if j==length//2:thumb.paste(Image.fromarray(decoded).resize((352,198),Image.Resampling.LANCZOS),(key%4*352,key//4*198))
   error=np.abs(orig.astype(np.int16)-decoded)
   diff=round(float(np.mean(error)),4)
   checks.append(dict(frame=n,source=label,rgb_mean_absolute_error=diff))
  assert pp.stdout.read(1)==b''
  assert pp.wait()==0
 finally:
  if pp.poll() is None:pp.terminate();pp.wait()
  if cam is not None:cam.release()
 if not i:thumb.save(d/'review/master-film.jpg',quality=95)
 audio=sp.check_output(['ffmpeg','-nostdin','-v','error','-xerror','-i',str(path),'-vn','-ac','2','-ar','48000','-f','f32le','pipe:1'])
 raw=np.frombuffer(audio,dtype='<f4').reshape(-1,2)
 assert np.isfinite(raw).all() and abs(len(raw)/48000-float(a['duration']))<.03
 probe.update(samples=checks,stereo_peak=[round(float(x),6) for x in np.max(np.abs(raw),axis=0)],stereo_rms=[round(float(x),6) for x in np.sqrt(np.mean(raw.astype(float)**2,axis=0))])
 assert min(probe['stereo_rms'])>.001
 (meta/'decode.json').write_text(json.dumps(probe,indent=2,ensure_ascii=False))
 worst=max(checks,key=lambda x:x['rgb_mean_absolute_error'])
 print(tag,'samples',len(checks),'worst',worst,'peaks',probe['stereo_peak'],flush=True)
 assert worst['rgb_mean_absolute_error']<7.5
if __name__=='__main__':
 for idx in sys.argv[2:] or range(9):verify(Path(sys.argv[1]),int(idx))
