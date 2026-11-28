extends SceneTree
const Transit=preload("res://scripts/transit.gd")
const Regions=preload("res://scripts/regions.gd")
const Day=preload("res://scripts/haikou_wind_night.gd")
const Art=preload("res://scripts/haikou_wind_art.gd")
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

func _initialize()->void:
	var book:={"visited":{}}
	var dong:String=Transit.DONGGANG_REGION
	# --- routing ---
	expect(Transit.HAIKOU_REGION==Day.REGION and Day.REGION=="haikou","region constant")
	expect(Transit.ROUTE.has(Transit.HAIKOU_REGION) and Transit.STATIONS.has(Transit.HAIKOU_REGION),"route and station registered")
	expect(Transit.STATIONS[Transit.HAIKOU_REGION].name=="屏東・車城海口" and Transit.HAIKOU_NAME==Day.REGION_NAME,"travel book name")
	expect(Transit.HAIKOU_LONLAT.is_equal_approx(Vector2(120.70,22.07)),"lonlat")
	expect(Transit.HAIKOU_LONLAT.y<Transit.DONGGANG_LONLAT.y,"south of Donggang (no northern detour)")
	expect(Transit.HAIKOU_ROUTE_NOTE=="海線南下，路程縮短","honest route note")
	var bus:Dictionary=Transit.points(Transit.HAIKOU_REGION)["bus"]
	expect(bus.cell==Day.STATION and bus.mode=="海線公車" and bus.label=="海口漁港站牌" and bus.links==[dong],"haikou bus point")
	expect(Transit.points(dong)["bus"].links.has(Transit.HAIKOU_REGION) and Transit.points(dong)["bus"].links.has("meinong"),"donggang bus links haikou and meinong")
	var from_dong:=Transit.options(dong,book,true,"bus",false,false,true)
	expect(has_region(from_dong,Transit.HAIKOU_REGION),"donggang -> haikou when salt_open (independent of festival year)")
	expect(has_region(from_dong,"meinong"),"donggang -> meinong still listed")
	for o in from_dong:
		if o.region==Transit.HAIKOU_REGION:expect(o.mode=="海線公車" and o.arrival==Day.ARRIVAL and o.direct,"haikou option mode/arrival")
	expect(not has_region(Transit.options(dong,book,true,"bus",true,true,false,true,true),Transit.HAIKOU_REGION),"donggang -> haikou hidden without salt_open")
	var back:=Transit.options(Transit.HAIKOU_REGION,book,true,"bus",true,true,true,true,true)
	expect(back.size()==1 and back[0].region==dong,"haikou only back to donggang")
	expect(Transit.options(Transit.HAIKOU_REGION,book,true,"bus").size()==1,"haikou back option needs no unlock")
	expect(Transit.options(Transit.HAIKOU_REGION,book,false,"bus",true,true,true).is_empty(),"locked transit lists nothing")
	expect(Transit.intermediate(dong,Transit.HAIKOU_REGION).is_empty(),"direct, no intermediate stops")
	var leaks:=0
	for station in Transit.ROUTE:
		if station==Transit.HAIKOU_REGION or station==dong:continue
		for id in Transit.points(station):
			if has_region(Transit.options(station,{"visited":{"yingge":true,dong:true,Transit.HAIKOU_REGION:true}},true,id,true,true,true,true,true),Transit.HAIKOU_REGION):leaks+=1
	expect(leaks==0,"no other station lists haikou (leaks=%d)"%leaks)
	# --- region land ---
	expect(Regions.ALL.has(Transit.HAIKOU_REGION),"regions ALL")
	expect(Regions.land(Vector2i(30,30),Day.REGION) and not Regions.land(Vector2i(9,30),Day.REGION) and not Regions.land(Vector2i(70,30),Day.REGION),"land equals bounds")
	expect(not Regions.water(Vector2i(30,30),Day.REGION) and Regions.protected(Vector2i(30,30),Day.REGION),"water false, protected true")
	expect(Regions.resource(Vector2i(30,30),Day.REGION)=="","no resources")
	var sea_walkable:=0
	for y in range(Day.SEA.position.y,Day.SEA.end.y):
		for x in range(Day.SEA.position.x,Day.SEA.end.x):
			if Regions.land(Vector2i(x,y),Day.REGION):sea_walkable+=1
	expect(sea_walkable==0,"sea not walkable (walkable sea cells=%d)"%sea_walkable)
	for y in range(Day.SEAWALL.position.y,Day.SEAWALL.end.y):
		for x in range(Day.SEAWALL.position.x,Day.SEAWALL.end.x):
			expect(Regions.land(Vector2i(x,y),Day.REGION),"seawall walkable %d,%d"%[x,y])
	var shop:=Day.WORKSHOP
	for x in range(shop.position.x,shop.end.x):
		expect(not Regions.land(Vector2i(x,shop.position.y),Day.REGION),"north wall solid %d"%x)
		expect(not Regions.land(Vector2i(x,shop.end.y-1),Day.REGION),"south wall solid %d"%x)
	for y in range(shop.position.y,shop.end.y):
		expect(not Regions.land(Vector2i(shop.end.x-1,y),Day.REGION),"east wall solid %d"%y)
	for y in range(shop.position.y+1,shop.end.y-1):
		expect(Regions.land(Vector2i(shop.position.x,y),Day.REGION),"west opening walkable %d"%y)
	expect(shop.has_point(Day.SITE_CELLS.guide) and Regions.land(Day.SITE_CELLS.guide,Day.REGION),"guide inside workshop, walkable")
	expect(Regions.land(Vector2i(Day.STATION),Day.REGION) and Regions.land(Vector2i(floori(Day.ARRIVAL.x),floori(Day.ARRIVAL.y)),Day.REGION),"station/arrival walkable")
	# BFS from ARRIVAL to every site reach and every seat.
	var seen:=reach_from_arrival()
	for site in Day.SITE_CELLS:
		var cell:Vector2i=Day.SITE_CELLS[site]
		var best:=nearest(seen,cell)
		expect(seen.has(cell) and best<=Day.REACH,"BFS reaches %s (nearest %.2f)"%[site,best])
	for key in Day.SEATS:
		var seat:Vector2i=Day.SEATS[key]
		expect(seen.has(seat) and Regions.land(seat,Day.REGION),"BFS reaches seat "+key)
	# --- art ---
	var ground:Texture2D=Art.texture()
	expect(ground!=null and ground.get_width()==1920 and ground.get_height()==1312,"ground 1920x1312 (60x40 cells + verge row)")
	expect(Art.texture()==ground,"ground cached")
	expect(Art.ground_source(Vector2i(10,10)).position==Vector2.ZERO and Art.ground_source(Vector2i(0,0)).position.y==1280.0,"ground source inside/outside")
	for s in ["strong","gentle"]:expect(Art.flag_icon(s).get_size()==Vector2(32,32),"flag icon "+s)
	for s in Day.SPOTS:expect(Art.spot_icon(s).get_size()==Vector2(32,32),"spot icon "+s)
	for m in Day.MATERIALS:expect(Art.material_icon(m).get_size()==Vector2(32,32),"material icon "+m)
	for l in Day.LENGTHS:expect(Art.length_icon(l).get_size()==Vector2(32,32),"length icon "+l)
	var pairs:=[[Art.flag_icon("strong"),Art.flag_icon("gentle")],[Art.spot_icon("open"),Art.spot_icon("lee")],[Art.material_icon("wood"),Art.material_icon("shell")],[Art.material_icon("wood"),Art.material_icon("mixed")],[Art.material_icon("shell"),Art.material_icon("mixed")],[Art.length_icon("short"),Art.length_icon("mid")],[Art.length_icon("mid"),Art.length_icon("long")]]
	for pair in pairs:
		var a:Image=pair[0].get_image()
		var b:Image=pair[1].get_image()
		var diff:=0
		for y in 32:
			for x in 32:
				if a.get_pixel(x,y)!=b.get_pixel(x,y):diff+=1
		expect(diff>=40,"icons differ (%d px)"%diff)
	var heights:Array=[]
	for l in Day.LENGTHS:
		var img:Image=Art.length_icon(l).get_image()
		var rows:=0
		for y in 32:
			if img.get_pixel(15,y).a>0.5:rows+=1
		heights.append(rows)
	expect(heights[0]<heights[1] and heights[1]<heights[2],"length bars short<mid<long %s"%str(heights))
	expect(Art.wind_of({},"north").strength=="gentle" and Art.wind_of({"wind":{"north":{"dir":"東北","strength":"strong"}}},"north").strength=="strong","wind_of defensive")
	print("HAIKOU_ROUTE checks=%d exit=%d"%[checks,1 if failed>0 else 0])
	quit(1 if failed>0 else 0)
