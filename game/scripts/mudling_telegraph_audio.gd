extends RefCounted
## 小泥團 windup cue: one short, low, procedural "two soft stomps" (no audio files).
## Deterministic: the dust noise is a fixed-seed LCG. Loudness follows the effects slider:
## SoftAudio.cue_gain("action") = master_volume * volume. At zero (muted) nothing is created
## and a cue that is still ringing is stopped. Mirrors shy_mushroom_audio.gd's plumbing.

const CUE:="mud_windup"
const RATE:=22050
const PLAYER_NAME:="MudlingWarningCue"
const GAIN_KIND:="action"
const DURATION:=0.5
const PEAK:=0.15
const FADE_IN:=0.004
const FADE_OUT:=0.03

static var _stream:AudioStream=null

static func reset_cache() -> void:
	_stream=null

static func valid_cue(cue:String) -> bool:
	return cue==CUE

## One soft thump: pitch sinks from `high` to `low` Hz, quick attack, exponential decay.
static func _thump(t:float,start:float,high:float,low:float,length:float) -> float:
	var local:=t-start
	if local<0.0 or local>=length:return 0.0
	var hz:=low+(high-low)*exp(-local/0.05)
	var envelope:=minf(local/0.006,1.0)*exp(-local/0.07)
	return sin(TAU*hz*local)*envelope

static func make_stream(cue:String) -> AudioStream:
	if not valid_cue(cue):return null
	if _stream!=null:return _stream
	var samples:=int(RATE*DURATION)
	var wave:=PackedFloat32Array()
	wave.resize(samples)
	var seed_state:=20261121
	var low_pass:=0.0
	for i in samples:
		seed_state=(seed_state*1103515245+12345)&0x7fffffff
		var white:=float(seed_state)/float(0x3fffffff)-1.0
		low_pass+=(white-low_pass)*0.12
		var t:=float(i)/RATE
		var dust:=low_pass*exp(-fmod(t,0.24)/0.05)*0.22 if t<0.46 else 0.0
		wave[i]=_thump(t,0.0,150.0,70.0,0.22)+_thump(t,0.24,170.0,78.0,0.24)*1.1+dust
	var fade_in:=int(RATE*FADE_IN)
	var fade_out:=int(RATE*FADE_OUT)
	var peak:=0.0
	for i in samples:
		var edge:=minf(1.0,minf(float(i)/fade_in,float(samples-1-i)/fade_out))
		wave[i]*=edge
		peak=maxf(peak,absf(wave[i]))
	var scale:=PEAK/peak if peak>0.0 else 0.0
	var bytes:=PackedByteArray()
	bytes.resize(samples*2)
	for i in samples:
		bytes.encode_s16(i*2,int(wave[i]*scale*32767.0))
	var stream:=AudioStreamWAV.new()
	stream.format=AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate=RATE
	stream.stereo=false
	stream.data=bytes
	_stream=stream
	return stream

## Linear gain the cue would play at right now; 0 when audio is off or unavailable.
static func gain(main) -> float:
	if not is_instance_valid(main):return 0.0
	var sound=main.get("sound")
	if not is_instance_valid(sound) or not sound is Node or not sound.has_method("cue_gain"):return 0.0
	var amount:=float(sound.cue_gain(GAIN_KIND))
	return amount if is_finite(amount) and amount>0.0 else 0.0

static func play(main,cue:String=CUE) -> void:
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
	voice.stop()
	voice.volume_db=linear_to_db(amount)
	voice.stream=make_stream(cue)
	voice.play()
