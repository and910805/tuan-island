extends SceneTree
## Headless: 三義・水美木雕街 daily route (data model, transit listing, server round trip, save/load,
## collision, protected street, travel copy and the Taiwan map marker). Rules for 三義木紋工坊日 live in a
## separate module and are not exercised here. Saves go to TEMP only.
const World=preload("res://scripts/world.gd")
const Transit=preload("res://scripts/transit.gd")
const Regions=preload("res://scripts/regions.gd")
const Street=preload("res://scripts/sanyi_workshop.gd")
const Art=preload("res://scripts/sanyi_workshop_art.gd")
const Nanliao=preload("res://scripts/nanliao_harbor.gd")
const TravelUI=preload("res://scripts/travel_ui.gd")
const Schema=preload("res://scripts/save_schema.gd")
const BANNED:=["班次","時刻","票價","航班","分鐘","小時","業者","直達","步行"]
var checks:=0
var failed:=0
var temp_files:Array[String]=[]

func expect(ok:bool,label:String)->void:
	checks+=1
	if not ok:
		failed+=1
		push_error("FAIL: "+label)

func has_region(options:Array,region:String)->bool:
	for o in options:
		if o.region==region:return true
	return false

func near(world:World,token:String,cell:Vector2i)->void:
	world.state.players[token].x=cell.x+0.5
	world.state.players[token].y=cell.y+0.5

func reachable_from(start:Vector2i)->Dictionary:
	var seen:={start:true}
	var queue:=[start]
	while not queue.is_empty():
		var cur:Vector2i=queue.pop_front()
		for d in [Vector2i(1,0),Vector2i(-1,0),Vector2i(0,1),Vector2i(0,-1)]:
			var nxt:Vector2i=cur+d
			if not seen.has(nxt) and not Street.blocked(nxt):
				seen[nxt]=true
				queue.append(nxt)
	return seen

func _initialize()->void:
	run.call_deferred()

func run()->void:
	var book:={"visited":{"home":true,"yingge":true,"nanliao":true},"legacy_pass":false}
	var region:String=Street.REGION
	# --- registration ---
	expect(region=="sanyi" and Transit.SANYI_REGION==region,"finite region id sanyi")
	expect(Street.REGION_NAME=="三義・水美木雕街" and Transit.STATIONS[region].name==Street.REGION_NAME,"station name")
	expect(Transit.ROUTE.has(region) and Transit.STATIONS.has(region) and Transit.CONNECTIONS.get(region)==[Nanliao.REGION],"route, station and connection registered")
	expect(Transit.CONNECTIONS[Nanliao.REGION].has(region),"nanliao connects back")
	expect(Regions.ALL.has(region) and Regions.ALL.count(region)==1,"Regions.ALL lists sanyi once")
	expect(Transit.SANYI_LONLAT.x>Transit.YUANLI_LONLAT.x and Transit.SANYI_LONLAT.y<Transit.XINPU_LONLAT.y,"east of Yuanli, south of Hsinchu (simplified point)")
	var bus:Dictionary=Transit.points(region)[Street.STATION_ID]
	expect(bus.cell==Street.STATION and bus.mode==Transit.SANYI_MODE and bus.links==[Nanliao.REGION],"sanyi bus point only links nanliao")
	expect(Transit.points(Nanliao.REGION)["bus"].links.has(region),"nanliao bus links sanyi")
	expect(Regions.exit_cell(region)==Street.STATION and Regions.spawn(region)==Street.ARRIVAL,"exit and spawn follow the station")
	expect(Regions.label(region)==Street.REGION_NAME and Regions.arrival_notice(region).contains(Street.REGION_NAME),"region label")
	# --- listing (pure) ---
	var open_nan:=Transit.options(Nanliao.REGION,book,true,"bus",true)
	expect(has_region(open_nan,region),"nanliao -> sanyi when the Yuanli unlock (tea_open) is on")
	expect(has_region(open_nan,Transit.YUANLI_REGION) and has_region(open_nan,Transit.XINPU_REGION),"yuanli and xinpu still listed")
	for o in open_nan:
		if o.region==region:expect(o.mode==Transit.SANYI_MODE and o.arrival==Street.ARRIVAL and o.direct and o.via.is_empty(),"sanyi option mode/arrival")
	expect(not has_region(Transit.options(Nanliao.REGION,book,true,"bus",false),region),"hidden without tea_open")
	expect(Transit.options(Nanliao.REGION,book,false,"bus",true).is_empty(),"nothing before the picnic")
	var back:=Transit.options(region,book,true,Street.STATION_ID,true,true,true,true,true)
	expect(back.size()==1 and back[0].region==Nanliao.REGION and back[0].mode==Transit.SANYI_MODE,"sanyi only back to nanliao")
	expect(Transit.options(region,book,true,Street.STATION_ID,false).size()==1,"return needs no tea_open")
	expect(Transit.intermediate(Nanliao.REGION,region).is_empty(),"direct leg")
	var leaks:=0
	for station in Transit.ROUTE:
		if station==region or station==Nanliao.REGION:continue
		for id in Transit.points(station):
			if has_region(Transit.options(station,{"visited":{"home":true,"yingge":true,region:true}},true,id,true,true,true,true,true),region):leaks+=1
	expect(leaks==0,"no other station lists sanyi (leaks=%d)"%leaks)
	# --- layout / collision (pure) ---
	expect(Regions.land(Street.STATION,region) and Regions.land(Vector2i(Street.ARRIVAL.floor()),region),"station and arrival on land")
	expect(Transit.point_at(region,Vector2i(Street.ARRIVAL.floor())).is_empty() and Vector2i(Street.ARRIVAL.floor()).distance_squared_to(Street.STATION)==1,"arrival one tile from the sign")
	expect(not Regions.water(Vector2i(20,29),region) and Regions.protected(Vector2i(20,29),region) and Regions.resource(Vector2i(20,29),region)=="","street is protected, dry, no resources")
	for building:Rect2i in Street.BUILDINGS:
		var solid:=true
		for y in range(building.position.y,building.end.y):
			for x in range(building.position.x,building.end.x):
				solid=solid and Street.blocked(Vector2i(x,y)) and not Regions.land(Vector2i(x,y),region)
		expect(solid,"building %s is solid"%str(building))
	for site:String in Street.SITE_ORDER:
		expect(Street.blocked(Street.SITES[site]),"landmark %s is solid"%site)
		expect(Street.paved(Street.SITES[site]) and Street.paved(Street.approach(site)),"landmark %s stands on paving with a paved approach"%site)
	for cell:Vector2i in Street.PROPS:
		expect(Street.tile(cell)=="grass" and Street.blocked(cell),"prop %s is solid and off the paving"%str(cell))
	for x in range(Street.STREET.position.x,Street.STREET.end.x):
		for y in range(Street.STREET.position.y,Street.STREET.end.y):
			expect(not Street.blocked(Vector2i(x,y)),"main street open at %d,%d"%[x,y])
	var seen:=reachable_from(Vector2i(Street.ARRIVAL.floor()))
	for site:String in Street.SITE_ORDER:
		var spot:Vector2i=Street.approach(site)
		expect(seen.has(spot) and (Vector2(spot)+Vector2(0.5,0.5)).distance_to(Vector2(Street.SITES[site])+Vector2(0.5,0.5))<=Street.REACH,"paved path reaches %s"%site)
	expect(seen.has(Street.STATION),"paved path reaches the return station")
	for a:String in Street.SITE_ORDER:
		expect(Vector2(Street.SITES[a]).distance_to(Vector2(Street.STATION))>3.2+Street.REACH,"%s prompt never competes with the bus stop"%a)
		for b:String in Street.SITE_ORDER:
			if a<b:expect(Vector2(Street.SITES[a]).distance_to(Vector2(Street.SITES[b]))>2.0*Street.REACH,"%s and %s prompts never overlap"%[a,b])
	# --- art contract ---
	expect(Art.tile_color("street")!=Art.tile_color("grass") and Art.tile_color("building")!=Art.tile_color("plaza"),"map colours separate paving, grass and buildings")
	expect(ResourceLoader.exists(Art.TERRAIN_PATH) and ResourceLoader.exists(Art.PROPS_PATH) and ResourceLoader.exists(Art.BUILDINGS_PATH) and ResourceLoader.exists(Art.TABLE_PATH),"street furniture reuses shipped rasters")
	expect(Art.BUILDING_KINDS.size()==Street.BUILDINGS.size(),"every footprint has a building sprite")
	# --- travel copy ---
	for key in ["sanyi","nanliao>sanyi","sanyi>nanliao"]:
		var text:=str(TravelUI.NOTES.get(key,TravelUI.ROUTE_NOTES.get(key,"")))
		expect(not text.is_empty(),"travel note %s"%key)
		for word in BANNED:expect(not text.contains(word),"no 「%s」 in %s"%[word,key])
	expect(TravelUI.note(Nanliao.REGION,region,Transit.SANYI_MODE).contains("縮短"),"outbound ticket says the trip is shortened")
	expect(TravelUI.arrival_art(Transit.SANYI_MODE)==preload("res://scripts/transit_art.gd").icon("bus"),"bus art on the ticket")
	# --- Taiwan map marker ---
	var map=preload("res://scripts/taiwan_map.gd").new()
	root.add_child(map)
	map.set_meta("flower_open",true)
	map.set_meta("travel_book",{"visited":{"home":true,"yingge":true,"maokong":true,"ruifang":true,"tianwei":true,"xinshe":true,"nanliao":true,"xinpu":true,"yuanli":true,region:true}})
	for here:String in ["home","nanliao",region,"xinpu"]:
		map.set_meta("current_region",here)
		var marker:Dictionary=map.sanyi_marker()
		if not expect_marker(not marker.is_empty(),"marker shown from "+here):continue
		expect(bool(marker.current)==(here==region),"current flag from "+here)
		var rects:Dictionary=map.layout_rects()
		var tag:Rect2=rects.get("sanyi",Rect2())
		expect(Rect2(Vector2.ZERO,map.custom_minimum_size).encloses(tag),"sanyi label inside the map from "+here)
		for other in ["yuanli","nanliao","xinshe","xinpu","lanyang","鶯歌","貓空","dadaocheng","lukang","tianwei","jiaoxi","jinguashi"]:
			if rects.has(other):expect(not tag.intersects(rects[other]),"sanyi label clears %s from %s %s vs %s"%[other,here,str(tag),str(rects[other])])
	map.set_meta("current_region",Transit.YUANLI_REGION)
	expect(map.sanyi_marker().is_empty(),"marker hidden while standing in Yuanli")
	map.set_meta("travel_book",{"visited":{"home":true}})
	map.set_meta("current_region","home")
	expect(map.sanyi_marker().is_empty(),"marker hidden before Nanliao")
	map.queue_free()
	server_round_trip()
	for file in temp_files:
		for suffix in ["",".bak",".tmp",".bak.staged",".writer-lock"]:
			if FileAccess.file_exists(file+suffix):DirAccess.remove_absolute(file+suffix)
	print("SANYI_ROUTE checks=%d failures=%d"%[checks,failed])
	quit(1 if failed>0 else 0)

func expect_marker(ok:bool,label:String)->bool:
	expect(ok,label)
	return ok

func server_round_trip()->void:
	var path:=OS.get_environment("TEMP").path_join("sanyi-route-%s.json"%Crypto.new().generate_random_bytes(8).hex_encode())
	temp_files.append(path)
	var world:=World.new()
	world.save_path=path
	world.add_player("alpha","Alpha")
	var person:Dictionary=world.state.players.alpha
	for stop in ["yingge",Nanliao.REGION]:person.travel_book.visited[stop]=true
	person.region=Nanliao.REGION
	near(world,"alpha",Nanliao.STATION)
	expect(world.state.regions.get(Street.REGION)==Regions.fresh(),"a new world carries an empty sanyi layer")
	# Locked: no picnic / no tea unlock.
	expect(not world.act("alpha","s-locked","transit",Nanliao.STATION,Street.REGION).ok,"server refuses before the picnic")
	world.state.picnic=true
	world.state.board=true
	expect(not world.act("alpha","s-no-tea","transit",Nanliao.STATION,Street.REGION).ok,"server refuses without the Yuanli unlock")
	world.state.chapter_one.shipped=true
	world.state.chapter_one.watered=true
	expect(Transit.tea_unlocked(world.state),"fixture: tea route open")
	expect(has_region(Transit.route_options(world.state,"alpha","bus"),Street.REGION),"server lists sanyi at the Nanliao stop")
	world.state.players.alpha.x=Nanliao.STATION.x+6.5
	expect(not world.act("alpha","s-far","transit",Nanliao.STATION,Street.REGION).ok,"server refuses from afar")
	near(world,"alpha",Nanliao.STATION)
	# No festival is active at this time; the daily street is still reachable.
	var outcome:Dictionary=world.act("alpha","s-go","transit",Nanliao.STATION,Street.REGION)
	expect(outcome.ok,"server sanctions Nanliao -> Sanyi: "+str(outcome.get("message","")))
	person=world.state.players.alpha
	expect(person.region==Street.REGION and Vector2(person.x,person.y)==Street.ARRIVAL,"lands at the street arrival")
	expect(person.travel_book.visited.get(Street.REGION,false)==true,"travel book remembers sanyi")
	var epoch:int=person.travel_epoch
	expect(world.act("alpha","s-go","transit",Nanliao.STATION,Street.REGION).ok and world.state.players.alpha.travel_epoch==epoch,"duplicate receipt does not replay")
	# Collision through World (the real server chain).
	world.switch_region(Street.REGION)
	expect(world.blocked(Vector2i(33,22)) and world.blocked(Street.SITES.workshop) and world.blocked(Street.SITES.rack) and world.blocked(Vector2i(39,22)),"workshop, landmarks and props collide")
	expect(not world.blocked(Vector2i(30,29)) and world.can_stand(Street.ARRIVAL) and world.can_stand(Vector2(33.5,27.5)),"street and forecourt are walkable")
	expect(not world.can_stand(Vector2(11.5,29.5)),"edge of the street map is closed")
	world.switch_region(World.REGIONS.HOME)
	near(world,"alpha",Vector2i(20,29))
	expect(not world.act("alpha","s-hoe","hoe",Vector2i(20,29),"").ok,"visitors cannot till the street")
	expect(not world.act("alpha","s-build","build",Vector2i(20,31),"floor").ok,"visitors cannot build on the street")
	near(world,"alpha",Street.STATION)
	expect(not world.act("alpha","s-skip","transit",Street.STATION,"yingge").ok and world.player_region("alpha")==Street.REGION,"sanyi stop cannot skip to Yingge")
	# Save / load while standing on the street.
	near(world,"alpha",Vector2i(30,29))
	world.switch_region(World.REGIONS.HOME)
	expect(world.save(),"save while visiting sanyi: "+world.save_error)
	var loaded:=World.new()
	expect(loaded.load_world(path),"reload validates")
	expect(loaded.player_region("alpha")==Street.REGION and loaded.state.players.alpha.travel_book.visited.has(Street.REGION),"reload keeps the street and the travel book")
	expect(loaded.state.regions.get(Street.REGION)==Regions.fresh(),"street layer stays untouched")
	# Legacy save without the new layer migrates.
	var legacy:Dictionary=loaded.state.duplicate(true)
	legacy.regions.erase(Street.REGION)
	legacy.players.alpha.region=Nanliao.REGION
	legacy.players.alpha.x=Nanliao.ARRIVAL.x
	legacy.players.alpha.y=Nanliao.ARRIVAL.y
	legacy.players.alpha.travel_book.visited.erase(Street.REGION)
	expect(Schema.validate(legacy,World.CROPS,World.BUILD,World.RECIPES,World.SIZE,World.TREE_TIME) and legacy.regions.get(Street.REGION)==Regions.fresh(),"older room gains an untouched sanyi layer")
	var bad:Dictionary=loaded.state.duplicate(true)
	bad.players.alpha.x=33.5
	bad.players.alpha.y=22.5
	expect(not Schema.validate(bad,World.CROPS,World.BUILD,World.RECIPES,World.SIZE,World.TREE_TIME),"a save standing inside the workshop is rejected")
	# Return trip.
	near(loaded,"alpha",Street.STATION)
	var home_trip:Dictionary=loaded.act("alpha","s-back","transit",Street.STATION,Nanliao.REGION)
	expect(home_trip.ok,"server sanctions Sanyi -> Nanliao: "+str(home_trip.get("message","")))
	expect(loaded.player_region("alpha")==Nanliao.REGION and Vector2(loaded.state.players.alpha.x,loaded.state.players.alpha.y)==Transit.arrival(Street.REGION,Nanliao.REGION),"return lands at the Nanliao stop")
	var again:=World.new()
	expect(again.load_world(path) and again.player_region("alpha")==Nanliao.REGION,"return trip persisted")
