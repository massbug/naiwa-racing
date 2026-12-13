"""Validate a native Godot 4.7.2 Movie Maker AVI before indexing it by frame.
Checks all RIFF chunk sizes, detects repeated image packets in active shots,
verifies PCM length and compares the video with lossless viewport samples.
Never delete a frame or retime an audio packet on a failed take.
"""
from pathlib import Path
import struct,os,json,sys,re
def sources(folder):
 samples={}
 ranges=[]
 if (folder/'director.json').exists():
  data=json.loads((folder/'director.json').read_text())
  for label,shot in data['shots'].items():
   ranges.append((shot['first'],shot['first']+shot['count']))
   for t in (0,shot['count']//2,shot['count']-1):
    samples[shot['first']+t]=folder/('%s-%04d.png'%(label,t))
 elif (folder/'lap.json').exists():
  data=json.loads((folder/'lap.json').read_text())
  ranges.append((data['first'],1+data['last']))
  for n,f,*_ in data.get('stills',data.get('images',[])):
   samples[n+data['first']]=folder/f
 else:raise ValueError('Take has no timing sheet')
 return ranges,samples
def audit(folder,check_samples=True):
 movie=folder/'g.avi'
 log=(folder/'console.log').read_text()
 if any(w in log for w in ['SCRIPT ERROR','SHADER ERROR','ERROR:']):raise ValueError('Engine reported errors')
 n=re.search(r'(\d+) frames at 60 FPS',log)
 ranges,samples=sources(folder)
 with movie.open('rb') as f:
  def chunk(pos,count):
   b=os.pread(f.fileno(),count,pos)
   assert len(b)==count,(pos,count)
   return b
  head=chunk(0,332)
  if head[:4]!=b'RIFF' or head[8:12]!=b'AVI ' or head[328:332]!=b'movi':raise ValueError('Not the expected Godot MJPEG format')
  expected=struct.unpack_from('<I',head,48)[0]
  at=332
  video=[]
  audio=[]
  while True:
   tag,size=struct.unpack('<4sI',chunk(at,8))
   if tag==b'idx1':break
   if tag==b'00db':video.append((at+8,size))
   elif tag==b'01wb':audio.append(size)
   else:raise ValueError((tag,at))
   at+=8+size+(size%2)
  assert len(video)==len(audio)==expected and all(i==3200 for i in audio)
  if n and int(n[1])!=expected:
   raise RuntimeError(f'{folder.name}: AVI reports {expected} frames but the engine drew {n[1]}. Retake in isolation.')
  for a,b in ranges:
   assert 0<=a<b<=len(video)
   for k in range(a+1,b):
    if video[k][1]==video[k-1][1] and chunk(*video[k])==chunk(*video[k-1]):
     raise RuntimeError(f'{folder.name}: repeated active packet at {k}')
  errors={}
  if check_samples and samples:
   import cv2, numpy as np
   cv2.setNumThreads(1)
   for frame,ref in sorted(samples.items()):
    x=cv2.imdecode(np.frombuffer(chunk(*video[frame]),np.uint8),cv2.IMREAD_COLOR)
    y=cv2.imread(str(ref),cv2.IMREAD_COLOR)
    assert x is not None and y is not None and x.shape==y.shape
    error=cv2.mean(cv2.absdiff(x,y))[:3]
    errors[ref.name]=round(sum(error)/3,4)
    if errors[ref.name]>3.:
     raise ValueError('Frame mismatch in %s, mean absolute error %.2f'%(ref,errors[ref.name]))
  stats={'frames_on_disk':len(video),'active':sum(b-a for a,b in ranges),'sample_count':len(errors),'image_errors':errors,'audio_samples':sum(audio)//4,'video_bytes':movie.stat().st_size}
  print(folder.name,'frames',len(video),'PCM',stats['audio_samples'],'validated PNGs',len(errors),'max mean pixel error',max(errors.values(),default=None),flush=True)
  if check_samples:(folder/'capture-check.json').write_text(json.dumps(stats,indent=2)+'\n')
  return stats
if __name__=='__main__':
 for key in sys.argv[1:]:
  audit(Path(key))
