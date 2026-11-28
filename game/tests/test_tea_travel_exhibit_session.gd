extends "res://tests/network_egg_basket.gd"
## 貓空與鶯歌・茶器旅行展 的伺服器整合：真實 loopback WS 專服 + 兩位隔離 client Session
## （模式同 test_mine_lantern_night_session.gd，輔助函式沿用 network_egg_basket.gd）。
##
## Contract: World.TEA_EXHIBIT ACTION "tea_travel_exhibit", VIEW_KEY "own_tea_travel_exhibit", KEEPSAKE "two_tone_tea_cup".
## Every action is acted at World.TEA_EXHIBIT_VENUE.CELLS[station]; extra = "<kind>[:<arg>]".
##
## DISCLOSURE (preseeded fixtures, not played through):
##  - Offline World: chapter one complete (shipped/board/watered/picnic written directly so the tea stops are open) and
##    both actors get a completed TeaCeramics comparison record (as test_tea_revisit_journey leaves it), travel_book visited
##    for both tea stops. Alpha starts in yingge with 4 clay, Beta in maokong with 2 tea_light + 2 tea_deep. Saved and
##    SaveSchema-validated; no tea_travel_exhibit record exists at start.
##  - Positions: written on host.world.state.players[token].x/y before every request (nobody walks; clients never send
##    movement). Cell choice, reach, region, order and every step go through the real client request path.
##  - Region change: Alpha's Yingge -> Maokong trip is the REAL "transit" action at the Yingge transfer point.
##  - Clock: never written. The five kiln game minutes are really waited out (server ticks one game minute per second).
const Schema=preload("res://scripts/save_schema.gd")
const M=World.TEA_EXHIBIT
const Venue=World.TEA_EXHIBIT_VENUE
const ALPHA:="tea-exhibit-alpha-4h8s"
const BETA:="tea-exhibit-beta-9j2q"
var completions:Dictionary={}

func finish(code:int)->void:
	for index in range(sessions.size()-1,-1,-1):
		if not sessions[index].shutting_down:sessions[index].shutdown()
	for suffix in ["",".bak",".tmp",".bak.staged"]:
		if FileAccess.file_exists(path+suffix):DirAccess.remove_absolute(path+suffix)
	print("TEA_EXHIBIT_SESSION checks=%d exit=%d"%[checks,code])
	quit(code)

# ---------------------------------------------------------------- fixture --

func centre(cell:Vector2i)->Vector2:
	return Vector2(cell)+Vector2(0.5,0.5)

func place(world:World,token:String,spot:Vector2)->void:
	world.state.players[token].x=spot.x
	world.state.players[token].y=spot.y

func seed_world()->bool:
	var w:=World.new()
	w.save_path=path
	w.state.picnic=true
	w.state.board=true
	w.state.chapter_one={"shipped":true,"watered":true,"harvests":{},"starter_claims":{}}
	for token in [ALPHA,BETA]:
		w.add_player(token,"茶旅客")
		var tea:Dictionary=World.TEA_CERAMICS.FRESH.duplicate(true)
		tea.merge({"intro":true,"potter":true,"reused":true,"reuse_count":1,"trials":{"jar":true,"fiber":true},"tea_discussed":true,"comparison_complete":true},true)
		w.state.tea_ceramics.players[token]=tea
		for stop in ["maokong","yingge"]:w.state.players[token].travel_book.visited[stop]=true
	var a:Dictionary=w.state.players[ALPHA]
	a["region"]="yingge"
	a["x"]=centre(Venue.CELLS.kiln).x
	a["y"]=centre(Venue.CELLS.kiln).y
	a.inventory["clay"]=4
	var b:Dictionary=w.state.players[BETA]
	b["region"]="maokong"
	b["x"]=centre(Venue.CELLS.start).x
	b["y"]=centre(Venue.CELLS.start).y
	b.inventory["tea_light"]=2
	b.inventory["tea_deep"]=2
	w.active_tokens.clear()
	if not w.save():return false
	var parsed:Variant=JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed is Dictionary and not parsed.has(M.KEY) and Schema.validate(parsed,World.CROPS,World.BUILD,World.RECIPES,World.SIZE,World.TREE_TIME)

# ---------------------------------------------------------------- helpers --

func own(session:Session)->Dictionary:
	var value:Variant=session.snapshot.get(M.VIEW_KEY,{})
	return value if value is Dictionary else {}

func held(session:Session)->int:
	return int(session.snapshot.get("players",{}).get(session.own_id,{}).get("inventory",{}).get(M.KEEPSAKE,0))

func free_port()->int:
	var listener:=TCPServer.new()
	if listener.listen(0,"127.0.0.1")!=OK:return 0
	var port:=listener.get_local_port()
	listener.stop()
	return port

func record(host:Session)->Dictionary:
	var raw:Variant=host.world.state.get(M.KEY,{})
	return raw if raw is Dictionary else {}

func crew(host:Session,token:String)->Dictionary:
	var raw:Variant=record(host).get("crews",{}).get(token,{})
	return raw if raw is Dictionary else {}

func bag(host:Session,token:String)->Dictionary:
	return host.world.state.players[token].inventory

func count(host:Session,token:String,item:String)->int:
	return int(bag(host,token).get(item,0))

func send_raw(session:Session,cell:Vector2i,extra:String)->Dictionary:
	await create_timer(0.12).timeout # stay under the server's 12 requests/second limit
	var sequence:=session.perform(M.ACTION,cell,extra)
	if not await wait_for(func():return completions[session].has(sequence)):return {"ok":null}
	return completions[session][sequence]

## Stand at the station's own cell centre, then act there.
func act(host:Session,session:Session,token:String,station:String,extra:String)->bool:
	place(host.world,token,centre(Venue.CELLS[station]))
	return (await send_raw(session,Venue.CELLS[station],extra)).get("ok")==true

## Refused and the authoritative record plus both bags are byte-identical afterwards.
func refused(host:Session,session:Session,cell:Vector2i,extra:String,label:String)->bool:
	var before:=JSON.stringify([record(host),bag(host,ALPHA),bag(host,BETA)])
	var result:=await send_raw(session,cell,extra)
	return check(result.get("ok")==false and JSON.stringify([record(host),bag(host,ALPHA),bag(host,BETA)])==before,"Refused and unchanged: "+label)

func leak_free(viewers:Array,label:String)->bool:
	var want:=["available","cargo","claimed","delivered","earned","firing","joined","notes","served","tea"]
	for viewer in viewers:
		var text:=JSON.stringify(viewer.snapshot)
		var keys:=own(viewer).keys()
		keys.sort()
		if not check(not viewer.snapshot.has(M.KEY) and not text.contains(ALPHA) and not text.contains(BETA),label+": no raw record or actor token in snapshot"):return false
		if not check(keys==want,label+": own view carries only the contract keys "+str(keys)):return false
	return true

# -------------------------------------------------------------------- run --

func run()->void:
	if not check(M.ACTION=="tea_travel_exhibit" and M.KEY=="tea_travel_exhibit" and M.VIEW_KEY=="own_tea_travel_exhibit" and M.KEEPSAKE=="two_tone_tea_cup" and M.FIRE_MINUTES==5,"Contract constants"):return
	if not check(Venue.CELLS.size()==5 and Venue.REACH>0.0 and Venue.CELLS.kiln==Vector2i(25,21) and Venue.CELLS.table==Vector2i(22,24),"Venue cells"):return
	if not check(seed_world(),"Seed chapter, tea comparison for both, Alpha in Yingge with clay, Beta in Maokong with tea; SaveSchema accepts"):return
	var port:=free_port()
	if not check(port>0,"Allocate a loopback port"):return
	var host:=make_session("ExhibitHost","exhibit-host")
	if not check(host.host(port,"茶旅展",path,ROOM,"127.0.0.1",true,"websocket")==OK,"Start the dedicated WS room"):return
	var address:="ws://127.0.0.1:%d"%port
	var alpha:=make_session("Alpha",ALPHA)
	var beta:=make_session("Beta",BETA)
	for s in [alpha,beta]:
		completions[s]={}
		s.action_completed.connect(func(sequence:int,action:String,result:Dictionary):if action==M.ACTION:completions[s][sequence]=result)
	if not check(alpha.join(address,port,"茶旅客",ROOM)==OK and beta.join(address,port,"茶旅客",ROOM)==OK,"Join alpha and beta"):return
	if not check(await wait_for(func():return not own(alpha).is_empty() and not own(beta).is_empty()),"Both clients receive their own exhibit view"):return
	if not check(str(alpha.snapshot.get("region_id",""))=="yingge" and str(beta.snapshot.get("region_id",""))=="maokong","Alpha is in Yingge, Beta in Maokong"):return
	for s in [alpha,beta]:
		if not check(own(s).available==true and own(s).joined==false and own(s).firing=={"jade":-1,"amber":-1} and own(s).cargo=={"jade":0,"amber":0} and own(s).served==[],"Fresh view: available, not joined, kilns idle, box empty"):return
	if not leak_free([alpha,beta],"Fresh"):return
	var cells:Dictionary=Venue.CELLS
	var kiln:Vector2i=cells.kiln
	var rack:Vector2i=cells.rack
	var start:Vector2i=cells.start
	var leaf:Vector2i=cells.leaf
	var table:Vector2i=cells.table

	# ---- Refusals before joining (nothing written).
	place(host.world,ALPHA,centre(kiln))
	if not check(await refused(host,alpha,kiln,"fire:jade","Fire before joining"),"Fire before join"):return
	place(host.world,BETA,centre(leaf))
	if not check(await refused(host,beta,leaf,"tea:light","Tea before joining"),"Tea before join"):return
	if not check(not host.world.state.has(M.KEY),"No exhibit record created by refusals"):return
	place(host.world,ALPHA,centre(kiln)+Vector2(Venue.REACH+3.0,0.0))
	if not check(await refused(host,alpha,kiln,"join","Join from far away"),"Far join"):return
	place(host.world,ALPHA,centre(kiln))
	if not check(await refused(host,alpha,rack,"join","Join sent at the rack cell"),"Wrong cell join"):return
	if not check(await refused(host,alpha,table,"join","Join sent at a Maokong cell while in Yingge"),"Wrong region join"):return
	for bad in ["join:1","fire","fire:","fire:red","fire:JADE","claim","dance",""]:
		if not check(await refused(host,alpha,kiln,bad,"bad extra '%s' at the kiln"%bad),"bad extra"):return
	if not check(await act(host,alpha,ALPHA,"kiln","join"),"Alpha joins at the kiln"):return
	if not check(await act(host,beta,BETA,"start","join"),"Beta joins at the start"):return
	if not check(await wait_for(func():return own(alpha).joined==true and own(beta).joined==true),"Both views show joined"):return
	if not check(await act(host,alpha,ALPHA,"kiln","join") and (record(host).crews as Dictionary).size()==2,"A repeated join is harmless"):return
	if not check(await refused(host,beta,kiln,"join:x","Join with an argument"),"Join argument"):return

	# ---- Alpha fires both cups at the kiln (clay consumed once each).
	place(host.world,BETA,centre(kiln))
	if not check(await refused(host,beta,kiln,"fire:jade","Beta fires from Maokong (the kiln is in Yingge)"),"Fire in the wrong region"):return
	place(host.world,ALPHA,centre(kiln)+Vector2(Venue.REACH+3.0,0.0))
	if not check(await refused(host,alpha,kiln,"fire:jade","Fire from far away"),"Far fire"):return
	place(host.world,ALPHA,centre(rack))
	if not check(await refused(host,alpha,rack,"fire:jade","Fire sent at the rack"),"Fire at the rack"):return
	if not check(count(host,ALPHA,"clay")==4,"Refusals took no clay"):return
	if not check(await act(host,alpha,ALPHA,"kiln","fire:jade"),"Alpha fires the jade cup"):return
	if not check(await act(host,alpha,ALPHA,"kiln","fire:amber"),"Alpha fires the amber cup"):return
	if not check(count(host,ALPHA,"clay")==2,"Two firings took exactly two clay"):return
	var jade_start:=int(crew(host,ALPHA).firing.jade)
	var amber_start:=int(crew(host,ALPHA).firing.amber)
	if not check(jade_start>=0 and amber_start>=jade_start,"Both kiln slots record a start minute"):return
	if not check(await wait_for(func():return own(alpha).firing.jade>0 and own(alpha).firing.amber>0),"Alpha sees both cups still firing"):return
	if not check(await refused(host,alpha,kiln,"fire:jade","Fire the jade slot while it is firing"),"Double fire"):return
	place(host.world,ALPHA,centre(rack))
	if not check(await refused(host,alpha,rack,"pack:jade","Pack while still firing"),"Early pack"):return
	if not check(await refused(host,beta,rack,"pack:jade","Beta packs with no kiln work"),"Beta pack unrelated"):return

	# ---- Five real game minutes in the kiln.
	if not check(await wait_for(func():return own(alpha).firing.jade==0 and own(alpha).firing.amber==0,30.0),"Both cups finish after the real five game minutes"):return
	if not check(float(host.world.state.time)>=float(maxi(jade_start,amber_start)+M.FIRE_MINUTES),"At least five game minutes passed since the later firing"):return

	# ---- Pack at the rack, privately.
	place(host.world,ALPHA,centre(rack)+Vector2(Venue.REACH+3.0,0.0))
	if not check(await refused(host,alpha,rack,"pack:jade","Pack from far away"),"Far pack"):return
	place(host.world,ALPHA,centre(kiln))
	if not check(await refused(host,alpha,kiln,"pack:jade","Pack sent at the kiln cell"),"Wrong pack cell"):return
	if not check(await act(host,alpha,ALPHA,"rack","pack:jade"),"Alpha packs the jade cup"):return
	if not check(await act(host,alpha,ALPHA,"rack","pack:amber"),"Alpha packs the amber cup"):return
	if not check(await refused(host,alpha,rack,"pack:jade","Pack from an empty slot"),"Empty slot pack"):return
	if not check(await wait_for(func():return own(alpha).cargo=={"jade":1,"amber":1} and own(alpha).firing=={"jade":-1,"amber":-1}),"Alpha sees one jade and one amber in the private box"):return
	if not check(own(beta).cargo=={"jade":0,"amber":0} and own(beta).delivered=={"jade":0,"amber":0},"Beta sees only their own zero cargo and an empty shared rack"):return
	if not leak_free([alpha,beta],"Packed"):return
	var alpha_crew:Dictionary=crew(host,ALPHA)
	var beta_crew:Dictionary=crew(host,BETA)
	if not check(int(alpha_crew.cargo.jade)==1 and int(alpha_crew.cargo.amber)==1 and int(beta_crew.cargo.jade)==0 and int(beta_crew.cargo.amber)==0,"Authoritative record: private cargo is Alpha's alone"):return

	# ---- Backup and recovery: private cargo survives a damaged primary save.
	if not check(host.world.save() and host.world.save() and FileAccess.file_exists(path+".bak"),"Two host saves leave a backup of the packed state"):return
	var good_text:=FileAccess.get_file_as_string(path)
	var damaged:=FileAccess.open(path,FileAccess.WRITE)
	if not check(damaged!=null,"Open the primary save to damage it"):return
	damaged.store_string("{not json")
	damaged.close()
	var recovered:=World.new()
	if not check(recovered.load_world(path) and recovered.recovered_from_backup,"A damaged primary recovers from the backup"):return
	var recovered_record:Dictionary=recovered.state.get(M.KEY,{})
	if not check(M.valid(recovered_record) and int(recovered_record.crews[ALPHA].cargo.jade)==1 and int(recovered_record.crews[ALPHA].cargo.amber)==1,"Recovered record keeps Alpha's private cargo"):return
	if not check(int(recovered_record.crews[BETA].cargo.jade)==0 and int(recovered_record.crews[BETA].cargo.amber)==0,"Recovered record gives Beta zero cargo"):return
	var rec_a:Dictionary=M.view(recovered_record,ALPHA,float(recovered.state.time))
	var rec_b:Dictionary=M.view(recovered_record,BETA,float(recovered.state.time))
	if not check(rec_a.cargo=={"jade":1,"amber":1} and rec_b.cargo=={"jade":0,"amber":0} and rec_a.joined and rec_b.joined,"Recovered views: each sees only their own cargo"):return
	var restored:=FileAccess.open(path,FileAccess.WRITE)
	restored.store_string(good_text)
	restored.close()
	var again:=World.new()
	if not check(again.load_world(path) and not again.recovered_from_backup and M.valid(again.state.get(M.KEY,{})),"Primary save restored for the rest of the run"):return

	# ---- Alpha's real transit Yingge -> Maokong.
	var epoch:=int(alpha.snapshot.players[alpha.own_id].get("travel_epoch",0))
	var transfer:Vector2i=World.TRANSIT.POINTS.yingge.transfer.cell
	place(host.world,ALPHA,centre(transfer))
	await create_timer(0.12).timeout
	alpha.perform("transit",transfer,"maokong")
	if not check(await wait_for(func():return str(alpha.snapshot.get("region_id",""))=="maokong" and not own(alpha).is_empty(),15.0),"Alpha arrives in Maokong by the real transit action"):return
	if not check(host.world.state.players[ALPHA].region=="maokong" and int(host.world.state.players[ALPHA].travel_epoch)==epoch+1,"Server records the new region and travel epoch"):return
	if not check(await wait_for(func():return own(alpha).joined==true and own(alpha).cargo=={"jade":1,"amber":1}),"Alpha's private cargo travelled with them"):return
	if not leak_free([alpha,beta],"Arrived"):return

	# ---- Deliver at the table.
	place(host.world,ALPHA,centre(table)+Vector2(Venue.REACH+3.0,0.0))
	if not check(await refused(host,alpha,table,"deliver","Deliver from far away"),"Far deliver"):return
	place(host.world,ALPHA,centre(leaf))
	if not check(await refused(host,alpha,leaf,"deliver","Deliver sent at the leaf cell"),"Wrong deliver cell"):return
	if not check(await refused(host,beta,table,"deliver","Beta delivers an empty box"),"Empty deliver"):return
	if not check(await act(host,alpha,ALPHA,"table","deliver"),"Alpha delivers the box at the table"):return
	if not check(await wait_for(func():return own(beta).delivered=={"jade":1,"amber":1} and own(alpha).delivered=={"jade":1,"amber":1} and own(alpha).cargo=={"jade":0,"amber":0}),"Both see one jade and one amber on the shared rack; Alpha's box is empty"):return
	if not check(await refused(host,alpha,table,"deliver","Deliver twice"),"Deliver twice"):return
	if not check(await refused(host,alpha,table,"serve:chacha:light:jade","Serve with no tea in the pot"),"Serve without tea"):return
	if not check(await refused(host,alpha,table,"claim","Claim before earning"),"Claim before earned"):return

	# ---- Beta puts tea at the leaf table.
	place(host.world,BETA,centre(leaf)+Vector2(Venue.REACH+3.0,0.0))
	if not check(await refused(host,beta,leaf,"tea:light","Tea from far away"),"Far tea"):return
	place(host.world,BETA,centre(leaf))
	if not check(await refused(host,beta,table,"tea:light","Tea sent at the table cell"),"Wrong tea cell"):return
	for bad in ["tea","tea:","tea:green","tea:LIGHT"]:
		if not check(await refused(host,beta,leaf,bad,"bad tea extra '%s'"%bad),"bad tea"):return
	place(host.world,ALPHA,centre(leaf))
	if not check(await refused(host,alpha,leaf,"tea:light","Alpha has no tea in the bag"),"Tea without stock"):return
	if not check(await act(host,beta,BETA,"leaf","tea:light") and await act(host,beta,BETA,"leaf","tea:deep"),"Beta puts light and deep tea out"):return
	if not check(count(host,BETA,"tea_light")==1 and count(host,BETA,"tea_deep")==1,"Beta's bag paid one of each tea"):return
	if not check(await wait_for(func():return own(alpha).tea=={"light":1,"deep":1} and own(beta).tea=={"light":1,"deep":1}),"Both see one light and one deep tea in the pot"):return

	# ---- Incorrect serves consume nothing.
	place(host.world,BETA,centre(table))
	for wrong in ["chacha:deep:jade","chacha:light:amber","chacha:deep:amber","xinghe:light:amber","xinghe:deep:jade","xinghe:light:jade"]:
		if not check(await refused(host,beta,table,"serve:"+wrong,"Wrong pairing "+wrong),"Wrong pairing"):return
	for bad in ["serve","serve:","serve:chacha","serve:chacha:light","serve:nobody:light:jade","serve:chacha:green:jade","serve:chacha:light:red"]:
		if not check(await refused(host,beta,table,bad,"bad serve extra '"+bad+"'"),"bad serve"):return
	if not check(own(beta).tea=={"light":1,"deep":1} and own(beta).delivered=={"jade":1,"amber":1} and own(beta).served==[],"Nothing was consumed or served"):return
	place(host.world,BETA,centre(table)+Vector2(Venue.REACH+3.0,0.0))
	if not check(await refused(host,beta,table,"serve:chacha:light:jade","Correct serve from far away"),"Far serve"):return
	place(host.world,BETA,centre(leaf))
	if not check(await refused(host,beta,leaf,"serve:chacha:light:jade","Serve sent at the leaf cell"),"Wrong serve cell"):return

	# ---- Correct serves.
	if not check(await act(host,beta,BETA,"table","serve:chacha:light:jade"),"Beta serves Chacha light tea in a jade cup"):return
	if not check(await wait_for(func():return own(alpha).served==["chacha"] and own(alpha).tea=={"light":0,"deep":1} and own(alpha).delivered=={"jade":0,"amber":1}),"Both see Chacha served and one tea and one cup used"):return
	if not check(await refused(host,beta,table,"serve:chacha:light:jade","Chacha served twice"),"Serve twice"):return
	if not check(await refused(host,alpha,table,"claim","Claim after only one guest"),"Early claim"):return
	if not check(await act(host,alpha,ALPHA,"table","serve:xinghe:deep:amber"),"Alpha serves Xinghe deep tea in an amber cup"):return
	if not check(await wait_for(func():return own(alpha).served==["chacha","xinghe"] and own(beta).served==["chacha","xinghe"] and own(alpha).notes==["chacha","xinghe"]),"Both see both guests served and both notes"):return
	if not check(own(alpha).tea=={"light":0,"deep":0} and own(alpha).delivered=={"jade":0,"amber":0},"The shared pot and rack are empty"):return
	if not check(own(alpha).earned==true and own(beta).earned==true and own(alpha).claimed==false and own(beta).claimed==false and held(alpha)==0 and held(beta)==0,"Both contributors earned, nobody claimed, no keepsake yet"):return
	var earned:Array=(record(host).earned as Array).duplicate()
	earned.sort()
	var both:=[ALPHA,BETA]
	both.sort()
	if not check(earned==both and (record(host).claimed as Array).is_empty() and (record(host).batch as Array).is_empty(),"Authoritative lists: two earned, none claimed, batch closed"):return
	if not leak_free([alpha,beta],"Earned"):return

	# ---- Claims: each exactly once.
	place(host.world,ALPHA,centre(table)+Vector2(Venue.REACH+3.0,0.0))
	if not check(await refused(host,alpha,table,"claim","Claim from far away"),"Claim reach"):return
	place(host.world,ALPHA,centre(table))
	if not check(await refused(host,alpha,leaf,"claim","Claim sent at the leaf cell"),"Claim wrong cell"):return
	if not check(await refused(host,alpha,table,"claim:x","Claim with an argument"),"Claim argument"):return
	var claim_seq:=alpha.perform(M.ACTION,table,"claim")
	if not check(await wait_for(func():return completions[alpha].has(claim_seq) and completions[alpha][claim_seq].ok==true),"Alpha claims"):return
	if not check(await wait_for(func():return held(alpha)==1 and own(alpha).claimed==true),"Alpha holds one two-tone cup"):return
	if not check(await refused(host,alpha,table,"claim","Second claim") and held(alpha)==1,"A second claim is refused"):return
	alpha.request_action.rpc_id(1,claim_seq,M.ACTION,table,"claim",str(alpha.snapshot.get("region_id","")),int(alpha.snapshot.players[alpha.own_id].get("travel_epoch",0)))
	for i in range(20):await process_frame
	if not check(count(host,ALPHA,M.KEEPSAKE)==1,"A resent claim sequence grants nothing more"):return
	if not check(own(beta).earned==true and own(beta).claimed==false and held(beta)==0,"Beta's earned/claimed flags are private and untouched"):return
	if not check(await act(host,beta,BETA,"table","claim") and await wait_for(func():return held(beta)==1 and own(beta).claimed==true),"Beta claims"):return
	if not check(await refused(host,beta,table,"claim","Beta claims twice") and held(beta)==1,"Beta cannot claim twice"):return
	if not check((record(host).earned as Array).is_empty() and (record(host).claimed as Array).size()==2,"Authoritative lists: nothing earned, two claimed"):return
	if not check(own(alpha).claimed==true and own(beta).claimed==true,"Both views show claimed"):return
	if not leak_free([alpha,beta],"Claimed"):return

	# ---- Save + reload.
	if not check(host.world.save(),"Host saves"):return
	var saved:=World.new()
	if not check(saved.load_world(path) and not saved.recovered_from_backup,"Reload the saved room from the primary file"):return
	var rec:Dictionary=saved.state.get(M.KEY,{})
	var claimed:Array=(rec.get("claimed",[]) as Array).duplicate()
	claimed.sort()
	if not check(M.valid(rec) and claimed==both and (rec.earned as Array).is_empty(),"Reloaded record: both claimed once, none earned"):return
	if not check(int(saved.state.players[ALPHA].inventory.get(M.KEEPSAKE,0))==1 and int(saved.state.players[BETA].inventory.get(M.KEEPSAKE,0))==1,"Reloaded bags hold one cup each"):return
	if not check(int(saved.state.players[ALPHA].inventory.get("clay",0))==2 and int(saved.state.players[BETA].inventory.get("tea_light",0))==1 and int(saved.state.players[BETA].inventory.get("tea_deep",0))==1,"Reloaded bags kept the exact leftovers"):return
	if not check(World.TEA_CERAMICS.own_record(saved.state,ALPHA).comparison_complete==true and World.TEA_CERAMICS.own_record(saved.state,BETA).comparison_complete==true,"Reloaded tea comparison records survive"):return
	var parsed:Variant=JSON.parse_string(FileAccess.get_file_as_string(path))
	if not check(parsed is Dictionary and Schema.validate(parsed,World.CROPS,World.BUILD,World.RECIPES,World.SIZE,World.TREE_TIME),"Saved file passes SaveSchema"):return
	var after_a:Dictionary=M.view(rec,ALPHA,float(saved.state.time))
	var after_b:Dictionary=M.view(rec,BETA,float(saved.state.time))
	if not check(after_a.claimed==true and after_b.claimed==true and after_a.served==["chacha","xinghe"] and after_a.cargo=={"jade":0,"amber":0},"Reloaded views: both claimed, both guests served"):return
	finish(0)
