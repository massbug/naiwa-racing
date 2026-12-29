extends SceneTree
var folder:=OS.get_environment("TAKES")
func _init():call_deferred("run")
func save_image(name_:String):
 await RenderingServer.frame_post_draw
 var result=root.get_texture().get_image().save_png(folder.path_join(name_+".png"))
 assert(result==OK)
 print("LAUNCH ",Time.get_ticks_msec()," ",name_)
func run():
 DirAccess.make_dir_recursive_absolute(folder)
 var result=change_scene_to_file("res://launch.tscn")
 assert(result==OK)
 await process_frame
 await process_frame
 await save_image("warm")
 for i in 900:
  await process_frame
  if current_scene and current_scene.name=="NaiwaRacing":
   current_scene.testing=true
   if current_scene.tutorial!=null:current_scene.command("skip_tutorial")
   for k in 15:await process_frame
   await save_image("menu")
   current_scene.command("mix")
   current_scene.command("mix_row",3)
   current_scene.command("mix_drop",3*101+55)
   for k in 3:await process_frame
   await save_image("mix")
   current_scene.command("mix_reset")
   current_scene.command("mix_close")
   current_scene.command("quality",1)
   current_scene.solo=true
   current_scene.woods=true
   current_scene._start()
   current_scene.testing=true
   current_scene.camera.mode=2
   current_scene.fixed_inputs={"throttle":true}
   current_scene.count=0.
   for k in 289:await process_frame
   await save_image("hud")
   current_scene.command("pause")
   for k in 5:await process_frame
   await save_image("pause")
   current_scene.queue_free()
   for j in 6:await process_frame
   quit()
   return
 push_error("Did not reach main scene.")
 quit(1)
