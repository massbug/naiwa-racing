extends SceneTree
## Development CLI. The signed app uses the same profiler with -- --benchmark.
func _init():call_deferred("run")
func run():
 var profiler=load("res://runtime/profile.gd").new()
 root.add_child(profiler)
 profiler.begin()
