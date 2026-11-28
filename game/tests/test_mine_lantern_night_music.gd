extends SceneTree

const Venue = preload("res://scripts/mine_lantern_venue.gd")
const Music = preload("res://scripts/scene_music.gd")
const TRACK := "jinguashi_mine_lantern_night"
var checks := 0
var failures := 0

func expect(value:bool,label:String)->void:
	checks+=1
	if not value:
		failures+=1
		push_error(label)

func _init()->void:
	var person:Dictionary={"x":24.5,"y":23.5}
	var own:Dictionary={"joined":false,"stage":"preparing"}
	var snapshot:Dictionary={"region_id":"jinguashi","own_mine_lantern_night":own}
	expect(Music.local_track(snapshot,"jinguashi",person)=="","Regular mountain music before joining")
	own.joined=true
	for stage:String in ["preparing","ready","rolling","arrived"]:
		own.stage=stage
		expect(Music.local_track(snapshot,"jinguashi",person)==TRACK,"Railway track for "+stage)
	expect(Music.local_track(snapshot,"jinguashi",{"x":42.0,"y":25.0})=="","Railway music limited to the route")
	expect(Music.local_track(snapshot,"ruifang",person)=="","Neighbouring stations retain their own music")
	own.stage="unloaded"
	own.earned=true
	expect(Music.local_track(snapshot,"jinguashi",person)==TRACK,"Music stays while reward is waiting")
	own.claimed=true
	expect(Music.local_track(snapshot,"jinguashi",person)=="","Return to regular mountain music on completion")
	var track:=load("res://assets/music/jinguashi_mine_lantern_night.ogg") as AudioStreamOggVorbis
	expect(track!=null and track.get_length()>45.0 and track.get_length()<65.0,"The original loop is imported and the expected duration")
	own.joined=false
	own.available=false
	own.progress=0.5
	var points:=Venue.points(snapshot)
	expect(points.has(Venue.PREFIX+"platform") and points.size()==1,"Spectators can watch from the platform without joining")
	print("MINE_LANTERN_MUSIC checks=%d failures=%d"%[checks,failures])
	quit(int(failures>0))
