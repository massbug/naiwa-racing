extends "res://ui/stickers.gd"
## LAN is a garage page. Only the editable address needs a native control.
var session
var input := LineEdit.new()
var status := ""
var addresses := ""
var x := 0.
var y := 0.
var span := 600.

func open(net,reason: String) -> void:
	session = net
	status = reason
	session.changed.connect(refresh)
	input.placeholder_text = "输入房主 IP 地址"
	input.max_length = 15
	input.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_NUMBER_DECIMAL
	input.add_theme_font_override("font",BOLD)
	input.add_theme_font_size_override("font_size",28)
	for state in ["normal","focus"]:
		input.add_theme_stylebox_override(state,StyleBoxEmpty.new())
	input.add_theme_color_override("font_color",PAPER)
	input.add_theme_color_override("font_placeholder_color",GREY)
	input.add_theme_color_override("caret_color",ORANGE)
	input.text_submitted.connect(_join)
	p.add_child(input)
	ui._page("lan")
	session.browse()

func close() -> void:
	input.hide()
	input.queue_free()
	session.changed.disconnect(refresh)

func refresh() -> void:
	input.visible = not session.peer
	if session.host and addresses.is_empty():
		var ips := PackedStringArray()
		for ip in IP.get_local_addresses():
			if ":" in ip or ip.begins_with("127."): continue
			if ip.begins_with("192.168.") or ip.begins_with("10."): ips.insert(0,ip)
			else: ips.append(ip)
		addresses = "    /    ".join(ips.slice(0,4))
	p.queue_redraw()

func _join(ip: String) -> void:
	if not session.peer and session.join(ip.strip_edges())!=OK: status = "请输入有效的 IPv4 地址"

func command(cmd: String,value: int) -> void:
	match cmd:
		"lan_create":
			if not session.peer and session.create()!=OK: status = "创建失败，请检查端口 35470 是否被占用"
		"lan_join": _join(input.text)
		"lan_found": _join(session.address)
		"lan_car": session.select_car(value)
		"lan_start": session.start()
		"lan_ready": session.toggle_ready()

func draw() -> void:
	begin()
	x = area.position.x+minf(109.,area.size.x*(.034 if mobile else .047))
	y = area.get_center().y-450.
	span = 632. if mobile else 580.
	snowline(x,span)
	if session.ended:
		_results()
		return
	logo(Vector2(x,y+65),.91 if mobile else 1.)
	var right := area.end.x-(x-area.position.x)
	var back := "离开房间" if session.seats.size() else "返回车库"
	var b := Rect2(right-206,y+27,206,76)
	if not mobile: key(b.position.x-55,y+65,"ESC")
	tab(b,"exit" if session.seats.size() else "back","lan_exit",back)
	title_at(Vector2(x,y+158),"局域网对战",60)
	var n: int = session.seats.size()
	if n:
		label(x+span-4,y+160,"%d / 5"%n,39,ORANGE,1.,DIGIT)
	else:
		label(x+span-4,y+160,"2–5 人",30,ORANGE,1.)
	icon("trail" if session.woods else "mountain",x+20,y+238,38,ORANGE)
	label(x+56,y+236,ui.TRACK[int(session.woods)],28)
	line(Vector2(x+212,y+224),Vector2(x+212,y+250),RULE)
	label(x+240,y+237,"%d 趟   %.1f KM"%[Run.LAPS,Race.L*Run.LAPS*.001],24,LIGHT)
	label(x+span-4,y+236,"AI    "+Race.LEVELS[session.pace],25,PAPER,1.)
	line(Vector2(x,y+273),Vector2(x+span,y+273),RULE,1.5)
	if n: _grid()
	elif session.peer:
		label(x,y+363,"正在连接房主…",31)
		button(Rect2(x,y+458,span,82),"取消连接","lan_exit",0,false,28)
	else: _browse()

func _browse() -> void:
	label(x,y+320,"与好友连接同一个 Wi-Fi",27,LIGHT,0.,BODY)
	action(Rect2(x,y+365,span,84),"创建房间","lan_create","",ORANGE,34)
	label(x,y+529,"加入比赛",31)
	var found: bool = not session.address.is_empty()
	var row := Rect2(x,y+573,span,80)
	var hot := found and hit(row,"lan_found")
	cut(row,Color(STORM,.68) if hot else Color(DEEP,.62))
	diamond(Vector2(x+32,y+613),8,ORANGE if found else Color(PAPER,.55+.38*sin(t*4)))
	label(x+58,y+612,"附近房间" if found else "正在搜索附近房间…",25,PAPER if found else GREY)
	if found:
		label(row.end.x-64,y+612,session.address,24,PAPER,1.)
		arrow(Vector2(row.end.x-35,y+613),1,ORANGE)
	var field := Rect2(x,y+676,span-181,80)
	cut(field,Color(DEEP,.72))
	p.draw_rect(Rect2(x,y+754,field.size.x-13,3),ORANGE if input.has_focus() else RULE)
	input.position = field.position+Vector2(23,0)
	input.size = field.size-Vector2(46,0)
	button(Rect2(x+span-166,y+676,166,80),"加入","lan_join",0,true,28)
	if status: fit(x,y+811,status,span,24,TANGERINE)
	else:
		icon("flag",x+16,y+811,28,ORANGE)
		label(x+46,y+810,"空位由 AI 补齐",23,LIGHT,0.,BODY)

func _grid() -> void:
	var ids: Dictionary = session.seats
	var info := "房主 IP    "+addresses if session.host else "点击 AI 车位换车，选好后准备"
	fit(x,y+315,info,span,24,LIGHT)
	for i in 5:
		var idx: int = Race.LINE_UP[i]
		var id = ids.find_key(idx)
		var mine: bool = idx==session.chosen
		var cy := y+390+76*i
		var rect := Rect2(x,cy-35,span,70)
		var hot := id==null and hit(rect,"lan_car",idx)
		var ink := NAVY if mine or hot else PAPER
		cut(rect,ORANGE if mine else PAPER if hot else Color(DEEP,.61))
		var v := Vector2(x+12,cy-34)
		var quad := PackedVector2Array([v+Vector2(11,0),v+Vector2(89,0),v+Vector2(78,68),v+Vector2(0,68)])
		var uv := PackedVector2Array([Vector2(.105,.01),Vector2(.98,.01),Vector2(.89,1.),Vector2(.01,1.)])
		p.draw_colored_polygon(quad,Color.WHITE,uv,ui.FACE[idx])
		label(x+115,cy-1,Race.DRIVERS[idx].name,27,ink)
		label(x+204,cy-1,Race.DRIVERS[idx].vehicle,23,ink,0.,BODY)
		if mine: label(x+span-201,cy-1,"我",23,NAVY)
		var state := "AI  ·  可选" if id==null else "房主" if id==1 else "已准备" if session.ready[id] else "准备中"
		label(x+span-32,cy-1,state,24,GREY if id==null and not hot else ink,1.)
	var bar_rect := Rect2(x,y+762,span,82)
	if session.host:
		if session.can_start(): action(bar_rect,"开始比赛","lan_start","ENTER")
		else:
			cut(bar_rect,Color(STORM,.65))
			label(x+span*.5,y+802,"等待好友加入" if ids.size()==1 else "等待车手准备",29,LIGHT,.5)
	else:
		var ready: bool = session.ready[session.peer.get_unique_id()]
		action(bar_rect,"取消准备" if ready else "准备","lan_ready","ENTER",PAPER if ready else ORANGE)

func _results() -> void:
	var r = session.race
	icon("flag",x+22,y+69,36,ORANGE)
	label(x+61,y+66,ui.TRACK[int(r.forest)]+"    /    局域网对战",25,PAPER,0.,BOLD,true)
	var title := "车辆损毁" if r.me.out else "第 %d 名"%r.rank if r.me.finish else "未完赛"
	title_at(Vector2(x+3,y+154),title,74,ORANGE if r.rank==1 and r.me.finish else PAPER)
	p.draw_rect(Rect2(x,y+236,span,422),Color(DEEP,.58))
	var cols := [.09,.26,.47,.68,.95]
	for j in 5:
		label(x+span*cols[j],y+282,["名次","车手","载具","身份","用时"][j],21,GREY,1. if j==4 else .5)
	for i in 5:
		var car: Dictionary = r.leaders[i]
		var mine: bool = car.idx==session.chosen
		var cy := y+346+i*66
		var ink := NAVY if mine else PAPER
		if mine: cut(Rect2(x-4,cy-30,span+8,60),ORANGE)
		else: line(Vector2(x+16,cy-33),Vector2(x+span-16,cy-33),RULE,1.)
		label(x+span*cols[0],cy,"%02d"%(i+1),29,ink,.5,DIGIT)
		label(x+span*cols[1],cy,car.cfg.name,24,ink,.5)
		label(x+span*cols[2],cy,car.cfg.vehicle,22,ink,.5,BODY)
		label(x+span*cols[3],cy,"我" if mine else "玩家" if car.idx in session.seats.values() else "AI",22,ink,.5)
		if car.finish: label(x+span*cols[4],cy,ui._clock(car.finish),25,ink,1.,DIGIT)
		else: label(x+span*cols[4],cy,"退赛" if car.out else "未完赛",22,ink,1.)
	action(Rect2(x,y+744,span,85),"返回车库","lan_exit","ENTER")
