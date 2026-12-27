extends "res://ui/stickers.gd"
## Finish-line graphics and spectator controls share the existing HUD canvas.
var clock := 0.
var can_watch := false
var live := false
var watching := false
var settling := false
var remaining := 0.

func draw() -> void:
	begin()
	var r = ui.race
	var bottom := area.end.y-48.
	var center := area.get_center().x
	p.draw_texture_rect(ui._bottom,Rect2(0.,bottom-185.,p.size.x,p.size.y-bottom+185.),false)
	if watching:
		_on_air(r,center,bottom)
		return
	var result: int = r.outcome()
	var failed := result<0
	var champ := result>0
	var reduced: bool = ui.motion_level==0
	var age := maxf(.0,clock-.18)
	var ink := MINT if champ else RED if failed else ORANGE
	var reveal := smoothstep(.0,.31,age)
	if age>0.:
		var title := "车辆损毁" if r.me.out else "下次再战" if failed else "冠军" if champ and not r.solo else "挑战成功" if champ else "第 %d 名"%r.rank
		if r.cup and r.cup.final and not failed: title = "总冠军" if champ else "总排名第 %d 名"%r.cup.place
		if r.solo and not failed and not r.course: title = "完成挑战" if r.run.mode!=Run.TIME else "计时完成"
		var x := area.position.x+area.size.x*.063
		var y := area.position.y+area.size.y*.27
		var shift := 0. if reduced else 480.*(1.-reveal)
		var wide := maxf(354.,text_width(title,84)+64.)
		var at := Vector2(x-shift,y)
		if not reduced: _shards(at,age,ink,failed)
		cut(Rect2(at.x-15,at.y-49,wide+18.,116),Color(ink,reveal))
		cut(Rect2(at.x-7,at.y-56,wide+18.,116),Color(DEEP,.93*reveal))
		title_at(at+Vector2(28,0),title,84,Color(PAPER,reveal))
		if champ: icon("crown",at.x+wide-39,at.y-55,75.,Color(YELLOW,reveal))
		var detail: String = "%d M"%int(Race.distance(r.me)) if r.me.out else ui._clock(r.me.finish if r.me.finish else r.time)
		var sub: String = ui.TRACK[int(r.forest)]+"    /    "+detail
		cut(Rect2(at.x-15,y+78.,wide,53.),Color(DEEP,.81*reveal))
		label(at.x+6,y+103,sub,24,Color(ink,reveal))
		if not reduced:
			var sweep := smoothstep(.02,.46,age)
			if sweep>0. and sweep<1.: cut(Rect2(x-2.+wide*sweep,y-62.,16.,127.),Color(PAPER,.76*sin(sweep*PI)))
	if can_watch:
		var a := Rect2(center-303.,bottom-83.,308.,83.)
		action(a,"选择观战","watch","",MINT,30)
		if live:
			tab(Rect2(center+21.,bottom-83.,282.,83.),"exit","lan_exit","离开比赛")
		else:
			tab(Rect2(center+21.,bottom-83.,282.,83.),"rank","settle","直接结算   %ds"%ceili(remaining))
		if not mobile:
			var hint := "A  观战" if gamepad else "V  观战" if live else "V  观战      ENTER  结算"
			label(center,bottom-113.,hint,21,PAPER,.5,BOLD,true)
	elif settling:
		label(center,bottom-32,"正在结算…",27,PAPER,.5,BOLD,true)
	elif not live and clock>.45:
		tab(Rect2(area.end.x-254,bottom-66,212,66),"go","settle","跳过")
	elif live:
		label(center,bottom-32,"等待其他车手完赛",27,PAPER,.5,BOLD,true)

func _shards(at: Vector2,age: float,tint: Color,failed: bool) -> void:
	for i in 24:
		var u := (age-.014*(i%6))/.94
		if u<=0. or u>=1.: continue
		var a := 2.39996*i
		var v := Vector2(170.,0.)+Vector2(cos(a)*310.,sin(a)*167.)*sqrt(u)
		v.y += (221.*u*u if failed else 99.*u*u-141.*u)
		var edge := Vector2.from_angle(a+u*(4.+i%7))*(7.+float(i%5)*2.)
		var col := tint if i%3 else PAPER if failed else YELLOW
		poly([at+v,at+v+edge,at+v+edge.orthogonal()*.53],Color(col,1.-u*u))

func _on_air(r,mid: float,bottom: float) -> void:
	var origin := area.position+Vector2(53,47)
	var me: Dictionary = r.me
	cut(Rect2(origin,Vector2(181,51)),MINT)
	icon("camera",origin.x+36,origin.y+26,34.,NAVY)
	title_at(origin+Vector2(67,25),"观战",29,NAVY)
	cut(Rect2(origin+Vector2(188.,0.),Vector2(280,51)),Color(DEEP,.87))
	label(origin.x+209,origin.y+24,"第 %d 名    /    %s"%[r.rank,me.cfg.name],26,PAPER)
	var lap: String = "%d / %d 圈     "%[me.lap,r.laps] if r.laps>1 else ""
	label(origin.x+3,origin.y+83,lap+ui._clock(r.time),26,PAPER,.0,BOLD,true)
	var width := 82. if mobile else 68.
	var y := bottom-width
	var x := mid-515.
	for i in [-1,1]:
		var b := Rect2(x+(0. if i<0 else 362.),y,82.,width)
		var hot := hit(b,"follow",i)
		cut(b,MINT if hot else Color(DEEP,.92))
		arrow(b.get_center(),i,NAVY if hot else PAPER,12.,4.)
	cut(Rect2(x+88.,y,268.,width),MINT)
	title_at(Vector2(x+107.,y+width*.5),me.cfg.name,29,NAVY)
	label(x+334.,y+width*.5,"%d KM/H"%roundi(me.v*3.6),23,NAVY,1.,DIGIT)
	tab(Rect2(x+469.,y,290.,width),"camera","camera",ui.CAM[ui.cam_mode],(ui.cam_mode+1)%4)
	tab(Rect2(x+776.,y,254.,width),"rank","settle","返回等待" if live else "直接结算")
	if not mobile:
		var hint := "LB / RB   切换车手       Y   切换视角       B   返回" if gamepad else "← / →   切换车手       C / 1–4   切换视角       ESC   返回" if live else "← / →   切换车手       C / 1–4   切换视角       ENTER   结算"
		label(mid,y-32.,hint,22,PAPER,.5,BOLD,true)
