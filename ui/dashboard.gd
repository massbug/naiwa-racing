extends "res://ui/stickers.gd"
## Race instrumentation. Keep the vanishing point and the landing area clear.
const Tutorial = Race.Tutorial
var r
var c: Dictionary
var album: Album
var left := 0.
var right := 0.
var mid := 0.
var top := 0.
var bottom := 0.
var burst := ""
var burst_tint := YELLOW
var burst_start := -5.
var burst_priority := 0
var pickups: Array[Dictionary] = []
var speed_center: Vector2
var stamp_t := 0.

func reset() -> void:
	r = null
	pickups.clear()
	burst_start = -5.
	burst_priority = 0
	burst = ""

func show(text: String,tint: Color,weight: int,clock: float) -> void:
	if clock<burst_start+.59 and weight<burst_priority: return
	burst = text
	burst_start = clock
	burst_tint = tint
	burst_priority = weight

func event(kind: String,car: Dictionary,data,game) -> void:
	var clock: float = game.time
	if car.bot:
		if kind in ["hit","jam"] and data.owner.idx==game.player: show("命中 "+car.cfg.name,YELLOW,3,clock)
		return
	match kind:
		"cap":
			pickups.append({"t":clock,"lane":clampf(data.u-car.u,-2.,2.),"star":data.star})
			if pickups.size()>5: pickups.pop_front()
			if data.star: show("星盖 +3",MINT,3,clock)
		"triple":
			if not data.star: show("三连",YELLOW,1,clock)
		"refill": show("追赶补给！",MINT,3,clock)
		"magnet": show("磁力吸附",SKY,2,clock)
		"smash": show("橙汁爆发！",YELLOW,5,clock)
		"orange": show("撞到橙子",ORANGE,3,clock)
		"dodge": show("闪避",PAPER,1,clock)
		"block": show("挡住了！",MINT,4,clock)
		"draft_pass": show("尾流超车",MINT,4,clock)
		"save": show("救车！",YELLOW,3,clock)
		"land":
			if car.landing==3: show("完美落地",YELLOW,5,clock)
			elif car.landing==2 and car.turns+car.flips>0: show("稳稳落地",MINT,4,clock)

func draw() -> void:
	begin()
	r = ui.race
	c = r.me
	album = ui.album
	left = area.position.x+minf(76.,area.size.x*.035)
	right = area.end.x-minf(76.,area.size.x*.035)
	top = area.position.y+26.
	mid = area.get_center().x
	bottom = area.end.y-29.
	t = r.time
	if ui.countdown>0.:
		_grid()
		return
	_rush()
	p.draw_texture_rect(ui._top,Rect2(0,0,p.size.x,top+151),false,Color(1,1,1,.6))
	p.draw_texture_rect(ui._bottom,Rect2(0,bottom-142,p.size.x,p.size.y-bottom+142),false,Color(1,1,1,.52))
	if r.tutorial:
		_tools()
		if r.tutorial.step!=Tutorial.DONE:
			_speed()
			if not mobile and r.tutorial.step==Tutorial.SKILL:
				_ability(0,c.cfg.icon,"skill","空格",c.cd,c.cfg.cd)
		return
	_place()
	_distance()
	_tools()
	if r.tour: _tasks()
	elif r.relay: _relay()
	if not mobile: _skills()
	_speed()
	_prompts()
	_feedback()
	if r.caps: _collect()

func _grid() -> void:
	var n := clampi(ceili(ui.countdown),1,3)
	var ready: bool = r.caps and ui.countdown<=.72
	var launch: bool = c.launch>0.
	var phase := clampf(float(n)-ui.countdown,0.,1.)
	var at := Vector2(mid,top+127.)
	p.draw_texture_rect(ui._top,Rect2(0,0,p.size.x,top+280),false,Color(1,1,1,.78))
	p.draw_texture_rect(ui._bottom,Rect2(0,bottom-217,p.size.x,p.size.y-bottom+217),false)
	var event_name: String = Run.NAMES[r.run.mode]
	if r.tour: event_name = "%02d   /   %s"%[r.tour.id+1,r.tour.level.name]
	elif r.relay: event_name = "续杯接力    /    第 %02d 棒"%r.relay.leg
	elif r.cup: event_name += "   /   决赛" if r.cup.final else "   /   首站"
	elif r.laps>1: event_name += "   /   %d 圈    %.1f KM"%[r.laps,Race.L*r.laps*.001]
	track_header(left,top+43.,ui.TRACK[int(r.forest)],event_name)
	_tools()
	var ink := MINT if launch else ORANGE if ready else PAPER
	var bump := 1.-smoothstep(.0,.26,phase)
	# The slash turns orange only inside the simulation's launch window.
	var brush := Color(ORANGE if ready else MINT if launch else STORM,.94)
	for j in 5:
		var a := at+Vector2(-109.+(j%3)*14.,-51.+j*28.)
		poly([a,a+Vector2(242.-j*11.,-38.),a+Vector2(205.-j*9.,0.),a+Vector2(-13.,46.)],brush)
	var size := roundi(174.+bump*14.)
	label(at.x+3,at.y-2,str(n),size,NAVY,.5,DIGIT)
	label(at.x-4,at.y-9,str(n),size,PAPER,.5,DIGIT,true)
	if r.caps and ui.countdown<=1.45:
		var note := "弹射就绪" if launch else "弹射起步" if ready else "准备弹射"
		var hint := "" if mobile or launch else "A" if gamepad else "SHIFT"
		var w := 236.+(96. if hint else 0.)
		var box := Rect2(mid-w*.5,at.y+97,w,67)
		cut(box,Color(DEEP,.93))
		icon("bolt",box.position.x+47,box.get_center().y,39,MINT if ready or launch else ink)
		if hint: key(box.position.x+83.,box.get_center().y,"SHIFT",NAVY,MINT,18)
		label(box.end.x-34,box.get_center().y-1,note,29,MINT if launch else PAPER,1.)
	elif ui.countdown>1.45:
		var text := ""
		if r.tour: text = r.tour.level.tip
		elif r.relay: text = Relay.FLAVOURS[r.relay.chosen][0]+"    /    每枚瓶盖加 %.1f 秒"%r.relay.extra
		elif r.cup: text = "两站总分决胜，决赛倒序发车"
		elif r.run.lights: text = "连续穿门，技能消耗 40 氮气加宽光门"
		elif r.run.mode==Run.STYLE: text = "漂移、旋转和空翻都能得分"
		elif album.visits<2 and r.caps: text = "集满 6 盖，按氮气开罐冲刺"
		if text: fit(mid,bottom-56,text,860,26,PAPER,.5)


func _place() -> void:
	if r.solo:
		_solo()
		return
	var bump := smoothstep(.14,.38,ui._rank_time)
	var cy := top+56.
	label(left+23,cy,str(r.rank),roundi(100.+bump*9.),PAPER,.5,DIGIT,true)
	ui._slab(left+60,cy-9,27,48,ORANGE,19.)
	label(left+91,cy+20,str(r.leaders.size()),46,PAPER,.0,DIGIT,true)
	var tint := MINT if c.shield>0 else RED if c.dmg>=3 else PAPER
	icon("shield",left+11,top+129,26,tint)
	for i in 4:
		cut(Rect2(left+34+i*29,top+123,25,11),tint if i<4-c.dmg else Color(NAVY,.77),.25)
	var base := top+167.
	var stride := 30. if mobile else 33.
	var here := Race.distance(c)
	# Use the live race order even when a car is outside the camera's draw
	# distance or has already crossed the timing line on the next lap.
	for j in r.leaders.size():
		var who: Dictionary = r.leaders[j]
		var mine: bool = who.idx==c.idx
		var gap := "退赛" if who.out else "冲线" if who.finish else "你" if mine else "%+d M"%roundi(Race.distance(who)-here)
		var ink := NAVY if mine else GREY if who.out else PAPER
		var box := Rect2(left-3,base-stride*.5+1.,208,stride-2.)
		cut(box,MINT if mine else Color(DEEP,.73))
		cut(Rect2(box.position,Vector2(36,box.size.y)),ORANGE if mine else Color(DEEP,.7))
		label(left+15,base,str(j+1),21,PAPER,.5,DIGIT)
		label(left+44,base,who.cfg.name,21,ink)
		label(left+192,base,gap,20,ink,1.,BOLD if mine or who.out or who.finish else DIGIT)
		base += stride

	if r.cup:
		var txt := "总排名  %d   /   %d 分"%[r.cup.place,r.cup.totals[c.idx]] if r.cup.final else "双峰杯   /   首站"
		label(left+5,base+23,txt,20,PAPER,.0,BOLD,true)
		base += 37.
	if c.wake>0. and c.chase<=0.:
		label(left+5,base+20,"尾流",19,MINT,0.,BOLD,true)
		bar(Rect2(left+57,base+16,113,8),c.wake,MINT)

func _solo() -> void:
	var run = r.run
	var x := left+1.
	var y := top+22.
	var lights = run.lights
	if r.caps:
		label(x,y+11,"%02d"%c.caps,62,PAPER,.0,DIGIT,true)
		label(x+98,y+23,"瓶盖",22,LIGHT,.0,BOLD,true)
		label(x+2,y+67,"开罐  %d    /    三连  %d"%[c.pops,c.triples],21,PAPER,.0,BOLD,true)
	elif lights:
		label(x,y,"追光   %d / %d"%[lights.hits,lights.rows.size()*r.laps],24,LIGHT,.0,BOLD,true)
		label(x,y+51,str(run.score),56,PAPER,.0,DIGIT,true)
		label(x+174,y+58,"%d 连击"%lights.streak,22,ORANGE,.0,BOLD,true)
	elif run.mode in [Run.STYLE,Run.FREE]:
		label(x,y,("自由速降   %d M"%run.checkpoint) if run.mode==Run.FREE else "特技得分",23,LIGHT,.0,BOLD,true)
		label(x,y+52,str(run.score+run.pending),56,MILK,.0,DIGIT,true)
		if run.combo>1: label(x+185,y+58,"X%.1f"%run.multiplier(),31,ORANGE,.0,DIGIT,true)
		if run.timeout>0: bar(Rect2(x+1,y+92,259,6),run.timeout/3.1,ORANGE)
	else:
		label(x,y,"个人最佳",22,LIGHT,.0,BOLD,true)
		label(x,y+50,ui._clock(ui.record) if ui.record>0 else "--:--.--",43,PAPER,.0,DIGIT,true)
	if run.mode==Run.TIME and run.split_time>0:
		label(x,y+106,run.split_text,24,YELLOW,.0,BOLD,true)

func _distance() -> void:
	var span := 405.
	var x := mid-span*.5
	var timed: bool = r.course and r.course.timed
	var y := top+36.
	var watch: String = "%.1f s"%r.course.left if timed else ui._clock(t)
	var ink := ORANGE if timed else MILK
	if timed:
		if r.course.left<9.: ink = RED
		if c.cap_timer>.16: ink = MINT
	label(x,y-3,watch,37,ink,0.,DIGIT,true)
	var total: float = Race.L*r.laps
	var goal := maxf(.0,total-Race.distance(c))
	if r.laps>1:
		var tag := Rect2(mid-33,y-17,99,34)
		cut(tag,MINT if c.lap==r.laps else PAPER)
		label(tag.get_center().x,y-1,"%d / %d 圈"%[c.lap,r.laps],21,NAVY,.5)
	label(x+span,y-1,"%.2f KM"%(goal*.001) if goal>=300 else "%d M"%ceili(goal),30,ORANGE if goal<300 else PAPER,1.,DIGIT,true)
	var rail := y+32.
	var ratio := clampf(Race.distance(c)/total,.0,1.)
	var width := span-34.
	p.draw_rect(Rect2(x,rail-2,width,4),Color(PAPER,.34))
	p.draw_rect(Rect2(x,rail-2,width*ratio,4),ORANGE)
	for i in range(1,4):
		var m := Vector2(x+width*i/4.,rail)
		line(m+Vector2(-2,6),m+Vector2(2,-6),Color(PAPER,.7),1.6)
		if r.laps>1 and i==2: diamond(m,6.,MINT if c.lap>1 else PAPER,false)
	icon("finish",x+width+21,rail,26,PAPER)
	diamond(Vector2(x+width*ratio,rail),8.,PAPER)
	diamond(Vector2(x+width*ratio,rail),4.5,ORANGE)
	if timed and c.cap_timer>0.:
		label(mid-10,y,"+%.1f"%(r.course.extra*(3. if c.cap_star>.55 else 1.)),22,MINT,.5,DIGIT,true)

func _tools() -> void:
	var edge := right
	for j in 2:
		var cmd := "camera" if j else "pause"
		var val: int = (ui.cam_mode+1)%4 if j else 0
		var width := 94. if mobile else 66.
		var b := Rect2(edge-width,top+9,width,85. if mobile else 55.)
		var hot := hit(b,cmd,val)
		var a := b.get_center()
		cut(b,ORANGE if hot else Color(DEEP,.53))
		icon("exit" if not j and ui.lan_room else cmd,a.x,a.y,46 if mobile else 33,NAVY if hot else PAPER)
		edge -= width+(21. if mobile else 11.)
	if r.tutorial:
		_lesson(edge)
		if mobile and ui.heat>=3: label(right,top+122,"降温中",21,TANGERINE,1.,BOLD,true)
		return
	if mobile and ui.heat>=3:
		label(edge-14,top+37,"降温中",21,TANGERINE,1.,BOLD,true)

func _lesson(edge: float) -> void:
	var lesson: Tutorial = r.tutorial
	var i := lesson.step
	var done := i==Tutorial.DONE
	title_at(Vector2(left+4,top+38),"新手教学",34 if mobile else 30)
	label(left+241,top+39,"%02d / %02d"%[mini(i+1,Tutorial.DONE),Tutorial.DONE],26,PAPER,1.,DIGIT,true)
	for j in Tutorial.DONE:
		var slot := Rect2(left+j*41.,top+74,36,10)
		cut(slot,MINT if j<i else ORANGE if j==i else Color(DEEP,.62),.32)
	if lesson.waiting and i!=Tutorial.GAS:
		cut(Rect2(left,top+99,157,40),SMOKE)
		icon("pause",left+27,top+119,23,MINT)
		label(left+49,top+118,"等待操作",21,PAPER)

	var w := 193. if mobile else 213.
	var box := Rect2(edge-w,top+9,w,85. if mobile else 55.)
	var hot := hit(box,"skip_tutorial")
	cut(box,ORANGE if done or hot else Color(DEEP,.82))
	var ink := NAVY if done or hot else PAPER
	var cy := box.get_center().y
	var title := "回到车库" if done else "跳过教学"
	if mobile:
		label(box.get_center().x,cy-1,title,28,ink,.5)
	else:
		key(box.position.x+24,cy,"ENTER" if done and not gamepad else "ESC",DEEP,ink,16)
		label(edge-24,cy-1,title,23,ink,1.)

	# Use the timing strip for the current action. The road and the lower
	# corners stay clear, including the look gesture area on phones.
	var right_edge := box.position.x-22.
	var span := minf(578.,right_edge-left-265.)
	var x := minf(mid-span*.5,right_edge-span)
	var y := top+6.
	var tint := MINT if done else ORANGE
	cut(Rect2(x,y,span,104),Color(DEEP,.90))
	cut(Rect2(x,y,120,104),tint)
	var cap := Vector2(x+60,y+52)
	var word := ""
	var hint := ""
	var auto: bool = mobile and ui.controls.auto_throttle
	match i:
		Tutorial.GAS:
			word = "自动油门已开启" if auto else "按住油门起步"
			hint = "不用按油门，准备转向" if auto else "看车速表，保持加速"
		Tutorial.LEFT:
			word = "向左推摇杆" if mobile or gamepad else "按住 A 向左转"
			hint = "自动油门会保持加速" if auto else "小幅转向，避开护栏"
		Tutorial.RIGHT:
			word = "向右推摇杆" if mobile or gamepad else "按住 D 向右转"
			hint = "往右修正，回到路中间" if mobile or gamepad else "先松开 A，再按 D 回到路中间"
		Tutorial.BRAKE:
			word = "按住刹车减速"
			hint = "松开方向，入弯前先减速"
		Tutorial.BOOST:
			word = "按住闪电冲刺" if mobile else "按住氮气冲刺"
			hint = "先松开刹车，冲刺会消耗氮气"
		Tutorial.SKILL:
			word = ("点按" if mobile else "使用主技能   /   ")+c.cfg.skill
			hint = "短暂加速，抵御干扰" if c.idx==4 else "按一次，比赛中能让对手减速"
			if lesson.release_skill: hint = "先松开，再按一次"
		Tutorial.DONE:
			word = "教学完成！"
			hint = "五人竞速跑两圈，抢先冲线"
	if done:
		icon("finish",cap.x,cap.y,58,NAVY)
	elif mobile:
		if i in [Tutorial.LEFT,Tutorial.RIGHT]:
			arrow(cap,-1 if i==Tutorial.LEFT else 1,NAVY,19.,8.)
		else:
			icon(["gas","","","brake","bolt",c.cfg.icon][i],cap.x,cap.y,58,NAVY)
	else:
		var keys := ["RT","左摇杆","左摇杆","LT","A","X"] if gamepad else ["W","A","D","S","SHIFT","空格"]
		fit(cap.x,cap.y-2,keys[i],90,43,NAVY,.5)
	fit(x+135,y+31,word,span-170,34 if mobile else 32)
	fit(x+135,y+73,hint,span-170,25 if mobile else 22,MINT if done else GREY,0.,BODY)
	if not done: bar(Rect2(x+111,y+99,span-127,5),lesson.progress,MINT)

func _relay() -> void:
	var leg: Relay = r.relay
	var dy := top+(101. if mobile else 77.)
	var x := right-279.
	cut(Rect2(x,dy,279.,165. if leg.kept>=0 else 126.),SMOKE,.052)
	label(x+19,dy+28,"第 %02d 棒"%leg.leg,21,MILK)
	label(right-20,dy+26,"%.2f KM"%(leg.distance*.001),29,YELLOW,1.,DIGIT)
	label(x+19,dy+61,"最远    %.2f KM"%(leg.best*.001),20,GREY)
	var y := dy+96.
	for id in [leg.chosen,leg.kept]:
		if id<0: break
		var ink: Color = Relay.TINT[id]
		icon(Relay.FLAVOURS[id][3],x+31,y,26,ink)
		label(x+61,y,Relay.FLAVOURS[id][0],22,ink)
		y += 36.
	if leg.flash>0.:
		var at := Vector2(right-57,dy+97.)
		label(at.x,at.y-32.*(.82-leg.flash),"+%.1f s"%leg.seconds,26,MINT,.5,DIGIT,true)

func _tasks() -> void:
	var x := right-322.
	var start := top+102. if mobile else top+82.
	cut(Rect2(x,start,322,122),Color(DEEP,.62),.07)
	var j: int = r.tour.id
	label(x+16,start+22,"%02d   %s"%[j+1,r.tour.level.name],22,YELLOW)
	for i in [1,2]:
		var row: float = start+float(i)*34.+24.
		var achieved: bool = r.tour.reached(r,i) or r.tour.start_flags&(1<<i)
		star(Vector2(x+25,row),12,YELLOW if achieved else STORM,NAVY,1.5)
		fit(x+48,row,Tour.label(j,i),173,20,PAPER)
		fit(right-13,row,r.tour.progress(r,i),84.,19,MINT,1.)

func _skills() -> void:
	if r.run.mode==Run.FREE:
		_ability(0,"restart","checkpoint","B",0.,1.)
	elif r.run.lights:
		var lights = r.run.lights
		if lights.index<lights.rows.size():
			_ability(0,"finish","skill","空格",0.,1.,lights.widened or c.energy<Run.LightRun.COST)
	elif r.solo and r.caps:
		_ability(0,"magnet","skill","空格",c.cd,c.magnet_cd,c.energy<25.)
	else:
		_ability(0,c.cfg.icon,"skill","空格",c.cd,c.cfg.cd)
		if c.cfg.alt!="":
			_ability(1,"cloud" if c.idx==0 else "rope","alt","F",c.second,c.cfg.cool)

func _ability(slot: int,mark: String,cmd: String,hint: String,cool: float,duration: float,blocked:=false) -> void:
	var b := Rect2(left+slot*103.,bottom-111.,94,83)
	var busy: bool = cmd!="checkpoint" and (c.stun>0 or c.jam>0 or c.crash>0 or blocked)
	var hot := hit(b,cmd)
	var down := held(cmd) or Input.is_key_pressed(KEY_F if slot else KEY_B if cmd=="checkpoint" else KEY_SPACE)
	var at := b.get_center()
	cut(b,ORANGE if down else Color(OCEAN,.93) if hot else Color(DEEP,.73))
	var tone := NAVY if down else Color(PAPER,.4) if busy or cool>0. else PAPER
	icon(mark,at.x,at.y-2,53.,tone)
	var amount := 0. if busy else clampf(1.-cool/maxf(duration,.01),0.,1.)
	bar(Rect2(b.position.x,b.end.y-4,81,4),amount,MINT)
	if not gamepad and Input.is_key_pressed(KEY_ALT): key(b.position.x+16,b.end.y+21,hint)


func _cells(v: Vector2,step: float) -> void:
	speed_center = v
	var energy: bool = c.foam==Race.Caps.FULL
	if c.overdrive>0.:
		bar(Rect2(v.x-3.*step,v.y-4.,step*6.,8.),c.overdrive/c.can_time,MINT)
		return
	for i in Race.Caps.FULL:
		var pos := v+Vector2((i-2.5)*step,0)
		var hot: bool = i<c.foam
		var bump := sin(clampf(c.cap_flash/.36,.0,1.)*PI)*6. if hot and i==c.foam-1 else 0.
		var b := Rect2(pos.x-step*.46,pos.y-5.-bump,step*.89,10.+bump)
		cut(b.grow(1.),Color(DEEP,.62),.25)
		cut(b,MINT if energy else ORANGE if hot else Color(PAPER,.27),.25)

# Keep driving feedback with the speed readout. The three slanted cells
# use the same orange-to-mint transition as the cap and boost instruments.
func _drift_meter(at: Vector2) -> void:
	var releasing: bool = c.drift_flash>0. and c.drift<=0.
	var charge: float = c.release_tier if releasing else Race.Handling.progress(c)*3.
	var ink := MINT if releasing else ORANGE
	var caption := "出弯加速" if releasing else "连续漂移" if c.link>0 else "松开加速" if c.tier>0 else "漂移蓄力"
	var box := Rect2(at.x-111.,at.y-22.,222.,44.)
	cut(box,Color(NAVY,.81))
	label(at.x-94.,at.y-1.,caption,22,PAPER)
	for i in 3:
		var cell := Rect2(at.x+8.+i*29.,at.y-8.,25.,16.)
		cut(cell,Color(PAPER,.24),.27)
		var amount := clampf(charge-i,0.,1.)
		if amount>.025:
			cell.size.x *= amount
			cut(cell,ink,.27)

func _speed() -> void:
	var charged: bool = r.caps and c.foam==Race.Caps.FULL
	var pop: bool = c.overdrive>0.
	var boost: bool = c.nitro or c.boost>0 or pop
	var x := mid if mobile else right-122.
	var y := bottom-(64. if mobile else 75.)
	var digits := str(roundi(3.6*c.v))
	var size := 76 if mobile else 98
	var width := text_width(digits,size,DIGIT)+76.
	var at := x+width*.5
	label(at-72,y,digits,size,MINT if boost else PAPER,1.,DIGIT,true)
	label(at,y+size*.26,"KM/H",21,PAPER,1.,DIGIT,true)
	if r.caps:
		var cells := Vector2(x+16,y+(53. if mobile else -70.))
		icon("cap",cells.x-103,cells.y,29,MINT if charged else PAPER)
		_cells(cells,27.)
	if not mobile:
		var b := Rect2(x-124,y+45,250,41)
		var hot := hit(b,"boost")
		var tone := RED if c.nitro_empty else MINT
		if held("boost") or hot: cut(b,Color(DEEP,.65))
		icon("bolt",b.position.x+20,b.get_center().y,37.,tone)
		var energy: float = 1. if charged else c.overdrive/c.can_time if pop else c.energy*.01
		bar(Rect2(b.position.x+48,b.position.y+15,200,11),energy,tone)
		if not gamepad and Input.is_key_pressed(KEY_ALT): key(b.position.x-84,b.get_center().y,"SHIFT")
	var info := Vector2(x,y-(79. if mobile else 123.))
	if c.drift>.09 or c.drift_flash>0.: _drift_meter(info)
	elif c.buffer: title_at(info,"落地开罐",23,MINT,.5)
	elif c.nitro_empty: title_at(info,"松开氮气",23,PAPER,.5)


func _prompts() -> void:
	var y := top+123.
	if t<.65:
		title_at(Vector2(mid,y+16.-t*18.),"弹射起步" if c.launch>0 else "出发",55,MINT if c.launch>0 else PAPER,.5)
		return
	if r.run.lights:
		ui._light_guide(mid,y,c)
		y += 54.
	if c.lap>1 and t-c.first_time<1.55:
		var age: float = t-c.first_time
		var at := mid+32.*(1.-smoothstep(0.,.24,age))
		cut(Rect2(at-184,y-29,368,58),Color(DEEP,.89))
		cut(Rect2(at-184,y-29,135,58),MINT)
		title_at(Vector2(at-117,y-1),"第 2 圈",28,NAVY,.5)
		label(at-27,y-1,"首圈",22,LIGHT)
		label(at+156,y-1,ui._clock(c.first_time),28,PAPER,1.,DIGIT)
		return
	var tip := ""
	var col := MILK
	var fill := -1.
	var ship: Dictionary = r.cars[1]
	if c.s<92. and c.v<17. and c.drive.throttle<.14 and c.drive.brake<.2 and c.stun<=0 and c.crash<=0 and not c.air:
		tip = "按住油门加速" if mobile else "按住 RT 加速" if gamepad else "按住 W 加速"
		col = YELLOW
	elif c.jam>0:
		tip = "船炮失灵"
		col = RED
	elif c.idx==0 and ship.lap==c.lap and ship.salvo>.32 and ship.s<c.s and c.s-ship.s<44. and c.cd<=0 and ship.alt==c.alt:
		tip = "点弹弓反击" if mobile else "按 X 反击" if gamepad else "按空格反击"
		col = YELLOW
	elif c.crash>0:
		tip = "转向或刹车  快速扶正"
		col = TANGERINE
	elif c.wobble>.12 or (c.strain>.49 and c.drift_flash<=0. and c.drift<=0.):
		tip = "反打救车"
		col = TANGERINE
	elif c.charging:
		var now := Race.Flight.release_cue(c)
		tip = "现在松开！" if now else "蓄力   %d%%"%roundi(c.charge*100.)
		fill = c.charge
		col = MINT if now else YELLOW
	elif c.air and not c.bounce and c.airtime>.12:
		col = MINT if c.timing>.67 else MILK
		if c.tricking:
			if absf(c.spin)>.04: tip = "转体 %d°"%roundi(absf(rad_to_deg(c.spin)))
			if absf(c.flip)>.04: tip += "  %s %d°"%["前翻" if c.flip<0 else "后翻",roundi(absf(rad_to_deg(c.flip)))]
			if maxf(absf(c.spin),absf(c.flip))>5.32: col = YELLOW
		elif c.timing>=.67 and c.airtime<.46: tip = "完美起跳"
		elif c.risk and c.take_s<310: tip = "飞过深雪    线内落地"
		elif c.s<750 or r.run.mode==Run.STYLE and not r.caps: tip = "左右转体   上下翻转   回中收势" if ui.assist<2 else "手动落地   反向修正"
	elif c.warn>0.:
		tip = "攻击来袭   变线躲避"
		col = ORANGE
	elif c.drift>.10:
		if c.strain<=.74: return
		tip = "反打救车"
		col = RED if c.strain>=.91 else TANGERINE
	elif c.ready>0:
		tip = "尾流已满   向侧面变线"
		col = MINT
	elif c.pop<=0 and Race.Flight.can_charge(c) and (c.s<620 or r.run.mode==Run.STYLE and not r.caps):
		tip = "按住刹车  坡顶松开" if mobile else "按住 LT   坡顶松开" if gamepad else "按住 S   坡顶松开"
	elif c.reward>0:
		tip = "耐久 +1" if c.repair else "氮气 +15"
		col = MINT
	elif c.sling>0:
		tip = "尾流冲刺"
		col = MINT
	elif r.run.lights:
		var lights = r.run.lights
		if lights.remaining>0.:
			tip = lights.feedback
			col = GREY if lights.missed else YELLOW if lights.last_gold else MINT
		elif lights.widened: tip = "下一组门已加宽"
	elif r.caps and r.solo and c.s>55. and c.s<145. and c.magnet<=0. and c.cd<=0. and c.energy>=25. and c.foam<6:
		tip = "点磁铁吸附瓶盖" if mobile else "按 X 吸附瓶盖" if gamepad else "按空格吸附瓶盖"
		col = YELLOW
	elif album.visits<2 and r.caps and c.foam>=6 and c.pops==0 and c.overdrive<=0. and c.s<590. and not c.buffer:
		tip = "集齐 6 盖   点氮气开罐！" if mobile else "集齐 6 盖   按 A 开罐！" if gamepad else "集齐 6 盖   按 SHIFT 开罐！"
		col = MINT
	elif album.visits<2 and not r.solo and r.rank>2 and c.s>28. and c.s<140. and not c.nitro and c.boost<=0 and c.energy>48:
		tip = "按住氮气追上前车" if mobile else "按住 A 追上前车" if gamepad else "按住 SHIFT 追上前车"
		col = YELLOW
	elif r.relay and r.course.left<8. and c.magnet<=0. and c.cd<=0. and c.energy>=25:
		tip = "点磁铁吸附瓶盖  增加时间" if mobile else "按 X 吸附瓶盖  增加时间" if gamepad else "按空格吸附瓶盖  增加时间"
		col = YELLOW
	elif r.run.medal_time>0 and not r.tour:
		tip = r.run.medal_text
		col = YELLOW
	elif r.run.action_time>0 and r.run.combo and not r.caps:
		tip = r.run.action_text+"   +%d   x%.1f"%[r.run.pending,r.run.multiplier()]
		col = YELLOW
	elif not r.forest and c.s>1386 and c.s<1585:
		tip = "靠右穿隧道    近路"
		col = MINT
	elif ui.remaining>0. and ui.message!="右侧近道" and not ui.message.begins_with("命中　"):
		tip = ui.message
	elif c.smoked>0.:
		tip = "烟幕遮挡"
	if not tip: return
	var size := 26 if mobile else 23
	var width := minf(651.,text_width(tip,size)+55.)
	cut(Rect2(mid-width*.5,y-23,width,49),SMOKE)
	fit(mid,y-1,tip,width-22,size,col,.5)
	if fill>=0.: bar(Rect2(mid-width*.5+12.,y+20,width-24.,7.),fill,col)

func _rush() -> void:
	if ui.motion_level==0 or (c.overdrive<=0. and c.sling<=0. and c.drift_flash<=0.): return
	var f := smoothstep(.0,.24,maxf(c.drift_flash,maxf(c.overdrive,c.sling)))*(.53 if ui.motion_level==1 else 1.)
	if f<.025: return # Avoid subpixel triangles as the trails fade.
	var center := Vector2(mid,p.size.y*.47)
	var reach := p.size*.59
	for j in (22 if mobile else 34):
		var angle := j*2.399963+1.075
		var ray := Vector2(cos(angle),sin(angle))
		var amount := fposmod(t*(1.6+float(j%4)*.27)+float(j)*.72,1.)
		var shade := MINT if j%3 else PAPER
		var end := center+ray*reach*(.80+amount*.57)
		var head := end-ray*reach*(.16+.24*amount)
		var v := ray.orthogonal()*(1.2+float(j%4)*.59)*f
		poly([head,end+v,end-v],Color(shade,.39*sin(amount*PI)*f))

func _feedback() -> void:
	var u := (t-burst_start)/.94
	if burst=="" or u<0 or u>=1.: return
	var fade := clampf(minf(u*12.,(1.-u)*4.),.0,1.)
	var size := 32 if burst_priority>2 else 26
	var d := text_width(burst,size)
	var x := mid+323.
	if mobile:
		# Keep the entire message between the driver and the largest skill buttons.
		x = minf(x+12.*smoothstep(.0,.26,u),right-411.-d)
	var y := area.get_center().y+(41. if mobile else 71.)-u*53.
	var tint := Color(burst_tint,fade)
	title_at(Vector2(x,y),burst,size,tint)
	var tail := Vector2(x-3.,y+size*.68)
	line(tail,tail+Vector2.RIGHT*d*smoothstep(.0,.19,u),tint,2.3)
	if r.course and r.course.timed and c.cap_timer>0. and c.cap_star>0.:
		label(x+4,y+41,"+%.1f s"%(3.*r.course.extra),24,Color(PAPER,fade),0.,DIGIT,true)

func _collect() -> void:
	for i in range(pickups.size()-1,-1,-1):
		var cell := pickups[i]
		var f: float = (t-cell.t)/.39
		if f<0 or f>=1.:
			pickups.remove_at(i)
			continue
		var start := Vector2(mid+cell.lane*54.,area.get_center().y+105)
		var end := speed_center
		var u := smoothstep(.0,1.,f)
		var a := start.lerp(end,u)+Vector2(80. if mobile else 0.,-115.)*sin(PI*f)
		var z := start.lerp(end,maxf(.0,u-.12))+Vector2(80. if mobile else 0.,-115.)*sin(PI*maxf(.0,f-.073))
		var tint := MINT if cell.star else YELLOW
		line(z,a,Color(tint,.61),3.6)
		cap(a,11.+sin(PI*f)*4.,cell.star)
