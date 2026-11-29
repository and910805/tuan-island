extends Resource

# Pre-baked startup cues for SoftAudio. The resource is produced by
# res://assets/audio/source/bake_soft_cues.gd from SoftAudio.make_cue and holds
# a Dictionary of cue key -> AudioStreamWAV. This script deliberately does not
# reference soft_audio.gd, so the two never preload each other.
const PATH:="res://assets/audio/soft-cues.res"
const VERSION:=1

@export var version:int
@export var cues:Dictionary={}

## True when `candidate` is a complete, structurally sound cue dictionary.
static func valid_cues(candidate:Variant,keys:PackedStringArray,rate:int) -> bool:
	if not candidate is Dictionary:return false
	if candidate.size()!=keys.size():return false
	for key in keys:
		var stream:Variant=candidate.get(key)
		if not stream is AudioStreamWAV:return false
		if stream.format!=AudioStreamWAV.FORMAT_16_BITS or stream.mix_rate!=rate or stream.stereo:return false
		if stream.loop_mode!=AudioStreamWAV.LOOP_DISABLED:return false
		if stream.data.size()<2 or stream.data.size()%2!=0:return false
	return true

## Returns the baked cues, or an empty Dictionary when the resource is missing or invalid.
static func load_cues(keys:PackedStringArray,rate:int) -> Dictionary:
	if not ResourceLoader.exists(PATH):return {}
	var bank:Variant=ResourceLoader.load(PATH,"",ResourceLoader.CACHE_MODE_REUSE)
	if not bank is Resource or bank.get("version")!=VERSION:return {}
	var baked:Variant=bank.get("cues")
	return baked if valid_cues(baked,keys,rate) else {}
