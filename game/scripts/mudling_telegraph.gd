extends RefCounted
## 小泥團 (B1 adventure duel) danger telegraph: a ground lane + one sound cue during the
## windup. CLIENT ONLY. Everything is derived from the authoritative snapshot (own player's
## mud_duel.strike_at / origin_x / dodged, snapshot.time, world_mode, region_id, mud_alcove);
## no server rule, timing, damage or save field is touched.
##
## Hit rule (world.gd:2932-2935): while time < strike_at, any movement that leaves
## |x - origin_x| >= 0.65 sets duel.dodged. So the dangerous place is the lane
## origin_x +/- 0.65 tiles; standing outside it (left or right) is the dodge.

const MineDepths=preload("res://scripts/mine_depths.gd")
const Audio=preload("res://scripts/mudling_telegraph_audio.gd")

const REGION:="mine_1"
## Half width of the lane in tiles; equals the `>=0.65` dodge test in world.gd:2934.
const LANE_HALF:=0.65
## The lane is drawn from the cave mouth (MUD_ALCOVE_EDGE) this many tiles south, which is
## the span in which mud_engaged() (radius 3.2 around the gate) applies.
const LANE_REACH:=3.0
## Ignore a strike_at further ahead than a real windup could be (stale/corrupt snapshot).
const WINDUP_SLACK:=0.25
const TILE:=32.0
const CAPTION:="小泥團要衝刺了，向左或向右側移。"
const META:="mudling_telegraph_memory"
const DANGER:=Color("#e0784f")
const SAFE:=Color("#f6e3a1")

static func _finite_number(value:Variant) -> bool:
	return (value is float or value is int) and is_finite(float(value))

## Active windup for `own_id`, or {} when there is nothing to warn about.
static func warning_state(snapshot:Dictionary,own_id:String) -> Dictionary:
	if own_id.is_empty() or str(snapshot.get("world_mode",""))!="adventure":return {}
	if str(snapshot.get("region_id",""))!=REGION or not _finite_number(snapshot.get("time")):return {}
	var people=snapshot.get("players",{})
	if not people is Dictionary or not people.has(own_id):return {}
	var person=people[own_id]
	if not person is Dictionary:return {}
	var phase:Variant=person.get("mud_alcove",0)
	if not _finite_number(phase) or float(phase)!=0.0:return {}
	var duel=person.get("mud_duel")
	if not duel is Dictionary or not _finite_number(duel.get("strike_at")) or not _finite_number(duel.get("origin_x")):return {}
	var now:=float(snapshot.time)
	var strike_at:=float(duel.strike_at)
	var origin_x:=float(duel.origin_x)
	var remaining:=strike_at-now
	if remaining<=0.0 or remaining>MineDepths.MUD_WINDUP+WINDUP_SLACK:return {}
	var dodged:Variant=duel.get("dodged",false)
	return {
		"key":"%s|%d"%[own_id,roundi(strike_at*1000.0)],
		"strike_at":strike_at,
		"origin_x":origin_x,
		"dodged":dodged is bool and dodged,
		"remaining":remaining,
		"fraction":clampf(remaining/MineDepths.MUD_WINDUP,0.0,1.0),
	}

## The key to cue now, or "" when this windup was already cued (or there is none).
static func should_cue(prev_key:String,snapshot:Dictionary,own_id:String) -> String:
	var state:=warning_state(snapshot,own_id)
	if state.is_empty():return ""
	var key:String=state.key
	return "" if key==prev_key else key

## Called from main.gd once per snapshot. Plays the cue (and optional caption) once per
## (own id, strike_at). Memory lives in a meta on `main`: it survives snapshot refreshes and
## reconnects (same strike_at never replays) but not an app restart; if world time ever moves
## backwards (new/loaded world) the memory is dropped so a coinciding strike_at can cue again.
static func observe(main,snapshot:Dictionary) -> void:
	if not is_instance_valid(main) or not main.get("playing"):return
	var session=main.get("session")
	if session==null:return
	var own_id:=str(session.own_id)
	var memory:Dictionary=main.get_meta(META,{})
	if not _finite_number(snapshot.get("time")):return
	var now:=float(snapshot.time)
	if now<float(memory.get("at",-INF)):memory={}
	var key:=should_cue(str(memory.get("key","")),snapshot,own_id)
	if key.is_empty():return
	main.set_meta(META,{"key":key,"at":now})
	Audio.play(main)
	var sound=main.get("sound")
	if is_instance_valid(sound) and sound.get("activity_captions")==true and main.has_method("_caption"):
		main._caption(CAPTION,2)

static func _px(tile:Vector2,camera:Vector2) -> Vector2:
	return (tile*TILE-camera).round()

## Pixel geometry of the warning, all integer coordinates (camera is rounded first).
## reduced_motion: fixed alpha (no pulse). The countdown bar is progress, not motion.
static func shape(state:Dictionary,camera:Vector2,reduced_motion:bool,elapsed:float) -> Dictionary:
	if state.is_empty():return {}
	camera=camera.round()
	var top_tile:=MineDepths.MUD_ALCOVE_EDGE
	var bottom_tile:=top_tile+LANE_REACH
	var origin_x:float=state.origin_x
	var top_left:=_px(Vector2(origin_x-LANE_HALF,top_tile),camera)
	var bottom_right:=_px(Vector2(origin_x+LANE_HALF,bottom_tile),camera)
	var left:=top_left.x
	var right:=bottom_right.x
	var y0:=top_left.y
	var y1:=bottom_right.y
	var width:=right-left
	var height:=y1-y0
	var dodged:bool=state.dodged
	var mid_x:=roundf((left+right)*0.5)
	var chevrons:Array=[]
	var arrows:Array=[]
	if not dodged:
		var y:=y1-10.0
		while y>y0+8.0:
			chevrons.append(PackedVector2Array([Vector2(mid_x-6.0,y-3.0),Vector2(mid_x,y+2.0),Vector2(mid_x+6.0,y-3.0)]))
			y-=22.0
		var mid_y:=roundf((y0+y1)*0.5)
		arrows.append(PackedVector2Array([Vector2(left-4.0,mid_y-6.0),Vector2(left-10.0,mid_y),Vector2(left-4.0,mid_y+6.0)]))
		arrows.append(PackedVector2Array([Vector2(right+4.0,mid_y-6.0),Vector2(right+10.0,mid_y),Vector2(right+4.0,mid_y+6.0)]))
	var alpha:=0.10 if dodged else 0.22
	if not reduced_motion and not dodged:alpha+=0.04*sin(elapsed*3.0)
	return {
		"lane":Rect2(left,y0,width,height),
		"edges":[Rect2(left,y0,2.0,height),Rect2(right-2.0,y0,2.0,height)],
		"bar":Rect2(left,y0,floorf(width*float(state.fraction)/2.0)*2.0,3.0),
		"chevrons":chevrons,
		"arrows":arrows,
		"alpha":alpha,
		"dodged":dodged,
	}

## Draws the lane on `canvas` (the world view). Static when reduced_motion is on.
static func draw_ground(canvas:CanvasItem,camera:Vector2,state:Dictionary,reduced_motion:bool,elapsed:float) -> void:
	var s:=shape(state,camera,reduced_motion,elapsed)
	if s.is_empty():return
	canvas.draw_rect(s.lane,Color(DANGER,s.alpha))
	if s.dodged:return
	for edge in s.edges:canvas.draw_rect(edge,Color(DANGER,0.85))
	canvas.draw_rect(s.bar,Color(SAFE,0.9))
	for chevron in s.chevrons:canvas.draw_polyline(chevron,DANGER,2.0)
	for arrow in s.arrows:canvas.draw_polyline(arrow,SAFE,2.0)
