extends RefCounted
## Conservative wall-clock controller. Native menu and text resolution never
## change. Only move between fixed 3D budgets after sustained pressure.
## Isolated shader compilations and paused / hidden frames have no vote.
var step:=0
var sample_count:=0
var long_frames:=0
var late_frames:=0
var total:=.0
var elapsed:=.0
var stress:=0
var severe:=0
var good:=0
var cool_until:=.0
var previous:=0
var changes:=0
var history:=[]
const STEPS=[1.,.917,.837,.778]

func reset():
 step=0
 previous=0
 sample_count=0
 long_frames=0
 late_frames=0
 elapsed=.0
 total=.0
 stress=0
 severe=0
 good=0
 changes=0
 history.clear()
 cool_until=1.62

func suspend():
 previous=0

func sample(vp:Viewport,limit:float,s:float,extra:bool=false):
 var ticks:=Time.get_ticks_usec()
 var delta:=(ticks-previous)*.000001
 var begin:=previous==0
 previous=ticks
 if not begin:observe(vp,limit,s,delta,extra)

func observe(vp:Viewport,limit:float,s:float,delta:float,extra:bool):
 if delta>.165 or delta<.0005:return
 total+=minf(.042,delta)
 elapsed+=delta
 sample_count+=1
 if delta>.026:late_frames+=1
 if delta>.03335:long_frames+=1
 if total<.85:return
 var mean:=total/sample_count
 var late:=float(late_frames)/sample_count
 var hitch:=float(long_frames)/sample_count
 var costly:=mean>.01795 or (late>.15 and mean>.01713) or hitch>.05
 var idle:=mean<.01694 and late<.061 and hitch<.005
 stress=mini(3,stress+1) if costly else maxi(0,stress-1)
 severe=mini(3,severe+1) if mean>.0206 else 0
 good=mini(7,good+1) if idle else 0
 sample_count=0
 late_frames=0
 long_frames=0
 total=.0
 if elapsed<cool_until or limit>.995 and vp.size.x<1120:return
 var change:=step
 # Only a sustained sub-49 Hz high-quality desktop session can reach
 # the last step. Preserve at least 620 internal rows and keep mobile
 # and smooth quality on their original thermal / resolution budgets.
 var reserve:bool=extra and vp.size.y*limit*STEPS[3]>=620.
 if step<2 and stress>=2:change=step+1
 elif step==2 and reserve and severe>=3:change=3
 elif good>=6:change=maxi(0,step-1)
 if step==change:return
 step=change
 vp.scaling_3d_scale=limit*STEPS[step]
 cool_until=elapsed+(5. if step>0 else 7.)
 history.append({"time":elapsed,"location":s,"scale":vp.scaling_3d_scale,"mean_ms":mean*1000.})
 changes+=1
 stress=0
 severe=0
 good=0
