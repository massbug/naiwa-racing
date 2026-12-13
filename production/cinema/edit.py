"""《下山见》 • 96 s at 60 fps. Edits on the 120 bpm score.
Out points are exclusive. No interpolation, optical-flow retime or frame hold.
The start is a frame *within* the named segment, excluding its pre-roll.
"""
from pathlib import Path
import json
FPS=60
N=5760
ROOT=Path(__file__).resolve().parents[2]
UNITS=[
 'peaks,oak,rim,eye,flag,soy,oval,skiff,tin,cart',
 'spring,waterwall,creek,slip,gale,marshal,brake,meadow,needles,ford,rain',
 'banner,home,spark,gorge'
]
UNIT={k:'set'+str(n+1) for n,s in enumerate(UNITS) for k in s.split(',')}
F1,F2,F3,DEMO='regatta','descent','switchback','reel'
PLATE='宣传专用机位'
PLAY='正常比赛'
SHOW='游戏内演示'
# end second, segment key, in frame, caption in the provenance sheet
LIST=[
 (3,'peaks',0,'升过护栏，雪线出现'),
 (4,'rim',1,'轮圈和钢丝辐条'),
 (5,'oak',5,'木船舷侧的绳结'),
 (6,'flag',37,'船旗'),
 (8,'eye',0,'发车前眨眼'),
 (10,'soy',2,'豆奶 · 彩色水球车'),
 (12,'oval',8,'奶蛋 · 轮椅'),
 (14,'skiff',7,'奶粉 · 木制海盗船'),
 (16,'tin',9,'奶鼠 · 铁罐车'),
 (18,'cart',5,'奶蛙 · 超市购物车'),
 (20,'marshal',12,'五车齐发'),
 (23,F1,192,'发令和起跑，追车视角'),
 (25,'gorge',7,'从外侧俯拍五车并线'),
 (26.5,'waterwall',21,'山壁融雪'),
 (28.5,'slip',24,'瀑布前并线'),
 (32.5,F1,2228,'木船飞跃、落地与加速'),
 (34,F3,710,'贴地视角入弯'),
 (36,'brake',12,'购物车掠过镜头'),
 (39,'spring',0,'林间光束'),
 (41,'creek',17,'从桥下看溪流'),
 (43,'ford',20,'奶鼠过桥'),
 (49,F2,389,'驾驶舱连续速降、腾空与悬挂回弹'),
 (50.5,'needles',23,'逆光中的铁罐车'),
 (52,'rain',34,'购物车经过潮湿路肩'),
 (55.5,F2,1436,'第一人称越过湿地跳台'),
 (57,DEMO,998,'烟幕'),
 (59.5,DEMO,147,'奶鼠和木船'),
 (64.25,DEMO,306,'木船反噬、解体和落座'),
 (65.75,'meadow',25,'水球车侧身抢线'),
 (68.25,DEMO,611,'飞来的水球'),
 (71.5,DEMO,775,'汽水和水球车退赛'),
 (75.5,DEMO,1149,'套索拉开铁罐，奶鼠弹出、着地、坐起'),
 (79.5,F3,2324,'奶蛋加速，驶入岩廊并撞开路障'),
 (81,'spark',35,'隧道掠地跟拍'),
 (84,F3,2961,'第一人称冲出隧道，切换贴地视角'),
 (87.5,F1,3403,'最后的飞跃与争先'),
 (90,'banner',60,'越过终点门'),
 (96,'home',18,'雪岭五车和片名')
]
TITLES={
 'peaks':('01','雪岭公路','2.4 KM','349 M'),
 'spring':('02','雾林速降','2.4 KM','655 M'),
 'soy':('01','豆奶','彩色水球车'),
 'oval':('02','奶蛋','轮椅'),
 'skiff':('03','奶粉','木制海盗船'),
 'tin':('04','奶鼠','铁罐车'),
 'cart':('05','奶蛙','超市购物车')
}
def timeline(root,only=None):
 result=[]
 a=0
 for end,key,start,note in LIST:
  b=round(end*FPS)
  assert b>int(a)
  if only is None or key in only:
   tag=UNIT.get(key,'full-'+key)
   capsule=root/tag
   scene=key in UNIT
   if scene:
    data=json.loads((capsule/'director.json').read_text())
    info=data['shots'][key]
   else:
    data=info=json.loads((capsule/'lap.json').read_text())
    assert info['take']==key and info['setting']==0 and not 'writer' in info
   assert data['canvas']=='(1920, 1080)'
   assert start+b-a<=info['count'],(key,start,b-a,info['count'])
   code=PLATE if scene else SHOW if key==DEMO else PLAY
   result.append(dict(src=tag,key=key,first=info['first']+start,offset=start,begin=a,end=b,description=note,kind=code))
  a=b
 assert a==N
 return result
def tc(x):
 return '%02d:%02d:%02d'%(x//3600,x//60%60,x%60)
def publish(items,folder):
 folder.mkdir(parents=True,exist_ok=True)
 sheet=['# 奶团飞车 · 下山见','',
 '全片 01:36，1920 × 1080，60 帧每秒。所有三维画面出自同一套 Godot 赛道、材质、光照和角色。音乐、声音剪辑、片名和车手字卡在剪辑时加入。',
 '',
 '- **正常比赛**取自第 05–07 号录像。游戏处理自动输入的方向、油门、氮气和技能。保留比赛视角、HUD 和物理结果。',
 '- **游戏内演示**取自第 04 号录像。在选车页按 V 可观看同一编排，成片隐藏了演示提示。',
 '- **宣传专用机位**使用独立走位、焦距和摄影机轨迹，只在制作脚本中启用。',
 '',
 '三类素材均由 Godot Movie Maker 以固定步长输出。剪辑时使用原速连续帧，不补帧，不以成片帧率衡量性能。保留实际显示间隔和原声的完整录像是第 01–03 号。',
 '',
 '时码顺序为分、秒、帧。结束时码指下一镜的首帧。源帧从相应录像或专用镜头的第 0 帧算起，已剔除预热。',
 '',
 '| 入点 | 出点 | 类型 | 画面 | 来源 | 源帧区间（含末帧） |','|---|---|---|---|---|---|']
 for item in items:
  k=item['key']
  src={F1:'05',F2:'06',F3:'07',DEMO:'04'}.get(k,'')
  if not src:src=item['src']+' / '+k
  first=item['offset']
  start=item['begin']
  end=item['end']
  sheet.append(f"| {tc(start)} | {tc(end)} | {item['kind']} | {item['description']} | {src} | {first}–{first+end-start-1} |")
 sheet+=['','音乐使用本项目程序生成主题的新编曲，采用 120 BPM 和 48 小节。影片混音叠加了游戏的环境、车轮及反馈声部。']
 (folder/'镜头表.md').write_text('\n'.join(sheet)+'\n')
 (folder/'edit.json').write_text(json.dumps(items,indent=2,ensure_ascii=False)+'\n')
