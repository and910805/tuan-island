extends SceneTree
const Transit=preload("res://scripts/transit.gd")
const Regions=preload("res://scripts/regions.gd")
const Day=preload("res://scripts/magong_fireworks.gd")
const Art=preload("res://scripts/magong_fireworks_art.gd")
const TravelUI=preload("res://scripts/travel_ui.gd")
const Map=preload("res://scripts/taiwan_map.gd")
const Items=preload("res://scripts/inventory_item_art.gd")
var checks:=0
var failed:=0

func expect(ok:bool,label:String)->void:
	checks+=1
	if not ok:
		failed+=1
		print("FAIL: ",label)

func has_region(options:Array,region:String)->bool:
	for o in options:
		if o.region==region:return true
	return false

func reach_from_arrival()->Dictionary:
	var start:=Vector2i(floori(Day.ARRIVAL.x),floori(Day.ARRIVAL.y))
	var seen:={start:true}
	var queue:=[start]
	while not queue.is_empty():
		var cur:Vector2i=queue.pop_front()
		for d in [Vector2i(1,0),Vector2i(-1,0),Vector2i(0,1),Vector2i(0,-1)]:
			var nxt:Vector2i=cur+d
			if not seen.has(nxt) and Regions.land(nxt,Day.REGION):
				seen[nxt]=true
				queue.append(nxt)
	return seen

func nearest(seen:Dictionary,cell:Vector2i)->float:
	var best:=999.0
	for c in seen:
		best=minf(best,(Vector2(c)+Vector2(0.5,0.5)).distance_to(Vector2(cell)+Vector2(0.5,0.5)))
	return best

func stamp(y:int,d:int,m:int)->int:
	return ((y-1)*56+d)*1440+m

func diff_pixels(a:Image,b:Image)->int:
	var diff:=0
	for y in mini(a.get_height(),b.get_height()):
		for x in mini(a.get_width(),b.get_width()):
			if a.get_pixel(x,y)!=b.get_pixel(x,y):diff+=1
	return diff

func _initialize()->void:
	var book:={"visited":{"home":true}}
	var home:String="home"
	# --- routing ---
	expect(Transit.MAGONG_REGION==Day.REGION and Day.REGION=="magong","region constant")
	expect(Transit.ROUTE.has(Transit.MAGONG_REGION) and Transit.STATIONS.has(Transit.MAGONG_REGION),"route and station registered")
	var station:Dictionary=Transit.STATIONS[Transit.MAGONG_REGION]
	expect(station.name==Day.REGION_NAME and station.cell==Day.STATION and station.arrival==Day.ARRIVAL and station.size==Day.GRID_SIZE,"station entry")
	expect(Transit.MAGONG_MODE=="澎湖島間交通船" and Transit.MAGONG_ROUTE_NOTE=="望安北上馬公，航程縮短","mode and honest note")
	expect(Transit.MAGONG_LONLAT.is_equal_approx(Vector2(119.57,23.57)),"lonlat")
	var ferry:Dictionary=Transit.points(Transit.MAGONG_REGION)["ferry"]
	expect(ferry.cell==Day.STATION and ferry.mode==Transit.MAGONG_MODE and ferry.label=="馬公港邊渡船站" and ferry.links==[home],"magong ferry point")
	# home -> magong: only `unlocked` (picnic); never boat_ready / calendar / clock.
	for boat_ready in [false,true]:
		for tea in [false,true]:
			for salt in [false,true]:
				var out:=Transit.options(home,book,true,"ferry",tea,false,salt,false,boat_ready)
				expect(has_region(out,Transit.MAGONG_REGION),"home -> magong (boat=%s tea=%s salt=%s)"%[boat_ready,tea,salt])
				for o in out:
					if o.region==Transit.MAGONG_REGION:expect(o.mode==Transit.MAGONG_MODE and o.arrival==Day.ARRIVAL and o.direct and o.via.is_empty(),"magong option mode/arrival")
	expect(not has_region(Transit.options(home,book,false,"ferry",true,true,true,true,true),Transit.MAGONG_REGION),"locked (no picnic) hides magong")
	# route_options with a real state shape: any clock, including 22:30 and closed days.
	var token:="tok"
	var times:=[0,15120,22200,23999,24000,24180,24360,24390,25020,25680,25800,26640,104700,104850]
	for t in times:
		var state:={"picnic":true,"time":float(t),"players":{token:{"region":home,"travel_book":book}}}
		var routed:=Transit.route_options(state,token,"ferry")
		expect(has_region(routed,Transit.MAGONG_REGION),"route_options at stamp %d lists magong"%t)
		var closed:={"picnic":false,"time":float(t),"players":{token:{"region":home,"travel_book":book}}}
		expect(not has_region(Transit.route_options(closed,token,"ferry"),Transit.MAGONG_REGION),"no picnic at stamp %d hides magong"%t)
	expect(stamp(1,16,19*60)==24180,"stamp helper sanity")
	# magong -> home only.
	var mbook:={"visited":{"home":true,"magong":true}}
	for unlocked in [true,false]:
		var back:=Transit.options(Transit.MAGONG_REGION,mbook,unlocked,"ferry",true,true,true,true,true)
		if unlocked:expect(back.size()==1 and back[0].region==home and back[0].mode==Transit.MAGONG_MODE and back[0].direct,"magong only back to home")
		else:expect(back.is_empty(),"locked transit lists nothing")
	expect(Transit.options(Transit.MAGONG_REGION,book,true,"ferry").size()==1,"magong back option needs no other unlock")
	expect(Transit.intermediate(home,Transit.MAGONG_REGION).is_empty(),"direct, no intermediate stops")
	# nothing else lists magong; magong lists nothing else
	var leaks:=0
	var everywhere:={"visited":{"home":true,"yingge":true,"magong":true,"jibei":true,"maokong":true,"beimen":true}}
	for st in Transit.ROUTE:
		if st==Transit.MAGONG_REGION:continue
		for id in Transit.points(st):
			var listing:=Transit.options(st,everywhere,true,id,true,true,true,true,true)
			if st!=home and has_region(listing,Transit.MAGONG_REGION):leaks+=1
			if st==home and id!="ferry" and has_region(listing,Transit.MAGONG_REGION):leaks+=1
	expect(leaks==0,"no other station lists magong (leaks=%d)"%leaks)
	expect(not has_region(Transit.options(Transit.JIBEI_STOP,everywhere,true,"harbor",true,true,true,true,true),Transit.MAGONG_REGION),"jibei does not list magong")
	expect(not has_region(Transit.options(Transit.MAGONG_REGION,everywhere,true,"ferry",true,true,true,true,true),Transit.JIBEI_STOP),"magong does not list jibei")
	expect(has_region(Transit.options(home,book,true,"ferry",false,false,false,false,true),Transit.JIBEI_STOP),"jibei still reachable from home")
	expect(Transit.valid({"visited":{"home":true,"magong":true},"legacy_pass":false}),"travel book valid with magong")
	expect(not Transit.valid({"visited":{"home":true,"magong_x":true},"legacy_pass":false}),"travel book still rejects unknown station")
	# --- region land ---
	expect(Regions.ALL.has(Transit.MAGONG_REGION),"regions ALL")
	expect(Regions.protected(Vector2i(30,30),Day.REGION) and Regions.protected(Vector2i(45,41),Day.REGION) and Regions.protected(Vector2i(5,5),Day.REGION),"region protected everywhere")
	expect(not Regions.water(Vector2i(30,42),Day.REGION) and Regions.resource(Vector2i(30,30),Day.REGION)=="","water false, no resources")
	expect(not Regions.land(Vector2i(9,30),Day.REGION) and not Regions.land(Vector2i(70,30),Day.REGION) and not Regions.land(Vector2i(30,9),Day.REGION) and not Regions.land(Vector2i(30,50),Day.REGION),"outside bounds not land")
	var bay_walk:=0
	var bay_total:=0
	for y in range(Day.BAY.position.y,Day.BAY.end.y):
		for x in range(Day.BAY.position.x,Day.BAY.end.x):
			var c:=Vector2i(x,y)
			var in_pier:=false
			for pier:Rect2i in Day.PIERS:
				if pier.has_point(c):in_pier=true
			if in_pier:
				expect(Regions.land(c,Day.REGION),"pier walkable %d,%d"%[x,y])
			else:
				bay_total+=1
				if Regions.land(c,Day.REGION):bay_walk+=1
	expect(bay_total>300 and bay_walk==0,"bay water not walkable (walkable bay cells=%d of %d)"%[bay_walk,bay_total])
	for y in range(Day.BOAT.position.y,Day.BOAT.end.y):
		for x in range(Day.BOAT.position.x,Day.BOAT.end.x):expect(not Regions.land(Vector2i(x,y),Day.REGION),"moored boat blocked %d,%d"%[x,y])
	for b:Rect2i in Day.BUILDINGS:
		for y in range(b.position.y,b.end.y):
			for x in range(b.position.x,b.end.x):expect(not Regions.land(Vector2i(x,y),Day.REGION),"building solid %d,%d"%[x,y])
	for y in range(Day.PROMENADE.position.y,Day.PROMENADE.end.y):
		for x in range(Day.PROMENADE.position.x,Day.PROMENADE.end.x):expect(Regions.land(Vector2i(x,y),Day.REGION),"promenade walkable %d,%d"%[x,y])
	expect(Regions.land(Day.STATION,Day.REGION) and Regions.land(Vector2i(floori(Day.ARRIVAL.x),floori(Day.ARRIVAL.y)),Day.REGION),"station/arrival walkable")
	for stall in Day.STALLS:expect(Regions.land(stall,Day.REGION),"stall awning cell walkable %s"%str(stall))
	# optional cross-check with the rules module's own walkable() when it exists
	var rules_instance:=Day.new()
	if rules_instance.has_method("walkable"):
		var mismatch:=0
		for y in range(5,55):
			for x in range(5,75):
				var c:=Vector2i(x,y)
				if Day.walkable(c)!=Regions.land(c,Day.REGION):mismatch+=1
		expect(mismatch==0,"Regions.land matches MagongFireworks.walkable (mismatch=%d)"%mismatch)
	# BFS from ARRIVAL: board, host, racks, watch spots.
	var seen:=reach_from_arrival()
	expect(seen.size()>600,"large connected walkable area (%d)"%seen.size())
	for site in Day.SITE_CELLS:
		var cell:Vector2i=Day.SITE_CELLS[site]
		var best:=nearest(seen,cell)
		expect(Regions.land(cell,Day.REGION) and seen.has(cell) and best<=Day.REACH,"BFS reaches %s (nearest %.2f)"%[site,best])
	expect(seen.has(Day.HOST_CELL) and nearest(seen,Day.HOST_CELL)<=Day.REACH,"BFS reaches host cell")
	var host_neighbour:=false
	for d in [Vector2i(1,0),Vector2i(-1,0),Vector2i(0,1),Vector2i(0,-1)]:
		if seen.has(Day.HOST_CELL+d):host_neighbour=true
	expect(host_neighbour,"host-adjacent cell reachable")
	for key in Day.WATCH_SPOTS:
		var spot:Vector2i=Day.WATCH_SPOTS[key]
		expect(Regions.land(spot,Day.REGION) and seen.has(spot) and nearest(seen,spot)<=Day.WATCH_REACH,"BFS reaches watch spot "+key)
	for stall in Day.STALLS:expect(seen.has(stall),"BFS reaches stall %s"%str(stall))
	# --- Taiwan map ---
	var wangan:Vector2=Map.project(Map.WANGAN_LONLAT)
	var magong:Vector2=Map.project(Transit.MAGONG_LONLAT)
	expect(Map.MAGONG_LONLAT==Transit.MAGONG_LONLAT and Transit.MAGONG_LONLAT.y>Map.WANGAN_LONLAT.y and magong.y<wangan.y,"Magong north of Wang'an (lat greater, screen y smaller)")
	expect(Transit.MAGONG_LONLAT.x<120.0 and Transit.MAGONG_LONLAT.x<Map.TIANWEI_LONLAT.x and Transit.MAGONG_LONLAT.x<Map.BEIMEN_LONLAT.x,"Magong west of Taiwan main island")
	var jibei:Vector2=Map.project(Map.JIBEI_LONLAT)
	expect(magong.y>jibei.y,"Magong south of Jibei marker")
	var map:=Map.new()
	map.set_meta("current_region","home")
	map.set_meta("travel_book",book)
	var marker:Dictionary=map.magong_marker()
	expect(not marker.is_empty() and marker.position==magong and not marker.current and marker.label.begins_with("澎湖"),"marker at home")
	map.set_meta("current_region","magong")
	expect(map.magong_marker().current and str(map.magong_marker().label).ends_with("目前"),"marker current at magong")
	map.set_meta("current_region","toucheng")
	expect(map.magong_marker().is_empty(),"marker hidden elsewhere until visited")
	map.set_meta("travel_book",{"visited":{"home":true,"magong":true}})
	expect(not map.magong_marker().is_empty(),"marker kept after a visit")
	map.set_meta("current_region","home")
	var found:=false
	var overlaps:Array=[]
	var rects:=map.layout_rects()
	var labels:=map.labels()
	for label in labels:
		if str(label.id)=="magong":found=true
	expect(found and rects.has("magong_leader"),"label and leader present")
	for other in rects:
		if str(other)!="magong" and str(other)!="magong_leader" and not str(other).ends_with("_leader") and rects.has("magong") and rects["magong"].intersects(rects[other]):overlaps.append(other)
	expect(overlaps.is_empty(),"magong label does not overlap others %s"%str(overlaps))
	map.free()
	# --- art ---
	var ground:Texture2D=Art.texture()
	expect(ground!=null and ground.get_width()==1920 and ground.get_height()==1312,"ground 1920x1312 (60x40 cells + verge row)")
	expect(Art.texture()==ground,"ground cached")
	var ferry_texture:=TravelUI.arrival_art(Transit.MAGONG_MODE)
	expect(ferry_texture==Art.FERRY_SPRITE and ferry_texture.get_size()==Vector2(92,46),"Magong ticket and harbor share the pixel ferry sprite")
	expect(Art.ground_source(Vector2i(10,10)).position==Vector2.ZERO and Art.ground_source(Vector2i(0,0)).position.y==1280.0,"ground source inside/outside")
	var img:Image=ground.get_image()
	var water:=img.get_pixel((30-10)*32+16,(45-10)*32+16)
	var street:=img.get_pixel((30-10)*32+16,(30-10)*32+8)
	expect(water!=street and water.b>water.r,"bay reads blue, street does not")
	expect(Art.lamp_icon().get_size()==Vector2(32,32) and Art.lamp_placed().get_size()==Vector2(32,32),"lamp icon and placed 32px")
	expect(diff_pixels(Art.lamp_icon().get_image(),Art.lamp_placed().get_image())>=20,"icon and placed lamp differ")
	expect(Items.icon(Day.REWARD)!=null and Items.icon(Day.REWARD).get_size()==Vector2(32,32),"reward icon routed")
	for c in Day.COLORS:expect(Art.lantern_icon(c).get_size()==Vector2(32,32),"lantern icon "+c)
	expect(diff_pixels(Art.lantern_icon("warm").get_image(),Art.lantern_icon("ocean").get_image())>=60,"lantern colours differ")
	expect(diff_pixels(Art.lantern_icon("warm").get_image(),Art.lantern_icon("coral").get_image())>=40,"warm vs coral differ")
	expect(Art.lantern_icon("nonsense").get_size()==Vector2(32,32),"unknown colour falls back")
	for id in Day.HOST_NAMES:
		for facing in [Vector2i.DOWN,Vector2i.UP,Vector2i.LEFT,Vector2i.RIGHT]:
			for step in [0,1]:
				var tex:Texture2D=Art.host_sprite(id,facing,step)
				expect(tex!=null and tex.get_size()==Vector2(32,48),"host sprite %s %s %d is 32x48"%[id,str(facing),step])
		var visible:=0
		var sprite:Image=Art.host_sprite(id,Vector2i.DOWN,0).get_image()
		for y in 48:
			for x in 32:
				if sprite.get_pixel(x,y).a>0.5:visible+=1
		expect(visible>=150,"host %s has visible pixels (%d)"%[id,visible])
		expect(Art.host_portrait(id).get_width()==64,"host portrait "+id)
	expect(diff_pixels(Art.host_sprite("captain",Vector2i.DOWN,0).get_image(),Art.host_sprite("xiaoli",Vector2i.DOWN,0).get_image())>=200,"captain and xiaoli sprites differ")
	expect(diff_pixels(Art.host_sprite("captain",Vector2i.DOWN,0).get_image(),Art.host_sprite("captain",Vector2i.LEFT,0).get_image())>=40,"captain facings differ")
	expect(Art.host_sprite("captain",Vector2i.DOWN,0)==Art.host_sprite("captain",Vector2i.DOWN,2),"host sprite cached by step parity")
	# public-view helpers: missing key is the default (unlit, host by year)
	expect(Art.host_id_of({})==Day.host_for(1) and Art.host_id_of({"year":2})=="xiaoli" and Art.host_id_of({"host":{"id":"captain"},"year":2})=="captain","host id from public, default by year")
	expect(Art.host_id_of({"host":{"id":"someone"},"year":1})=="captain","unknown host id falls back")
	expect(not Art.lantern_of({},"west").lit and Art.lantern_of({},"west").color==Day.DEFAULT_COLOR,"missing lanterns are unlit defaults")
	var lit:=Art.lantern_of({"lanterns":{"west":{"color":"ocean","lit":true,"helpers":2}}},"west")
	expect(lit.lit and lit.color=="ocean" and lit.helpers==2,"lit lantern read")
	expect(not Art.lantern_of({"lanterns":{"west":{"color":"bogus","lit":true}}},"west").lit,"junk colour treated as unlit")
	expect(not Art.lantern_of({"lanterns":5},"center").lit,"junk lanterns tolerated")
	expect(Art.is_festival({"phase":"prep"}) and Art.is_festival({"phase":"show"}) and not Art.is_festival({"phase":"interval"}) and not Art.is_festival({}),"festival phases")
	print("MAGONG_ROUTE checks=%d failures=%d exit=%d"%[checks,failed,1 if failed>0 else 0])
	quit(1 if failed>0 else 0)
