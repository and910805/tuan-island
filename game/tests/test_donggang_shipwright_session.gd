extends "res://tests/test_dadaocheng_street_session.gd"
## 東港港邊船匠夜的伺服器整合：真實 loopback WS 專服（同機）+ 兩個隔離 client Session。
##
## DISCLOSURE (preseeded fixtures, not played through): picnic=true; the Salt Pan route letter is written as
## salt_pan.players[token]=RECORD+letter (route_open); both players are written straight into region "donggang" at
## S.ARRIVAL with travel_book.visited.donggang (nobody rides the bus). The clock is host.world.state.time: year 1 autumn 6
## 10:00 (invite, closed to work), then autumn 7 10:00 (open, forward only), and at the end year 2 (a rest year).
## Players are moved by writing x/y on the host. Everything else is the real Session.perform path, snapshot views,
## the real save file (per-process user:// temp, removed in finish()), World load and a real shutdown/reconnect.
## Home exhibit: the owner's home position and the new visitor's position are seeded, then real WS build/remove.
const S=preload("res://scripts/donggang_shipwright.gd")
const SaltFixture=preload("res://tests/test_dongshi_harbor_session.gd")
const Host=preload("res://scripts/donggang_shipwright_host.gd")
const HistoryIndex=preload("res://scripts/history_index.gd")
const PA:="donggang-net-alpha-4k7d"
const PB:="donggang-net-beta-8w2n"
const DR:="donggang"
const DG_DAY:=1440.0
const INVITE:=33.0*DG_DAY+600.0
const OPEN:=34.0*DG_DAY+600.0
const YEAR2:=56.0*DG_DAY+34.0*DG_DAY+600.0

func finish(code:int)->void:
	for index in range(sessions.size()-1,-1,-1):
		if not sessions[index].shutting_down:sessions[index].shutdown()
	for suffix in ["",".bak",".tmp",".bak.staged"]:
		if FileAccess.file_exists(path+suffix):DirAccess.remove_absolute(path+suffix)
	print("DONGGANG_SHIPWRIGHT_SESSION checks=%d exit=%d"%[checks,code])
	quit(code)

func act(session:Session,site:String,extra:String)->Dictionary:
	await create_timer(0.15).timeout
	var offset:int=notices[session].size()
	session.perform(S.ACTION,S.SITE_CELLS[site],extra)
	if not await wait_for(func():return notices[session].size()>offset):return {"ok":null,"message":"no notice"}
	return notices[session][offset]

func rec(host:Session)->Dictionary:
	var raw:Variant=host.world.state.get(S.KEY,{})
	return raw if raw is Dictionary else {"invalid":true}

func view(session:Session,key:String)->Dictionary:
	var raw:Variant=session.snapshot.get(key,{})
	return raw if raw is Dictionary else {}

func at(host:Session,token:String,site:String)->void:
	place(host,token,Vector2(S.SITE_CELLS[site])+Vector2(0.5,0.5))

func boats(world:World,token:String)->int:
	return int(world.state.players[token].inventory.get(S.REWARD,0))

func shared_host(alpha:Session,beta:Session,site:String)->bool:
	var a:=Host.visit(alpha.snapshot)
	var b:=Host.visit(beta.snapshot)
	return a.get("site")==site and a==b

func bags(host:Session)->String:
	return JSON.stringify([host.world.state.players[PA].inventory,host.world.state.players[PB].inventory])

## A refused request leaves the record and both bags exactly as they were.
func refused(host:Session,who:Session,standing:String,site:String,extra:String,note:String)->bool:
	var before:=JSON.stringify(rec(host))+bags(host)
	at(host,str(who.profile.token),standing)
	var reply:Dictionary=await act(who,site,extra)
	return check(reply.get("ok")==false and JSON.stringify(rec(host))+bags(host)==before,"Refused: %s (%s)"%[note,reply.get("message","")])

func private_ok(viewer:Session)->bool:
	if viewer.snapshot.has(S.KEY):return false
	for key in viewer.snapshot:
		var encoded:=JSON.stringify(viewer.snapshot[key])
		if encoded.contains(PA) or encoded.contains(PB):
			print("DONGGANG_SNAPSHOT_TOKEN_FIELD ",key)
			return false
	for entry in notices[viewer]:
		if JSON.stringify(entry).contains(PA) or JSON.stringify(entry).contains(PB):return false
	return true

func run()->void:
	if not check(S.ACTION=="donggang_shipwright" and S.REGION==DR and S.VIEW_KEY=="own_donggang_shipwright" and S.PUBLIC_KEY=="donggang_shipwright_public" and S.REWARD=="donggang_model_boat","Contract keys and region"):return
	if not check(S.calendar(INVITE).phase=="invite" and S.calendar(OPEN).phase=="open" and S.calendar(OPEN).year==1 and S.calendar(YEAR2).year==2 and S.calendar(YEAR2).phase=="rest","Fixture clocks: invite, open, year-2 rest"):return
	var fixture:=World.new()
	fixture.save_path=path
	fixture.state.picnic=true
	fixture.state.time=INVITE
	for token in [PA,PB]:
		fixture.add_player(token,"東港客")
		var person:Dictionary=fixture.state.players[token]
		person.region=DR
		person.travel_book.visited[DR]=true
		person.x=S.ARRIVAL.x
		person.y=S.ARRIVAL.y
	SaltFixture.seed_salt_access(fixture,[PA,PB])
	if not check(World.SALT_PAN.route_open(fixture.state,PA) and fixture.save() and fixture.state.get(S.KEY,{}).is_empty(),"Save a picnic world with route access, two players in donggang and no board"):return
	var port:=free_port()
	if not check(port>0,"Allocate a loopback port"):return
	var host:=make_session("DonggangHost","donggang-host")
	var host_error:=host.host(port,"東港",path,ROOM,"127.0.0.1",true,"websocket")
	if not check(host_error==OK,"Start the dedicated WS room on the fixture (%s, %s)"%[error_string(host_error),notices[host]]):return
	var alpha:=make_session("Alpha",PA)
	var beta:=make_session("Beta",PB)
	if not check(alpha.join("ws://127.0.0.1:%d"%port,port,"東港客",ROOM)==OK and beta.join("ws://127.0.0.1:%d"%port,port,"東港客",ROOM)==OK,"Join two isolated clients"):return
	if not check(await wait_for(func():return not alpha.own_id.is_empty() and not beta.own_id.is_empty() and region_of(alpha)==DR and region_of(beta)==DR and not view(alpha,S.VIEW_KEY).is_empty() and not view(beta,S.PUBLIC_KEY).is_empty()),"Both clients are in donggang with own + public views"):return
	if not check(shared_host(alpha,beta,"guide"),"Both clients see Ah-Rong preparing by the guide"):return
	var own_history:=HistoryIndex.view(alpha.snapshot,HistoryIndex.VIEW_PLACE,DR,str(alpha.own_id))
	var other_history:=HistoryIndex.view(alpha.snapshot,HistoryIndex.VIEW_PLACE,DR,str(beta.own_id))
	if not check(own_history.opened==2 and other_history.opened==0,"Travel history on the wire opens the two memories only for this viewer"):return
	# ---- Off-cycle and wrong-site refusals change nothing ----
	if not await refused(host,alpha,"paint","paint","paint:blue","paint on the invite day, before opening"):return
	host.world.state.time=OPEN
	if not check(await wait_for(func():return view(alpha,S.PUBLIC_KEY).get("phase","")=="open" and view(beta,S.PUBLIC_KEY).get("can_write",false)==true),"Both clients see the board open"):return
	if not check(shared_host(alpha,beta,"paint"),"Both clients see Ah-Rong working by the paint table"):return
	if not await refused(host,alpha,"flags","paint","paint:blue","paint while standing at the flags table"):return
	if not await refused(host,alpha,"paint","flags","flag:fish","flag from the paint table"):return
	if not await refused(host,alpha,"paint","pier","claim","claim from the paint table"):return
	if not await refused(host,alpha,"paint","paint","paint:purple","unknown colour"):return
	if not await refused(host,alpha,"paint","paint","plant:blue","unknown verb"):return
	if not await refused(host,alpha,"pier","pier","claim","claim before taking part"):return
	host.world.state.players[PB].region=World.REGIONS.HOME
	place(host,PB,Vector2(36.5,34.5))
	if not check(await wait_for(func():return region_of(beta)==World.REGIONS.HOME and not beta.snapshot.has(S.VIEW_KEY)),"Beta is posed at home without shipwright views"):return
	var wrong:Dictionary=await act(beta,"flags","flag:fish")
	if not check(wrong.get("ok")==false and rec(host).is_empty(),"Wrong region is rejected (%s)"%wrong.get("message","")):return
	host.world.state.players[PB].region=DR
	if not check(await wait_for(func():return region_of(beta)==DR and not view(beta,S.VIEW_KEY).is_empty()),"Beta returns to donggang"):return
	# ---- Co-op: Alpha paints, Beta hangs the flag ----
	at(host,PA,"paint")
	var paint:Dictionary=await act(alpha,"paint","paint:blue")
	if not check(paint.get("ok")==true and rec(host).color=="blue" and rec(host).done==false and rec(host).who.has(PA),"Alpha paints the boat blue"):return
	if not check(await wait_for(func():return view(beta,S.PUBLIC_KEY).get("color","")=="blue" and view(beta,S.PUBLIC_KEY).get("participants",0)==1),"Beta's public preview shows blue and one participant"):return
	at(host,PB,"flags")
	var flag:Dictionary=await act(beta,"flags","flag:wave")
	var board:Dictionary=rec(host)
	if not check(flag.get("ok")==true and board.done==true and board.earned.has(PA) and board.earned.has(PB) and board.cards.is_empty() and board.models.size()==1,"Beta's flag finishes the boat; both earned, no cards yet, one model"):return
	if not check(boats(host.world,PA)==0 and boats(host.world,PB)==0,"No reward before claiming"):return
	if not check(await wait_for(func():return view(alpha,S.PUBLIC_KEY).get("done",false)==true and view(alpha,S.PUBLIC_KEY).get("model_count",0)==1 and view(alpha,S.VIEW_KEY).get("can_claim",false)==true and view(beta,S.VIEW_KEY).get("can_claim",false)==true),"Public board shows the model; both may claim"):return
	var pub:=JSON.stringify(view(alpha,S.PUBLIC_KEY))
	if not check(not pub.contains(PA) and not pub.contains(PB) and not pub.contains("earned") and not pub.contains("\"who\""),"Public view carries no token or private record"):return
	if not await refused(host,alpha,"paint","paint","paint:red","an earned player re-paints the finished boat"):return
	# ---- Claims: cards once, lifetime model once ----
	if not await refused(host,alpha,"paint","pier","claim","claim from the paint table"):return
	at(host,PA,"pier")
	var claim_a:Dictionary=await act(alpha,"pier","claim")
	if not check(claim_a.get("ok")==true and claim_a.message==S.GOT_FIRST and rec(host).cards.get(PA)==[1] and boats(host.world,PA)==1 and host.world.state.players[PA].collection_acquired.has(S.REWARD) and boats(host.world,PB)==0 and rec(host).earned.has(PB),"Alpha receives card [1] and the model once; Beta is unpaid"):return
	if not await refused(host,alpha,"pier","pier","claim","second claim in the same year"):return
	if not await refused(host,alpha,"pier","pier","claim:x","claim with an argument"):return
	at(host,PB,"pier")
	var claim_b:Dictionary=await act(beta,"pier","claim")
	if not check(claim_b.get("ok")==true and boats(host.world,PB)==1 and rec(host).cards.get(PB)==[1] and boats(host.world,PA)==1,"Beta claims his own card and model"):return
	if not check(await wait_for(func():return view(alpha,S.VIEW_KEY).get("cards",0)==1 and view(alpha,S.VIEW_KEY).get("claimed",false)==true and view(alpha,S.VIEW_KEY).get("can_claim",true)==false and view(beta,S.VIEW_KEY).get("cards",0)==1),"Each own view shows one card and no further claim"):return
	for viewer in [alpha,beta]:
		if not check(private_ok(viewer),"Snapshots and notices hold no raw record or token"):return
	# ---- Close and reopen ----
	var final_record:=JSON.stringify(S.state_of(rec(host),float(host.world.state.time)))
	if not check(host.world.save(),"Host saves"):return
	for index in range(sessions.size()-1,-1,-1):
		if not sessions[index].shutting_down:sessions[index].shutdown()
	await create_timer(0.3).timeout
	var saved:=World.new()
	if not check(saved.load_world(path),"The save reloads after shutdown"):return
	var kept:Dictionary=saved.state.get(S.KEY,{})
	var saved_a:=S.view(kept,PA,saved.state.time)
	var saved_b:=S.view(kept,PB,saved.state.time)
	if not check(S.valid(kept,float(saved.state.time)) and saved_a.card and saved_a.cards==1 and saved_b.card and saved_b.cards==1 and boats(saved,PA)==1 and boats(saved,PB)==1 and saved.state.players[PB].collection_acquired.has(S.REWARD),"Reload: one card and one model each (%s, %s cards; %s, %s boats)"%[saved_a.cards,saved_b.cards,boats(saved,PA),boats(saved,PB)]):return
	# Isolated copy: placing and lifting never touches the room save.
	if not check(place_and_lift(saved),"The reward model can be placed and recovered on an isolated copy"):return
	var port2:=free_port()
	var host2:=make_session("DonggangHost2","donggang-host")
	if not check(port2>0 and host2.host(port2,"東港",path,ROOM,"127.0.0.1",true,"websocket")==OK,"A fresh room hosts the saved world"):return
	var alpha2:=make_session("AlphaBack",PA)
	if not check(alpha2.join("ws://127.0.0.1:%d"%port2,port2,"東港客",ROOM)==OK,"Alpha reconnects"):return
	if not check(await wait_for(func():return not alpha2.own_id.is_empty() and region_of(alpha2)==DR and view(alpha2,S.VIEW_KEY).get("cards",0)==1),"Reconnected Alpha sees her card in donggang"):return
	if not check(HistoryIndex.view(alpha2.snapshot,HistoryIndex.VIEW_PLACE,DR,str(alpha2.own_id)).opened==2,"The Donggang travel stamp still opens both memories after server reload"):return
	if not check(view(alpha2,S.VIEW_KEY).claimed==true and view(alpha2,S.PUBLIC_KEY).model_count==1 and JSON.stringify(S.state_of(rec(host2),float(host2.world.state.time)))==final_record and private_ok(alpha2),"Reopened state matches; private views intact"):return
	if not await refused(host2,alpha2,"pier","pier","claim","claim again after reopening"):return
	host2.world.state.time=YEAR2
	if not check(await wait_for(func():return view(alpha2,S.PUBLIC_KEY).get("phase","")=="rest"),"Year 2 is a rest year"):return
	if not await refused(host2,alpha2,"paint","paint","paint:red","paint in an off-cycle year"):return
	if not await home_display(host2,alpha2,port2):return
	finish(0)

func home_display(host:Session,owner:Session,port:int)->bool:
	var visitor_token:="donggang-net-first-visit"
	var visitor:=make_session("HomeVisitor",visitor_token)
	if not check(visitor.join("ws://127.0.0.1:%d"%port,port,"望安訪客",ROOM)==OK,"A fresh visitor joins the island"):return false
	if not check(await wait_for(func():return not visitor.own_id.is_empty()),"The visitor receives a home snapshot"):return false
	var tile:=Vector2i(48,22)
	var stand:=Vector2(tile+Vector2i.RIGHT)+Vector2(0.5,0.5)
	host.world.state.players[PA].region=World.REGIONS.HOME
	place(host,PA,stand)
	place(host,visitor_token,stand+Vector2.DOWN)
	if not check(await wait_for(func():return region_of(owner)==World.REGIONS.HOME),"The owner's island snapshot follows them home"):return false
	var key:=World.key(tile)
	owner.perform("build",tile,S.REWARD)
	if not check(await wait_for(func():return visitor.snapshot.get("objects",{}).get(key,{}).get("type")==S.REWARD),"The visitor receives the owner's placed boat over WebSocket"):return false
	var entry:=HistoryIndex.entry_by_id(HistoryIndex.DONGGANG_STORY_ID)
	if not check(not HistoryIndex.unlocked(visitor.snapshot,entry,str(visitor.own_id)) and boats(host.world,visitor_token)==0,"Seeing the exhibit grants neither the travel story nor a boat"):return false
	owner.perform("remove",tile)
	return check(await wait_for(func():return not visitor.snapshot.get("objects",{}).has(key)) and boats(host.world,PA)==1,"Lifting removes the shared display and returns the original")

func place_and_lift(world:World)->bool:
	world.save_path=""
	var player:Dictionary=world.state.players[PA]
	player.region=World.REGIONS.HOME
	for offset in 25:
		var tile:=Vector2i(48+offset%5,22+floori(float(offset)/5.0))
		var stand:=Vector2(tile+Vector2i.RIGHT)+Vector2(0.5,0.5)
		if not world.can_stand(stand):continue
		player.x=stand.x
		player.y=stand.y
		if not world.act(PA,"donggang-place-%d"%offset,"build",tile,S.REWARD).ok:continue
		if world.state.objects.get(World.key(tile),{}).get("type")!=S.REWARD or boats(world,PA)!=0:return false
		return world.act(PA,"donggang-lift","remove",tile,"").ok and boats(world,PA)==1
	return false
