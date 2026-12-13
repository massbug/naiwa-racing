extends SceneTree
## Find natural canopy openings for the separate menu portrait.
var out=OS.get_environment("TAKES")
var app
func _init():call_deferred("run")
func run():
 DirAccess.make_dir_recursive_absolute(out)
 seed(1051)
 app=load("res://rally.tscn").instantiate()
 app.auto_pause=false
 app.testing=true
 root.add_child(app)
 app.set_process(false)
 app.sound.toggle(true)
 app.command("quality",int(OS.get_environment("LEVEL")))
 app.selected=1
 app.woods=true
 app._home()
 var track=app.preview
 var t=.71
 if OS.get_environment("SELECT")=="1":
  for idx in [0,1,2,3,4]:
   for t0 in [.1,7.05,22.28]:
    app.selected=idx
    app._home()
    app.elapsed=t0
    app._showroom(1./60.)
    for i in 12:await process_frame
    await RenderingServer.frame_post_draw
    var image=root.get_texture().get_image()
    var value=image.save_png(out.path_join("show%02d-%02d.png"%[idx,int(t0)]))
    assert(value==OK)
 else:
  var sites=JSON.parse_string(OS.get_environment("SITES")) if OS.has_environment("SITES") else [-32.,-23.,-19.,-13.,-10.,-8.,-5.,-.1,2.,4.,6.,9.,11.,13.,16.,19.,21.,23.,25.,27.,29.,32.,34.,35.,2382.,2387.,2391.,2395.]
  for s in sites:
   var obj=app.rigs[1]
   for i in 5:
    if i!=1:app.rigs[i].visible=false
   app.stage.drive(s,false,false,t)
   obj.position=track.pose(s,.0)
   obj.rotation=track.rotation(s)+Vector3(0.,.034,.0)
   obj.update_car({"steer":.037},t,.0167)
   app.camera.showroom(track,s,t)
   for i in 10:await process_frame
   await RenderingServer.frame_post_draw
   var image=root.get_texture().get_image()
   var value=image.save_png(out.path_join("s%04d.png"%roundi(s*10.+100.)))
   assert(value==OK)
   print("PORTRAIT ",s)
 app.queue_free()
 for i in 9:await process_frame
 quit()
