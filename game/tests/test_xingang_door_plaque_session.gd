extends "res://tests/test_pingxi_wish_night_session.gd"
## 新港彩陶牌掛在自己木門上的伺服器整合：真實 loopback WS 專服（同機）+ 兩個隔離 client Session（Alice、Bob）。
##
## DISCLOSURE (preseeded fixtures, not played through): picnic=true; both players are created with World.add_player in the
## public region "home", given wood/fiber and ONE xingang_ceramic_plaque each, with different designs written straight into
## player.xingang_plaque_design (Alice "02", Bob "21"). The 3x3 around every site is cleared in the fixture save.
## Everything else is the real Session.perform path: doors are built with "build_edge", the plaque is hung with the ordinary
## "build" action, doors are toggled with the ordinary "toggle_edge" action, removal with "remove"/"remove_edge"/"move_object".
## Host-side shortcut: players are posed by writing x/y on the host (walking is not under test).
## The door-hung recipe alias is NOT hard-coded: it is derived at run time as the World.BUILD entry whose whole cost is
## {World.XINGANG_TILE_DAY.REWARD:1} and whose key differs from the regular REWARD recipe. If production has not defined one,
## the test fails with an explicit message rather than silently using the regular recipe.
## The fixture save is the per-process user:// temp file removed in finish(); no player save is read or written.
const TD=World.XINGANG_TILE_DAY
const PL=World.XINGANG_PLAQUE
const TA:="xingang-door-alice-4m7c"
const TB:="xingang-door-bob-8r3q"
const ALICE_DOOR:=Vector2i(38,38)
const ALICE_SPARE:=Vector2i(35,38)
const BOB_DOOR:=Vector2i(32,38)
const DESIGN_A:="02"
const DESIGN_B:="21"

func finish(code:int)->void:
	for index in range(sessions.size()-1,-1,-1):
		if not sessions[index].shutting_down:sessions[index].shutdown()
	for suffix in ["",".bak",".tmp",".bak.staged",".writer-lock"]:
		if FileAccess.file_exists(path+suffix):DirAccess.remove_absolute(path+suffix)
	print("XINGANG_DOOR_PLAQUE_SESSION checks=%d exit=%d"%[checks,code])
	quit(code)

## First BUILD entry costing exactly one plaque that is not the plain REWARD recipe; "" when production has none.
func door_alias()->String:
	for kind in World.BUILD:
		if str(kind)==TD.REWARD:continue
		var recipe:Dictionary=World.BUILD[kind]
		var cost:Dictionary=recipe.duplicate()
		cost.erase("name")
		if cost.size()==1 and int(cost.get(TD.REWARD,0))==1:return str(kind)
	return ""

func edge_id(cell:Vector2i)->String:
	return "%d,%d,N"%[cell.x,cell.y]

func objects_of(s:Session)->Dictionary:
	var raw:Variant=s.snapshot.get("objects",{})
	return raw if raw is Dictionary else {}

func obj_at(s:Session,cell:Vector2i)->Dictionary:
	var raw:Variant=objects_of(s).get(World.key(cell),{})
	return raw if raw is Dictionary else {}

func edge_of(s:Session,cell:Vector2i)->Dictionary:
	var raw:Variant=s.snapshot.get("edges",{}).get(edge_id(cell),{})
	return raw if raw is Dictionary else {}

func bag(s:Session)->int:
	return int(inventory(s).get(TD.REWARD,0))

## Plaques a player owns in total: in the bag plus hanging on the world (the invariant behind "no duplication").
func total_for(world:World,token:String,alias:String)->int:
	var count:=int(world.state.players[token].inventory.get(TD.REWARD,0))
	for obj in world.state.objects.values():
		if obj is Dictionary and obj.get("owner","")==token and str(obj.get("type",""))==alias:count+=1
	return count

func loaded_design(world:World,cell:Vector2i)->String:
	return str(world.state.objects.get(World.key(cell),{}).get(PL.FIELD,""))

func ok_of(reply:Dictionary)->bool:
	return reply.get("ok")==true

func run()->void:
	path=OS.get_environment("TEMP").path_join("xingang-door-plaque-%s.json"%Crypto.new().generate_random_bytes(10).hex_encode())
	var alias:=door_alias()
	if not check(not alias.is_empty() and alias!=TD.REWARD and PL.FIELD=="xingang_plaque_design","Contract: BUILD has a door-hung plaque alias costing one %s (found '%s')"%[TD.REWARD,alias]):return
	var fixture:=World.new()
	fixture.save_path=path
	fixture.state.picnic=true
	var designs:={TA:DESIGN_A,TB:DESIGN_B}
	for token in [TA,TB]:
		fixture.add_player(token,"彩陶客")
		var person:Dictionary=fixture.state.players[token]
		person.inventory.merge({"wood":30,"fiber":10,TD.REWARD:1},true)
		person[PL.FIELD]=designs[token]
	for site in [ALICE_DOOR,ALICE_SPARE,BOB_DOOR]:
		for y in range(site.y-1,site.y+3):
			for x in range(site.x-1,site.x+2):
				fixture.state.removed[World.key(Vector2i(x,y))]=true
	if not check(fixture.save(),"Fixture: isolated home world saved with one plaque per player (Alice %s, Bob %s)"%[DESIGN_A,DESIGN_B]):return
	var port:=free_port()
	var host:=make_session("DoorHost","door-host")
	if not check(port>0 and host.host(port,"彩陶門",path,ROOM,"127.0.0.1",true,"websocket")==OK,"Start the dedicated WS room on the fixture"):return
	var alice:=make_session("Alice",TA)
	var bob:=make_session("Bob",TB)
	var address:="ws://127.0.0.1:%d"%port
	if not check(alice.join(address,port,"Alice",ROOM)==OK and bob.join(address,port,"Bob",ROOM)==OK,"Join two isolated clients"):return
	if not check(await wait_for(func():return not alice.own_id.is_empty() and not bob.own_id.is_empty() and region_of(alice)=="home" and region_of(bob)=="home"),"Both clients entered the public home region"):return
	if not check(bag(alice)==1 and bag(bob)==1,"Both bags show exactly one plaque"):return
	# ---- Doors through the ordinary edge build action ----
	place(host,TA,Vector2(ALICE_DOOR)+Vector2(0.5,1.5))
	var d1:Dictionary=await act(alice,"build_edge",ALICE_DOOR,"edge_door|0")
	place(host,TA,Vector2(ALICE_SPARE)+Vector2(0.5,1.5))
	var d2:Dictionary=await act(alice,"build_edge",ALICE_SPARE,"edge_door|0")
	place(host,TB,Vector2(BOB_DOOR)+Vector2(0.5,1.5))
	var d3:Dictionary=await act(bob,"build_edge",BOB_DOOR,"edge_door|0")
	if not check(ok_of(d1) and ok_of(d2) and ok_of(d3),"Alice builds two doors and Bob one on their own north edges (%s %s %s)"%[d1.get("message",""),d2.get("message",""),d3.get("message","")]):return
	if not check(await wait_for(func():return edge_of(bob,ALICE_DOOR).get("owner")==alice.own_id and edge_of(alice,BOB_DOOR).get("owner")==bob.own_id),"Both clients see every door with its public owner"):return
	# ---- Alice hangs her plaque with the ordinary build action ----
	place(host,TA,Vector2(ALICE_DOOR)+Vector2(0.5,1.5))
	var mount:Dictionary=await act(alice,"build",ALICE_DOOR,alias)
	if not check(ok_of(mount),"Alice hangs the plaque on her own door with action build (%s)"%mount.get("message","")):return
	if not check(await wait_for(func():return obj_at(bob,ALICE_DOOR).get("type")==alias and obj_at(alice,ALICE_DOOR).get("type")==alias),"Both clients see the mounted plaque object"):return
	if not check(obj_at(bob,ALICE_DOOR).get(PL.FIELD)==DESIGN_A and obj_at(alice,ALICE_DOOR).get(PL.FIELD)==DESIGN_A and obj_at(bob,ALICE_DOOR).get("owner")==alice.own_id,"Bob sees Alice's exact design %s in the public object snapshot"%DESIGN_A):return
	if not check(await wait_for(func():return bag(alice)==0) and bag(bob)==1,"Alice's plaque left her bag; Bob's bag is untouched"):return
	if not check(host.world.state.objects[World.key(ALICE_DOOR)].get(PL.FIELD)==DESIGN_A and total_for(host.world,TA,alias)==1,"Host record holds the design and exactly one plaque for Alice"):return
	# ---- Bob cannot touch it, nor spend his on Alice's free door ----
	place(host,TB,Vector2(ALICE_DOOR)+Vector2(0.5,1.5))
	var steal:Dictionary=await act(bob,"remove",ALICE_DOOR)
	var shove:Dictionary=await act(bob,"move_object",ALICE_DOOR,"%d,%d"%[BOB_DOOR.x,BOB_DOOR.y+2])
	var hang:Dictionary=await act(bob,"build",ALICE_SPARE,alias)
	place(host,TB,Vector2(ALICE_SPARE)+Vector2(0.5,1.5))
	var hang2:Dictionary=await act(bob,"build",ALICE_SPARE,alias)
	if not check(not ok_of(steal) and not ok_of(shove) and not ok_of(hang) and not ok_of(hang2),"Refused: Bob removes or moves Alice's plaque, or hangs his own on Alice's door"):return
	if not check(obj_at(alice,ALICE_DOOR).get(PL.FIELD)==DESIGN_A and not host.world.state.objects.has(World.key(ALICE_SPARE)) and not host.world.state.objects.has(World.key(Vector2i(BOB_DOOR.x,BOB_DOOR.y+2))) and int(host.world.state.players[TB].inventory.get(TD.REWARD,0))==1,"Alice's plaque unmoved; Bob's plaque not spent; nothing hangs on Alice's spare door"):return
	# ---- Bob's own plaque on his own door ----
	place(host,TB,Vector2(BOB_DOOR)+Vector2(0.5,1.5))
	var bob_mount:Dictionary=await act(bob,"build",BOB_DOOR,alias)
	if not check(ok_of(bob_mount) and await wait_for(func():return obj_at(alice,BOB_DOOR).get(PL.FIELD)==DESIGN_B and bag(bob)==0),"Bob hangs his own plaque; Alice sees pattern %s, different from hers"%DESIGN_B):return
	if not check(obj_at(bob,ALICE_DOOR).get(PL.FIELD)==DESIGN_A and obj_at(alice,BOB_DOOR).get(PL.FIELD)==DESIGN_B,"Two designs stay distinct for both viewers"):return
	# ---- Door stays operational via the ordinary edge action ----
	place(host,TB,Vector2(ALICE_DOOR)+Vector2(0.5,1.5))
	if not check(ok_of(await act(bob,"toggle_edge",ALICE_DOOR,"0")) and await wait_for(func():return edge_of(alice,ALICE_DOOR).get("open",false)==true and edge_of(bob,ALICE_DOOR).get("open",false)==true),"Bob opens the plaque-bearing door; both clients see it open"):return
	if not check(obj_at(bob,ALICE_DOOR).get(PL.FIELD)==DESIGN_A,"Plaque and design survive the open door"):return
	place(host,TA,Vector2(ALICE_DOOR)+Vector2(0.5,1.5))
	if not check(ok_of(await act(alice,"toggle_edge",ALICE_DOOR,"0")) and await wait_for(func():return not edge_of(bob,ALICE_DOOR).get("open",true) and not edge_of(alice,ALICE_DOOR).get("open",true)),"Alice closes it again; both clients see it closed"):return
	# ---- Removing the support is rejected while the plaque hangs ----
	var strip:Dictionary=await act(alice,"remove_edge",ALICE_DOOR,"0")
	var bob_strip:Dictionary=await act(bob,"remove_edge",ALICE_DOOR,"0")
	if not check(not ok_of(strip) and not ok_of(bob_strip) and edge_of(alice,ALICE_DOOR).get("type")=="edge_door" and obj_at(alice,ALICE_DOOR).get("type")==alias,"Refused: removing the door under a mounted plaque (owner and neighbour)"):return
	# ---- Reload: same patterns, no duplicate plaques ----
	var loaded:=reload(host)
	if not check(loaded!=null and not loaded.recovered_from_backup,"Save and load the room's actual world"):return
	var same_designs:=loaded_design(loaded,ALICE_DOOR)==DESIGN_A and loaded_design(loaded,BOB_DOOR)==DESIGN_B
	var no_dupes:=total_for(loaded,TA,alias)==1 and total_for(loaded,TB,alias)==1 and int(loaded.state.players[TA].inventory.get(TD.REWARD,0))==0 and int(loaded.state.players[TB].inventory.get(TD.REWARD,0))==0
	if not check(same_designs and no_dupes and loaded.state.edges.has(edge_id(ALICE_DOOR)),"Reload shows both patterns, doors intact, one plaque per player, empty bags"):return
	# ---- Packing first makes the support removable ----
	var pack:Dictionary=await act(alice,"remove",ALICE_DOOR)
	if not check(ok_of(pack) and await wait_for(func():return obj_at(bob,ALICE_DOOR).is_empty() and bag(alice)==1),"Alice packs the plaque; Bob sees it gone and her bag holds exactly one"):return
	if not check(int(host.world.state.players[TA].inventory.get(TD.REWARD,0))==1 and total_for(host.world,TA,alias)==1 and not host.world.state.objects.has(World.key(ALICE_DOOR)),"Host bag has one plaque, no leftover object, no extra copy"):return
	var freed:Dictionary=await act(alice,"remove_edge",ALICE_DOOR,"0")
	if not check(ok_of(freed) and await wait_for(func():return edge_of(bob,ALICE_DOOR).is_empty()),"Support removal is now legal and synchronizes to Bob"):return
	if not check(obj_at(bob,BOB_DOOR).get(PL.FIELD)==DESIGN_B,"Bob's plaque is unaffected by Alice's packing"):return
	var final_world:=reload(host)
	if not check(final_world!=null and total_for(final_world,TA,alias)==1 and loaded_design(final_world,BOB_DOOR)==DESIGN_B and total_for(final_world,TB,alias)==1,"Final reload: Alice one plaque in total, Bob's pattern unchanged"):return
	finish(0)
