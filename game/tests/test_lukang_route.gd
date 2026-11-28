extends SceneTree
## 彰化鹿港・午時立蛋：路線、區域、地圖與原創美術（Worker B）。
const Transit=preload("res://scripts/transit.gd")
const Regions=preload("res://scripts/regions.gd")
const Day=preload("res://scripts/lukang_egg_day.gd")
const Art=preload("res://scripts/lukang_egg_day_art.gd")
const TravelUI=preload("res://scripts/travel_ui.gd")
const Map=preload("res://scripts/taiwan_map.gd")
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

func reach_from(start:Vector2i)->Dictionary:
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

func diff_pixels(a:Image,b:Image)->int:
	var diff:=0
	for y in mini(a.get_height(),b.get_height()):
		for x in mini(a.get_width(),b.get_width()):
			if a.get_pixel(x,y)!=b.get_pixel(x,y):diff+=1
	return diff

func visible_pixels(img:Image)->int:
	var n:=0
	for y in img.get_height():
		for x in img.get_width():
			if img.get_pixel(x,y).a>0.5:n+=1
	return n

func _initialize()->void:
	var tian:="tianwei"
	var book:={"visited":{"home":true,"tianwei":true}}
	# --- constants and registration ---
	expect(Transit.LUKANG_REGION==Day.REGION and Day.REGION=="lukang","region constant")
	expect(Transit.ROUTE.has(Transit.LUKANG_REGION) and Transit.STATIONS.has(Transit.LUKANG_REGION),"route and station registered")
	var station:Dictionary=Transit.STATIONS[Transit.LUKANG_REGION]
	expect(station.name==Day.REGION_NAME and station.cell==Day.STATION and station.arrival==Day.ARRIVAL and station.size==Day.GRID_SIZE,"station entry from rules constants")
	expect(Transit.LUKANG_MODE=="花鄉接駁" and Transit.LUKANG_ROUTE_NOTE=="田尾花圃西行到鹿港老街，車程縮短（虛構接駁）","mode and honest note")
	var shuttle:Dictionary=Transit.points(Transit.LUKANG_REGION)["shuttle"]
	expect(shuttle.cell==Day.STATION and shuttle.label=="花鄉接駁站牌" and shuttle.mode==Transit.LUKANG_MODE and shuttle.links==[tian],"lukang shuttle point")
	expect(Transit.points(tian)["transfer"].links.has(Transit.LUKANG_REGION),"tianwei transfer links lukang")
	expect(Transit.CONNECTIONS[tian].has(Transit.LUKANG_REGION) and Transit.CONNECTIONS[Transit.LUKANG_REGION]==[tian],"CONNECTIONS both ways")
	# --- tianwei -> lukang gated by flower_open only ---
	for tea in [false,true]:
		for salt in [false,true]:
			for star in [false,true]:
				for boat in [false,true]:
					var closed:=Transit.options(tian,book,true,"transfer",tea,false,salt,star,boat)
					expect(not has_region(closed,Transit.LUKANG_REGION),"flower closed hides lukang (t=%s s=%s st=%s b=%s)"%[tea,salt,star,boat])
					var open:=Transit.options(tian,book,true,"transfer",tea,true,salt,star,boat)
					expect(has_region(open,Transit.LUKANG_REGION),"flower open lists lukang (t=%s s=%s st=%s b=%s)"%[tea,salt,star,boat])
					for o in open:
						if o.region==Transit.LUKANG_REGION:expect(o.mode==Transit.LUKANG_MODE and o.arrival==Day.ARRIVAL and o.direct and o.via.is_empty(),"lukang option mode/arrival/direct")
	expect(not has_region(Transit.options(tian,book,false,"transfer",true,true,true,true,true),Transit.LUKANG_REGION),"locked transit hides lukang")
	# real state shape: the route never reads the clock (test several stamps, incl. 16:30 and closed days)
	var token:="tok"
	for t in [0,15120,25080,26519,26520,26640,26909,26910,27959,28320,29520,107280]:
		var state:={"picnic":true,"time":float(t),"players":{token:{"region":tian,"travel_book":book}}}
		var routed:=Transit.route_options(state,token,"transfer")
		expect(not has_region(routed,Transit.LUKANG_REGION),"no letter: route_options at stamp %d hides lukang"%t)
	# --- return always offered ---
	var lbook:={"visited":{"home":true,"tianwei":true,"lukang":true}}
	for unlocked in [true,false]:
		for flower in [false,true]:
			var back:=Transit.options(Transit.LUKANG_REGION,lbook,unlocked,"shuttle",true,flower,true,true,true)
			if unlocked:expect(back.size()==1 and back[0].region==tian and back[0].mode==Transit.LUKANG_MODE and back[0].direct,"lukang only back to tianwei (flower=%s)"%flower)
			else:expect(back.is_empty(),"locked transit lists nothing")
	expect(Transit.options(Transit.LUKANG_REGION,book,true,"shuttle").size()==1,"back option needs no other unlock")
	for t in [26909,26910,28320,29520]:
		var rs:={"picnic":true,"time":float(t),"players":{token:{"region":Transit.LUKANG_REGION,"travel_book":lbook}}}
		var back_routed:=Transit.route_options(rs,token,"shuttle")
		expect(back_routed.size()==1 and back_routed[0].region==tian,"return offered at stamp %d"%t)
	expect(Transit.intermediate(tian,Transit.LUKANG_REGION).is_empty(),"direct, no intermediate stops")
	# --- no other station lists lukang; lukang lists nothing else ---
	var leaks:=0
	var everywhere:={"visited":{"home":true,"yingge":true,"lukang":true,"jibei":true,"maokong":true,"beimen":true,"tianwei":true,"xinshe":true,"magong":true}}
	for st in Transit.ROUTE:
		if st==Transit.LUKANG_REGION or st==tian:continue
		for id in Transit.points(st):
			if has_region(Transit.options(st,everywhere,true,id,true,true,true,true,true),Transit.LUKANG_REGION):leaks+=1
	expect(leaks==0,"no other station lists lukang (leaks=%d)"%leaks)
	expect(has_region(Transit.options(tian,everywhere,true,"transfer",true,true,true,true,true),"xinshe"),"xinshe still reachable from tianwei")
	expect(not has_region(Transit.options("xinshe",everywhere,true,"bus",true,true,true,true,true),Transit.LUKANG_REGION),"xinshe does not list lukang")
	expect(Transit.valid({"visited":{"home":true,"lukang":true},"legacy_pass":false}),"travel book valid with lukang")
	expect(not Transit.valid({"visited":{"home":true,"lukang_x":true},"legacy_pass":false}),"book still rejects unknown station")
	expect(Transit.arrival(tian,Transit.LUKANG_REGION)==Day.ARRIVAL or Transit.STATIONS[Transit.LUKANG_REGION].arrival==Day.ARRIVAL,"arrival cell")
	# --- travel UI notes ---
	expect(TravelUI.note(tian,Transit.LUKANG_REGION,Transit.LUKANG_MODE).contains("縮短") and TravelUI.note(tian,Transit.LUKANG_REGION,Transit.LUKANG_MODE).contains("虛構"),"outbound note honest")
	expect(TravelUI.note(Transit.LUKANG_REGION,tian,Transit.LUKANG_MODE).contains("回程免費"),"return note")
	expect(TravelUI.note("home",Transit.LUKANG_REGION).length()>10 and str(TravelUI.NOTES.get("lukang","")).contains("紅磚"),"destination note")
	# --- region land / protection ---
	expect(Regions.ALL.has(Transit.LUKANG_REGION),"regions ALL")
	expect(Regions.exit_cell(Day.REGION)==Day.STATION and Regions.spawn(Day.REGION)==Day.ARRIVAL and Regions.label(Day.REGION)==Day.REGION_NAME,"region exit/spawn/label")
	var protected_all:=true
	var mismatch:=0
	var water_any:=false
	for y in range(5,56):
		for x in range(5,76):
			var c:=Vector2i(x,y)
			if not Regions.protected(c,Day.REGION):protected_all=false
			if Regions.water(c,Day.REGION):water_any=true
			if Regions.land(c,Day.REGION)!=Day.walkable(c):mismatch+=1
			if Regions.resource(c,Day.REGION)!="":protected_all=false
	expect(protected_all,"protected everywhere, no resources (no build/dig/plant/farm)")
	expect(not water_any,"no water in lukang")
	expect(mismatch==0,"Regions.land matches Day.walkable (mismatch=%d)"%mismatch)
	for b:Rect2i in Day.BUILDINGS:
		var solid:=true
		for y in range(b.position.y,b.end.y):
			for x in range(b.position.x,b.end.x):
				if Regions.land(Vector2i(x,y),Day.REGION):solid=false
		expect(solid,"building solid %s"%str(b))
	for prop:Vector2i in Day.PROPS:expect(not Regions.land(prop,Day.REGION),"prop solid %s"%str(prop))
	expect(Regions.land(Day.STATION,Day.REGION) and Regions.land(Vector2i(floori(Day.ARRIVAL.x),floori(Day.ARRIVAL.y)),Day.REGION),"station/arrival walkable")
	expect(not Regions.land(Vector2i(9,40),Day.REGION) and not Regions.land(Vector2i(70,40),Day.REGION) and not Regions.land(Vector2i(40,9),Day.REGION) and not Regions.land(Vector2i(40,50),Day.REGION),"outside bounds not land")
	# --- BFS from arrival: every site and the host ---
	var start:=Vector2i(floori(Day.ARRIVAL.x),floori(Day.ARRIVAL.y))
	var seen:=reach_from(start)
	expect(seen.size()>1200,"large connected walkable area (%d)"%seen.size())
	for site in Day.SITE_CELLS:
		var cell:Vector2i=Day.SITE_CELLS[site]
		var best:=nearest(seen,cell)
		expect(best<=Day.REACH,"BFS reaches %s (nearest %.2f)"%[site,best])
		var adjacent:=false
		for d in [Vector2i(1,0),Vector2i(-1,0),Vector2i(0,1),Vector2i(0,-1)]:
			if seen.has(cell+d):adjacent=true
		expect(adjacent,"%s has a reachable neighbour"%site)
	expect(seen.has(Day.HOST_CELL) and nearest(seen,Day.HOST_CELL)<=Day.REACH,"BFS reaches host cell")
	var host_neighbour:=false
	for d in [Vector2i(1,0),Vector2i(-1,0),Vector2i(0,1),Vector2i(0,-1)]:
		if seen.has(Day.HOST_CELL+d):host_neighbour=true
	expect(host_neighbour,"host-adjacent cell reachable")
	# curved lane (both bends) and side gate are walked, not bypassed
	expect(seen.has(Vector2i(31,25)) and seen.has(Vector2i(29,30)) and seen.has(Vector2i(30,13)),"curved lane cells reachable (bend 1, bend 2, north end)")
	expect(seen.has(Vector2i(34,28)) and seen.has(Vector2i(35,29)) and seen.has(Vector2i(20,21)),"side gate and west alley reachable")
	# without the gate the courtyard would still be open from the south; cut the gate and the main-lane opening to prove the curved lane + gate route works
	var west_only:={start:true}
	var queue:=[start]
	while not queue.is_empty():
		var cur:Vector2i=queue.pop_front()
		for d in [Vector2i(1,0),Vector2i(-1,0),Vector2i(0,1),Vector2i(0,-1)]:
			var nxt:Vector2i=cur+d
			if west_only.has(nxt) or not Regions.land(nxt,Day.REGION):continue
			if nxt.x>=36 and nxt.x<=59 and nxt.y==33:continue   # block the courtyard's south opening
			west_only[nxt]=true
			queue.append(nxt)
	expect(west_only.has(Day.SITE_CELLS["west"]+Vector2i(0,1)) and west_only.has(Vector2i(36,28)),"courtyard still reachable through the curved lane and side gate when the south opening is blocked")
	# --- Taiwan map ---
	var lukang:Vector2=Map.project(Transit.LUKANG_LONLAT)
	var tianwei:Vector2=Map.project(Map.TIANWEI_LONLAT)
	expect(Map.LUKANG_LONLAT==Transit.LUKANG_LONLAT and Transit.LUKANG_LONLAT.is_equal_approx(Vector2(120.43,24.06)),"lonlat")
	expect(Transit.LUKANG_LONLAT.y>Map.TIANWEI_LONLAT.y and Transit.LUKANG_LONLAT.x<Map.TIANWEI_LONLAT.x,"Lukang north-west of Tianwei (lat greater, lon smaller)")
	expect(lukang.y<tianwei.y and lukang.x<tianwei.x,"projected north-west of Tianwei")
	var map:=Map.new()
	map.set_meta("current_region","tianwei")
	map.set_meta("travel_book",book)
	map.set_meta("flower_open",false)
	map.set_meta("travel_book",{"visited":{"home":true}})
	map.set_meta("current_region","toucheng")
	expect(map.lukang_marker().is_empty(),"hidden before flower_open and visit")
	map.set_meta("flower_open",true)
	var marker:Dictionary=map.lukang_marker()
	expect(not marker.is_empty() and marker.position==lukang and not marker.current and str(marker.label)=="彰化・鹿港","shown with flower_open")
	map.set_meta("flower_open",false)
	map.set_meta("travel_book",{"visited":{"home":true,"lukang":true}})
	expect(not map.lukang_marker().is_empty(),"kept after a visit")
	map.set_meta("current_region","lukang")
	expect(map.lukang_marker().current and str(map.lukang_marker().label).ends_with("目前"),"current marker")
	for state_flower in [false,true]:
		for here in ["toucheng","tianwei","lukang","beimen"]:
			map.set_meta("current_region",here)
			map.set_meta("flower_open",state_flower)
			map.set_meta("travel_book",{"visited":{"home":true,"yingge":true,"tianwei":true,"lukang":true,"beimen":true}})
			var rects:=map.layout_rects()
			var overlaps:Array=[]
			if rects.has("lukang"):
				for other in rects:
					if str(other)=="lukang" or str(other).ends_with("_leader") or str(other)=="north_panel":continue
					if rects["lukang"].intersects(rects[other]):overlaps.append(other)
				expect(overlaps.is_empty() and Rect2(Vector2.ZERO,Vector2(312,380)).encloses(rects["lukang"]),"lukang label clear of other labels in map (%s %s) %s"%[here,state_flower,str(overlaps)])
	map.free()
	# --- art ---
	var ground:Texture2D=Art.texture()
	expect(ground!=null and ground.get_width()==1920 and ground.get_height()==1312,"ground 1920x1312 (60x40 cells + verge row)")
	expect(Art.texture()==ground,"ground cached")
	expect(Art.ground_source(Vector2i(10,10)).position==Vector2.ZERO and Art.ground_source(Vector2i(0,0)).position.y==1280.0,"ground source inside/outside")
	var img:Image=ground.get_image()
	var lane:=img.get_pixel((30-10)*32+16,(38-10)*32+16)
	var court:=img.get_pixel((45-10)*32+5,(22-10)*32+5)
	expect(lane!=court and lane.r>lane.b and court.r>court.b,"lane and courtyard differ and are warm")
	var lane_reds:=0
	for x in range(0,64):
		var px:=img.get_pixel((20-10)*32+x,(37-10)*32+8)
		if px.r>px.g+0.2 and px.r>px.b+0.2:lane_reds+=1
	expect(lane_reds>30,"main lane reads red-brick (%d red px)"%lane_reds)
	var roof_px:=img.get_pixel((20-10)*32+4,(14-10)*32+6)
	expect(roof_px.a>0.99,"building painted opaque")
	var table_before:=img.get_region(Rect2i((42-10)*32,(25-10)*32,32,32))
	var plain:=img.get_region(Rect2i((44-10)*32,(27-10)*32,32,32))
	expect(diff_pixels(table_before,plain)>200,"table cell differs from flagstone")
	var stall_img:=img.get_region(Rect2i((47-10)*32,(31-10)*32,96,32))
	expect(visible_pixels(stall_img)==96*32 and diff_pixels(stall_img,img.get_region(Rect2i((47-10)*32,(27-10)*32,96,32)))>1500,"tasting stall painted")
	# minigame textures
	var egg:Texture2D=Art.egg_texture()
	expect(egg.get_size()==Vector2(24,32) and Art.egg_texture()==egg,"egg 24x32 cached")
	var egg_img:=egg.get_image()
	expect(egg_img.get_pixel(12,31).a>0.5 and egg_img.get_pixel(0,0).a<0.1,"egg bottom-centre is solid (pivot), corner clear")
	var egg_outline:=0
	var bottom_row:=0
	for y in 32:
		for x in 24:
			var c:Color=egg_img.get_pixel(x,y)
			if c.a>0.5 and c.r<0.3:egg_outline+=1
	for x in 24:
		if egg_img.get_pixel(x,30).a>0.5:bottom_row+=1
	expect(egg_outline>=50 and visible_pixels(egg_img)>300 and bottom_row>=2,"egg has crisp dark outline (%d) and body (%d)"%[egg_outline,visible_pixels(egg_img)])
	var widest_y:=0
	var widest:=0
	for y in 32:
		var n:=0
		for x in 24:
			if egg_img.get_pixel(x,y).a>0.5:n+=1
		if n>widest:
			widest=n
			widest_y=y
	expect(widest_y>=14 and widest>=20,"egg is wider toward the bottom (widest row %d width %d)"%[widest_y,widest])
	var top:Texture2D=Art.table_top_texture()
	expect(top.get_width()==160 and top.get_height()==24 and Art.table_top_texture()==top,"table top 160x24")
	var top_img:=top.get_image()
	expect(top_img.get_pixel(79,6).a>0.5 and top_img.get_pixel(79,6)!=top_img.get_pixel(60,6),"centre guide line differs from board")
	expect(Art.stamp_icon().get_size()==Vector2(32,32) and visible_pixels(Art.stamp_icon().get_image())>600,"stamp icon 32px")
	expect(Art.cup_texture().get_size()==Vector2(24,24) and visible_pixels(Art.cup_texture().get_image())>150,"cup texture")
	# gong
	for i in 4:expect(Art.gong_frame(i).get_size()==Vector2(32,48),"gong frame %d is 32x48"%i)
	expect(diff_pixels(Art.gong_frame(0).get_image(),Art.gong_frame(1).get_image())>=20 and diff_pixels(Art.gong_frame(1).get_image(),Art.gong_frame(3).get_image())>=20,"gong frames swing")
	expect(Art.gong_frame(4)==Art.gong_frame(0) and Art.gong_frame(0)==Art.gong_frame(0),"gong frames cached and wrap")
	# hosts
	for id in Day.HOST_NAMES:
		for facing in [Vector2i.DOWN,Vector2i.UP,Vector2i.LEFT,Vector2i.RIGHT]:
			for step in [0,1]:
				var tex:Texture2D=Art.host_sprite(id,facing,step)
				expect(tex!=null and tex.get_size()==Vector2(32,48),"host sprite %s %s %d is 32x48"%[id,str(facing),step])
		expect(visible_pixels(Art.host_sprite(id,Vector2i.DOWN,0).get_image())>=250,"host %s has visible pixels"%id)
		expect(Art.host_portrait(id).get_size()==Vector2(64,64) and Art.host_portrait(id)==Art.host_portrait(id),"host portrait "+id)
		expect(diff_pixels(Art.host_sprite(id,Vector2i.DOWN,0).get_image(),Art.host_sprite(id,Vector2i.LEFT,0).get_image())>=40,"host %s facings differ"%id)
		expect(diff_pixels(Art.host_sprite(id,Vector2i.DOWN,0).get_image(),Art.host_sprite(id,Vector2i.DOWN,1).get_image())>=6,"host %s steps differ"%id)
	expect(diff_pixels(Art.host_sprite("xiuzhi",Vector2i.DOWN,0).get_image(),Art.host_sprite("azhe",Vector2i.DOWN,0).get_image())>=200,"xiuzhi and azhe differ")
	expect(Art.host_sprite("xiuzhi",Vector2i.DOWN,0)==Art.host_sprite("xiuzhi",Vector2i.DOWN,2),"host sprite cached by step parity")
	expect(Art.host_sprite("nobody",Vector2i.DOWN,0)==Art.host_sprite("xiuzhi",Vector2i.DOWN,0),"unknown host falls back")
	# public-view helpers (counts only)
	expect(Art.host_id_of({})==Day.host_for(1) and Art.host_id_of({"year":2})=="azhe" and Art.host_id_of({"host":{"id":"azhe"},"year":1})=="azhe","host id from public, default by year")
	expect(Art.host_id_of({"host":{"id":"someone"},"year":1})=="xiuzhi" and Art.host_id_of({"host":5})==Day.host_for(1),"junk host tolerated")
	expect(Art.table_count({},"west")==0 and Art.table_count({"tables":{"west":{"balanced":3}}},"west")==3 and Art.table_count({"tables":5},"west")==0 and Art.table_count({"tables":{"west":{"balanced":-4}}},"west")==0,"table counts tolerate junk")
	expect(Art.is_festival({"phase":"open"}) and Art.is_festival({"phase":"makeup"}) and not Art.is_festival({"phase":"interval"}) and not Art.is_festival({}),"festival phases")
	expect(Art.gong_active({"gong":true}) and not Art.gong_active({}) and not Art.gong_active({"gong":1}),"gong flag")
	expect(Art.noon_overlay(0.0).a>0.05 and Art.noon_overlay(0.0)==Art.noon_overlay(0.0),"noon overlay is deterministic at t=0 (static)")
	print("LUKANG_ROUTE checks=%d failures=%d exit=%d"%[checks,failed,1 if failed>0 else 0])
	quit(1 if failed>0 else 0)
