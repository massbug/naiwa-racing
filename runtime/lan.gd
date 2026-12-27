extends RefCounted
## One authoritative ENet host. Only the host advances the simulation.
## Channel 0 carries room transitions, 1 carries disposable driving updates.
signal changed
signal failed(reason: String)
signal started
signal finished

const PORT := 35470
const VERSION := "NAIWA3"
const SURFACES := ["road","gravel","timber","water","mud","grass","snow","ice","powder"]
const BUTTONS := ["throttle","brake","nitro","skill","alt","cancel_charge"]
const Race = preload("res://race/race.gd")
var peer: ENetMultiplayerPeer
var host := false
var seats := {} # peer ID -> driver
var ready := {}
var chosen := 0
var woods := false
var pace := 1
var race_seed := 0
var running := false
var ended := false
var race
var countdown := 3.2
var address := ""
var discovery: PacketPeerUDP
var next_ping := 0
var deadline := 0
var inputs := {}
var last_input := {}
var events := []
var fields := []
var last_frame := -1
var frame := 0
var send_in := 0.
var finish_limit := 180.*Race.Run.LAPS
var launch_down := {}
var pending := []
var fragment_id := -1
var fragments := PackedByteArray()
const CHUNK := 1180

func browse():
	discovery = PacketPeerUDP.new()
	if discovery.bind(0,"0.0.0.0") == OK:
		discovery.set_broadcast_enabled(true)
	else:
		discovery = null

func create() -> Error:
	peer = ENetMultiplayerPeer.new()
	var err := peer.create_server(PORT,4,2)
	if err != OK:
		peer = null
		return err
	host = true
	seats[1] = chosen
	ready[1] = true
	peer.peer_disconnected.connect(_depart)
	if discovery: discovery.close()
	discovery = PacketPeerUDP.new()
	if discovery.bind(PORT+1,"0.0.0.0") != OK: discovery = null
	changed.emit()
	return OK

func join(ip: String) -> Error:
	if not ip.is_valid_ip_address() or ":" in ip: return ERR_INVALID_PARAMETER
	peer = ENetMultiplayerPeer.new()
	peer.peer_connected.connect(_connected)
	var err := peer.create_client(ip,PORT,2)
	if err != OK:
		peer = null
		return err
	deadline = Time.get_ticks_msec()+6000
	if discovery: discovery.close()
	discovery = null
	changed.emit()
	return OK

func _connected(id):
	if id == 1: _send([VERSION,chosen],1)

func _depart(id):
	if not seats.has(id): return
	var idx = seats[id]
	seats.erase(id)
	ready.erase(id)
	if running:
		race.cars[idx].bot = true
		inputs.erase(idx)
	elif not ended: _room()

func close():
	if discovery: discovery.close()
	discovery = null
	if peer: peer.close()
	peer = null
	race = null

func _send(msg, id := 0, fast := false):
	peer.set_target_peer(id)
	peer.transfer_channel = 1 if fast else 0
	peer.transfer_mode = MultiplayerPeer.TRANSFER_MODE_UNRELIABLE_ORDERED if fast else MultiplayerPeer.TRANSFER_MODE_RELIABLE
	var data := var_to_bytes(msg)
	if host and data.size()>900:
		var compressed := data.compress(FileAccess.COMPRESSION_ZSTD)
		var length := PackedByteArray()
		length.resize(4)
		length.encode_s32(0,-data.size())
		length.append_array(compressed)
		data = length
	if fast and host and data.size()>CHUNK:
		# Ordered channel: discard incomplete frames instead of blocking
		# newer positions on a missing fragment.
		for offset in range(0,data.size(),CHUNK):
			var part := PackedByteArray()
			part.resize(12)
			part.encode_s32(0,-70000)
			part.encode_u32(4,frame)
			part.encode_u16(8,offset)
			part.encode_u16(10,data.size())
			part.append_array(data.slice(offset,offset+CHUNK))
			peer.put_packet(part)
	else:
		peer.put_packet(data)

func _room():
	_send(["room",seats,ready,woods,pace])
	changed.emit()

func select_car(idx: int):
	if host: _request(1,["car",idx])
	else: _send(["car",idx],1)

func toggle_ready():
	_send(["ready",not ready[peer.get_unique_id()]],1)

func can_start() -> bool:
	return host and not running and not ended and seats.size()>=2 and not false in ready.values()

func start():
	if not can_start(): return
	peer.refuse_new_connections = true
	race_seed = randi() & 0x7fffffff
	_send(["start",race_seed])
	_begin()

func _begin():
	running = true
	started.emit()

func attach(game):
	race = game
	# Use the same scalar layout on both platforms. Static specs and pickup
	# geometry come from the shared seed. Never send object references.
	for key in game.me:
		if typeof(game.me[key]) in [TYPE_FLOAT,TYPE_INT,TYPE_BOOL] and key not in ["idx","bot"]:
			fields.append(key)
	if host:
		for idx in seats.values():
			var car = game.cars[idx]
			car.bot = false
			car.pilot = false
			car.cd = 0.
			if idx != chosen: inputs[idx] = {}
		game.remote_inputs = inputs
		game.event.connect(_record)

func _record(kind,c,data):
	if kind in ["note","hint","pass","drift","drift_stage"]: return
	events.append([kind,c.idx,_pack_item(data) if data is Dictionary else data])

func _pack_item(item):
	var copy = item.duplicate()
	for key in ["owner","foe"]:
		if copy.has(key): copy[key] = copy[key].idx
	return copy

func _restore(item):
	for key in ["owner","foe"]:
		if item.has(key): item[key] = race.cars[item[key]]
	return item

func _discover(now):
	if not discovery or running or ended: return
	if not host and now>=next_ping:
		next_ping = now+1500
		discovery.set_dest_address("255.255.255.255",PORT+1)
		discovery.put_packet(VERSION.to_utf8_buffer())
	for i in mini(16,discovery.get_available_packet_count()):
		var data = discovery.get_packet()
		var ip = discovery.get_packet_ip()
		if host and data == VERSION.to_utf8_buffer():
			discovery.set_dest_address(ip,discovery.get_packet_port())
			discovery.put_packet((VERSION+"!").to_utf8_buffer())
		elif not host and data == (VERSION+"!").to_utf8_buffer() and address!=ip:
			address = ip
			changed.emit()

func poll():
	var now := Time.get_ticks_msec()
	_discover(now)
	if not peer: return
	if ended:
		if host: peer.poll()
		return
	peer.poll()
	if not host and (peer.get_connection_status()==MultiplayerPeer.CONNECTION_DISCONNECTED or now>deadline):
		failed.emit("连接中断，请检查房主地址、网络和房间人数")
		return
	for i in mini(128,peer.get_available_packet_count()):
		var id := peer.get_packet_peer()
		var buf := peer.get_packet()
		if buf.size()>(128 if host else 65536) or buf.size()<8: continue
		if not host and buf.decode_s32(0)==-70000:
			if buf.size()<=12 or buf.size()>CHUNK+12: continue
			var seq := buf.decode_u32(4)
			if seq!=fragment_id:
				fragment_id = seq
				fragments.clear()
			if buf.decode_u16(8)!=fragments.size(): continue
			fragments.append_array(buf.slice(12))
			if fragments.size()!=buf.decode_u16(10): continue
			buf = fragments
			fragments = PackedByteArray()
		if not host and buf.size()>=4 and buf.decode_s32(0)<0:
			var length := -buf.decode_s32(0)
			if length>65536: continue
			buf = buf.slice(4).decompress(length,FileAccess.COMPRESSION_ZSTD)
		var msg = bytes_to_var(buf)
		if not msg is Array or msg.size()<2 or not msg[0] is String: continue
		if not host and msg[0] in ["frame","end"] and not _valid_frame(msg):
			failed.emit("房主的比赛数据不兼容")
			return
		if host: _request(id,msg)
		elif id==1:
			if msg[0]!="ping" or not seats.is_empty(): deadline = now+9000
			_receive(msg)
		if not peer or ended: return
	if host and not running and now>=next_ping:
		next_ping = now+2000
		_send(["ping",0])
	if host and running:
		for idx in inputs:
			if now-last_input.get(idx,0)>500: inputs[idx] = {}

func _request(id, msg):
	var arg = msg[1]
	if running:
		if not seats.has(id) or msg[0]!="drive" or not arg is PackedByteArray or arg.size()!=3: return
		var idx = seats[id]
		var keys := {"steer":(int(arg[0])-127)/127.,"pitch":(int(arg[1])-127)/127.}
		for i in BUTTONS.size():
			var key = BUTTONS[i]
			keys[key] = bool(arg[2] & (1<<i)) or (key in ["skill","alt","cancel_charge"] and inputs[idx].get(key,false))
		if countdown>0 and countdown<=.72 and keys.nitro and not launch_down.get(idx,false):
			race.cars[idx].launch = 1.26
		launch_down[idx] = keys.nitro
		inputs[idx] = keys
		last_input[idx] = Time.get_ticks_msec()
		return
	if ended: return
	if msg[0]==VERSION and not seats.has(id) and arg is int and arg>=0 and arg<5 and seats.size()<5:
		while arg in seats.values(): arg = (arg+1)%5
		seats[id] = arg
		ready[id] = false
	elif not seats.has(id): return
	elif msg[0]=="car" and arg is int and arg>=0 and arg<5 and arg not in seats.values():
		seats[id] = arg
		if id==1: chosen = arg
		else: ready[id] = false
	elif msg[0]=="ready" and arg is bool: ready[id] = arg
	else: return
	_room()

func drive(keys):
	var bits := 0
	for i in BUTTONS.size():
		if keys.get(BUTTONS[i],false): bits |= 1<<i
	_send(["drive",PackedByteArray([roundi(127+127*keys.get("steer",0.)),roundi(127+127*keys.get("pitch",0.)),bits])],1,true)

func _valid_item(item) -> bool:
	if not item is Dictionary: return false
	for key in ["owner","foe"]:
		if item.has(key) and (not item[key] is int or item[key]<0 or item[key]>4): return false
	return true

func _valid_frame(msg) -> bool:
	if msg.size()!=10 or not msg[2] is float or not msg[3] is float or not msg[4] is int: return false
	if msg[4]<0 or msg[4]>=(1 << Race.Run.LAPS): return false
	if not msg[5] is PackedFloat32Array or not msg[6] is Array or not msg[7] is Array: return false
	if not msg[8] is Dictionary or not msg[9] is Array or msg[9].size()!=5: return false
	for i in 5:
		if not msg[9][i] is int or not i in msg[9]: return false
	for item in msg[6]:
		if not _valid_item(item) or not item.has_all(["owner","kind","s","u","h","n"]): return false
	for e in msg[7]:
		if not e is Array or e.size()!=3 or not e[0] is String or not e[1] is int or e[1]<0 or e[1]>4: return false
		if e[2] is Dictionary and not _valid_item(e[2]): return false
	return true

func _receive(msg):
	match msg[0]:
		"room":
			if running or msg.size()!=5 or not msg[1] is Dictionary or not msg[2] is Dictionary: return
			var id = peer.get_unique_id()
			if not msg[1].has(id) or msg[1].size()>5: return
			for k in msg[1]:
				if not msg[1][k] is int or msg[1][k]<0 or msg[1][k]>4 or not msg[2].get(k) is bool: return
			if not msg[3] is bool or not msg[4] is int or msg[4]<0 or msg[4]>2: return
			seats = msg[1]
			ready = msg[2]
			chosen = seats[id]
			woods = msg[3]
			pace = msg[4]
			changed.emit()
		"start":
			if not running and seats.size()>=2 and msg[1] is int:
				race_seed = msg[1]
				_begin()
		"frame","end":
			if not running or msg.size()!=10 or not msg[1] is int or msg[1]<=last_frame: return
			last_frame = msg[1]
			if not pending.is_empty(): msg[7] = pending[7]+msg[7]
			pending = msg
			if msg[0]=="end":
				apply_frame()
				_end()

func publish(dt):
	var active := 0
	for c in race.cars:
		if c.finish: finish_limit = minf(finish_limit,c.finish+30.)
		elif not c.out: active+=1
	var final = active==0 or race.time>=finish_limit
	send_in -= dt
	if send_in>0 and not final: return
	send_in = maxf(0.,send_in+1./30.)
	frame+=1
	var values := PackedFloat32Array()
	for c in race.cars:
		values.append(float(SURFACES.find(c.surface)))
		for key in fields: values.append(float(c[key]))
		for key in ["throttle","brake","accel","boost"]: values.append(float(c.drive[key]))
	var items := []
	for item in race.items: items.append(_pack_item(item))
	_send(["end" if final else "frame",frame,countdown,race.time,race.opened_laps,values,items,events,seats,race.leaders.map(func(c): return c.idx)],0,not final)
	events.clear()
	if final: _end()

func apply_frame():
	if pending.is_empty(): return
	var msg = pending
	pending = []
	var values = msg[5]
	if not values is PackedFloat32Array or values.size()!=5*(fields.size()+5): return
	countdown = msg[2]
	race.time = msg[3]
	race.opened_laps = msg[4]
	seats = msg[8]
	var n := 0
	# Derive one-shot cues from authoritative state. A lost datagram must
	# not suppress the release, or repeat it on the next good frame.
	var cues := []
	for c in race.cars:
		var previous: int = c.tier
		var releases: int = c.drifts
		c.surface = SURFACES[clampi(int(values[n]),0,SURFACES.size()-1)]
		n+=1
		for key in fields:
			c[key] = type_convert(values[n],typeof(c[key]))
			n+=1
		c.tier = clampi(c.tier,0,3)
		c.release_tier = clampi(c.release_tier,0,3)
		if c.drifts>releases and c.drift_flash>0.: cues.append(["drift",c.idx,c.arc])
		elif c.tier>previous: cues.append(["drift_stage",c.idx,c.tier])
		for key in ["throttle","brake","accel","boost"]:
			c.drive[key] = values[n]
			n+=1
	race.sync_drives()
	race.items.clear()
	for item in msg[6]: race.items.append(_restore(item))
	for i in 5: race.leaders[i] = race.cars[msg[9][i]]
	race.rank = race.leaders.find(race.me)+1
	for e in msg[7]+cues:
		var car = race.me if e[0]=="go" else race.cars[e[1]]
		race.event.emit(e[0],car,_restore(e[2]) if e[2] is Dictionary else e[2])

func _end():
	ended = true
	running = false
	race.done = true
	finished.emit()
