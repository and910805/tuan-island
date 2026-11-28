extends SceneTree
const Transit=preload("res://scripts/transit.gd")
const Regions=preload("res://scripts/regions.gd")
const Day=preload("res://scripts/yuanli_weaving_day.gd")
const Art=preload("res://scripts/yuanli_weaving_art.gd")
const Nanliao=preload("res://scripts/nanliao_harbor.gd")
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

func _initialize()->void:
	var book:={"visited":{}}
	# --- routing ---
	expect(Transit.YUANLI_REGION==Day.REGION,"region constant")
	expect(Transit.ROUTE.has(Transit.YUANLI_REGION) and Transit.STATIONS.has(Transit.YUANLI_REGION),"route and station registered")
	expect(Transit.STATIONS[Transit.YUANLI_REGION].name=="苗栗・苑裡編席庄","station name")
	expect(Transit.YUANLI_LONLAT.is_equal_approx(Vector2(120.65,24.44)),"lonlat")
	expect(Transit.YUANLI_LONLAT.y<Transit.XINPU_LONLAT.y and Transit.YUANLI_LONLAT.x<Transit.XINPU_LONLAT.x,"south-west of Hsinchu (honest geography)")
	var bus:Dictionary=Transit.points(Transit.YUANLI_REGION)["bus"]
	expect(bus.cell==Day.STATION and bus.mode=="海線公車" and bus.label=="苑裡編席庄站牌" and bus.links==[Nanliao.REGION],"yuanli bus point")
	expect(Transit.points(Nanliao.REGION)["bus"].links.has(Transit.YUANLI_REGION),"nanliao bus links yuanli")
	var nan_point:String="bus"
	var open_nan:=Transit.options(Nanliao.REGION,book,true,nan_point,true)
	expect(has_region(open_nan,Transit.YUANLI_REGION),"nanliao -> yuanli when tea_open")
	expect(has_region(open_nan,Transit.XINPU_REGION),"nanliao -> xinpu still listed")
	for o in open_nan:
		if o.region==Transit.YUANLI_REGION:
			expect(o.mode=="海線公車" and o.arrival==Day.ARRIVAL,"yuanli option mode and arrival")
	expect(not has_region(Transit.options(Nanliao.REGION,book,true,nan_point,false),Transit.YUANLI_REGION),"nanliao -> yuanli hidden without tea_open")
	var back:=Transit.options(Transit.YUANLI_REGION,book,true,"bus",true,true,true,true,true)
	expect(back.size()==1 and back[0].region==Nanliao.REGION,"yuanli only back to nanliao")
	expect(Transit.options(Transit.YUANLI_REGION,book,true,"bus",false).size()==1,"yuanli back option needs no tea_open")
	expect(Transit.options(Transit.YUANLI_REGION,book,false,"bus",true).is_empty(),"locked transit lists nothing")
	var leaks:=0
	for station in Transit.ROUTE:
		if station==Transit.YUANLI_REGION or station==Nanliao.REGION:continue
		for id in Transit.points(station):
			if has_region(Transit.options(station,{"visited":{"yingge":true,Transit.YUANLI_REGION:true}},true,id,true,true,true,true,true),Transit.YUANLI_REGION):leaks+=1
	expect(leaks==0,"no other station lists yuanli (leaks=%d)"%leaks)
	expect(Transit.options("xinpu",book,true,"bus",true).size()==1,"xinpu still only back to nanliao")
	# --- region land ---
	var shop:=Day.WORKSHOP
	expect(Regions.ALL.has(Transit.YUANLI_REGION),"regions ALL")
	expect(Regions.land(Vector2i(20,28),Day.REGION) and not Regions.land(Vector2i(11,28),Day.REGION) and not Regions.land(Vector2i(60,28),Day.REGION),"land equals bounds")
	expect(not Regions.water(Vector2i(20,28),Day.REGION) and Regions.protected(Vector2i(20,28),Day.REGION),"water false, protected true")
	expect(Regions.resource(Vector2i(20,28),Day.REGION)=="","no resources")
	for x in range(shop.position.x,shop.end.x):
		expect(not Regions.land(Vector2i(x,shop.position.y),Day.REGION),"north wall solid %d"%x)
		expect(not Regions.land(Vector2i(x,shop.end.y-1),Day.REGION),"south wall solid %d"%x)
	for y in range(shop.position.y,shop.end.y):
		expect(not Regions.land(Vector2i(shop.end.x-1,y),Day.REGION),"east wall solid %d"%y)
	for y in range(shop.position.y+1,shop.end.y-1):
		expect(Regions.land(Vector2i(shop.position.x,y),Day.REGION),"west opening walkable %d"%y)
	expect(Regions.land(Day.SITE_CELLS.loom,Day.REGION),"loom cell walkable")
	expect(Regions.land(Vector2i(Day.STATION),Day.REGION) and Regions.land(Vector2i(floori(Day.ARRIVAL.x),floori(Day.ARRIVAL.y)),Day.REGION),"station/arrival walkable")
	# BFS over 4-neighbour land from ARRIVAL.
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
	for site in Day.SITE_ORDER:
		var cell:Vector2i=Day.SITE_CELLS[site]
		var best:=999.0
		for c in seen:
			var dist:float=(Vector2(c)+Vector2(0.5,0.5)).distance_to(Vector2(cell)+Vector2(0.5,0.5))
			best=minf(best,dist)
		expect(seen.has(cell) and best<=Day.REACH,"BFS reaches %s (nearest %.2f)"%[site,best])
	# --- art ---
	var ground:Texture2D=Art.texture()
	expect(ground!=null and ground.get_width()==1536 and ground.get_height()==1024,"ground 1536x1024")
	expect(Art.coaster_icon().get_size()==Vector2(32,32),"coaster icon 32")
	expect(Art.placed_sprite().get_size()==Vector2(32,32),"placed sprite 32")
	for n in ["阿蘭師","秀枝姨"]:
		expect(Art.master_sprite(n,0).get_size()==Vector2(32,48) and Art.master_sprite(n,1).get_size()==Vector2(32,48),"master sprite 32x48 "+n)
		expect(Art.master_portrait(n).get_size()==Vector2(64,64),"portrait "+n)
	for k in 5:expect(Art.stack_overlay(k).get_size()==Vector2(96,64),"stack overlay %d"%k)
	for id in Day.PATTERNS:
		var rows:Array=Day.PATTERNS[id].rows
		expect(Art.rows_for(id)==rows,"rows_for matches rules "+id)
		for done in [0,3,6]:expect(Art.loom_overlay(rows,done,id).get_size()==Vector2(96,96),"loom overlay %s %d"%[id,done])
		for pr in [0.0,0.5,1.0]:expect(Art.hanging_mat_frame(pr,id).get_size()==Vector2(128,128),"hanging mat %s %.1f"%[id,pr])
		expect(Art.pattern_swatch(rows,Vector2i(96,48),id).get_size()==Vector2(96,48),"swatch "+id)
	expect(Art.texture()==ground,"ground cached")
	expect(Art.ground_source(Vector2i(0,0),Day.BOUNDS).position.y==float((Day.BOUNDS.size.y-1)*32),"verge source row")
	print("YUANLI_ROUTE checks=%d exit=%d"%[checks,1 if failed>0 else 0])
	quit(1 if failed>0 else 0)
