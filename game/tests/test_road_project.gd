extends SceneTree
## Chapter 21 optional physical Wangan road program. Pure World (no scene, no UI); works with --headless.
## Contract pinned (from the task statement):
##   - World.ROAD_PROJECT.STOPS: grove(27,23) board approach(40,30) dock(53,30) south(45,44).
##   - world.road_project_view() derives {ready, connected:Array[String], complete} from the world alone.
##     (ASSUMPTION: it is an instance method of World, called as world.road_project_view().)
##   - Locked until the picnic AND the real STONE_WORKSHOP.bridge_open(state). Complete = every stop has a tile within
##     Manhattan range <= 3 of one single contiguous, cardinal, open network of ground path / spring_pebble_path tiles.
##
## EARNED PATHS (no seeded built grounds):
##   - Unlock: World.act "donate" (Q03 board) -> "picnic" -> "build" stone_workbench -> "bridge_donate" -> two "stone_craft"
##     bridge_foundation. state.board / state.picnic / the bridge project are never written by the test.
##   - Road tiles: only World.act "build" path / spring_pebble_path (alternating, so the road is mixed). The tiles are
##     planned by a BFS over cells that the world itself reports buildable; nothing is hard-coded on the map.
##   - Blocking fixtures (wall, door, private chest, edge wall, roof over a floor, foreign owner) are also real act calls.
##   FIXTURE WRITES (disclosed): prefunded inventories (stone/clay/wood/fiber/rope and the 2 soup + 1 bread the picnic
##   asks for); state.removed over the test area (natural trees/rocks cleared); player positions.
##   SYNTHETIC (disclosed, direct state.ground edits, always labelled SYNTHETIC): the "prune" disconnect (ground record
##   erased the way a load-time prune would), the diagonal split (corner tile erased so its neighbours only touch
##   diagonally), and the exact range 3 / 4 boundary (copies of a real built record placed at exact distances).
##
## ASSUMPTIONS the test makes where the statement is silent (change here if the core decides otherwise):
##   - A road built while locked is physical evidence that counts after the unlock (the view is derived, not latched).
##   - Public paving by different residents connects as one network.
##   - A solid object (wall / closed door / solid private chest) or a closed edge wall on a road tile closes it; a roofed
##     wood floor is not a road tile. A roof cannot be put on a path tile at all (world.gd:7737), asserted as a refusal.
##   - An opened door is deliberately NOT asserted either way.

const World=preload("res://scripts/world.gd")
const Session=preload("res://scripts/session.gd")
const S=World.STONE_WORKSHOP
const RP=World.ROAD_PROJECT

const BOARD:=Vector2i(40,29)
const WORKBENCH:=Vector2i(40,35)
const BENCH_STAND:=Vector2(41.0,36.7)
const STOP_ORDER:=["grove","board","dock","south"]
const STOP_CELLS:={"grove":Vector2i(27,23),"board":Vector2i(40,30),"dock":Vector2i(53,30),"south":Vector2i(45,44)}
const ROAD_KINDS:=["path","spring_pebble_path"]
const RANGE:=3
const AREA:=Rect2i(18,14,46,40)   # x 18..63, y 14..53
const DIRS:Array[Vector2i]=[Vector2i(0,-1),Vector2i(1,0),Vector2i(0,1),Vector2i(-1,0)]
const ROOF_MSG:="先鋪地板，再蓋上屋頂"

var world:World
var owner:="road-project-owner"
var guest:="road-project-guest"
var path:String
var checks:=0
var failures:=0
var serial:=0
var segments:Dictionary={}

func _initialize()->void:
	run.call_deferred()

func expect(ok:bool,label:String)->bool:
	checks+=1
	if not ok:
		failures+=1
		push_error(label)
		print("ROAD_PROJECT_FAIL ",label)
	return ok

func note(text:String)->void:
	print("ROAD_PROJECT_NOTE ",text)

# ---------------------------------------------------------------- basic helpers --

func centre(tile:Vector2i)->Vector2:
	return Vector2(tile)+Vector2(0.5,0.5)

func put(token:String,at:Vector2)->void:
	world.state.players[token].x=at.x
	world.state.players[token].y=at.y

func stand(tile:Vector2i,who:="")->void:
	put(owner if who.is_empty() else who,centre(tile)+Vector2(1.5,0.0))

func act(verb:String,tile:Vector2i,extra:="",who:="")->Dictionary:
	serial+=1
	return world.act(owner if who.is_empty() else who,"road-project-%d"%serial,verb,tile,extra)

func bag(item:String)->int:
	return int(world.state.players[owner].inventory.get(item,0))

func make_world()->World:
	var w:=World.new()
	w.save_path=path
	w.add_player(owner,"路工")
	w.add_player(guest,"旅客")
	w.state.time=720.0
	for x in range(AREA.position.x,AREA.end.x):
		for y in range(AREA.position.y,AREA.end.y):w.state.removed[World.key(Vector2i(x,y))]=true
	for token in [owner,guest]:
		w.state.players[token].inventory={"wood":1000,"stone":1000,"clay":300,"fiber":200,"rope":20,"soup":4,"bread":2}
		w.state.players[token].x=60.5
		w.state.players[token].y=50.5
	return w

func snapshot(w:World)->String:
	return JSON.stringify(w.state,"",true)

# ---------------------------------------------------------------- earned unlock --

func earn_board()->void:
	put(owner,centre(BOARD)+Vector2(0.0,1.0))
	var r:Dictionary=act("donate",BOARD)
	expect(bool(r.ok) and world.state.board==true,"earned: Q03 board through the real donate action: "+str(r.get("message","")))

func earn_picnic()->void:
	put(owner,centre(BOARD)+Vector2(0.0,1.0))
	var r:Dictionary=act("picnic",BOARD)
	expect(bool(r.ok) and world.state.picnic==true,"earned: picnic through the real picnic action: "+str(r.get("message","")))

func earn_bridge()->void:
	put(owner,BENCH_STAND)
	var built:Dictionary=act("build",WORKBENCH,"stone_workbench")
	expect(bool(built.ok),"earned: stone workbench built: "+str(built.get("message","")))
	put(owner,centre(BOARD)+Vector2(0.0,1.0))
	var donated:Dictionary=act(S.DONATE_ACTION,BOARD)
	expect(bool(donated.ok),"earned: wood and rope donated to the bridge: "+str(donated.get("message","")))
	put(owner,BENCH_STAND)
	for i in S.FOUNDATIONS_NEEDED:
		var crafted:Dictionary=act(S.ACTION,WORKBENCH,S.FOUNDATION)
		expect(bool(crafted.ok),"earned: bridge foundation %d crafted: %s"%[i+1,str(crafted.get("message",""))])
	expect(S.bridge_open(world.state),"fixture: the real STONE_WORKSHOP.bridge_open is true after the foundations")

# ---------------------------------------------------------------- view helpers --

func view_of(w:World)->Dictionary:
	return w.road_project_view()

func view()->Dictionary:
	return view_of(world)

func ids_of(v:Dictionary)->Array:
	var out:Array=[]
	for entry in v.get("connected",[]):out.append(str(entry))
	out.sort()
	return out

func check_view(label:String,ready:bool,connected:Array,complete:bool)->void:
	var v:Dictionary=view()
	expect(v.has("ready") and (not ready or (v.has("connected") and v.has("complete"))),label+": view has the state needed for this stage")
	expect(v.get("connected",[]) is Array,label+": connected is an Array")
	for entry in v.get("connected",[]):expect(typeof(entry)==TYPE_STRING,label+": every connected id is a String")
	var want:Array=connected.duplicate()
	want.sort()
	expect(bool(v.get("ready",false))==ready,"%s: ready == %s (got %s)"%[label,str(ready),str(v.get("ready"))])
	expect(ids_of(v)==want,"%s: connected == %s (got %s)"%[label,str(want),str(ids_of(v))])
	expect(bool(v.get("complete",false))==complete,"%s: complete == %s (got %s)"%[label,str(complete),str(v.get("complete"))])

## Inspecting never mutates the world and never hands out an alias into it.
func check_no_mutation(label:String)->void:
	var before:=snapshot(world)
	var first:Dictionary=view()
	first["ready"]=not bool(first.get("ready",false))
	var listed:Array=first.get("connected",[])
	listed.append("tampered")
	var second:Dictionary=view()
	var third:Dictionary=view()
	expect(snapshot(world)==before,label+": three inspections leave the whole world state byte-identical")
	expect(JSON.stringify(second,"",true)==JSON.stringify(third,"",true) and not ids_of(second).has("tampered"),label+": mutating a returned view does not leak into the next inspection")

# ---------------------------------------------------------------- physical road model (test-side, read-only) --

func is_road(record)->bool:
	return record is Dictionary and str(record.get("type","")) in ROAD_KINDS

func road_tiles_of(w:World)->Array[Vector2i]:
	var out:Array[Vector2i]=[]
	for k in w.state.ground:
		if is_road(w.state.ground[k]):out.append(World.cell(k))
	out.sort_custom(func(a:Vector2i,b:Vector2i)->bool:return a.y<b.y or (a.y==b.y and a.x<b.x))
	return out

func road_tiles()->Array[Vector2i]:
	return road_tiles_of(world)

## Exact physical evidence: sorted [key, full ground record] of every road tile.
func evidence_of(w:World)->String:
	var rows:Array=[]
	for tile in road_tiles_of(w):
		var k:=World.key(tile)
		rows.append([k,w.state.ground[k]])
	return JSON.stringify(rows,"",true)

func near(tile:Vector2i,stop:String)->bool:
	var d:Vector2i=tile-STOP_CELLS[stop]
	return absi(d.x)+absi(d.y)<=RANGE

func components(tiles:Array[Vector2i],diagonal:=false)->Array:
	var left:={}
	for t in tiles:left[t]=true
	var dirs:Array[Vector2i]=[]
	for d in DIRS:dirs.append(d)
	if diagonal:
		for d in [Vector2i(1,1),Vector2i(1,-1),Vector2i(-1,1),Vector2i(-1,-1)]:dirs.append(d)
	var out:Array=[]
	for start in tiles:
		if not left.has(start):continue
		var group:Array[Vector2i]=[]
		var queue:Array[Vector2i]=[start]
		left.erase(start)
		while not queue.is_empty():
			var here:Vector2i=queue.pop_back()
			group.append(here)
			for d in dirs:
				var next:Vector2i=here+d
				if left.has(next):
					left.erase(next)
					queue.append(next)
		out.append(group)
	return out

func stops_near(group:Array)->Array:
	var out:Array=[]
	for stop in STOP_ORDER:
		for t in group:
			if near(t,stop):
				out.append(stop)
				break
	return out

func model_complete(tiles:Array[Vector2i],diagonal:=false)->bool:
	for group in components(tiles,diagonal):
		if stops_near(group).size()==STOP_ORDER.size():return true
	return false

func without(tiles:Array[Vector2i],gone:Vector2i)->Array[Vector2i]:
	var out:Array[Vector2i]=[]
	for t in tiles:
		if t!=gone:out.append(t)
	return out

# ---------------------------------------------------------------- earned road building --

func buildable(c:Vector2i)->bool:
	if not AREA.has_point(c):return false
	if world.water(c) or world.protected(c) or world.blocked(c) or world.resource(c)!="":return false
	var k:=World.key(c)
	for layer in ["objects","ground","roofs","crops","forest"]:
		if world.state[layer].has(k):return false
	return true

func plan_to(stop:String)->Array[Vector2i]:
	var net:=road_tiles()
	var out:Array[Vector2i]=[]
	for have in net:
		if near(have,stop):return out
	if net.is_empty():
		var best:=Vector2i(-1000,-1000)
		var best_d:=99
		var anchor:Vector2i=STOP_CELLS[stop]
		for dy in range(-RANGE,RANGE+1):
			for dx in range(-RANGE,RANGE+1):
				var cand:=anchor+Vector2i(dx,dy)
				var dist:=absi(dx)+absi(dy)
				if dist<=RANGE and dist<best_d and buildable(cand):
					best=cand
					best_d=dist
		if best_d<99:out.append(best)
		return out
	var prev:={}
	var seen:={}
	var queue:Array[Vector2i]=[]
	for have in net:
		seen[have]=true
		queue.append(have)
	var head:=0
	while head<queue.size():
		var here:Vector2i=queue[head]
		head+=1
		for d in DIRS:
			var next:Vector2i=here+d
			if seen.has(next) or not buildable(next):continue
			seen[next]=true
			prev[next]=here
			if near(next,stop):
				var cur:Vector2i=next
				while prev.has(cur):
					out.push_front(cur)
					cur=prev[cur]
				return out
			queue.append(next)
	return out

func build_road(tile:Vector2i,kind:String,who:="")->bool:
	stand(tile,who)
	var token:=owner if who.is_empty() else who
	var r:Dictionary=act("build",tile,kind,who)
	if not expect(bool(r.ok),"build %s at %s: %s"%[kind,str(tile),str(r.get("message",""))]):return false
	var record:Dictionary=world.state.ground.get(World.key(tile),{})
	return expect(str(record.get("type",""))==kind and str(record.get("owner",""))==token,"%s at %s stands in state.ground owned by %s"%[kind,str(tile),token])

## Builds the missing road to one stop through real act calls, alternating the two road kinds.
func connect_stop(stop:String)->void:
	var tiles:=plan_to(stop)
	var already:=false
	for have in road_tiles():
		if near(have,stop):already=true
	expect(already or not tiles.is_empty(),"a buildable cardinal route exists to the %s stop"%stop)
	segments[stop]=tiles
	for tile in tiles:
		var kind:String=ROAD_KINDS[road_tiles().size()%2]
		if not build_road(tile,kind):return
	var linked:=false
	for have in road_tiles():
		if near(have,stop):linked=true
	expect(linked,"a road tile stands within range %d of the %s stop"%[RANGE,stop])

func build_full_route()->void:
	segments.clear()
	for stop in STOP_ORDER:connect_stop(stop)

## A route tile whose loss really splits the network (checked on the test-side model first).
func cut_tile()->Vector2i:
	for stop in ["dock","south","board"]:
		var tiles:Array=segments.get(stop,[])
		if tiles.size()>=3:
			var candidate:Vector2i=tiles[tiles.size()/2]
			if not model_complete(without(road_tiles(),candidate)):return candidate
	for tile in road_tiles():
		if not model_complete(without(road_tiles(),tile)):return tile
	return Vector2i(-1000,-1000)

func expect_broken(label:String)->void:
	var v:Dictionary=view()
	var ids:=ids_of(v)
	expect(bool(v.get("ready",false)),label+": the program is still ready")
	expect(not bool(v.get("complete",true)),label+": not complete")
	expect(ids.size()<STOP_ORDER.size(),label+": not every stop is connected (got %s)"%str(ids))
	expect(v.get(RP.PLAQUES,{}).is_empty(),label+": the disconnected road loses its plaques")

func expect_whole(label:String)->void:
	check_view(label,true,STOP_ORDER,true)

# ---------------------------------------------------------------- scenarios --

func contract_scenario()->void:
	expect(RP.STOPS is Dictionary,"ROAD_PROJECT.STOPS is a Dictionary")
	if RP.STOPS is Dictionary:
		expect((RP.STOPS as Dictionary).size()==4,"exactly four stops")
		for stop in STOP_CELLS:
			expect(RP.STOPS.has(stop) and RP.STOPS[stop].cell==STOP_CELLS[stop],"stop %s sits at %s"%[stop,str(STOP_CELLS[stop])])
	for kind in ROAD_KINDS:expect(World.BUILD.has(kind),"%s is a real build kind"%kind)

## World 1 stays alive, unlocked and empty of roads; world 2 proves the lock with a finished road.
func lock_scenario()->void:
	# World 2 first: board + bridge but NO picnic, with the whole road physically built while locked.
	world=make_world()
	check_view("fresh island",false,[],false)
	earn_board()
	check_view("board only",false,[],false)
	earn_bridge()
	expect(S.bridge_open(world.state) and world.state.picnic==false,"fixture: bridge open, picnic still missing")
	check_view("bridge open without picnic",false,[],false)
	build_full_route()
	expect(model_complete(road_tiles()),"fixture: the earned road is physically complete on the test-side model")
	var locked:Dictionary=view()
	expect(not bool(locked.get("ready",true)) and not bool(locked.get("complete",false)),"a finished road does not unlock a program whose picnic is missing: "+JSON.stringify(locked))
	check_no_mutation("locked inspection")
	earn_picnic()
	expect_whole("picnic arrives after the road stands (derived from physical evidence)")
	segments.clear()
	# World 1: board -> picnic -> bridge, one gate at a time.
	world=make_world()
	check_view("w1 fresh",false,[],false)
	earn_board()
	check_view("w1 board only",false,[],false)
	earn_picnic()
	expect(not S.bridge_open(world.state),"fixture: picnic done, bridge still closed")
	check_view("w1 picnic without bridge",false,[],false)
	earn_bridge()
	check_view("w1 picnic and bridge",true,[],false)
	check_no_mutation("w1 unlocked and empty")

func connection_scenario()->void:
	var connected:Array=[]
	segments.clear()
	for stop in STOP_ORDER:
		connect_stop(stop)
		connected.append(stop)
		check_view("connection %d (%s)"%[connected.size(),stop],true,connected,connected.size()==STOP_ORDER.size())
		check_no_mutation("after %s"%stop)
		if stop=="dock":reload_check("partial three-stop road")
	# One owner, both kinds, every tile real.
	var kinds:={}
	for tile in road_tiles():
		var record:Dictionary=world.state.ground[World.key(tile)]
		kinds[str(record.type)]=true
		expect(str(record.get("owner",""))==owner,"road tile %s belongs to the one builder"%str(tile))
	expect(kinds.has("path") and kinds.has("spring_pebble_path"),"the finished road mixes path and spring_pebble_path under one owner")
	expect(components(road_tiles()).size()==1,"the earned road is one cardinal-contiguous network")

func disconnect_scenario()->void:
	expect_whole("before disconnect")
	var cut:=cut_tile()
	if not expect(cut.x>-1000,"fixture: a real articulation tile exists in the earned route"):return
	var cut_key:=World.key(cut)
	var cut_kind:String=str(world.state.ground[cut_key].type)
	# 1. real removal through the dismantle action
	stand(cut)
	var removed:Dictionary=act("remove",cut)
	expect(bool(removed.ok) and not world.state.ground.has(cut_key),"real removal takes the road tile: "+str(removed.get("message","")))
	expect(components(road_tiles()).size()>=2,"fixture: the road is physically in two pieces")
	expect_broken("after removal")
	check_no_mutation("after removal")
	expect(build_road(cut,cut_kind),"the same tile is rebuilt through act")
	expect_whole("rebuilt after removal")
	# 2. SYNTHETIC prune: the record disappears without any act (as a load-time prune would do)
	var prune:=cut_tile()
	if expect(prune.x>-1000,"fixture: an articulation tile for the prune"):
		var prune_key:=World.key(prune)
		var prune_kind:String=str(world.state.ground[prune_key].type)
		world.state.ground.erase(prune_key)   # SYNTHETIC
		expect_broken("SYNTHETIC prune")
		expect(build_road(prune,prune_kind),"the pruned tile is rebuilt through act")
		expect_whole("rebuilt after prune")
	# 3. SYNTHETIC diagonal split: erase a corner so its two neighbours only touch diagonally
	var corner:=Vector2i(-1000,-1000)
	for tile in road_tiles():
		var open:Array[Vector2i]=[]
		for d in DIRS:
			if world.state.ground.has(World.key(tile+d)) and is_road(world.state.ground[World.key(tile+d)]):open.append(d)
		if open.size()==2 and open[0]+open[1]!=Vector2i.ZERO and not model_complete(without(road_tiles(),tile)) and model_complete(without(road_tiles(),tile),true):
			corner=tile
			break
	if expect(corner.x>-1000,"fixture: a corner whose loss is bridged only diagonally"):
		var corner_key:=World.key(corner)
		var corner_kind:String=str(world.state.ground[corner_key].type)
		world.state.ground.erase(corner_key)   # SYNTHETIC
		expect(model_complete(road_tiles(),true) and not model_complete(road_tiles(),false),"fixture: the remaining tiles touch only diagonally")
		expect_broken("SYNTHETIC diagonal split")
		expect(build_road(corner,corner_kind),"the corner is rebuilt through act")
		expect_whole("rebuilt after the diagonal split")

func blocker_scenario()->void:
	expect_whole("before blockers")
	var before_evidence:=evidence_of(world)
	var mid:=cut_tile()
	if not expect(mid.x>-1000,"fixture: an articulation tile for the blockers"):return
	var k:=World.key(mid)
	var kind:String=str(world.state.ground[k].type)
	# wall on the road tile
	stand(mid)
	var wall:Dictionary=act("build",mid,"wall")
	if expect(bool(wall.ok),"a wall is built on the road tile: "+str(wall.get("message",""))):
		expect(world.blocked(mid),"fixture: the walled tile is blocked")
		expect_broken("closed wall")
		expect(bool(act("remove",mid).ok) and str(world.state.ground.get(k,{}).get("type",""))==kind,"the wall is removed and the road tile underneath survives")
		expect_whole("wall removed")
	# closed door
	stand(mid)
	var door:Dictionary=act("build",mid,"door")
	if expect(bool(door.ok),"a door is built on the road tile: "+str(door.get("message",""))):
		expect(world.blocked(mid),"fixture: a closed door blocks")
		expect_broken("closed door")
		stand(mid)
		expect(bool(act("door",mid).ok) and not world.blocked(mid),"fixture: the real door action opens it (open door deliberately not asserted)")
		stand(mid)
		expect(bool(act("remove",mid).ok),"the door is removed")
		expect_whole("door removed")
	# private chest
	stand(mid)
	var chest:Dictionary=act("build",mid,"private_chest")
	if expect(bool(chest.ok),"a private chest is built on the road tile: "+str(chest.get("message",""))):
		if world.blocked(mid):
			expect_broken("private chest")
		else:
			note("private_chest is not solid in this build; the private-chest closure case is skipped")
		stand(mid)
		expect(bool(act("remove",mid).ok),"the private chest is removed")
		expect_whole("private chest removed")
	# closed edge wall between two road tiles
	var side:=-1
	for index in DIRS.size():
		var other:Vector2i=mid+DIRS[index]
		if world.state.ground.has(World.key(other)) and is_road(world.state.ground[World.key(other)]):side=index;break
	if expect(side>=0,"fixture: the articulation tile has a road neighbour"):
		stand(mid)
		var edge:Dictionary=act("build_edge",mid,"edge_wall|%d"%side)
		if bool(edge.ok):
			expect_broken("closed edge wall")
			stand(mid)
			expect(bool(act("remove_edge",mid,str(side)).ok),"the edge wall is removed")
			expect_whole("edge wall removed")
		else:
			note("edge wall fixture refused (%s); the edge-wall closure case is skipped"%str(edge.get("message","")))
	# roof: impossible on a path tile; a roofed wood floor is not a road tile
	stand(mid)
	var direct_roof:Dictionary=act("build",mid,"roof")
	expect(not bool(direct_roof.ok) and str(direct_roof.get("message","")).contains(ROOF_MSG) and not world.state.roofs.has(k),"a roof cannot be put on a path tile: "+str(direct_roof.get("message","")))
	expect_whole("roof refused")
	stand(mid)
	expect(bool(act("remove",mid).ok),"the road tile is dismantled to be replaced by a roofed floor")
	stand(mid)
	var floor_built:Dictionary=act("build",mid,"floor")
	stand(mid)
	var roof_built:Dictionary=act("build",mid,"roof")
	if expect(bool(floor_built.ok) and bool(roof_built.ok) and world.state.roofs.has(k),"a roofed wood floor stands where the road was: %s / %s"%[str(floor_built.get("message","")),str(roof_built.get("message",""))]):
		expect_broken("roofed floor in the gap")
		stand(mid)
		expect(bool(act("remove",mid).ok) and not world.state.roofs.has(k),"the roof is removed")
		stand(mid)
		expect(bool(act("remove",mid).ok) and not world.state.ground.has(k),"the floor is removed")
	# foreign owner in the chain
	expect(build_road(mid,"path",guest),"the guest lays one tile in the gap")
	expect_whole("the visitor's public paving closes the gap")
	stand(mid,guest)
	expect(bool(act("remove",mid,"",guest).ok) and not world.state.ground.has(k),"the guest dismantles their own tile")
	expect(build_road(mid,kind),"the owner restores the tile")
	expect_whole("owner restored")
	expect(evidence_of(world)==before_evidence,"after every blocker the physical road evidence is byte-identical to the start")
	check_no_mutation("after blockers")

func reload_check(label:String)->void:
	var live:Dictionary=view()
	var live_evidence:=evidence_of(world)
	expect(world.save(),label+": the world saves")
	var loaded:=World.new()
	if not expect(loaded.load_world(path) and not loaded.recovered_from_backup,label+": the world reloads from its primary save"):return
	expect(evidence_of(loaded)==live_evidence,label+": every road tile record is exactly equal after the reload")
	expect(loaded.state.board==true and loaded.state.picnic==true and S.bridge_open(loaded.state),label+": the earned unlock survives the reload")
	var before:=snapshot(loaded)
	var again:Dictionary=view_of(loaded)
	expect(JSON.stringify(again,"",true)==JSON.stringify(live,"",true),"%s: the reloaded view equals the live view (%s vs %s)"%[label,JSON.stringify(again),JSON.stringify(live)])
	expect(snapshot(loaded)==before,label+": inspecting the reloaded world mutates nothing")
	# derived, not latched: removing a physical tile in the reloaded copy changes the answer
	if bool(live.get("complete",false)):
		var cut:=cut_tile_of(loaded)
		if expect(cut.x>-1000,label+": an articulation tile exists in the reloaded road"):
			loaded.state.ground.erase(World.key(cut))   # SYNTHETIC
			var broken:Dictionary=view_of(loaded)
			expect(not bool(broken.get("complete",true)),label+": the reloaded view is derived from the road, not a stored flag")
	expect(JSON.stringify(view(),"",true)==JSON.stringify(live,"",true),label+": the live world was not touched by the reloaded copy")

func cut_tile_of(w:World)->Vector2i:
	var tiles:=road_tiles_of(w)
	for tile in tiles:
		if not model_complete(without(tiles,tile)):return tile
	return Vector2i(-1000,-1000)

func reload_scenario()->void:
	expect_whole("before the final reload")
	reload_check("complete road")
	world.switch_region(World.REGIONS.LANYANG)
	var before:=snapshot(world)
	expect(view().get("complete",false) and world._region==World.REGIONS.LANYANG and snapshot(world)==before,
		"Reading home roads from another region restores exactly the original region layers")
	world.switch_region(World.REGIONS.HOME)

func network_session(branch_name:String,token:String)->Session:
	var branch:=Node.new()
	branch.name=branch_name
	root.add_child(branch)
	set_multiplayer(MultiplayerAPI.create_default_interface(),branch.get_path())
	var session:=Session.new()
	branch.add_child(session)
	session.profile={"token":token}
	return session

func wait_network(predicate:Callable)->bool:
	var end:=Time.get_ticks_msec()+8000
	while not predicate.call() and Time.get_ticks_msec()<end:await process_frame
	return predicate.call()

func network_scenario()->void:
	var listener:=TCPServer.new()
	if not expect(listener.listen(0,"127.0.0.1")==OK,"Allocate a test network port"):return
	var port:=listener.get_local_port()
	listener.stop()
	var server:=network_session("RoadHost","road-project-host")
	var alpha:=network_session("RoadAlpha",owner)
	var beta:=network_session("RoadBeta",guest)
	var addr:="ws://127.0.0.1:%d"%port
	if expect(server.host(port,"望安道路",path,"road-test","127.0.0.1",true,"websocket")==OK and alpha.join(addr,port,"甲","road-test")==OK and beta.join(addr,port,"乙","road-test")==OK,"Two independent clients join a dedicated local road world"):
		if expect(await wait_network(func():return alpha.snapshot.get(RP.VIEW_KEY,{}).get("complete",false) and alpha.snapshot.get(RP.VIEW_KEY)==beta.snapshot.get(RP.VIEW_KEY)),"Both clients receive the same complete road and plaques"):
			var cut:=cut_tile_of(server.world)
			var actor:Dictionary=server.world.state.players[owner]
			actor.x=cut.x+0.5
			actor.y=cut.y+0.5
			alpha.perform("remove",cut)
			expect(await wait_network(func():
				var p:Dictionary=alpha.snapshot.get(RP.VIEW_KEY,{})
				return p.get("complete",true)==false and p.get(RP.PLAQUES,{}).is_empty() and p==beta.snapshot.get(RP.VIEW_KEY)),"A real network removal disconnects the project for both clients")
	for session:Session in [alpha,beta,server]:session.shutdown()

## SYNTHETIC: copies of one real built record placed at exact distances from each stop.
func synthetic_range_scenario()->void:
	var template:Dictionary={}
	for tile in road_tiles():
		template=world.state.ground[World.key(tile)].duplicate(true)
		break
	if not expect(not template.is_empty(),"fixture: a real built road record to copy"):return
	for tile in road_tiles():world.state.ground.erase(World.key(tile))   # SYNTHETIC
	check_view("emptied",true,[],false)
	for stop in STOP_ORDER:
		var anchor:Vector2i=STOP_CELLS[stop]
		for probe in [[Vector2i(3,0),true],[Vector2i(2,1),true],[Vector2i(0,-3),true],[Vector2i(4,0),false],[Vector2i(2,2),false],[Vector2i(0,4),false]]:
			var tile:Vector2i=anchor+probe[0]
			var k:=World.key(tile)
			world.state.ground[k]=template.duplicate(true)   # SYNTHETIC
			check_view("SYNTHETIC %s tile at %s (range %d)"%[stop,str(probe[0]),absi(probe[0].x)+absi(probe[0].y)],true,[stop] if probe[1] else [],false)
			world.state.ground.erase(k)
	# exact split: two groups one empty cell apart never join, a cardinal join does
	var left:Vector2i=STOP_CELLS["grove"]+Vector2i(3,0)
	var gap:=left+Vector2i(1,0)
	world.state.ground[World.key(left)]=template.duplicate(true)   # SYNTHETIC
	world.state.ground[World.key(left+Vector2i(2,0))]=template.duplicate(true)   # SYNTHETIC
	expect(components(road_tiles()).size()==2,"fixture: two groups separated by exactly one empty cell")
	world.state.ground[World.key(gap)]=template.duplicate(true)   # SYNTHETIC
	expect(components(road_tiles()).size()==1,"fixture: filling the gap joins them cardinally")
	check_view("SYNTHETIC joined pair near grove",true,["grove"],false)

func finish()->void:
	for suffix in ["",".bak",".tmp",".staged",".writer-lock",".corrupt"]:
		if FileAccess.file_exists(path+suffix):DirAccess.remove_absolute(path+suffix)
	print("ROAD_PROJECT_TESTS checks=%d failures=%d"%[checks,failures])
	quit(int(failures>0))

func run()->void:
	path="user://road-project-%d.json"%Time.get_ticks_usec()
	contract_scenario()
	lock_scenario()
	connection_scenario()
	disconnect_scenario()
	blocker_scenario()
	reload_scenario()
	await network_scenario()
	synthetic_range_scenario()
	finish()
