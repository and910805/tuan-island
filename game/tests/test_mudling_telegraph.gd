extends SceneTree
## Candidate (unexecuted) standalone test for the mudling windup telegraph. Loads only
## mudling_telegraph.gd / mudling_telegraph_audio.gd / mine_depths.gd; `main`, `session` and
## `sound` are tiny stand-ins, so no World/Session/scene is needed.
## It checks decisions, dedup, settings plumbing and pixel geometry. It cannot judge how the
## lane looks or how the cue sounds (native screenshots / listening are separate).

const Tele=preload("res://scripts/mudling_telegraph.gd")
const TeleAudio=preload("res://scripts/mudling_telegraph_audio.gd")
const MineDepths=preload("res://scripts/mine_depths.gd")
var checks:=0
var failures:=0

func expect(ok:bool,message:String) -> void:
	checks+=1
	if not ok:
		failures+=1
		push_error(message)

func _initialize() -> void:
	check_window()
	check_filters()
	check_dedup_keys()
	check_streams()
	check_shape()
	# The root window only enters the tree once the main loop is running.
	await process_frame
	await check_observe()
	await check_settings()
	await check_freed_and_idle()
	# Drain mixed buffers before releasing the fixture stream cache at shutdown.
	await create_timer(0.12).timeout
	TeleAudio.reset_cache()
	print("MUDLING_TELEGRAPH_TESTS checks=%d failures=%d"%[checks,failures])
	quit(int(failures>0))

func snap(time:float,strike_at:float,origin_x:=18.7,mode:="adventure",region:="mine_1",alcove:=0,id:="p1",dodged:=false) -> Dictionary:
	var person:={"x":origin_x,"y":13.0,"mud_alcove":alcove,"mud_duel":{"strike_at":strike_at,"origin_x":origin_x,"dodged":dodged}}
	return {"time":time,"world_mode":mode,"region_id":region,"players":{id:person,"other":{"x":3.0,"y":3.0,"mud_alcove":0}}}

func make_node(source:String) -> Node:
	var script:=GDScript.new()
	script.source_code=source
	script.reload()
	var node:=Node.new()
	node.set_script(script)
	return node

func make_main(level:float,captions:=true,own:="p1") -> Node:
	var main:=make_node("extends Node\nvar sound:Node\nvar session:Object\nvar playing:=true\nvar said:Array=[]\nfunc _caption(message:String,priority:int) -> void:\n\tsaid.append([message,priority])\n")
	var sound:=make_node("extends Node\nvar level:=0.0\nvar asked:=\"\"\nvar activity_captions:=true\nvar player=null\nvar cue_kind:=\"\"\nfunc cue_gain(kind:String) -> float:\n\tasked=kind\n\treturn level\n")
	sound.set("level",level)
	sound.set("activity_captions",captions)
	var script:=GDScript.new()
	script.source_code="extends RefCounted\nvar own_id:=\"\"\n"
	script.reload()
	var session:Object=script.new()
	session.set("own_id",own)
	main.add_child(sound)
	main.set("sound",sound)
	main.set("session",session)
	root.add_child(main)
	return main

func voice_of(main:Node) -> AudioStreamPlayer:
	return main.get("sound").get_node_or_null(TeleAudio.PLAYER_NAME) as AudioStreamPlayer

func clear_voice(voice:AudioStreamPlayer) -> void:
	if voice!=null:
		# These synthetic snapshots can schedule several plays in one frame.
		# Give each start a chance to reach the audio mixer before stopping it.
		await create_timer(0.08).timeout
		voice.stop()
		voice.stream=null

func close_fixture(main:Node) -> void:
	await clear_voice(voice_of(main))
	main.queue_free()

func check_window() -> void:
	var windup:=MineDepths.MUD_WINDUP
	expect(Tele.warning_state(snap(10.0,10.0+windup),"p1").size()>0,"Active right after the start")
	expect(Tele.warning_state(snap(10.0+windup*0.5,10.0+windup),"p1").size()>0,"Active mid windup")
	expect(Tele.warning_state(snap(10.0+windup-0.01,10.0+windup),"p1").size()>0,"Active just before the strike")
	expect(Tele.warning_state(snap(10.0+windup,10.0+windup),"p1").is_empty(),"Not active at strike_at")
	expect(Tele.warning_state(snap(10.0+windup+2.0,10.0+windup),"p1").is_empty(),"Not active in recovery")
	expect(Tele.warning_state(snap(10.0+windup+100.0,10.0+windup),"p1").is_empty(),"Not active long after")
	var none:=snap(10.0,0.0)
	none.players.p1.erase("mud_duel")
	expect(Tele.warning_state(none,"p1").is_empty(),"No duel started, no warning")
	expect(Tele.warning_state(snap(10.0,10.0+windup+30.0),"p1").is_empty(),"An impossible far-future strike_at is ignored")
	var state:=Tele.warning_state(snap(10.0+windup*0.25,10.0+windup),"p1")
	expect(is_equal_approx(float(state.remaining),windup*0.75) and float(state.fraction)<0.8 and float(state.fraction)>0.7,"Remaining/fraction follow the snapshot clock")
	var nodata:=snap(10.0,11.0)
	nodata.erase("time")
	expect(Tele.warning_state(nodata,"p1").is_empty(),"A snapshot without time never warns")

func check_filters() -> void:
	var windup:=MineDepths.MUD_WINDUP
	expect(Tele.warning_state(snap(10.0,10.0+windup,18.7,"adventure","mine_1",0,"other_player"),"p1").is_empty(),"Another player's duel is ignored")
	expect(Tele.warning_state(snap(10.0,10.0+windup),"").is_empty(),"Empty own id never warns")
	expect(Tele.warning_state(snap(10.0,10.0+windup),"nobody").is_empty(),"Unknown own id never warns")
	expect(Tele.warning_state(snap(10.0,10.0+windup,18.7,"life"),"p1").is_empty(),"Life mode is ignored")
	var no_mode:=snap(10.0,10.0+windup)
	no_mode.erase("world_mode")
	expect(Tele.warning_state(no_mode,"p1").is_empty(),"Missing world_mode is not adventure")
	for region in ["home","mine_2","mine_0","meadow",""]:
		expect(Tele.warning_state(snap(10.0,10.0+windup,18.7,"adventure",region),"p1").is_empty(),"Region '%s' is ignored"%region)
	expect(Tele.warning_state(snap(10.0,10.0+windup,18.7,"adventure","mine_1",1),"p1").is_empty(),"Cleared alcove (phase 1) is ignored")
	expect(Tele.warning_state(snap(10.0,10.0+windup,18.7,"adventure","mine_1",2),"p1").is_empty(),"Claimed alcove (phase 2) is ignored")
	var broken:=snap(10.0,10.0+windup)
	broken.players.p1.mud_duel={"strike_at":"soon"}
	expect(Tele.warning_state(broken,"p1").is_empty(),"A duel without origin_x is ignored")
	broken.players.p1=7
	expect(Tele.warning_state(broken,"p1").is_empty(),"A non-dictionary player is ignored")
	var mistyped:=snap(10.0,10.0+windup)
	mistyped.time={}
	expect(Tele.warning_state(mistyped,"p1").is_empty(),"A non-numeric clock is ignored")
	mistyped=snap(10.0,10.0+windup)
	mistyped.players.p1.mud_duel.origin_x=[]
	expect(Tele.warning_state(mistyped,"p1").is_empty(),"A non-numeric attack origin is ignored")
	mistyped=snap(10.0,10.0+windup)
	mistyped.players.p1.mud_alcove="0"
	expect(Tele.warning_state(mistyped,"p1").is_empty(),"A non-numeric side pocket phase is ignored")
	mistyped=snap(10.0,10.0+windup)
	mistyped.players.p1.mud_duel.dodged="yes"
	expect(not Tele.warning_state(mistyped,"p1").get("dodged",true),"A mistyped dodge flag does not hide the warning")
	expect(Tele.warning_state({},"p1").is_empty(),"An empty snapshot is ignored")

func check_dedup_keys() -> void:
	var windup:=MineDepths.MUD_WINDUP
	var first:=Tele.should_cue("",snap(10.0,10.0+windup),"p1")
	expect(not first.is_empty(),"First sight of a windup cues")
	expect(Tele.should_cue(first,snap(10.4,10.0+windup),"p1")=="","Same strike_at later in the windup does not re-cue")
	expect(Tele.should_cue(first,snap(10.0,10.0+windup,19.2),"p1")=="","A moved origin_x with the same strike_at does not re-cue")
	var second:=Tele.should_cue(first,snap(30.0,30.0+windup),"p1")
	expect(not second.is_empty() and second!=first,"A new strike_at cues again with a new key")
	expect(Tele.should_cue(second,snap(30.0+windup,30.0+windup),"p1")=="","Nothing to cue once the windup is over")
	expect(Tele.should_cue("",snap(10.0+windup+0.5,10.0+windup),"p1")=="","A stale snapshot with no memory does not cue")
	var other:=Tele.should_cue("",snap(10.0,10.0+windup,18.7,"adventure","mine_1",0,"p2"),"p2")
	expect(not other.is_empty() and other!=first,"The key is per player id")

func check_streams() -> void:
	TeleAudio.reset_cache()
	expect(TeleAudio.valid_cue(TeleAudio.CUE) and not TeleAudio.valid_cue("shy_rustle") and not TeleAudio.valid_cue(""),"Only its own cue id is valid")
	expect(TeleAudio.make_stream("action")==null,"A foreign id builds no stream")
	var stream:=TeleAudio.make_stream(TeleAudio.CUE) as AudioStreamWAV
	expect(stream!=null,"Builds a WAV stream")
	if stream==null:return
	expect(stream.format==AudioStreamWAV.FORMAT_16_BITS and stream.mix_rate==22050 and not stream.stereo,"22050 Hz 16-bit mono")
	var data:=stream.data
	var seconds:=data.size()/2.0/22050.0
	expect(seconds>=0.2 and seconds<=0.8,"Short cue (%.2fs)"%seconds)
	var peak:=0
	var worst_jump:=0
	var last:=0
	for i in range(0,data.size(),2):
		var value:=data.decode_s16(i)
		peak=maxi(peak,absi(value))
		worst_jump=maxi(worst_jump,absi(value-last))
		last=value
	expect(peak/32767.0>=0.05 and peak/32767.0<=0.3,"Audible but modest peak")
	expect(absi(data.decode_s16(0))<=64 and absi(data.decode_s16(data.size()-2))<=64,"Starts and ends at silence")
	expect(worst_jump/32767.0<0.3,"No click-sized jumps")
	expect(TeleAudio.make_stream(TeleAudio.CUE)==stream,"Cached")
	TeleAudio.reset_cache()
	expect((TeleAudio.make_stream(TeleAudio.CUE) as AudioStreamWAV).data==data,"Rebuilds byte-identical")

## Oracle for the authoritative rule (world.gd: dodged once |x-origin_x| >= 0.65 before strike_at).
func in_lane(x:float,origin_x:float) -> bool:
	return absf(x-origin_x)<0.65

func check_shape() -> void:
	var windup:=MineDepths.MUD_WINDUP
	var state:=Tele.warning_state(snap(10.0,10.0+windup,18.7),"p1")
	var camera:=Vector2(100.3,50.6)
	var s:=Tele.shape(state,camera,true,0.0)
	var lane:Rect2=s.lane
	for part in [lane.position,lane.size]:
		expect(part==part.round(),"Lane rectangle is on whole pixels")
	for edge in s.edges:
		expect((edge as Rect2).position==(edge as Rect2).position.round() and (edge as Rect2).size==(edge as Rect2).size.round(),"Edge strips are on whole pixels")
	for poly in s.chevrons+s.arrows:
		for point in poly:
			expect(point==point.round(),"Chevron/arrow points are on whole pixels")
	# The drawn lane is the real dodge test: inside points are in the lane, outside points are not.
	var rounded:=camera.round()
	for dx:float in [-0.6,-0.3,0.0,0.3,0.6]:
		var px:=(18.7+dx)*32.0-rounded.x
		expect(in_lane(18.7+dx,18.7) and px>=lane.position.x and px<=lane.end.x,"Dodge-lane tile offset %.1f lies inside the drawn lane"%dx)
	for dx:float in [-1.0,-0.8,0.8,1.0]:
		var px:=(18.7+dx)*32.0-rounded.x
		expect(not in_lane(18.7+dx,18.7) and (px<lane.position.x or px>lane.end.x),"Tile offset %.1f is outside the drawn lane"%dx)
	# Lane sits south of the cave mouth (y >= MUD_ALCOVE_EDGE) and not above it.
	expect(lane.position.y==roundf(MineDepths.MUD_ALCOVE_EDGE*32.0-rounded.y) and lane.size.y>=32.0,"Lane starts at the cave mouth and is at least a tile deep")
	# Escape arrows point away on both sides, outside the lane.
	expect(s.arrows.size()==2 and (s.arrows[0] as PackedVector2Array)[1].x<lane.position.x and (s.arrows[1] as PackedVector2Array)[1].x>lane.end.x,"Arrows sit outside the lane, one each side")
	expect((s.arrows[0] as PackedVector2Array)[1].x<(s.arrows[0] as PackedVector2Array)[0].x and (s.arrows[1] as PackedVector2Array)[1].x>(s.arrows[1] as PackedVector2Array)[0].x,"Arrows point away from the lane")
	expect(s.chevrons.size()>=1,"Lane has direction chevrons")
	# Camera panning moves the whole shape by exactly the pan, never by a fraction.
	var moved:=Tele.shape(state,camera+Vector2(32,-64),true,0.0)
	expect((moved.lane as Rect2).position==lane.position-Vector2(32,-64) and (moved.lane as Rect2).size==lane.size,"Camera pan shifts the lane by whole pixels")
	# reduced_motion: nothing changes with time.
	var still_a:=Tele.shape(state,camera,true,0.0)
	var still_b:=Tele.shape(state,camera,true,1.7)
	expect(still_a==still_b,"Reduced motion shape is identical at different times")
	# Normal motion: only a gentle alpha breathing, never a flash.
	var low:=1.0
	var high:=0.0
	for step in 40:
		var alpha:=float(Tele.shape(state,camera,false,step*0.1).alpha)
		low=minf(low,alpha)
		high=maxf(high,alpha)
	expect(high-low<=0.1 and low>=0.15,"Pulse stays gentle (alpha %.2f..%.2f)"%[low,high])
	expect((Tele.shape(state,camera,false,1.0).lane as Rect2)==lane,"Pulse never changes the lane footprint")
	# Countdown bar shrinks with remaining time.
	var early:=Tele.warning_state(snap(10.0,10.0+windup),"p1")
	var late:=Tele.warning_state(snap(10.0+windup*0.8,10.0+windup),"p1")
	expect((Tele.shape(late,camera,true,0.0).bar as Rect2).size.x<(Tele.shape(early,camera,true,0.0).bar as Rect2).size.x,"Countdown bar shrinks as the strike nears")
	# Already dodged: quieter, no arrows or chevrons.
	var dodged:=Tele.shape(Tele.warning_state(snap(10.0,10.0+windup,18.7,"adventure","mine_1",0,"p1",true),"p1"),camera,true,0.0)
	expect(float(dodged.alpha)<float(s.alpha) and dodged.arrows.is_empty() and dodged.chevrons.is_empty(),"A dodged windup dims the warning")
	expect(Tele.shape({},camera,true,0.0).is_empty(),"No state, no shape")

func check_observe() -> void:
	var windup:=MineDepths.MUD_WINDUP
	var main:=make_main(0.5)
	Tele.observe(main,snap(5.0,5.0+windup))
	var voice:=voice_of(main)
	expect(voice!=null and voice.stream==TeleAudio.make_stream(TeleAudio.CUE),"The windup plays the cue")
	expect(voice!=null and is_equal_approx(voice.volume_db,linear_to_db(0.5)),"Cue volume follows the effects gain")
	expect(main.get("sound").get("asked")==TeleAudio.GAIN_KIND,"Gain is asked for the effects family")
	expect((main.get("said") as Array).size()==1,"One caption with captions on")
	# Same strike_at again (snapshot refresh): silent.
	await clear_voice(voice)
	Tele.observe(main,snap(5.3,5.0+windup))
	Tele.observe(main,snap(5.9,5.0+windup))
	expect(voice.stream==null and (main.get("said") as Array).size()==1,"Same strike_at is cued once")
	# Reconnect / resync after the strike with the same strike_at: still silent.
	Tele.observe(main,snap(5.0+windup+0.2,5.0+windup))
	expect(voice.stream==null and (main.get("said") as Array).size()==1,"Expired resync does not cue")
	# New encounter: cues again.
	Tele.observe(main,snap(20.0,20.0+windup))
	expect(voice.stream==TeleAudio.make_stream(TeleAudio.CUE) and (main.get("said") as Array).size()==2,"A new strike_at cues again")
	# Reconnect mid-windup of the already-cued strike: no replay.
	await clear_voice(voice)
	Tele.observe(main,snap(20.4,20.0+windup))
	expect(voice.stream==null and (main.get("said") as Array).size()==2,"Rejoining the same windup does not replay")
	# World clock went backwards (new/loaded world) with a coinciding strike_at: allowed to cue.
	Tele.observe(main,snap(19.8,20.0+windup))
	expect((main.get("said") as Array).size()==3 and voice.stream==TeleAudio.make_stream(TeleAudio.CUE),"After a clock rewind the same strike_at cues again")
	await close_fixture(main)
	# A fresh client that joins after the strike (late join) never cues.
	var late:=make_main(0.5)
	Tele.observe(late,snap(9.0,5.0+windup))
	expect(voice_of(late)==null and (late.get("said") as Array).is_empty(),"Late join with an expired windup stays silent")
	# Other player's duel / life mode / wrong region do not cue.
	Tele.observe(late,snap(5.0,5.0+windup,18.7,"adventure","mine_1",0,"p9"))
	Tele.observe(late,snap(5.0,5.0+windup,18.7,"life"))
	Tele.observe(late,snap(5.0,5.0+windup,18.7,"adventure","home"))
	expect(voice_of(late)==null and (late.get("said") as Array).is_empty(),"Ignored contexts make no sound and no caption")
	late.free()

func check_settings() -> void:
	var windup:=MineDepths.MUD_WINDUP
	# Muted: no player created, no crash; caption (a visual) still follows its own setting.
	var muted:=make_main(0.0)
	Tele.observe(muted,snap(5.0,5.0+windup))
	expect(voice_of(muted)==null,"Muted effects create no audio player")
	expect((muted.get("said") as Array).size()==1,"Captions on: muted cue still captions")
	muted.get("sound").set("level",0.5)
	Tele.observe(muted,snap(5.5,5.0+windup))
	expect(voice_of(muted)==null,"Unmuting mid-windup does not replay the same strike")
	muted.free()
	# NaN volume counts as off.
	var broken:=make_main(NAN)
	Tele.observe(broken,snap(5.0,5.0+windup))
	expect(voice_of(broken)==null,"A non-finite volume is treated as off")
	broken.free()
	# Captions off: sound yes, caption no.
	var quiet:=make_main(0.5,false)
	Tele.observe(quiet,snap(5.0,5.0+windup))
	expect(voice_of(quiet)!=null and (quiet.get("said") as Array).is_empty(),"Captions off: sound plays, no caption")
	await close_fixture(quiet)
	# A cue still ringing is stopped by a muted play.
	var ring:=make_main(0.5)
	Tele.observe(ring,snap(5.0,5.0+windup))
	var voice:=voice_of(ring)
	await create_timer(0.08).timeout
	ring.get("sound").set("level",0.0)
	TeleAudio.play(ring)
	expect(voice!=null and not voice.playing,"Muting stops a ringing cue instead of restarting it")
	TeleAudio.play(ring,"not_a_cue")
	expect(voice!=null and not voice.playing,"An invalid cue id plays nothing")
	await close_fixture(ring)

func check_freed_and_idle() -> void:
	var windup:=MineDepths.MUD_WINDUP
	Tele.observe(null,snap(5.0,5.0+windup))
	TeleAudio.play(null)
	var gone:=make_main(0.5)
	gone.free()
	Tele.observe(gone,snap(5.0,5.0+windup))
	var bare:=Node.new()
	TeleAudio.play(bare)
	expect(TeleAudio.gain(bare)==0.0,"A node without a sound child has no gain")
	bare.free()
	expect(true,"observe/play survive null, freed and bare mains")
	var idle:=make_main(0.5)
	idle.set("playing",false)
	Tele.observe(idle,snap(5.0,5.0+windup))
	expect(voice_of(idle)==null and (idle.get("said") as Array).is_empty() and not idle.has_meta(Tele.META),"Not playing: no cue and no memory is consumed")
	idle.set("playing",true)
	Tele.observe(idle,snap(5.2,5.0+windup))
	expect(voice_of(idle)!=null,"Once playing, the same windup still cues")
	await close_fixture(idle)
