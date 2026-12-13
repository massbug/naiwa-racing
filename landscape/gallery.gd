@tool
extends Node3D
## A pool of close lights, locked to the original fixture positions. Specular
## response is backed by a local radiance capture made from this same geometry.
const TRACK=preload("res://race/track.gd")
const FIRST=1653.
const STEP=22.
var guide=TRACK.new()
var lamps:Array[OmniLight3D]=[]
var previous=-10
var quality=1

func _ready():
 name="Tunnel lighting"
 guide.setup(false)
 for i in 10:
  var lamp=OmniLight3D.new()
  lamp.layers=3
  lamp.light_cull_mask=3
  lamp.omni_range=11.69
  lamp.omni_attenuation=1.21
  lamp.light_specular=.78
  lamp.light_size=.33
  lamp.light_volumetric_fog_energy=.3
  lamp.visible=false
  add_child(lamp)
  lamps.append(lamp)
 visible=false

func level(value:int):
 quality=value
 previous=-10

func drive(inside:bool,s:float):
 visible=inside and s>1623. and s<2185.
 if not visible:return
 var first=floori((s-FIRST)/STEP)
 var fade_in=smoothstep(1648.,1652.,s)
 var count=5 if quality==0 else (4 if quality==1 else 3)
 for i in count:
  var idx=first+i-1
  var start=FIRST+STEP*idx
  var factor=fade_in*(1.-smoothstep(18.,22.*(count-2),start-s))
  if count==3:factor=fade_in*(1.-smoothstep(11.,21.,start-s))
  for j in 2:
   var lamp=lamps[i*2+j]
   lamp.visible=idx>=0 and idx<24 and factor>.015
   if lamp.visible:
    if first!=previous:
     lamp.position=guide.pose(start,(-1. if j==0 else 1.)*3.81,true,2.97)
     lamp.light_color=Color("ffe2be") if idx%4==0 else Color("d8e6f7")
    lamp.light_energy=(7.62 if idx%4==0 else 6.08)*factor
 if previous!=first:
  for i in range(2*count,10):lamps[i].visible=false
 previous=first
