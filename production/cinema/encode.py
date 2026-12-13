"""Encode an uncut Godot run in BT.709, retaining per-draw wall-clock timestamps.
A fixed-rate producer and a real-time producer have deliberately separate paths.
No interpolation, duplicate stills, overlays, LUTs, recuts or tempo retiming.
"""
import argparse,csv,json,subprocess as sp
from pathlib import Path
import numpy as np

def frames(path):
 return list(csv.DictReader(path.open(encoding='utf8')))
def probe(path):
 cmd=['ffprobe','-v','error','-select_streams','v:0','-show_entries',
 'stream=width,height,avg_frame_rate,nb_frames,time_base,duration:frame=best_effort_timestamp_time','-of','json',str(path)]
 out=json.loads(sp.check_output(cmd))
 stream=out['streams'][0]
 pts=np.array([float(i['best_effort_timestamp_time']) for i in out['frames']])
 return stream,pts

def encode(folder,output,profile='fast',crf=15,frequency=60000):
 info=json.loads((folder/'lap.json').read_text())
 real='writer' in info
 trace=frames(folder/'frame.csv')
 assert len(trace)==info['count']
 print('source',info['take'],info['canvas'],info['state'],info['device'],info['count'],flush=True)
 get=['ffmpeg','-hide_banner','-nostdin','-y','-loglevel','error']
 conv='scale=in_color_matrix=bt601:out_color_matrix=bt709:in_range=full:out_range=tv:flags=spline+accurate_rnd+full_chroma_int,format=yuv420p'
 if real:
  # The first presentation can follow the start of CoreAudio by a few ms.
  # Use the hardware clock recorded with each *actual* viewport frame.
  w=info['writer']
  fmt=w.get('codec','jpg')
  assert fmt in ('pam','jpg')
  if fmt=='pam':conv='scale=in_range=full:out_range=tv:out_color_matrix=bt709:flags=spline+accurate_rnd+full_chroma_int,format=yuv420p'
  log=frames(folder/'clock.csv')
  log.sort(key=lambda x:int(x['wall_us']))
  assert not w.get('dropped',0) and w['accepted']==w['saved']==w['completed']
  if w.get('period',0)==0:assert [int(r['step']) for r in log]==list(range(info['count']))
  stamps=np.array([int(i['wall_us']) for i in log],dtype=np.int64)
  assert np.all(np.diff(stamps)>0) and len(log)==w['saved']
  lines=['ffconcat version 1.0']
  for i,t in enumerate(log):
   dt=(int(stamps[i+1])-int(stamps[i])) if i<len(log)-1 else max(10,w['elapsed_us']-int(stamps[i]))
   jpg=t['image']+'.'+fmt
   assert (folder/jpg).is_file() and jpg.startswith('w') and jpg[1:-4].isdecimal()
   lines+=['file '+jpg,'option framerate '+str(frequency),'duration %.6f'%(dt/1e6)]
  (folder/'play.ffconcat').write_text('\n'.join(lines)+'\n')
  get+=['-f','concat','-safe','0','-i',str(folder/'play.ffconcat'),'-i',str(folder/'clock.wav')]
  get+=['-map','0:v:0','-map','1:a:0','-vf',conv+',setpts=PTS+%.6f/TB'%(stamps[0]/1.e6),'-fps_mode:v','passthrough','-enc_time_base:v','1:%d'%frequency]
  description='Real-time game capture with the original frame timestamps and CoreAudio mix'
  target=stamps/1.e6
 else:
  count=info['count']
  start=info['first']
  assert start+count-1==info['last']
  if (folder/'g.avi').exists():
   from check_capture import audit
   audit(folder)
   get+=['-i',str(folder/'g.avi'),'-map','0:v:0','-map','0:a:0']
   conv='trim=start_frame=%d:end_frame=%d,setpts=PTS-STARTPTS,'%(start,start+count)+conv
  else:
   get+=['-framerate','60','-start_number',str(start),'-i',str(folder/'g%08d.png'),'-i',str(folder/'g.wav'),'-map','0:v:0','-map','1:a:0']
   conv='trim=end_frame=%d,scale=in_range=full:out_range=tv:out_color_matrix=bt709:flags=spline+accurate_rnd+full_chroma_int,format=yuv420p'%count
  get+=['-vf',conv,'-af','atrim=start=%.8f:end=%.8f,asetpts=PTS-STARTPTS'%(start/60,(start+count)/60),'-fps_mode:v','passthrough']
  description=('Controlled in-engine retirement test' if info['take']=='incident' else 'In-game V key exhibition' if info['take']=='reel' else 'Standard race with automated control input')+', Godot Movie Maker at 60 fixed steps per second, original mix'
  target=np.arange(count)/60.
 output.parent.mkdir(parents=True,exist_ok=True)
 get+=['-vcodec','libx264','-threads','4','-preset',profile,'-crf',str(crf),'-pix_fmt','yuv420p','-g','120','-tag:v','avc1',
       '-colorspace','bt709','-color_primaries','bt709','-color_trc','bt709','-color_range','tv','-video_track_timescale',str(frequency),'-movie_timescale',str(frequency),'-metadata','comment='+description,'-c:a','aac','-b:a','256k','-ar','48000','-movflags','+faststart',str(output)]
 sp.run(get,check=True)
 details,pts=probe(output)
 assert len(pts)==len(target),(len(pts),len(target))
 error=np.max(np.abs(pts-target))
 assert error<.002,(error,pts[:6],target[:6])
 audio=sp.check_output(['ffprobe','-v','error','-select_streams','a:0','-show_entries','stream=duration','-of','csv=p=0',str(output)])
 duration=float(audio.strip())
 assert abs(duration-target[-1])<.13,(duration,target[-1])
 stats={"source":info["take"],"method":description,"video":details,"audio_duration":duration,"time_error_ms":round(error*1000.,5),"images":len(target)}
 print(stats,flush=True)
 (folder/'encode.json').write_text(json.dumps(stats,indent=2))
 return stats

if __name__=='__main__':
 parser=argparse.ArgumentParser(description=__doc__)
 parser.add_argument('run',type=Path)
 parser.add_argument('output',type=Path)
 parser.add_argument('--preset',default='fast')
 parser.add_argument('--crf',default=15,type=int)
 args=parser.parse_args()
 encode(args.run,args.output,args.preset,args.crf)
