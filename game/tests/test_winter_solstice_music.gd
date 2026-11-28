extends SceneTree
const Music=preload("res://scripts/scene_music.gd")
var checks:=0
var failures:=0

func _initialize() -> void:run.call_deferred()

func expect(ok:bool,message:String) -> void:
	checks+=1
	if not ok:
		failures+=1
		push_error(message)

func run() -> void:
	var path:="res://assets/music/%s.ogg"%Music.WINTER_SOLSTICE_TRACK
	expect(Music.WINTER_SOLSTICE_TRACK=="home_winter_solstice" and Music.WINTER_SOLSTICE_TRACK in Music.ZONE_TRACKS,"The solstice theme fades like a zone theme")
	expect(Music.WINTER_SOLSTICE_VIEW=="own_winter_solstice","Literal snapshot key")
	if ResourceLoader.exists(path):
		var track:=load(path) as AudioStreamOggVorbis
		expect(track!=null,"The solstice theme imports as Ogg Vorbis")
		if track!=null:
			var length:=track.get_length()
			expect(length>=45.0 and length<=65.0,"The solstice loop is 45-65 seconds, got %.2f"%length)
	else:
		expect(false,"home_winter_solstice.ogg is missing or not imported")
	var table:=Vector2i(39,30)
	var center:=Vector2(table)+Vector2(0.5,0.5)
	var near:={"x":center.x+2.0,"y":center.y}
	var far:={"x":center.x+Music.WINTER_SOLSTICE_RADIUS+2.0,"y":center.y}
	var open:={"region_id":"home","picnic":true,"community":{"table":"%d,%d"%[table.x,table.y]},
		Music.WINTER_SOLSTICE_VIEW:{"calendar":{"phase":"open"},"joined":false}}
	expect(Music.local_track(open,"home",near)==Music.WINTER_SOLSTICE_TRACK,"Open day near the table plays the theme")
	expect(Music.local_track(open,"home",{"x":center.x+Music.WINTER_SOLSTICE_RADIUS,"y":center.y})==Music.WINTER_SOLSTICE_TRACK,"The radius edge counts")
	expect(Music.local_track(open,"home",far)!=Music.WINTER_SOLSTICE_TRACK,"Far from the table the normal music returns")
	var replay:=open.duplicate(true)
	replay[Music.WINTER_SOLSTICE_VIEW].calendar.phase="replay"
	expect(Music.local_track(replay,"home",near)!=Music.WINTER_SOLSTICE_TRACK,"Replay without joining is normal music")
	replay[Music.WINTER_SOLSTICE_VIEW].joined=true
	expect(Music.local_track(replay,"home",near)==Music.WINTER_SOLSTICE_TRACK,"Replay with joined plays the theme")
	replay[Music.WINTER_SOLSTICE_VIEW].joined="true"
	expect(not Music.winter_solstice_live(replay),"Only a real boolean joined counts")
	replay[Music.WINTER_SOLSTICE_VIEW]="bad"
	expect(not Music.winter_solstice_live(replay),"A malformed summary is silent")
	var early:=open.duplicate(true)
	early[Music.WINTER_SOLSTICE_VIEW].calendar.phase="invite"
	expect(Music.local_track(early,"home",near)!=Music.WINTER_SOLSTICE_TRACK,"Other phases are silent")
	var no_picnic:=open.duplicate(true)
	no_picnic.picnic=false
	expect(Music.local_track(no_picnic,"home",near)!=Music.WINTER_SOLSTICE_TRACK,"Before the picnic it stays off")
	var no_table:=open.duplicate(true)
	no_table.community={}
	expect(Music.local_track(no_table,"home",near)!=Music.WINTER_SOLSTICE_TRACK,"No table cell, no theme")
	expect(Music.winter_solstice_track(open,"lanyang",center).is_empty(),"Other regions never play it")
	expect(Music.winter_solstice_track(open,"home",Vector2(NAN,1.0)).is_empty(),"A non-finite position is silent")
	var roofed:=open.duplicate(true)
	roofed.roofs={"%d,%d"%[floori(near.x),floori(near.y)]:{"type":"roof"}}
	expect(Music.local_track(roofed,"home",near)=="house_interior","Indoors beats the solstice theme")
	expect(Music.local_track(open,"home",{"x":near.x,"y":near.y,"at_sea":true})=="island_voyage","At sea still wins")
	print("winter solstice music checks=%d failures=%d"%[checks,failures])
	quit(1 if failures>0 else 0)
