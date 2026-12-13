"""Render the actual Godot AVI reels into the 96-second trailer.
Run with the folder containing full-*, set1/2/3 and score/tuned.wav.
Use --board to see the contact sheet without starting the full export.
"""
import argparse,subprocess as sp,json,os,time
from check_capture import audit
from pathlib import Path
import cv2
from PIL import Image,ImageDraw
import numpy as np
from edit import N,FPS,ROOT,PLATE,PLAY,SHOW,timeline,publish,tc
from type_rally import lettering,face
cv2.setNumThreads(1)
def board(folder,cuts,output):
 rows=len(cuts)
 tw,th=368,207
 tile=Image.new('RGB',(3*(tw+4),7*(th+29)),'#0c1215')
 font=face(16,500)
 keys={}
 pages=0
 for k,clip in enumerate(cuts):
  n=clip['end']-clip['begin']
  path=folder/clip['src']/'g.avi'
  cam=cv2.VideoCapture(str(path))
  assert cam.isOpened() and cam.get(cv2.CAP_PROP_FPS)==60
  for m,j in enumerate([5 if k else 26,n//2,n-6 if clip['end']<N else n-48]):
   cam.set(cv2.CAP_PROP_POS_FRAMES,clip['first']+j)
   ok,frame=cam.read()
   assert ok and frame.shape==(1080,1920,3)
   f=clip['begin']+j
   if int(cam.get(cv2.CAP_PROP_POS_FRAMES))!=clip['first']+j+1:raise ValueError('Seek error')
   if k and np.std(frame)<4:raise ValueError(clip)
   lettering(frame,clip['key'],j,n,f)
   mini=cv2.resize(frame,(tw,th),interpolation=cv2.INTER_AREA)
   x,y=m*(tw+4),k%7*(th+29)
   tile.paste(Image.fromarray(mini[:,:,::-1]),(x,y))
   label='%s    %s   %s'%(tc(f),clip['key'],clip['kind'])
   ImageDraw.Draw(tile).text((x+7,y+th),label,fill='#e8eceb',font=font)
   if m==1:cv2.imwrite(str(output/('cut-%02d.jpg'%k)),frame,[cv2.IMWRITE_JPEG_QUALITY,95])
  cam.release()
  if k%7==6 or k+1==len(cuts):
   page=tile.crop((0,0,tile.width,((k%7)+1)*(th+29)))
   page.save(output/('page-%d.jpg'%pages),quality=94)
   pages+=1
   tile.paste('#0c1215',(0,0,tile.width,tile.height))
   print('Storyboard',pages,flush=True)
def render(root,items,dest,wav,crf,preset,threads):
 # Godot records full-range BT.601 MJPEG. OpenCV decodes to full-range
 # BGR. Use a single color conversion into a tagged BT.709 distribution file.
 dest.parent.mkdir(parents=True,exist_ok=True)
 work=dest.with_name(dest.stem+'.partial.mp4')
 assert work!=dest and wav.is_file()
 vf='scale=in_range=full:out_range=tv:out_color_matrix=bt709:flags=spline+accurate_rnd+full_chroma_int,format=yuv420p'
 enc=['ffmpeg','-hide_banner','-nostdin','-loglevel','error','-y','-f','rawvideo','-pixel_format','bgr24','-video_size','1920x1080','-framerate','60','-i','pipe:0','-i',str(wav),'-map','0:v:0','-map','1:a:0','-vf',vf,'-filter_threads','2',
  '-codec:v','libx264','-threads',str(threads),'-preset',preset,'-crf',str(crf),'-g','120','-tag:v','avc1','-profile:v','high','-level:v','4.2',
  '-colorspace','bt709','-color_primaries','bt709','-color_trc','bt709','-color_range','tv','-video_track_timescale','60000','-movie_timescale','60000',
  '-metadata','title=奶团飞车 · 下山见','-metadata','comment=Game, in-game exhibition and promotional camera work rendered in Godot 4.7.2 on Apple M3. See the accompanying cut sheet.',
  '-codec:a','aac','-b:a','320k','-ar','48000','-movflags','+faststart',str(work)]
 start=time.monotonic()
 sample=[]
 proc=sp.Popen(enc,stdin=sp.PIPE)
 last=None
 cap=None
 f=0
 try:
  for i,it in enumerate(items):
   src=it['src']
   if last!=src:
    if cap is not None:cap.release()
    cap=cv2.VideoCapture(str(root/src/'g.avi'))
    assert cap.isOpened() and cap.get(cv2.CAP_PROP_FPS)==FPS
    last=src
   startframe=it['first']
   cap.set(cv2.CAP_PROP_POS_FRAMES,startframe)
   n=it['end']-it['begin']
   assert f==it['begin']
   assert startframe+n<=cap.get(cv2.CAP_PROP_FRAME_COUNT)
   for j in range(n):
    ok,frame=cap.read()
    assert ok and frame.shape==(1080,1920,3),(it,j)
    assert int(cap.get(cv2.CAP_PROP_POS_FRAMES))==startframe+j+1
    frame=lettering(frame,it['key'],j,n,f)
    if j%30==0:
     x=cv2.resize(frame,(240,135),interpolation=cv2.INTER_AREA)
     sample.append([f,round(float(np.mean(x)),3),round(float(np.std(x)),3)])
    proc.stdin.write(memoryview(frame))
    f+=1
   print('%d/%d  %s  %s  %.2f s'%(i+1,len(items),tc(f),it['key'],time.monotonic()-start),flush=True)
  assert f==N
 finally:
  if cap is not None:cap.release()
  proc.stdin.close()
  result=proc.wait()
 if result:raise RuntimeError('Movie encoder failed')
 meta=json.loads(sp.check_output(['ffprobe','-v','error','-show_entries','stream=codec_type,codec_name,nb_frames,width,height,duration,color_space,avg_frame_rate,sample_rate,channels','-of','json',str(work)]))
 v,a=meta['streams']
 assert v['width']==1920 and v['height']==1080 and int(v['nb_frames'])==N
 assert v['avg_frame_rate']=='60/1' and abs(float(v['duration'])-N/FPS)<.002 and v['color_space']=='bt709'
 assert int(a['sample_rate'])==48000 and abs(float(a['duration'])-N/FPS)<.002
 meta.update({'elapsed':time.monotonic()-start,'sample':sample})
 (root/'score'/'film.json').write_text(json.dumps(meta,indent=2))
 print('Film',v,a,flush=True)
 os.replace(work,dest)
if __name__=='__main__':
 ap=argparse.ArgumentParser(description=__doc__)
 ap.add_argument('root',type=Path)
 ap.add_argument('output',type=Path,nargs='?')
 ap.add_argument('--board',action='store_true')
 ap.add_argument('--remix',action='store_true')
 ap.add_argument('--preset',default='medium')
 ap.add_argument('--crf',default=14,type=int)
 ap.add_argument('--threads',default=4,type=int)
 args=ap.parse_args()
 root=args.root
 cuts=timeline(root)
 for tag in sorted({i['src'] for i in cuts}):audit(root/tag,check_samples=not args.board)
 folder=root/'score'
 publish(cuts,folder)
 if args.board:
  (folder/'edit').mkdir(exist_ok=True)
  board(root,cuts,folder/'edit')
 else:
  wav=folder/'master.wav'
  if not wav.is_file() or args.remix:
   from mix import mix
   mix(root,cuts,wav)
  render(root,cuts,args.output or folder/'film.mp4',wav,args.crf,args.preset,args.threads)
