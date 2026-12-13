extends RefCounted
## Analytic route shared by the road, vehicles and camera. s is centreline
## distance in metres, u is lateral offset to the driver's right. Y is up.

const L := 2400
const FORK := 1590
const GATE := 1650
const END := 2160
const EXIT := 2220
const RAMP_LEN := 11.0
const RAMP_H := 1.43
const RAMP_W := 3.82
const JUMPS := [[196,-3.22],[594,3.34],[1072,2.86],[1408,-3.4],[1908,3.34],[2240,-2.91]]
const STRIPS := [
	[129,3.75],[212,-3.6],[335,1],[427,-3.9],[500,3.95],[635,0],[713,4],
	[830,-3.5],[911,2.4],[1040,-1.6],[1160,-4.2],[1245,3.9],[1370,0],
	[1484,-3.9],[1680,-2],[1770,4.1],[1875,0],[1995,-4.2],[2065,2.2],
	[2140,0],[2308,-2.8]
]
const TUNNEL_STRIPS := [[1740,1],[1940,-1.3],[2110,0.8]]
# Take-off position, lip height, transition length, local grade (radians).
const TRAIL_LIPS := [
	[158,1.13,13,0.237],[390,1.46,16,0.319],[629,0.95,11,0.205],
	[886,1.31,14,0.36],[1164,1.1,12,0.211],[1412,1.54,16,0.372],
	[1652,1.18,13,0.226],[1918,1.06,12,0.32],[2224,1.46,15,0.281]
]
const OFFSET := 300
const SAMPLES := L + 401 + OFFSET

var forest := false
var vertical_drop := 0
var _x := PackedFloat64Array()
var _y := PackedFloat64Array()
var _z := PackedFloat64Array()
var _dx := PackedFloat64Array()
var _dz := PackedFloat64Array()
var _bend := PackedFloat64Array()


static func blend_step(a: float, b: float, x: float) -> float:
	var t := clampf((x-a)/(b-a),0.0,1.0)
	return t*t*(3.0-2.0*t)


func _derivative(s: float) -> float:
	if s < 0:
		return 0.52*sin(s*0.018)*blend_step(-10,-65,s)
	if s < FORK:
		return (0.51*sin(s/78)+0.22*sin(s/35)+0.13*sin(s/161))*blend_step(38,118,s)*blend_step(FORK,FORK-132,s)
	if s < EXIT:
		return -PI*141/(EXIT-FORK)*sin(TAU*(s-FORK)/(EXIT-FORK))
	return 0.28*sin((s-EXIT)/43)*blend_step(EXIT,EXIT+65,s)*blend_step(L,L-80,s)


func _pitch(s: float) -> float:
	var down := 0.29+0.116*sin(s*0.028+0.6)+0.077*sin(s*0.068+2.2)+0.047*sin(s*0.102)+0.011*sin(s*0.48)
	for lip in TRAIL_LIPS:
		var d: float = s-lip[0]
		var length: float = lip[2]
		if d < -length-26 or d > 94:
			continue
		down = lerpf(down,lip[3],blend_step(-length-26,-length,d)*blend_step(94,72,d))
	return -clampf(down,0.028,0.493)*blend_step(21,68,s)*blend_step(L-1,L-56,s)


func _heading(s: float) -> float:
	var yaw := 0.53*sin(s*0.026-0.66)+0.33*sin(s*0.048+0.64)+0.15*sin(s*0.072-1.1)
	return yaw*blend_step(38,93,s)*blend_step(L-14,L-73,s)


func setup(in_forest: bool) -> void:
	if forest == in_forest and _x.size() == SAMPLES:
		return
	forest = in_forest
	_x.resize(SAMPLES)
	_y.resize(SAMPLES)
	_z.resize(SAMPLES)
	_dx.resize(SAMPLES)
	_dz.resize(SAMPLES)
	_bend.resize(SAMPLES)
	var x := 0.0
	var y := 0.0
	var z := 0.0
	var angle := 0.0
	for i in SAMPLES:
		var s := float(i-OFFSET)
		_x[i] = x
		_z[i] = z
		if in_forest:
			# Forest steering is eased at each lip to keep the landing ahead.
			var bend := _heading(s+0.5)-_heading(s-0.5)
			for lip in TRAIL_LIPS:
				var d: float = s-lip[0]
				if d > -52 and d < 88:
					bend *= 1.0-0.97*blend_step(-52,-10,d)*blend_step(88,58,d)
			bend = clampf(bend,-0.026,0.026)
			_y[i] = y
			_dx[i] = angle
			_dz[i] = _pitch(s)
			_bend[i] = bend
			var h := _pitch(s+0.5)
			var az := angle + bend*0.5
			angle += bend
			x += sin(az)*cos(h)
			y += sin(h)
			z -= cos(az)*cos(h)
		else:
			_y[i] = (-s*0.058 + 4.8*sin(s/100) + 1.55*sin(s/47+0.5) + 1.2*sin(s/230)
				- 34*blend_step(166,358,s) - 52*blend_step(555,824,s) - 38*blend_step(1020,1227,s)
				- 43*blend_step(1370,1560,s) - 21*blend_step(1810,2040,s) - 17*blend_step(2211,2352,s))
			_dx[i] = _derivative(s)
			_dz[i] = sqrt(1.0-_dx[i]*_dx[i])
			var speed := _derivative(s+0.5)
			x += speed
			z -= sqrt(1.0-speed*speed)
	vertical_drop = roundi(_y[OFFSET]-_y[L+OFFSET])


func half_width(s: float) -> float:
	if not forest:
		return 6.9
	var ribbon := 3.47 + 0.21*sin(s*0.058) + 0.25*sin(s*0.022) + 0.08*sin(s*0.116)
	return lerpf(6.9,ribbon,blend_step(23,81,s)*blend_step(L-1,L-51,s))


func takeoff(s: float) -> float:
	if forest:
		for lip in TRAIL_LIPS:
			var d: float = s-lip[0]
			if d < -lip[2] or d > 6:
				continue
			if d > 0:
				return lip[1]*blend_step(6,0,d)
			return lip[1]*(1.0+d/lip[2])**2
	return 0.0


func _cell(s: float) -> int:
	return clampi(floori(s)+OFFSET,1,SAMPLES-2)


func height(s: float) -> float:
	var i := _cell(s)
	return lerpf(_y[i],_y[i+1],clampf(s-(i-OFFSET),0.0,1.0))


func dz(s: float) -> float:
	var i := _cell(s)
	var t := clampf(s-(i-OFFSET),0.0,1.0)
	if forest:
		return cos(lerpf(_dx[i],_dx[i+1],t))
	return lerpf(_dz[i],_dz[i+1],t)


func curvature(s: float) -> float:
	if forest:
		return _bend[_cell(s)]
	var dx := _derivative(s)
	return (_derivative(s+2)-_derivative(s-2))*0.25/sqrt(1.0-dx*dx)


func pose(s: float, u: float=0.0, alt: bool=false, up: float=0.0) -> Vector3:
	var i := _cell(s)
	var t := clampf(s-(i-OFFSET),0.0,1.0)
	var x := lerpf(_x[i],_x[i+1],t)
	var y := lerpf(_y[i],_y[i+1],t)+up
	var z := lerpf(_z[i],_z[i+1],t)
	var dx := lerpf(_dx[i],_dx[i+1],t)
	if forest:
		return Vector3(x+u*cos(dx),y,z+u*sin(dx))
	if alt and s >= FORK and s <= EXIT:
		return Vector3(_x[FORK+OFFSET]+5.0+u,y,z)
	return Vector3(x+u*lerpf(_dz[i],_dz[i+1],t),y,z+u*dx)


func pitch(s: float, alt: bool=false) -> float:
	var i := _cell(s)
	if forest:
		return lerpf(_dz[i],_dz[i+1],clampf(s-(i-OFFSET),0.0,1.0))
	return atan((_y[i+1]-_y[i])/(dz(s) if alt else 1.0))


func rotation(s: float, alt: bool=false) -> Vector3:
	var i := _cell(s)
	var t := clampf(s-(i-OFFSET),0.0,1.0)
	var dx := lerpf(_dx[i],_dx[i+1],t)
	if forest:
		return Vector3(lerpf(_dz[i],_dz[i+1],t),-dx,0.0)
	var yaw := 0.0 if alt and s >= FORK and s <= EXIT else -atan2(dx,lerpf(_dz[i],_dz[i+1],t))
	return Vector3(pitch(s,alt),yaw,0.0)
