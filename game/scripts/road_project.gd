extends RefCounted
## Chapter 21: optional late-game connected public road. Pure derived view: nothing is saved, paid or granted.
## The road is whatever the world already holds: "path" / "spring_pebble_path" ground tiles that people can
## openly walk, joined edge to edge. Four established sites count as connected when that road passes near them.

const KEY:="road_project"
const VIEW_KEY:="road_project"
const ROUTE_PREFIX:="road_project:"
const PLAQUES:="plaques"
const STATION_REACH:=3
const ROAD_KINDS:=["path","spring_pebble_path"]
## Ordered; "board" is the tie-break favourite.
const STOPS:={
	"grove":{"cell":Vector2i(27,23),"name":"西北資源林"},
	"board":{"cell":Vector2i(40,30),"name":"渡口公告板"},
	"dock":{"cell":Vector2i(53,30),"name":"棧橋"},
	"south":{"cell":Vector2i(45,44),"name":"南岸步道"},
}
const _DIRS:=[Vector2i.RIGHT,Vector2i.DOWN,Vector2i.LEFT,Vector2i.UP]

static func locked_view() -> Dictionary:
	return {"ready":false}

## `world` is the World node, with HOME layers swapped in (read-only use).
static func view(world:Object) -> Dictionary:
	var state:Dictionary=world.state
	if world._region!="home" or state.get("picnic",false)!=true or not world.STONE_WORKSHOP.bridge_open(state):
		return locked_view()
	var result:={"ready":true,"connected":[] as Array[String],"complete":false,"stops":STOPS.size(),"road_tiles":0,PLAQUES:{}}
	var roads:=_road_cells(world,state)
	result.road_tiles=roads.size()
	if roads.is_empty():return result
	# Components over openly walkable road cells, scanned in sorted order so ties never depend on dict order.
	var order:Array[Vector2i]=[]
	order.assign(roads.keys())
	order.sort_custom(func(a:Vector2i,b:Vector2i)->bool:return a.y<b.y or (a.y==b.y and a.x<b.x))
	var component:Dictionary={}
	var sizes:Array[int]=[]
	var edges:Dictionary=state.get("edges",{})
	for origin:Vector2i in order:
		if component.has(origin):continue
		var id:=sizes.size()
		var queue:Array[Vector2i]=[origin]
		component[origin]=id
		var head:=0
		while head<queue.size():
			var at:=queue[head]
			head+=1
			for step:Vector2i in _DIRS:
				var next:=at+step
				if not roads.has(next) or component.has(next):continue
				if not edges.is_empty() and world.EDGE_FOOT_SWEEP.blocks_axis(Vector2(at)+Vector2(0.5,0.5),Vector2(next)+Vector2(0.5,0.5),edges,world.SIZE,world.INDUSTRY.FOOT_BOX):continue
				component[next]=id
				queue.append(next)
		sizes.append(queue.size())
	# Which stops each component reaches.
	var reached:Array[Dictionary]=[]
	for _i in sizes.size():reached.append({})
	for stop_id:String in STOPS:
		var cell:Vector2i=STOPS[stop_id].cell
		for dy in range(-STATION_REACH,STATION_REACH+1):
			var span:=STATION_REACH-absi(dy)
			for dx in range(-span,span+1):
				var near:=cell+Vector2i(dx,dy)
				if not component.has(near):continue
				var entry:Dictionary=reached[component[near]]
				var previous:Vector2i=entry.get(stop_id,cell+Vector2i(60,60))
				var delta:=previous-cell
				if absi(dx)+absi(dy)<absi(delta.x)+absi(delta.y):entry[stop_id]=near
	var best:=-1
	var best_score:=-1
	for id in sizes.size():
		var stops:Dictionary=reached[id]
		if stops.is_empty():continue
		# Prefer more stops, then the board, then a larger path network.
		var score:=stops.size()*1000000+(100000 if stops.has("board") else 0)+mini(sizes[id],99999)
		if score>best_score:
			best_score=score
			best=id
	if best<0:return result
	var connected:Array[String]=[]
	for stop_id:String in STOPS:
		if reached[best].has(stop_id):connected.append(stop_id)
	result.connected=connected
	result.complete=connected.size()==STOPS.size()
	if result.complete:
		for stop_id:String in STOPS:
			var cell:Vector2i=reached[best][stop_id]
			result[PLAQUES]["%d,%d"%[cell.x,cell.y]]=stop_id
	return result

## Open, public, roofless road tiles standing on real ground; keyed by cell.
static func _road_cells(world:Object,state:Dictionary) -> Dictionary:
	var roads:Dictionary={}
	var ground:Dictionary=state.get("ground",{})
	if ground.is_empty():return roads
	var roofs:Dictionary=state.get("roofs",{})
	for tile:Variant in ground:
		var piece:Variant=ground[tile]
		if not piece is Dictionary or piece.get("type","") not in ROAD_KINDS or piece.get("owner_visit",false)==true:continue
		if roofs.has(tile):continue
		var parts:PackedStringArray=str(tile).split(",")
		if parts.size()!=2:continue
		var cell:=Vector2i(int(parts[0]),int(parts[1]))
		if world.is_land(cell) and world.can_stand(Vector2(cell)+Vector2(0.5,0.5)):roads[cell]=true
	return roads
