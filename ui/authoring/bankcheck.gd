extends SceneTree

const Mix = preload("res://ui/audio.gd")
const Bank = preload("res://ui/sound_bank.gd")

func _initialize() -> void:
	var failures := 0
	print("AudioServer ",AudioServer.get_mix_rate())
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
