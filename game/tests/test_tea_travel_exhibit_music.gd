extends SceneTree

const Music = preload("res://scripts/scene_music.gd")
const Track := "maokong_tea_travel_exhibit"
var checks := 0
var failures := 0

func expect(value:bool,label:String)->void:
	checks+=1
	if not value:
		failures+=1
		push_error(label)

func _init()->void:
	var person:Dictionary={"x":22.5,"y":24.5}
	var exhibit:Dictionary={"joined":false,"served":[],"claimed":false}
	var snapshot:Dictionary={"own_tea_travel_exhibit":exhibit}
	expect(Music.local_track(snapshot,"maokong",person)=="","Regular tea-hill music before joining")
	exhibit.joined=true
	expect(Music.local_track(snapshot,"maokong",person)==Track,"Original exhibition music at the tea table")
	expect(Music.local_track(snapshot,"maokong",{"x":30.0,"y":25.0})=="","Exhibition music is confined to the venue")
	expect(Music.local_track(snapshot,"yingge",person)=="","Yingge workshop retains its own music")
	exhibit.served=["chacha","xinghe"]
	expect(Music.local_track(snapshot,"maokong",person)==Track,"The exhibit track continues through the ceremony")
	exhibit.claimed=true
	expect(Music.local_track(snapshot,"maokong",person)=="","Completing the exhibit restores the usual track")
	var stream:=load("res://assets/music/maokong_tea_travel_exhibit.ogg") as AudioStreamOggVorbis
	expect(stream!=null and stream.get_length()>=45.0 and stream.get_length()<=65.0,"Original looping music track is imported")
	print("TEA_TRAVEL_MUSIC checks=%d failures=%d"%[checks,failures])
	quit(int(failures>0))
