extends SceneTree
## Edge walls/windows as support for wall-mounted fixtures: WallFixtures.has_support /
## has_tool_board_support with an edges layer, WallFixtures.removal_problem (pure), and the real
## EdgeConstruction.apply remove path (rejected without refund, allowed once nothing hangs there).
## Not run by the author (no shell); EdgeConstruction.apply is called directly on a real World, so it
## does not depend on World.act wiring.
const World=preload("res://scripts/world.gd")
const WF=preload("res://scripts/wall_fixtures.gd")
const EC=preload("res://scripts/edge_construction.gd")
const A:="tok-edgefix-alice"
const B:="tok-edgefix-bob"
const AT:=Vector2i(30,40)

var checks:=0
var failures:=0

func expect(value:bool,message:String)->void:
	checks+=1
	if not value:
		failures+=1
		push_error("FAIL "+message)

func _initialize()->void:call_deferred("run")

func run()->void:
	test_has_support()
	test_tool_board_support()
	test_removal_problem()
	test_real_remove()
	test_door_plaque_pure()
	test_door_plaque_edge_door()
	test_door_plaque_legacy_door()
	test_door_plaque_undo()
	test_door_plaque_save()
	test_door_plaque_blueprint()
	test_tabletop_plaque_unchanged()
	print("EDGE_WALL_FIXTURE_TESTS checks=%d failures=%d"%[checks,failures])
	quit(1 if failures>0 else 0)

func edge(type:String,owner:String=A)->Dictionary:
	return {"type":type,"owner":owner}

func prop(kind:String,owner:String=A)->Dictionary:
	return {"type":kind,"owner":owner,"items":{}}

func k(c:Vector2i)->String:
	return "%d,%d"%[c.x,c.y]

func test_has_support()->void:
	var north:=WF.north_edge_id(AT)
	expect(north=="30,40,N","north edge id of the anchor")
	expect(not WF.has_support({},AT,A),"nothing supports by default")
	expect(not WF.has_support({},AT,A,"",{}),"empty edges do not support")
	expect(WF.has_support({},AT,A,"",{north:edge("edge_wall")}),"own edge wall supports an ordinary fixture")
	expect(not WF.has_support({},AT,A,"",{north:edge("edge_wall",B)}),"another owner's edge wall does not")
	expect(not WF.has_support({},AT,A,"",{north:edge("edge_window")}),"edge window does not support a wall fixture")
	expect(not WF.has_support({},AT,A,"",{north:{"type":"edge_door","owner":A,"open":false}}),"edge door never supports")
	expect(not WF.has_support({},AT,A,WF.LIFEBUOY,{"30,41,N":edge("edge_wall")}),"edge south of the anchor does not count")
	expect(not WF.has_support({},AT,A,"",{"29,40,N":edge("edge_wall")}),"edge of the neighbouring column does not count")
	expect(not WF.has_support({},AT,A,"",{"30,40,W":edge("edge_wall")}),"vertical edge does not count")
	expect(WF.has_support({},AT,A,WF.BAMBOO_CURTAIN,{north:edge("edge_window")}),"own edge window supports a bamboo curtain")
	expect(not WF.has_support({},AT,A,WF.BAMBOO_CURTAIN,{north:edge("edge_wall")}),"edge wall does not support a bamboo curtain")
	expect(not WF.has_support({},AT,A,WF.BAMBOO_CURTAIN,{north:edge("edge_window",B)}),"foreign edge window does not support a curtain")
	expect(WF.has_support({k(AT+Vector2i.UP):{"type":"wall","owner":A}},AT,A),"legacy tile wall still supports")
	expect(WF.has_support({k(AT+Vector2i.UP):{"type":"window","owner":A}},AT,A,WF.BAMBOO_CURTAIN),"legacy tile window still supports a curtain")
	expect(not WF.has_support({k(AT+Vector2i.UP):{"type":"wall","owner":B}},AT,A),"legacy tile of another owner still fails")
	expect(not WF.has_support({k(AT+Vector2i.UP):{"type":"wall","owner":A}},AT,A,WF.BAMBOO_CURTAIN),"legacy wall still not a curtain support")

func test_tool_board_support()->void:
	var right:=AT+Vector2i.RIGHT
	var wall_tile:={k(AT+Vector2i.UP):{"type":"wall","owner":A}}
	var both:={WF.north_edge_id(AT):edge("edge_wall"),WF.north_edge_id(right):edge("edge_wall")}
	expect(WF.has_tool_board_support({},AT,A,both),"two edge walls support a tool board")
	expect(WF.has_tool_board_support(wall_tile,AT,A,{WF.north_edge_id(right):edge("edge_wall")}),"tile + edge (mixed) supports a tool board")
	var tile_right:={k(right+Vector2i.UP):{"type":"wall","owner":A}}
	expect(WF.has_tool_board_support(tile_right,AT,A,{WF.north_edge_id(AT):edge("edge_wall")}),"edge + tile (mixed) supports a tool board")
	expect(not WF.has_tool_board_support({},AT,A,{WF.north_edge_id(AT):edge("edge_wall")}),"one half alone is not enough")
	expect(not WF.has_tool_board_support({},AT,A,{WF.north_edge_id(AT):edge("edge_wall"),WF.north_edge_id(right):edge("edge_wall",B)}),"foreign second half rejected")
	expect(not WF.has_tool_board_support({},AT,A,{WF.north_edge_id(AT):edge("edge_wall"),WF.north_edge_id(right):edge("edge_window")}),"window half rejected")
	expect(WF.has_tool_board_support({k(AT+Vector2i.UP):{"type":"wall","owner":A},k(right+Vector2i.UP):{"type":"wall","owner":A}},AT,A),"legacy two-wall board still works without edges arg")

func test_removal_problem()->void:
	var right:=AT+Vector2i.RIGHT
	var id:=WF.north_edge_id(AT)
	var edges:={id:edge("edge_wall")}
	expect(WF.removal_problem({},edges,id)=="","no prop: removal allowed")
	for kind in [WF.CHIME,WF.LIGHT,WF.LIFEBUOY,WF.BARK_FRAME,WF.HOME_SIGN,WF.WATER_LISTENING_CHIME]:
		expect(WF.removal_problem({k(AT):prop(kind)},edges,id)==WF.REMOVE_MESSAGE,"%s on the edge wall blocks removal"%kind)
	expect(WF.removal_problem({k(AT):prop(WF.LIFEBUOY,B)},edges,id)=="","a prop of another owner is not carried by this edge")
	expect(WF.removal_problem({k(AT):{"type":"chest","owner":A}},edges,id)=="","ordinary object is not mounted")
	expect(WF.removal_problem({k(AT):prop(WF.LIFEBUOY)},edges,"not-a-key")=="","bad id: no problem")
	expect(WF.removal_problem({k(AT):prop(WF.LIFEBUOY)},{id:edge("edge_wall")},"30,40,W")=="","vertical edge never carries a prop")
	expect(WF.removal_problem({k(AT):prop(WF.LIFEBUOY)},{},id)=="","missing edge row: nothing to strand")
	expect(WF.removal_problem({k(AT):prop(WF.LIFEBUOY)},{id:edge("edge_door")},id)=="","a door row never carried it")
	expect(WF.removal_problem({k(AT):prop(WF.LIFEBUOY),k(AT+Vector2i.UP):{"type":"wall","owner":A}},edges,id)=="","same-owner legacy wall substitutes")
	expect(WF.removal_problem({k(AT):prop(WF.LIFEBUOY),k(AT+Vector2i.UP):{"type":"wall","owner":B}},edges,id)==WF.REMOVE_MESSAGE,"foreign legacy wall is no substitute")
	expect(WF.removal_problem({k(AT):prop(WF.LIFEBUOY),k(AT+Vector2i.UP):{"type":"window","owner":A}},edges,id)==WF.REMOVE_MESSAGE,"legacy window is no wall substitute")
	# Another edge elsewhere does not count as a substitute (only the removed edge is the support).
	expect(WF.removal_problem({k(AT):prop(WF.LIFEBUOY)},{id:edge("edge_wall"),"31,40,N":edge("edge_wall")},id)==WF.REMOVE_MESSAGE,"neighbour edge does not carry this prop")
	# Bamboo curtains live on windows.
	var window_edges:={id:edge("edge_window")}
	expect(WF.removal_problem({k(AT):prop(WF.BAMBOO_CURTAIN)},window_edges,id)==WF.CURTAIN_REMOVE_MESSAGE,"curtain blocks edge window removal")
	expect(WF.removal_problem({k(AT):prop(WF.BAMBOO_CURTAIN)},edges,id)=="","curtain is not carried by an edge wall")
	expect(WF.removal_problem({k(AT):prop(WF.LIFEBUOY)},window_edges,id)=="","wall fixture is not carried by an edge window")
	expect(WF.removal_problem({k(AT):prop(WF.BAMBOO_CURTAIN),k(AT+Vector2i.UP):{"type":"window","owner":A}},window_edges,id)=="","legacy window substitutes for the curtain")
	# Tool board: a record on either half blocks that half's edge.
	var board:={k(AT):{"type":WF.TOOL_BOARD,"owner":A,"tool_board_part":0,WF.TOOL_BOARD_FIELD:["hoe","axe"]},k(right):{"type":WF.TOOL_BOARD,"owner":A,"tool_board_part":1}}
	var board_edges:={id:edge("edge_wall"),WF.north_edge_id(right):edge("edge_wall")}
	expect(WF.removal_problem(board,board_edges,id)==WF.REMOVE_MESSAGE,"left board half blocks its edge")
	expect(WF.removal_problem(board,board_edges,WF.north_edge_id(right))==WF.REMOVE_MESSAGE,"right board half blocks its edge")
	var mixed:=board.duplicate(true)
	mixed[k(right+Vector2i.UP)]={"type":"wall","owner":A}
	expect(WF.removal_problem(mixed,board_edges,WF.north_edge_id(right))=="","legacy wall behind the right half allows removing that edge")
	expect(WF.removal_problem(mixed,board_edges,id)==WF.REMOVE_MESSAGE,"left half still has only the edge")

func new_world()->World:
	var w:=World.new()
	w.add_player(A,"Alice")
	w.add_player(B,"Bob")
	for t in [A,B]:w.state.players[t].inventory={"wood":100,"fiber":20,"glass":5}
	w.save_path=OS.get_user_data_dir().path_join("edge-wall-fixture-test.json")
	return w

func place_player(w:World,token:String)->void:
	# Midpoint of the north edge of AT is (x+0.5, y); stand next to it.
	w.state.players[token].x=AT.x+0.5
	w.state.players[token].y=AT.y+0.5

func test_real_remove()->void:
	var w:=new_world()
	place_player(w,A)
	var id:=WF.north_edge_id(AT)
	w.state.edges[id]=edge("edge_wall")
	w.state.objects[k(AT)]=prop(WF.LIFEBUOY)
	var wood_before:=int(w.state.players[A].inventory.wood)
	var result:Dictionary=EC.apply(w,A,EC.REMOVE,AT,"0")
	expect(not result.get("ok",false),"real remove rejected while a fixture hangs on the edge wall")
	expect(str(result.get("message",""))==WF.REMOVE_MESSAGE,"rejection explains the fixture must come off first")
	expect(w.state.edges.has(id),"rejected removal keeps the edge")
	expect(int(w.state.players[A].inventory.wood)==wood_before,"rejected removal pays no refund")
	# A legacy wall of the same owner substitutes.
	w.state.objects[k(AT+Vector2i.UP)]={"type":"wall","owner":A}
	result=EC.apply(w,A,EC.REMOVE,AT,"0")
	expect(result.get("ok",false) and not w.state.edges.has(id),"real remove allowed when a legacy wall substitutes")
	expect(int(w.state.players[A].inventory.wood)==wood_before+3,"allowed removal refunds exactly")
	# Fixture taken down: removal is allowed.
	w.state.objects.erase(k(AT+Vector2i.UP))
	w.state.edges[id]=edge("edge_wall")
	w.state.objects.erase(k(AT))
	result=EC.apply(w,A,EC.REMOVE,AT,"0")
	expect(result.get("ok",false) and not w.state.edges.has(id),"real remove allowed once nothing hangs there")
	# Curtain on an edge window.
	w.state.edges[id]=edge("edge_window")
	w.state.objects[k(AT)]=prop(WF.BAMBOO_CURTAIN)
	var glass_before:=int(w.state.players[A].inventory.glass)
	result=EC.apply(w,A,EC.REMOVE,AT,"0")
	expect(not result.get("ok",false) and str(result.get("message",""))==WF.CURTAIN_REMOVE_MESSAGE,"real remove of a curtained edge window rejected")
	expect(w.state.edges.has(id) and int(w.state.players[A].inventory.glass)==glass_before,"curtained window stays, no refund")

# ------------------------------------------------------------------ chapter 19 door plaque --

const PLAQUE:=WF.DOOR_PLAQUE
const ITEM:="xingang_ceramic_plaque"
const FIELD:="xingang_plaque_design"
## Row of the hung plaque (south of the door row); x is chosen per scenario. Cleared of trees below.
const ROW:=36
var serial:=0

func plaque_world(cells:Array)->World:
	var w:=new_world()
	w.state.players[A].inventory[ITEM]=1
	w.state.players[A][FIELD]="12"
	for c:Vector2i in cells:
		for r in [c,c+Vector2i.UP]:w.state.removed[k(r)]=true
	return w

func pose_at(w:World,token:String,c:Vector2i)->void:
	for t in w.state.players:
		var who:Dictionary=w.state.players[t]
		who.x=(c.x+0.5) if t==token else 2.5
		who.y=(c.y+1.4) if t==token else 2.5

func act(w:World,token:String,action:String,c:Vector2i,extra:="")->Dictionary:
	pose_at(w,token,c)
	serial+=1
	return w.act(token,"plaque-%d"%serial,action,c,extra)

func bag(w:World,token:String=A)->int:
	return int(w.state.players[token].inventory.get(ITEM,0))

func edge_door(w:World,c:Vector2i,token:String=A)->bool:
	return act(w,token,"build_edge",c,"edge_door|0").get("ok",false)

func test_door_plaque_pure()->void:
	var north:=WF.north_edge_id(AT)
	var door_edge:={north:{"type":"edge_door","owner":A,"open":false}}
	expect(PLAQUE in WF.KINDS and WF.support_type(PLAQUE)=="door","door plaque is a wall fixture whose support is a door")
	expect(World.BUILD.has(PLAQUE) and World.BUILD[PLAQUE].get(ITEM)==1 and World.BUILD[PLAQUE].size()==2,"recipe is exactly the one ordinary plaque (plus its name)")
	expect(World.BUILD[PLAQUE].name=="門掛・新港彩陶牌","Traditional Chinese build entry name")
	expect(WF.has_support({},AT,A,PLAQUE,door_edge),"own canonical edge door supports the plaque")
	expect(WF.has_support({},AT,A,PLAQUE,{north:{"type":"edge_door","owner":A,"open":true}}),"an open edge door still supports it")
	expect(not WF.has_support({},AT,A,PLAQUE,{north:{"type":"edge_door","owner":B,"open":false}}),"foreign edge door does not")
	expect(not WF.has_support({},AT,A,PLAQUE,{north:edge("edge_wall")}),"edge wall does not")
	expect(not WF.has_support({},AT,A,PLAQUE,{north:edge("edge_window")}),"edge window does not")
	expect(not WF.has_support({},AT,A,PLAQUE,{"30,40,W":{"type":"edge_door","owner":A,"open":false}}),"vertical door edge does not")
	expect(not WF.has_support({},AT,A,PLAQUE,{"30,41,N":{"type":"edge_door","owner":A,"open":false}}),"edge south of the cell does not")
	expect(not WF.has_support({},AT,A,PLAQUE,{"31,40,N":{"type":"edge_door","owner":A,"open":false}}),"edge of the neighbouring column does not")
	expect(WF.has_support({k(AT+Vector2i.UP):{"type":"door","owner":A,"open":false}},AT,A,PLAQUE),"legacy door tile supports it")
	expect(WF.has_support({k(AT+Vector2i.UP):{"type":"door","owner":A,"open":true}},AT,A,PLAQUE),"an open legacy door tile still supports it")
	expect(not WF.has_support({k(AT+Vector2i.UP):{"type":"door","owner":B}},AT,A,PLAQUE),"foreign legacy door does not")
	expect(not WF.has_support({k(AT+Vector2i.UP):{"type":"wall","owner":A}},AT,A,PLAQUE),"legacy wall does not")
	expect(not WF.has_support({k(AT+Vector2i.UP):{"type":"window","owner":A}},AT,A,PLAQUE),"legacy window does not")
	expect(not WF.has_support({},AT,A,WF.LIFEBUOY,door_edge) and not WF.has_support({k(AT+Vector2i.UP):{"type":"door","owner":A}},AT,A,WF.LIFEBUOY),"a door still never carries an ordinary wall fixture")
	expect(not WF.has_support({k(AT+Vector2i.UP):{"type":"door","owner":A}},AT,A,WF.BAMBOO_CURTAIN),"nor a bamboo curtain")
	# Removing the supporting edge door / legacy door.
	var id:=north
	expect(WF.removal_problem({k(AT):prop(PLAQUE)},door_edge,id)==WF.DOOR_REMOVE_MESSAGE,"plaque blocks removing its edge door")
	expect(WF.removal_problem({k(AT):prop(PLAQUE,B)},door_edge,id)=="","a foreign plaque is not carried by this door")
	expect(WF.removal_problem({k(AT):prop(PLAQUE)},{id:edge("edge_wall")},id)=="","a plaque is not carried by an edge wall")
	expect(WF.removal_problem({k(AT):prop(WF.LIFEBUOY)},door_edge,id)=="","a wall fixture is not carried by an edge door")
	expect(WF.removal_problem({k(AT):prop(PLAQUE),k(AT+Vector2i.UP):{"type":"door","owner":A}},door_edge,id)=="","a same-owner legacy door substitutes for the edge door")
	expect(WF.removal_problem({k(AT):prop(PLAQUE),k(AT+Vector2i.UP):{"type":"wall","owner":A}},door_edge,id)==WF.DOOR_REMOVE_MESSAGE,"a legacy wall is no substitute")
	expect(WF.tile_removal_problem({k(AT):prop(PLAQUE)},AT+Vector2i.UP,"door")==WF.DOOR_REMOVE_MESSAGE,"legacy door removal is blocked while the plaque hangs")
	expect(WF.tile_removal_problem({k(AT):prop(PLAQUE)},AT+Vector2i.UP,"wall")=="" and WF.tile_removal_problem({k(AT):prop(PLAQUE)},AT+Vector2i.UP,"window")=="","wall and window removal ignore the plaque")
	expect(WF.tile_removal_problem({k(AT):prop(WF.LIFEBUOY)},AT+Vector2i.UP,"wall")==WF.REMOVE_MESSAGE,"wall fixtures still block wall removal")
	expect(WF.tile_removal_problem({k(AT):prop(WF.BAMBOO_CURTAIN)},AT+Vector2i.UP,"window")==WF.CURTAIN_REMOVE_MESSAGE,"curtains still block window removal")
	expect(WF.tile_removal_problem({k(AT):prop(WF.LIFEBUOY)},AT+Vector2i.UP,"door")=="","a door carries no wall fixture")

func test_door_plaque_edge_door()->void:
	var c:=Vector2i(42,ROW)
	var w:=plaque_world([c,c+Vector2i(2,0)])
	var id:=WF.north_edge_id(c)
	# Needs a door first.
	var r:=act(w,A,"build",c,PLAQUE)
	expect(not r.ok and r.message==WF.DOOR_SUPPORT_MESSAGE and bag(w)==1 and not w.state.objects.has(k(c)),"no door: refused, plaque kept")
	expect(act(w,A,"build_edge",c,"edge_wall|0").ok,"own edge wall built")
	r=act(w,A,"build",c,PLAQUE)
	expect(not r.ok and r.message==WF.DOOR_SUPPORT_MESSAGE and bag(w)==1,"an edge wall is not a door: refused")
	expect(act(w,A,"remove_edge",c,"0").ok and edge_door(w,c),"wall swapped for an own edge door")
	# Ownership: another player cannot hang a plaque on A's door.
	w.state.players[B].inventory[ITEM]=1
	r=act(w,B,"build",c,PLAQUE)
	expect(not r.ok and r.message==WF.DOOR_SUPPORT_MESSAGE and bag(w,B)==1,"foreign door refused, nothing spent")
	# No plaque, no hanging.
	w.state.players[A].inventory[ITEM]=0
	r=act(w,A,"build",c,PLAQUE)
	expect(not r.ok and not w.state.objects.has(k(c)),"without an earned plaque: refused")
	w.state.players[A].inventory[ITEM]=1
	# Build.
	var builds:=int(w.state.players[A].builds)
	r=act(w,A,"build",c,PLAQUE)
	expect(r.ok,"plaque hung on the own edge door: "+str(r.get("message","")))
	var hung:Dictionary=w.state.objects.get(k(c),{})
	expect(hung.get("type")==PLAQUE and hung.get("owner")==A and hung.get(FIELD)=="12","stored as the door plaque with owner and pattern")
	expect(bag(w)==0 and int(w.state.players[A].builds)==builds+1,"spends exactly the one ordinary plaque")
	expect(hung.get("items",{}).is_empty(),"carries no items")
	r=act(w,A,"build",c,PLAQUE)
	expect(not r.ok and bag(w)==0,"the same cell cannot take a second plaque")
	# The door stays usable and passable.
	expect(not w.blocked(c) and w.can_stand(Vector2(c.x+0.5,c.y+0.5)),"the plaque cell is walkable (not solid)")
	var edges:Dictionary=w.state.edges
	var cross:=World.EDGE_FOOT_SWEEP.blocks_axis(Vector2(c.x+0.5,c.y+0.5),Vector2(c.x+0.5,c.y-0.5),edges,w.SIZE,World.INDUSTRY.FOOT_BOX)
	expect(cross,"closed door blocks the crossing")
	r=act(w,A,"toggle_edge",c,"0")
	expect(r.ok and w.state.edges[id].open==true,"door still opens with a plaque hanging")
	cross=World.EDGE_FOOT_SWEEP.blocks_axis(Vector2(c.x+0.5,c.y+0.5),Vector2(c.x+0.5,c.y-0.5),w.state.edges,w.SIZE,World.INDUSTRY.FOOT_BOX)
	expect(not cross and w.can_stand(Vector2(c.x+0.5,c.y+0.2)),"open door is passable through the plaque cell")
	expect(act(w,B,"toggle_edge",c,"0").ok and w.state.edges[id].open==false and w.state.objects.has(k(c)),"anyone may still toggle the door and the plaque stays")
	# The door cannot be removed from under it, no refund.
	var fiber:=int(w.state.players[A].inventory.fiber)
	r=act(w,A,"remove_edge",c,"0")
	expect(not r.ok and r.message==WF.DOOR_REMOVE_MESSAGE and w.state.edges.has(id) and int(w.state.players[A].inventory.fiber)==fiber,"door removal refused while the plaque hangs, no refund")
	# Move to another owned door keeps the pattern; an unsupported cell is refused.
	var other:=c+Vector2i(2,0)
	w.state.players[A][FIELD]="00"
	r=act(w,A,"move_object",c,k(other))
	expect(not r.ok and r.message==WF.DOOR_SUPPORT_MESSAGE and w.state.objects.has(k(c)),"move without a door at the destination is refused")
	expect(edge_door(w,other),"second own edge door")
	r=act(w,A,"move_object",c,k(other))
	expect(r.ok and not w.state.objects.has(k(c)) and w.state.objects.get(k(other),{}).get(FIELD)=="12","move to the other door keeps the pattern")
	expect(bag(w)==0,"moving costs nothing")
	# Pack back: same item, same pattern.
	r=act(w,A,"remove",other)
	expect(r.ok and bag(w)==1 and not w.state.objects.has(k(other)),"packing returns the same ordinary plaque")
	expect(w.state.players[A].get(FIELD)=="12","the pack keeps the hung pattern for the next placement")
	r=act(w,A,"build",c,PLAQUE)
	expect(r.ok and w.state.objects[k(c)].get(FIELD)=="12","re-hanging reuses the pattern")
	# Removal now works once the plaque is gone.
	expect(act(w,A,"remove",c).ok and act(w,A,"remove_edge",c,"0").ok,"door removable after packing")

func test_door_plaque_legacy_door()->void:
	var c:=Vector2i(42,ROW)
	var w:=plaque_world([c])
	var door:=c+Vector2i.UP
	w.state.objects[k(door)]={"type":"door","owner":A,"items":{},"open":false}
	var r:=act(w,A,"build",c,PLAQUE)
	expect(r.ok and w.state.objects[k(c)].type==PLAQUE and bag(w)==0,"plaque hangs on a legacy door tile")
	r=act(w,A,"door",door)
	expect(r.ok and w.state.objects[k(door)].open==true,"legacy door still opens")
	expect(not w.blocked(c) and not w.blocked(door),"open legacy door and plaque cell are both walkable")
	r=act(w,A,"remove",door)
	expect(not r.ok and r.message==WF.DOOR_REMOVE_MESSAGE and w.state.objects.has(k(door)),"legacy door removal refused while the plaque hangs")
	# Legacy wall / window next door are not affected.
	var wall:=c+Vector2i(2,0)
	w.state.objects[k(wall+Vector2i.UP)]={"type":"wall","owner":A,"items":{}}
	w.state.removed[k(wall)]=true
	w.state.players[A].inventory[ITEM]=1
	r=act(w,A,"build",wall,PLAQUE)
	expect(not r.ok and r.message==WF.DOOR_SUPPORT_MESSAGE and bag(w)==1,"a legacy wall is not a door")
	expect(act(w,A,"remove",wall+Vector2i.UP).ok,"legacy wall removal is unaffected")
	# Foreign owner of a legacy door.
	var foreign:=c+Vector2i(4,0)
	w.state.removed[k(foreign)]=true
	w.state.objects[k(foreign+Vector2i.UP)]={"type":"door","owner":B,"items":{},"open":false}
	r=act(w,A,"build",foreign,PLAQUE)
	expect(not r.ok and r.message==WF.DOOR_SUPPORT_MESSAGE,"another owner's legacy door is refused")
	# Ordinary construction rejects two doors on the same boundary.
	var both:=c+Vector2i(6,0)
	w.state.removed[k(both)]=true
	w.state.removed[k(both+Vector2i.UP)]=true
	w.state.objects[k(both+Vector2i.UP)]={"type":"door","owner":A,"items":{},"open":false}
	expect(not edge_door(w,both),"cannot add a canonical edge door on top of a legacy door")
	expect(act(w,A,"build",both,PLAQUE).ok,"existing legacy door still accepts the plaque")
	expect(not act(w,A,"remove",both+Vector2i.UP).ok,"legacy door stays in place while its plaque hangs")

func test_door_plaque_undo()->void:
	var c:=Vector2i(42,ROW)
	var w:=plaque_world([c])
	expect(edge_door(w,c),"door built")
	expect(act(w,A,"build",c,PLAQUE).ok,"plaque built")
	var undo:=w.undo_summary(A)
	expect(undo.available,"plaque build has an undo record")
	if undo.available:
		var r:=act(w,A,World.UNDO_ACTION,c,str(undo.id))
		expect(r.ok and not w.state.objects.has(k(c)) and bag(w)==1,"undo returns the same plaque")
	expect(act(w,A,"build",c,PLAQUE).ok,"plaque built again")
	expect(act(w,A,"remove",c).ok and bag(w)==1,"plaque packed")
	undo=w.undo_summary(A)
	if undo.available:
		var r:=act(w,A,World.UNDO_ACTION,c,str(undo.id))
		expect(r.ok and w.state.objects.get(k(c),{}).get(FIELD)=="12" and bag(w)==0,"undo of the pack restores the plaque with its pattern")
	else:expect(false,"pack has an undo record")
	# Undoing the door build while a plaque (placed some other way) hangs on it must not strand it:
	# the plaque is injected after the door so the door build is still the actor's last record.
	var w2:=plaque_world([c])
	expect(edge_door(w2,c),"door built (world 2)")
	var door_undo:=w2.undo_summary(A)
	w2.state.objects[k(c)]={"type":PLAQUE,"owner":A,"items":{},FIELD:"12"}
	if door_undo.available:
		var r:=act(w2,A,World.UNDO_ACTION,c,str(door_undo.id))
		expect(not r.ok and w2.state.edges.has(WF.north_edge_id(c)) and w2.state.objects.has(k(c)),"undoing the door is refused while a plaque hangs on it")
	else:
		expect(false,"door build has an undo record (world 2)")

func test_door_plaque_save()->void:
	var c:=Vector2i(42,ROW)
	var w:=plaque_world([c])
	expect(edge_door(w,c) and act(w,A,"build",c,PLAQUE).ok,"door and plaque built")
	# Both players on land (the helper parks the one that is not acting at an arbitrary corner).
	pose_at(w,B,c+Vector2i(2,0))
	pose_at(w,A,c)
	w.state.players[B].x=c.x+2.5
	w.state.players[B].y=c.y+1.4
	var invalid_schema:=func(state:Dictionary)->bool:
		return not World.SAVE_SCHEMA.validate(state,World.CROPS,World.BUILD,World.RECIPES,World.SIZE,World.TREE_TIME)
	var valid:Dictionary=w.state.duplicate(true)
	expect(not invalid_schema.call(valid),"a world with a hung plaque passes the save schema")
	var bad:Dictionary=w.state.duplicate(true)
	bad.edges.erase(WF.north_edge_id(c))
	expect(invalid_schema.call(bad),"a plaque without its door is rejected")
	bad=w.state.duplicate(true)
	bad.edges[WF.north_edge_id(c)].owner=B
	expect(invalid_schema.call(bad),"a plaque on a foreign door is rejected")
	bad=w.state.duplicate(true)
	bad.edges[WF.north_edge_id(c)]={"type":"edge_wall","owner":A}
	expect(invalid_schema.call(bad),"a plaque on a wall is rejected")
	bad=w.state.duplicate(true)
	bad.objects[k(c)][FIELD]="39"
	expect(invalid_schema.call(bad),"an invalid pattern is rejected")
	bad=w.state.duplicate(true)
	bad.objects[k(c)].items={"wood":1}
	expect(invalid_schema.call(bad),"a plaque holding items is rejected")
	# Older plaque object without a pattern (and older saves without any plaque) still load.
	var older:Dictionary=w.state.duplicate(true)
	older.objects[k(c)].erase(FIELD)
	expect(not invalid_schema.call(older),"a pattern-less door plaque stays valid")
	# Legacy door tile variant.
	var legacy:Dictionary=w.state.duplicate(true)
	legacy.edges.erase(WF.north_edge_id(c))
	legacy.objects[k(c+Vector2i.UP)]={"type":"door","owner":A,"items":{},"open":false}
	expect(not invalid_schema.call(legacy),"a plaque on a legacy door tile is valid")
	# Real save and reload.
	expect(w.save(),"world saves")
	var loaded:=World.new()
	expect(loaded.load_world(w.save_path) and loaded.state.objects.get(k(c),{}).get(FIELD)=="12" and loaded.state.objects[k(c)].type==PLAQUE,"actual save and reload keep type and pattern")
	# Tabletop plaque with a pattern is still valid; a tabletop plaque is not a door plaque.
	var table:Dictionary=w.state.duplicate(true)
	table.objects[k(c+Vector2i(2,0))]={"type":ITEM,"owner":A,"items":{},FIELD:"21"}
	expect(not invalid_schema.call(table),"floor/tabletop plaques are unaffected by the schema change")

func test_door_plaque_blueprint()->void:
	var source:=Vector2i(42,ROW)
	var target:=Vector2i(46,ROW)
	var w:=plaque_world([source,target])
	for r in [source,source+Vector2i.RIGHT,target,target+Vector2i.RIGHT,source+Vector2i.DOWN,target+Vector2i.DOWN]:w.state.removed[k(r)]=true
	expect(edge_door(w,source) and act(w,A,"build",source,PLAQUE).ok,"source door and plaque built")
	var design:=World.BLUEPRINT_DESIGN.capture(w.state,A,Rect2i(source,Vector2i(2,2)),"門掛",World.BUILD,World.NAMES)
	if not design.ok:
		expect(false,"blueprint captures the door and the plaque: "+str(design))
		return
	var kinds:Array=design.blueprint.pieces.map(func(piece):return piece.kind)
	expect(PLAQUE in kinds and "edge_door" in kinds,"blueprint carries both pieces")
	w.state.players[A].inventory[ITEM]=0
	pose_at(w,A,target)
	var poor:=w.quote_blueprint(A,design.blueprint,target)
	expect(not poor.ok or int(poor.cost.get(ITEM,0))==1,"the quote prices the one ordinary plaque")
	w.state.players[A].inventory[ITEM]=1
	w.state.players[A][FIELD]="21"
	pose_at(w,A,target)
	var quote:=w.quote_blueprint(A,design.blueprint,target)
	if not quote.ok:
		expect(false,"edge door is staged before the plaque: "+str(quote))
		return
	expect(int(quote.cost.get(ITEM,0))==1,"cost contains exactly one plaque")
	var built:=w.apply_blueprint(A,"3bd1c0d7a5e24b8fa51e27f1c0d4a9e2",design.blueprint,target,0,quote.hash)
	expect(built.ok and w.state.objects.get(k(target),{}).get("type")==PLAQUE and w.state.edges.get(WF.north_edge_id(target),{}).get("type")=="edge_door","blueprint built the door and the plaque: "+str(built.get("message","")))
	expect(bag(w)==0,"the blueprint spent the plaque")
	expect(not act(w,A,"remove_edge",target,"0").ok,"the copied plaque still protects its door")
	var undo:=w.undo_summary(A)
	expect(undo.available and act(w,A,World.UNDO_ACTION,target,str(undo.id)).ok and bag(w)==1 and not w.state.objects.has(k(target)),"undo removes the copy and returns the plaque")

func test_tabletop_plaque_unchanged()->void:
	var c:=Vector2i(42,ROW)
	var w:=plaque_world([c])
	var r:=act(w,A,"build",c,ITEM)
	expect(r.ok and w.state.objects.get(k(c),{}).get("type")==ITEM and w.state.objects[k(c)].get(FIELD)=="12" and bag(w)==0,"tabletop/floor plaque is placed without any door")
	r=act(w,A,"remove",c)
	expect(r.ok and bag(w)==1 and not w.state.objects.has(k(c)),"and packs back as before")
	expect(not ITEM in WF.KINDS and World.BUILD.has(ITEM),"the original build entry is still the plain plaque")
