extends RefCounted
## Small HUD vector marks in a 32 by 32 square. Line weights stay in logical
## pixels so silhouettes are readable with dynamic 3D resolution enabled.

var canvas: Control

func _init(target: Control):
	canvas = target

func _stroke(coords: Array, color: Color, thickness := 2.0) -> void:
	var line := PackedVector2Array()
	for i in range(0,coords.size()-1,2):
		line.append(Vector2(coords[i],coords[i+1]))
	canvas.draw_polyline(line,color,thickness,true)

func _shape(coords: Array, color: Color) -> void:
	var line := PackedVector2Array()
	for i in range(0,coords.size()-1,2):
		line.append(Vector2(coords[i],coords[i+1]))
	canvas.draw_colored_polygon(line,color)

func _ring(x: float, y: float, r: float, color: Color, t := 2.0) -> void:
	canvas.draw_circle(Vector2(x,y),r,color,false,t,true)

func _dot(x: float, y: float, r: float, color: Color) -> void:
	canvas.draw_circle(Vector2(x,y),r,color,true,-1,true)

func icon(kind: String, x: float, y: float, size: float, color: Color) -> void:
	canvas.draw_set_transform(Vector2(x-size*.5,y-size*.5),0.,Vector2.ONE*size/32.)
	match kind:
		"pass":
			_stroke([1,26,13,6,20,17,24,11,32,26,1,26],color,2.3)
			_stroke([8,15,12,17,16,14,18,15],color,2.1)
		"trail":
			_stroke([13,30,13,25,2,25,9,15,5,15,13,3,21,15,17,15,24,25,13,25],color,2.2)
			_stroke([21,12,24,8,30,17,27,17,32,25,27,25],color,1.9)
		"stopwatch":
			_ring(16,18.5,11,color,2.4)
			_stroke([12,3,20,3],color,2.8)
			_stroke([16,3,16,7],color,2.4)
			_stroke([24,10,27.5,6.5],color,2.4)
			_stroke([16,18.5,21,13.5],color,2.2)
			_dot(16,18.5,1.9,color)
		"flag":
			_stroke([3,30,7,4,31,4,28,22,4,22],color)
			for col in 4:
				for row in 3:
					if (row+col)%2==1: continue
					var a := 7+col*6-row
					var b := 4+row*6
					_shape([a,b,a+6,b,a+5,b+6,a-1,b+6],color)
		"swap":
			_stroke([4,11,27,11,21,5],color,2.3)
			_stroke([28,21,5,21,11,27],color,2.3)
		"audio","muted":
			_stroke([3,11,9,11,16,5,16,27,9,21,3,21,3,11],color,2.4)
			if kind=="audio":
				canvas.draw_arc(Vector2(15,16),8,-.78,.78,10,color,2.3,true)
				canvas.draw_arc(Vector2(15,16),14,-.78,.78,14,color,2.3,true)
			else:
				_stroke([21,12,30,21],color,2.2)
				_stroke([21,21,30,12],color,2.2)
		"camera":
			_stroke([2,10,9,10,12,6,20,6,23,10,30,10,30,27,2,27,2,10],color,2.2)
			_ring(16,17.5,5,color,2.3)
		"shield":
			_stroke([16,2,28,7,26,20,22,25,16,30,10,25,6,20,4,7,16,2],color,2.5)
			_shape([16,8,22,11,21,18,19,21,16,23],color)
		"bolt":
			_shape([21,1,8,18,15,18,11,31,26,13,18,13],color)
		"flight":
			_stroke([3,26,15,15,21,15],color,2.6)
			_stroke([14,9,26,5,25,16],color,2.2)
			_stroke([26,5,8,18],color,2.2)
		"cloud":
			_stroke([12,26,8,26,4,24,2,19,3,15,7,12,9,7,14,5,19,6,22,10,28,12,31,17,30,22,26,25,20,25],color,2.3)
			_stroke([16,26,16,21,13,18,9,18],color,2.1)
		"wave":
			# Paired emblems on the boat's crest.
			for side in [-1,1]:
				_ring(16+side*7,13,5.5,color,2.5)
				_dot(16+side*7,13,1.5,color)
			_stroke([2,22,8,24,16,21,24,24,30,22],color,2.2)
		"can":
			_stroke([15,3,27,9,26,13,18,29,5,23,13,6,15,3],color,2.3)
			_stroke([13,7,25,13],color,1.6)
			_stroke([9,17,15,15,19,20,23,18],color,2.3)
			_stroke([4,10,9,10],color)
			_stroke([6,4,10,6],color)
		"bubble":
			_ring(10,20,7.5,color,2.4)
			_ring(21,10.5,6.4,color,2.2)
			_ring(25,24,3.8,color,2.)
			_stroke([6,20,7,17,10,16],color,1.8)
		"rope":
			canvas.draw_arc(Vector2(15,12),10,PI*.52,PI*2.5,22,color,2.4,true)
			_stroke([14,22,12,25,8,29],color,2.3)
			_stroke([14,22,16,26,23,29,29,27],color,2.3)
			_stroke([11,20,18,24],color,3.)
		"smoke":
			_stroke([2,9,15,9,19,6,21,6,23,8,22,12,18,15,7,15],color,2.4)
			_stroke([1,20,24,20,27,18,29,15,29,12],color,2.4)
			_stroke([7,25,20,25,24,28],color,2.4)
		"exit":
			_stroke([6,6,26,26],color,2.6)
			_stroke([6,26,26,6],color,2.6)
		"pause":
			canvas.draw_rect(Rect2(7,5,6,22),color)
			canvas.draw_rect(Rect2(19,5,6,22),color)
		"play":
			_shape([7,3,29,16,7,29],color)
	canvas.draw_set_transform_matrix(Transform2D.IDENTITY)
