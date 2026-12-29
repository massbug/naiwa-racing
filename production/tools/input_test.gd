extends SceneTree
## Window-local events only. No desktop keystrokes or clicks. Run from input_test
## with a separate HOME. Refuse to write unless the test profile is isolated.
var game
var failed:=0
var checks:=0

func _init():
 var home=OS.get_environment("NAIWA_TEST_HOME")
 if home.is_empty() or not OS.get_user_data_dir().begins_with(home+"/") or FileAccess.file_exists("user://rally.cfg"):
  printerr("Use production/tools/input_test with a fresh temporary home.")
  quit(5)
  return
 call_deferred("run")

func expect(ok:bool,label:String):
 checks+=1
 if not ok:
  failed+=1
  push_error(label)
 else:print("PASS  ",label)

func key(id:Key,down:bool):
 var e=InputEventKey.new()
 e.pressed=down
 e.keycode=id
 e.physical_keycode=id
 Input.parse_input_event(e)
 Input.flush_buffered_events()
 await process_frame
 await process_frame

func tap(id:Key):
 await key(id,true)
 await key(id,false)

func click(button:String,value:=0):
 for hit in game.gui.buttons:
  if hit[1]==button and hit[2]==value:
   for down in [true,false]:
    var e=InputEventMouseButton.new()
    e.pressed=down
    e.position=hit[0].get_center()
    e.button_index=MOUSE_BUTTON_LEFT
    game.gui._pointer(e)
    await process_frame
   await process_frame
   return true
 return false

func drive_icon(button:String):
 for hit in game.gui.buttons:
  if hit[1]!=button:continue
  var e=InputEventMouseButton.new()
  e.button_index=MOUSE_BUTTON_LEFT
  e.position=hit[0].get_center()
  e.pressed=true
  game.gui._pointer(e)
  var field="nitro" if button=="boost" else button
  var active=game._input_state()[field]
  e.pressed=false
  game.gui._pointer(e)
  return active and (button!="boost" or not game._input_state().nitro)
 return false

func open_game(mute_on_load:=false):
 var err=change_scene_to_file("res://launch.tscn")
 expect(err==OK,"loaded launch.tscn")
 for t in 900:
  await process_frame
  if mute_on_load and current_scene and current_scene.name=="Launch":
   # Saving a preference on the loading screen must not bypass onboarding.
   await tap(KEY_M)
   mute_on_load=false
  if current_scene and current_scene.name=="NaiwaRacing":
   game=current_scene
   # Desktop focus is asynchronous in an off-screen window. Test the same
   # notification explicitly during the race, outside the key sequence.
   game.auto_pause=false
   for _i in 6:await process_frame
   return true
 return false

func run():
 if not await open_game(true):
  push_error("Menu load failed")
  quit(2)
  return
 expect(game.muted and game.state=="race" and game.game.solo and game.tutorial!=null and game.tutorial.step==0,"First boot starts solo tutorial even after muting on load")
 expect(await click("skip_tutorial") and game.tutorial==null and game.state=="menu","Skip tutorial from the HUD")
 var saved:=ConfigFile.new()
 expect(saved.load("user://rally.cfg")==OK and saved.get_value("game","tutorial_done",false),"Save tutorial dismissal immediately")
 await tap(KEY_M)
 expect(game.state=="menu" and game.selected==2 and not game.woods and game.quality==1 and not game.testing,"first boot selects 奶蛙")
 expect(await click("events") and await click("course",1) and game.gui.stage=="events" and game.woods,"Choose track without dismissing selector")
 expect(await click("course",0) and await click("back") and game.gui.stage=="menu","Apply track choice")
 expect(await click("settings") and await click("settings_tab",1) and await click("mix"),"Garage to audio mixer")
 expect(await click("mix_close") and game.dialog=="settings" and game.gui.pit.options_tab==1,"Mixer returns to previous settings tab")
 expect(await click("back") and game.gui.stage=="menu","Settings return to garage")
 await tap(KEY_N)
 expect(game.dialog=="mix" and game.gui.stage=="mix","N opens audio settings")
 await tap(KEY_LEFT)
 expect(game.sound.levels.value[0]==75,"music trim follows keyboard")
 await tap(KEY_DOWN)
 await tap(KEY_D)
 expect(game.mix_row==1 and game.sound.levels.value[1]==85 and game.sound.levels.gain[1]>1.,"chassis trim can exceed unity")
 await tap(KEY_R)
 expect(game.sound.levels.value[0]==80 and game.sound.levels.value[1]==80,"restore gain defaults")
 await tap(KEY_M)
 expect(game.muted and game.dialog=="mix","master mute in settings")
 await tap(KEY_M)
 expect(not game.muted,"unmute all channels")
 for b in game.gui.buttons:
  if b[1]=="mix_row" and b[2]==3:
   for down in [true,false]:
    var ptr=InputEventMouseButton.new()
    ptr.pressed=down
    ptr.button_index=MOUSE_BUTTON_LEFT
    ptr.position=Vector2(game.gui._meter_x+game.gui.METER_WIDTH*.25,b[0].get_center().y)
    game.gui._pointer(ptr)
    await process_frame
   break
 expect(game.mix_row==3 and game.sound.levels.value[3]==25,"pointer sets independent wind level")
 await tap(KEY_ESCAPE)
 expect(game.dialog=="" and game.gui.stage=="menu","return from volume page")
 await tap(KEY_F1)
 expect(game.dialog=="help","F1 guide")
 await tap(KEY_ESCAPE)
 expect(game.dialog.is_empty(),"dismiss help")
 for i in 5:
  await tap(KEY_1+i)
  expect(game.selected==[3,4,1,0,2][i],"key "+str(i+1)+" selects "+game.Race.DRIVERS[game.selected].name)
 await tap(KEY_D)
 expect(game.selected==3,"next wraps")
 await tap(KEY_A)
 expect(game.selected==2,"previous wraps")
 await tap(KEY_E)
 expect(game.woods,"switch course to forest")
 await tap(KEY_Q)
 expect(not game.woods,"switch course to pass")
 await tap(KEY_V)
 expect(game.state=="reel","start nine-shot reel")
 var visible=game.gui.panel.visible
 await tap(KEY_H)
 expect(visible!=game.gui.panel.visible,"hide reel UI")
 await tap(KEY_ESCAPE)
 expect(game.state=="menu","leave reel")
 await tap(KEY_Q)
 await tap(KEY_T)
 await tap(KEY_4)
 expect(game.solo and game.selected==0 and game.woods,"solo mouse on forest")
 await tap(KEY_F2)
 expect(game.tutorial!=null and game.state=="race","F2 replays the tutorial")
 await tap(KEY_P)
 expect(game.dialog=="pause","Pause tutorial")
 await tap(KEY_P)
 expect(game.dialog=="" and game.tutorial!=null,"Resume tutorial")
 await tap(KEY_BACKSPACE)
 expect(game.state=="race" and game.tutorial!=null and game.tutorial.step==0,"Retry stays in tutorial")
 await tap(KEY_ESCAPE)
 expect(game.tutorial==null and game.state=="menu" and game.solo and game.selected==0 and game.woods,"Esc restores the previous garage selection")
 await tap(KEY_ENTER)
 expect(game.state=="race" and game.camera.mode==2 and game.game.solo and game.game.forest,"forest cockpit and time trial")
 await key(KEY_W,true)
 for _j in 266:await process_frame
 expect(game.count==0. and game.game.me.s>6. and game.game.me.v>4.,"accelerate from the grid")
 expect(drive_icon("boost"),"Press and release desktop nitro icon")
 expect(drive_icon("skill") and drive_icon("alt"),"Mouse triggers both skill icons")
 await key(KEY_R,true)
 expect(game.camera.reverse,"hold reverse view")
 await key(KEY_R,false)
 expect(not game.camera.reverse,"release reverse view")
 for i in 4:
  await tap(KEY_1+i)
  expect(game.camera.mode==i,"view "+str(i+1))
 await tap(KEY_C)
 expect(game.camera.mode==0,"cycle four cameras")
 await tap(KEY_G)
 expect(game.quality==2 and game.stage.quality==2 and not root.use_taa,"switch to smooth")
 await tap(KEY_G)
 expect(game.quality==0 and game.stage.env.ssil_enabled and root.use_taa,"switch to ultra")
 await tap(KEY_G)
 expect(game.quality==1 and not game.stage.env.ssil_enabled and root.use_taa,"switch to high")
 await tap(KEY_H)
 expect(game.hidden_ui,"hide HUD")
 await tap(KEY_H)
 expect(not game.hidden_ui,"restore HUD")
 game.auto_pause=true
 game._lost_focus()
 expect(game.dialog=="pause","losing focus pauses a race")
 game.auto_pause=false
 await tap(KEY_ESCAPE)
 expect(game.dialog.is_empty(),"return to gameplay after focus loss")
 await tap(KEY_P)
 var s=game.game.me.s
 for _j in 8:await process_frame
 expect(game.dialog=="pause" and game.game.me.s==s,"pause stops simulation")
 await key(KEY_W,false)
 expect(await click("mix") and game.dialog=="mix","open audio from pause")
 await tap(KEY_M)
 await tap(KEY_M)
 await tap(KEY_ESCAPE)
 expect(game.dialog=="pause" and game.game.me.s==s and not game.muted,"audio returns to paused simulation")
 await tap(KEY_ESCAPE)
 expect(game.dialog.is_empty() and game.game.me.s>s,"Esc resumes")
 await tap(KEY_ESCAPE)
 expect(await click("settings") and game.dialog=="settings","Open driving settings on desktop")
 expect(await click("settings_tab",1) and game.gui.pit.options_tab==1,"Display and sound tab")
 expect(await click("quality",2) and game.quality==2,"pause selector")
 expect(await click("back") and game.dialog=="pause","Return to paused race")
 expect(await click("ask_home") and game.dialog=="ask_home","Check before leaving the race")
 expect(await click("back") and game.dialog=="pause","Cancel leave without losing progress")
 expect(await click("ask_home") and await click("home") and game.state=="menu","return to selection")
 await tap(KEY_M)
 expect(game.muted and FileAccess.file_exists("user://rally.cfg"),"mute and persist")
 if not await open_game():
  push_error("Menu reload failed")
  quit(2)
  return
 expect(game.state=="menu" and game.tutorial==null and game.cfg.get_value("game","tutorial_done",false),"Skip persists across launches")
 expect(game.muted and game.quality==2 and game.selected==0,"read back saved preferences and selected driver")
 expect(game.sound.levels.value[3]==25 and game.sound.levels.value[0]==80,"individual gains survive reload")
 await tap(KEY_SPACE)
 expect(game.state=="race" and game.camera.mode==0 and not game.game.solo and not game.woods,"five-car chase start")
 # Leave enough real frames for the newly created scene to finish its
 # first shadow, sky and lighting passes before quitting through the UI.
 for _j in 45:await process_frame
 await tap(KEY_ESCAPE)
 expect(game.dialog=="pause" and game.gui.stage=="pause","pause on reloaded profile")
 expect(await click("ask_home") and await click("home") and game.state=="menu","return after reload")
 for _j in 54:await process_frame
 print("Input checks: ",checks,". Failures: ",failed)
 if failed:quit(1)
 else:game.command("quit")
