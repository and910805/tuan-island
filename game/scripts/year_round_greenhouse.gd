extends RefCounted
## Live public display, derived from planted rooms on the HOME map.

const Glass=preload("res://scripts/greenhouse_glass.gd")
const VIEW_KEY:="year_round_greenhouse"
const CROP_FOR:={"spring":"bluebell","summer":"tomato","autumn":"pumpkin","winter":"cabbage"}
const BOUNDARY:=["wall","window","door"]

static func view(world:Object)->Dictionary:
	var state:Dictionary=world.state
	if world._region!="home" or not state.get("picnic",false) or not world.STONE_WORKSHOP.bridge_open(state):
		return {"ready":false}
	var result:Dictionary={"ready":true,"planted":[],"grown":[],"complete":false,"marker":""}
	var roofs:Dictionary=state.get("roofs",{})
	var crops:Dictionary=state.get("crops",{})
	var ground:Dictionary=state.get("ground",{})
	if crops.is_empty() or roofs.is_empty():return result
	var species:=CROP_FOR.values()
	var seeds:Array[String]=[]
	for key:String in crops:
		if species.has(crops[key].get("kind","")) and Glass.is_glass(roofs.get(key,{}).get("type","")):
			seeds.append(key)
	seeds.sort()
	var visited:Dictionary={}
	var best:=-1
	for seed:String in seeds:
		if visited.has(seed):continue
		var room:=_interior(world,seed,visited)
		var modern:=""
		var planted:Dictionary={}
		var grown:Dictionary={}
		var shared:=true
		for tile:String in room:
			if ground.get(tile,{}).get("owner_visit",false):
				shared=false
				break
			if roofs[tile].type==Glass.XINGHE_ROOF and (modern.is_empty() or tile<modern):modern=tile
			var crop:Dictionary=crops.get(tile,{})
			var kind:String=crop.get("kind","")
			if not species.has(kind):continue
			planted[kind]=true
			if float(crop.get("growth",0.0))>=float(world.CROPS[kind].time):grown[kind]=true
		if not shared or modern.is_empty() or not world.greenhouse_covers(modern):continue
		var score:=grown.size()*5+planted.size()
		if score<=best:continue
		best=score
		result.planted=[]
		result.grown=[]
		for season:String in CROP_FOR:
			var kind:String=CROP_FOR[season]
			if planted.has(kind):result.planted.append(season)
			if grown.has(kind):result.grown.append(season)
		result.complete=grown.size()==CROP_FOR.size()
		result.marker=modern if result.complete else ""
	return result

static func _interior(world:Object,seed:String,visited:Dictionary)->Array[String]:
	var roofs:Dictionary=world.state.get("roofs",{})
	var objects:Dictionary=world.state.get("objects",{})
	if objects.get(seed,{}).get("type","") in BOUNDARY:
		visited[seed]=true
		return []
	var queue:Array[String]=[seed]
	var head:=0
	visited[seed]=true
	while head<queue.size():
		var tile:Vector2i=world.cell(queue[head])
		head+=1
		for step:Vector2i in Glass.DIRS:
			var next:String=world.key(tile+step)
			if visited.has(next) or not Glass.is_glass(roofs.get(next,{}).get("type","")):
				continue
			if objects.get(next,{}).get("type","") in BOUNDARY:
				continue
			visited[next]=true
			queue.append(next)
	return queue
