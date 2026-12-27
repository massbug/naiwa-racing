"""Build the self-contained HTML index for the user's local delivery folder."""
from collect import *
from profiles import profiles
from frame_guide import guide

def asset(root, name):
 # Previously signed deliveries keep their original filenames and checksums.
 current = root / name
 if current.is_file() or '奶家国度' not in name:
  return current
 legacy = {'影片/00-奶家国度.mp4':'影片/00-奶蛙飞车-下山见.mp4',
           '影片/配乐-奶家国度.wav':'影片/配乐-下山见.wav'}
 previous = root / legacy.get(name, name.replace('奶家国度','奶蛙飞车'))
 return previous if previous.is_file() else current

def verify_installers(root):
 releases=[]
 for product,relative in [('m3','奶家国度-macOS26-M3'),('universal','工程/奶家国度-macOS通用')]:
  report=read(root/'核验'/'签名'/(product+'.json'))
  assert report['repository']=='massbug/naiwa-racing' and report['product']==product
  assert report['notarization']=='Accepted' and report['notarization_id']
  assert asset(root,relative+'.zip').is_file()
  digest=hashlib.sha256()
  with asset(root,relative+'.dmg').open('rb') as f:
   for block in iter(lambda:f.read(1024*1024),b''):digest.update(block)
  assert digest.hexdigest()==report['sha256'],relative
  releases.append(report)
 for key in ['source_sha','game_sha256','workflow','team_id','signing_certificate_sha1']:
  assert releases[0][key]==releases[1][key],key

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
  file=asset(r,'影片/'+filename+'.mp4')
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
 response_file=r/'核验'/'启动与切换'/'summary.json'
 response=read(response_file) if response_file.exists() else []
 for run in response:
  assert (r/run['audio']).is_file() and (r/run['raw']).is_file()
 reports=profiles(r,preview)
 stats=reports[0]['stats'] if reports else []
 twinpath=r/'核验'/'录制'/'动态对照'/'twin.json'
 twin=read(twinpath) if twinpath.is_file() else None
 if not preview:
  verify_installers(r)
  assert len(reports)==3 and len(response)==3
  assert twin and (r/twin['path']).is_file()
  assert len(twin['timeline'])==9 and sum(c['count'] for c in twin['timeline'])==twin['count']
 doc=dict(pairs=read(index/'同机位.json'),stills=stills,movies=movies,reports=reports,twin=twin,response=response)
 if not preview:
  for v in ['工程/奶家国度-Godot源码.zip','工程/奶家国度-Godot快速导入.zip','建模/奶家国度-Blender工坊.zip','影片/镜头表.md','工程/地貌与路面制作素材.zip','开始这里.md','性能与验收.md',reports[0]['link']]:assert asset(r,v).is_file(),v
 html=(HERE/'index.html').read_text()
 for href in re.findall(r'href="([^"]*奶家国度[^"]*)"',html):
  source=asset(r,href).relative_to(r).as_posix()
  html=html.replace('href="'+href+'"','href="'+source+'"')
 html=html.replace('/*DATA*/{}',json.dumps(doc,ensure_ascii=False,separators=(',',':')))
 (dest/'index.html').write_text(html)
 print('A/B',len(doc['pairs']),'gallery',sum(map(len,stills.values())),'movies',len(movies),'profiles',len(stats),'preview',preview)
if __name__=='__main__':
 publish(Path(sys.argv[1]).resolve(),'--preview' in sys.argv)
