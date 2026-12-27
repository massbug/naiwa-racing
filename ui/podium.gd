extends "res://ui/stickers.gd"
## Time gaps, event results and live podium camera.
var book: Album
var r
var c: Dictionary
var run
var x := 0.
var y := 0.
var span := 591.
var start := 0.
var age := 0.

func open(game) -> void:
	start = ui.anim
	book = ui.album
	r = game
	c = r.me
	run = r.run

func draw() -> void:
	begin()
	age = maxf(.0,t-start)
	x = area.position.x+minf(119.,area.size.x*(.034 if mobile else .047))
	y = area.get_center().y-450.
	span = 644. if mobile and area.size.x>=1760. else 578.
	var champ: bool = (r.tour and r.tour.flags==7) or (not r.solo and r.rank==1 and not c.out)
	if r.cup and r.cup.final: champ = r.cup.place==1 and r.cup.totals[c.idx]>0
	if champ or book.new_hat>0 or (not r.tour and ui._won()): _paper()
	snowline(x,span)
	if ui.stage=="ranking":
		_ranking()
		return
	if not r.solo and not r.relay and not r.tour and not r.cup:
		_classic()
		return
	# Only the title slides in. Results and rematch targets never move under a pointer.
	var line1: String = ui.TRACK[int(r.forest)]+"    /    "+Run.NAMES[run.mode]
	var title: String = ui._result_title()
	if r.tour:
		line1 = "汽水巡游   /   第 %02d 站    "%(r.tour.id+1)+r.tour.level.name
		title = "时间到" if r.tour.expired else "下次再战" if not r.tour.flags else "三星通关" if r.tour.flags==7 else "本站完成"
	if r.relay:
		line1 = "续杯接力    /    第 %02d 棒    "%r.relay.leg+ui.TRACK[int(r.forest)]
		title = "接力成功" if r.relay.passed else "时间到"
	if r.laps>1: line1 += "    /    %d 圈    %.1f KM"%[r.laps,Race.L*r.laps*.001]
	if c.out and not r.cup: title = "车辆损毁"
	icon("flag",x+22,y+69,36,ORANGE)
	label(x+61,y+66,line1,25,PAPER,.0,BOLD,true)
	var px := mini(76,floori((span-35)/maxf(2.,title.length())))
	var k := 1.-smoothstep(.0,.25,age)
	var w := text_width(title,px)
	title_at(Vector2(x+3+23.*k,y+154.),title,px,ORANGE if champ else PAPER)
	if w<span*.64:
		var tag := "第 %d 名"%r.rank if r.tour and not r.solo and not c.out else "新纪录" if not c.out and (r.tour.record if r.tour else ui._won()) else ""
		if tag!="":
			cut(Rect2(x+span-145,y+139,141,46),ORANGE)
			label(x+span-75,y+160,tag,24,NAVY,.5)
	var b := Rect2(x,y+230,span,413)
	p.draw_rect(b,Color(DEEP,.43))
	p.draw_rect(Rect2(b.position,Vector2(span,1.)),RULE)
	p.draw_rect(Rect2(x,b.end.y,span,1.),RULE)
	if r.relay: _relay()
	elif r.tour: _visit()
	elif r.cup: _cup()
	elif r.solo: _solo()
	_next_goal()
	_controls()
	_prize()

func _row(cy: float,mine: bool) -> Color:
	if mine:
		cut(Rect2(x,cy-25,span,50.),ORANGE)
		return NAVY
	line(Vector2(x+18,cy+25),Vector2(x+span-18,cy+25),Color(PAPER,.11),1.)
	return PAPER

func _classic() -> void:
	var u := minf(1.,area.size.y/900.)
	y = area.position.y
	track_header(x,y+72*u,ui.TRACK[int(r.forest)],Run.NAMES[run.mode]+"   /   %d 圈    %.1f KM"%[r.laps,Race.L*r.laps*.001])
	tab(Rect2(area.end.x-318,y+46,253,88 if mobile else 64),"rank","ranking","完整排名")
	var title: String = ui._result_title()
	var champ: bool = r.rank==1 and not c.out
	var size := mini(137 if champ else 105,floori((span-25.)/title.length()))
	var slide := 23.*(1.-smoothstep(.0,.25,age))
	var pos := Vector2(x+slide,y+214*u)
	if champ:
		title_at(pos+Vector2(7,7),title,size,ORANGE)
		icon("crown",pos.x+size*1.87,pos.y-size*.63,78.,ORANGE)
	title_at(pos,title,size)
	if not c.out and ui._won(): tape(x+span-167,y+236*u,"新纪录",30)
	var cy := y+369*u
	var time_string: String = "%d M"%Race.distance(c) if c.out else ui._clock(c.finish)
	var px := 79 if mobile else 68
	label(x,cy,time_string,px,PAPER,0.,DIGIT,true)
	var gap := ""
	if not c.out and r.rank==1 and r.leaders.size()>1 and r.leaders[1].finish>0.:
		gap = "领先  %.2f s"%(r.leaders[1].finish-c.finish)
	elif not c.out and r.rank>1:
		gap = "差距  +%.2f s"%(c.finish-r.leaders[0].finish)
	fit(x+span,cy+11,gap,span-text_width(time_string,px,DIGIT)-10,28 if mobile else 24,MINT,1.)
	fit(x,y+428*u,"瓶盖  %d      开罐  %d 次      极速  %d KM/H"%[c.caps,c.pops,roundi(run.peak*3.6)],span,24 if mobile else 21,LIGHT)
	_goals(y+501*u)
	_prize(true)
	_controls()

func _goals(cy: float) -> void:
	var targets := Run.targets(c.idx,r.forest)
	var all_bits: int = run.collected|(0 if c.out else run.earned)
	line(Vector2(x,cy-36),Vector2(x+span,cy-36),RULE,1.5)
	line(Vector2(x,cy+36),Vector2(x+span,cy+36),RULE,1.5)
	for i in 3:
		var done: bool = all_bits&(1<<i)
		var fresh: bool = all_bits & ~run.collected & (1<<i)
		var offset := x+span*.37*i
		var bump := 6.*sin(PI*minf(age*2.,1.)) if fresh else 0.
		icon("ok" if done else "star",offset+16.,cy,30.+bump,MINT if done else GREY)
		label(offset+40.,cy,targets[i],25 if mobile else 22,PAPER if done else GREY)

func _ranking() -> void:
	var box := modal(Vector2(974 if mobile else 848,711),"完整排名","back")
	x = box.position.x
	span = box.size.x
	var start_y := box.position.y+116.
	var peak: float = r.leaders[0].finish
	var offsets := [.07,.22,.47,.76,.96]
	for i in 5:
		label(x+span*offsets[i],start_y,["名次","车手","载具","用时","差距"][i],21,GREY,.5 if i<3 else 1.)
	for i in r.leaders.size():
		var driver: Dictionary = r.leaders[i]
		var cy: float = start_y+57.+i*72.
		var ink := _row(cy,driver.idx==c.idx)
		label(x+span*offsets[0],cy,"%02d"%(i+1),30,ink,.5,DIGIT)
		var pos: float = x+span*offsets[1]
		p.draw_texture_rect(ui.FACE[driver.idx],Rect2(pos-55,cy-22,52,43),false)
		label(pos+30,cy,driver.cfg.name,24,ink,.5)
		label(x+span*offsets[2],cy,driver.cfg.vehicle,23,ink,.5,BODY)
		label(x+span*offsets[3],cy,"退赛" if driver.out else ui._clock(driver.finish),28,ink,1.,BOLD if driver.out else DIGIT)
		label(x+span*offsets[4],cy,"+%.2f"%(driver.finish-peak) if i and not driver.out else "-",24,ink,1.,DIGIT)
	action(Rect2(x,box.end.y-82,span,82),"返回","back","ESC")

func _cup() -> void:
	var starts := [.087,.24,.565,.675,.794,.924]
	var cup = r.cup
	for j in 6:
		label(x+span*starts[j],y+265,["总排名","车手","本站用时","首站","决赛","总分"][j],19,GREY,.5 if j!=2 else 1.)
	for i in 5:
		var id: int = cup.order[i]
		var item: Dictionary = r.cars[id]
		var mine := id==int(c.idx)
		var cy := y+317+i*52.
		var ink := _row(cy,mine)
		var vals := [str(i+1),item.cfg.name,ui._clock(item.finish) if item.finish else "退赛",
			str(cup.previous(id) if cup.final else cup.gains[id]),str(cup.gains[id]) if cup.final else "-",str(cup.totals[id])]
		for j in 6:
			var font := BOLD if j==1 or (j==2 and not item.finish) else DIGIT
			label(x+span*starts[j],cy,vals[j],27 if j==5 else 23,ink,.5 if j!=2 else 1.,font)
	_divider(y+563.)
	var text := "按名次得 10、7、5、3、1 分，退赛 0 分。"
	if cup.final: text = "本届积分 %d / 20    历史最佳 %d 分"%[cup.totals[c.idx],roundi(ui.record)]
	fit(x+span*.5,y+600,text,span-60.,23,LIGHT,.5)

func _divider(at: float) -> void:
	line(Vector2(x+20,at),Vector2(x+span-20,at),RULE,1.)

func _solo() -> void:
	var racing: bool = run.mode in [Run.TIME,Run.FREE]
	var watch: String = ui._clock(c.finish) if racing else str(run.score)
	label(x+42,y+276,"本次用时" if racing else "特技得分" if run.mode==Run.STYLE else "追光得分",24,LIGHT)
	label(x+span-43,y+306,watch,68,PAPER,1.,DIGIT)
	var detail: Array = [["最高时速","%d KM/H"%roundi(run.peak*3.6)],["成功飞跃",str(c.good)],["最长腾空","%.2f s"%run.longest_air]]
	if racing and c.first_time>0. and c.finish>c.first_time:
		# Subtract the displayed splits so both rows add up to the displayed total.
		var second := (roundi(c.finish*100.)-roundi(c.first_time*100.))*.01
		detail = [["第 1 圈",ui._clock(c.first_time)],["第 2 圈",ui._clock(second)],detail[0]]
	elif run.mode==Run.STYLE:
		detail = [["最高连击",str(run.longest)],["完美落地",str(c.perfect)],["漂移加速",str(c.drifts)]]
	elif run.lights:
		var l = run.lights
		detail = [["穿过光门","%d / %d"%[l.hits,l.rows.size()*r.laps]],["其中金门",str(l.gold)],["最高连击",str(l.longest)]]
	for j in 3:
		var cy := y+405.+j*62.
		line(Vector2(x+39,cy-30),Vector2(x+span-39,cy-30),Color(LIGHT,.24))
		label(x+43,cy,detail[j][0],23,LIGHT)
		label(x+span-43,cy,detail[j][1],29,PAPER,1.,DIGIT)
	_divider(y+569.)
	if run.mode==Run.FREE:
		label(x+40,y+605,"自由练习不计入纪录",22,GREY)
	else:
		label(x+40,y+605,"个人最佳",22,GREY)
		label(x+span-43,y+605,ui._record_text(),30,PAPER,1.,DIGIT)

func _relay() -> void:
	var leg: Relay = r.relay
	label(x+38,y+273.,"累计里程",25,LIGHT)
	label(x+span-40,y+302,"%.3f KM"%(leg.distance*.001),56,PAPER,1.,DIGIT)
	var drink: String = Relay.FLAVOURS[leg.chosen][0]
	if leg.kept>=0: drink += " + "+Relay.FLAVOURS[leg.kept][0]
	var rows := [["本棒配方",drink],["收集瓶盖","%d 枚"%c.caps],["累计加时","+ %.1f 秒"%(leg.course.credit+leg.extra*c.caps)]]
	for i in rows.size():
		var cy := y+385.+64.*i
		line(Vector2(x+38,cy-32),Vector2(x+span-38,cy-32),Color(LIGHT,.22))
		label(x+38,cy,rows[i][0],23,LIGHT)
		label(x+span-38,cy,rows[i][1],24,PAPER,1.)
	_divider(y+565.)
	label(x+38,y+603,"下棒保留" if leg.passed else "最远里程",22,GREY)
	if leg.passed:
		var carry: String = Relay.FLAVOURS[leg.chosen][0]+"    + %.1f 秒"%minf(leg.course.left,Relay.BANK)
		label(x+span-38,y+603,carry,25,MINT,1.)
	else:
		label(x+span-38,y+603,"%.3f KM"%(leg.best*.001),32,PAPER,1.,DIGIT)

func _visit() -> void:
	var visit: Tour = r.tour
	for i in 3:
		var cy := y+289.+i*84.
		var gained: int = visit.flags & (1<<i)
		var previous := visit.start_flags & (1<<i)
		var u := clampf((age-.09*i)*3.,0.,1.)
		var punch := sin(PI*u) if gained and not previous else 0.
		var pos := Vector2(x+64,cy)
		star(pos,18.+punch*4.,ORANGE if gained or previous else STORM,NAVY,1.2)
		label(x+115,cy,Tour.label(visit.id,i),25,PAPER)
		var result := "本局达成" if gained else "已获得" if previous else visit.progress(r,i) if i else "未完成"
		if not previous and gained: result = "新星 +1"
		fit(x+span-33,cy,result,155.,22,MINT if gained else GREY,1.)
	_divider(y+512.)
	label(x+36,y+551,"本次用时" if visit.flags else "本次里程",22,GREY)
	var word: String = ui._clock(c.finish) if visit.flags else "%d M"%int(c.s)
	label(x+span-42,y+550,word,32,PAPER,1.,DIGIT)
	label(x+36,y+606,"巡游星星",22,GREY)
	label(x+span-42,y+604,"%d / 36"%book.stars,31,PAPER,1.,DIGIT)
	if book.gained: label(x+span-192,y+604,"+%d"%book.gained,29,MINT,1.,DIGIT)

func _next_goal() -> void:
	var hint := ""
	if r.relay:
		hint = "接力已保存，下一棒    "+ui.TRACK[int(not r.forest)] if r.relay.passed else "距离走完本棒还差 %d 米。下次从第一棒出发。"%ceili(Race.L-c.s)
	elif r.tour:
		if r.tour.expired: hint = "多走瓶盖线。技能磁铁能吸到邻近的瓶盖。"
		elif c.out: hint = "攒满 6 盖，等攻击来袭时开罐。"
		elif r.tour.flags and r.tour.id+1<Tour.STOPS.size(): hint = "下一站    "+Tour.STOPS[r.tour.id+1].name
		elif book.stars==36: hint = "集齐全部 36 颗星，皇冠属于你！"
		else: hint = "星星可以分次拿。回到巡游地图补齐目标。"
	elif r.cup:
		hint = "同分时按决赛名次排名" if r.cup.final else "首站已保存，下一站倒序发车。"
		if r.cup.final and ui.cup_place>0:
			hint = "车手最佳   第 %d 名      冠军车手   %d / 5"%[ui.cup_place,ui.crowns]
	elif c.out:
		hint = "下次试试贴近前车蓄尾流，变线超车能修复耐久。"
	elif run.lights:
		var tier: int = run.lights.tier(run.score,r.laps)
		hint = "全部奖牌已到手，挑战全线连击。" if tier>=3 else "距"+["铜牌","银牌","金牌"][tier]+"还差 %d 分"%(run.lights.TIERS[tier]*r.laps-run.score)
	elif run.mode==Run.TIME and ui._previous_best>0.:
		hint = "比上次纪录快 %.2f 秒"%absf(ui._previous_best-c.finish) if ui._won() else "距个人最佳还差 %.2f 秒"%maxf(0.,c.finish-ui.record)
	elif run.mode==Run.STYLE: hint = "转满一圈，在落地前松开方向收势。"
	else: hint = "试试巡游，收集星星解锁车手装饰。"
	fit(x+span*.5,y+686,hint,span-12.,23,PAPER,.5)

func _controls() -> void:
	var onward: bool = r.tour and r.tour.flags and book.open(r.tour.id+1)
	var primary := "下一站" if onward else "再跑一局"
	if r.relay: primary = "选择下一罐" if r.relay.passed else "再来一次接力"
	if r.cup: primary = "再战双峰杯" if r.cup.final else "进入决赛"
	var w := 194. if mobile else 172.
	var h := 100. if mobile else 92.
	var top := area.end.y-h-67.
	action(Rect2(x,top,span-w-16,h),primary,"advance" if onward else "again","ENTER",ORANGE,37 if mobile else 32)
	button(Rect2(x+span-w,top,w,h),"返回车库","home",0,false,27 if mobile else 24)
	var second := Rect2(area.end.x-347,area.end.y-138,285,76)
	var next: int = r.suggested_pace()
	if next>=0:
		var callout: String = ("挑战" if next>r.pace else "切到")+Race.LEVELS[next]+"对手"
		tab(second,"flag","rematch",callout if mobile or gamepad else callout+"    Z")
	else:
		tab(second,"restart" if onward else "mountain","again" if onward else "tour","重试本站" if onward else "巡游地图")

func _prize(inline_reward:=false) -> void:
	var fresh := book.new_hat
	var offer := book.next_hat()
	var reward := fresh>=1
	var b := Rect2(area.end.x-427,area.end.y-250,365,88)
	var cmd := "prize" if reward or offer<0 else "tour"
	if inline_reward:
		var u := minf(1.,area.size.y/900.)
		b = Rect2(x,y+568*u,span,104*u)
	var hot := hit(b,cmd)
	var phrase: String = "新装饰   "+Album.LABELS[fresh] if reward else "全套装饰已收集" if offer<0 else "下一件   "+Album.LABELS[offer]
	var sub := "去换装" if reward or offer<0 else "完赛领取" if offer==1 else "巡游还差 %d 颗星"%(Album.COSTS[offer]-book.stars)
	if inline_reward:
		var mid := b.get_center().y
		cut(b,MINT if hot else Color("e8eee9"))
		var at := Vector2(x+68,mid)
		star(at,44.,ORANGE,ORANGE,.0,.18)
		icon("can",at.x,at.y,64,NAVY)
		label(x+134,mid-21,"新装饰" if reward else "下一件" if offer>=0 else "换装",20,STORM)
		fit(x+134,mid+15,Album.LABELS[fresh] if reward else Album.LABELS[offer] if offer>=0 else phrase,span-310.,31,NAVY)
		fit(b.end.x-63,mid,sub,153.,22,NAVY,1.)
		icon("arr",b.end.x-36,mid,26.,NAVY)
		return
	var tone := NAVY if hot else ORANGE if reward else PAPER
	cut(b,ORANGE if hot else Color(DEEP,.69))
	var loc := Vector2(b.position.x+48,b.get_center().y)
	if reward or offer<0:
		ui._crown(loc.x,loc.y,18.,tone)
	else:
		star(loc,17.,tone,NAVY,.0)
	fit(loc.x+38,loc.y-17,phrase,221.,23,tone)
	label(loc.x+38,loc.y+16,sub,20,NAVY if hot else LIGHT,.0,BODY)
	arrow(Vector2(b.end.x-34,loc.y),1,tone,8.,3.)

func _paper() -> void:
	if age>3.8: return
	for i in (23 if mobile else 39):
		var u := age*(.31+.039*(i%9))-.014*(i%18)
		if u<0 or u>1.13: continue
		var phase := 11.*i+t*4.12
		var v := area.position+Vector2(fposmod(i*.418,1.)*area.size.x+48.*sin(phase),area.size.y*u-21.)
		var col: Color = [ORANGE,LIGHT,MILK,YELLOW][i%4]
		line(v,v+Vector2(10.*cos(phase),16.*sin(phase)),col,2.+2.*absf(sin(phase*1.81)))
