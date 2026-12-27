extends SceneTree
## Reproduce long frames without slowing down the test or changing the device.
const Budget = preload("res://runtime/frame_budget.gd")
var budget := Budget.new()
var target := SubViewport.new()
var failures := 0

func check(ok: bool,description: String):
	if not ok:
		failures += 1
		push_error(description)

func run_for(count: int,ms: float,desktop_high:=true):
	for i in count:
		budget.observe(target,1.,float(i),ms*.001,desktop_high)

func restart(height:=810):
	target.size = Vector2i(1440,height)
	target.scaling_3d_scale = 1.
	budget.reset()

func _initialize():
	restart()
	run_for(430,16.66)
	run_for(1,350.)
	run_for(1,71.)
	run_for(120,16.67)
	check(budget.step==0 and budget.history.is_empty(),"An isolated stall must not change the view")
	run_for(515,19.)
	check(budget.step==2,"Moderate pressure must stay above the high-pressure floor")
	run_for(460,24.)
	check(budget.step==3 and target.scaling_3d_scale>=.777,"Sustained high load has a last step")
	run_for(1520,16.66)
	check(budget.step==0 and is_equal_approx(target.scaling_3d_scale,1.),"Return to native resolution")
	check(budget.changes==6,"No rapid toggling")
	restart(720)
	run_for(860,25.)
	check(budget.step==2,"Do not use the reserve at low resolution")
	restart(1080)
	run_for(860,25.,false)
	check(budget.step==2,"Mobile and smooth keep their original floor")
	restart()
	run_for(730,23.)
	check(budget.step==3 and budget.history[-1].time>=11.6,"Sustained pressure only")
	budget.suspend()
	check(budget.previous==0,"Do not count time in the pause menu")
	target.free()
	print("Frame budget failures=",failures)
	quit(1 if failures else 0)
