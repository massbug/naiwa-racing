extends SceneTree

const Mix = preload("res://ui/audio.gd")
const Bank = preload("res://ui/sound_bank.gd")
const Score = preload("res://ui/theme.gd")

func _initialize() -> void:
	var failures := 0
	print("AudioServer ",AudioServer.get_mix_rate())
	# The file itself is the loop. A beat-count override can truncate the tail.
	for entry in [[Score.SONG,99,32],[Score.EVENTS,140,72],[Score.SPECTATE,132,64],
			[Score.RACE_SONG,174,48],[Score.FOREST_SONG,168,56],[Score.VICTORY,112,16],[Score.RETRY,92,16]]:
		var song: AudioStreamOggVorbis = entry[0]
		var duration: float = entry[2]*240./entry[1]
		if not song.loop or song.loop_offset!=0. or song.bpm!=entry[1] or song.beat_count!=0 or absf(song.get_length()-duration)>.001:
			push_error("Check loop settings and downbeat length of "+song.resource_path)
			failures+=1
	if Bank.LOOPS.size()!=Mix.LOOPS.size():
		push_error("Mismatched loop count")
		failures+=1
	for i in Mix.LOOPS.size():
		if not Bank.LOOPS.has(Mix.LOOPS[i]):
			push_error("Missing loop. "+Mix.LOOPS[i])
			failures+=1
		if i>=Mix.CAR and not Bank.CUES.has("retire_"+Mix.LOOPS[i]):
			push_error("Missing retirement cue. "+Mix.LOOPS[i])
			failures+=1
	for pair in Mix.FLEX:
		for key in pair:
			if not Bank.CUES.has(key):
				push_error("Missing chassis accent. "+key)
				failures+=1
	var mix := Mix.new()
	if mix.levels.GROUPS.size()!=Mix.LOOPS.size():
		push_error("Missing mixer gain mapping")
		failures+=1
	for key in Bank.VARIANTS:
		var options: Array = Bank.VARIANTS[key]
		if options.size()<2 or options[0]!=key:
			push_error("Invalid alternatives for "+key)
			failures+=1
			continue
		var seen := {}
		for name in options:
			if seen.has(name) or not Bank.CUES.has(name):
				push_error("Duplicate or missing recording. "+name)
				failures+=1
			seen[name] = true
		var previous := ""
		var batch := {}
		for i in 64:
			if i%options.size()==0: batch.clear()
			var take := mix._take(key)
			if take==previous or not seen.has(take) or batch.has(take):
				push_error("Invalid rotation for "+key)
				failures+=1
			batch[take] = true
			previous = take
	mix.free()
	var bytes := 0
	for name in Bank.LOOPS.keys()+Bank.CUES.keys():
		var clip: AudioStreamWAV = Bank.LOOPS.get(name,Bank.CUES.get(name))
		var loop := Bank.LOOPS.has(name)
		var expected := AudioStreamWAV.LOOP_FORWARD if loop else AudioStreamWAV.LOOP_DISABLED
		if not clip:
			push_error("Missing sound. " + str(name))
			failures+=1
			continue
		var frames := roundi(clip.mix_rate*clip.get_length())
		bytes += frames*(4 if clip.stereo else 2)
		if clip.loop_mode!=expected or clip.mix_rate!=32000: failures+=1
		if loop and (clip.loop_begin!=0 or absi(frames-clip.loop_end)>1): failures+=1
		if clip.format!=AudioStreamWAV.FORMAT_16_BITS or frames<=0: failures+=1
		print(name," ",clip.get_length()," ",clip.loop_mode," ",clip.loop_begin," ",clip.loop_end)
	print("Loop / cue count ",Bank.LOOPS.size()," / ",Bank.CUES.size()," PCM bytes ",bytes)
	print("Bank failures ",failures)
	quit(failures)
