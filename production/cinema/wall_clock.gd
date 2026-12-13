extends RefCounted
## Optional wall-clock capture. Only the game's own final viewport and mix
## are accessed. No system output, microphone or desktop capture is needed.
var device:RenderingDevice
var writer=Thread.new()
var lock=Mutex.new()
var wake=Semaphore.new()
var bus_record=AudioEffectRecord.new()
var dest:String
var texture:RID
var size:Vector2i
var queue=[]
var halt=false
var accepted=0
var completed=0
var failed=0
var frames=[]
var begin:int
var stop_us:int
var due:int=0
var first_draw=0
var saved=0
var recording=false
var period=33333
var peak=0
var sync_read=true
var rate=int(OS.get_environment("CAPTURE_HZ"))
var codec=OS.get_environment("CAPTURE_CODEC")
var gain=.0

func prepare(view:Window,path:String):
 dest=path
 device=RenderingServer.get_rendering_device()
 size=view.size
 gain=AudioServer.get_bus_volume_db(0)
 AudioServer.set_bus_volume_db(0,-76.)
 bus_record.format=AudioStreamWAV.FORMAT_16_BITS
 AudioServer.add_bus_effect(0,bus_record)
 if rate>0:period=int(1000000./float(rate))
 if rate<0:period=0
 writer.start(_work,Thread.PRIORITY_NORMAL if codec=="pam" else Thread.PRIORITY_LOW)
 texture=view.get_texture().get_rid()

func start():
 bus_record.set_recording_active(true)
 recording=true
 begin=Time.get_ticks_usec()
 due=begin
 RenderingServer.call_on_render_thread(_format)

func _format():
 var rd_tex=RenderingServer.texture_get_rd_texture(texture)
 if not rd_tex.is_valid():return
 var fmt=device.texture_get_format(rd_tex)
 print("CLOCK pixels ",fmt.width,"x",fmt.height," format ",fmt.format," usage ",fmt.usage_bits)
 sync_read=not ((fmt.usage_bits&RenderingDevice.TEXTURE_USAGE_CAN_COPY_FROM_BIT) and fmt.format in [RenderingDevice.DATA_FORMAT_R8G8B8A8_UNORM,RenderingDevice.DATA_FORMAT_R8G8B8A8_SRGB])
 if OS.get_environment("CAPTURE_SYNC")=="1":sync_read=true

func capture(view:Window,n:int):
 var tick=Time.get_ticks_usec()
 if period>0 and tick+1420<due:return
 var behind=(tick-due)>period
 if behind:due=tick
 due+=period
 if not accepted:first_draw=tick
 accepted+=1
 if sync_read:
  _post(view.get_texture().get_image(),tick,n)
 else:
  RenderingServer.call_on_render_thread(_request.bind(tick,n))

func _request(tick:int,n:int):
 var rd_tex=RenderingServer.texture_get_rd_texture(texture)
 var rc=device.texture_get_data_async(rd_tex,0,_ready_bytes.bind(tick,n))
 if rc!=OK:
  failed+=1
  sync_read=true

func _ready_bytes(data:PackedByteArray,tick:int,n:int):
 if data.size()!=size.x*size.y*4:
  failed+=1
  sync_read=true
  return
 _post(Image.create_from_data(size.x,size.y,false,Image.FORMAT_RGBA8,data),tick,n)

func _post(img:Image,tick:int,n:int):
 lock.lock()
 if queue.size()<(208 if codec=="pam" else 24):
  queue.append([img,tick,n])
  peak=maxi(peak,queue.size())
  wake.post()
 else:failed+=1
 completed+=1
 lock.unlock()

func _work():
 while true:
  wake.wait()
  lock.lock()
  var job=queue.pop_front() if queue.size()>0 else null
  var done=halt and queue.size()==0
  lock.unlock()
  if job:
   var img:Image=job[0]
   var file_name="w%06d"%job[2]
   var rc=OK
   if codec=="pam":
    # P7 preserves the framebuffer's RGB values and alpha, using fast writes
    # on the low-priority thread instead of synchronous PNG compression.
    if img.get_format()!=Image.FORMAT_RGBA8:img.convert(Image.FORMAT_RGBA8)
    var f=FileAccess.open(dest.path_join(file_name+".pam"),FileAccess.WRITE)
    if f:
     f.store_string("P7\nWIDTH %d\nHEIGHT %d\nDEPTH 4\nMAXVAL 255\nTUPLTYPE RGB_ALPHA\nENDHDR\n"%[size.x,size.y])
     f.store_buffer(img.get_data())
     f.close()
    else:rc=ERR_FILE_CANT_WRITE
   else:
    rc=img.save_jpg(dest.path_join(file_name+".jpg"),.969)
   if rc==OK:
    frames.append([job[2],job[1]-begin,file_name])
    saved+=1
   else:failed+=1
  if done:break

func finish_audio():
 stop_us=Time.get_ticks_usec()
 bus_record.set_recording_active(false)
 recording=false
 var sound=bus_record.get_recording()
 var status=sound.save_to_wav(dest.path_join("clock"))
 print("REC ",sound.get_length(),"s ",status," driver ",AudioServer.get_driver_name())
 AudioServer.remove_bus_effect(0,AudioServer.get_bus_effect_count(0)-1)

func stop():
 lock.lock()
 halt=true
 lock.unlock()
 wake.post()
 writer.wait_to_finish()
 AudioServer.set_bus_volume_db(0,gain)
 var f=FileAccess.open(dest.path_join("clock.csv"),FileAccess.WRITE)
 f.store_line("step,wall_us,image")
 for m in frames:f.store_csv_line(PackedStringArray(m))
 f.close()
 return {"codec":"pam" if codec=="pam" else "jpg","elapsed_us":stop_us-begin,"first_frame_us":first_draw-begin,"period":period,"accepted":accepted,"completed":completed,"saved":saved,"dropped":failed,"backlog":peak,"sync":sync_read}
