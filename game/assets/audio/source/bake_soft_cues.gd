extends SceneTree

# Bakes SoftAudio.make_cue output into a compressed Resource.
# Run from the game directory:
#   godot --headless --path . --script res://assets/audio/source/bake_soft_cues.gd [-- --output=res://assets/audio/soft-cues.res]
# Exits 0 only when the written file reloads and matches fresh synthesis exactly.
# This directory (assets/audio/source) must be excluded from export presets.
const SoftAudio=preload("res://scripts/soft_audio.gd")
const CueBank=preload("res://scripts/soft_audio_cue_bank.gd")

func _init() -> void:
	var output:String=CueBank.PATH
	for argument in OS.get_cmdline_args()+OS.get_cmdline_user_args():
		if argument.begins_with("--output="):output=argument.substr("--output=".length())
	var errors:=bake(output)
	for message in errors:printerr("bake_soft_cues: ",message)
	if errors.is_empty():print("bake_soft_cues: wrote and verified ",SoftAudio.startup_cue_keys().size()," cues to ",output)
	quit(0 if errors.is_empty() else 1)

func bake(output:String) -> PackedStringArray:
	var errors:=PackedStringArray()
	var keys:=SoftAudio.startup_cue_keys()
	var seen:={}
	for key in keys:
		if seen.has(key):errors.append("duplicate key "+key)
		seen[key]=true
	if not errors.is_empty():return errors

	var cues:=SoftAudio.synthesize_startup_cues()
	var bank:=CueBank.new()
	bank.version=CueBank.VERSION
	bank.cues=cues
	var directory:=output.get_base_dir()
	if not DirAccess.dir_exists_absolute(directory):DirAccess.make_dir_recursive_absolute(directory)
	var status:=ResourceSaver.save(bank,output,ResourceSaver.FLAG_COMPRESS)
	if status!=OK:return PackedStringArray(["could not save %s (error %d)"%[output,status]])

	# Self-validation: reload from disk, bypassing the cache, and compare against fresh synthesis.
	var loaded:Variant=ResourceLoader.load(output,"",ResourceLoader.CACHE_MODE_IGNORE)
	if not loaded is Resource:return PackedStringArray(["saved resource did not reload: "+output])
	if loaded.get("version")!=CueBank.VERSION:errors.append("reloaded version mismatch")
	var baked:Variant=loaded.get("cues")
	if not CueBank.valid_cues(baked,keys,SoftAudio.RATE):return PackedStringArray(["reloaded cues failed structural validation"])
	for key in keys:
		var fresh:AudioStreamWAV=SoftAudio.make_cue(key)
		var stream:AudioStreamWAV=baked[key]
		if stream.data!=fresh.data:errors.append("data mismatch for "+key)
		if stream.format!=fresh.format or stream.mix_rate!=fresh.mix_rate or stream.stereo!=fresh.stereo or stream.loop_mode!=fresh.loop_mode:
			errors.append("stream settings mismatch for "+key)
	return errors
