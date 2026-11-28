extends "res://tests/network_egg_basket.gd"
## 冬至・紅白圓仔日 的伺服器整合：真實 loopback WS 專服 + 兩位 client Session。
##
## Contract (World.WINTER_SOLSTICE = S): ACTION/KEY "winter_solstice", VIEW_KEY "own_winter_solstice", KEEPSAKE "solstice_pattern_bowl".
## Actions at Community.table_cell(state) (HOME, picnic gate, reach 3.2), extra "<action>" or "<action>:<arg>".
##
## DISCLOSURE (preseeded fixtures, not played through): picnic=true and community.table are saved; the clock is written on
## host.world.state.time (winter day 8 = doy 49 open, then day 11+1 = doy 52 replay; only ever moved forward); positions are
## written on host.world.state.players[token].x/y. Cell, reach, gates and every solstice step go through the real network
## action path. Build/remove uses the host World's "build"/"remove" directly (fixture driver, not network).
const Community=preload("res://scripts/community.gd")
const S=World.WINTER_SOLSTICE
const Stories=preload("res://scripts/winter_solstice_stories.gd")
const Village=World.Village
const NO_AT:=Vector2i(-99999,-99999)
const ALPHA:="solstice-net-alpha-3k9d"
const BETA:="solstice-net-beta-6w1p"
const DAY:=1440.0
const OPEN:=49.0*1440.0+600.0 # winter day 8
const REPLAY:=52.0*1440.0+600.0 # winter replay
var completions:Dictionary={}
var rid:=0

func finish(code:int)->void:
	for index in range(sessions.size()-1,-1,-1):
		if not sessions[index].shutting_down:sessions[index].shutdown()
	for suffix in ["",".bak",".tmp",".bak.staged"]:
		if FileAccess.file_exists(path+suffix):DirAccess.remove_absolute(path+suffix)
	print("WINTER_SOLSTICE_SESSION checks=%d exit=%d"%[checks,code])
	quit(code)

func own(session:Session)->Dictionary:
	var value:Variant=session.snapshot.get(S.VIEW_KEY,{})
	return value if value is Dictionary else {}

func batch_of(session:Session)->Dictionary:
	var value:Variant=own(session).get("batch",{})
	return value if value is Dictionary else {}

func held(session:Session)->int:
	return int(session.snapshot.get("players",{}).get(session.own_id,{}).get("inventory",{}).get(S.KEEPSAKE,0))

func place(world:World,token:String,spot:Vector2)->void:
	world.state.players[token].x=spot.x
	world.state.players[token].y=spot.y

func free_port()->int:
	var listener:=TCPServer.new()
	if listener.listen(0,"127.0.0.1")!=OK:return 0
	var port:=listener.get_local_port()
	listener.stop()
	return port

func record(host:Session)->Dictionary:
	var raw:Variant=host.world.state.get(S.KEY,{})
	return raw if raw is Dictionary else {}

## Forward-only clock write on the authoritative host.
func clock(host:Session,to:float,label:String)->bool:
	if not check(to>=float(host.world.state.time),"Clock only moves forward: "+label):return false
	host.world.state.time=to
	return true

func send(session:Session,table:Vector2i,extra:String,at:=NO_AT)->Dictionary:
	await create_timer(0.12).timeout
	var sequence:=session.perform(S.ACTION,table if at==NO_AT else at,extra)
	if not await wait_for(func():return completions[session].has(sequence)):return {"ok":null}
	return completions[session][sequence]

func ok(session:Session,table:Vector2i,extra:String)->bool:
	return (await send(session,table,extra)).get("ok")==true

func ok_at(session:Session,extra:String,at:Vector2i)->bool:
	return (await send(session,at,extra,at)).get("ok")==true

func carrying_of(session:Session)->String:
	return str(own(session).get("carrying",""))

func leak_free(viewers:Array,label:String)->bool:
	for viewer in viewers:
		var text:=JSON.stringify(viewer.snapshot)
		var view:=JSON.stringify(own(viewer))
		if not check(not viewer.snapshot.has(S.KEY) and not text.contains(ALPHA) and not text.contains(BETA),label+": no raw record or actor token in snapshot"):return false
		if not check(not view.contains("cooks") and not view.contains(ALPHA) and not view.contains(BETA),label+": own view holds no identity"):return false
	return true

func run()->void:
	if not check(S.ACTION=="winter_solstice" and S.KEY=="winter_solstice" and S.VIEW_KEY=="own_winter_solstice" and S.KEEPSAKE=="solstice_pattern_bowl","Contract constants"):return
	if not check(int(OPEN/DAY)%56==49 and int(REPLAY/DAY)%56==52,"Fixture days are winter 8 (doy 49) and winter replay (doy 52)"):return
	var fixture:=World.new()
	fixture.save_path=path
	fixture.state.picnic=true
	fixture.state.time=OPEN
	fixture.state.community={"table":Community.cell_key(Community.CANDIDATES[0])}
	for token in [ALPHA,BETA]:fixture.add_player(token,"冬至客")
	if not check(Community.valid(fixture.state) and fixture.save(),"Save a winter day 8 picnic world with a community table"):return
	var port:=free_port()
	if not check(port>0,"Allocate a loopback port"):return
	var host:=make_session("SolsticeHost","solstice-host")
	if not check(host.host(port,"冬至",path,ROOM,"127.0.0.1",true,"websocket")==OK,"Start the dedicated WS room"):return
	if not clock(host,OPEN,"open"):return
	var table:=Community.table_cell(host.world.state)
	if not check(table!=Community.NO_CELL,"The community table is placed"):return
	var near:=Vector2(table)+Vector2(0.5,0.5)
	for token in [ALPHA,BETA]:place(host.world,token,near)
	var address:="ws://127.0.0.1:%d"%port
	var alpha:=make_session("Alpha",ALPHA)
	var beta:=make_session("Beta",BETA)
	for s in [alpha,beta]:
		completions[s]={}
		s.action_completed.connect(func(sequence:int,action:String,result:Dictionary):if action==S.ACTION:completions[s][sequence]=result)
	if not check(alpha.join(address,port,"冬至客",ROOM)==OK and beta.join(address,port,"冬至客",ROOM)==OK,"Join alpha and beta"):return
	if not check(await wait_for(func():return not own(alpha).is_empty() and not own(beta).is_empty()),"Both clients receive their own solstice view"):return
	for token in [ALPHA,BETA]:place(host.world,token,near)
	if not check(own(alpha).calendar.phase=="open" and own(alpha).joined==false and batch_of(alpha).stage=="idle","Open phase, nobody joined, idle pot"):return

	# Gates: distance, not joined, bad arguments.
	place(host.world,BETA,near+Vector2(5.0,0.0))
	var before:=JSON.stringify(record(host))
	if not check((await send(beta,table,"join")).get("ok")==false and JSON.stringify(record(host))==before,"Join from 5 tiles is refused and writes nothing"):return
	place(host.world,BETA,near)
	if not check((await send(alpha,table,"roll:red")).get("ok")==false,"Roll before joining is refused"):return
	for s in [alpha,beta]:
		if not check(await ok(s,table,"join"),"Join the hearth"):return
	if not check((await send(alpha,table,"roll:green")).get("ok")==false,"Unknown colour is refused"):return

	# Alpha rolls 2 red, Beta 2 white into one shared pot.
	for step in ["roll:red","roll:red"]:
		if not check(await ok(alpha,table,step),"Alpha "+step):return
	if not check((await send(alpha,table,"roll:red")).get("ok")==false,"A third red is refused"):return
	if not check((await send(beta,table,"boil")).get("ok")==false,"Boil before 2 red + 2 white is refused"):return
	for step in ["roll:white","roll:white"]:
		if not check(await ok(beta,table,step),"Beta "+step):return
	if not check(await wait_for(func():return batch_of(alpha).get("red")==2 and batch_of(alpha).get("white")==2 and batch_of(beta).get("red")==2 and batch_of(beta).get("white")==2),"Both clients see the same shared batch: 2 red + 2 white"):return
	if not check(batch_of(alpha).stage=="dough" and own(alpha).contributed==true and own(beta).contributed==true,"Dough stage, both contributed"):return
	if not check((await send(alpha,table,"scoop")).get("ok")==false,"Scoop before boil is refused"):return
	if not check((await send(alpha,table,"gift:xiaoli")).get("ok")==false and (await send(alpha,table,"take:xiaoli")).get("ok")==false,"Gift or take before scooping is refused"):return

	# Beta boils; duplicate and too-early gates; then six game minutes advance on the host.
	if not check(await ok(beta,table,"boil"),"Beta boils"):return
	var start:float=float(record(host).batch.start)
	if not check(await wait_for(func():return batch_of(alpha).stage=="boiling" and batch_of(beta).stage=="boiling"),"Both see the pot boiling"):return
	if not check((await send(alpha,table,"boil")).get("ok")==false,"A duplicate boil is refused"):return
	if not check((await send(alpha,table,"roll:white")).get("ok")==false,"Rolling into a boiling pot is refused"):return
	if not clock(host,start+5.0,"too early"):return
	if not check((await send(alpha,table,"scoop")).get("ok")==false and record(host).batch.scooped==false,"Scoop after 5 minutes is too early"):return
	if not clock(host,start+6.0,"boiled"):return
	if not check(await wait_for(func():return batch_of(alpha).stage=="floating" and batch_of(beta).stage=="floating"),"Both see the pot floating"):return
	if not check(not own(alpha).earned and not own(beta).earned,"Nobody has earned the bowl before gifting"):return
	if not check(await ok(alpha,table,"scoop"),"Alpha scoops"):return
	if not check((await send(beta,table,"scoop")).get("ok")==false,"A duplicate scoop is refused"):return
	if not check(await wait_for(func():return batch_of(alpha).stage=="serving" and int(batch_of(beta).bowls)==3),"Both see three bowls"):return
	if not check((await send(alpha,table,"take:xiaoli")).get("ok")==true,"Alpha takes a bowl for xiaoli at the table"):return
	if not check(await wait_for(func():return carrying_of(alpha)=="xiaoli" and (own(alpha).get("carried_destinations",[]) as Array).has("xiaoli")),"Alpha's view shows the carried bowl and reservation"):return
	if not check(int(batch_of(alpha).bowls)==3 and batch_of(alpha).served==[] and not own(alpha).earned,"Taking leaves the bowls undistributed"):return
	if not check((await send(beta,table,"take:xiaoli")).get("ok")==false,"A reserved recipient cannot be taken by another player"):return
	if not check((await send(alpha,table,"gift:xiaoli")).get("ok")==false,"Public gift is refused"):return
	if not check((await send(alpha,table,"deliver:xiaoli",table)).get("ok")==false,"Delivering at the table is refused"):return
	place(host.world,ALPHA,Vector2(Village.resident_cell(host.world.state,"milu"))+Vector2(0.5,0.5))
	if not check((await send(alpha,table,"deliver:xiaoli",Village.resident_cell(host.world.state,"milu"))).get("ok")==false,"Delivering to the wrong resident is refused"):return
	place(host.world,ALPHA,Vector2(Village.resident_cell(host.world.state,"xiaoli"))+Vector2(0.5,0.5))
	if not check(await ok_at(alpha,"deliver:xiaoli",Village.resident_cell(host.world.state,"xiaoli")),"Alpha delivers the bowl beside xiaoli"):return
	if not check(await wait_for(func():return carrying_of(alpha)=="" and int(batch_of(beta).bowls)==2 and batch_of(beta).served==["xiaoli"] and own(alpha).earned==true and own(beta).earned==true),"Both contributors earned from one delivery; shared bowls 2"):return
	if not check(Stories.available(alpha.snapshot)==["xiaoli"] and Stories.available(beta.snapshot)==["xiaoli"],"Story availability follows the shared delivery on both clients"):return
	if not check((await send(alpha,table,"deliver:xiaoli",Village.resident_cell(host.world.state,"xiaoli"))).get("ok")==false,"A duplicate delivery is refused"):return
	place(host.world,ALPHA,near)
	if not check((await send(alpha,table,"take:xiaoli")).get("ok")==false,"A duplicate recipient is refused"):return
	if not check(own(alpha).claimed==false and own(beta).claimed==false,"Earned, not yet claimed"):return
	if not check(await ok(beta,table,"take:milu") and await wait_for(func():return carrying_of(beta)=="milu"),"Beta takes a bowl for milu"):return
	if not check(await ok(beta,table,"put_back") and await wait_for(func():return carrying_of(beta)==""),"Beta puts the bowl back"):return
	if not check(await ok(beta,table,"take:milu") and await wait_for(func():return carrying_of(beta)=="milu"),"Beta takes milu's bowl again"):return
	place(host.world,BETA,Vector2(Village.resident_cell(host.world.state,"milu"))+Vector2(0.5,0.5))
	if not check(await ok_at(beta,"deliver:milu",Village.resident_cell(host.world.state,"milu")) and await wait_for(func():return int(batch_of(alpha).bowls)==1),"Beta delivers milu; a later delivery adds nothing new"):return
	place(host.world,BETA,near)

	# Claims: each contributor exactly once; replay of a sequence grants nothing more.
	if not check(held(alpha)==0 and held(beta)==0,"No bowl before claiming"):return
	var claim_seq:=alpha.perform(S.ACTION,table,"claim")
	if not check(await wait_for(func():return completions[alpha].has(claim_seq)) and completions[alpha][claim_seq].ok==true,"Alpha claims"):return
	if not check(await wait_for(func():return held(alpha)==1 and own(alpha).claimed==true),"Alpha holds one bowl"):return
	if not check((await send(alpha,table,"claim")).get("ok")==false and held(alpha)==1,"A second claim is refused"):return
	alpha.request_action.rpc_id(1,claim_seq,S.ACTION,table,"claim",str(alpha.snapshot.get("region_id","home")),int(alpha.snapshot.players[alpha.own_id].get("travel_epoch",0)))
	for i in range(20):await process_frame
	if not check(int(host.world.state.players[ALPHA].inventory.get(S.KEEPSAKE,0))==1,"A resent claim sequence grants nothing more"):return
	if not check(own(beta).earned==true and own(beta).claimed==false and held(beta)==0,"Beta's earned flag is private and unclaimed"):return
	if not leak_free([alpha,beta],"Open phase"):return

	# Save + reload keeps the record, the bowl, and Beta's qualified-but-unclaimed flag.
	if not check(host.world.save(),"Host saves"):return
	var saved:=World.new()
	if not check(saved.load_world(path),"Reload the saved room"):return
	var rec:Dictionary=saved.state.get(S.KEY,{})
	if not check(S.valid(rec) and (rec.claimed as Array)==[ALPHA] and (rec.earned as Array)==[BETA],"Reloaded record: Alpha claimed, Beta earned"):return
	if not check(int(saved.state.players[ALPHA].inventory.get(S.KEEPSAKE,0))==1,"Reloaded bag keeps the bowl"):return
	var view_b:=saved.winter_solstice_view(BETA)
	var view_a:=saved.winter_solstice_view(ALPHA)
	if not check(view_b.earned==true and view_b.claimed==false and view_a.claimed==true and int(view_a.batch.bowls)==1,"Reloaded views keep qualified flag and shared batch"):return
	if not build_and_remove(host.world):return

	# Replay (winter day 12): private pots, privacy, lifetime single award kept.
	var shared_before:Dictionary=record(host).batch.duplicate(true)
	if not clock(host,REPLAY,"replay"):return
	for token in [ALPHA,BETA]:place(host.world,token,near)
	if not check(await wait_for(func():return own(alpha).calendar.phase=="replay" and own(beta).calendar.phase=="replay" and batch_of(alpha).stage=="idle" and batch_of(beta).stage=="idle"),"Replay: both start with an empty private pot"):return
	for step in ["roll:red","roll:white"]:
		if not check(await ok(alpha,table,step),"Replay Alpha "+step):return
	if not check(await wait_for(func():return batch_of(alpha).red==1 and batch_of(alpha).white==1),"Alpha's private pot shows 1 red + 1 white"):return
	if not check(batch_of(beta).stage=="idle" and batch_of(beta).red==0 and batch_of(beta).white==0 and own(beta).contributed==false,"Beta sees nothing of Alpha's private pot"):return
	if not check(record(host).batch==shared_before,"Replay never writes the shared pot"):return
	for step in ["roll:red","roll:white","boil"]:
		if not check(await ok(alpha,table,step),"Replay Alpha "+step):return
	var pot_start:float=float(record(host).players[ALPHA].batch.start)
	if not clock(host,pot_start+5.0,"replay too early"):return
	if not check((await send(alpha,table,"scoop")).get("ok")==false,"Replay scoop after 5 minutes is too early"):return
	if not clock(host,pot_start+6.0,"replay boiled"):return
	for step in ["scoop","gift:aru"]:
		if not check(await ok(alpha,table,step),"Replay Alpha "+step):return
	if not check(await wait_for(func():return own(alpha).batch.served==["aru"]),"Alpha's private serving recorded"):return
	if not check(batch_of(beta).stage=="idle" and batch_of(beta).served==[],"Beta's pot is untouched by Alpha's replay serving"):return
	if not check(Stories.available(alpha.snapshot)==["aru"] and Stories.available(beta.snapshot).is_empty(),"An individual replay story is visible only to the player who served its bowl"):return
	if not check((await send(alpha,table,"claim")).get("ok")==false and held(alpha)==1,"Replay gives Alpha no second award"):return
	if not check(await ok(beta,table,"claim") and await wait_for(func():return held(beta)==1 and own(beta).claimed==true),"Beta claims the earned bowl in replay (any date)"):return
	if not check((await send(beta,table,"claim")).get("ok")==false and held(beta)==1,"Beta cannot claim twice"):return
	if not leak_free([alpha,beta],"Replay"):return
	if not await release_on_disconnect(host,alpha,beta,table,near):return
	finish(0)

func release_on_disconnect(host:Session,alpha:Session,beta:Session,table:Vector2i,near:Vector2)->bool:
	if not clock(host,56.0*DAY+OPEN,"following winter"):return false
	for token in [ALPHA,BETA]:place(host.world,token,near)
	for step:String in ["join","roll:red","roll:red","roll:white","roll:white","boil"]:
		if not check(await ok(beta,table,step),"Next winter beta "+step):return false
	if not clock(host,float(record(host).batch.start)+6.0,"next winter boiled"):return false
	for step:String in ["scoop","take:aru"]:
		if not check(await ok(beta,table,step),"Next winter beta "+step):return false
	var visible_beta:=BETA.sha256_text().left(16)
	if not check(await wait_for(func():return alpha.snapshot.players.get(visible_beta,{}).get("solstice_carrying",false)),"Another player sees the carried bowl flag"):return false
	beta.shutdown()
	if not check(await wait_for(func():return not host.world.winter_solstice_carriers().has(BETA)),"Peer disconnect puts the bowl back"):return false
	return check(int(record(host).batch.bowls)==3 and record(host).batch.served.is_empty(),"Disconnect neither serves nor loses a bowl")

func build_and_remove(world:World)->bool:
	var token:=ALPHA
	var person:Dictionary=world.state.players[token]
	var cell:=Vector2i(-1,-1)
	for probe in range(0,40):
		var c:=Vector2i(50+probe%4,22+probe/4)
		if not world.blocked(c) and not world.state.objects.has(World.key(c)) and not world.state.objects.has(World.key(c+Vector2i(1,0))):
			cell=c
			break
	if not check(cell.x>=0,"Found a free home cell"):return false
	person.x=cell.x+1.5
	person.y=cell.y+0.5
	rid+=1
	var built:=world.act(token,"ws-%d"%rid,"build",cell,S.KEEPSAKE)
	if not check(built.get("ok")==true and str(world.state.objects.get(World.key(cell),{}).get("type",""))==S.KEEPSAKE and int(person.inventory.get(S.KEEPSAKE,0))==0,"Bowl placed and consumed: "+str(built.get("message",""))):return false
	rid+=1
	var removed:=world.act(token,"ws-%d"%rid,"remove",cell,"")
	return check(removed.get("ok")==true and int(person.inventory.get(S.KEEPSAKE,0))==1 and not world.state.objects.has(World.key(cell)),"Removing refunds exactly one bowl: "+str(removed.get("message","")))
