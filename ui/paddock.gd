extends "res://ui/stickers.gd"
## Garage rail, event map and equipment. Hit regions include the safe area.
const VIEWS := ["pass","descent","alpenglow","grove","bridge","twilight"]
var views := {}
var x := 0.
var y := 0.
var span := 0.
var profiles: Array[PackedVector2Array] = []
var drop := PackedInt32Array()

func _init(view) -> void:
	super(view)
	# Use the actual surface samples, including the shelves of the upper pass.
	var route := Race.Track.new()
	for forest in [false,true]:
		route.setup(forest)
		var path := PackedVector2Array()
		var start := route.height(0.)
		drop.append(route.vertical_drop)
		for m in range(0,Race.L+1,20):
			path.append(Vector2(float(m)/Race.L,(start-route.height(m))/route.vertical_drop))
		profiles.append(path)

func draw() -> void:
	begin()
	x = area.position.x+minf(109.,area.size.x*(.034 if mobile else .047))
	y = area.get_center().y-450.
	span = clampf(area.size.x*.327,565.,646.) if mobile else 492.
	match ui.stage:
		"menu": _garage()
		"events": _events()
		"closet": _closet()
		"tour": _tour()
		"relay": _relay()

func _garage() -> void:
	span = 610. if mobile else 498.
	x = area.position.x+minf(86.,area.size.x*.051)
	var origin := area.position.y
	var height := area.size.y
	var edge := area.end.x-62.
	var h := 88. if mobile else 58.
	var side := 97. if mobile else 72.
	snowline(x,span)
	logo(Vector2(x,origin+68.),.87)
	for entry in [["settings","gear",""],["help","help",""],["lan","group","联机"],["tutorial","play","新手教学"]]:
		var w := side if not entry[2] else side+86.
		if entry[0]=="tutorial": w += 58. if mobile else 44.
		tab(Rect2(edge-w,origin+36.,w,h),entry[1],entry[0],entry[2])
		edge -= w+13.
	tab(Rect2(area.end.x-62-side-86,area.end.y-h-55.,side+86,h),"shirt","closet","换装")
	var cfg: Dictionary = ui.DRIVER[ui.current]
	var slide := 18.*pow(ui._select_time/.17,2.)
	var driver_y := origin+height*.238
	var px := 120 if mobile else 109
	headline(x+slide,driver_y,cfg.name,px)
	tape(x+slide+text_width(cfg.name,px)+34.,driver_y+16,cfg.vehicle,33 if mobile else 28)
	var row := origin+height*.36
	var a := x
	for entry: Array in [[cfg.icon,cfg.skill],["rope" if ui.current==2 else "cloud",cfg.alt]]:
		if not entry[1]: continue
		if a>x: line(Vector2(a-19,row-12),Vector2(a-19,row+12),RULE)
		icon(entry[0],a+17,row,39 if mobile else 34,MINT)
		label(a+47,row-1,entry[1],28 if mobile else 24)
		a += 92+text_width(entry[1],28 if mobile else 24)
	_roster(origin+height*.493)
	if not mobile:
		var hint_y := origin+height*.60
		key(x,hint_y,"A")
		key(x+35,hint_y,"D")
		label(x+80,hint_y,"切换车手",18,GREY)
		line(Vector2(x+176,hint_y),Vector2(x+span-3,hint_y),RULE,1.)
	var start_y := area.end.y-60.-(109. if mobile else 99.)
	var track_height := minf(129. if mobile else 114.,height*.134)
	var box := Rect2(x,start_y-track_height-31,span,track_height)
	var hot := hit(box,"events")
	cut(box,Color(STORM,.9 if hot else .55))
	line(box.position+Vector2(18,0),Vector2(x,box.end.y),MINT,5.)
	var at := box.get_center()
	icon("trail" if ui.wood else "mountain",x+57,at.y,65,MINT)
	label(x+112,at.y-18,ui.TRACK[int(ui.wood)],36 if mobile else 32)
	var detail: String = Run.NAMES[ui.discipline]
	if ui.discipline in [Run.CLASSIC,Run.CUP]: detail += "   /   "+Race.LEVELS[ui.album.pace]
	if ui.discipline!=Run.CUP: detail += "   /   %d 趟   %.1f KM"%[Run.LAPS,Race.L*Run.LAPS*.001]
	if ui.discipline==Run.CUP and ui.cup_resume: detail += "   /   决赛"
	fit(x+112,at.y+23,detail,span-178.,26 if mobile else 21,LIGHT,0.,BODY)
	icon("arr",box.end.x-45,at.y,34.,MINT if hot else PAPER)
	action(Rect2(x,start_y,span,area.end.y-60.-start_y),ui._start_label(),"start","ENTER",ORANGE,42 if mobile else 36)

func _roster(cy: float) -> void:
	var step := span*.2
	for i in 5:
		var id: int = Race.LINE_UP[i]
		var active: bool = ui.current==id
		var b := Rect2(x+i*step,cy-step*.55,step,step*1.1)
		var over := hit(b,"car",id)
		var size := Vector2(step-9.,step*(1.0 if active else .88))
		var origin := b.get_center()-size*.5-Vector2(0,4 if over else 0)
		var quad := PackedVector2Array([origin+size*Vector2(.15,0),origin+Vector2(size.x,0),origin+size*Vector2(.85,1),origin+Vector2(0,size.y)])
		var uv := PackedVector2Array([Vector2(.19,0),Vector2(.92,0),Vector2(.80,1),Vector2(.07,1)])
		p.draw_colored_polygon(quad,Color("516978") if active else Color(MILK,.26 if over else .15))
		p.draw_colored_polygon(quad,Color.WHITE if active or over else Color(.79,.84,.88,.72),uv,ui.FACE[id])
		if active:
			quad.append(quad[0])
			p.draw_polyline(quad,PAPER,4.,true)
			var mark := Vector2(b.get_center().x-6.,origin.y+size.y+7.)
			poly([mark+Vector2(-11,0),mark+Vector2(11,0),mark+Vector2(0,12)],ORANGE)
			cut(Rect2(mark.x+size.x*.5-25,mark.y-32,32,28),PAPER)
			icon("ok",mark.x+size.x*.5-9,mark.y-18,23,NAVY)

func _events() -> void:
	var box := modal(Vector2(992 if mobile else 900,minf(818.,area.size.y-16.)),"赛道与赛事","back")
	x = box.position.x
	y = box.position.y
	span = box.size.x
	var step := (span+12.)*.5
	var row := (box.size.y-91.)/8.35
	var px := 28 if mobile else 24
	for j in 2:
		var b := Rect2(x+j*step,y+91,step-12,row-8)
		button(b,ui.TRACK[j],"course",j,j==int(ui.wood),px,MINT)
	var top := y+91+row
	var info := "单站  %.1f KM"%[Race.L*.001] if ui.discipline==Run.CUP else "%d 趟  ×  %.1f KM"%[Run.LAPS,Race.L*.001]
	fit(x+4,top+row*.38,info+"    /    落差  %d M"%drop[int(ui.wood)],span*.50,px-3,LIGHT)
	_profile(Rect2(x+span*.52,top+12,span*.46,row*.45),int(ui.wood))
	top += row*.85
	var width := (span+10.)/3.
	for i in Run.NAMES.size():
		var b := Rect2(x+width*(i%3),top+floori(i/3.)*row,width-10,row-9)
		button(b,Run.NAMES[i],"discipline",i,ui.discipline==i,px,MINT)
	top += row*2.
	button(Rect2(x,top,step-12,row-8),"汽水巡游   %d / 36"%ui.album.stars,"tour",0,false,px)
	button(Rect2(x+step,top,step-12,row-8),"续杯接力   第 %d 棒"%ui.relay.leg,"relay",0,false,px)
	top += row
	var classic: bool = ui.discipline in [Run.CLASSIC,Run.CUP]
	label(x,top+row*.44,"对手" if classic else "落地",px,LIGHT)
	var stride := (span-108.)/3.
	for j in 3:
		button(Rect2(x+117+stride*j,top,stride-9,row-9),Race.LEVELS[j] if classic else ui.ASSISTS[j],"pace" if classic else "assist",j,j==(ui.album.pace if classic else ui.assist),px-1,MINT)
	top += row
	var note: String = "个人最佳    "+ui._record_text()
	if ui.discipline==Run.CUP: note=ui._cup_route()
	if ui.discipline==Run.FREE: note="自由练习不计入纪录"
	if ui.discipline==Run.CLASSIC:
		var targets := Run.targets(ui.current,ui.wood)
		for j in 3:
			var at := Vector2(x+width*j+18,top+row*.41)
			var done: bool = ui.medals&(1<<j)
			icon("ok" if done else "star",at.x,at.y,29,MINT if done else GREY)
			label(at.x+23,at.y,targets[j],px-5,LIGHT)
		top += row*.78
	else: top += row*.35
	fit(x,top+row*.30,note,span,px-4,LIGHT)
	action(Rect2(x,box.end.y-row,span,row),"完成","back","ENTER")

func _profile(b: Rect2,id: int) -> void:
	var points := PackedVector2Array()
	var path := profiles[id]
	for v in path: points.append(b.position+v*b.size)
	for i in range(0,path.size(),24):
		var px := points[i].x
		line(Vector2(px,b.position.y),Vector2(px,b.end.y),Color(PAPER,.16),1.)
	line(Vector2(b.position.x,b.end.y),b.end,RULE,1.2)
	p.draw_polyline(points,ORANGE,2.4,true)
	circle(points[0],3.6,PAPER)
	circle(points[-1],3.6,PAPER)

# Lazy, GPU-compressed track photography. All six views come from the actual
# stages. Keeping only visited shots avoids touching these assets on startup.
func _terrain(woods: bool,night: bool,alternate: bool) -> void:
	var idx := int(woods)*3+(2 if night else int(alternate))
	if not views.has(idx):
		views[idx] = load("res://ui/routes/"+VIEWS[idx]+".jpg")
	var size := Vector2(1600.,900.)*maxf(p.size.x/1600.,p.size.y/900.)
	p.draw_texture_rect(views[idx],Rect2((p.size-size)*.5,size),false)
	p.draw_rect(Rect2(Vector2.ZERO,p.size),Color(DEEP,.36 if not woods else .24))
	p.draw_texture_rect(ui._top,Rect2(0,0,p.size.x,area.size.y*.56),false)
	p.draw_texture_rect(ui._bottom,Rect2(0,p.size.y*.21,p.size.x,p.size.y*.79),false)

func _event_header(left: float,right: float,cy: float,title: String) -> void:
	ui.marks.logo(left,cy,63)
	title_at(Vector2(left+84,cy-4),title,52)
	line(Vector2(left+327,cy-22),Vector2(left+319,cy+22),ORANGE,3.3)
	if not mobile: key(right-259,cy,"ESC")
	tab(Rect2(right-204,cy-36,204,72),"back","back","返回车库")

func _tour() -> void:
	var book: Album = ui.album
	var idx := book.cursor
	var level: Dictionary = Tour.STOPS[idx]
	var active := book.open(idx)
	var night: bool = level.get("night",false)
	_terrain(level.woods,night,idx in [2,3,4,7])
	var mid := area.get_center()
	var left := mid.x-718.
	var top := mid.y-389.
	var right := mid.x+718.
	_event_header(left,right,top+32,"汽水巡游")
	star(Vector2(left+373,top+31),15,ORANGE,NAVY,0.)
	label(left+407,top+30,"%02d / 36"%book.stars,30,PAPER,.0,DIGIT,true)
	# A switchback layout matches keyboard navigation on alternate rows.
	var nodes: Array[Vector2] = []
	for j in 12:
		var col := j%4 if (j/4)%2==0 else 3-j%4
		var loc := Vector2(left+90.+col*215,top+192.+(j/4)*210.+(12. if col%2 else -9.))
		if j:
			var prev := nodes[j-1]
			var target := loc
			if loc.y-prev.y>140.:
				prev.y += 88.
				target.y -= 39.
			var done := book.open(j)
			line(prev,target,Color(DEEP,.53),7.)
			if done: line(prev,target,ORANGE,3.)
			else:
				for n in 14:
					line(prev.lerp(target,n/14.),prev.lerp(target,(n+.58)/14.),Color(PAPER,.55),2.)
			var d := (target-prev).normalized()
			var at := prev.lerp(target,.5)
			var ink := ORANGE if done else LIGHT
			line(at-d*6.+d.orthogonal()*5.,at+d*1.5,ink,2.3)
			line(at-d*6.-d.orthogonal()*5.,at+d*1.5,ink,2.3)
		nodes.append(loc)
	for j in 12:
		var v := nodes[j]
		var unlocked := book.open(j)
		var selected := j==idx
		var hot := hit(Rect2(v.x-91,v.y-60,182,153),"stop",j)
		var tone := ORANGE if selected else PAPER if hot or unlocked else LIGHT
		var bg := ORANGE if selected else Color(NAVY,.86 if unlocked or hot else .68)
		var ink := NAVY if selected else PAPER if unlocked or hot else GREY
		var head := Rect2(v.x-69,v.y-38,138,76)
		cut(head,bg)
		if hot and not selected: line(v+Vector2(-68,37),v+Vector2(56,37),PAPER,2.)
		label(v.x-16,v.y-3,"%02d"%(j+1),45,ink,.5,DIGIT)
		if unlocked:
			icon("trail" if Tour.STOPS[j].woods else "mountain",v.x+32,v.y-1,28,ink)
		else: locks(v+Vector2(32,-2),ink,11.)
		var name: String = Tour.STOPS[j].name
		label(v.x-3,v.y+(63 if unlocked else 59),name,24 if mobile else 22,tone,.5,BOLD,true)
		if not unlocked: continue
		for k in 3:
			var at := v+Vector2((k-1)*27,36)
			var gained: bool = book.flags[j]&(1<<k)
			star(at,11.,ORANGE if gained else STORM,NAVY,2.)
	var b := Rect2(right-557,top+109,557,655)
	p.draw_rect(b,Color(NAVY,.91))
	var ox := b.position.x+39.
	var oy := b.position.y+42.
	var width := b.size.x-78.
	var right_x := ox+width
	p.draw_rect(Rect2(ox,b.position.y,69.,5.),ORANGE)
	label(ox,oy,"第 %02d 站"%[idx+1],24,ORANGE)
	label(right_x,oy,ui.TRACK[int(level.woods)]+("   /   黄昏" if night else "   /   日场"),22,LIGHT,1.)
	title_at(Vector2(ox,oy+76),level.name,49)
	_profile(Rect2(right_x-136,oy+59,134,33),int(level.woods))
	line(Vector2(ox,oy+130),Vector2(right_x,oy+130),RULE,1.3)
	for j in 3:
		var a := Vector2(ox+16,oy+179+j*56)
		var done: bool = book.flags[idx]&(1<<j)
		star(a,15.,ORANGE if done else STORM,ORANGE if done else GREY,1.)
		label(a.x+36,a.y-1,Tour.label(idx,j),26,ORANGE if done else PAPER)
	var note: String = level.tip
	if mobile: note = note.replace("按氮气","点氮气")
	_wrap(ox,oy+366,note,width,23,LIGHT)
	line(Vector2(ox,oy+440),Vector2(right_x,oy+440),RULE,1.)
	var pb := "尚未完赛" if not book.best[idx] else ui._clock(book.best[idx]) as String
	label(ox,oy+472,"个人最佳",22,GREY)
	label(right_x,oy+472,pb,27 if book.best[idx] else 22,PAPER,1.,DIGIT if book.best[idx] else BODY)
	var launch := Rect2(ox,oy+512,width,77)
	if active:
		action(launch,"出发" if not book.flags[idx] else "再跑一次","tour_play","ENTER",ORANGE,32)
	else:
		cut(launch,Color(STORM,.52))
		locks(Vector2(ox+40.,launch.get_center().y),LIGHT,14.)
		label(ox+77.,launch.get_center().y,"先完成第 %02d 站"%idx,25,LIGHT)
	var command := "点选站点" if mobile else "方向键选择     /     A 出发" if gamepad else "方向键选站     /     回车出发"
	label(left+4,top+747,command,22,LIGHT,.0,BODY,true)

func _wrap(start: float,base: float,s: String,width: float,px: int,c: Color) -> void:
	var row := ""
	for ch in s:
		if text_width(row+ch,px,BODY)>width and ch not in ["！","。","，","、"]:
			label(start,base,row,px,c,0.,BODY)
			base += px*1.53
			row = ""
		row += ch
	label(start,base,row,px,c,0.,BODY)

func _closet() -> void:
	snowline(x,span)
	var book: Album = ui.album
	var id := book.preview
	var own := book.owns(id)
	var on := book.worn[ui.current]==id
	var home := Rect2(x-3,y+32,205.,72)
	var over := hit(home,"back")
	if over: cut(home,Color(PAPER,.12))
	var begin_x := x+7+key(x+3,y+68,"ESC")
	icon("back",begin_x+14,y+68,28,ORANGE)
	label(begin_x+32,y+66,"返回车库",26 if mobile else 22,PAPER)
	star(Vector2(x+span-144,y+69),15,ORANGE,NAVY,0.)
	label(x+span-111,y+67,"%02d / 36"%book.stars,28,PAPER,.0,DIGIT)
	title_at(Vector2(x,y+170),"车手换装",56)
	line(Vector2(x+262,y+152),Vector2(x+253,y+188),ORANGE,3.)
	title_at(Vector2(x+284,y+175),Race.DRIVERS[ui.current].name,32)
	label(x+3,y+231,"可自由试戴，每位车手单独保存",22,LIGHT,.0,BODY)
	for j in Album.LABELS.size():
		var b := Rect2(x+((span+10.)*.5)*(j%2),y+279+floori(j/2.)*83,(span-10.)*.5,71)
		var active := id==j
		var hot := hit(b,"look",j)
		var fg := NAVY if hot or active else MILK if book.owns(j) else GREY
		cut(b,PAPER if hot else MINT if active else Color(STORM,.41))
		var v := Vector2(b.position.x+36,b.get_center().y)
		if book.worn[ui.current]==j:
			icon("ok",v.x,v.y,29,fg)
		elif not book.owns(j): locks(v,fg,12.)
		else: diamond(v,8.,fg)
		label(v.x+31,v.y-1,Album.LABELS[j],26 if mobile else 24,fg)
	var title := "已穿戴" if on else "穿戴装饰" if own else "前往巡游"
	var req := "已获得" if own else "完成一场比赛即可领取" if id==1 else "巡游收集 %d 颗星，还差 %d 颗"%[Album.COSTS[id],Album.COSTS[id]-book.stars]
	line(Vector2(x,y+642),Vector2(x+span,y+642),RULE,1.)
	title_at(Vector2(x,y+694),Album.LABELS[id],36)
	label(x+2,y+743,req,23,LIGHT,.0,BODY)
	if not own and id>1: bar(Rect2(x+2,y+770,span-4.,4.),float(book.stars)/Album.COSTS[id],ORANGE)
	action(Rect2(x,y+796,span,76),title,"wear" if own else "tour","ENTER",PAPER if on else ORANGE,31)
	if not mobile:
		var mid := area.position.x+area.size.x*.699
		if not gamepad:
			key(mid-98,y+846,"A")
			key(mid+73,y+846,"D")
		label(mid,y+845,"方向键切换试戴" if gamepad else "切换试戴",21,PAPER,.5,BOLD,true)

# Painted aluminium. Reuse the 3D vehicle badge and activity pictograms.
func _can(pos: Vector2,id: int,selected: bool) -> void:
	var ink: Color = Relay.TINT[id]
	var hues := [Color("cb334e"),Color("f3ba19"),Color("ef5a1e"),Color("1d75ae"),Color("088e78"),Color("9e6146")]
	var base: Color = hues[id]
	var shift := Vector2(0,-3. if selected else 0.)
	p.draw_set_transform(pos+shift,-.1 if selected else -.03)
	poly([Vector2(-36,-85),Vector2(36,-85),Vector2(45,-72),Vector2(45,73),
		Vector2(38,85),Vector2(-38,85),Vector2(-45,73),Vector2(-45,-72)],base)
	for side in [-1.,1.]:
		var sy: float = side*84.
		var a := Vector2(-38,sy)
		line(a,a+Vector2(76,0),GREY,6.)
		line(a-Vector2(0,2),a+Vector2(76,-2),PAPER,2.)
	var band := [Vector2(-45,-42),Vector2(45,-69),Vector2(45,31),Vector2(-45,58)]
	poly(band,NAVY)
	line(Vector2(-44,-49),Vector2(44,-76),ink,4.)
	line(Vector2(-44,64),Vector2(44,37),ink,3.)
	p.draw_texture_rect(CREST,Rect2(-23,-42,46,32),false)
	icon(Relay.FLAVOURS[id][3],0.,14.,33.,ink)
	# Specular bands stay anchored to the curved can, independent of selection.
	var coords := [-45.,-40.,-28.,-24.,-20.,-9.,14.,33.,41.,45.]
	var values := [-.58,-.22,.12,.55,.27,.08,-.09,-.48,.19,-.19]
	for i in coords.size()-1:
		var x1: float = coords[i]
		var x2: float = coords[i+1]
		var high := Color(DEEP if values[i]<0 else MILK,absf(values[i]))
		var low := Color(DEEP if values[i+1]<0 else MILK,absf(values[i+1]))
		var left := 84.-maxf(x1-36.,-x1-36.)*1.33 if absf(x1)>36. else 84.
		var right := 84.-maxf(x2-36.,-x2-36.)*1.33 if absf(x2)>36. else 84.
		p.draw_polygon(PackedVector2Array([Vector2(x1,-left),Vector2(x2,-right),Vector2(x2,right),Vector2(x1,left)]),
			PackedColorArray([high,low,low,high]))
	p.draw_set_transform_matrix(Transform2D.IDENTITY)

func _relay() -> void:
	var current: Relay = ui.relay
	var mid := area.get_center()
	var left := mid.x-696.
	var right := mid.x+696.
	var top := mid.y-389.
	_terrain(current.woods,current.leg%3==0,current.leg%2==1)
	_event_header(left,right,top+32,"续杯接力")
	label(left+361,top+31,Race.DRIVERS[current.driver].name+"    /    最远   %.2f KM"%(current.best*.001),24,PAPER,.0,BOLD,true)
	var info := Rect2(left,top+130,1392.,154.)
	p.draw_rect(info,Color(NAVY,.76))
	p.draw_rect(Rect2(info.position,Vector2(5,info.size.y)),ORANGE)
	label(left+46,top+175,"第 %02d 棒"%current.leg,32,ORANGE)
	var header: String = ui.TRACK[int(current.woods)]+("   /   黄昏" if current.leg%3==0 else "   /   日场")
	var sub := "在倒计时结束前冲线，每枚瓶盖加 %.1f 秒。最多带 12 秒到下一棒。"%current.extra
	title_at(Vector2(left+220,top+174),header,31)
	label(left+45,top+238,sub,24,LIGHT,.0,BODY)
	label(right-46,top+185,"%.1f s"%current.start_time,49,PAPER,1.,DIGIT)
	label(right-45,top+239,"含上棒余时 %.1f 秒"%current.bank if current.leg>1 else "起步时间",22,LIGHT,1.)
	title_at(Vector2(left+2,top+351),"选一罐，效果保留两棒",33)
	if current.kept>=0:
		var saved: Array = Relay.FLAVOURS[current.kept]
		var text: String = "延续中    "+saved[0]+"    /    "+saved[1]
		fit(right-9,top+351,text,750.,24,Relay.TINT[current.kept],1.)
	else:
		fit(right-8,top+351,"两条赛道交替，越跑时间越紧。每棒冲线后自动保存。",798.,23,LIGHT,1.,BODY)
	for i in 2:
		var id := current.choices[i]
		var flavour: Array = Relay.FLAVOURS[id]
		var col: Color = Relay.TINT[id]
		var card := Rect2(left+i*711.,top+397.,681.,237.)
		var hot := hit(card,"flavour",i)
		var picked := i==current.cursor
		var a := card.get_center()
		var base := card.position.x
		cut(card,Color(OCEAN,.98) if hot or picked else Color(DEEP,.76),.082)
		if picked: line(Vector2(base+1,card.end.y),Vector2(card.end.x-19.,card.end.y),ORANGE,5.)
		_can(Vector2(base+103,a.y),id,picked)
		title_at(Vector2(base+197,a.y-62),flavour[0],37,col if picked else PAPER)
		label(base+198,a.y+9,flavour[1],26,PAPER)
		label(base+198,a.y+59,flavour[2],23,GREY,.0,BODY)
		var pin := Vector2(card.end.x-57,a.y-60)
		diamond(pin,14.,ORANGE if picked else DIM,picked)
		if picked:
			line(pin+Vector2(-6,-1),pin+Vector2(-1,4),NAVY,2.5)
			line(pin+Vector2(-1,4),pin+Vector2(7,-5),NAVY,2.5)
	var desc := "方向键切换     /     A 出发" if gamepad else "点选汽水    再出发" if mobile else "A D   切换口味     /     回车出发"
	label(left+7,top+724,desc,23,LIGHT,.0,BODY,true)
	action(Rect2(right-648,top+680,648,86),"出发    "+Relay.FLAVOURS[current.choices[current.cursor]][0],"relay_play","ENTER",ORANGE,32)
