"""Collect the untouched captures, trace files and lightweight contact thumbnails.
Paths in the release are relative and the gallery works with file://, offline.
This is an authoring script, not a game dependency. Requires Pillow.
"""
from pathlib import Path
import csv,hashlib,sys,json,shutil,struct,os,subprocess as sp,re
from PIL import Image
from frame_guide import shown_view
PROJECT=Path(__file__).resolve().parents[2]
HERE=Path(__file__).resolve().parent
FILMS=[
 ('score','00-奶团飞车-下山见','下山见','完整宣传片','比赛、V 键演示和宣传机位剪辑。配乐和字卡在剪辑时加入。','宣传专用/home-0195'),
 ('rush-snow','01-实时驾驶-雪岭公路-奶粉','雪岭公路 · 奶粉','实时驾驶','高画质五车竞速。保留每帧显示间隔、游戏原声与完整 HUD。','@飞越雪岭'),
 ('rush-forest','02-实时驾驶-雾林速降-奶鼠','雾林速降 · 奶鼠','实时驾驶','高画质单人计时。发车后切入驾驶舱，跑完全程九次飞跃。','@落地回弹'),
 ('rush-gate','03-实时驾驶-四视角隧道-奶蛋','四视角 · 奶蛋','实时驾驶','高画质五车竞速。轮椅带着速度通过右侧近道，途中切换四种视角。','@隧道驾驶舱'),
 ('full-reel','04-游戏内演示-九段赛况','九段赛况','游戏内演示','从选车页按 V 可观看。录制时隐藏演示栏，原速连续输出。','游戏内演示/reel-00437'),
 ('full-regatta','05-极致画质回放-雪岭五人赛','雪岭五人赛','固定步长','保留驾驶界面，极致画质，完整追车录像。','极致画质/regatta-02334'),
 ('full-descent','06-极致画质回放-雾林第一人称','雾林第一人称','固定步长','保留驾驶界面，极致画质，第一人称单人计时。','极致画质/descent-01537'),
 ('full-switchback','07-极致画质回放-四视角隧道','四视角与隧道','固定步长','保留驾驶界面，极致画质，轮椅过弯与隧道分岔。','极致画质/switchback-02688'),
 ('incident','08-专项测试-五车退赛','五车退赛','受控测试','在指定位置逐车触发退赛。沿用游戏内结算镜头，展示五组不同的破损和落地。','退赛专项/case-0-108')
]
# Closest gameplay states in a fresh wall-clock recording. The clock CSV
# sets the exact presentation time, never a nominal video frame rate.
# Each tuple contains station, camera, airborne state and label.
LIVE={
 'rush-snow':[
  ('grid', 0, 0, '发车倒计时'),
  (10.04, 0, 0, '起跑车群'),
  (97.38, 0, 0, '追车入山'),
  (218.26, 0, 1, '飞越雪岭'),
  (333.88, 0, 0, '瀑布弯'),
  (686.38, 0, 0, '林间加速'),
  (1408.38, 0, 1, '跃出跳台'),
  (2243.02, 0, 1, '最后的飞跃'),
  ('result', 0, 0, '雪岭结算'),
 ],
 'rush-forest':[
  (58.16, 2, 0, '林地入口'),
  (218.45, 2, 0, '落地回弹'),
  (338.22, 2, 0, '穿过木桥'),
  (411.92, 2, 1, '林间起跳'),
  (631.06, 2, 1, '树影下的驾驶舱'),
  (1054.95, 2, 0, '溪谷过桥'),
  (1192.14, 2, 1, '林中腾空'),
  (1551.08, 2, 0, '穿越林线'),
  (2246.31, 2, 1, '末段下坡'),
 ],
 'rush-gate':[
  (159.97, 3, 0, '侧前方跟车'),
  (323.59, 1, 0, '贴地掠过瀑布'),
  (513.61, 2, 0, '轮椅驾驶舱'),
  (1206.34, 0, 0, '追车过弯'),
  (1628.38, 0, 0, '隧道入口'),
  (1663.21, 0, 0, '冲开路障'),
  (1703.25, 0, 0, '穿过岩廊'),
  (1849.04, 2, 0, '隧道驾驶舱'),
  (2092.66, 2, 0, '出口亮部'),
  (2288.84, 1, 0, '冲刺直道'),
 ],
}
PAIR_LIST=[
 ('grove','雾林驾驶舱','驾驶','驾驶舱边缘、手部材质、树冠下的散射光和泥地车辙。'),
 ('pass','雪岭追车','驾驶','山坡和远山的层次、云杉、车身接触阴影与护栏。'),
 ('grid','五车正面阵容','演示','五位车手、各自的轮胎和车架，以及起跑线后的坡地。'),
 ('boat','奶粉与木船','演示','船壳的拼板、压条、绳索、铆钉和眼部高光。'),
 ('turn','高速入弯','驾驶','弯心、山谷纵深、车道标线和瀑布。'),
 ('peak','跳台腾空','驾驶','车辆离地后的投影、落点和路肩。'),
 ('splinters','木船爆炸','演示','触发后约 0.23 秒。火球、冲散的木板与扬尘。'),
 ('charred','奶粉坐在残骸中','演示','触发后约 2.73 秒。表情、熏黑范围、脱落的舷板和车轮。'),
 ('mouse-out','奶鼠被甩出','演示','触发后约 0.44 秒。铁罐分离与角色的抛出轨迹。'),
 ('entry','林道前视','驾驶','近处手臂、仪表可读性和雾中的路线。'),
 ('bank','桥面侧倾','驾驶','林道向桥面过渡，观察扶手、木板和驾驶姿态。'),
 ('puddle','出桥下坡','驾驶','肩部的草叶、林下泥面与明暗交界。'),
 ('mist','雾中弯心','驾驶','看清林下远端轮廓，同时保留前景暗部信息。'),
 ('chase','起跑直道','驾驶','木船后舱、对手车架、树线和山峰。'),
 ('sweep','山腰掠过','驾驶','路侧信号、排水和道路边缘。'),
 ('jump','驶离坡顶','驾驶','跳台结构和第一段空中轨迹。'),
 ('cockpit-road','木船驾驶舱','驾驶','驾驶舱的木纹、方向盘与地表切换。'),
 ('smoke','余烟与木板','演示','触发后约 1.07 秒。烟层散开，碎片落在路面。'),
 ('mouse','铁罐追逐','演示','罐体反射、压纹、板簧及手部姿势。'),
 ('basket','购物车特写','演示','金属网、货物和万向轮。'),
 ('bubbles','水球散开','演示','载具破损时不同形状的球皮、水雾和零件。'),
 ('egg','轮椅冲线','演示','最后一段演示中的角色姿态和金属轮圈。'),
 ('gate','岩廊路障','演示','隧道内的灯光、反射与接地。'),
 ('road147','公路山口','定点','固定里程摆车，查看路肩和雪线。'),
 ('road327','瀑布前','定点','固定里程摆车，查看层岩和山壁融雪。'),
 ('pine313','林中木桥','定点','固定里程摆车，查看桥面和两岸树林。'),
 ('tunnel1694','隧道内壁','定点','固定里程摆车，对比内壁与灯具。'),
 ('pine1414','林地深处','定点','固定里程摆车，查看地面遮蔽与树根。'),
]
NAMES=['奶鼠','奶粉','奶蛙','豆奶','奶蛋']
def read(path):return json.loads(path.read_text())
def dump(path,doc):
 path.parent.mkdir(parents=True,exist_ok=True)
 path.write_text(json.dumps(doc,indent=2,ensure_ascii=False)+'\n')
def cp(src,dst):
 if not src.is_file():raise FileNotFoundError(src)
 dst.parent.mkdir(parents=True,exist_ok=True)
 if not dst.is_file() or src.stat().st_size!=dst.stat().st_size or src.stat().st_mtime_ns>dst.stat().st_mtime_ns:
  shutil.copy2(src,dst)
 return dst
def filehash(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def pam(src,dst):
 data=src.read_bytes()
 hdr,body=data.split(b'ENDHDR\n',1)
 match=re.fullmatch(rb'P7\nWIDTH (\d+)\nHEIGHT (\d+)\nDEPTH 4\nMAXVAL 255\nTUPLTYPE RGB_ALPHA\n',hdr)
 assert match,src
 w,h=map(int,match.groups())
 assert len(body)==w*h*4 and w>0 and h>0
 rgb=Image.frombytes('RGBA',(w,h),body).convert('RGB')
 dst.parent.mkdir(parents=True,exist_ok=True)
 if dst.is_file():
  assert rgb.tobytes()==Image.open(dst).convert('RGB').tobytes(),dst
 else:rgb.save(dst,compress_level=4)
def trace(root,folder,tag):
 d=root/tag
 records=list(csv.DictReader((d/'frame.csv').open()))
 meta=read(d/'lap.json')
 out=folder/tag
 out.mkdir(parents=True,exist_ok=True)
 meta.pop('movie',None)
 assert meta['count']==len(records)
 dump(out/'lap.json',meta)
 for name in ['frame.csv','clock.csv','capture-check.json','encode.json']:
  if (d/name).is_file():cp(d/name,out/name)
 return records
def thumb(path,folder,stem,width=532):
 dest=folder/'浏览图'/(stem+'.jpg')
 if not dest.is_file() or dest.stat().st_mtime<path.stat().st_mtime:
  dest.parent.mkdir(parents=True,exist_ok=True)
  im=Image.open(path).convert('RGB')
  im.thumbnail((width,round(width*9/16)),Image.Resampling.LANCZOS)
  im.save(dest,quality=87,optimize=True)
 return str(dest.relative_to(folder))
def add(log,r,img,caption,vid=None,offset=None,meta=None):
 p=str(img.relative_to(r))
 item={'path':p,'caption':caption,'image':thumb(img,r,img.stem,604),'category':img.parent.name,'video':vid,'offset':offset}
 if meta:
  item.update({'distance':round(float(meta['s']),2),'speed':round(3.6*float(meta['v'])),'air':meta['air']=='1','cam':shown_view(meta,vid)})
 log.append(item)
def live(d,r):
 x=d/'movie'
 log=[]
 for vid,(tag,items) in enumerate(LIVE.items(),1):
  rows=trace(x,r/'核验'/'录制',tag)
  clock=list(csv.DictReader((x/tag/'clock.csv').open()))
  assert len(rows)==len(clock)
  assert all(int(frame['step'])==n for n,frame in enumerate(clock))
  for station,cam,air,name in items:
   if station=='grid':
    i=min(range(len(clock)),key=lambda n:abs(int(clock[n]['wall_us'])-1_015_000))
   elif station=='result':
    i=len(clock)-1-55
    assert rows[i]['state']=='results',tag
   else:
    good=[j for j,z in enumerate(rows) if z['state']=='race' and int(z['camera_or_clip'])==cam and int(z['air'])==air]
    i=min(good,key=lambda n:abs(float(rows[n]['s'])-station))
    assert abs(float(rows[i]['s'])-station)<5.,(tag,station,rows[i]['s'])
   image=clock[i]['image']
   assert int(clock[i]['step'])==i
   src=x/tag/(image+'.pam')
   png=r/'截图'/'实时驾驶'/('%s-%06d.png'%(tag,i))
   if src.is_file():pam(src,png)
   assert png.is_file()
   add(log,r,png,name,vid,int(clock[i]['wall_us'])/1.e6,rows[i])
 dump(r/'核验'/'索引'/'实时驾驶.json',log)
EXTRA={
 'backfire':'回击瞬间','blast':'爆焰起始','boat-action':'木船追逐','eject':'套索收紧','fall':'木船散架','lasso':'追车与套索','lost':'水球车落地','mouse-fall':'铁罐翻转','retired':'木船退赛',
 'bend':'山口第一个弯','bridge':'林间低洼段','bridge-view':'越过坡脊','crown':'树冠下坡','descent':'越坡下落','exit':'林中出口','flight':'第一处腾空','forest':'林道深处','forest-air':'林道远跟','forest-road':'山腰林段','grid-drive':'车阵散开','land':'朝向落点','launch':'起步争位','lip':'驶离坡顶','mtb-start':'初入树林','ramp':'接近跳台','ramp-lip':'跳台入口','roots':'林道树根','rut':'林道车辙','slope':'林间斜坡','speed':'林地掠过','straight':'山口直线','sunbreak':'林间阳光','top':'林中坡顶','touchdown':'落地前','trail':'连续土坡','trail-follow':'林中追车'
}
def pairs(d,r):
 path=r/'截图'/'同机位'
 raw=read(path/'新版采样.json')
 preferred={k:(title,desc) for k,title,mode,desc in PAIR_LIST}
 old=read(path/'旧版采样.json')
 assert len(raw)==len(old)==128 and old.keys()==raw.keys()
 def group(k):
  if k.startswith('menu'):return '选车'
  if k.startswith('road'):return '公路定点'
  if k.startswith('pine'):return '雾林定点'
  if k.startswith('tunnel'):return '隧道'
  return '演示' if raw[k]['mode']=='reel' else '驾驶'
 def order(k):
  a=raw[k]
  return (group(k),a.get('track',''),a['clock'] if a['mode']=='reel' else a.get('s',0))
 rows=[]
 for key in sorted(raw,key=order):
  mode=group(key)
  meta=raw[key]
  before=path/'升级前'/(key+'.png')
  after=path/'升级后'/(key+'.png')
  assert before.is_file() and after.is_file() and meta['locked']
  route='雾林速降' if meta.get('track')=='pine' or key=='menu-pine' else '雪岭公路'
  driver=NAMES[meta['driver']] if 'driver' in meta else NAMES[1 if key=='menu-pine' else int(key[-1])]
  s=round(meta.get('s',0),1)
  if key in preferred:
   title,desc=preferred[key]
  elif mode=='选车':
   title=driver+' · '+('雾林' if key=='menu-pine' else '雪岭')
   desc='保留旧版镜头来比较界面、材质和车辆排列。正常选车时相机使用新版构图。'
  elif mode in ['公路定点','雾林定点','隧道']:
   title=('岩廊' if mode=='隧道' else '公路' if mode=='公路定点' else '雾林')+' · '+str(round(s))+' m'
   desc='按相同里程放置载具。'+('注意隧道内外反射、照明和明暗过渡。' if mode=='隧道' else '对照前景路肩、护栏和三维山体。' if mode=='公路定点' else '对照林地起伏、树根和植被层次。')
  else:
   title=EXTRA[key]
   if mode=='驾驶':
    desc='同一段驾驶输入，固定原版摄影机。'+('此帧车轮已离地。' if meta['air'] else '行驶中的视角变化与速度模糊请看录像。')
   else:
    desc='游戏内演示的对应时刻。'
    if meta['retire_age']>=0:desc+='退赛触发后 %.2f 秒。'%meta['retire_age']
  if key in ('gate','egg'):desc+='新版延长了前序退赛动作，此处按镜头内时间对齐。'
  rows.append(dict(key=key,title=title,mode=mode,description=desc,thumb=thumb(after,r,'ab-'+key,312),
    priority=list(preferred).index(key) if key in preferred else -1,before=str(before.relative_to(r)),after=str(after.relative_to(r)),
    route=route,s=s,v=round(meta.get('v',0)*3.6),driver=driver,fov=round(meta['fov'],1),air=meta.get('air',False)))
 dump(r/'核验'/'索引'/'同机位.json',rows)
def fixed(d,r):
 x=d/'movie'
 log=[]
 uncut=[
  ('full-regatta',[(256,'五车争位'),(512,'山口直道'),(611,'木船离地'),(768,'瀑布入弯'),(1212,'林下对决'),(1408,'加速掠过'),(2334,'瀑布旁的飞跃'),(3473,'决胜跳台'),(3712,'冲线后'),(3840,'雪岭结算')]),
  ('full-descent',[(256,'林间起步'),(505,'第一次腾空'),(640,'落地入弯'),(827,'雾中越坡'),(1169,'泥地追光'),(1537,'驾驶舱越坡'),(2176,'遮蔽林段'),(2432,'出弯车辙'),(3444,'最后一次飞跃'),(3712,'雾林冲线'),(3840,'雾林计时结算')]),
  ('full-switchback',[(512,'侧前方镜头'),(768,'公路贴地'),(1024,'林间座舱'),(1920,'山口追车'),(2432,'驶入隧道'),(2560,'隧道追车'),(2688,'座舱与岩壁'),(3072,'近道出口'),(3200,'贴地冲刺')])]
 for k,(tag,samples) in enumerate(uncut,5):
  a=trace(x,r/'核验'/'录制',tag)
  for n,caption in samples:
   src=x/tag/('still-%05d.png'%n)
   img=cp(src,r/'截图'/'极致画质'/('%s-%05d.png'%(tag[5:],n)))
   add(log,r,img,caption,k,n/60,a[n])
 dump(r/'核验'/'索引'/'极致画质.json',log)
def show(d,r):
 log=[]
 tag='full-reel'
 trace(d/'movie',r/'核验'/'录制',tag)
 for n,caption in [(48,'五车阵容'),(208,'奶鼠与木船'),(318,'奶粉近景'),(409,'反噬前一刻'),(437,'爆焰与碎裂'),(461,'烟柱'),(489,'木船残骸'),(586,'奶粉回过神'),(733,'水球与雨伞'),(860,'水球破裂'),(1050,'烟幕'),(1192,'套索'),(1309,'铁罐解体'),(1328,'落地'),(1354,'奶鼠坐起'),(1376,'奶鼠与残骸'),(1488,'轮椅冲刺'),(1612,'冲线')]:
  img=cp(d/'movie'/tag/('still-%05d.png'%n),r/'截图'/'游戏内演示'/('reel-%05d.png'%n))
  add(log,r,img,caption,4,n/60)
 dump(r/'核验'/'索引'/'游戏内演示.json',log)
def directed(d,r):
 log=[]
 for p,n,label in [(3,'home-0195','五车与群峰'),(1,'peaks-0090','雪岭与山谷'),(1,'soy-0067','豆奶'),(1,'oval-0067','奶蛋'),(1,'skiff-0067','奶粉'),(1,'tin-0067','奶鼠'),(1,'cart-0067','奶蛙'),(1,'eye-0060','奶粉眼部'),(1,'oak-0045','木板与缆绳'),(1,'flag-0104','船旗'),(1,'rim-0000','辐条和轮圈'),(2,'slip-0149','并线'),(2,'waterwall-0075','融雪瀑布'),(2,'spring-0090','林道'),(2,'creek-0075','桥下溪流'),(2,'needles-0075','林中逆光'),(2,'rain-0075','泥地与飞沫'),(2,'ford-0090','奶鼠过桥'),(3,'banner-0209','冲线')]:
  img=cp(d/'movie'/('set%d'%p)/(n+'.png'),r/'截图'/'宣传专用'/(n+'.png'))
  add(log,r,img,label)
 for p in range(1,4):
  for f in ('director.json','capture-check.json'):
   src=d/'movie'/('set%d'%p)/f
   if src.exists():cp(src,r/'核验'/'录制'/('set%d'%p)/f)
 dump(r/'核验'/'索引'/'宣传专用.json',log)
def incidents(d,r):
 log=[]
 tag='incident'
 trace(d/'movie',r/'核验'/'录制',tag)
 a=read(d/'movie'/tag/'lap.json')
 for n,filename in a['images']:
  k=filename.split('-')
  id=int(k[1])
  step=int(k[2].split('.')[0])
  img=cp(d/'movie'/tag/filename,r/'截图'/'退赛专项'/filename)
  if step in (93,108,131,207,266):
   add(log,r,img,NAMES[id]+' · %.2f 秒'%((step-80)/60.),8,n/60)
 dump(r/'核验'/'索引'/'退赛专项.json',log)
def menu(d,r):
 log=[]
 for n,caption in [('warm','载入'),('menu','选车'),('mix','分项音量'),('hud','驾驶界面'),('pause','暂停与设置')]:
  img=cp(d/'review'/'launch-full'/(n+'.png'),r/'截图'/'界面'/(n+'.png'))
  add(log,r,img,caption)
 dump(r/'核验'/'索引'/'界面.json',log)
if __name__=='__main__':
 d=Path(sys.argv[1]).resolve()
 r=d/'release'
 items={'pairs':pairs,'live':live,'show':show,'fixed':fixed,'directed':directed,'incidents':incidents,'menu':menu}
 for task in sys.argv[2:] or items:
  items[task](d,r)
  print(task,'OK',flush=True)
