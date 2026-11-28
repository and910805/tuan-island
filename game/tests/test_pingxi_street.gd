extends SceneTree
## Rule tests for res://scripts/pingxi_street.gd (平溪十分): geometry, BFS reachability, collision, copy boundary.
const Street=preload("res://scripts/pingxi_street.gd")
const SOURCE_PATH:="res://scripts/pingxi_street.gd"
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
	section_footprints()
	section_bfs()
	section_collision()
	section_points()
	section_copy()
	section_no_state()
	print("PINGXI_STREET_TESTS checks=%d failures=%d"%[checks,failures])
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
			if seen.has(nxt) or Street.blocked(nxt):continue
			seen[nxt]=true
			queue.append(nxt)
	return seen

func section_api()->void:
	expect(Street.REGION=="pingxi" and Street.NAME=="新北・平溪十分","region and name")
	expect(Street.BOUNDS==Rect2i(16,13,43,28),"bounds")
	expect(Street.STATION==Vector2i(21,25) and Street.ARRIVAL==Vector2(22.5,25.5),"station and arrival")
	expect(Street.POINT_PREFIX=="pingxi:" and is_equal_approx(Street.REACH,2.6),"prefix and reach")
	expect(Street.LONLAT==Vector2(121.775,25.041),"lonlat")
	expect(Street.SITES=={"paper":Vector2i(32,25),"square":Vector2i(43,28),"lookout":Vector2i(52,25)},"sites")
	expect(Street.cell(Vector2(22.5,25.5))==Vector2i(22,25) and Street.cell(Vector2(-0.2,3.9))==Vector2i(-1,3) and Street.cell(Vector2i(4,5))==Vector2i(4,5),"cell floors")
	expect(Street.protected(Vector2i(30,25)) and Street.protected(Vector2(1.5,2.5)),"protected everywhere")

func section_terrain()->void:
	var allowed:=["hill","grass","path","rail","plaza","river","cliff"]
	var seen:={}
	for y in range(Street.BOUNDS.position.y-2,Street.BOUNDS.end.y+2):
		for x in range(Street.BOUNDS.position.x-2,Street.BOUNDS.end.x+2):
			var c:=Vector2i(x,y)
			var t:String=Street.terrain(c)
			seen[t]=true
			expect(allowed.has(t),"terrain value at %s"%c)
			expect(Street.terrain(Vector2(x+0.5,y+0.5))==t,"terrain accepts Vector2 at %s"%c)
			expect(Street.water(c)==(t=="river"),"water iff river at %s"%c)
			expect(Street.land(c)==(t in ["grass","path","plaza"]),"land iff dry terrain at %s"%c)
	for t in allowed:
		expect(seen.has(t),"terrain %s appears"%t)
	for x in range(18,54):
		expect(Street.terrain(Vector2i(x,18))=="rail" and Street.blocked(Vector2i(x,18)),"rail blocked at x%d"%x)
	expect(not Street.blocked(Vector2i(20,19)) and Street.terrain(Vector2i(20,17))=="hill" and Street.blocked(Vector2i(20,17)),"hillside north of the rail is blocked")
	for y in range(13,41):
		for x in range(55,59):
			if Street.terrain(Vector2i(x,y))=="river":
				expect(Street.water(Vector2i(x,y)) and Street.blocked(Vector2i(x,y)) and not Street.land(Vector2i(x,y)),"river blocked at %d,%d"%[x,y])
	expect(Street.water(Vector2i(55,25)) and Street.water(Vector2i(58,25)) and not Street.water(Vector2i(54,25)),"river starts at x55")
	for corner in [Vector2i(16,13),Vector2i(58,13),Vector2i(16,40),Vector2i(58,40)]:
		expect(Street.terrain(corner)=="cliff" and Street.blocked(corner),"corner cliff %s"%corner)
	expect(Street.terrain(Vector2i(15,25))=="cliff" and Street.terrain(Vector2i(59,25))=="cliff" and Street.terrain(Vector2i(30,41))=="cliff","outside bounds is cliff")

func section_footprints()->void:
	expect(Street.FOOTPRINTS=={"station":Rect2i(19,20,7,4),"paper":Rect2i(29,21,6,4),"square":Rect2i(42,29,4,2),"lookout":Rect2i(52,26,3,2)},"footprints exact")
	var keys:Array=Street.FOOTPRINTS.keys()
	for i in keys.size():
		var a:Rect2i=Street.FOOTPRINTS[keys[i]]
		expect(Street.BOUNDS.encloses(a),"%s footprint in bounds"%keys[i])
		for j in range(i+1,keys.size()):
			expect(not a.intersects(Street.FOOTPRINTS[keys[j]]),"%s and %s footprints disjoint"%[keys[i],keys[j]])
		for y in range(a.position.y,a.end.y):
			for x in range(a.position.x,a.end.x):
				expect(Street.blocked(Vector2i(x,y)),"%s footprint blocks %d,%d"%[keys[i],x,y])
				expect(not Street.terrain(Vector2i(x,y)) in ["rail","river","cliff"],"%s footprint stands on dry ground"%keys[i])
		expect(not a.has_point(Street.STATION) and not a.has_point(Street.cell(Street.ARRIVAL)),"%s footprint clear of station/arrival"%keys[i])
	for key in Street.SITES:
		for fp in Street.FOOTPRINTS.values():
			expect(not fp.has_point(Street.SITES[key]),"site %s outside footprints"%key)
	expect(Street.FOOTPRINTS.keys().size()==4 and Street.FOOTPRINTS.has("station"),"four footprints")
	for key in ["station","paper","square","lookout"]:
		expect(Street.LABELS.has(key) and not str(Street.LABELS[key]).is_empty(),"label %s"%key)

func section_bfs()->void:
	var reach:=flood(Street.STATION)
	expect(not Street.blocked(Street.STATION) and Street.land(Street.STATION) and not Street.water(Street.STATION),"station dry and open")
	expect(reach.has(Street.cell(Street.ARRIVAL)) and not Street.blocked(Street.ARRIVAL),"arrival connected and open")
	for key in Street.SITES:
		var s:Vector2i=Street.SITES[key]
		expect(reach.has(s) and Street.land(s) and not Street.water(s) and not Street.blocked(s),"%s site connected, dry, open"%key)
	for c in reach:
		expect(Street.land(c) and not Street.water(c) and Street.terrain(c)!="rail","reached cell %s is dry and off the rail"%c)
	# Every land cell outside footprints south of the rail is one component (no stranded pockets).
	var open_south:=0
	for y in range(19,41):
		for x in range(16,59):
			if not Street.blocked(Vector2i(x,y)):open_south+=1
	expect(open_south==reach.size(),"all open cells south of the rail are connected (%d vs %d)"%[open_south,reach.size()])
	# Footprint neighbours are walkable so every site can be approached on foot.
	var pairs:={}
	for key in Street.SITES:
		pairs[key]=true
	expect(reach.has(Vector2i(32,25)) and reach.has(Vector2i(43,28)) and reach.has(Vector2i(52,25)),"explicit site reach")
	# Nothing north of the rail is reachable.
	for c in reach:
		expect(c.y>18,"nothing reachable at or north of the rail row %s"%c)

func section_collision()->void:
	expect(Street.blocked(Vector2(30.5,22.5)) and Street.blocked(Vector2(43.5,29.5)) and Street.blocked(Vector2(53.5,26.5)) and Street.blocked(Vector2(22.5,21.5)),"inside footprints blocked (Vector2)")
	expect(not Street.blocked(Vector2(32.5,25.5)) and not Street.blocked(Vector2(43.5,28.5)) and not Street.blocked(Vector2(52.5,25.5)),"site cells open (Vector2)")
	for key in Street.FOOTPRINTS:
		var a:Rect2i=Street.FOOTPRINTS[key]
		expect(Street.blocked(a.position) and Street.blocked(a.end-Vector2i(1,1)),"%s corners blocked"%key)
	expect(not Street.blocked(Vector2i(28,22)) and not Street.blocked(Vector2i(35,22)) and not Street.blocked(Vector2i(41,29)) and not Street.blocked(Vector2i(46,29)),"cells beside footprints are open")
	expect(Street.blocked(Vector2i(0,0)) and Street.blocked(Vector2i(-5,-5)) and Street.blocked(Vector2i(200,200)),"far outside blocked")
	expect(Street.terrain(Vector2i(43,27))=="plaza" and Street.terrain(Vector2i(25,25))=="path" and Street.terrain(Vector2i(30,35))=="grass","path, plaza, grass terrain")

func section_points()->void:
	for key in Street.SITES:
		var center:=Vector2(Street.SITES[key])+Vector2(0.5,0.5)
		var got:Dictionary=Street.points(center)
		expect(got.has("pingxi:"+key) and got["pingxi:"+key]==center,"points at %s center"%key)
		expect(Street.points(center+Vector2(2.5,0)).has("pingxi:"+key),"points within reach of %s"%key)
		expect(not Street.points(center+Vector2(2.7,0)).has("pingxi:"+key),"points beyond reach of %s"%key)
	expect(Street.points(Street.ARRIVAL).is_empty(),"nothing near the arrival")
	expect(Street.points(Vector2(30,38)).is_empty(),"nothing in the south grass")
	for k in Street.points(Vector2(32.5,25.5)):
		expect(str(k).begins_with(Street.POINT_PREFIX),"point key prefixed")

func section_copy()->void:
	expect(Street.ORDER==["paper","square","lookout"],"order")
	expect(Street.CASE.size()==Street.ORDER.size(),"one case per order key")
	var fact_hits:=0
	for i in Street.CASE.size():
		var entry:Dictionary=Street.CASE[i]
		expect(entry.keys().size()==3 and entry.has("title") and entry.has("text") and entry.has("next"),"case %d keys"%i)
		expect(not str(entry.title).is_empty() and not str(entry.text).is_empty(),"case %d non-empty"%i)
		var expected_next:String=Street.ORDER[i+1] if i+1<Street.ORDER.size() else ""
		expect(entry.next==expected_next,"case %d next"%i)
		expect(Street.ORDER[i] in Street.SITES,"order key %s is a site"%Street.ORDER[i])
		var text:String=entry.text
		var narrative:=text.replace(Street.FACT,"")
		if text.contains(Street.FACT):fact_hits+=1
		# Boundary: narrative parts hold no dates, figures or superlatives; history lives only in FACT.
		var digits:=RegEx.create_from_string("[0-9０-９一二三四五六七八九十百千]{2,}|[0-9０-９]")
		expect(digits.search(narrative)==null,"case %d narrative has no figures"%i)
		for banned in ["年","日治","清代","世紀","最早","第一","唯一","全台","聞名","著名","開採","礦工","天燈","創立","興建","建於"]:
			expect(not narrative.contains(banned),"case %d narrative avoids '%s'"%[i,banned])
	expect(fact_hits==1 and str(Street.CASE[2].text).contains(Street.FACT),"the documented fact appears exactly once, at the lookout")
	expect(Street.FACT.contains("煤") and Street.FACT.contains("支線") and Street.FACT.contains("雙月台"),"fact covers coal, branch line, double platform")
	expect(Street.FACT.count("；")==1 and Street.FACT.count("。")==1,"fact is two flat clauses in one sentence")
	for banned in ["年","日治","世紀","最","第一","唯一","全台","公里","噸"]:
		expect(not Street.FACT.contains(banned),"fact avoids '%s'"%banned)
	expect(Street.SOURCES==["https://newtaipei.travel/zh-tw/tour/21","https://newtaipei.travel/zh-tw/attractions/detail/110699"],"only the two documented sources")
	var json:=JSON.stringify([Street.CASE,Street.LABELS,Street.NAME])
	expect(not json.contains("http") and not json.contains("newtaipei"),"no URLs inside player-facing copy")

func section_no_state()->void:
	var file:=FileAccess.open(SOURCE_PATH,FileAccess.READ)
	expect(file!=null,"script source readable")
	if file==null:return
	var source:=file.get_as_text()
	expect(source.begins_with("extends RefCounted"),"pure RefCounted module")
	for line in source.split("\n"):
		expect(not line.begins_with("var ") and not line.begins_with("\tvar _state") and not line.contains("signal "),"no module-level state: %s"%line)
	for banned in ["activity","Node","preload(","load(","train","Train","building","resource"]:
		expect(not source.contains(banned),"module stays free of '%s'"%banned)
