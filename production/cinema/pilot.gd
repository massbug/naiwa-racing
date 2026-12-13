extends RefCounted
## This helper ONLY supplies keyboard-sized actions. It cannot reposition a car,
## change race events, refill energy or influence any of the computer drivers.
## The live race and camera scripts are used without a movie-specific branch.
const RUNS={
 "regatta":[1,false,false,0],
 "switchback":[4,false,false,0],
 "descent":[0,true,true,2],
 "creek":[1,true,true,2],
 "skiff":[1,false,false,0],
 "bubbles":[3,false,false,1],
 "rain":[2,true,false,0],
 "metal":[0,false,false,0],
 "trolley":[2,false,false,0],
 "storm":[3,true,false,2]
}
const LINES=[
 [0.,.0],[59.,-3.24],[228.,3.69],[302.,1.17],[374.,-3.87],
 [453.,3.42],[633.,.15],[672.,3.93],[756.,-3.21],[867.,2.28],
 [963.,-.36],[1009.,2.21],[1106.,-3.69],[1196.,3.67],[1308.,-3.46],
 [1444.,-3.62],[1516.,.78],[1600.,-2.22],[1706.,3.78],[1814.,3.19],
 [1965.,-4.08],[2024.,2.67],[2103.,-.51],[2164.,-2.92],[2318.,.04]
]
var label:String
var cfg:Array
var tunnel:=false
var held:=0.
var next_key:=.0
var option:=0
var max_speed:=.0
var total_steer:=0
var max_distance:=2400.
func _init(name_:String,id:int=0):
 label=name_
 cfg=RUNS[label]
 tunnel=label=="switchback"
 option=id

func camera(s:float)->int:
 if label=="switchback":
  if s<94.:return 0
  if s<247.:return 3
  if s<493.:return 1
  if s<810.:return 2
  if s<1150.:return 3
  if s<1743.:return 0
  if s<2161.:return 2
  if s<2308.:return 1
  return 0
 if label=="rain":
  if s<123.:return 0
  if s<247.:return 1
  if s<430.:return 3
  if s<680.:return 2
  return 0
 if label=="bubbles":return 1 if s<147. else (3 if s<341. else 0)
 if label=="metal":return 3 if s<150. else 0
 if label=="trolley":return 3 if s<117. else 0
 return cfg[3]

func lane(r,c)->float:
 var s:float=c.s
 if r.forest:
  var reach:=clampf(r.track.curvature(s+5.)*17.,-.67,.67)
  return .34*sin(s*.037)+reach*(.61 if not c.air else .24)-.14*cos(s*.08)
 if c.alt:return .72 if s<2010. else -.97
 if tunnel and s>1490. and s<2220.:return 4.56
 var target:float=LINES[0][1]
 for row in LINES:
  if row[0]>s:break
  target=row[1]
 if label=="bubbles" and s<58.:target=3.
 if label=="trolley" and s<160.:target=.55
 if label=="metal" and s<112.:target=2.72
 return target

func controls(r)->Dictionary:
 var c=r.me
 var s:float=c.s
 max_speed=maxf(c.v,max_speed)
 var target:=lane(r,c)
 var steer:=.0
 var authority=7.82 if r.forest else 10.2
 var anticipation=.132 if r.forest else .151
 var centripetal:=.0
 if not c.alt:centripetal=r.track.curvature(s+4.)*c.v*c.v*(.089 if r.forest else .17)
 var delta=target-c.u-c.vu*anticipation-c.steer*.101*authority+.091*centripetal
 var dead=.348 if r.forest else .512
 if absf(delta)>dead or held*delta>.217:steer=signf(delta)
 if r.time<next_key:steer=held
 var drift:bool=false
 if not r.forest and label in ["regatta","switchback","skiff","metal"]:
  if s>=1187. and s<1206.8 and not c.air:
   drift=true
   steer=1.
  if s>=2011. and s<2029. and not c.air and not tunnel:
   drift=true
   steer=1.
 if held!=steer:
  total_steer+=1
  next_key=r.time+(.073 if steer else .105)
 held=steer
 var primary:=false
 var other:=false
 if not r.solo and c.cd<.001:
  match int(c.idx):
   0:primary=s>62.
   1:
    var mouse=r.cars[0]
    var clear=mouse.out or mouse.alt!=c.alt or mouse.s<s-3.3 or mouse.s>s+67.
    primary=s>74.+float(option)*3. and (clear or label=="skiff")
   2:primary=s>72.
   3:primary=s>43.
   4:primary=(s>89. and s<1102.) or s>1513.
 if not r.solo and c.second<.001:
  if c.idx==0:other=s>232.
  if c.idx==2:
   for foe in r.cars:
    if not foe.out and foe.s>s+1. and foe.s<s+24. and foe.alt==c.alt and s>170.:other=true
 var burst:bool=c.energy>(3.1 if c.nitro else 44.) and not drift and (c.boost<.232 or c.nitro)
 if not r.forest and s<23.+option*1.6:burst=false
 return {"throttle":true,"steer":steer,"brake":drift,"skill":primary,"alt":other,"nitro":burst}
