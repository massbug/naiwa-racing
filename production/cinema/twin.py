"""Lock each before/after frame pair in one picture, avoiding drift on seek.
Two 1920 by 1080 game frames are stacked horizontally at native scale.
The title strip occupies its own 96 new pixels above the two active views.
"""
from pathlib import Path
import argparse, csv, json, subprocess as sp
from PIL import Image
from type_rally import letters,slash,INK,GOLD,FOG
from check_capture import audit
from encode import probe
import numpy as np

NAMES=dict(grid='五车正面阵容',boat='奶粉与海盗船',road='雪岭追车与飞跃',forest='雾林驾驶舱',out3='豆奶与水球车',out4='奶蛋与轮椅',out1='奶粉与木船',out0='奶鼠与铁罐车',out2='奶蛙与购物车')
def label(key):
 return '游戏内演示' if key in ('grid','boat') else '退赛专项' if key.startswith('out') else '驾驶回放'
def title(n,key,file):
 im=Image.new('RGBA',(3840,96),'#121719')
 for x,col,version in ((0,FOG,'升级前'),(1920,GOLD,'升级后')):
  slash(im,x+42,69,col,10,44)
  slash(im,x+62,69,col,6,44)
  letters(im,x+116,67,version,49,col,4,900,.1)
  letters(im,x+941,64,NAMES[key],48,INK,2,900,.09,True)
  letters(im,x+1632,63,label(key),34,FOG,2,500,0,True)
  letters(im,x+1823,64,'%02d'%n,40,col,3,0,.08,True)
 im.convert('RGB').save(file)
def read(p):return json.loads(p.read_text())
def record(p,info):
 p.write_text(json.dumps(info,ensure_ascii=False,indent=2)+'\n')
def validate(folder):
 audit(folder)
 info=read(folder/'lap.json')
 assert info['renderer']=='metal' and info['canvas']=='(1920, 1080)' and info['setting']==0
 assert info['position_delta_m']==0 and info['fov_delta_deg']==0
 with (folder/'frame.csv').open() as f:rows=list(csv.DictReader(f))
 assert len(rows)==info['count']
 for i,row in enumerate(rows):
  assert int(row['frame'])==info['first']+i and int(row['index'])==i and float(row['scale'])==1.
 return info,rows
def render(old,new,out,preset='medium',crf=14,verify_only=False):
 before,a=validate(old)
 after,b=validate(new)
 assert not before['current'] and after['current']
 assert before['clips']==after['clips'] and len(a)==len(b)
 # A transform assigned to Camera3D is re-orthogonalised by the engine.
 # Compare only the nine basis coefficients within a float32 unit; the
 # simulation values, position, FOV, near plane and times stay exact.
 basis={'xx','xy','xz','yx','yy','yz','zx','zy','zz'}
 max_basis=0.
 for i,(x,y) in enumerate(zip(a,b)):
  for k,v in x.items():
   if k in basis:
    delta=abs(float(y[k])-float(v))
    assert delta <= float(np.finfo(np.float32).eps)+1.e-14,(i,k,v,y[k])
    max_basis=max(max_basis,delta)
   elif k!='frame':assert y[k]==v,(i,k,v,y[k])
 out.parent.mkdir(exist_ok=True,parents=True)
 timeline=[]
 selected=[]
 t=0
 meta=[';FFMETADATA1','title=奶团飞车 · 动态同机位对照','comment=Godot Movie Maker. Fixed 60 Hz camera comparison. New version audio.']
 title_files=[]
 for i,(key,start,count) in enumerate(after['clips'],1):
  titlepath=new/('label-%02d.png'%i)
  title(i,key,titlepath)
  title_files.append((titlepath,count))
  meta.extend(['[CHAPTER]','TIMEBASE=1/60',f'START={t}',f'END={t+count}','title='+NAMES[key]])
  clip=dict(key=key,name=NAMES[key],type=label(key),start=t,count=count,source=start,before=before['first']+start,after=after['first']+start,driver=int(b[start]['driver']))
  timeline.append(clip)
  for j in range(start,start+count):selected.append({'output':t+j-start,**b[j]})
  t+=count
 assert len(selected)==t and t==2808
 for segment in ('road','forest'):
  assert any(q['segment']==segment and int(q['air']) for q in selected)
 with (new/'matched.csv').open('w',encoding='utf-8',newline='') as f:
  writer=csv.DictWriter(f,fieldnames=list(selected[0]))
  writer.writeheader()
  writer.writerows(selected)
 chapters=new/'cuts.ffmetadata'
 chapters.write_text('\n'.join(meta)+'\n')
 cmd=['ffmpeg','-hide_banner','-nostdin','-y','-loglevel','error','-stats']
 for folder in (old,new):cmd+=['-threads','3','-i',str(folder/'g.avi')]
 cmd+=['-f','ffmetadata','-i',str(chapters)]
 filters=[]
 for i,(p,n) in enumerate(title_files):
  cmd+=['-threads','1','-i',str(p)]
  filters.append(f'[{i+3}:v]scale=in_range=full:out_range=tv:out_color_matrix=bt709,format=yuv420p,loop=loop={n-1}:size=1:start=0,settb=1/60,setpts=N,setsar=1[t{i}]')
 filters.append(''.join('[t%d]'%i for i in range(len(title_files)))+f'concat=n={len(title_files)}:v=1:a=0,settb=1/60,setpts=N[header]')
 for ix,name in enumerate(('before','after')):
  keep='+'.join('between(n,%d,%d)'%(q[name],q[name]+q['count']-1) for q in timeline)
  filters.append(f"[{ix}:v]select='{keep}',settb=1/60,setpts=N,scale=in_color_matrix=bt601:out_color_matrix=bt709:in_range=full:out_range=tv:flags=spline+accurate_rnd+full_chroma_int,format=yuv420p,setsar=1[{name}]")
 filters.extend(['[before][after]hstack=inputs=2:shortest=1[dual]','[header][dual]vstack=inputs=2:shortest=1,settb=1/60,setpts=N[image]'])
 filters.append('[1:a]asplit='+str(len(timeline))+''.join('[pcm%d]'%i for i in range(len(timeline))))
 for i,q in enumerate(timeline):
  off=q['after']*800
  length=q['count']*800
  filters.append(f'[pcm{i}]atrim=start_sample={off}:end_sample={off+length},asetpts=PTS-STARTPTS,afade=t=in:ss=0:ns=960,afade=t=out:ss={length-960}:ns=960[mix{i}]')
 filters.append(''.join('[mix%d]'%i for i in range(len(timeline)))+f'concat=n={len(timeline)}:v=0:a=1[mix]')
 cmd+=['-filter_complex_threads','3','-filter_complex',';'.join(filters),'-map','[image]','-map','[mix]','-map_metadata','2','-map_chapters','2','-r:v','60','-fps_mode:v','cfr','-enc_time_base:v','1:60',
       '-c:v','libx264','-threads','6','-preset',preset,'-crf',str(crf),'-pix_fmt','yuv420p','-g','60','-force_key_frames',','.join(str(z['start']/60) for z in timeline),'-tag:v','avc1',
       '-colorspace','bt709','-color_primaries','bt709','-color_trc','bt709','-color_range','tv','-video_track_timescale','60000','-movie_timescale','60000',
       '-c:a','aac','-b:a','256k','-ar','48000','-movflags','+faststart',str(out)]
 if not verify_only:sp.run(cmd,check=True)
 details,pts=probe(out)
 assert len(pts)==t,(len(pts),t)
 assert details['width']==3840 and details['height']==1176
 error=float(np.max(np.abs(pts-np.arange(t)/60.)))
 assert error<.00001
 media=json.loads(sp.check_output(['ffprobe','-loglevel','error','-show_chapters','-show_entries','stream=codec_name,channels,sample_rate,duration','-of','json',str(out)]))
 assert len(media['chapters'])==len(timeline)
 for c,q in zip(media['chapters'],timeline):assert abs(float(c['start_time'])-q['start']/60.)<.00101
 audio=media['streams'][1]
 assert audio['channels']==2 and int(audio['sample_rate'])==48000 and abs(float(audio['duration'])-t/60.)<.05
 result=dict(path='影片/'+out.name,source_count=len(a),count=t,height=1080,width=1920,matte=96,fps=60,timeline=timeline,pts_error_ms=round(1000.*error,6),video=details,audio=audio)
 result['max_basis_coefficient_delta']=max_basis
 record(new/'twin.json',result)
 print('Matched %d/%d cameras, %d frames on screen, max clock error %.6f ms.'%(len(a),len(b),t,error*1000))
if __name__=='__main__':
 parser=argparse.ArgumentParser(description=__doc__)
 for arg in ['old','new','out']:parser.add_argument(arg,type=Path)
 parser.add_argument('--verify-only',action='store_true',help='Validate a losslessly remuxed master against both unchanged captures')
 parser.add_argument('--preset',default='medium')
 parser.add_argument('--crf',type=int,default=14)
 render(**vars(parser.parse_args()))
