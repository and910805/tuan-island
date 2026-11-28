extends RefCounted
## 石殼蟹 (B5 east cave) client glue. No menu: the normal interact key on the crab sends
## `crab_survey` / `crab_claim` (and, in an adventure world, `crab_shell` wait / tap); the same
## key on the little side cart sends `crab_repair`. The host stays the only authority: stage,
## claimed flag, materials, gift and the soft-shell timing all come from the snapshot or from the
## correlated action reply. This file only remembers the reply's `open_at` / `close_at` (world
## seconds) so world_view can draw the ground ring, and turns replies into cues and labels.
##
## Pure helpers (points / label / cart_label / view_of / interact_request / clean_record) take
## plain data so they are testable without a scene; the `main` entry points mirror
## shy_mushroom_ui.gd. Contract: work/claude-agents/stone-crab-server-integration/client-contract.md

const Crab=preload("res://scripts/stone_shelled_crab.gd")
const Audio=preload("res://scripts/stone_shelled_crab_audio.gd")

const META:="stone_crab_ui"
## Interact point ids (also the world label ids).
const POINT:="mine_stone_crab"
const CART_POINT:="mine_stone_crab_cart"
## world_view draws both sprites with their FOOT pixel at tile top-left + this (same as the
## B2 mushroom and the B4 statue): the 40px-tall art stands 8px above its tile, bottom flush.
const FOOT_OFFSET:=Vector2(16,30)
const LABEL_OFFSET:=Vector2(16,-22)
const CART_LABEL_OFFSET:=Vector2(16,-20)
## Real seconds the sidestep frame (atlas frame 2) stays up right after the cart is mended.
const RESPOND_SECONDS:=0.9
## Display names for the repair materials (the counts always come from Crab.REPAIR_COST).
const ITEM_NAMES:={"plank":"木板","copper_joint":"銅接頭"}
const ADVENTURE:="adventure"
const PHASE_WINDUP:="windup"
const PHASE_OPEN:="open"
## How far the stone shell is drawn raised just before it opens (anticipation only; the tap
## still lands only inside the host's window).
const WINDUP_LIFT:=0.5
const OPEN_NOTICE:="軟殼露出來了！按 {interact} 輕輕碰一下。"
const EXPIRED_NOTICE:="牠把石殼蓋回去了。不要緊，再等一次就好。"
const CANCEL_NOTICE:="你走開了，石殼蟹把石殼蓋了回去。沒關係，回來再等一次就好。"

# ---------------------------------------------------------------------------
# Pure helpers
# ---------------------------------------------------------------------------

static func _yes(value) -> bool:
	return value is bool and value

static func _number(value,fallback:float) -> float:
	if (value is int or value is float) and is_finite(value):return float(value)
	return fallback

## Field missing or malformed = not started (contract section 3). JSON may deliver a float stage.
static func clean_record(raw) -> Dictionary:
	# Same acceptance rule as the host's World._crab_record: anything Crab.valid rejects is fresh.
	if not Crab.valid(raw):return Crab.fresh()
	return {"stage":int(raw.stage),"claimed":bool(raw.claimed)}

static func record_of(snapshot:Dictionary,own_id:String) -> Dictionary:
	var people=snapshot.get("players",{})
	if not people is Dictionary:return Crab.fresh()
	var person=people.get(own_id,{})
	return clean_record(person.get("stone_crab") if person is Dictionary else null)

static func _unlocked(snapshot:Dictionary) -> int:
	var depths=snapshot.get("mine_depths",{})
	return int(_number(depths.get("unlocked",1),1.0)) if depths is Dictionary else 1

## Same three conditions as the host's World.crab_available(): B5, picnic + B5 unlocked, and none
## of the three cells taken by a legacy build (the snapshot is the current region's layer set).
static func available(snapshot:Dictionary) -> bool:
	return _yes(snapshot.get("picnic",false)) \
		and Crab.available(str(snapshot.get("region_id","home")),_unlocked(snapshot)) \
		and Crab.site_clear(snapshot)

static func adventure(snapshot:Dictionary) -> bool:
	return str(snapshot.get("world_mode",""))==ADVENTURE

static func _position(player:Dictionary) -> Vector2:
	return Vector2(_number(player.get("x"),-1000.0),_number(player.get("y"),-1000.0))

## Interact points. Each is offered only inside the host's own reach (Crab.REACH), so the prompt
## never promises an action the host would answer with "far", and the B5 survey point at (46,24)
## keeps its prompt when the player stands on it.
##  - crab: until the gift is taken (afterwards it stays as scenery with no prompt)
##  - cart: until it is mended
static func points(state:Dictionary,player:Dictionary,_region:String="",_unlocked_depth:int=0) -> Dictionary:
	if not available(state):return {}
	var record:=clean_record(player.get("stone_crab"))
	var pos:=_position(player)
	var out:={}
	var crab_cell:=Crab.crab_cell(record)
	if not _yes(record.claimed) and Crab.near(pos,crab_cell):out[POINT]=Vector2(crab_cell)+Vector2(0.5,0.5)
	if not Crab.settled(record) and Crab.near(pos,Crab.CART):out[CART_POINT]=Vector2(Crab.CART)+Vector2(0.5,0.5)
	return out

static func held(player:Dictionary,item:String) -> int:
	var bag=player.get("inventory",{})
	if not bag is Dictionary:return 0
	return maxi(0,int(_number(bag.get(item,0),0.0)))

## "木板 1/2 · 銅接頭 0/1": what the player holds against what the repair takes.
static func needs_text(player:Dictionary) -> String:
	var parts:PackedStringArray=[]
	for item:String in Crab.REPAIR_COST:
		var need:=int(Crab.REPAIR_COST[item])
		parts.append("%s %d/%d"%[str(ITEM_NAMES.get(item,item)),mini(held(player,item),need),need])
	return " · ".join(parts)

static func can_repair(player:Dictionary) -> bool:
	var bag=player.get("inventory",{})
	return Crab.missing(bag if bag is Dictionary else {}).is_empty()

## Host-confirmed wait cycle from a reply: {} unless both times are usable.
static func watch_of(reply:Dictionary) -> Dictionary:
	var open_at:=_number(reply.get("open_at"),-1.0)
	var close_at:=_number(reply.get("close_at"),-1.0)
	if open_at<0.0 or close_at<=open_at:return {}
	return {"open_at":open_at,"close_at":close_at}

## A wait can never open further ahead than one full wind-up. If it seems to, the world clock
## jumped back (host restarted from an older save, another world) and the host has forgotten the
## wait, so the ring must not be drawn.
const STALE_SLACK:=0.5
static func stale(watch:Dictionary,now:float) -> bool:
	if watch.is_empty():return false
	return _number(watch.get("open_at"),-1.0)-now>Crab.SHELL_WINDUP+STALE_SLACK

## Ring / label state for one frame. `watch` is {} or {open_at,close_at} in world seconds and
## `now` is the snapshot's world time, so the picture follows the host clock, not a local timer.
##  phase "" (nothing), "windup" (progress = share of the wind-up elapsed, `seconds` = whole
##  seconds still to wait) or "open" (progress = share of the soft-shell window already used).
static func view_of(record:Dictionary,watch:Dictionary,now:float,is_adventure:bool,responding:bool=false) -> Dictionary:
	var view:={"phase":"","progress":0.0,"seconds":0,"lift":0.0,"responding":responding and Crab.settled(record)}
	if not is_adventure or int(record.get("stage",0))!=1 or watch.is_empty():return view
	var open_at:=_number(watch.get("open_at"),-1.0)
	var close_at:=_number(watch.get("close_at"),-1.0)
	if open_at<0.0 or close_at<=open_at or not is_finite(now) or now>=close_at:return view
	if stale(watch,now):return view
	if now<open_at:
		var start:=open_at-Crab.SHELL_WINDUP
		view.phase=PHASE_WINDUP
		view.progress=clampf((now-start)/Crab.SHELL_WINDUP,0.0,1.0)
		view.seconds=clampi(int(ceil(open_at-now-0.0001)),1,int(ceil(Crab.SHELL_WINDUP)))
		view.lift=WINDUP_LIFT*clampf((float(view.progress)-0.7)/0.3,0.0,1.0)
	else:
		view.phase=PHASE_OPEN
		view.progress=clampf((now-open_at)/(close_at-open_at),0.0,1.0)
		view.lift=1.0
	return view

## Short in-world label on the crab. The text carries the same information as the ring.
static func label(record:Dictionary,view:Dictionary,is_adventure:bool) -> String:
	var stage:=int(record.get("stage",0))
	if stage>=2:return "石殼蟹靠著小礦車休息" if _yes(record.get("claimed",false)) else "石殼蟹 · 收下小禮物"
	match str(view.get("phase","")):
		PHASE_OPEN:return "軟殼露出來了 · 現在輕輕碰"
		PHASE_WINDUP:return "石殼慢慢抬起 · 再等 %d 秒"%int(view.get("seconds",0))
	if stage==1:return "石殼蟹 · 等牠抬起石殼" if is_adventure else "石殼蟹 · 牠望著小礦車"
	return "石殼蟹 · 看看牠"

## Label on the side cart: what it needs and how much of it is already in the bag.
static func cart_label(record:Dictionary,player:Dictionary) -> String:
	var stage:=int(record.get("stage",0))
	if stage>=2:return "修好的小礦車"
	if stage<1:return "壞掉的小礦車"
	return "修小礦車 · "+needs_text(player)

## [action, cell, extra] the interact key sends on the crab point for this record.
## Adventure worlds add the wait / tap route at stage 1; a tap that is too early or too late is
## simply refused by the host with no cost, and pressing again after it closed waits once more.
static func interact_request(record:Dictionary,view:Dictionary,is_adventure:bool) -> Array:
	var stage:=int(record.get("stage",0))
	if stage>=2:return [Crab.CLAIM_ACTION,Crab.crab_cell(record),""]
	if stage==1 and is_adventure:
		var waiting:=str(view.get("phase","")) in [PHASE_WINDUP,PHASE_OPEN]
		return [Crab.SHELL_ACTION,Crab.CRAB,Crab.SHELL_TAP if waiting else Crab.SHELL_WAIT]
	return [Crab.SURVEY_ACTION,Crab.crab_cell(record),""]

# ---------------------------------------------------------------------------
# State on main
# ---------------------------------------------------------------------------

static func _state(main) -> Dictionary:
	if not main.has_meta(META):main.set_meta(META,{"watch":{},"respond_at":-1000.0,"open_told":false})
	return main.get_meta(META)

static func _ticks() -> float:
	return Time.get_ticks_msec()/1000.0

static func _own(main) -> Dictionary:
	var people=main.session.snapshot.get("players",{})
	var person=people.get(main.session.own_id,{}) if people is Dictionary else {}
	return person if person is Dictionary else {}

static func _drop_watch(main,state:Dictionary,notice:String="") -> void:
	if (state.watch as Dictionary).is_empty():return
	state.watch={}
	state.open_told=false
	if not notice.is_empty() and main.has_method("_notice"):main._notice(notice,true)

# ---------------------------------------------------------------------------
# Entry points (called from main.gd)
# ---------------------------------------------------------------------------

## Normal interact key on the crab or the cart point.
static func interact(main,point:String) -> void:
	var snapshot:Dictionary=main.session.snapshot
	if not available(snapshot):return
	var record:=record_of(snapshot,main.session.own_id)
	if point==CART_POINT:
		main.session.perform(Crab.REPAIR_ACTION,Crab.CART)
		return
	var state:=_state(main)
	var view:=view_of(record,state.watch,_number(snapshot.get("time"),0.0),adventure(snapshot))
	var request:=interact_request(record,view,adventure(snapshot))
	main.session.perform(str(request[0]),request[1],str(request[2]))

## Correlated reply for the four crab actions. The reply is the only source of the ring times.
static func handle_result(main,_action:String,result:Dictionary) -> void:
	var reply=result.get("crab")
	if not reply is Dictionary:return
	var state:=_state(main)
	var outcome:=str(reply.get("outcome",""))
	var watch:=watch_of(reply)
	# The host may still echo the times of a cycle that has just closed (a "late" reply). Such a
	# cycle is over: keeping it would only replay the retry notice.
	var now:=_number(main.session.snapshot.get("time"),0.0)
	if outcome=="late" or (not watch.is_empty() and now>=float(watch.close_at)):watch={}
	if watch.is_empty():
		state.watch={}
		state.open_told=false
	else:
		if outcome=="windup" or watch!=state.watch:state.open_told=false
		state.watch=watch
	if outcome in ["repair","soft"]:state.respond_at=_ticks()
	var cues:Array=(reply.get("cues",[]) as Array).duplicate() if reply.get("cues") is Array else []
	Audio.play_all(main,cues)

## Per snapshot: forget the ring when the encounter is gone or the host-side wait cannot exist.
static func refresh(main) -> void:
	if not main.has_meta(META):return
	var state:=_state(main)
	var snapshot:Dictionary=main.session.snapshot
	if not available(snapshot) or not adventure(snapshot) or int(record_of(snapshot,main.session.own_id).stage)!=1:
		_drop_watch(main,state)

## Per frame: ring/label state for world_view. Mirrors the host's rules for when a wait ends
## (walked out of reach, or the window closed) so the ring disappears at the same moment; the
## host stays the authority and a later tap is answered "late" at no cost.
static func view_state(main) -> Dictionary:
	if not is_instance_valid(main) or not main.has_meta(META) or main.session==null:return {}
	var state:=_state(main)
	var snapshot:Dictionary=main.session.snapshot
	if not available(snapshot):return {}
	var record:=record_of(snapshot,main.session.own_id)
	var now:=_number(snapshot.get("time"),0.0)
	var person:=_own(main)
	if not (state.watch as Dictionary).is_empty():
		if stale(state.watch,now):
			_drop_watch(main,state)
		elif person.has("x") and person.has("y") and not Crab.near(_position(person),Crab.CRAB):
			_drop_watch(main,state,CANCEL_NOTICE)
		elif now>=_number(state.watch.get("close_at"),-1.0):
			_drop_watch(main,state,EXPIRED_NOTICE)
	var view:=view_of(record,state.watch,now,adventure(snapshot),_ticks()-float(state.respond_at)<RESPOND_SECONDS)
	if str(view.phase)==PHASE_OPEN and not state.open_told:
		state.open_told=true
		if main.has_method("_notice"):main._notice(main.binding_text(OPEN_NOTICE) if main.has_method("binding_text") else OPEN_NOTICE,true)
		Audio.play(main,Crab.CUE_CLACK)
	return view
