extends "res://ui/stickers.gd"
## Shared input maps and options. The mobile layout reserves wider targets.
var x := 0.
var y := 0.
var w := 0.
var font := 25
var guide := 0
const MOTION := ["平稳","标准","竞速"]

var options_tab := 0

func draw() -> void:
	begin()
	font = 28 if mobile else 24
	if ui.stage in ["ask_home","ask_again"]:
		_confirm()
		return
	if ui.stage in ["settings","pause"]:
		x = area.position.x+minf(85.,area.size.x*.05)
		y = area.position.y
		w = 610. if mobile else 505.
		snowline(x,w,true)
		if ui.stage=="pause": _pause()
		else: _settings()
		return
	var help: bool = ui.stage=="help"
	var card := modal(Vector2(1300 if help else 1060 if mobile else 850,801),"驾驶指南" if help else "音量调节","back" if help else "mix_close")
	x = card.position.x
	w = card.size.x
	y = card.position.y-4.
	line(Vector2(x,y+102),Vector2(x+w,y+102),RULE,1.)
	if help: _help()
	else: _mixer()

func _confirm() -> void:
	var leave: bool = ui.stage=="ask_home"
	var box := modal(Vector2(824 if mobile else 700,388),"返回车库" if leave else "重新开始","back")
	var at := box.position
	label(at.x,at.y+131,"本局进度不会保留，确定离开吗？" if leave else "本局进度将重置，确定重跑吗？",font,LIGHT)
	var wide := box.size.x*.37
	button(Rect2(at.x,box.end.y-87,wide-15,87),"取消","back",0,false,font)
	action(Rect2(at.x+wide,box.end.y-87,box.size.x-wide,87),"返回车库" if leave else "重新开始","home" if leave else "again","ENTER",ORANGE,31)

func _pause() -> void:
	var game = ui.race
	var mode: String = game.course.level.name if game.course else Run.NAMES[game.run.mode]
	if game.tutorial: mode = "新手教学"
	if game.laps>1: mode += "   /   %d / %d 趟"%[game.me.lap,game.laps]
	var u := minf(1.,area.size.y/900.)
	var h := 85. if mobile else 62.
	var end := area.end.x-65.
	track_header(x,y+68*u,ui.TRACK[int(game.forest)],mode)
	tab(Rect2(end-h-14,y+38,h+14,h),"help","help")
	tab(Rect2(end-2*h-42,y+38,h+14,h),"muted" if ui.mute else "audio","mix")
	headline(x,y+193*u,"教学暂停" if game.tutorial else "比赛暂停",roundi((92 if mobile else 82)*u))
	var cy := y+292*u
	var at := x
	if not game.solo:
		label(at,cy,"第  %d  名"%game.rank,font+3)
		line(Vector2(x+147,cy-15),Vector2(x+147,cy+15),RULE)
		at += 177.
	if game.tutorial:
		label(at,cy,"教学完成" if game.tutorial.step==Race.Tutorial.DONE else "第 %d / %d 步"%[game.tutorial.step+1,Race.Tutorial.DONE],font,MINT)
	else: label(at,cy,ui._clock(game.time),36,PAPER,0.,DIGIT)
	if mobile and ui.heat>=3: fit(x+w,cy,"设备发热",140.,23,ORANGE,1.)
	var row := y+363*u
	var size := 99.*u
	if mobile and ui.heat>=4:
		label(x,row+49,"温度过高，请稍后继续",31,ORANGE)
	else:
		action(Rect2(x,row,w,size),"继续教学" if game.tutorial else "继续比赛","resume","ESC",ORANGE,40 if mobile else 36)
	row += size+22*u
	var items := [["重跑本棒" if game.relay else "重新开始","ask_again","restart"],["驾驶设置","settings","gear"],["返回车库","ask_home","home"]]
	if game.tutorial:
		items = [["重新练习","again","restart"],["驾驶设置","settings","gear"],["返回车库","skip_tutorial","home"]]
	if game.run.mode==Run.FREE: items.push_front(["检查点重试","checkpoint","checkpoint"])
	var step := minf(113. if mobile else 98.,(area.end.y-row-32.)/items.size())
	for entry in items:
		item(Rect2(x,row,w,step-14*u),entry[0],entry[1],entry[2])
		row += step

func _settings() -> void:
	var pad = ui.get("controls")
	var u := minf(1.,area.size.y/900.)
	var size := 86. if mobile else 62.
	var right := area.end.x-62.
	var tab_name := "画面与声音" if options_tab==0 else "驾驶设置"
	headline(x,y+115*u,"驾驶设置" if options_tab==0 else "画面与声音",roundi(74*u))
	tab(Rect2(right-245,y+50,245,size),"gear", "settings_tab",tab_name,1-options_tab)
	var rows := []
	if options_tab==0 and pad:
		rows = [["油门",["手动","自动"],"auto",int(pad.auto_throttle)],["按键大小",["小","标准","大"],"size",pad.button_size],["转向灵敏度",["柔和","标准","灵敏"],"sensitivity",pad.sensitivity]]
		_preview(pad)
	elif options_tab==0:
		rows = [["驾驶视角",ui.CAM,"camera",ui.cam_mode],["镜头动效",MOTION,"motion",ui.motion_level],["落地辅助",ui.ASSISTS,"assist",ui.assist]]
	else:
		rows = [["画面质量",ui.QUALITY,"quality",ui.quality_level]]
		if pad:
			rows.append(["性能模式",["省电","均衡","画质优先"],"performance",pad.performance])
			rows.append(["镜头动效",MOTION,"motion",ui.motion_level])
			rows.append(["落地辅助",ui.ASSISTS,"assist",ui.assist])
		var audio_y := y+size+77.
		var sound_icon := "muted" if ui.mute else "audio"
		var sound_label := "声音关" if ui.mute else "声音开"
		if pad:
			tab(Rect2(right-245,audio_y,245,size),sound_icon,"sound",sound_label)
			tab(Rect2(right-245,audio_y+size+18,245,size),"audio","mix","音量调节")
			audio_y += (size+18.)*2.
		else:
			item(Rect2(x,y+407*u,w,85*u),sound_label,"sound",sound_icon)
			item(Rect2(x,y+509*u,w,85*u),"音量调节","mix","audio")
		if ui.race==null:
			tab(Rect2(right-245,audio_y,245,size),"play","reel","赛况演示")
			if not pad: tab(Rect2(right-245,audio_y+size+18,245,size),"exit","quit","退出游戏")
	var start := y+(206. if rows.size()>3 else 242.)*u
	var step := (460. if rows.size()<=3 else 496.)*u/maxi(3,rows.size())
	for row in rows:
		var current: int = row[3]
		var choices: Array = row[1]
		label(x,start,row[0],font,GREY)
		var stride := (w+9.)/choices.size()
		for i in choices.size():
			var b := Rect2(x+i*stride,start+31*u,stride-9,minf(74.,step-49*u))
			var hot := hit(b,row[2],i)
			var chosen := i==current
			cut(b,Color(STORM,.81) if hot else Color(MINT,.14) if chosen else Color(LIGHT,.12))
			var at := b.get_center()
			var ink := MINT if chosen else PAPER
			var fs := mini(font,floori(font*(b.size.x-19.)/maxf(1.,text_width(choices[i],font))))
			label(at.x,at.y-1,choices[i],fs,ink,.5)
			if chosen: cut(Rect2(b.position.x,b.end.y-5,b.size.x-10,5),MINT)
		start += step
	action(Rect2(x,y+734*u,w,100*u),"完成","back","ESC",ORANGE,38)

func _preview(pad: Touch) -> void:
	var rect := Rect2(x+w+115,y,area.end.x-x-w-115,area.size.y)
	var scale := minf(1.,rect.size.x/1010.)
	var frame := Rect2(rect.end-rect.size/scale,rect.size/scale)
	var names := Touch.icons_for(ui.current,ui.discipline,ui.race)
	var zones := pad.zones_for(frame,ui.current,names.has("alt"))
	var index := 0
	for name in zones:
		var zone: Rect2 = zones[name]
		var at := rect.end+(zone.get_center()-frame.end)*scale
		var r := zone.size.x*.5*scale
		hit(Rect2(at-Vector2.ONE*r,Vector2.ONE*r*2),"test_key",index)
		var on := held("test_key",index)
		var tone := MINT if name=="nitro" else PAPER
		circle(at,r,ORANGE if on and name!="stick" else Color(DEEP,.45))
		arc(at,r,0.,TAU,Color(tone,.65),2.)
		if name=="stick":
			var delta: Vector2 = (ui.cursor-at).limit_length(r*.68) if on else Vector2.ZERO
			circle(at+delta,r*.34,ORANGE if on else Color(PAPER,.55))
		else: icon(names[name],at.x,at.y,r*1.1,NAVY if on else tone)
		index+=1
	label(rect.end.x-67,rect.position.y+202,"键位预览    /    点按或拖动试试",25,PAPER,1.,BOLD,true)

func _mixer() -> void:
	var mix = ui._mix
	var note := "上下选择   左右调节   X 试听   Y 静音" if gamepad else "拖动滑杆试听，默认音量 80%" if mobile else "↑ ↓  选择    A D  调节    空格  试听"
	label(x,y+157,"已静音" if ui.mute else note,23,TANGERINE if ui.mute else GREY)
	button(Rect2(x+w-190,y+126,190,64),"开启声音" if ui.mute else "静音","sound",int(not ui.mute),ui.mute,font)
	ui._meter_x = x+w*.58-ui.METER_WIDTH*.5
	for i in mix.KEYS.size():
		var cy: float = y+240.+61.*i
		var rect := Rect2(x,cy-29,w,58)
		var hot := hit(rect,"mix_row",i)
		var active: bool = ui._focus==i or hot
		var tint := ORANGE if active else LIGHT
		if active: cut(rect,OCEAN)
		label(x+20,cy-1,mix.NAMES[i],font,PAPER)
		var value: float = mix.value[i]*.01
		var pos := Vector2(ui._meter_x,cy)
		bar(Rect2(pos-Vector2(0,5),Vector2(ui.METER_WIDTH,10)),value,tint)
		var knob: Vector2 = pos+Vector2.RIGHT*value*ui.METER_WIDTH
		circle(knob,19. if mobile else 14.,NAVY)
		circle(knob,16. if mobile else 11.,tint)
		label(x+w-28,cy-2,"%d%%"%mix.value[i],font,tint,1.)
	button(Rect2(x,y+618,w*.4-17,80),"恢复默认","mix_reset",0,false,font)
	action(Rect2(x+w*.4,y+618,w*.6,80),"完成","mix_close","ENTER")

func _help() -> void:
	var list := ["基本操作","驾驶技巧","车手技能"]
	for j in 3:
		var step := (w+15.)/3.
		button(Rect2(x+step*j,y+132,step-15,68),list[j],"guide",j,j==guide,font)
	match guide:
		0: _keys()
		1: _techniques()
		2:
			var cfg: Dictionary = Race.DRIVERS[ui.current]
			var at := Vector2(x+165,y+402)
			cut(Rect2(at-Vector2(159,117),Vector2(318,234)),Color(STORM,.37))
			p.draw_texture_rect(ui.FACE[ui.current],Rect2(at.x-127,at.y-117,254,234),false)
			title_at(Vector2(at.x,at.y+161),cfg.name,46,PAPER,.5)
			icon(cfg.icon,x+398,y+286,54,ORANGE)
			label(x+448,y+283,cfg.skill,40,PAPER)
			if cfg.alt:
				icon("cloud" if ui.current==0 else "rope",x+789,y+286,44,ORANGE)
				label(x+839,y+283,cfg.alt,34,PAPER)
			var first: String = ui.HINTS[ui.current][0]
			if mobile or gamepad: first = first.replace("按空格","按 X " if gamepad else "点主技能")
			label(x+378,y+382,first,26,PAPER)
			var hint: String = ui.HINTS[ui.current][1]
			if mobile or gamepad: hint = hint.replace("按 F","按 Y" if gamepad else "用副技能")
			label(x+378,y+436,hint,26,PAPER)
			label(x+378,y+531,"巡游的单人瓶盖赛中，主技能换成磁铁。",26,MINT)
			label(x+378,y+584,"花 25 氮气，在 2.7 秒内吸附附近的瓶盖。",24,GREY)
	var tabs := "方向键切换    Y  手柄振动"+("开" if ui.pad.vibration else "关") if gamepad else "点击标签切换" if mobile else "A D  切换指南"
	label(x,y+686,tabs,21,GREY)
	button(Rect2(x+w-248,y+649,248,71),"知道了","back",0,true,font,ORANGE)

func _keys() -> void:
	var rows := [
		["油门 / 刹车","W / S","右下油门 / 右侧刹车" if mobile and not ui.controls.auto_throttle else "自动油门 / 右侧刹车"],
		["转向 / 漂移","A D / 转向 + S","左摇杆 / 转向加刹车"],
		["氮气 / 开罐","按住 SHIFT","按住闪电"],
		["主技能 / 副技能","空格 / F","右侧技能键"],
		["回望 / 视角","按住 R / C 或 1–4","后视镜 / 右上相机"],
		["暂停 / 重开","ESC / 退格键","暂停菜单"],
		["自由速降重试","B","右侧重试"],
		["切换车手","A D 或 1–5","点头像或左右滑动"],
		["更换赛道 / 赛制","Q E / T","点赛道卡片"],
		["巡游 / 接力 / 换装","J / K / Y","赛道卡片 / 换装"],
		["画质 / 静音","G / M","画面与声音"],
		["全屏 / 隐藏界面","F11 / H","点空白区拖动视角"]
	]
	if not mobile and ui.race and ui.race.tutorial:
		rows[5][1] = "P / 退格键"
		rows[11] = ["跳过教学","ESC"]
	if gamepad:
		rows = [
			["油门 / 刹车","RT / LT"],["转向 / 漂移","左摇杆 / 转向 + LT"],
			["氮气 / 开罐","A"],["主技能 / 副技能","X / Y"],
			["回望 / 切视角","按住 LB / RB"],["暂停 / 重跑","START / 暂停后按 X"],
			["自由速降重试","X"],["切换车手","LB / RB"],
			["选项 / 确认","方向键 / A"],["巡游 / 接力 / 换装","X / Y / L3"],
			["出发 / 返回","START / B"],["空中转体 / 翻转","左摇杆左右 / 上下"]]
	for i in rows.size():
		var v := Vector2(x+(i/6)*(w*.5+19),y+261.+(i%6)*62.)
		var left: String = "自由视角" if mobile and i==11 else rows[i][0]
		label(v.x,v.y,left,24,PAPER)
		fit(v.x+w*.5-24,v.y,rows[i][2 if mobile else 1],310.,24,ORANGE,1.)
		line(v+Vector2(0,29),v+Vector2(w*.5-24,29),OCEAN)

func _techniques() -> void:
	var notes := [
		["弹射起步","在倒计时的最后一拍，看到橙色笔刷，再按氮气。"],
		["开罐冲刺","6 盖开罐。落后超 58 米吃完整组直接充满。星盖抵 3 枚。"],
		["尾流超车","紧跟前车至尾流蓄满，向侧面切出。超车修复一格耐久。"],
		["漂移出弯","转弯按刹车，蓝、橙、紫三级蓄力。松开加速，反打救车。"],
		["跳台蓄力","上坡前回正方向并按住刹车，在坡顶松开。"],
		["空中特技","起飞后松开原方向，左右转体、上下翻转，一圈后回中。"]
	]
	for j in notes.size():
		var v := Vector2(x+24,y+263.+61.*j)
		label(v.x,v.y,notes[j][0],26,ORANGE)
		label(v.x+221,v.y,notes[j][1],25,MILK,0.,BODY)
		line(v+Vector2(0,30),v+Vector2(w-46,30),OCEAN)
