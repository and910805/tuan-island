extends SceneTree

const Music=preload("res://scripts/scene_music.gd")
const Venue=preload("res://scripts/flower_parade_venue.gd")
const TRACK:="tianwei_flower_parade"
var checks:=0
var failures:=0

func expect(value:bool,label:String)->void:
	checks+=1
	if not value:
		failures+=1
		push_error(label)

func _init()->void:
	var person:Dictionary={"x":23.5,"y":25.5}
	var state:Dictionary={"joined":false,"stage":"decorating"}
	var snapshot:Dictionary={"own_flower_parade":state}
	expect(Music.local_track(snapshot,"tianwei",person)=="","Regular nursery ambience before joining")
	state.joined=true
	expect(Music.local_track(snapshot,"tianwei",person)==TRACK,"Original festival music at the garden lane")
	expect(Music.local_track(snapshot,"tianwei",{"x":11.0,"y":25.0})=="","Festival music stays by the venue")
	expect(Music.local_track(snapshot,"yingge",person)=="","Yingge keeps its own music")
	state.stage="rolling"
	state.joined=false
	expect(Music.local_track(snapshot,"tianwei",person)==TRACK,"Spectators hear the same procession")
	state.stage="celebrated"
	expect(Music.local_track(snapshot,"tianwei",person)=="","A finished procession restores regional music")
	expect(Venue.cart_position(0.0)==Venue.cart_position(1.0) and Venue.cart_position(0.5)!=Venue.cart_position(0.0),"Flower cart completes an actual loop")
	var music:=load("res://assets/music/tianwei_flower_parade.ogg") as AudioStreamOggVorbis
	expect(music!=null and music.get_length()>45.0 and music.get_length()<65.0,"Original nursery loop imported")
	print("FLOWER_PARADE_MUSIC checks=%d failures=%d"%[checks,failures])
	quit(int(failures>0))
