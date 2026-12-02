extends Node

# Original, synthesized cues: no downloaded recordings or external audio assets.
# General cues share one debounced voice. World sounds use separate players.
const RATE:=22050
const CART_ROLL_SECONDS:=0.44
const FISHING_CUES:=["fish_cast","fish_bite","fish_catch","fish_release","fish_cancel"]
const FishingFeedback=preload("res://scripts/fishing_feedback.gd")
const Footsteps=preload("res://scripts/footstep_audio.gd")
const CueBank=preload("res://scripts/soft_audio_cue_bank.gd")
const HAND_CUES:=["hoe_soil","seed_drop","water_pour","wood_hit","stone_hit","crop_pick","gather_pickup","build_set","build_lift","door_latch","coins_collect"]
const PORTER_CUES:=["porter_greet","porter_steps","porter_crate","porter_gift"]
const JOURNAL_PAGE:="journal_page"
const HARVEST_PLAQUE:="harvest_plaque"
const FIRST_CROP_READY:="first_crop_ready"
const LIGHTHOUSE_HORN:="lighthouse_horn"
const KILN_SHUTTER:="kiln_shutter"
const XINPU_WIND:="xinpu_wind"
const HAIKOU_CUES:={"haikou_flag":0.52,"haikou_wood":0.37,"haikou_shell":0.64,"haikou_mixed":0.69,
	"haikou_seat":0.32,"haikou_phrase_wood":1.45,"haikou_phrase_shell":1.45,"haikou_phrase_mixed":1.6}
const HAIKOU_PITCHES:={"long":293.66,"mid":369.99,"short":493.88}
const HAIKOU_PATTERN_PREFIX:="haikou_pattern_"
const MAGONG_CUES:={"magong_lantern":0.42,"magong_burst":0.65,"magong_watch":0.92}
const LUKANG_CUES:={"lukang_woodfish":0.5,"lukang_noon":0.94,"lukang_sip":0.4}
const WANGAN_REPAIR_CUES := {"wangan_sign_tap": 0.32, "wangan_rope_set": 0.26, "wangan_vane": 0.68, "wangan_snack": 0.8}
const MEADOW_WARNING:="meadow_warning"
const MEADOW_AWAKE:="meadow_awake"
const PORTER_ROCK_WARNING:="porter_rock_warning"
const WORLD_CUES:=["machine_start","machine_claim","farm_pass","chicken","cow","sheep","duck","feed_trough","basket","meal_serve","meal_claim","stove_start","stove_claim","meadow_lantern",MEADOW_AWAKE,"meadow_gift","guardian_raise","guardian_drop"]+PORTER_CUES
const NEARBY_TOOLS:=["axe","pick","harvest","hoe","seed","water","build","remove","plant_tree","move_object"]
const NEARBY_RADIUS:=9.0
const NEARBY_MAX_GAIN:=0.32
const ACTION_DELAY_MS:=120
const FISHING_HOLDOFF_MS:=220
const Music=preload("res://scripts/scene_music.gd")
const World=preload("res://scripts/world.gd")
const MACHINE_RADIUS:=6.0
const MACHINE_GAIN:=0.32
var music:Music
var music_volume:=0.35
var volume:=0.45
var master_volume:=1.0
var ambience_volume:=0.25
var interface_volume:=0.45
var activity_captions:=true
var reduced_motion:=false
var stroll_dim:=false
var preferred_zoom:=2
var forest_tools:=false
var standard_fishing:=false
var preferred_text_scale:=1
var fixed_area_camera:=false
var display_compatibility:=false
var player:AudioStreamPlayer
var ambience:AudioStreamPlayer
var nearby:AudioStreamPlayer
var cart_roll:AudioStreamPlayer
var footstep_voice:AudioStreamPlayer
var haikou_voice:AudioStreamPlayer
var haikou_playing_pattern:=""
var meadow_warning:AudioStreamPlayer
var dragon_drum:AudioStreamPlayer
var warning_region:=""
var footsteps:=Footsteps.new()
var nearby_gain:=0.0
var nearby_region:=""
var nearby_indoor:=""
var machine:AudioStreamPlayer
var machine_kind:=""
var machine_gain:=0.0
var ambience_kind:=""
var ambience_streams:Dictionary={}
var cue_kind:=""
var sounds:Dictionary={}
var last_cue:=-1000
var last_fishing_cue:=-1000
var pending_action:=""
var action_due_at:=0

func _ready() -> void:
	player=AudioStreamPlayer.new()
	add_child(player)
	ambience=AudioStreamPlayer.new()
	add_child(ambience)
	nearby=AudioStreamPlayer.new()
	add_child(nearby)
	cart_roll=AudioStreamPlayer.new()
	var cues:=load_startup_cues()
	cart_roll.stream=cues["cart_roll"]
	add_child(cart_roll)
	footstep_voice=AudioStreamPlayer.new()
	add_child(footstep_voice)
	haikou_voice=AudioStreamPlayer.new()
	add_child(haikou_voice)
	haikou_voice.finished.connect(func():haikou_playing_pattern="")
	meadow_warning=AudioStreamPlayer.new()
	add_child(meadow_warning)
	dragon_drum=AudioStreamPlayer.new()
	add_child(dragon_drum)
	machine=AudioStreamPlayer.new()
	add_child(machine)
	music=Music.new()
	add_child(music)
	music.set_volume(music_volume)
	for kind in startup_cue_keys():
		if kind!="cart_roll":sounds[kind]=cues[kind]
	dragon_drum.stream=sounds.dragon_drum
	meadow_warning.stream=sounds[MEADOW_WARNING]
	set_process(false)

## Baked cues when res://assets/audio/soft-cues.res is valid; otherwise the original synthesis.
static func load_startup_cues() -> Dictionary:
	var baked:=CueBank.load_cues(startup_cue_keys(),RATE)
	if not baked.is_empty():return baked
	if OS.is_debug_build():push_warning("SoftAudio: %s missing or invalid; synthesizing cues at startup."%CueBank.PATH)
	return synthesize_startup_cues()

static func synthesize_startup_cues() -> Dictionary:
	var cues:Dictionary={}
	for kind in startup_cue_keys():cues[kind]=make_cue(kind)
	return cues

static func startup_cue_keys() -> PackedStringArray:
	var keys:=PackedStringArray([
		"action","reward","notice","memorial_bell","ceramic_chime","shell_chime","water_chime",
		"warm_lantern","dragon_drum","dragon_paddle",JOURNAL_PAGE,HARVEST_PLAQUE,FIRST_CROP_READY,LIGHTHOUSE_HORN,
		KILN_SHUTTER,XINPU_WIND,MEADOW_WARNING,PORTER_ROCK_WARNING,"cart_roll"
	])
	keys.append_array(FISHING_CUES+WORLD_CUES+HAND_CUES)
	keys.append_array(HAIKOU_CUES.keys()+MAGONG_CUES.keys()+LUKANG_CUES.keys()+WANGAN_REPAIR_CUES.keys())
	for surface:String in Footsteps.SURFACES:keys.append("step_"+surface)
	return keys

func cue_gain(kind:String) -> float:
	if kind in ["ceramic_chime","shell_chime","water_chime"]:return master_volume*ambience_volume
	return master_volume*(interface_volume if kind in ["notice","reward",FIRST_CROP_READY] else volume)

static func action_cue(action:String,animal:String,mill_claimed:=false) -> String:
	match action:
		World.MILL_RESTORATION.SERVICE:return "machine_claim" if mill_claimed else "machine_start"
		"assemble", "start_processing", "queue_processing", "toggle_auto_processing", "feed_processing":return "machine_start"
		"claim_processing", "collect_processing_output":return "machine_claim"
		"till_area", "seed_area", "harvest_area":return "farm_pass"
		"pet","chicken_hug":return "chicken"
		"feed", "livestock_feed":return "feed_trough"
		"livestock_pet","livestock_brush":return animal if animal in ["cow","sheep","duck"] else ""
		"serve_hotpot", "serve_watermelon", "serve_chowder":return "meal_serve"
		"claim_hotpot", "claim_watermelon", "claim_chowder":return "meal_claim"
		"cook", "queue_cook":return "stove_start"
		"hoe":return "hoe_soil"
		"seed","plant_tree":return "seed_drop"
		"water":return "water_pour"
		"axe":return "wood_hit"
		"pick":return "stone_hit"
		"harvest":return "crop_pick"
		"build","build_area","build_edge":return "build_set"
		"remove","move_object","remove_edge":return "build_lift"
		"door","toggle_edge":return "door_latch"
		"market_collect":return "coins_collect"
		"claim_cook":return "stove_claim"
		"porter_offer":return "porter_greet"
		"porter_wait":return "porter_steps"
		"porter_deliver":return "porter_crate"
		"porter_claim":return "porter_gift"
		"meadow_offer":return "meadow_lantern"
		"meadow_claim":return "meadow_gift"
		"egg", "livestock_collect", "collector_collect", World.SEAWEED_POINT, World.WANGAN_COAST.SHELL_POINT, World.WANGAN_COAST.STAR_SAND_POINT, World.WANGAN_COAST.SALT_PARCEL_POINT:return "basket"
	return ""

func refresh_gains() -> void:
	if music:music.set_volume(master_volume*music_volume)
	if ambience:ambience.volume_db=Music.to_db(master_volume*ambience_volume)
	if nearby:
		var gain:=master_volume*volume
		nearby.volume_db=Music.to_db(nearby_gain*gain)
		if gain<=0.0:stop_nearby_tools()
	if machine:machine.volume_db=Music.to_db(machine_gain*master_volume*volume)
	if haikou_voice:haikou_voice.volume_db=Music.to_db(master_volume*volume)
	if cart_roll:
		cart_roll.volume_db=Music.to_db(master_volume*volume*0.75)
		if master_volume*volume<=0.0:cart_roll.stop()
	if footstep_voice:
		footstep_voice.volume_db=Music.to_db(master_volume*volume*0.60)
		if master_volume*volume<=0.0:footstep_voice.stop()
	if meadow_warning:
		meadow_warning.volume_db=Music.to_db(master_volume*volume)
		if master_volume*volume<=0.0:meadow_warning.stop()
	if player and player.playing:
		var gain:=cue_gain(cue_kind)
		if gain<=0.0:player.stop()
		else:player.volume_db=Music.to_db(gain)

func update_footsteps(snapshot:Dictionary,id:String,position:Vector2,walking:bool)->void:
	var surface:=footsteps.advance(snapshot,id,position,walking)
	if surface.is_empty() or master_volume*volume<=0.0:return
	footstep_voice.volume_db=Music.to_db(master_volume*volume*0.60)
	footstep_voice.pitch_scale=0.96 if footsteps.foot==0 else 1.04
	footstep_voice.stream=sounds["step_"+surface]
	footstep_voice.play()

func play_meadow_warning()->void:
	_play_world_warning(MEADOW_WARNING,World.MEADOW.REGION)

func play_porter_rock_warning()->void:
	_play_world_warning(PORTER_ROCK_WARNING,World.PORTER.REGION)

func _play_world_warning(kind:String,region:String)->void:
	var gain:=master_volume*volume
	if gain<=0.0:return
	meadow_warning.stop()
	meadow_warning.stream=sounds[kind]
	warning_region=region
	meadow_warning.volume_db=Music.to_db(gain)
	meadow_warning.play()

func set_world(snapshot:Dictionary,own_id:String) -> void:
	music.set_world(snapshot,own_id)
	var region:=str(snapshot.get("region_id","home"))
	var person:Dictionary=snapshot.get("players",{}).get(own_id,{})
	var indoor:=Music.indoor_track(snapshot,region,person)
	if region!=nearby_region or indoor!=nearby_indoor:stop_nearby_tools()
	nearby_indoor=indoor
	if region!=nearby_region:
		nearby_region=region
		cart_roll.stop()
		if region!=warning_region:meadow_warning.stop()
		stop_machine()
	if DisplayServer.get_name()=="headless":return
	update_machine(snapshot,person)
	if not indoor.is_empty():
		stop_ambience()
		return
	var zone:=Music.home_zone(snapshot,Vector2(float(person.get("x",0)),float(person.get("y",0)))) if region=="home" else ""
	var kind:="cave" if region.begins_with("mine_") or region==World.PARTY_CART.REGION else "wind"
	if zone in ["home_coast","home_river",Music.SOUTH_SHORE_TRACK,Music.STAR_SHORE_TRACK] or region in ["toucheng","beimen","jibei","dongshi","qigu"]:kind="water"
	if person.get("at_sea",false):kind="surf"
	if kind==ambience_kind:return
	if not ambience_streams.has(kind):ambience_streams[kind]=make_ambience(kind)
	ambience_kind=kind
	ambience.stream=ambience_streams[kind]
	ambience.volume_db=Music.to_db(master_volume*ambience_volume)
	ambience.play()

static func machine_profile(device:Dictionary,now:float) -> String:
	var kind:String=device.get("type","")
	if kind not in World.LOGISTICS.PROCESSORS and kind not in World.INDUSTRY.MANUAL_STATIONS and kind not in ["waterworks","mine_drill"]:return ""
	var queue:Dictionary=device.get("processing",{})
	var active:Dictionary=queue.get("active",{})
	if float(active.get("finish",0.0))<=now and float(device.get("job",{}).get("ready",0.0))<=now:return ""
	if kind in ["small_smelter","glass_furnace","clay_kiln","charcoal_kiln"]:return "furnace"
	if kind=="waterworks":return "waterwheel"
	return "mechanism"

static func completed_batch(previous:Dictionary,snapshot:Dictionary,own_id:String) -> String:
	if previous.is_empty() or previous.get("region_id")!=snapshot.get("region_id"):return ""
	var person:Dictionary=snapshot.get("players",{}).get(own_id,{})
	if person.is_empty():return ""
	var listener:=Vector2(person.x,person.y)
	var current:Dictionary=snapshot.get("objects",{})
	var closest:=MACHINE_RADIUS
	var machine_name:=""
	for key:String in previous.get("objects",{}):
		var past:Dictionary=previous.objects[key]
		var active:Dictionary=past.get("processing",{}).get("active",{})
		if active.is_empty() or active.get("owner")!=own_id:continue
		var device:Dictionary=current.get(key,{})
		var ready:Array=device.get("processing",{}).get("ready",[])
		if not ready.any(func(entry:Dictionary):return entry.id==active.id and entry.owner==own_id):continue
		var distance:=listener.distance_to(Vector2(World.cell(key))+Vector2(0.5,0.5))
		if distance>=closest:continue
		closest=distance
		machine_name=World.BUILD.get(device.get("type",""),{}).get("name","機台")
	return machine_name

func update_machine(snapshot:Dictionary,person:Dictionary) -> void:
	if person.is_empty() or person.get("at_sea",false):
		stop_machine()
		return
	var listener:=Vector2(person.x,person.y)
	var now:=float(snapshot.get("time",0.0))
	var closest:=MACHINE_RADIUS
	var kind:=""
	if snapshot.get(World.MILL_RESTORATION.BUSY,false) and snapshot.get(World.MILL_RESTORATION.SITE_VISIBLE,false) and snapshot.get("region_id","home")=="home":
		var mill_distance:=listener.distance_to(Vector2(World.MILL_RESTORATION.DOOR)+Vector2(0.5,0.5))
		if mill_distance<closest:
			closest=mill_distance
			kind="waterwheel"
	var objects:Dictionary=snapshot.get("objects",{})
	for key:String in objects:
		var profile:=machine_profile(objects[key],now)
		if profile.is_empty():continue
		var distance:=listener.distance_to(Vector2(World.cell(key))+Vector2(0.5,0.5))
		if distance>=closest:continue
		closest=distance
		kind=profile
	if kind.is_empty():
		stop_machine()
		return
	machine_gain=MACHINE_GAIN*pow(1.0-closest/MACHINE_RADIUS,2.0)
	machine.volume_db=Music.to_db(machine_gain*master_volume*volume)
	if kind==machine_kind:return
	if not ambience_streams.has(kind):ambience_streams[kind]=make_ambience(kind)
	machine_kind=kind
	machine.stream=ambience_streams[kind]
	machine.play()

func stop_machine() -> void:
	if machine_kind.is_empty():return
	machine_kind=""
	machine_gain=0.0
	machine.stop()

func play_nearby_tools(actors:Array,records:Dictionary,own_id:String,listener:Vector2) -> bool:
	if nearby.playing or master_volume*volume<=0.0 or not listener.is_finite():return false
	var closest:=NEARBY_RADIUS
	var cue:=""
	for actor in actors:
		if actor==own_id:continue
		var action:Dictionary=records.get(actor,{})
		var tool:String=action.get("tool","")
		var cell:Variant=action.get("cell")
		if tool not in NEARBY_TOOLS or not cell is Vector2i:continue
		var distance:=listener.distance_to(Vector2(cell)+Vector2(0.5,0.5))
		if distance>=closest:continue
		closest=distance
		cue=action_cue(tool,"")
	if cue.is_empty():return false
	nearby_gain=NEARBY_MAX_GAIN*pow(1.0-closest/NEARBY_RADIUS,2.0)
	nearby.volume_db=Music.to_db(nearby_gain*master_volume*volume)
	nearby.stream=sounds[cue]
	nearby.play()
	return true

func stop_nearby_tools() -> void:
	nearby_gain=0.0
	if nearby:nearby.stop()

func set_title() -> void:
	stop_ambience()
	stop_machine()
	music.set_title()

func stop_ambience() -> void:
	ambience_kind=""
	if ambience:ambience.stop()

static func make_ambience(kind:String) -> AudioStreamWAV:
	const AMBIENCE_RATE:=11025
	const LENGTH:=AMBIENCE_RATE*4
	var samples:=PackedByteArray()
	samples.resize(LENGTH*2)
	var bins:Array[int]=[103,187,271,383,491,629,797]
	if kind=="water":bins=[139,237,359,521,733,1019,1381]
	elif kind=="surf":bins=[59,127,211,317,541,827,1193]
	elif kind=="cave":bins=[41,61,97,137,187,241,311]
	elif kind=="mechanism":bins=[196,395,597,800,1103,1409,1871]
	elif kind=="waterwheel":bins=[131,221,361,497,711,983,1471]
	elif kind=="furnace":bins=[97,151,233,361,587,911,1301]
	for i in LENGTH:
		var phase:=TAU*i/LENGTH
		var wave:=0.0
		for index in bins.size():
			wave+=sin(bins[index]*phase+float(index*index))*sin(0.5+phase*(index%3+1))
		var swell:=0.65+0.24*sin(phase*(3 if kind=="water" else 1))
		if kind=="surf":swell=0.38+0.57*pow(0.5-0.5*cos(phase),2.0)
		if kind=="mechanism":swell*=0.62+0.36*sin(phase*8.0)
		if kind=="waterwheel":swell*=0.66+0.29*sin(phase*4.0)
		if kind=="furnace":swell*=0.79+0.18*sin(phase*2.0)
		samples.encode_s16(i*2,roundi(wave*swell*210.0))
	var stream:=AudioStreamWAV.new()
	stream.format=AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate=AMBIENCE_RATE
	stream.data=samples
	stream.loop_mode=AudioStreamWAV.LOOP_FORWARD
	stream.loop_end=LENGTH
	return stream

static func make_cue(kind:String) -> AudioStreamWAV:
	var duration:=0.24 if kind=="reward" else 0.10
	if kind=="memorial_bell":duration=0.68
	if kind=="ceramic_chime":duration=0.62
	if kind=="shell_chime":duration=0.52
	if kind=="water_chime":duration=0.58
	if kind=="warm_lantern":duration=0.48
	if kind=="dragon_drum":duration=0.26
	if kind=="dragon_paddle":duration=0.31
	if kind==JOURNAL_PAGE:duration=0.43
	if kind==HARVEST_PLAQUE:duration=0.37
	if kind==FIRST_CROP_READY:duration=0.42
	if kind==LIGHTHOUSE_HORN:duration=0.86
	if kind==KILN_SHUTTER:duration=0.60
	if kind==XINPU_WIND:duration=0.82
	if kind in FISHING_CUES:duration=float({"fish_cast":FishingFeedback.CAST_DURATION+0.22,"fish_bite":0.24,"fish_catch":0.86,
		"fish_release":FishingFeedback.RELEASE_LEAP+0.26,"fish_cancel":0.32}[kind])
	if kind in HAND_CUES:duration=0.22 if kind not in ["water_pour","coins_collect"] else 0.36
	if kind.begins_with("step_"):duration=0.14
	if kind in WORLD_CUES:duration=0.36
	if kind==MEADOW_WARNING:duration=1.32
	if kind==MEADOW_AWAKE:duration=0.78
	if kind==PORTER_ROCK_WARNING:duration=0.64
	if kind=="cart_roll":duration=CART_ROLL_SECONDS
	if HAIKOU_CUES.has(kind):duration=HAIKOU_CUES[kind]
	if MAGONG_CUES.has(kind):duration=MAGONG_CUES[kind]
	if LUKANG_CUES.has(kind):duration=LUKANG_CUES[kind]
	if WANGAN_REPAIR_CUES.has(kind):duration=WANGAN_REPAIR_CUES[kind]
	var samples:=int(RATE*duration)
	var bytes:=PackedByteArray()
	bytes.resize(samples*2)
	for i in range(samples):
		var t:=float(i)/RATE
		var envelope:=minf(t/0.012,1.0)*pow(1.0-float(i)/samples,2.0)
		var frequency:=440.0 if kind=="action" else (330.0 if kind=="notice" else 523.25)
		var wave:=sin(TAU*frequency*t)*0.11
		if kind=="reward":wave+=sin(TAU*659.25*t)*0.035
		match kind:
			FIRST_CROP_READY:
				var second_age:=maxf(0.0,t-0.14)
				wave=sin(TAU*523.25*t)*0.11*minf(t/0.012,1.0)*exp(-t*17.0)
				wave+=sin(TAU*659.25*second_age)*0.08*minf(second_age/0.012,1.0)*exp(-second_age*17.0)
				envelope=1.0
			"haikou_flag","haikou_wood","haikou_shell","haikou_mixed","haikou_seat","haikou_phrase_wood","haikou_phrase_shell","haikou_phrase_mixed":
				wave=_haikou_wave(kind,t,i)
				envelope=1.0
			"magong_lantern","magong_burst","magong_watch":
				wave=_magong_wave(kind,t,i)
				envelope=1.0
			"lukang_woodfish","lukang_noon","lukang_sip":
				wave=_lukang_wave(kind,t,i)
				envelope=1.0
			"wangan_sign_tap", "wangan_rope_set", "wangan_vane", "wangan_snack":
				wave = _wangan_repair_wave(kind, t, i)
				envelope = 1.0
			XINPU_WIND:
				var leaves:=grain(i)*0.04+grain(i>>3)*0.07+grain(i>>5)*0.06
				var gust:=0.76+0.24*sin(TAU*3.3*t)
				wave=(leaves+sin(TAU*(111.0*t-23.0*t*t))*0.032)*gust
				envelope=pow(sin(PI*t/duration),2.0)
			KILN_SHUTTER:
				var slide:=sin(TAU*128.0*t)*0.026+grain(i>>3)*0.033+grain(i)*0.018
				wave=burst(t,0.38)*slide+note(t-0.34,384.0,0.22)*0.33
				envelope=minf(t/0.025,1.0)*clampf((duration-t)/0.05,0.0,1.0)
			LIGHTHOUSE_HORN:
				var freq := 104.0 - 3.0 * t
				wave = sin(TAU * freq * t) * 0.16 + sin(TAU * 2.0 * freq * t) * 0.070 + sin(TAU * 3.0 * freq * t) * 0.027
				envelope = minf(t / 0.09, 1.0) * pow(maxf(0.0, 1.0 - t / duration), 1.4)
			"cart_roll":
				var wheel:=0.45+0.55*pow(maxf(0.0,cos(TAU*18.0*t)),5.0)
				var rumble:=0.047*sin(TAU*94*t)+0.032*sin(TAU*143*t)+0.016*sin(TAU*617*t)
				wave=wheel*rumble+note(t-0.015,357.0,0.09)*0.55+note(t-0.29,218.0,0.14)*0.65
				envelope=minf(t/0.016,1.0)*clampf((duration-t)/0.045,0.0,1.0)
			"memorial_bell":
				wave=note(t,523.25,0.68)*0.66+note(t,1280.0,0.33)*0.27
				envelope=1.0
			"ceramic_chime":
				wave=note(t,440.0,0.59)*0.64+note(t,711.0,0.24)*0.24
				envelope=1.0
			"shell_chime":
				wave=note(t,1160.0,0.20)*0.36+note(t-0.06,1485.0,0.24)*0.27+note(t-0.15,970.0,0.27)*0.24
				envelope=1.0
			"water_chime":
				# Two soft, slightly detuned bamboo-and-copper notes.
				wave=note(t,987.77,0.30)*0.30+note(t-0.09,740.0,0.34)*0.26+note(t-0.20,1318.5,0.30)*0.16
				envelope=1.0
			"warm_lantern":
				var wick:=burst(t,0.088)*(grain(i)*0.071+grain(i>>4)*0.038)
				wave=wick+note(t-0.04,698.46,0.24)*0.43+note(t-0.11,1046.50,0.36)*0.32
				envelope=1.0
			"dragon_drum":
				wave=(sin(TAU*(153.0*t-65.0*t*t))*0.28+sin(TAU*235.0*t)*0.067)*exp(-17.0*t)
				wave+=burst(t,0.043)*(grain(i>>3)*0.065+grain(i)*0.035)
				envelope=minf(t/0.004,1.0)*clampf((duration-t)/0.024,0.0,1.0)
			"dragon_paddle":
				wave=splash(t,i,0.22)*0.82+splash(t-0.09,i,0.18)*0.47
				envelope=1.0
			JOURNAL_PAGE:
				# A short paper lift, followed by the softer edge coming to rest.
				var fibers:=grain(i)*0.055+grain(i>>3)*0.055
				wave=burst(t,0.19)*fibers+burst(t-0.16,0.20)*(fibers*0.7+grain(i>>5)*0.03)
				envelope=1.0
			HARVEST_PLAQUE:
				var hinge:=burst(t,0.105)*(grain(i>>3)*0.055+grain(i)*0.028)
				wave=hinge+note(t-0.09,256.0,0.105)*0.76+note(t-0.115,418.0,0.17)*0.34
				envelope=1.0
			"fish_cast":
				var swish:=burst(t,0.20)
				wave=swish*(0.07*grain(i)+0.064*sin(TAU*(490.0*t-620.0*t*t)))
				wave+=splash(t-FishingFeedback.CAST_DURATION,i,0.21)
				envelope=1.0
			"fish_bite":
				wave=splash(t,i,0.11)*0.62+note(t,698.46,0.11)+note(t-0.08,880.0,0.14)
				envelope=1.0
			"fish_catch":
				var taut:=burst(t,0.50)*maxf(0.0,sin(TAU*(16.0*t-5.0*t*t)))
				var landed:=t-FishingFeedback.REEL_DURATION
				wave=splash(t,i,0.23)+taut*(0.075*sin(TAU*327.0*t)+0.045*grain(i))
				wave+=note(landed,523.25,0.13)+note(landed-0.055,659.25,0.14)+note(landed-0.11,783.99,0.19)
				wave*=0.80
				envelope=1.0
			"fish_release":
				wave=splash(t,i,0.19)*0.70+note(t-0.09,623.0,0.21)*0.38
				wave+=splash(t-FishingFeedback.RELEASE_LEAP,i,0.25)*0.78
				envelope=1.0
			"fish_cancel":
				var retract:=burst(t,0.30)*maxf(0.0,sin(TAU*14.0*t))
				wave=retract*(0.08*sin(TAU*279.0*t)+0.038*grain(i))+splash(t,i,0.16)*0.62
				envelope=1.0
			"machine_start":
				wave=note(t,176.0,0.09)+note(t-0.06,268.0,0.11)+note(t-0.14,145.0,0.19)
				envelope=1.0
			"machine_claim":
				wave=note(t,315.0,0.15)+note(t-0.09,475.0,0.18)
				envelope=1.0
			"farm_pass":
				var teeth:=0.42+0.58*pow(maxf(0.0,cos(TAU*(24.0*t-23.0*t*t))),3.0)
				var motor:=sin(TAU*(112.0*t-37.0*t*t))*0.105+sin(TAU*228.0*t)*0.036
				wave=teeth*motor+note(t-0.16,268.0,0.12)*0.35
			"chicken":
				wave=note(t,630.0,0.09)+note(t-0.086,512.0,0.12)
				envelope=1.0
			"cow":
				wave=sin(TAU*(158.0*t-40.0*t*t))*0.12+sin(TAU*(317.0*t-80.0*t*t))*0.032
			"sheep":
				wave=sin(TAU*(392.0*t-150.0*t*t))*(0.09+0.028*sin(TAU*13.0*t))
			"duck":
				wave=note(t,210.0,0.09)*0.55+note(t-0.12,182.0,0.12)*0.5
				envelope=1.0
			"feed_trough":
				wave=note(t,244.0,0.08)*0.72+note(t-0.045,570.0,0.045)*0.4
				wave+=note(t-0.083,424.0,0.064)*0.42+note(t-0.13,285.0,0.11)*0.54
				envelope=1.0
			"basket":
				wave=note(t,294.0,0.09)+note(t-0.10,354.0,0.13)
				envelope=1.0
			"porter_greet":
				wave=note(t,810.0,0.085)*0.78+note(t-0.085,1050.0,0.14)*0.62
				envelope=1.0
			"porter_steps":
				var cloth:=grain(i>>4)*burst(t-0.04,0.25)*0.05
				wave=cloth+note(t,230.0,0.08)*0.85+note(t-0.15,199.0,0.095)*0.74
				envelope=1.0
			"porter_crate":
				wave=burst(t,0.08)*(0.11*sin(TAU*180.0*t)+grain(i>>3)*0.07)
				wave+=note(t-0.065,442.0,0.15)*0.56
				envelope=1.0
			"porter_gift":
				wave=note(t,523.25,0.17)*0.74+note(t-0.12,783.99,0.23)*0.68
				envelope=1.0
			PORTER_ROCK_WARNING:
				var rubble:=burst(t,0.5)*(grain(i>>3)*0.045+0.035*sin(TAU*136.0*t))
				wave=rubble+note(t-0.03,350.0,0.17)*0.8+note(t-0.22,467.0,0.21)*0.78
				envelope=1.0
			"meadow_warning":
				wave=note(t,196.0,0.42)*0.9+note(t-0.41,220.0,0.43)*0.9+note(t-0.78,261.63,0.51)*0.9
				wave+=burst(t,0.5)*sin(TAU*92.0*t)*0.056
				envelope=1.0
			"meadow_lantern":
				wave=burst(t,0.055)*grain(i)*0.14+note(t-0.025,660.0,0.19)*0.7+note(t-0.12,990.0,0.22)*0.49
				envelope=1.0
			MEADOW_AWAKE:
				# A quiet rising yawn resolves into two soft notes from the offering lamps.
				var yawn:=minf(t/0.09,1.0)*burst(t,0.46)
				var voice:=TAU*(164.0*t+120.0*t*t)
				wave=yawn*(sin(voice)*0.13+sin(voice*2.0)*0.026)
				wave+=note(t-0.28,391.995,0.26)*0.62+note(t-0.41,523.25,0.34)*0.68
				envelope=1.0
			"meadow_gift":
				wave=note(t,392.0,0.19)*0.67+note(t-0.066,523.25,0.22)*0.54+note(t-0.15,659.25,0.20)*0.55
				envelope=1.0
			"guardian_raise":
				wave=note(t,233.08,0.16)*0.62+note(t-0.14,311.13,0.20)*0.82
				wave+=grain(i>>3)*burst(t-0.06,0.18)*0.08
				envelope=1.0
			"guardian_drop":
				wave=burst(t,0.22)*(sin(TAU*(145.0*t-165.0*t*t))*0.18+grain(i>>4)*0.115)
				wave+=note(t-0.048,111.0,0.24)*0.28
				envelope=1.0
			"meal_serve":
				wave=note(t,260.0,0.10)*0.8+note(t-0.035,730.0,0.14)*0.58+note(t-0.074,1140.0,0.09)*0.28
				envelope=1.0
			"meal_claim":
				wave=note(t,435.0,0.10)*0.58+note(t-0.070,580.0,0.14)*0.70
				envelope=1.0
			"stove_start":
				wave=note(t,198.0,0.09)*0.65+note(t-0.047,285.0,0.13)*0.72+note(t-0.083,790.0,0.07)*0.22
				envelope=1.0
			"stove_claim":
				wave=note(t,392.0,0.13)*0.65+note(t-0.072,523.25,0.18)*0.72
				envelope=1.0
			"wood_hit":
				wave=(sin(TAU*140.0*t)+0.43*sin(TAU*231.0*t))*0.13
			"stone_hit":
				wave=(sin(TAU*580.0*t)+0.46*sin(TAU*1231.0*t))*0.12
			"crop_pick":
				wave=note(t,420.0,0.11)+note(t-0.05,540.0,0.12)
				envelope=1.0
			"hoe_soil":
				wave=(0.09*sin(TAU*115.0*t)+0.15*grain(i>>2))*burst(t,0.21)
				envelope=1.0
			"seed_drop":
				wave=note(t,395.0,0.047)+note(t-0.052,589.0,0.062)+note(t-0.109,441.0,0.085)
				envelope=1.0
			"water_pour":
				wave=splash(t,i,0.35)*(0.72+0.28*sin(TAU*16.0*t))
				envelope=1.0
			"build_set","build_lift":
				var base:=156.0 if kind=="build_set" else 225.0
				wave=burst(t,0.18)*(sin(TAU*base*t)*0.105+grain(i>>2)*0.08)+note(t-0.07,base*1.35,0.14)*0.56
				envelope=1.0
			"door_latch":
				var hinge:=burst(t,0.11)*(sin(TAU*(230.0-420.0*t)*t)*0.045+grain(i>>4)*0.039)
				var click:=burst(t-0.095,0.045)*(grain(i>>1)*0.075+sin(TAU*590.0*t)*0.026)
				wave=hinge+click
				envelope=1.0
			"coins_collect":
				wave=note(t,1180.0,0.17)+note(t-0.045,1620.0,0.17)*0.7+note(t-0.11,1370.0,0.21)*0.7
				envelope=1.0
			"gather_pickup":
				var rustle:=burst(t,0.09)*(grain(i>>2)*0.035+grain(i>>5)*0.020)
				wave=rustle+note(t-0.025,490.0,0.11)*0.48+note(t-0.073,660.0,0.13)*0.42
				envelope=1.0
			"step_grass","step_soil","step_wood","step_stone","step_sand":
				wave=step_wave(kind,t,i)
				envelope=1.0
		bytes.encode_s16(i*2,int(wave*envelope*32767.0))
	var stream:=AudioStreamWAV.new()
	stream.format=AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate=RATE
	stream.stereo=false
	stream.data=bytes
	return stream

static func grain(index:int)->float:
	var mixed:=index*1103515245+12345
	return float((mixed ^ (mixed>>11) ^ (mixed>>19))&2047)/1023.5-1.0

static func burst(t:float,length:float)->float:
	if t<=0.0 or t>=length:return 0.0
	return minf(1.0,t/0.007)*pow(1.0-t/length,2.0)

static func splash(t:float,i:int,length:float)->float:
	return burst(t,length)*(grain(i)*0.105+grain(i>>2)*0.060+sin(TAU*(112.0*t+390.0*t*t))*0.043)

static func step_wave(kind:String,t:float,i:int)->float:
	var low:=grain(i>>3)
	var high:=grain(i)
	match kind:
		"step_grass":return (low*0.060+high*0.084)*burst(t,0.135)
		"step_soil":return (low*0.10+sin(TAU*107.0*t)*0.088)*burst(t,0.115)
		"step_wood":return (sin(TAU*192.0*t)*0.123+sin(TAU*367.0*t)*0.037+low*0.039)*burst(t,0.095)
		"step_stone":return (sin(TAU*281.0*t)*0.103+high*0.090)*burst(t,0.082)
		"step_sand":return (low*0.076+high*0.11)*burst(t,0.135)*(0.70+0.30*cos(TAU*23.0*t))
	return 0.0

static func note(t:float,frequency:float,duration:float)->float:
	if t<0.0 or t>=duration:return 0.0
	var envelope:=minf(t/0.012,1.0)*pow(1.0-t/duration,2.0)
	return envelope*(sin(TAU*frequency*t)*0.095+sin(TAU*2.0*frequency*t)*0.018)

static func _wangan_repair_wave(kind: String, t: float, i: int) -> float:
	match kind:
		"wangan_sign_tap":
			return sin(TAU * 280.0 * t) * (0.12 * burst(t, 0.13) + 0.07 * burst(t - 0.14, 0.09))
		"wangan_rope_set":
			var fabric := 0.05 * grain(i >> 3) + 0.045 * grain(i >> 5)
			return fabric * burst(t, 0.24) + 0.085 * sin(TAU * 95.0 * t) * burst(t - 0.08, 0.14)
		"wangan_vane":
			return 0.09 * grain(i >> 3) * burst(t, 0.24) + 0.4 * note(t - 0.19, 659.25, 0.36) + 0.2 * note(t - 0.32, 987.77, 0.32)
		"wangan_snack":
			return 0.32 * note(t, 392.0, 0.47) + 0.24 * note(t - 0.13, 493.88, 0.51) + 0.3 * note(t - 0.25, 587.33, 0.52)
	return 0.0

static func _lukang_wave(kind:String,t:float,i:int) -> float:
	match kind:
		"lukang_woodfish":
			var hollow:=0.71*sin(TAU*402.0*t)+0.29*sin(TAU*692.0*t)
			return 0.15*hollow*burst(t,0.15)+note(t-0.1,523.25,0.27)*0.26
		"lukang_noon":
			return 0.63*note(t,311.13,0.77)+0.31*note(t-0.019,830.61,0.7)+0.22*note(t-0.16,622.25,0.6)
		"lukang_sip":
			var liquid:=grain(i>>3)*0.052+grain(i>>5)*0.04
			return liquid*burst(t-0.065,0.26)+0.27*note(t-0.23,467.0,0.16)
	return 0.0

static func _magong_wave(kind:String,t:float,i:int) -> float:
	if kind=="magong_lantern":
		var paper:=0.025*(grain(i>>2)+grain(i>>4))*burst(t,0.15)
		return paper+0.58*note(t-0.045,523.25,0.26)+0.42*note(t-0.105,783.99,0.28)
	var rumble:=0.06*(sin(TAU*53.0*t)+0.42*sin(TAU*82.0*t))*burst(t,0.42)
	var sparks:=0.06*(grain(i>>3)+0.36*grain(i))*burst(t-0.055,0.48)
	if kind=="magong_watch":
		return rumble+sparks+0.64*note(t-0.16,659.25,0.46)+0.48*note(t-0.32,783.99,0.5)
	return rumble+sparks

static func _haikou_wave(kind:String,t:float,i:int) -> float:
	match kind:
		"haikou_flag":
			return (grain(i>>3)*0.072+grain(i)*0.027)*(burst(t,0.3)+burst(t-0.16,0.31)*0.72)
		"haikou_wood":
			return note(t,196.0,0.20)*0.68+note(t-0.13,293.66,0.22)*0.62
		"haikou_shell":
			return note(t,1174.66,0.34)*0.58+note(t-0.14,880.0,0.45)*0.48
		"haikou_mixed":
			return note(t,293.66,0.31)*0.69+note(t-0.17,987.77,0.47)*0.55
		"haikou_seat":
			return burst(t,0.24)*(grain(i>>3)*0.036+sin(TAU*103.0*t)*0.039)+note(t-0.09,181.0,0.20)*0.53
		"haikou_phrase_wood":
			return note(t,293.66,0.36)*0.80+note(t-0.34,369.99,0.42)*0.76+note(t-0.72,440.0,0.65)*0.74
		"haikou_phrase_shell":
			return note(t,880.0,0.51)*0.74+note(t-0.39,1174.66,0.50)*0.71+note(t-0.78,987.77,0.58)*0.66
		"haikou_phrase_mixed":
			return note(t,392.0,0.56)*0.70+note(t-0.30,880.0,0.54)*0.63+note(t-0.66,587.33,0.86)*0.74
	return 0.0

## Convert the actual lengths on a stand into a three-note phrase.
static func haikou_pattern(lengths:Array,material:String) -> AudioStreamWAV:
	if lengths.size()!=3 or material not in ["wood","shell","mixed"]:return null
	var pitches:=PackedFloat32Array()
	for length in lengths:
		if not HAIKOU_PITCHES.has(length):return null
		pitches.append(HAIKOU_PITCHES[length])
	var samples:=roundi(1.55*RATE)
	var bytes:=PackedByteArray()
	bytes.resize(samples*2)
	for i in samples:
		var time:=float(i)/RATE
		var wave:=0.0
		for index in pitches.size():
			var age:=time-float(index)*0.39
			var frequency:=pitches[index]
			var shell:=material=="shell" or (material=="mixed" and index%2==1)
			if shell:
				wave+=note(age,frequency*2.0,0.59)*0.52+note(age,frequency*3.01,0.25)*0.22
			else:
				wave+=note(age,frequency,0.38)*0.78+note(age,frequency*0.5,0.24)*0.21
		bytes.encode_s16(i*2,roundi(wave*32767.0))
	var stream:=AudioStreamWAV.new()
	stream.format=AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate=RATE
	stream.data=bytes
	return stream

func play_haikou_phrase(lengths:Array,material:String) -> bool:
	var gain:=master_volume*volume
	if not is_instance_valid(haikou_voice) or gain<=0.0:return false
	var key:=HAIKOU_PATTERN_PREFIX+material+"_"+"/".join(PackedStringArray(lengths))
	if not sounds.has(key):
		var stream:=haikou_pattern(lengths,material)
		if stream==null:return false
		sounds[key]=stream
	haikou_voice.stop()
	haikou_voice.stream=sounds[key]
	haikou_voice.volume_db=Music.to_db(gain)
	haikou_playing_pattern=key
	haikou_voice.play()
	return true

func stop_haikou_phrase() -> void:
	if is_instance_valid(haikou_voice):haikou_voice.stop()
	haikou_playing_pattern=""
	if player!=null and (cue_kind.begins_with(HAIKOU_PATTERN_PREFIX) or cue_kind.begins_with("haikou_phrase_")):
		player.stop()

func play_cue(kind:String="action",preview:bool=false) -> bool:
	var now:=Time.get_ticks_msec()
	var fishing:=kind in FISHING_CUES
	if fishing:
		cancel_pending_action()
		last_fishing_cue=now
	var gain:=cue_gain(kind)
	if player==null or gain<=0.0:return false
	if not preview and not fishing:
		if player.playing and cue_kind in FISHING_CUES:return false
		if now-last_cue<120:return false
	last_cue=now
	player.stop()
	cue_kind=kind
	player.volume_db=linear_to_db(gain)
	player.stream=sounds.get(kind,sounds.action)
	player.play()
	return true

func play_dragon_drum()->void:
	var gain:=cue_gain("dragon_drum")
	if not dragon_drum or gain<=0.0:return
	dragon_drum.volume_db=linear_to_db(gain)
	dragon_drum.play()

func play_cart_roll(seconds:float)->void:
	var gain:=master_volume*volume*0.75
	if gain<=0.0:return
	cart_roll.volume_db=Music.to_db(gain)
	cart_roll.pitch_scale=CART_ROLL_SECONDS/seconds
	cart_roll.play()

func defer_action(kind:String)->void:
	if kind in WORLD_CUES or kind in HAND_CUES:
		cancel_pending_action()
	elif pending_action in WORLD_CUES or pending_action in HAND_CUES:
		return
	if cue_gain(kind)<=0.0 or Time.get_ticks_msec()-last_fishing_cue<FISHING_HOLDOFF_MS:return
	pending_action=kind
	action_due_at=Time.get_ticks_msec()+ACTION_DELAY_MS
	set_process(true)

func _process(_delta:float)->void:
	if Time.get_ticks_msec()<action_due_at:return
	var kind:=pending_action
	cancel_pending_action()
	if not kind.is_empty():play_cue(kind)

func cancel_pending_action()->void:
	pending_action=""
	set_process(false)

func close() -> void:
	if music:music.stop()
	stop_ambience()
	stop_machine()
	stop_cues()

func stop_cues() -> void:
	cancel_pending_action()
	if meadow_warning:meadow_warning.stop()
	if dragon_drum:dragon_drum.stop()
	footsteps.reset()
	if footstep_voice:
		footstep_voice.stop()
		footstep_voice.stream=null
	last_cue=-1000
	last_fishing_cue=-1000
	nearby_region=""
	nearby_indoor=""
	stop_nearby_tools()
	if cart_roll:cart_roll.stop()
	if player:
		player.stop()
		player.stream=null

func _exit_tree() -> void:close()

func load_preferences(path:String) -> bool:
	var config:=ConfigFile.new()
	if config.load(path)!=OK:return false
	var amount=config.get_value("comfort","volume",0.45)
	if (amount is float or amount is int) and is_finite(float(amount)) and float(amount)>=0.0 and float(amount)<=1.0:volume=float(amount)
	var music_amount=config.get_value("comfort","music_volume",0.0 if volume==0.0 else 0.35)
	if (music_amount is float or music_amount is int) and is_finite(float(music_amount)) and float(music_amount)>=0.0 and float(music_amount)<=1.0:music_volume=float(music_amount)
	master_volume=read_gain(config,"master_volume",1.0)
	interface_volume=read_gain(config,"interface_volume",volume)
	ambience_volume=read_gain(config,"ambience_volume",0.0 if volume==0.0 and music_volume==0.0 else 0.25)
	activity_captions=read_switch(config,"activity_captions",true)
	refresh_gains()
	var motion=config.get_value("comfort","reduced_motion",false)
	reduced_motion=motion if motion is bool else true
	stroll_dim=read_switch(config,"stroll_dim",false)
	forest_tools=read_switch(config,"forest_tools",false)
	standard_fishing=read_switch(config,"standard_fishing",false)
	var zoom=config.get_value("comfort","zoom",2)
	if (zoom is int or zoom is float) and zoom in [1,2]:preferred_zoom=int(zoom)
	var text_scale=config.get_value("comfort","text_scale",1)
	if (text_scale is int or text_scale is float) and int(text_scale) in range(4):preferred_text_scale=int(text_scale)
	fixed_area_camera=read_switch(config,"fixed_area_camera",false)
	display_compatibility=read_switch(config,"display_compatibility",false)
	return true

static func read_switch(config:ConfigFile,key:String,fallback:bool) -> bool:
	var value:Variant=config.get_value("comfort",key,fallback)
	return value if value is bool else fallback

static func read_gain(config:ConfigFile,key:String,fallback:float) -> float:
	var value:Variant=config.get_value("comfort",key,fallback)
	return float(value) if valid_gain(value) else fallback

static func valid_gain(value:Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and float(value)>=0.0 and float(value)<=1.0

func save_stroll_dim(path:String,dim:bool) -> bool:
	var config:=ConfigFile.new()
	var status:=config.load(path)
	if status!=OK and status!=ERR_FILE_NOT_FOUND:return false
	config.set_value("comfort","stroll_dim",dim)
	if config.save(path)!=OK:return false
	stroll_dim=dim
	return true

func save_preferences(path:String,amount:float,motion:bool,zoom:int,use_forest:Variant=null,track_fish:Variant=null,text_scale:Variant=null,music_amount:Variant=null,levels:Dictionary={},camera_mode:Variant=null,display_mode:Variant=null) -> bool:
	if camera_mode!=null and not camera_mode is bool:return false
	if display_mode!=null and not display_mode is bool:return false
	var chosen_camera:bool=fixed_area_camera if camera_mode==null else camera_mode
	var chosen_display:bool=display_compatibility if display_mode==null else display_mode
	if music_amount!=null and not (music_amount is float or music_amount is int):return false
	var chosen_music:=music_volume if music_amount==null else float(music_amount)
	if not is_finite(chosen_music) or chosen_music<0.0 or chosen_music>1.0:return false
	var chosen_text_scale:int=preferred_text_scale if text_scale==null else int(text_scale)
	if not is_finite(amount) or amount<0.0 or amount>1.0 or zoom not in [1,2] or chosen_text_scale not in range(4):return false
	var new_master:Variant=levels.get("master_volume",master_volume)
	var new_ambience:Variant=levels.get("ambience_volume",ambience_volume)
	var new_interface:Variant=levels.get("interface_volume",amount if levels.is_empty() else interface_volume)
	if not valid_gain(new_master) or not valid_gain(new_ambience) or not valid_gain(new_interface):return false
	var captions:Variant=levels.get("activity_captions",activity_captions)
	if not captions is bool:return false
	var config:=ConfigFile.new()
	config.set_value("comfort","volume",amount)
	config.set_value("comfort","music_volume",chosen_music)
	config.set_value("comfort","master_volume",new_master)
	config.set_value("comfort","ambience_volume",new_ambience)
	config.set_value("comfort","interface_volume",new_interface)
	config.set_value("comfort","activity_captions",captions)
	config.set_value("comfort","reduced_motion",motion)
	config.set_value("comfort","stroll_dim",stroll_dim)
	config.set_value("comfort","zoom",zoom)
	var chosen:bool=forest_tools if use_forest==null else use_forest==true
	config.set_value("comfort","forest_tools",chosen)
	var fishing:bool=standard_fishing if track_fish==null else track_fish==true
	config.set_value("comfort","standard_fishing",fishing)
	config.set_value("comfort","text_scale",chosen_text_scale)
	config.set_value("comfort","fixed_area_camera",chosen_camera)
	config.set_value("comfort","display_compatibility",chosen_display)
	if config.save(path)!=OK:return false
	music_volume=chosen_music
	master_volume=float(new_master)
	ambience_volume=float(new_ambience)
	interface_volume=float(new_interface)
	activity_captions=captions
	volume=amount;reduced_motion=motion;preferred_zoom=zoom
	forest_tools=chosen
	standard_fishing=fishing
	preferred_text_scale=chosen_text_scale
	fixed_area_camera=chosen_camera
	display_compatibility=chosen_display
	if cue_gain(pending_action)==0.0:
		cancel_pending_action()
	refresh_gains()
	return true
