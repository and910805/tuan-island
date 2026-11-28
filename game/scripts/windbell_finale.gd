extends Node
## 風鈴節開幕・尾聲播放（UI only）。Player node = child of the festival modal body: timed scene advance,
## pause/resume, progress. Never calls session.perform; never leaves the ending by itself.

const Exhibit=preload("res://scripts/memory_exhibit.gd")
const ExhibitUI=preload("res://scripts/memory_exhibit_ui.gd")
const Joint=preload("res://scripts/joint_exhibit.gd")
const Transit=preload("res://scripts/transit.gd")

const SCENES:=3
const ENDING:=3
const SCENE_SECONDS:=[7.0,7.0,7.5]
const REDUCED_FACTOR:=1.5
const AUTOPLAY_WINDOW_MSEC:=15000
const REQUEST_META:="festival_open_requested"
const NODE_NAME:="WindbellFinalePlayer"
const ENDING_CUE:="memorial_bell"
const NEAR_STATION:=3.2

signal state_changed

var playing:=false
var paused:=false
var index:=0
var elapsed:=0.0
var reduced_motion:=false
var time_scale:=1.0   # test seam: elapsed += delta*time_scale
var app=null
var modal:Node=null
var advance:Callable

static func scene_seconds(scene:int,reduced:bool)->float:
	var base:float=SCENE_SECONDS[clampi(scene,0,SCENES-1)]
	return base*(REDUCED_FACTOR if reduced else 1.0)

static func should_autoplay(requested_msec:int,now_msec:int,opened:bool)->bool:
	return requested_msec>=0 and opened and now_msec-requested_msec<=AUTOPLAY_WINDOW_MSEC and now_msec>=requested_msec

## [{id,caption,hint,enabled}] for the three outward exits. Pure: only reads the snapshot.
static func ending_exits(snapshot:Dictionary,own_id:String)->Array:
	return [_memory_exit(snapshot),_joint_exit(snapshot),_travel_exit(snapshot,own_id)]

static func _memory_exit(snapshot:Dictionary)->Dictionary:
	var out:={"id":"FinaleMemoryExhibit","caption":"地方記憶展","hint":"","enabled":false}
	if not Exhibit.unlocked(snapshot):
		out.hint=Exhibit.LOCKED
	elif Exhibit.paused(snapshot):
		out.hint=Exhibit.NO_POINT%ExhibitUI.cells_text()
	else:
		out.enabled=true
		out.hint="%d／%d 件展出中・廣場北緣"%[Exhibit.on_display_ids(snapshot).size(),Exhibit.EXHIBIT_ORDER.size()]
	return out

static func _joint_exit(snapshot:Dictionary)->Dictionary:
	var out:={"id":"FinaleJointExhibit","caption":"跨地區聯展","hint":"","enabled":false}
	if not Exhibit.unlocked(snapshot):
		out.hint="風鈴節開幕後才可以籌辦聯展。"
		return out
	var view:Dictionary=snapshot.get(Joint.KEY,{})
	out.enabled=true
	if int(view.get("opened_day",0))>0:out.hint="「水路上的島」已開幕，可以到展台參觀。"
	elif bool(view.get("started",false)):out.hint="已登錄 %d／%d 件展品"%[view.get("registered",[]).size(),Joint.REQUIRED]
	else:out.hint="廣場展台籌備・需 %d 地展品"%Joint.REQUIRED
	return out

## Travel opens the ticket page of the nearest station; tickets only work beside a station, so the
## button stays disabled (with where-to-go text) until the player already stands at one.
static func _travel_exit(snapshot:Dictionary,own_id:String)->Dictionary:
	var out:={"id":"FinaleTravel","caption":"旅途車票","hint":"","enabled":false,"station":""}
	var person:Dictionary=snapshot.get("players",{}).get(own_id,{}) if snapshot.get("players") is Dictionary else {}
	var region:=str(snapshot.get("region_id","home"))
	if not person.is_empty():
		var here:=Vector2(float(person.get("x",0.0)),float(person.get("y",0.0)))
		var points:Dictionary=Transit.points(region)
		for key in points:
			var cell:Vector2i=points[key].cell
			if here.distance_to(Vector2(cell)+Vector2(0.5,0.5))<=NEAR_STATION:
				out.enabled=true
				out.station=str(key)
				break
	out.hint="可在身旁的旅行站購票。" if out.enabled else "到當地站牌或碼頭購票。"
	return out

static func attach(parent:Node,scene:int,play:bool,reduced:bool,advance_to:Callable)->Node:
	var player=load("res://scripts/windbell_finale.gd").new()
	player.name=NODE_NAME
	player.index=scene
	player.playing=play and scene<ENDING
	player.reduced_motion=reduced
	player.advance=advance_to
	parent.add_child(player)
	player.set_process(player.playing)
	return player

## festival_story calls this right after attach so the player can verify app.modal before advancing.
func bind_app(owner_app)->void:
	app=owner_app
	modal=owner_app.modal

func duration()->float:
	return scene_seconds(index,reduced_motion)

func progress()->float:
	return clampf(elapsed/maxf(duration(),0.001),0.0,1.0)

func pause()->void:
	if not playing or paused:return
	paused=true
	_art_paused(true)
	state_changed.emit()

func resume()->void:
	if not playing or not paused:return
	paused=false
	_art_paused(false)
	state_changed.emit()

func _art_paused(value:bool)->void:
	var scope:Node=modal if is_instance_valid(modal) else get_parent()
	var art:=scope.find_child("FestivalOpeningArt",true,false) if scope else null
	if art and art.has_method("set_paused"):art.set_paused(value)

func _process(delta:float)->void:
	if not playing or paused:return
	if not is_inside_tree() or (app!=null and (not is_instance_valid(app.modal) or app.modal!=modal)):
		playing=false
		set_process(false)
		return
	elapsed+=delta*time_scale
	state_changed.emit()
	if elapsed<duration():return
	playing=false
	set_process(false)
	var next:=index+1
	if next>=ENDING and app!=null and app.get("sound")!=null and app.sound.cue_gain(ENDING_CUE)>0.0:
		app.sound.play_cue(ENDING_CUE)
	if advance.is_valid():advance.call(next)
