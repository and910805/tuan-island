extends SceneTree
## Standalone test for the stone-shelled crab cues. Preloads only the pure Crab module and the
## audio script; `main` and `sound` are tiny stand-ins.
## This checks the sample data and the player plumbing. It cannot judge how the cues sound.

const Crab=preload("res://scripts/stone_shelled_crab.gd")
const CrabAudio=preload("res://scripts/stone_shelled_crab_audio.gd")
const CUES:=["crab_clack","crab_hammer","crab_wheel","crab_scuttle","crab_chime","crab_rumble","crab_soft"]
var checks:=0
var failures:=0

func expect(ok:bool,message:String) -> void:
	checks+=1
	if not ok:
		failures+=1
		push_error(message)
		print("FAIL: ",message)

func _initialize() -> void:
	check_ids()
	check_streams()
	check_determinism()
	# The root window only enters the tree once the main loop is running.
	await process_frame
	check_gain_and_play()
	await check_play_all()
	print("STONE_SHELLED_CRAB_AUDIO_TESTS checks=%d failures=%d"%[checks,failures])
	quit(int(failures>0))

func make_node(source:String) -> Node:
	var script:=GDScript.new()
	script.source_code=source
	script.reload()
	var node:=Node.new()
	node.set_script(script)
	return node

func make_main(level:float) -> Node:
	var main:=make_node("extends Node\nvar sound:Node\n")
	var sound:=make_node("extends Node\nvar level:=0.0\nvar asked:=\"\"\nvar player=null\nvar cue_kind:=\"\"\nfunc cue_gain(kind:String) -> float:\n\tasked=kind\n\treturn level\n")
	sound.set("level",level)
	main.add_child(sound)
	main.set("sound",sound)
	return main

func voice_of(main:Node) -> AudioStreamPlayer:
	return main.get("sound").get_node_or_null(CrabAudio.PLAYER_NAME) as AudioStreamPlayer

func check_ids() -> void:
	expect(CrabAudio.PLAYER_NAME=="StoneCrabCue","Player node name")
	expect(CrabAudio.GAIN_KIND=="ceramic_chime","Gain kind is the chime family")
	expect(CrabAudio.CUES==CUES,"Cue ids are the seven documented ids")
	expect(CrabAudio.CUES==Crab.CUES+Crab.ADVENTURE_CUES,"Cue ids match the rules module")
	for cue in CUES:
		expect(CrabAudio.valid_cue(cue),"%s is valid"%cue)
		expect(CrabAudio.DURATIONS.has(cue) and CrabAudio.PEAKS.has(cue),"%s has duration and peak"%cue)
	for cue in ["","action","crab","crab_clack ","CRAB_CHIME","shy_peek"]:
		expect(not CrabAudio.valid_cue(cue),"'%s' is not valid"%cue)
		expect(CrabAudio.make_stream(cue)==null,"'%s' has no stream"%cue)

func peak_of(data:PackedByteArray) -> float:
	var peak:=0
	for i in range(0,data.size(),2):
		peak=maxi(peak,absi(data.decode_s16(i)))
	return peak/32767.0

func jump_of(data:PackedByteArray) -> float:
	var jump:=0
	var last:=0
	for i in range(0,data.size(),2):
		var value:=data.decode_s16(i)
		jump=maxi(jump,absi(value-last))
		last=value
	return jump/32767.0

func zero_crossings(data:PackedByteArray) -> int:
	var count:=0
	var last:=0
	for i in range(0,data.size(),2):
		var value:=data.decode_s16(i)
		if value!=0:
			if last!=0 and (value>0)!=(last>0):count+=1
			last=value
	return count

func seconds_of(cue:String) -> float:
	return (CrabAudio.make_stream(cue) as AudioStreamWAV).data.size()/2.0/22050.0

func check_streams() -> void:
	CrabAudio.reset_cache()
	var seen:Array[PackedByteArray]=[]
	for cue in CUES:
		var stream:=CrabAudio.make_stream(cue) as AudioStreamWAV
		expect(stream!=null,"%s builds a WAV stream"%cue)
		if stream==null:continue
		expect(stream.format==AudioStreamWAV.FORMAT_16_BITS and stream.mix_rate==22050 and not stream.stereo,"%s is 22050 Hz 16-bit mono"%cue)
		expect(stream.loop_mode==AudioStreamWAV.LOOP_DISABLED,"%s does not loop"%cue)
		var data:=stream.data
		var seconds:=data.size()/2.0/22050.0
		expect(data.size()%2==0 and absf(seconds-float(CrabAudio.DURATIONS[cue]))<0.001,"%s lasts %.3fs, documented %.2fs"%[cue,seconds,float(CrabAudio.DURATIONS[cue])])
		expect(is_equal_approx(stream.get_length(),seconds),"%s reports its length"%cue)
		var peak:=peak_of(data)
		expect(peak>=0.05 and peak<=0.15,"%s peak %.3f is audible but modest"%[cue,peak])
		expect(absf(peak-float(CrabAudio.PEAKS[cue]))<0.002,"%s is normalized to its target peak (%.3f)"%[cue,peak])
		expect(absi(data.decode_s16(0))<=64 and absi(data.decode_s16(data.size()-2))<=64,"%s starts and ends at silence"%cue)
		if cue==Crab.CUE_CHIME or cue==Crab.CUE_SOFT:expect(jump_of(data)<peak*0.6,"%s has no click-sized jumps"%cue)
		var edge:=int(22050*0.002)*2
		expect(peak_of(data.slice(0,edge))<peak*0.5 and peak_of(data.slice(data.size()-edge))<peak*0.2,"%s fades in and out"%cue)
		expect(CrabAudio.make_stream(cue)==stream,"%s is cached"%cue)
		for other in seen:
			expect(other!=data,"%s differs from the earlier cues"%cue)
		seen.append(data)
	# Sequences stay intelligible: nothing in them is cut off by the next stagger.
	for cue in [Crab.CUE_HAMMER,Crab.CUE_WHEEL,Crab.CUE_SOFT]:
		expect(seconds_of(cue)<=CrabAudio.STAGGER,"%s finishes within STAGGER"%cue)
	expect(CrabAudio.STAGGER>=0.45 and CrabAudio.STAGGER<=0.6,"STAGGER is a sensible gap")
	# Character: ticks are noisy, the chime is tonal, the rumble is low and the longest cue.
	var chime:=(CrabAudio.make_stream(Crab.CUE_CHIME) as AudioStreamWAV).data
	var scuttle:=(CrabAudio.make_stream(Crab.CUE_SCUTTLE) as AudioStreamWAV).data
	var rumble:=(CrabAudio.make_stream(Crab.CUE_RUMBLE) as AudioStreamWAV).data
	var chime_rate:=zero_crossings(chime)/(chime.size()/2.0)
	var scuttle_rate:=zero_crossings(scuttle)/(scuttle.size()/2.0)
	var rumble_rate:=zero_crossings(rumble)/(rumble.size()/2.0)
	expect(scuttle_rate>chime_rate*2.0,"Scuttle is noisy ticks, chime is tonal")
	expect(rumble_rate<chime_rate,"Rumble is lower than the chime")
	for cue in CUES:
		if cue!=Crab.CUE_RUMBLE:expect(seconds_of(cue)<seconds_of(Crab.CUE_RUMBLE),"Rumble is longer than %s"%cue)
	# Rumble is not near-silent in its middle (a telegraph must be audible).
	var mid:=rumble.slice(int(22050*0.3)*2,int(22050*0.6)*2)
	expect(peak_of(mid)>=0.06,"Rumble stays audible through its middle")
	# Soft boop descends: more zero crossings in its first 40 ms than in the next 40 ms.
	var soft:=(CrabAudio.make_stream(Crab.CUE_SOFT) as AudioStreamWAV).data
	var window:=int(22050*0.04)*2
	expect(zero_crossings(soft.slice(0,window))>zero_crossings(soft.slice(window,window*2)),"Soft boop descends")
	# Chime ascends: later note crosses zero more often than the first.
	var first:=zero_crossings(chime.slice(int(22050*0.02)*2,int(22050*0.12)*2))
	var last:=zero_crossings(chime.slice(int(22050*0.40)*2,int(22050*0.50)*2))
	expect(last>first,"Chime ascends")
	# Multi-tick cues: the clack has a quiet gap between its two clicks.
	var clack:=(CrabAudio.make_stream(Crab.CUE_CLACK) as AudioStreamWAV).data
	var between:=peak_of(clack.slice(int(22050*0.085)*2,int(22050*0.125)*2))
	expect(between<float(CrabAudio.PEAKS[Crab.CUE_CLACK])*0.3,"Clack is two separate clicks")

func check_determinism() -> void:
	var before:Dictionary={}
	for cue in CUES:
		before[cue]=(CrabAudio.make_stream(cue) as AudioStreamWAV).data.duplicate()
	CrabAudio.reset_cache()
	expect(CrabAudio._streams.is_empty(),"reset_cache forgets the streams")
	for cue in CUES:
		var rebuilt:=CrabAudio.make_stream(cue) as AudioStreamWAV
		expect(rebuilt.data==before[cue],"%s rebuilds byte-identical"%cue)

func check_gain_and_play() -> void:
	expect(CrabAudio.gain(null)==0.0,"Null main has no gain")
	CrabAudio.play(null,Crab.CUE_CLACK)
	CrabAudio.play_all(null,[Crab.CUE_HAMMER,Crab.CUE_WHEEL])
	var bare:=Node.new()
	expect(CrabAudio.gain(bare)==0.0,"A main without a sound node has no gain")
	CrabAudio.play(bare,Crab.CUE_CLACK)
	CrabAudio.play_all(bare,[Crab.CUE_HAMMER,Crab.CUE_WHEEL])
	bare.free()
	expect(CrabAudio.gain(bare)==0.0,"A freed main has no gain")
	CrabAudio.play(bare,Crab.CUE_CLACK)
	CrabAudio.play_all(bare,[Crab.CUE_CLACK])
	expect(true,"play and play_all survive null, bare and freed mains")
	var muted:=make_main(0.0)
	root.add_child(muted)
	expect(CrabAudio.gain(muted)==0.0,"Zero volume gives zero gain")
	CrabAudio.play(muted,Crab.CUE_CLACK)
	expect(voice_of(muted)==null,"Muted play creates no player")
	muted.get("sound").set("level",NAN)
	expect(CrabAudio.gain(muted)==0.0,"A non-finite volume is treated as off")
	muted.free()
	var main:=make_main(0.25)
	root.add_child(main)
	expect(is_equal_approx(CrabAudio.gain(main),0.25),"Gain follows the sound node")
	expect(main.get("sound").get("asked")==CrabAudio.GAIN_KIND,"Gain asks for the chime family")
	main.get("sound").set("level",0.5)
	expect(is_equal_approx(CrabAudio.gain(main),0.5),"Gain follows a changed level")
	main.get("sound").set("level",0.25)
	CrabAudio.play(main,"not_a_cue")
	expect(voice_of(main)==null,"An invalid cue creates no player")
	CrabAudio.play(main,Crab.CUE_CLACK)
	var voice:=voice_of(main)
	expect(voice!=null and voice.stream==CrabAudio.make_stream(Crab.CUE_CLACK),"Play creates the named player with the cue stream")
	expect(voice!=null and is_equal_approx(voice.volume_db,linear_to_db(0.25)),"Player volume follows the gain")
	CrabAudio.play(main,Crab.CUE_RUMBLE)
	expect(voice_of(main)==voice and voice.stream==CrabAudio.make_stream(Crab.CUE_RUMBLE),"The same player is reused for the next cue")
	expect(main.get("sound").get_child_count()==1,"Only one player is ever added")
	CrabAudio.play(main,"not_a_cue")
	expect(voice.stream==CrabAudio.make_stream(Crab.CUE_RUMBLE),"An invalid cue leaves the player alone")
	main.get("sound").set("level",0.0)
	CrabAudio.play(main,Crab.CUE_CHIME)
	expect(not voice.playing and voice.stream==CrabAudio.make_stream(Crab.CUE_RUMBLE),"Muting stops the player instead of starting a cue")
	main.free()

func check_play_all() -> void:
	var main:=make_main(0.25)
	root.add_child(main)
	CrabAudio.play_all(main,[])
	CrabAudio.play_all(main,["nope",7,null])
	expect(voice_of(main)==null,"play_all with nothing valid plays nothing")
	CrabAudio.play_all(main,["nope",Crab.CUE_HAMMER,Crab.CUE_CHIME])
	var voice:=voice_of(main)
	expect(voice!=null and voice.stream==CrabAudio.make_stream(Crab.CUE_HAMMER),"The first valid cue plays at once")
	await create_timer(CrabAudio.STAGGER*0.5).timeout
	expect(voice.stream==CrabAudio.make_stream(Crab.CUE_HAMMER),"The second cue waits for its stagger")
	await create_timer(CrabAudio.STAGGER).timeout
	expect(voice.stream==CrabAudio.make_stream(Crab.CUE_CHIME),"The second cue plays after the stagger")
	CrabAudio.play_all(main,[Crab.CUE_HAMMER,Crab.CUE_WHEEL,Crab.CUE_SCUTTLE])
	expect(voice.stream==CrabAudio.make_stream(Crab.CUE_HAMMER),"Repair sequence starts at once")
	await create_timer(CrabAudio.STAGGER*1.5).timeout
	expect(voice.stream==CrabAudio.make_stream(Crab.CUE_WHEEL),"Repair second: wheel")
	await create_timer(CrabAudio.STAGGER).timeout
	expect(voice.stream==CrabAudio.make_stream(Crab.CUE_SCUTTLE),"Repair third: scuttle")
	await create_timer(CrabAudio.STAGGER).timeout
	CrabAudio.play_all(main,[Crab.CUE_SOFT,Crab.CUE_WHEEL,Crab.CUE_SCUTTLE])
	expect(voice.stream==CrabAudio.make_stream(Crab.CUE_SOFT),"Soft sequence starts at once")
	await create_timer(CrabAudio.STAGGER*1.5).timeout
	expect(voice.stream==CrabAudio.make_stream(Crab.CUE_WHEEL),"Soft second: wheel")
	await create_timer(CrabAudio.STAGGER).timeout
	expect(voice.stream==CrabAudio.make_stream(Crab.CUE_SCUTTLE),"Soft third: scuttle")
	await create_timer(CrabAudio.STAGGER).timeout
	CrabAudio.play_all(main,[Crab.CUE_SOFT,Crab.CUE_WHEEL])
	main.free()
	await create_timer(CrabAudio.STAGGER*1.5).timeout
	expect(not is_instance_valid(main),"A pending cue is dropped quietly when main is freed")
	var loose:=make_main(0.25)
	CrabAudio.play(loose,Crab.CUE_CLACK)
	CrabAudio.play_all(loose,[Crab.CUE_CLACK,Crab.CUE_CHIME])
	expect(voice_of(loose)==null,"Outside the scene tree nothing is created or played")
	loose.free()
