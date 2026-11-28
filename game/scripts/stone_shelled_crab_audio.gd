extends RefCounted
## 石殼蟹: seven short synthesized cues (clack / hammer / wheel / scuttle / chime plus the
## adventure rumble / soft). Depends only on the pure Crab rules so it loads without World/Session.
##
## Loudness follows the same setting as the sleepy stone guardian's bells:
## SoftAudio.cue_gain(GAIN_KIND), i.e. master_volume * ambience_volume. At zero nothing is
## created or played. Every cue is deterministic (noise is a fixed-seed LCG, no randf).

const Crab=preload("res://scripts/stone_shelled_crab.gd")
## Same sample rate as SoftAudio.RATE.
const RATE:=22050
const PLAYER_NAME:="StoneCrabCue"
## Which soft_audio cue family decides the gain (the chimes: master x ambience).
const GAIN_KIND:="ceramic_chime"
const CUES:=[Crab.CUE_CLACK,Crab.CUE_HAMMER,Crab.CUE_WHEEL,Crab.CUE_SCUTTLE,Crab.CUE_CHIME,Crab.CUE_RUMBLE,Crab.CUE_SOFT]
## Seconds per cue. Hammer, wheel and soft are each <= STAGGER so the repair sequence
## [hammer, wheel, scuttle] and the soft sequence [soft, wheel, scuttle] never cut a cue off.
const DURATIONS:={"crab_clack":0.25,"crab_hammer":0.45,"crab_wheel":0.40,"crab_scuttle":0.45,"crab_chime":0.65,"crab_rumble":0.90,"crab_soft":0.35}
## Peak amplitude (fraction of full scale) each cue is normalized to.
const PEAKS:={"crab_clack":0.12,"crab_hammer":0.14,"crab_wheel":0.12,"crab_scuttle":0.10,"crab_chime":0.11,"crab_rumble":0.14,"crab_soft":0.12}
## Gap between cues of a sequence: just above the longest of hammer (0.45) / wheel / soft.
const STAGGER:=0.46
const FADE_IN:=0.005
const FADE_OUT:=0.025
const SEED:=20261121

static var _streams:Dictionary={}

static func reset_cache() -> void:
	_streams.clear()

static func valid_cue(cue:String) -> bool:
	return cue in CUES

## Soft sine note with a quiet octave partial: quick attack, squared decay.
static func note(t:float,frequency:float,duration:float) -> float:
	if t<0.0 or t>=duration:return 0.0
	var envelope:=minf(t/0.012,1.0)*pow(1.0-t/duration,2.0)
	return envelope*(sin(TAU*frequency*t)+sin(TAU*2.0*frequency*t)*0.18)

static func _blank(samples:int) -> PackedFloat32Array:
	var out:=PackedFloat32Array()
	out.resize(samples)
	return out

## Dry woody tick at `start`: band-limited noise plus a short ringing partial.
static func _tick(t:float,start:float,tone_hz:float,decay:float,noise:float) -> float:
	var dt:=t-start
	if dt<0.0 or dt>decay*8.0:return 0.0
	return exp(-dt/decay)*(noise*0.8+sin(TAU*tone_hz*dt)*0.5)

static func _clack(samples:int) -> PackedFloat32Array:
	var out:=_blank(samples)
	var state:=SEED
	var low:=0.0
	var slow:=0.0
	for i in samples:
		state=(state*1103515245+12345)&0x7fffffff
		var white:=float(state)/float(0x3fffffff)-1.0
		low+=(white-low)*0.45
		slow+=(low-slow)*0.05
		var noise:=low-slow
		var t:=float(i)/RATE
		out[i]=_tick(t,0.02,1900.0,0.010,noise)+_tick(t,0.13,2200.0,0.012,noise)*0.85
	return out

static func _hammer(samples:int) -> PackedFloat32Array:
	var out:=_blank(samples)
	var state:=SEED+1
	var low:=0.0
	var taps:=[[0.02,1.0,170.0],[0.16,0.85,190.0],[0.30,0.7,210.0]]
	for i in samples:
		state=(state*1103515245+12345)&0x7fffffff
		var white:=float(state)/float(0x3fffffff)-1.0
		low+=(white-low)*0.2
		var t:=float(i)/RATE
		var value:=0.0
		for tap in taps:
			var dt:=t-float(tap[0])
			if dt<0.0:continue
			var hz:=float(tap[2])
			# Low-mid thunk with a quick decay, a hint of wood ring and a soft contact click.
			value+=float(tap[1])*(sin(TAU*hz*dt)*exp(-dt/0.045)+sin(TAU*hz*2.6*dt)*exp(-dt/0.02)*0.3+low*exp(-dt/0.006)*0.5)
		out[i]=value
	return out

static func _wheel(samples:int) -> PackedFloat32Array:
	var out:=_blank(samples)
	var state:=SEED+2
	var low:=0.0
	var phase:=0.0
	for i in samples:
		state=(state*1103515245+12345)&0x7fffffff
		var white:=float(state)/float(0x3fffffff)-1.0
		low+=(white-low)*0.25
		var t:=float(i)/RATE
		# Soft metal clunk of the wheel seating on its axle.
		var value:=exp(-t/0.05)*(sin(TAU*140.0*t)+sin(TAU*410.0*t)*0.3)+low*exp(-t/0.008)*0.4
		# Then a brief gentle squeak/roll, wobbling a little in pitch.
		var later:=t-0.13
		if later>0.0 and later<0.25:
			var hz:=880.0+160.0*sin(TAU*7.0*later)+120.0*later
			phase+=TAU*hz/RATE
			value+=sin(phase)*pow(sin(PI*later/0.25),2.0)*0.22
		out[i]=value
	return out

static func _scuttle(samples:int) -> PackedFloat32Array:
	var out:=_blank(samples)
	var state:=SEED+3
	var low:=0.0
	var slow:=0.0
	# Six light ticks, each gap a little shorter than the last.
	var times:=[0.02,0.11,0.195,0.27,0.335,0.39]
	for i in samples:
		state=(state*1103515245+12345)&0x7fffffff
		var white:=float(state)/float(0x3fffffff)-1.0
		low+=(white-low)*0.5
		slow+=(low-slow)*0.08
		var noise:=low-slow
		var t:=float(i)/RATE
		var value:=0.0
		for k in times.size():
			value+=_tick(t,float(times[k]),2600.0+90.0*k,0.007,noise)*(0.8+0.04*k)
		out[i]=value
	return out

static func _chime(samples:int) -> PackedFloat32Array:
	var out:=_blank(samples)
	for i in samples:
		var t:=float(i)/RATE
		out[i]=note(t,523.25,0.36)+note(t-0.13,659.25,0.36)+note(t-0.26,783.99,0.39)
	return out

static func _rumble(samples:int) -> PackedFloat32Array:
	var out:=_blank(samples)
	var state:=SEED+4
	var low:=0.0
	var low2:=0.0
	var phase:=0.0
	var duration:=float(samples)/RATE
	for i in samples:
		state=(state*1103515245+12345)&0x7fffffff
		var white:=float(state)/float(0x3fffffff)-1.0
		# Two one-pole low-passes: a dull grinding of stone.
		low+=(white-low)*0.06
		low2+=(low-low2)*0.25
		var t:=float(i)/RATE
		var rise:=t/duration
		# Tone climbs 70 -> 110 Hz; a quiet 220 Hz partial keeps it audible on small speakers.
		phase+=TAU*(70.0+40.0*rise)/RATE
		var grind:=0.75+0.25*sin(TAU*9.0*t)
		var envelope:=pow(sin(PI*clampf(0.15+0.85*rise,0.0,1.0)),0.7)*(0.6+0.4*rise)
		out[i]=envelope*(low2*7.0*grind+sin(phase)*0.55+sin(phase*3.0)*0.2+sin(phase*2.0)*0.25)
	return out

static func _soft(samples:int) -> PackedFloat32Array:
	var out:=_blank(samples)
	var phase:=0.0
	for i in samples:
		var t:=float(i)/RATE
		var value:=0.0
		# Squishy boop: pitch blips downward 560 -> ~260 Hz.
		if t<0.22:
			var hz:=260.0+300.0*exp(-t/0.06)
			phase+=TAU*hz/RATE
			value+=sin(phase)*minf(t/0.008,1.0)*exp(-t/0.09)
		# Tiny sparkle: two quick high notes.
		value+=note(t-0.21,1567.98,0.10)*0.28+note(t-0.25,2093.0,0.10)*0.22
		out[i]=value
	return out

## Cached per cue; null for anything that is not one of the seven Crab cue ids.
static func make_stream(cue:String) -> AudioStream:
	if not valid_cue(cue):return null
	if _streams.has(cue):return _streams[cue]
	var samples:=int(RATE*float(DURATIONS[cue]))
	var wave:PackedFloat32Array
	match cue:
		Crab.CUE_CLACK:wave=_clack(samples)
		Crab.CUE_HAMMER:wave=_hammer(samples)
		Crab.CUE_WHEEL:wave=_wheel(samples)
		Crab.CUE_SCUTTLE:wave=_scuttle(samples)
		Crab.CUE_CHIME:wave=_chime(samples)
		Crab.CUE_RUMBLE:wave=_rumble(samples)
		_:wave=_soft(samples)
	var fade_in:=int(RATE*FADE_IN)
	var fade_out:=int(RATE*FADE_OUT)
	var peak:=0.0
	for i in samples:
		var edge:=minf(1.0,minf(float(i)/fade_in,float(samples-1-i)/fade_out))
		wave[i]*=edge
		peak=maxf(peak,absf(wave[i]))
	var scale:=float(PEAKS[cue])/peak if peak>0.0 else 0.0
	var bytes:=PackedByteArray()
	bytes.resize(samples*2)
	for i in samples:
		bytes.encode_s16(i*2,int(wave[i]*scale*32767.0))
	var stream:=AudioStreamWAV.new()
	stream.format=AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate=RATE
	stream.stereo=false
	stream.data=bytes
	_streams[cue]=stream
	return stream

## Linear gain a cue would play at right now; 0 when audio is off or unavailable.
static func gain(main) -> float:
	if not is_instance_valid(main):return 0.0
	var sound=main.get("sound")
	if not is_instance_valid(sound) or not sound is Node or not sound.has_method("cue_gain"):return 0.0
	var amount:=float(sound.cue_gain(GAIN_KIND))
	return amount if is_finite(amount) and amount>0.0 else 0.0

static func play(main,cue:String) -> void:
	if not valid_cue(cue):return
	var amount:=gain(main)
	var sound=main.get("sound") if is_instance_valid(main) else null
	if not is_instance_valid(sound) or not sound is Node or not sound.is_inside_tree():return
	var voice:=sound.get_node_or_null(PLAYER_NAME) as AudioStreamPlayer
	if amount<=0.0:
		if voice!=null:voice.stop()
		return
	if voice==null:
		voice=AudioStreamPlayer.new()
		voice.name=PLAYER_NAME
		sound.add_child(voice)
	# Let the crab's own cue replace the generic "action" blip that accompanies the notice.
	var shared=sound.get("player")
	if shared is AudioStreamPlayer and shared.playing and str(sound.get("cue_kind"))=="action":shared.stop()
	voice.stop()
	voice.volume_db=linear_to_db(amount)
	voice.stream=make_stream(cue)
	voice.play()

## Plays `cues` in order: the first valid one now, each later one STAGGER seconds after the
## previous, on main's scene tree timer. A main freed in the meantime is a silent no-op.
## Outside the scene tree nothing plays (a player cannot start there).
static func play_all(main,cues:Array) -> void:
	if not is_instance_valid(main):return
	var queue:Array[String]=[]
	for cue in cues:
		if cue is String and valid_cue(cue):queue.append(cue)
	if queue.is_empty():return
	play(main,queue[0])
	if queue.size()<2 or not main is Node or not main.is_inside_tree():return
	var id:int=main.get_instance_id()
	var tree:SceneTree=main.get_tree()
	for index in range(1,queue.size()):
		var cue:String=queue[index]
		tree.create_timer(STAGGER*index).timeout.connect(func():
			var target=instance_from_id(id)
			if is_instance_valid(target):play(target,cue))
