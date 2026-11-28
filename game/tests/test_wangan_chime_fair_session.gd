extends "res://tests/network_egg_basket.gd"
## 望安風鈴交換日的伺服器整合：真實 loopback WS 專服（同機）+ 三位隔離的 client Session。
##
## Contract (World.WANGAN_CHIME_FAIR = F): ACTION/KEY "wangan_chime_fair", VIEW_KEY "wangan_chime_fair_view",
## cell World.WANGAN_CHIME_CELL (HOME, picnic gate, reach World.WANGAN_CHIME_REACH), extra "exchange:<guest>:<style>",
## "show", "photo:<guest>". Year 1 guests are xiaoli + milu; knot needs fiber, grain needs wood.
##
## DISCLOSURE (preseeded fixtures, not played through): picnic=true and the bags are saved; the clock is written on
## host.world.state.time (year 1, 0-based day 39: 10:00 = open, 18:10 = show, 22:30 = closed); positions are written
## on the authoritative host.world.state.players[token].x/y (nobody walks). Gates, reach, material consumption,
## records, views and the save all go through the real Session.perform network path and World save/load.
const F=World.WANGAN_CHIME_FAIR
const NO_AT:=Vector2i(-99999,-99999)
const ALPHA:="chime-net-alpha-4h7q"
const BETA:="chime-net-beta-8c2n"
const GAMMA:="chime-net-gamma-2k9w"
const DAY:=1440.0
const FAIR_DAY:=39.0*1440.0
const MORNING:=FAIR_DAY+600.0
const SHOW:=FAIR_DAY+1090.0
const CLOSED:=FAIR_DAY+1350.0
var completions:Dictionary={}

func finish(code:int)->void:
	for index in range(sessions.size()-1,-1,-1):
		if not sessions[index].shutting_down:sessions[index].shutdown()
	for suffix in ["",".bak",".tmp",".bak.staged"]:
		if FileAccess.file_exists(path+suffix):DirAccess.remove_absolute(path+suffix)
	print("WANGAN_CHIME_FAIR_SESSION checks=%d exit=%d"%[checks,code])
	quit(code)

func own(session:Session)->Dictionary:
	var value:Variant=session.snapshot.get(F.VIEW_KEY,{})
	return value if value is Dictionary else {}

func count_of(session:Session,item:String)->int:
	return int(session.snapshot.get("players",{}).get(session.own_id,{}).get("inventory",{}).get(item,0))

func place(world:World,token:String,spot:Vector2)->void:
	world.state.players[token].x=spot.x
	world.state.players[token].y=spot.y

func free_port()->int:
	var listener:=TCPServer.new()
	if listener.listen(0,"127.0.0.1")!=OK:return 0
	var port:=listener.get_local_port()
	listener.stop()
	return port

func watch(session:Session)->void:
	completions[session]={}
	session.action_completed.connect(func(sequence:int,action:String,result:Dictionary):if action==F.ACTION:completions[session][sequence]=result)

## One request, paced under the server's 12/s limit, resolved by its exact correlated completion.
func send(session:Session,extra:String,at:=NO_AT)->Dictionary:
	await create_timer(0.12).timeout
	var sequence:=session.perform(F.ACTION,World.WANGAN_CHIME_CELL if at==NO_AT else at,extra)
	if not await wait_for(func():return completions[session].has(sequence)):return {"ok":null}
	return completions[session][sequence]

func record(host:Session)->Dictionary:
	var raw:Variant=host.world.state.get(F.KEY,{})
	return raw if raw is Dictionary else {}

func bag(host:Session,token:String,item:String)->int:
	return int(host.world.state.players[token].inventory.get(item,0))

func leak_free(viewer:Session,others:Array)->bool:
	var text:=JSON.stringify(viewer.snapshot)
	if viewer.snapshot.has(F.KEY) or text.contains(F.KEY+"\""):return false
	for token in [ALPHA,BETA,GAMMA]:
		if text.contains(token):return false
	for other in others:
		var seen:=JSON.stringify(own(other).get("exchange",{}))
		if seen!="{}" and text.contains(seen) and other!=viewer:return false
	return true

func run()->void:
	if not check(F.ACTION=="wangan_chime_fair" and F.KEY=="wangan_chime_fair" and F.VIEW_KEY=="wangan_chime_fair_view" and F.CELL==World.WANGAN_CHIME_CELL,"Contract constants"):return
	if not check(F.calendar(MORNING).phase=="open" and F.calendar(SHOW).phase=="open" and F.calendar(CLOSED).phase=="closed" and F.calendar(MORNING).year==1 and F.guests_for(1)==["xiaoli","milu"],"Fixture clocks: year 1, day 39 open then closed, guests xiaoli+milu"):return
	var fixture:=World.new()
	fixture.save_path=path
	fixture.state.picnic=true
	fixture.state.time=MORNING
	for token in [ALPHA,BETA,GAMMA]:
		fixture.add_player(token,"風鈴客")
		fixture.state.players[token].inventory.erase("fiber")
		fixture.state.players[token].inventory.erase("wood")
	fixture.state.players[ALPHA].inventory.fiber=1
	fixture.state.players[BETA].inventory.wood=1
	if not check(fixture.save(),"Save a picnic world with one fiber, one wood and one empty bag"):return
	var port:=free_port()
	if not check(port>0,"Allocate a loopback port"):return
	var host:=make_session("ChimeHost","chime-host")
	if not check(host.host(port,"風鈴",path,ROOM,"127.0.0.1",true,"websocket")==OK,"Start the dedicated WS room"):return
	host.world.state.time=MORNING
	var near:=Vector2(World.WANGAN_CHIME_CELL)+Vector2(0.5,0.5)
	var address:="ws://127.0.0.1:%d"%port
	var alpha:=make_session("Alpha",ALPHA)
	var beta:=make_session("Beta",BETA)
	var gamma:=make_session("Gamma",GAMMA)
	for s in [alpha,beta,gamma]:watch(s)
	if not check(alpha.join(address,port,"風鈴客",ROOM)==OK and beta.join(address,port,"風鈴客",ROOM)==OK and gamma.join(address,port,"風鈴客",ROOM)==OK,"Join three isolated clients"):return
	if not check(await wait_for(func():return not own(alpha).is_empty() and not own(beta).is_empty() and not own(gamma).is_empty()),"Every client receives its own chime fair view"):return
	for token in [ALPHA,BETA,GAMMA]:place(host.world,token,near)
	host.world.state.time=MORNING
	if not check(await wait_for(func():return own(alpha).get("phase","")=="open" and count_of(alpha,"fiber")==1 and count_of(beta,"wood")==1),"Open morning; the held materials are visible"):return
	var view:Dictionary=own(gamma)
	if not check(view.keys().size()==F.VIEW_KEYS.size() and view.exchange=={} and view.memento=={} and view.collage==[] and view.shown==false,"A fresh own view has the contract keys and no progress"):return
	# Gates: wrong cell, distance, unknown verb leave the record untouched.
	var before:=JSON.stringify(record(host))
	if not check((await send(alpha,"exchange:xiaoli:knot",World.WANGAN_CHIME_CELL+Vector2i(3,0))).get("ok")==false and JSON.stringify(record(host))==before and count_of(alpha,"fiber")==1,"Exchange at the wrong cell is refused"):return
	place(host.world,ALPHA,near+Vector2(5.0,0.0))
	if not check((await send(alpha,"exchange:xiaoli:knot")).get("ok")==false and JSON.stringify(record(host))==before and bag(host,ALPHA,"fiber")==1,"Exchange from 5 tiles is refused without spending fiber"):return
	place(host.world,ALPHA,near)
	if not check((await send(alpha,"dance")).get("ok")==false and JSON.stringify(record(host))==before,"Unknown verb is refused"):return
	# Early show and photo before the show.
	if not check((await send(gamma,"show")).get("ok")==false and record(host).is_empty(),"Show before hour 18 is refused"):return
	if not check((await send(alpha,"photo:xiaoli")).get("ok")==false and record(host).is_empty(),"Photo before any show is refused"):return
	# Exhausted inventory: Gamma has no fiber or wood; refused, writes nothing, slot is not burned.
	if not check((await send(gamma,"exchange:xiaoli:knot")).get("ok")==false and record(host).is_empty(),"Knot without fiber is refused and writes nothing"):return
	if not check((await send(gamma,"exchange:milu:grain")).get("ok")==false and record(host).is_empty(),"Grain without wood is refused and writes nothing"):return
	if not check(gamma.snapshot.get("players",{}).get(gamma.own_id,{}).get("inventory",{}).get("fiber",0)==0 and own(gamma).exchange=={},"Gamma's bag and view stay empty after refusals"):return
	# Held material: Alpha -> xiaoli:knot spends the only fiber; Beta -> milu:grain spends the only wood.
	var alpha_seq:=0
	await create_timer(0.12).timeout
	alpha_seq=alpha.perform(F.ACTION,World.WANGAN_CHIME_CELL,"exchange:xiaoli:knot")
	if not check(await wait_for(func():return completions[alpha].has(alpha_seq)) and completions[alpha][alpha_seq].ok==true,"Alpha exchanges with xiaoli using fiber"):return
	if not check((await send(beta,"exchange:milu:grain")).get("ok")==true,"Beta exchanges with milu using wood"):return
	if not check(await wait_for(func():return count_of(alpha,"fiber")==0 and count_of(beta,"wood")==0 and own(alpha).exchange.get("style","")=="knot" and own(beta).exchange.get("style","")=="grain"),"Both materials are spent and each view shows its own exchange"):return
	if not check(bag(host,ALPHA,"fiber")==0 and bag(host,BETA,"wood")==0 and bag(host,ALPHA,"wood")==0 and bag(host,BETA,"fiber")==0,"Exactly one matching material was consumed on the host"):return
	if not check(own(alpha).exchange.guest=="xiaoli" and own(beta).exchange.guest=="milu" and own(alpha).memento.style=="knot" and own(beta).memento.guest=="milu","Distinct guests: the first mementos go into each handbook"):return
	# Resent sequence and repeat exchanges consume nothing more.
	var after_alpha:=JSON.stringify(record(host))
	alpha.request_action.rpc_id(1,alpha_seq,F.ACTION,World.WANGAN_CHIME_CELL,"exchange:xiaoli:knot",str(alpha.snapshot.get("region_id","home")),int(alpha.snapshot.players[alpha.own_id].get("travel_epoch",0)))
	for i in range(20):await process_frame
	if not check(JSON.stringify(record(host))==after_alpha and bag(host,ALPHA,"fiber")==0,"A resent exchange sequence changes nothing"):return
	if not check((await send(alpha,"exchange:milu:shell")).get("ok")==false and JSON.stringify(record(host))==after_alpha,"A second exchange in the same year is refused"):return
	# Gamma: guest not on the roster is refused; a free style still works after the refused knot/grain.
	if not check((await send(gamma,"exchange:aru:shell")).get("ok")==false and own(gamma).exchange=={},"A guest outside this year's roster is refused"):return
	if not check((await send(gamma,"exchange:xiaoli:shell")).get("ok")==true and bag(host,GAMMA,"fiber")==0,"Gamma's free shell exchange works and spends nothing"):return
	if not check(await wait_for(func():return own(gamma).exchange.get("style","")=="shell"),"Gamma's view shows a shell exchange"):return
	# Privacy so far: nobody sees another's memento, identity or the raw record.
	for viewer in [alpha,beta,gamma]:
		var text:=JSON.stringify(viewer.snapshot)
		if not check(not viewer.snapshot.has(F.KEY) and not text.contains(ALPHA) and not text.contains(BETA) and not text.contains(GAMMA),"No raw record or token in a client snapshot"):return
	if not check(own(beta).memento.style=="grain" and own(gamma).memento.style=="shell" and own(alpha).memento.style=="knot" and own(gamma).collage==[],"Each client carries only its own memento"):return
	# Show: 18:10 opens it; show needs no prior exchange; repeating is harmless.
	host.world.state.time=SHOW
	if not check(await wait_for(func():return own(alpha).can_show==true and own(beta).can_show==true),"Both clients see the show open after 18:00"):return
	if not check((await send(alpha,"show")).get("ok")==true and (await send(beta,"show")).get("ok")==true and (await send(gamma,"show")).get("ok")==true,"All three clients watch the show"):return
	if not check((await send(alpha,"show")).get("ok")==true,"Watching again is harmless"):return
	if not check((await send(alpha,"show:extra")).get("ok")==false,"Show with an argument is refused"):return
	if not check(await wait_for(func():return own(alpha).shown==true and own(beta).shown==true and own(gamma).shown==true and own(alpha).photo==true),"Views report shown and a photo available"):return
	# Photo: roster and one-per-year rules, two distinct guests.
	if not check((await send(alpha,"photo:aru")).get("ok")==false and own(alpha).collage==[],"Photo with an off-roster guest is refused"):return
	if not check((await send(alpha,"photo:xiaoli")).get("ok")==true and (await send(beta,"photo:milu")).get("ok")==true,"Alpha and Beta take photos with different guests"):return
	if not check(await wait_for(func():return own(alpha).collage.size()==1 and own(beta).collage.size()==1 and own(alpha).photo==false),"Collages hold one photo each; no further photo offered"):return
	if not check(own(alpha).collage[0].guest=="xiaoli" and own(beta).collage[0].guest=="milu" and int(own(alpha).collage[0].year)==1,"Each collage keeps its own guest"):return
	var photographed:=JSON.stringify(record(host))
	if not check((await send(alpha,"photo:milu")).get("ok")==false and JSON.stringify(record(host))==photographed,"A second photo in one year is refused"):return
	# Closing: a late photo still works after 22:00 once the show was seen; nothing else does.
	host.world.state.time=CLOSED
	if not check(await wait_for(func():return own(gamma).phase=="closed" and own(gamma).can_show==false and own(gamma).photo==true),"After closing: show is over but Gamma may still photograph"):return
	if not check((await send(beta,"show")).get("ok")==false,"Show after closing is refused"):return
	if not check((await send(gamma,"photo:xiaoli")).get("ok")==true,"Gamma's photo works after closing"):return
	if not check(await wait_for(func():return own(gamma).collage.size()==1 and own(gamma).collage[0].guest=="xiaoli"),"Gamma's collage updates"):return
	# Final privacy: no view contains another player's collage entry, identity or raw record.
	for viewer in [alpha,beta,gamma]:
		var text:=JSON.stringify(viewer.snapshot)
		if not check(not viewer.snapshot.has(F.KEY) and not text.contains(ALPHA) and not text.contains(BETA) and not text.contains(GAMMA),"Final snapshot leaks no record or token"):return
		if not check(own(viewer).collage.size()==1 and own(viewer).exchange.get("topic",-1)==0,"Each view lists exactly its own single photo and the topic"):return
	for result_set in completions.values():
		for result in result_set.values():
			var text:=JSON.stringify(result)
			if not check(not text.contains(ALPHA) and not text.contains(BETA) and not text.contains(GAMMA),"Completion messages carry no raw token"):return
	# Disk save + reload keeps record, memories and the spent bags.
	if not check(host.world.save(),"Host saves"):return
	var saved:=World.new()
	if not check(saved.load_world(path),"Reload the saved room"):return
	var rec:Dictionary=saved.state.get(F.KEY,{})
	if not check(F.valid(rec) and int(rec.year)==1 and (rec.players as Dictionary).size()==3 and (rec.memories as Dictionary).size()==3,"Reloaded record is valid with three players"):return
	if not check(rec.players[ALPHA].photo==true and rec.players[BETA].shown==true and rec.memories[ALPHA].memento.style=="knot" and rec.memories[BETA].memento.style=="grain" and rec.memories[GAMMA].collage.size()==1,"Reloaded per-player progress and handbooks"):return
	if not check(int(saved.state.players[ALPHA].inventory.get("fiber",0))==0 and int(saved.state.players[BETA].inventory.get("wood",0))==0,"Reloaded bags stay spent"):return
	var reload_view:=saved.wangan_chime_fair_view(ALPHA)
	if not check(reload_view.exchange.guest=="xiaoli" and reload_view.collage.size()==1 and reload_view.shown==true,"Reloaded view for Alpha is complete"):return
	if not check(not JSON.stringify(saved.wangan_chime_fair_view(BETA)).contains(ALPHA),"Reloaded view for Beta holds no other identity"):return
	# Close/reconnect: Alpha leaves and returns with the same profile; progress is intact, nothing re-awards.
	alpha.shutdown()
	if not check(await wait_for(func():return host.peers.size()==2),"Host saw Alpha disconnect"):return
	var back:=make_session("AlphaBack",ALPHA)
	watch(back)
	if not check(back.join(address,port,"風鈴客",ROOM)==OK,"Reconnect Alpha's profile"):return
	if not check(await wait_for(func():return not own(back).is_empty() and own(back).get("shown",false)==true),"Reconnected view restores the show"):return
	place(host.world,ALPHA,near)
	var returned:=own(back)
	if not check(returned.exchange.style=="knot" and returned.memento.guest=="xiaoli" and returned.collage.size()==1 and returned.photo==false,"Reconnect restores exchange, memento and collage"):return
	if not check(count_of(back,"fiber")==0 and leak_free(back,[beta,gamma]),"Reconnect bag is spent and the snapshot is private"):return
	var settled:=JSON.stringify(record(host))
	if not check((await send(back,"exchange:xiaoli:knot")).get("ok")==false and (await send(back,"photo:xiaoli")).get("ok")==false and JSON.stringify(record(host))==settled,"After reconnect repeats are refused and nothing is granted"):return
	finish(0)
