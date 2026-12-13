"""Build the self-contained HTML index for the user's local delivery folder."""
from collect import *
from profiles import profiles
from frame_guide import guide
def publish(d,preview):
 r=d/'release'
 if preview:
  dest=d/'review'/'site'
  dest.mkdir(parents=True,exist_ok=True)
  for k in ['浏览图','影片','截图','核验','工程','建模','旧版网页']:
   if not (dest/k).is_symlink() and (r/k).exists():(dest/k).symlink_to(r/k,target_is_directory=True)
 else:dest=r
 cp(HERE/'gallery.js',r/'浏览图'/'gallery.js')
 for name in ['ApexDisplay.ttf','crest.svg']:cp(PROJECT/'ui'/name,r/'浏览图'/name)
 index=r/'核验'/'索引'
 stills={}
 for key in ['实时驾驶','极致画质','游戏内演示','宣传专用','退赛专项','界面']:
  p=index/(key+'.json')
  if preview and not p.is_file():continue
  stills[key]=read(p)
 movies=[]
 for n,(tag,filename,title,mode,desc,image) in enumerate(FILMS):
  file=r/'影片'/(filename+'.mp4')
  if preview and n and not (d/'movie'/tag/'encode.json').is_file():
   continue
  if image.startswith('@'):
   key=next((v['path'] for v in stills.get('实时驾驶',[]) if v['video']==n and v['caption']==image[1:]),None)
   if preview and not key:continue
   assert key,(title,image)
   poster=r/key
  else:poster=r/'截图'/(image+'.png')
  if not file.is_file() and preview:continue
  assert poster.is_file() and file.is_file(),(poster,file)
  src='影片/'+file.name
  info=json.loads(sp.check_output(['ffprobe','-loglevel','error','-show_entries','stream=codec_type,width,height,nb_frames,codec_name,sample_rate,duration,channels','-of','json',str(file)]))
  v,a=info['streams']
  assert v['codec_name']=='h264' and a['codec_name']=='aac' and a['sample_rate']=='48000'
  assert abs(float(v['duration'])-float(a['duration']))<.12
  w,h=v['width'],v['height']
  dim=f'{w} × {h} · '+('实时时间戳' if n in (1,2,3) else '60p')
  if not preview:
   if n==0:assert int(v['nb_frames'])==5760
   else:
    x=d/'movie'/tag
    assert int(v['nb_frames'])==read(x/'encode.json')['images']==read(x/'lap.json')['count']
    if n<4:assert read(x/'lap.json')['writer']['dropped']==0
    else:assert (x/'capture-check.json').is_file()
  track=guide(d/'movie',tag,n,int(v['nb_frames']))
  movies.append(dict(id=n,name=title,type=mode,desc=desc,format=dim,path=src,seconds=float(v['duration']),poster=thumb(poster,r,'screen-'+str(n),1620),image=thumb(poster,r,'movie-'+str(n),336),guide=track))
 reports=profiles(r,preview)
 stats=reports[0]['stats'] if reports else []
 twinpath=r/'核验'/'录制'/'动态对照'/'twin.json'
 twin=read(twinpath) if twinpath.is_file() else None
 if not preview:
  assert twin and (r/twin['path']).is_file()
  assert len(twin['timeline'])==9 and sum(c['count'] for c in twin['timeline'])==twin['count']
 doc=dict(pairs=read(index/'同机位.json'),stills=stills,movies=movies,reports=reports,twin=twin)
 if not preview:
  for v in ['奶团飞车-macOS26-M3.zip','工程/奶团飞车-Godot源码.zip','建模/奶团飞车-Blender工坊.zip','影片/镜头表.md','工程/地貌与路面制作素材.zip','工程/奶团飞车-macOS通用.zip','性能与验收.md','核验/性能/默认窗口/statistics.json']:assert (r/v).is_file(),v
 html=(HERE/'index.html').read_text().replace('/*DATA*/{}',json.dumps(doc,ensure_ascii=False,separators=(',',':')))
 (dest/'index.html').write_text(html)
 print('A/B',len(doc['pairs']),'gallery',sum(map(len,stills.values())),'movies',len(movies),'profiles',len(stats),'preview',preview)
if __name__=='__main__':
 publish(Path(sys.argv[1]).resolve(),'--preview' in sys.argv)
