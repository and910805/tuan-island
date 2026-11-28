extends SceneTree
## Rule tests for res://scripts/nanliao_harbor.gd (新竹・南寮漁港): geometry, BFS reachability, wrong spots, copy.
const Harbor=preload("res://scripts/nanliao_harbor.gd")
const SOURCE_PATH:="res://scripts/nanliao_harbor.gd"
var checks:=0
var failures:=0

func expect(value:bool,message:String)->void:
	checks+=1
	if not value:
		failures+=1
		push_error("FAIL "+message)

func _init()->void:
	section_api()
	section_terrain()
	section_seawall()
	section_field_and_paths()
	section_footprints()
	section_bfs()
	section_wrong_spots()
	section_points()
	section_copy()
	section_no_state()
	print("NANLIAO_HARBOR_TESTS checks=%d failures=%d"%[checks,failures])
	quit(int(failures>0 or checks==0))

## 4-neighbour flood fill over non-blocked cells.
func flood(start:Vector2i)->Dictionary:
	var seen:={start:true}
	var queue:Array=[start]
	var head:=0
	while head<queue.size():
		var at:Vector2i=queue[head]
		head+=1
		for step in [Vector2i(1,0),Vector2i(-1,0),Vector2i(0,1),Vector2i(0,-1)]:
			var nxt:Vector2i=at+step
			if seen.has(nxt) or Harbor.blocked(nxt):continue
			seen[nxt]=true
			queue.append(nxt)
	return seen

func section_api()->void:
	expect(Harbor.REGION=="nanliao" and Harbor.NAME=="新竹・南寮漁港","region and name")
	expect(Harbor.SIZE==Vector2i(80,60),"canonical size")
	expect(Harbor.BOUNDS==Rect2i(14,14,47,26),"bounds")
	expect(Rect2i(Vector2i.ZERO,Harbor.SIZE).encloses(Harbor.BOUNDS),"bounds fit inside size")
	expect(Harbor.STATION==Vector2i(52,27) and Harbor.ARRIVAL==Vector2(51.5,27.5),"station and arrival")
	expect(Harbor.POINT_PREFIX=="nanliao:" and is_equal_approx(Harbor.REACH,2.6),"prefix and reach")
	expect(Harbor.LONLAT==Vector2(120.924,24.849),"lonlat")
	expect(Harbor.SITES=={"craft":Vector2i(45,25),"wind":Vector2i(33,26),"field":Vector2i(25,27)},"sites")
	expect(Harbor.SOURCES==["https://www.taiwan.net.tw/att/travelcenter/10082.pdf"],"official tourism map source only")
	expect(Harbor.cell(Vector2(51.5,27.5))==Vector2i(51,27) and Harbor.cell(Vector2(-0.2,3.9))==Vector2i(-1,3) and Harbor.cell(Vector2i(4,5))==Vector2i(4,5),"cell floors")
	expect(Harbor.protected(Vector2i(30,27)) and Harbor.protected(Vector2(1.5,2.5)),"protected everywhere")

func section_terrain()->void:
	var allowed:=["water","sand","path","grass","field","stones","pier","outside"]
	var seen:={}
	for y in range(Harbor.BOUNDS.position.y-2,Harbor.BOUNDS.end.y+2):
		for x in range(Harbor.BOUNDS.position.x-2,Harbor.BOUNDS.end.x+2):
			var c:=Vector2i(x,y)
			var t:String=Harbor.terrain(c)
			seen[t]=true
			expect(allowed.has(t),"terrain value at %s"%c)
			expect(Harbor.terrain(Vector2(x+0.5,y+0.5))==t,"terrain accepts Vector2 at %s"%c)
			expect(Harbor.water(c)==(t=="water"),"water iff water role at %s"%c)
			expect(Harbor.land(c)==(t in ["sand","path","grass","field","pier"]),"land iff dry role at %s"%c)
			expect((t=="outside")==(not Harbor.BOUNDS.has_point(c)),"outside iff beyond bounds at %s"%c)
			if t in ["water","stones","outside"]:
				expect(Harbor.blocked(c),"%s blocked at %s"%[t,c])
	for t in allowed:
		expect(seen.has(t),"terrain %s appears"%t)
	expect(Harbor.blocked(Vector2i(0,0)) and Harbor.blocked(Vector2i(-5,-5)) and Harbor.blocked(Vector2i(200,200)),"far outside blocked")
	expect(Harbor.terrain(Vector2i(40,35))=="grass" and Harbor.terrain(Vector2i(40,38))=="sand","grass inland, sand on the south edge")

func section_seawall()->void:
	for y in range(14,40):
		for x in range(14,19):
			expect(Harbor.terrain(Vector2i(x,y))=="water" and Harbor.water(Vector2i(x,y)) and Harbor.blocked(Vector2i(x,y)),"sea x<=18 at %d,%d"%[x,y])
		if Harbor.JETTY.has_point(Vector2i(19,y)):
			for x in range(19,22):
				expect(Harbor.terrain(Vector2i(x,y))=="pier" and not Harbor.blocked(Vector2i(x,y)),"jetty walkable at %d,%d"%[x,y])
			continue
		expect(Harbor.terrain(Vector2i(19,y))=="stones" and Harbor.blocked(Vector2i(19,y)) and not Harbor.water(Vector2i(19,y)),"seawall at x19 y%d"%y)
		var bulge:=y%4==1 or y%4==2
		var t20:String=Harbor.terrain(Vector2i(20,y))
		expect(t20=="stones" if bulge else t20=="sand" or t20=="path","scallop at x20 y%d"%y)
		if bulge:
			expect(Harbor.blocked(Vector2i(20,y)),"scallop step blocked at y%d"%y)
		expect(not Harbor.blocked(Vector2i(21,y)),"sand walk open at x21 y%d"%y)
	# Scallops alternate: both bulging and flat rows exist, so the edge is stepped rather than straight.
	var bulging:=0
	var flat:=0
	for y in range(14,40):
		if Harbor.terrain(Vector2i(20,y))=="stones":bulging+=1
		elif Harbor.terrain(Vector2i(20,y))=="sand":flat+=1
	expect(bulging>=10 and flat>=5,"scalloped steps (%d bulging, %d flat)"%[bulging,flat])
	expect(Harbor.terrain(Vector2i(20,15))=="sand" and Harbor.terrain(Vector2i(20,17))=="stones" and Harbor.terrain(Vector2i(20,18))=="stones" and Harbor.terrain(Vector2i(20,19))=="sand","scallop pattern spot checks")

func section_field_and_paths()->void:
	for y in range(23,32):
		for x in range(22,38):
			var c:=Vector2i(x,y)
			var t:String=Harbor.terrain(c)
			expect(t=="field" or t=="path","field cell %s is field or path"%c)
			expect(not Harbor.blocked(c),"field walkable at %s"%c)
	expect(Harbor.terrain(Vector2i(21,27))=="path" and Harbor.terrain(Vector2i(22,22))!="field" and Harbor.terrain(Vector2i(38,25))!="field" and Harbor.terrain(Vector2i(30,32))!="field","field edges x22..37, y23..31")
	expect(Harbor.terrain(Vector2i(30,25))=="field" and Harbor.terrain(Vector2i(22,23))=="field" and Harbor.terrain(Vector2i(37,31))=="field","field corners")
	for x in range(20,54):
		expect(Harbor.terrain(Vector2i(x,27))=="path","main lane at x%d"%x)
	expect(Harbor.terrain(Vector2i(54,27))!="path" and Harbor.terrain(Vector2i(19,27))=="stones","main lane ends")
	expect(Harbor.terrain(Vector2i(33,26))=="path" and Harbor.terrain(Vector2i(45,25))=="path" and Harbor.terrain(Vector2i(45,26))=="path","spurs")
	for key in Harbor.SITES:
		expect(Harbor.terrain(Harbor.SITES[key])=="path","site %s stands on a path"%key)
	expect(Harbor.terrain(Harbor.STATION)=="path","station on the lane")
	# Grass is allowed all around the paths.
	var grass:=0
	for y in range(14,40):
		for x in range(14,61):
			if Harbor.terrain(Vector2i(x,y))=="grass":grass+=1
	expect(grass>200,"grass around the paths (%d cells)"%grass)
	for c in [Vector2i(30,20),Vector2i(30,34),Vector2i(45,30),Vector2i(58,27),Vector2i(52,30)]:
		expect(Harbor.terrain(c)=="grass" and not Harbor.blocked(c),"grass walkable at %s"%c)

func section_footprints()->void:
	expect(Harbor.FOOTPRINTS=={"office":Rect2i(51,22,5,4),"workshop":Rect2i(42,21,6,4)},"footprints exact")
	var keys:Array=Harbor.FOOTPRINTS.keys()
	for i in keys.size():
		var a:Rect2i=Harbor.FOOTPRINTS[keys[i]]
		expect(Harbor.BOUNDS.encloses(a),"%s footprint in bounds"%keys[i])
		for j in range(i+1,keys.size()):
			expect(not a.intersects(Harbor.FOOTPRINTS[keys[j]]),"%s and %s footprints disjoint"%[keys[i],keys[j]])
		for y in range(a.position.y,a.end.y):
			for x in range(a.position.x,a.end.x):
				var c:=Vector2i(x,y)
				expect(Harbor.blocked(c),"%s footprint blocks %d,%d"%[keys[i],x,y])
				expect(Harbor.land(c),"%s footprint stands on dry ground at %s"%[keys[i],c])
		expect(Harbor.blocked(a.position) and Harbor.blocked(a.end-Vector2i(1,1)),"%s corners blocked"%keys[i])
		expect(not a.has_point(Harbor.STATION) and not a.has_point(Harbor.cell(Harbor.ARRIVAL)),"%s clear of station/arrival"%keys[i])
		for key in Harbor.SITES:
			expect(not a.has_point(Harbor.SITES[key]),"site %s outside %s footprint"%[key,keys[i]])
		# The ring around each footprint is open (can be walked around).
		for y in range(a.position.y-1,a.end.y+1):
			for x in range(a.position.x-1,a.end.x+1):
				var ring:=Vector2i(x,y)
				if not a.has_point(ring):
					expect(not Harbor.blocked(ring),"ring cell %s around %s is open"%[ring,keys[i]])
	for key in ["office","workshop","craft","wind","field"]:
		expect(Harbor.LABELS.has(key) and not str(Harbor.LABELS[key]).is_empty(),"label %s"%key)
	expect(Harbor.blocked(Vector2(44.5,22.5)) and Harbor.blocked(Vector2(53.5,23.5)),"inside footprints blocked (Vector2)")

func section_bfs()->void:
	var reach:=flood(Harbor.STATION)
	expect(not Harbor.blocked(Harbor.STATION) and Harbor.land(Harbor.STATION) and not Harbor.water(Harbor.STATION),"station dry and open")
	expect(reach.has(Harbor.cell(Harbor.ARRIVAL)) and not Harbor.blocked(Harbor.ARRIVAL),"arrival connected and open")
	for key in Harbor.SITES:
		var s:Vector2i=Harbor.SITES[key]
		expect(reach.has(s) and Harbor.land(s) and not Harbor.water(s) and not Harbor.blocked(s),"%s site connected, dry, open"%key)
	for c in reach:
		expect(Harbor.land(c) and not Harbor.water(c) and Harbor.terrain(c)!="stones","reached cell %s is dry and off the seawall"%c)
		expect(Harbor.BOUNDS.has_point(c),"reached cell %s inside bounds"%c)
	var open_cells:=0
	for y in range(Harbor.BOUNDS.position.y,Harbor.BOUNDS.end.y):
		for x in range(Harbor.BOUNDS.position.x,Harbor.BOUNDS.end.x):
			if not Harbor.blocked(Vector2i(x,y)):open_cells+=1
	expect(open_cells==reach.size(),"all open cells are one component (%d vs %d)"%[open_cells,reach.size()])
	# The sea and seawall cannot be reached, apart from the walkable jetty.
	for c in reach:
		expect(c.x>=20 or Harbor.JETTY.has_point(c),"sea and seawall unreachable %s"%c)
	# Path-only walk: every site is joined by cells that are all path terrain.
	var lane:=true
	for x in range(25,53):
		if Harbor.terrain(Vector2i(x,27))!="path":lane=false
	expect(lane,"lane joins field, wind and station")
	expect(Harbor.terrain(Vector2i(33,26))=="path" and Harbor.terrain(Vector2i(33,27))=="path","wind spur joins lane")
	expect(Harbor.terrain(Vector2i(45,26))=="path" and Harbor.terrain(Vector2i(45,27))=="path","craft spur joins lane")

func section_wrong_spots()->void:
	# Spots that must never be walkable or interactive: sea, seawall, scallop steps, building bodies, outside.
	var reach_flood:=flood(Harbor.STATION)
	for c in [Vector2i(18,27),Vector2i(14,14),Vector2i(19,27),Vector2i(19,20),Vector2i(20,25),Vector2i(20,26),Vector2i(20,29),Vector2i(52,23),Vector2i(44,22),Vector2i(61,27),Vector2i(40,40),Vector2i(40,13)]:
		expect(Harbor.blocked(c),"wrong spot %s is blocked"%c)
		expect(not reach_flood.has(c),"wrong spot %s unreachable"%c)
		expect(Harbor.points(Vector2(c)+Vector2(0.5,0.5)).is_empty(),"wrong spot %s has no interaction"%c)
	# Interactions are by site only: neighbouring cells of different sites do not leak keys.
	expect(not Harbor.points(Vector2(25.5,27.5)).has("nanliao:wind") and not Harbor.points(Vector2(25.5,27.5)).has("nanliao:craft"),"field spot has only field")
	expect(not Harbor.points(Vector2(33.5,26.5)).has("nanliao:field") and not Harbor.points(Vector2(33.5,26.5)).has("nanliao:craft"),"wind spot has only wind")
	expect(not Harbor.points(Vector2(45.5,25.5)).has("nanliao:field") and not Harbor.points(Vector2(45.5,25.5)).has("nanliao:wind"),"craft spot has only craft")
	# The old Pingxi/Dongshi sites are not valid here.
	for stale in ["paper","square","lookout","boat","shed","racks","office","workshop"]:
		expect(not Harbor.SITES.has(stale),"%s is not a site"%stale)
	# Sea side positions get nothing even right beside the field site.
	expect(Harbor.points(Vector2(18.5,27.5)).is_empty() and Harbor.points(Vector2(19.5,27.5)).is_empty(),"nothing from the sea wall")

func section_points()->void:
	for key in Harbor.SITES:
		var center:=Vector2(Harbor.SITES[key])+Vector2(0.5,0.5)
		var got:Dictionary=Harbor.points(center)
		expect(got.has("nanliao:"+key) and got["nanliao:"+key]==center,"points at %s center"%key)
		expect(Harbor.points(center+Vector2(2.5,0)).has("nanliao:"+key),"points within reach of %s"%key)
		expect(not Harbor.points(center+Vector2(2.7,0)).has("nanliao:"+key),"points beyond reach of %s"%key)
	expect(Harbor.points(Harbor.ARRIVAL).is_empty(),"nothing near the arrival")
	expect(Harbor.points(Vector2(30,37)).is_empty(),"nothing in the south grass")
	expect(Harbor.points(Vector2(38.5,27.5)).is_empty(),"nothing between wind and craft")
	for k in Harbor.points(Vector2(33.5,26.5)):
		expect(str(k).begins_with(Harbor.POINT_PREFIX),"point key prefixed")

func section_copy()->void:
	expect(Harbor.ORDER==["craft","wind","field"],"order")
	expect(Harbor.CASE.size()==Harbor.ORDER.size(),"one case per order key")
	for i in Harbor.CASE.size():
		var entry:Dictionary=Harbor.CASE[i]
		expect(entry.keys().size()==3 and entry.has("title") and entry.has("text") and entry.has("next"),"case %d keys"%i)
		expect(not str(entry.title).is_empty() and not str(entry.text).is_empty(),"case %d non-empty"%i)
		var expected_next:String=Harbor.ORDER[i+1] if i+1<Harbor.ORDER.size() else ""
		expect(entry.next==expected_next,"case %d next"%i)
		expect(Harbor.ORDER[i] in Harbor.SITES,"order key %s is a site"%Harbor.ORDER[i])
		var digits:=RegEx.create_from_string("[0-9０-９]|[一二三四五六七八九十百千]{2,}")
		expect(digits.search(str(entry.text))==null,"case %d has no figures"%i)
		for banned in ["年","日治","清代","世紀","最早","第一","唯一","全台","聞名","著名","創立","興建","建於"]:
			expect(not str(entry.text).contains(banned),"case %d avoids '%s'"%[i,banned])
	var json:=JSON.stringify([Harbor.CASE,Harbor.LABELS,Harbor.NAME])
	expect(not json.contains("http") and not json.contains("taiwan.net"),"no URLs inside player-facing copy")

func section_no_state()->void:
	var file:=FileAccess.open(SOURCE_PATH,FileAccess.READ)
	expect(file!=null,"script source readable")
	if file==null:return
	var source:=file.get_as_text()
	expect(source.begins_with("extends RefCounted"),"pure RefCounted module")
	for line in source.split("\n"):
		expect(not line.begins_with("var ") and not line.contains("signal "),"no module-level state: %s"%line)
	for banned in ["Node","preload(","load(","randi","randf","FileAccess"]:
		expect(not source.contains(banned),"module stays free of '%s'"%banned)
