extends "res://tests/network_egg_basket.gd"
## 大稻埕年貨籃的伺服器整合：真實 loopback WS 專服（同機）+ 三位隔離的 client Session。
##
## Contract (World.DADAOCHENG_NEW_YEAR = E): ACTION/KEY "dadaocheng_new_year", VIEW_KEY "dadaocheng_new_year_view",
## stations board (30,26) select / stock (31,23) stock+donate / pack (34,27) pack / deliver (37,23) deliver+claim,
## reach World.DADAOCHENG_STREET.REACH, extra "<verb>[:<arg>]". Reward = 3 x World.NEW_YEAR_SEED per eligible person.
##
## DISCLOSURE (preseeded fixtures, not played through): picnic=true; all three players are written straight into
## region "dadaocheng" with a travel_book that visited ruifang+dadaocheng; their bags are saved (see seed_bags);
## the clock is written on host.world.state.time (winter 11 = world day 52, year 0: 16:00 = "waiting", 17:30 = "open",
## 23:00 = "waiting" again) and is re-written before every request; positions are written on the authoritative
## host.world.state.players[token].x/y next to the station being used (nobody walks). Every request goes through the
## real Session.perform network path (action_completed is wired by this test per client), the rules, World, the
## per-client view, reconnect and the World save/load.
const E=World.DADAOCHENG_NEW_YEAR
const STREET=World.DADAOCHENG_STREET
const SEED:="strawberry_seed"
const NO_AT:=Vector2i(-99999,-99999)
const ALPHA:="newyear-net-alpha-6d2r"
const BETA:="newyear-net-beta-3k8s"
const GAMMA:="newyear-net-gamma-9w4h"
const DAY52:=52.0*1440.0
const WAITING:=DAY52+960.0
const OPEN:=DAY52+1050.0
const AFTER:=DAY52+1380.0
const STATION_OF:={"select":"board","stock":"stock","donate":"stock","pack":"pack","deliver":"deliver","claim":"deliver"}
const JAM:="strawberry_jam"
const TEA:="tea_deep"
const WHEAT:="wheat"
var completions:Dictionary={}
var tokens:Dictionary={}
var last_seq:Dictionary={}
var host:Session
var clock:=WAITING

func finish(code:int)->void:
	for index in range(sessions.size()-1,-1,-1):
		if not sessions[index].shutting_down:sessions[index].shutdown()
	for suffix in ["",".bak",".tmp",".bak.staged"]:
		if FileAccess.file_exists(path+suffix):DirAccess.remove_absolute(path+suffix)
	print("DADAOCHENG_NEW_YEAR_SESSION checks=%d exit=%d"%[checks,code])
	quit(code)

func own(session:Session)->Dictionary:
	var value:Variant=session.snapshot.get(E.VIEW_KEY,{})
	return value if value is Dictionary else {}

func count_of(session:Session,item:String)->int:
	return int(session.snapshot.get("players",{}).get(session.own_id,{}).get("inventory",{}).get(item,0))

func free_port()->int:
	var listener:=TCPServer.new()
	if listener.listen(0,"127.0.0.1")!=OK:return 0
	var port:=listener.get_local_port()
	listener.stop()
	return port

func center(cell:Vector2i)->Vector2:
	return Vector2(cell)+Vector2(0.5,0.5)

func place(token:String,spot:Vector2)->void:
	host.world.state.players[token].x=spot.x
	host.world.state.players[token].y=spot.y

func at_for(extra:String)->Vector2i:
	var cell:Vector2i=E.SITE_CELLS[STATION_OF.get(extra.get_slice(":",0),"board")]
	return cell

func member(label:String,token:String)->Session:
	var session:=make_session(label,token)
	tokens[session]=token
	completions[session]={}
	session.action_completed.connect(func(sequence:int,action:String,result:Dictionary):if action==E.ACTION:completions[session][sequence]=result)
	return session

func outcome(session:Session,sequence:int)->Dictionary:
	if not await wait_for(func():return completions[session].has(sequence)):return {"ok":null}
	return completions[session][sequence]

## One request, paced under the server's 12/s limit, resolved by its exact correlated completion.
func send(session:Session,extra:String,at:=NO_AT)->Dictionary:
	await create_timer(0.12).timeout
	host.world.state.time=clock
	var sequence:=session.perform(E.ACTION,at_for(extra) if at==NO_AT else at,extra)
	last_seq[session]=sequence
	return await outcome(session,sequence)

## Stand beside the right station, then send.
func act(session:Session,extra:String)->Dictionary:
	var cell:=at_for(extra)
	place(tokens[session],center(cell))
	return await send(session,extra,cell)

## Fire several requests in the same frame (each [session, extra]) and collect results in order.
func race(entries:Array)->Array:
	await create_timer(0.12).timeout
	host.world.state.time=clock
	var pending:Array=[]
	for entry in entries:
		var session:Session=entry[0]
		var extra:String=entry[1]
		var cell:=at_for(extra)
		place(tokens[session],center(cell))
		pending.append([session,session.perform(E.ACTION,cell,extra)])
	var results:Array=[]
	for item in pending:
		var session:Session=item[0]
		var sequence:int=item[1]
		results.append(await outcome(session,sequence))
	return results

func record()->Dictionary:
	var raw:Variant=host.world.state.get(E.KEY,{})
	return raw if raw is Dictionary else {}

func snap()->String:
	return JSON.stringify(record())

func bag(token:String,item:String)->int:
	return int(host.world.state.players[token].inventory.get(item,0))

func all_views(group:Array,cond:Callable)->bool:
	for session in group:
		if own(session).is_empty() or not cond.call(own(session)):return false
	return true

func settled(group:Array,cond:Callable)->bool:
	return await wait_for(func():return all_views(group,cond))

func seeds_ok(a:int,b:int,g:int)->bool:
	return bag(ALPHA,SEED)==a and bag(BETA,SEED)==b and bag(GAMMA,SEED)==g

func leak_free(viewer:Session)->bool:
	var text:=JSON.stringify(viewer.snapshot)
	if viewer.snapshot.has(E.KEY):return false
	for token in [ALPHA,BETA,GAMMA]:
		if text.contains(token):return false
	return true

func run()->void:
	if not check(E.ACTION=="dadaocheng_new_year" and E.KEY=="dadaocheng_new_year" and E.VIEW_KEY=="dadaocheng_new_year_view" and E.SITE_CELLS.board==Vector2i(30,26) and E.SITE_CELLS.stock==Vector2i(31,23) and E.SITE_CELLS.pack==Vector2i(34,27) and E.SITE_CELLS.deliver==Vector2i(37,23),"Contract constants and station cells"):return
	if not check(World.NEW_YEAR_SEED==SEED and World.NEW_YEAR_SEED_COUNT==3 and STREET.REGION=="dadaocheng","Reward is exactly 3 strawberry_seed; region is dadaocheng"):return
	if not check(E.calendar(WAITING).phase=="waiting" and E.calendar(OPEN).phase=="open" and E.calendar(AFTER).phase=="waiting" and E.calendar(OPEN).year==0,"Fixture clocks: winter 11 16:00 waiting, 17:30 open, 23:00 waiting"):return
	# ---- fixture: three players on the street, known bags, picnic done, waiting phase.
	var fixture:=World.new()
	fixture.save_path=path
	fixture.state.picnic=true
	for token in [ALPHA,BETA,GAMMA]:
		fixture.add_player(token,"年貨客")
		var person:Dictionary=fixture.state.players[token]
		person.region=STREET.REGION
		person.x=STREET.ARRIVAL.x
		person.y=STREET.ARRIVAL.y
		person.travel_book.visited["ruifang"]=true
		person.travel_book.visited[STREET.REGION]=true
		for item in [WHEAT,JAM,TEA,SEED]:person.inventory.erase(item)
	# Alpha: own jam (basket 1) + own wheat + own tea. Beta: wheat+tea. Gamma: wheat+tea, never helps basket 1.
	var alpha_bag:Dictionary=fixture.state.players[ALPHA].inventory
	alpha_bag[JAM]=1
	alpha_bag[WHEAT]=1
	alpha_bag[TEA]=1
	var beta_bag:Dictionary=fixture.state.players[BETA].inventory
	beta_bag[WHEAT]=1
	beta_bag[TEA]=1
	var gamma_bag:Dictionary=fixture.state.players[GAMMA].inventory
	gamma_bag[WHEAT]=1
	gamma_bag[TEA]=1
	if not check(fixture.save(),"Save a picnic world with three street players and known bags"):return
	var port:=free_port()
	if not check(port>0,"Allocate a loopback port"):return
	host=make_session("NewYearHost","newyear-host")
	if not check(host.host(port,"年貨",path,ROOM,"127.0.0.1",true,"websocket")==OK,"Start the dedicated WS room: %s"%str(notices[host])):return
	host.world.state.time=WAITING
	var address:="ws://127.0.0.1:%d"%port
	var alpha:=member("Alpha",ALPHA)
	var beta:=member("Beta",BETA)
	var gamma:=member("Gamma",GAMMA)
	var team:=[alpha,beta,gamma]
	if not check(alpha.join(address,port,"年貨客",ROOM)==OK and beta.join(address,port,"年貨客",ROOM)==OK and gamma.join(address,port,"年貨客",ROOM)==OK,"Join three isolated clients"):return
	if not check(await wait_for(func():return not own(alpha).is_empty() and not own(beta).is_empty() and not own(gamma).is_empty()),"Every client receives its own new-year view"):return
	if not check(host.world.state.players.size()==3 and alpha.snapshot.get("region_id","")==STREET.REGION and gamma.snapshot.get("region_id","")==STREET.REGION,"Three players, all in the dadaocheng region"):return
	if not check(count_of(alpha,JAM)==1 and count_of(beta,WHEAT)==1 and seeds_ok(0,0,0) and record().is_empty(),"Bags are as seeded, no seeds yet, no record"):return
	# ---- waiting phase: nothing but claim-eligibility can happen, and nothing is eligible.
	if not check(await settled(team,func(v:Dictionary)->bool:return v.phase=="waiting" and v.status=="empty" and v.can_select==false and v.can_claim==false and v.ongoing==false),"At 16:00 the views say waiting and cannot select"):return
	if not check((await act(alpha,"select:jam_bread")).get("ok")==false and record().is_empty(),"Select while waiting is refused and writes nothing"):return
	if not check((await act(alpha,"claim")).get("ok")==false and record().is_empty() and seeds_ok(0,0,0),"Claim with no basket is refused"):return
	# ---- 17:30: open.
	clock=OPEN
	host.world.state.time=OPEN
	if not check(await settled(team,func(v:Dictionary)->bool:return v.phase=="open" and v.can_select==true and v.status=="empty" and v.recipient==""),"At 17:30 the views are open and everybody may select"):return
	# Gates: wrong cell, distance, unknown verb, bad recipe, missing arg, no basket yet.
	var before:=snap()
	if not check((await send(alpha,"select:jam_bread",E.SITE_CELLS.stock)).get("ok")==false and snap()==before,"Select at the stock cell is refused"):return
	place(ALPHA,center(E.SITE_CELLS.board)+Vector2(5.0,0.0))
	if not check((await send(alpha,"select:jam_bread",E.SITE_CELLS.board)).get("ok")==false and snap()==before,"Select from 5 tiles away is refused"):return
	if not check((await act(alpha,"dance")).get("ok")==false and (await act(alpha,"select:feast")).get("ok")==false and (await act(alpha,"select")).get("ok")==false and snap()==before,"Unknown verb, unknown recipe and missing recipe are refused"):return
	if not check((await act(gamma,"donate:wheat")).get("ok")==false and bag(GAMMA,WHEAT)==1 and (await act(beta,"stock:wheat")).get("ok")==false and (await act(beta,"pack")).get("ok")==false and (await act(beta,"deliver")).get("ok")==false and snap()==before,"Stock, donate, pack and deliver before any basket are refused; Gamma keeps her wheat"):return
	if not check((await act(gamma,"claim")).get("ok")==false and bag(GAMMA,SEED)==0,"Gamma cannot claim before there is anything delivered"):return
	# ---- Alpha selects any legal recipe (jam_bread: wheat + strawberry_jam, for xiaoli).
	if not check((await act(alpha,"select:jam_bread")).get("ok")==true,"Alpha selects the jam bread basket"):return
	if not check(await settled(team,func(v:Dictionary)->bool:return v.status=="gathering" and v.recipe=="jam_bread" and v.recipient=="xiaoli" and v.ingredients==[] and v.missing==[WHEAT,JAM] and v.ongoing==true and v.can_select==false and v.can_stock==true and v.can_pack==false),"Everybody sees a gathering jam bread basket for xiaoli with two missing items"):return
	if not check(own(alpha).contributor==true and own(beta).contributor==false and own(gamma).contributor==false and record().selector==ALPHA,"Only the selector is a contributor so far"):return
	var chosen:=snap()
	if not check((await act(beta,"select:tea_bread")).get("ok")==false and (await act(gamma,"select:jam_bread")).get("ok")==false and snap()==chosen,"An ongoing basket cannot be replaced"):return
	# ---- contributions: Alpha donates her own jam; Beta takes free wheat.
	if not check((await act(alpha,"donate:tea_deep")).get("ok")==false and bag(ALPHA,TEA)==1 and snap()==chosen,"A donation the recipe does not need is refused without spending"):return
	if not check((await act(beta,"donate:strawberry_jam")).get("ok")==false and snap()==chosen and own(beta).contributor==false,"Donating an item Beta does not hold is refused and leaves the record untouched"):return
	if not check((await act(beta,"pack")).get("ok")==false and record().packed==false and snap()==chosen,"Packing with ingredients missing is refused"):return
	if not check((await act(alpha,"donate:strawberry_jam")).get("ok")==true and bag(ALPHA,JAM)==0 and bag(ALPHA,WHEAT)==1,"Alpha's own jam is consumed once; her wheat is untouched"):return
	if not check(await settled(team,func(v:Dictionary)->bool:return v.ingredients==[JAM] and v.missing==[WHEAT] and v.can_pack==false),"Everybody sees one ingredient in, wheat still missing"):return
	if not check((await act(alpha,"donate:strawberry_jam")).get("ok")==false and bag(ALPHA,JAM)==0,"The same ingredient cannot be added twice"):return
	if not check((await act(beta,"stock:wheat")).get("ok")==true and bag(BETA,WHEAT)==1,"Beta takes free wheat from the stall; her own wheat is not spent"):return
	if not check(await settled(team,func(v:Dictionary)->bool:return v.ingredients==[JAM,WHEAT] and v.missing==[] and v.can_pack==true and v.can_stock==false and v.status=="gathering"),"Combined counts: both ingredients in, nothing missing, can pack"):return
	if not check(own(alpha).contributor==true and own(beta).contributor==true and own(gamma).contributor==false and own(alpha).can_claim==false and own(beta).can_claim==false and own(gamma).can_claim==false,"Separate entitlement: Alpha and Beta contribute, Gamma does not; nobody can claim yet"):return
	var gathered:=snap()
	if not check((await act(gamma,"stock:wheat")).get("ok")==false and (await act(gamma,"donate:wheat")).get("ok")==false and bag(GAMMA,WHEAT)==1 and snap()==gathered,"A full basket takes nothing more; Gamma's wheat is kept and she stays out"):return
	# ---- pack by Beta, deliver by Alpha (different clients), with order and argument gates.
	if not check((await act(alpha,"deliver")).get("ok")==false and snap()==gathered,"Deliver before pack is refused"):return
	if not check((await act(beta,"claim")).get("ok")==false and bag(BETA,SEED)==0,"Claim before delivery is refused"):return
	if not check((await act(beta,"pack:now")).get("ok")==false and snap()==gathered,"Pack with an argument is refused"):return
	if not check((await act(beta,"pack")).get("ok")==true,"Beta packs the basket"):return
	if not check(await settled(team,func(v:Dictionary)->bool:return v.status=="packed" and v.packed==true and v.can_deliver==true and v.can_pack==false and v.delivered==false),"Everybody sees a packed basket ready to deliver"):return
	var packed:=snap()
	if not check((await act(beta,"pack")).get("ok")==false and (await act(gamma,"stock:wheat")).get("ok")==false and (await act(beta,"claim")).get("ok")==false and snap()==packed,"Repack, late stock and claim before delivery are refused"):return
	if not check((await act(gamma,"claim")).get("ok")==false and bag(GAMMA,SEED)==0,"Gamma cannot claim from a packed, undelivered basket"):return
	if not check((await act(alpha,"deliver:now")).get("ok")==false and snap()==packed,"Deliver with an argument is refused"):return
	if not check((await act(alpha,"deliver")).get("ok")==true,"Alpha delivers the basket Beta packed"):return
	if not check(await settled(team,func(v:Dictionary)->bool:return v.status=="delivered" and v.delivered==true and v.ongoing==false and v.can_stock==false),"Everybody sees a delivered basket"):return
	if not check(own(alpha).can_claim==true and own(beta).can_claim==true and own(gamma).can_claim==false and own(gamma).contributor==false and own(alpha).claimed==false and seeds_ok(0,0,0),"Entitlement: Alpha and Beta may claim, Gamma may not; no seeds yet"):return
	var delivered:=snap()
	if not check((await act(beta,"deliver")).get("ok")==false and (await act(gamma,"stock:wheat")).get("ok")==false and (await act(gamma,"pack")).get("ok")==false and snap()==delivered,"A delivered basket accepts no stock, pack or second delivery"):return
	# ---- Gamma, who did nothing for this basket, is refused even after delivery.
	if not check((await act(gamma,"claim")).get("ok")==false and bag(GAMMA,SEED)==0 and snap()==delivered,"A non-contributor's claim is refused after delivery"):return
	# ---- invalid site before claim: wrong station, distance, argument; nothing is granted.
	if not check((await send(alpha,"claim",E.SITE_CELLS.board)).get("ok")==false and (await send(alpha,"claim",E.SITE_CELLS.pack)).get("ok")==false and (await send(alpha,"claim",E.SITE_CELLS.deliver+Vector2i(3,0))).get("ok")==false and snap()==delivered and seeds_ok(0,0,0),"Claim at the wrong station cells is refused and grants nothing"):return
	place(ALPHA,center(E.SITE_CELLS.deliver)+Vector2(5.0,0.0))
	if not check((await send(alpha,"claim",E.SITE_CELLS.deliver)).get("ok")==false and snap()==delivered and seeds_ok(0,0,0),"Claim from 5 tiles away is refused and grants nothing"):return
	if not check((await act(alpha,"claim:please")).get("ok")==false and snap()==delivered and seeds_ok(0,0,0),"Claim with an argument is refused"):return
	if not check(await settled(team,func(v:Dictionary)->bool:return v.status=="delivered") and own(alpha).can_claim==true,"After the refusals Alpha may still claim"):return
	# ---- claims: exactly 3 strawberry_seed per eligible person, once.
	if not check((await act(alpha,"claim")).get("ok")==true and seeds_ok(3,0,0),"Alpha claims exactly 3 strawberry_seed at the right station"):return
	var alpha_claim:int=last_seq[alpha]
	if not check(await wait_for(func():return count_of(alpha,SEED)==3 and own(alpha).claimed==true and own(alpha).can_claim==false),"Alpha's client sees 3 seeds and a claimed view"):return
	if not check((await act(alpha,"claim")).get("ok")==false and seeds_ok(3,0,0),"A second claim by Alpha is refused"):return
	alpha.request_action.rpc_id(1,alpha_claim,E.ACTION,E.SITE_CELLS.deliver,"claim",str(alpha.snapshot.get("region_id","")),int(alpha.snapshot.players[alpha.own_id].get("travel_epoch",0)))
	for i in range(20):await process_frame
	if not check(seeds_ok(3,0,0) and count_of(alpha,SEED)==3,"A resent claim sequence grants nothing more"):return
	if not check(own(beta).can_claim==true and own(beta).claimed==false and own(gamma).can_claim==false,"Alpha's claim does not touch Beta's or Gamma's entitlement"):return
	# Claim is not time-gated: after closing (23:00) Beta still collects.
	clock=AFTER
	host.world.state.time=AFTER
	if not check(await settled(team,func(v:Dictionary)->bool:return v.phase=="waiting"),"At 23:00 the views are waiting again"):return
	if not check(own(beta).can_claim==true and own(beta).can_select==false,"Beta may still claim after closing but may not select"):return
	if not check((await act(beta,"claim")).get("ok")==true and seeds_ok(3,3,0),"Beta claims exactly 3 strawberry_seed after closing"):return
	if not check((await act(beta,"claim")).get("ok")==false and (await act(gamma,"claim")).get("ok")==false and seeds_ok(3,3,0),"Repeat claims and the non-contributor stay refused"):return
	clock=OPEN+World.WEATHER.DAY_SECONDS
	host.world.state.time=clock
	if not check(await settled(team,func(v:Dictionary)->bool:return v.phase=="open" and v.status=="delivered"),"Next evening opens with the first basket still delivered"):return
	# ---- replacement basket: only the unrewarded Gamma may start it; earned/claimed stay.
	if not check((await act(alpha,"select:tea_jam")).get("ok")==false and (await act(beta,"select:tea_jam")).get("ok")==false,"People who already earned cannot open a new basket"):return
	if not check(await wait_for(func():return own(gamma).can_select==true and own(alpha).can_select==false),"Only Gamma is offered a new basket"):return
	if not check((await act(gamma,"select:tea_jam")).get("ok")==true,"Gamma opens a tea and jam basket"):return
	if not check(await settled(team,func(v:Dictionary)->bool:return v.status=="gathering" and v.recipe=="tea_jam" and v.recipient=="aru" and v.ingredients==[] and v.missing==[JAM,TEA] and v.delivered==false),"Everybody sees the fresh tea and jam basket for aru"):return
	var second:Dictionary=record()
	if not check(second.contributors.size()==1 and second.contributors.has(GAMMA) and second.earned.size()==2 and second.claimed.size()==2 and not second.earned.has(GAMMA),"Reset keeps earned+claimed and starts contributors with Gamma alone"):return
	if not check(own(alpha).contributor==false and own(alpha).claimed==true and own(alpha).can_claim==false and own(gamma).contributor==true,"Per-person flags: Alpha no longer a contributor but still marked claimed"):return
	if not check((await act(alpha,"claim")).get("ok")==false and (await act(beta,"claim")).get("ok")==false and seeds_ok(3,3,0),"The reset basket does not let Alpha or Beta claim twice"):return
	# Alpha supplies the jam from the stall, then the last supply (tea_deep) is raced.
	if not check((await act(alpha,"stock:strawberry_jam")).get("ok")==true and bag(ALPHA,JAM)==0,"Alpha takes free jam; her bag is unchanged"):return
	if not check(await settled(team,func(v:Dictionary)->bool:return v.ingredients==[JAM] and v.missing==[TEA]),"Everybody sees only tea_deep missing"):return
	var tea_before:={ALPHA:bag(ALPHA,TEA),BETA:bag(BETA,TEA),GAMMA:bag(GAMMA,TEA)}
	var results:Array=await race([[alpha,"donate:tea_deep"],[beta,"donate:tea_deep"],[beta,"stock:tea_deep"],[gamma,"donate:tea_deep"]])
	var winners:Array=[]
	for index in range(results.size()):
		if results[index].get("ok")==true:winners.append(index)
	if not check(winners.size()==1,"Of four simultaneous attempts on the last supply exactly one succeeds"):return
	var winner:int=winners[0]
	var spent:=0
	for token in [ALPHA,BETA,GAMMA]:spent+=int(tea_before[token])-bag(token,TEA)
	var donors:=[ALPHA,BETA,BETA,GAMMA]
	var expected:=0 if winner==2 else 1
	if not check(spent==expected and (winner==2 or int(tea_before[donors[winner]])-bag(donors[winner],TEA)==1),"Tea_deep is consumed at most once and only from the winning donor"):return
	for token in [ALPHA,BETA,GAMMA]:
		if not check(bag(token,TEA)>=0 and bag(token,TEA)<=int(tea_before[token]),"No bag is overdrawn"):return
	if not check(record().ingredients==[JAM,TEA],"The basket holds each ingredient exactly once"):return
	if not check(await settled(team,func(v:Dictionary)->bool:return v.ingredients==[JAM,TEA] and v.missing==[] and v.can_pack==true),"Everybody sees the full basket after the race"):return
	for token in [ALPHA,BETA,GAMMA]:
		if not check(host.world.state.players[token].inventory.get(TEA,0)>=0,"Bags stay non-negative"):return
	# Pack by Alpha, deliver by Gamma.
	if not check((await act(alpha,"pack")).get("ok")==true and (await act(gamma,"deliver")).get("ok")==true,"Alpha packs, Gamma delivers"):return
	if not check(await settled(team,func(v:Dictionary)->bool:return v.status=="delivered"),"Everybody sees the second basket delivered"):return
	if not check(own(gamma).can_claim==true and own(alpha).can_claim==false and own(beta).can_claim==false and own(alpha).claimed==true and own(beta).claimed==true,"Gamma may claim; Alpha and Beta stay claimed"):return
	if not check((await act(alpha,"claim")).get("ok")==false and (await act(beta,"claim")).get("ok")==false and seeds_ok(3,3,0),"The second delivery gives Alpha and Beta no second reward"):return
	if not check((await act(gamma,"claim")).get("ok")==true and seeds_ok(3,3,3),"Gamma claims exactly 3 strawberry_seed"):return
	if not check((await act(gamma,"claim")).get("ok")==false and seeds_ok(3,3,3),"Gamma cannot claim twice"):return
	if not check(await wait_for(func():return count_of(alpha,SEED)==3 and count_of(beta,SEED)==3 and count_of(gamma,SEED)==3),"Every client sees exactly 3 strawberry_seed"):return
	var final_record:Dictionary=record().duplicate(true)
	if not check(E.valid(final_record) and final_record.claimed.size()==3 and final_record.earned.size()==3 and final_record.delivered==true and int(final_record.year)==0,"The host record is valid with three earned and three claimed"):return
	# ---- privacy: no raw record, no token anywhere in any client snapshot or completion.
	for session in team:
		if not check(leak_free(session),"A client snapshot carries no raw record or token"):return
	for result_set in completions.values():
		for result in result_set.values():
			var text:=JSON.stringify(result)
			if not check(not text.contains(ALPHA) and not text.contains(BETA) and not text.contains(GAMMA),"Completion messages carry no raw token"):return
	# ---- reconnect: Alpha leaves and returns; nothing is paid twice.
	var settled_record:=snap()
	alpha.shutdown()
	if not check(await wait_for(func():return host.peers.size()==2),"Host saw Alpha disconnect"):return
	var back:=member("AlphaBack",ALPHA)
	if not check(back.join(address,port,"年貨客",ROOM)==OK,"Reconnect Alpha's profile"):return
	if not check(await wait_for(func():return not own(back).is_empty() and own(back).get("claimed",false)==true),"Reconnected view still says claimed"):return
	if not check(count_of(back,SEED)==3 and own(back).can_claim==false and own(back).status=="delivered" and leak_free(back),"Reconnect restores 3 seeds, no claim offered, private snapshot"):return
	if not check((await act(back,"claim")).get("ok")==false and seeds_ok(3,3,3) and snap()==settled_record,"After reconnect Alpha's claim is refused and nothing changes"):return
	# ---- save and reload: the claims survive; the reloaded record refuses every second claim.
	if not check(host.world.save(),"Host saves"):return
	var saved:=World.new()
	if not check(saved.load_world(path),"Reload the saved room"):return
	var stored_record:Variant=saved.state.get(E.KEY,{})
	if not check(stored_record is Dictionary and E.valid((stored_record as Dictionary).duplicate(true)) and stored_record.claimed.size()==3 and stored_record.earned.size()==3 and stored_record.recipe=="tea_jam" and stored_record.delivered==true,"Reloaded record is valid with three claimed"):return
	for token in [ALPHA,BETA,GAMMA]:
		var reloaded_view:Dictionary=saved.dadaocheng_new_year_view(token)
		if not check(int(saved.state.players[token].inventory.get(SEED,0))==3 and reloaded_view.claimed==true and reloaded_view.can_claim==false,"Reloaded bag holds exactly 3 seeds and the view is claimed"):return
		var copy:Dictionary=(stored_record as Dictionary).duplicate(true)
		if not check(E.apply(copy,token,"claim",OPEN).get("ok")==false and JSON.stringify(copy)==JSON.stringify(stored_record),"The reloaded record refuses a second claim"):return
	if not check(not JSON.stringify(saved.dadaocheng_new_year_view(BETA)).contains(ALPHA),"A reloaded view holds no other identity"):return
	# Live again after reload bookkeeping: a late claim through the network still pays nothing.
	if not check((await act(back,"claim")).get("ok")==false and (await act(beta,"claim")).get("ok")==false and (await act(gamma,"claim")).get("ok")==false and seeds_ok(3,3,3),"Final claims by everyone are refused; seeds stay 3 each"):return
	finish(0)
