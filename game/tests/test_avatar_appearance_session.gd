extends "res://tests/network_egg_basket.gd"
## Dedicated host plus two isolated WebSocket clients. Fixture positions and
## wardrobes are seeded; every appearance change goes through the session.

const NEAR_WARDROBE:=Vector2i(42,29)
const FAR_WARDROBE:=Vector2i(52,29)
const STAND:=Vector2(40.5,30.5)
const LEGACY:="avatar-legacy-resident"
const FIRST:={"skin":1,"hair":2,"shirt":1,"pants":2}
const SECOND:={"skin":2,"hair":1,"shirt":2,"pants":0}
const THIRD:={"skin":0,"hair":1,"shirt":0,"pants":1}

class FakeApp extends RefCounted:
	var session

func finish(code:int) -> void:
	for i in range(sessions.size()-1,-1,-1):
		if not sessions[i].shutting_down:sessions[i].shutdown()
	for suffix in ["",".bak",".tmp"]:
		if FileAccess.file_exists(path+suffix):DirAccess.remove_absolute(path+suffix)
	print("AVATAR_APPEARANCE_SESSION_TESTS checks=%d failures=%d"%[checks,code])
	quit(code)

func look_of(client:Session,id:String) -> Variant:
	return client.snapshot.get("players",{}).get(id,{}).get(World.AVATAR.FIELD,null)

func same_look(raw:Variant,expected:Dictionary) -> bool:
	return raw is Dictionary and World.AVATAR.valid(raw) and World.AVATAR.encode(raw)==World.AVATAR.encode(expected)

func run() -> void:
	path="user://avatar-session-%d.json"%OS.get_process_id()
	# Pure validation of impossible values first (no network needed).
	var A=World.AVATAR
	if not check(A.clean_name("  阿芽…  ")=="阿芽…" and A.clean_name("阿\n芽")=="島民"
			and A.clean_name("[color]")== "島民" and A.clean_name("ABCDEFGHIJKLM")=="ABCDEFGHIJKL",
			"Keep ordinary names and reject line breaks and UI tags"):return
	if not check(A.valid(FIRST) and not A.valid({"skin":3,"hair":0,"shirt":0,"pants":0}) and not A.valid({"skin":-1,"hair":0,"shirt":0,"pants":0})
			and not A.valid({"skin":0.5,"hair":0,"shirt":0,"pants":0}) and not A.valid({"skin":NAN,"hair":0,"shirt":0,"pants":0})
			and not A.valid({"skin":0,"hair":0,"shirt":0}) and not A.valid("0,0,0,0"),"Impossible look values are invalid"):return
	if not check(A.decode("1,2,3,0").is_empty() and A.decode("1,2,0").is_empty() and A.decode("a,0,0,0").is_empty() and A.decode("0,0,0,0,0").is_empty()
			and A.encode(FIRST)=="1,2,1,2","Wire decoding rejects bad options and counts"):return
	var world:=World.new()
	world.save_path=path
	for token in [GROWER,FRIEND,LEGACY]:
		world.add_player(token,"Avatar Resident")
		world.state.players[token].x=STAND.x
		world.state.players[token].y=STAND.y
	world.state.objects[World.key(NEAR_WARDROBE)]={"type":"guest_wardrobe","owner":GROWER,"items":{}}
	world.state.objects[World.key(FAR_WARDROBE)]={"type":"guest_wardrobe","owner":GROWER,"items":{}}
	world.state.players[GROWER].inventory.merge({"wood":5,"cotton_cloth":3},true)
	world.state.players[FRIEND].inventory.merge({"wood":4,"cotton_cloth":2},true)
	if not check(world.save(),"Save isolated avatar fixture"):return
	var listener:=TCPServer.new()
	if not check(listener.listen(0,"127.0.0.1")==OK,"Allocate a loopback port"):return
	var port:=listener.get_local_port()
	listener.stop()
	var address:="ws://127.0.0.1:%d"%port
	var host:=make_session("Host","avatar-network-host")
	if not check(host.host(port,"Host",path,ROOM,"127.0.0.1",true,"websocket")==OK,"Start a dedicated room"):return
	var owner:=make_session("Owner",GROWER)
	var visitor:=make_session("Visitor",FRIEND)
	if not check(owner.join(address,port,"Owner",ROOM)==OK and visitor.join(address,port,"Visitor",ROOM)==OK,"Connect two clients"):return
	if not check(await wait_for(func():return not owner.own_id.is_empty() and not visitor.own_id.is_empty() and visitor.snapshot.get("players",{}).has(owner.own_id) and owner.snapshot.get("players",{}).has(visitor.own_id)),
		"Both players appear together"):return
	var oid:=owner.own_id
	var vid:=visitor.own_id
	if not check(look_of(owner,oid)==null and look_of(visitor,vid)==null,"Legacy players start without a stored look"):return
	var app:=FakeApp.new()
	app.session=visitor
	if not check(same_look(A.normalized(visitor.snapshot.players[vid].get(A.FIELD,{})),{"skin":0,"hair":0,"shirt":0,"pants":0})
			and same_look(preload("res://scripts/avatar_appearance_ui.gd")._saved_look(app,false),{"skin":0,"hair":0,"shirt":0,"pants":0}),
			"UI model defaults a legacy player to the first options"):return

	# Initial setup: invalid, wrong cell, then valid.
	if not check(not await action(owner,A.SETUP,Vector2i.ZERO,"9,0,0,0") and look_of(owner,oid)==null,"Out-of-range setup is refused"):return
	if not check(not await action(owner,A.SETUP,Vector2i.ZERO,"1,2") and look_of(owner,oid)==null,"Malformed setup is refused"):return
	if not check(not await action(owner,A.SETUP,NEAR_WARDROBE,A.encode(FIRST)) and look_of(owner,oid)==null,"Setup aimed at a cell is refused"):return
	if not check(await action(owner,A.SETUP,Vector2i.ZERO,A.encode(FIRST)),"Initial setup is accepted: "+str(notices[owner].back())):return
	if not check(await wait_for(func():return same_look(look_of(owner,oid),FIRST)),"Owner snapshot has the selected look"):return
	if not check(not await action(owner,A.SETUP,Vector2i.ZERO,A.encode(SECOND)) and same_look(look_of(owner,oid),FIRST),"Repeat setup is refused and keeps the look"):return

	# Other player's snapshot sees the look, but cannot change the owner.
	if not check(await wait_for(func():return same_look(look_of(visitor,oid),FIRST)),"Other player's snapshot sees the look"):return
	if not check(look_of(visitor,vid)==null,"The visitor's own look is unaffected"):return
	var bag_before:Dictionary=inventory(owner).duplicate(true)
	if not check(not await action(visitor,A.WARDROBE,FAR_WARDROBE,A.encode(SECOND)) and not await action(visitor,A.WARDROBE,STAND_CELL(),A.encode(SECOND)),
		"Wardrobe refused far away or with no wardrobe"):return
	if not check(look_of(visitor,vid)==null and same_look(look_of(owner,oid),FIRST) and same_look(look_of(visitor,oid),FIRST),"Refused wardrobe changes nobody"):return
	# A near wardrobe from the visitor changes only the visitor.
	var visitor_bag:Dictionary=inventory(visitor).duplicate(true)
	if not check(not await action(visitor,A.WARDROBE,NEAR_WARDROBE,"3,0,0,0"),"Near wardrobe still refuses an impossible value"):return
	if not check(await action(visitor,A.WARDROBE,NEAR_WARDROBE,A.encode(SECOND)),"Near wardrobe changes the visitor: "+str(notices[visitor].back())):return
	if not check(await wait_for(func():return same_look(look_of(owner,vid),SECOND)) and same_look(look_of(owner,oid),FIRST),"Victim keeps its look; only the actor changed"):return
	if not check(inventory(visitor)==visitor_bag and inventory(owner)==bag_before,"Wardrobe does not charge inventory"):return
	# The owner can update the look near the wardrobe; far remains refused.
	if not check(await action(owner,A.WARDROBE,NEAR_WARDROBE,A.encode(THIRD)),"Owner changes look near wardrobe"):return
	if not check(await wait_for(func():return same_look(look_of(visitor,oid),THIRD)) and same_look(look_of(visitor,vid),SECOND),"Both snapshots show independent looks"):return
	if not check(not await action(owner,A.WARDROBE,FAR_WARDROBE,A.encode(FIRST)) and same_look(look_of(owner,oid),THIRD),"Far wardrobe keeps the owner look"):return
	if not check(inventory(owner)==bag_before,"Owner inventory is unchanged after all wardrobe use"):return

	owner.shutdown()
	visitor.shutdown()
	host.shutdown()
	var reopened:=World.new()
	if not check(reopened.load_world(path) and not reopened.recovered_from_backup,"Reload the main save after shutdown"):return
	if not check(same_look(reopened.state.players[GROWER].get(A.FIELD),THIRD) and same_look(reopened.state.players[FRIEND].get(A.FIELD),SECOND),"Saved looks survive reload as valid integers"):return
	if not check(not reopened.state.players[LEGACY].has(A.FIELD),"Untouched legacy player stays without a look"):return
	if not check(int(reopened.state.players[GROWER].inventory.wood)==5 and int(reopened.state.players[FRIEND].inventory.cotton_cloth)==2,"Saved inventory has no wardrobe charge"):return
	var fake:=FakeApp.new()
	fake.session=Session.new()
	fake.session.snapshot={"players":{"legacy":reopened.state.players[LEGACY]}}
	fake.session.own_id="legacy"
	var model:Dictionary=preload("res://scripts/avatar_appearance_ui.gd")._saved_look(fake,false)
	fake.session.free()
	if not check(same_look(model,{"skin":0,"hair":0,"shirt":0,"pants":0}),"UI model gives a reloaded legacy player the default look"):return
	finish(0)

func STAND_CELL() -> Vector2i:
	return Vector2i(41,30)
