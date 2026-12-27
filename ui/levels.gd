extends RefCounted
## Six gain trims, in the same order in the menu and on disk. 80 is unity.
## 0 is a true mute, 100 leaves 3.9 dB for a quiet listening environment.
enum { MUSIC, BODY, TIRES, AIR, PLACE, EVENTS }
const KEYS=["music","chassis","tires","air","ambience","effects"]
const NAMES=["背景音乐","车体与轮轴","轮胎与路面","风噪与掠过","环境与观众","碰撞与提示"]
const FACTORY=80
const GROUPS=[PLACE,PLACE,TIRES,TIRES,TIRES,TIRES,TIRES,TIRES,TIRES,BODY,BODY,AIR,AIR,AIR,EVENTS,PLACE,PLACE,BODY,BODY,BODY,BODY,BODY]
const CONTACT=["rebound","bridge","seam","stones","loam","spritz","sheet","lip","scuff","land_asphalt","land_dirt","snow_hit"]
const PASS=["aircut","pass","trunk","branch","brush","leaves","vent","fly","draft","portal"]
var value:=PackedInt32Array([80,80,80,80,80,80])
var gain:=PackedFloat32Array([1.,1.,1.,1.,1.,1.])

func read(cfg:ConfigFile):
 for i in KEYS.size():
  var v=cfg.get_value("levels",KEYS[i],FACTORY)
  set_level(i,int(v) if v is int or v is float else FACTORY)

func store_in(cfg:ConfigFile):
 for i in KEYS.size():cfg.set_value("levels",KEYS[i],value[i])

func reset():
 for i in KEYS.size():set_level(i,FACTORY)

func set_level(i:int,v:int):
 value[i]=clampi(v,0,100)
 gain[i]=pow(float(value[i])/FACTORY,2.)

func one_shot(clip:String)->float:
 if clip.begins_with("flex_"):return gain[BODY]
 if clip in ["applause","cheer"]:return gain[PLACE]
 if clip in CONTACT:return gain[TIRES]
 if clip in PASS:return gain[AIR]
 return gain[EVENTS]
