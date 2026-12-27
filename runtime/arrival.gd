extends RefCounted
## The worker owns each byte array until wait_to_finish returns. No Node,
## ResourceLoader, GPU, audio server or configuration calls on this thread.
## The same readers work synchronously when a scene is run directly with F6.
const ALP="res://landscape/alpine/"
const VOLUME="res://runtime/effects/billow.rte"
const SHORE="res://landscape/features/"
var thread:=Thread.new()
var pending:Dictionary={}
var total:=0
var finished:=0
var abort:=false
var lock:=Mutex.new()

static func read_grove(label:String)->Array:
 var f:=FileAccess.open("res://landscape/grove/"+label+".rte",FileAccess.READ)
 var n:=f.get_32()
 var size:=f.get_32()
 var head=JSON.parse_string(f.get_buffer(n).get_string_from_ascii())
 var bytes:=f.get_buffer(f.get_length()-f.get_position()).decompress(size,FileAccess.COMPRESSION_DEFLATE)
 assert(bytes.size()==size)
 return [head,bytes]

static func unpack(path:String)->PackedByteArray:
 var file:=FileAccess.open(path,FileAccess.READ)
 var size:=file.get_32()
 var raw:=file.get_buffer(file.get_length()-4).decompress(size,FileAccess.COMPRESSION_DEFLATE)
 assert(raw.size()==size)
 return raw

static func relief(size:int)->PackedByteArray:
 var file:=FileAccess.open(ALP+"ridge%d.rte"%size,FileAccess.READ)
 var magic:=file.get_buffer(4).get_string_from_ascii()
 var chunks:=file.get_32()
 var length:=file.get_32()
 var raw:=file.get_buffer(file.get_length()-12).decompress(length,FileAccess.COMPRESSION_DEFLATE)
 assert(magic=="NTR2" and raw.size()==length and chunks==64)
 return raw

static func pines(fine:bool)->Array:
 var file:=FileAccess.open(ALP+"treeline.rte",FileAccess.READ)
 var magic:=file.get_buffer(4).get_string_from_ascii()
 var count:=file.get_32()
 var bytes:=file.get_32()
 var raw:=file.get_buffer(file.get_length()-12).decompress(bytes,FileAccess.COMPRESSION_DEFLATE)
 assert(magic=="PINE" and bytes==raw.size())
 var cells:=[]
 var k:=0
 for i in count:
  var n:=raw.decode_u32(k)
  k+=4
  var table:=raw.slice(k,k+68*n).to_float32_array()
  k+=68*n
  # Column 17 is the second ground hit, for the 384-sample elevation mesh.
  for j in n:
   for f in 16:table[j*16+f]=table[j*17+f]
   if not fine:table[j*16+7]=table[j*17+16]
  table.resize(n*16)
  cells.append(table)
 assert(k==bytes)
 return cells

static func volume()->PackedByteArray:
 return FileAccess.get_file_as_bytes(VOLUME).decompress(224*224*224*4,FileAccess.COMPRESSION_DEFLATE)

func begin(level:int):
 var fine:=level==0
 var side:=768 if fine else 384
 var tasks:={
  "cloud":volume, "library":read_grove.bind("library"),
  "pass":read_grove.bind("pass"), "apron":read_grove.bind("apron"),
  "trail":read_grove.bind("trail"), "benches":unpack.bind(ALP+"benches.rte"),
  side:relief.bind(side), "pines":pines.bind(fine)}
 for label in ["haul0","haul1","ice1441","ice362","rockcuts","gallery","brook320","brook1052","brook1825"]:
  tasks[label]=unpack.bind(SHORE+label+".rte")
 total=tasks.size()
 if thread.start(_inflate.bind(tasks))!=OK:_inflate(tasks)

func _inflate(tasks:Dictionary):
 for key in tasks:
  lock.lock()
  var stop:=abort
  lock.unlock()
  if stop:break
  pending[key]=tasks[key].call()
  lock.lock()
  finished+=1
  lock.unlock()

func progress()->float:
 lock.lock()
 var value:=float(finished)/maxi(total,1)
 lock.unlock()
 return value

func complete()->bool:
 if not thread.is_started():return true
 if thread.is_alive():return false
 thread.wait_to_finish()
 return true

func close():
 lock.lock()
 abort=true
 lock.unlock()
 if thread.is_started():thread.wait_to_finish()
 pending.clear()
