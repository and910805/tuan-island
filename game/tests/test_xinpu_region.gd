extends SceneTree
## Rule tests for the Xinpu persimmon yard region wiring (transit.gd / regions.gd / taiwan_map.gd).
const Transit=preload("res://scripts/transit.gd")
const Regions=preload("res://scripts/regions.gd")
const Map=preload("res://scripts/taiwan_map.gd")
var checks:=0
var failures:=0

func expect(value:bool,message:String)->void:
	checks+=1
	if not value:
		failures+=1
		push_error("FAIL "+message)

func _init()->void:
	var id:=Transit.XINPU_REGION
	expect(id=="xinpu","region id")
	expect(Regions.ALL.has(id),"region listed")
	expect(Transit.ROUTE.has(id),"route lists xinpu")
	expect(Transit.valid({"visited":{"home":true,"xinpu":true},"legacy_pass":false}),"travel book accepts xinpu")
	expect(Transit.STATIONS[id].cell==Vector2i(15,28) and Transit.STATIONS[id].arrival==Vector2(16.5,28.5),"station and arrival")
	expect(Regions.exit_cell(id)==Vector2i(15,28) and Regions.spawn(id)==Vector2(16.5,28.5),"regions exit/spawn")
	expect(Transit.point_at(id,Vector2i(15,28))=="bus","station is bus point")
	# Every cell in the 48x32 bounds is walkable; nothing outside is.
	var bad:=0
	for y in range(13,45):
		for x in range(12,60):
			if not Regions.land(Vector2i(x,y),id) or Regions.water(Vector2i(x,y),id):bad+=1
	expect(bad==0,"all bounds cells walkable")
	expect(not Regions.land(Vector2i(11,28),id) and not Regions.land(Vector2i(60,28),id) and not Regions.land(Vector2i(30,45),id),"outside is not land")
	for site in Transit.XINPU_SITES:expect(Regions.land(Transit.XINPU_SITES[site],id),"site walkable "+str(site))
	expect(Regions.land(Vector2i(Transit.XINPU_ARRIVAL),id),"arrival walkable")
	# Bidirectional Nanliao <-> Xinpu only.
	var book:={"visited":{"home":true,"nanliao":true},"legacy_pass":false}
	var out:=Transit.options("nanliao",book,true,"bus",true)
	var found:=out.filter(func(o):return o.region==id)
	expect(found.size()==1 and found[0].direct and found[0].arrival==Transit.XINPU_ARRIVAL,"nanliao offers xinpu")
	expect(Transit.options("nanliao",book,true,"bus",false).filter(func(o):return o.region==id).is_empty(),"locked without tea_open")
	var back:=Transit.options(id,{"visited":{"home":true,"xinpu":true},"legacy_pass":false},true,"bus",false)
	expect(back.size()==1 and back[0].region=="nanliao" and back[0].arrival==Transit.STATIONS["nanliao"].arrival,"xinpu returns to nanliao only")
	for other in ["yingge","home","beimen","maokong"]:
		expect(Transit.options(other,{"visited":{"home":true,"xinpu":true},"legacy_pass":false},true,Transit.points(other).keys()[0],true,true,true,true,true).filter(func(o):return o.region==id).is_empty(),"no xinpu from "+other)
	# Taiwan map marker.
	var map:=Map.new()
	map.set_meta("current_region","xinpu")
	var marker:=map.xinpu_marker()
	expect(not marker.is_empty() and marker.current,"marker when current")
	expect(Map.project(Map.XINPU_LONLAT)==marker.position,"marker projects 121.07,24.83")
	map.set_meta("current_region","home")
	expect(map.xinpu_marker().is_empty(),"marker hidden before nanliao")
	map.free()
	print("XINPU_REGION_TESTS checks=%d failures=%d"%[checks,failures])
	quit(int(failures>0 or checks==0))
