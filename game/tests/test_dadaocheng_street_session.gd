extends "res://tests/network_egg_basket.gd"
## 大稻埕街區轉乘的伺服器整合：真實 loopback WS 專服（同機）+ 三位隔離的 client Session。
##
## DISCLOSURE (preseeded fixtures, not played through): picnic=true; Alpha and Beta are written straight into
## region "ruifang" with travel_book.visited={home,ruifang}, standing next to the RuiFang rail gate (14,19);
## Gamma stays a fresh home player who never visited ruifang. Nobody walks. The transit itself, its gates,
## the arrival, the region-scoped public snapshots, the return, the save and the reconnect all go through the
## real Session.perform network path and World save/load. The fixture save is a per-process user:// temp file
## (egg-network-<pid>.json) removed in finish(); no player save is read or written.
const Street=World.DADAOCHENG_STREET
const ALPHA:="dadaocheng-net-alpha-5p3k"
const BETA:="dadaocheng-net-beta-9m6t"
const GAMMA:="dadaocheng-net-gamma-1x8v"
const GATE:=Vector2i(14,19)
const DAY:="dadaocheng"
var completions:Dictionary={}

func finish(code:int)->void:
	for index in range(sessions.size()-1,-1,-1):
		if not sessions[index].shutting_down:sessions[index].shutdown()
	for suffix in ["",".bak",".tmp",".bak.staged"]:
		if FileAccess.file_exists(path+suffix):DirAccess.remove_absolute(path+suffix)
	print("DADAOCHENG_STREET_SESSION checks=%d exit=%d"%[checks,code])
	quit(code)

## Each test client sends one transit at a time and waits for its next server notice.
func hop(session:Session,gate:Vector2i,destination:String)->Dictionary:
	await create_timer(0.12).timeout
	var offset:int=notices[session].size()
	var sequence:=session.perform("transit",gate,destination)
	if not await wait_for(func():return notices[session].size()>offset):return {"ok":null}
	var reply:Dictionary=notices[session][offset]
	if not completions.has(session):completions[session]={}
	completions[session][sequence]=reply
	return reply

func region_of(session:Session)->String:
	return str(session.snapshot.get("region_id",""))

func spot(host:Session,token:String)->Vector2:
	var person:Dictionary=host.world.state.players[token]
	return Vector2(float(person.x),float(person.y))

func place(host:Session,token:String,at:Vector2)->void:
	host.world.state.players[token].x=at.x
	host.world.state.players[token].y=at.y

## Other players visible in this client's snapshot (everything except itself).
func others(session:Session)->Array:
	var seen:Array=[]
	for id in session.snapshot.get("players",{}):
		if id!=session.own_id:seen.append(id)
	return seen

func carried(host:Session,token:String)->String:
	var person:Dictionary=host.world.state.players[token]
	return JSON.stringify([person.inventory,person.coins])

func journey_state(person:Dictionary)->String:
	return JSON.stringify([person.region,person.x,person.y,person.travel_epoch,person.travel_book,person.inventory,person.coins])

func free_port()->int:
	var listener:=TCPServer.new()
	if listener.listen(0,"127.0.0.1")!=OK:return 0
	var port:=listener.get_local_port()
	listener.stop()
	return port

func run()->void:
	if not check(Street.REGION==DAY and World.TRANSIT.points("ruifang").rail.cell==GATE and DAY in World.TRANSIT.points("ruifang").rail.links and World.TRANSIT.points(DAY).transfer.cell==Street.STATION,"Contract: rail gate (14,19) links to dadaocheng; return station is Street.STATION"):return
	if not check(not Street.blocked(Street.ARRIVAL) and path.begins_with("user://egg-network-"),"Street.ARRIVAL is walkable and the fixture save is the isolated temp path"):return
	var fixture:=World.new()
	fixture.save_path=path
	fixture.state.picnic=true
	for token in [ALPHA,BETA,GAMMA]:fixture.add_player(token,"大稻埕客")
	for token in [ALPHA,BETA]:
		var person:Dictionary=fixture.state.players[token]
		person.region="ruifang"
		person.travel_book.visited["ruifang"]=true
		person.x=float(GATE.x)+0.5
		person.y=float(GATE.y)+0.5
	if not check(fixture.save(),"Save a picnic world: Alpha+Beta at the RuiFang gate, Gamma at home"):return
	var port:=free_port()
	if not check(port>0,"Allocate a loopback port"):return
	var host:=make_session("DadaHost","dada-host")
	if not check(host.host(port,"大稻埕",path,ROOM,"127.0.0.1",true,"websocket")==OK and host.world.save_path==path,"Start the dedicated WS room on the temp save"):return
	var address:="ws://127.0.0.1:%d"%port
	var alpha:=make_session("Alpha",ALPHA)
	var beta:=make_session("Beta",BETA)
	var gamma:=make_session("Gamma",GAMMA)
	if not check(alpha.join(address,port,"大稻埕客",ROOM)==OK and beta.join(address,port,"大稻埕客",ROOM)==OK and gamma.join(address,port,"大稻埕客",ROOM)==OK,"Join three isolated clients"):return
	if not check(await wait_for(func():return not alpha.own_id.is_empty() and not beta.own_id.is_empty() and not gamma.own_id.is_empty() and region_of(alpha)=="ruifang" and region_of(beta)=="ruifang" and region_of(gamma)=="home"),"Alpha+Beta enter RuiFang, Gamma enters home"):return
	var players:Dictionary=host.world.state.players
	if not check(players.size()==3 and players.has(ALPHA) and players.has(BETA) and players.has(GAMMA),"Host holds exactly three players"):return
	place(host,ALPHA,Vector2(GATE)+Vector2(0.5,0.5))
	place(host,BETA,Vector2(GATE)+Vector2(0.5,0.5))
	if not check(await wait_for(func():return others(alpha).size()==1 and others(beta).size()==1),"Alpha and Beta see each other in RuiFang"):return
	if not check(others(gamma).is_empty(),"Gamma at home sees nobody from RuiFang"):return
	var alpha_gear:=carried(host,ALPHA)
	var beta_gear:=carried(host,BETA)
	var gamma_gear:=carried(host,GAMMA)
	# Unauthorized: Gamma never visited ruifang and cannot shortcut home -> dadaocheng, even at the ferry.
	place(host,GAMMA,Vector2(World.TRANSIT.points("home").ferry.cell)+Vector2(0.5,0.5))
	var gamma_before:=journey_state(players[GAMMA])
	if not check((await hop(gamma,World.TRANSIT.points("home").ferry.cell,DAY)).get("ok")==false and players[GAMMA].region=="home" and journey_state(players[GAMMA])==gamma_before,"Unvisited home -> dadaocheng is refused without changing Gamma"):return
	# Wrong gate: Alpha from a cell that is no station is refused and stays put.
	var alpha_before:=journey_state(players[ALPHA])
	if not check((await hop(alpha,GATE+Vector2i(6,0),DAY)).get("ok")==false and journey_state(players[ALPHA])==alpha_before,"Transit from a non-station cell is refused"):return
	# Alpha rides the designated RuiFang gate to Dadaocheng.
	if not check((await hop(alpha,GATE,DAY)).get("ok")==true,"Alpha transits RuiFang gate -> dadaocheng"):return
	if not check(await wait_for(func():return region_of(alpha)==DAY),"Alpha's client reports region dadaocheng"):return
	var arrived:=spot(host,ALPHA)
	if not check(players[ALPHA].region==DAY and not Street.blocked(arrived) and arrived.distance_to(Street.ARRIVAL)<=3.0,"Alpha arrives on safe street ground beside Street.ARRIVAL"):return
	if not check(players[ALPHA].travel_book.visited.has(DAY) and players[ALPHA].travel_book.visited.has("ruifang") and int(players[ALPHA].travel_epoch)==1,"Alpha's travel book gains dadaocheng; epoch advanced once"):return
	if not check(carried(host,ALPHA)==alpha_gear,"Alpha's default inventory and coins are unchanged by the trip"):return
	# Public players are scoped per region; Beta is unaffected.
	if not check(await wait_for(func():return others(alpha).is_empty() and others(beta).is_empty()),"Alpha alone on the street; Beta no longer sees Alpha in RuiFang"):return
	if not check(region_of(beta)=="ruifang" and players[BETA].region=="ruifang" and int(players[BETA].travel_epoch)==0 and JSON.stringify([players[BETA].x,players[BETA].y])==JSON.stringify([float(GATE.x)+0.5,float(GATE.y)+0.5]) and carried(host,BETA)==beta_gear,"Beta stays in RuiFang, same spot, epoch and bag"):return
	if not check(players[GAMMA].region=="home" and carried(host,GAMMA)==gamma_gear and others(gamma).is_empty(),"Gamma is also unaffected"):return
	# Beta follows and sees Alpha.
	if not check((await hop(beta,GATE,DAY)).get("ok")==true and await wait_for(func():return region_of(beta)==DAY),"Beta follows to dadaocheng"):return
	if not check(await wait_for(func():return others(beta).size()==1 and others(alpha).size()==1),"Beta sees exactly Alpha on the street, and Alpha sees Beta"):return
	if not check(others(gamma).is_empty() and Street.REGION==region_of(beta) and not Street.blocked(spot(host,BETA)),"Gamma still sees nobody; Beta stands on safe ground"):return
	var beta_view:Dictionary=beta.snapshot.players[others(beta)[0]]
	if not check(absf(float(beta_view.get("x",-1.0))-arrived.x)<0.01 and absf(float(beta_view.get("y",-1.0))-arrived.y)<0.01,"The player Beta sees stands where Alpha does"):return
	# No direct shortcut to an unvisited region from the street; only RuiFang is linked.
	place(host,ALPHA,Vector2(Street.STATION)+Vector2(0.5,0.5))
	var street_before:=journey_state(players[ALPHA])
	if not check((await hop(alpha,Street.STATION,"toucheng")).get("ok")==false and (await hop(alpha,Street.STATION,"jinguashi")).get("ok")==false and journey_state(players[ALPHA])==street_before,"From dadaocheng an unvisited toucheng/jinguashi is refused"):return
	# Valid return to RuiFang.
	if not check((await hop(alpha,Street.STATION,"ruifang")).get("ok")==true and await wait_for(func():return region_of(alpha)=="ruifang"),"Alpha returns dadaocheng -> ruifang"):return
	var home_spot:=spot(host,ALPHA)
	if not check(players[ALPHA].region=="ruifang" and home_spot.distance_to(World.TRANSIT.STATIONS.ruifang.arrival)<=3.0 and int(players[ALPHA].travel_epoch)==2 and carried(host,ALPHA)==alpha_gear,"Alpha is back in RuiFang near its arrival, bag unchanged"):return
	if not check(await wait_for(func():return others(alpha).is_empty() and others(beta).is_empty()),"Alpha (RuiFang) and Beta (street) no longer see each other"):return
	# Save + reload keeps Alpha in RuiFang without duplicates.
	if not check(host.world.save(),"Host saves"):return
	var saved:=World.new()
	if not check(saved.load_world(path) and saved.state.players.size()==3 and saved.state.players[ALPHA].region=="ruifang" and saved.state.players[BETA].region==DAY and saved.state.players[GAMMA].region=="home","Reloaded save: Alpha ruifang, Beta dadaocheng, Gamma home, three players"):return
	if not check(saved.state.players[ALPHA].travel_book.visited.has(DAY) and World.TRANSIT.valid(saved.state.players[ALPHA].travel_book),"Reloaded travel book is valid and remembers dadaocheng"):return
	# Reconnect the traveler.
	alpha.shutdown()
	if not check(await wait_for(func():return host.peers.size()==3),"Host saw Alpha disconnect"):return
	var back:=make_session("AlphaBack",ALPHA)
	if not check(back.join(address,port,"大稻埕客",ROOM)==OK,"Reconnect Alpha's profile"):return
	if not check(await wait_for(func():return not back.own_id.is_empty() and region_of(back)=="ruifang"),"Reconnected Alpha is in RuiFang"):return
	if not check(players.size()==3 and players[ALPHA].region=="ruifang" and spot(host,ALPHA).distance_to(home_spot)<0.01 and int(players[ALPHA].travel_epoch)==2 and carried(host,ALPHA)==alpha_gear,"Reconnect: same position, epoch and bag, still three players"):return
	if not check(others(back).is_empty() and others(beta).size()==0 and region_of(beta)==DAY,"Reconnected Alpha does not see Beta on the street; Beta still there"):return
	# Gate still works after reconnect (fresh epoch accepted).
	if not check((await hop(back,GATE,DAY)).get("ok")==true and await wait_for(func():return region_of(back)==DAY and others(beta).size()==1),"After reconnect Alpha rides to dadaocheng again and meets Beta"):return
	var seen_names:Dictionary={}
	for token in players:
		seen_names[str(players[token].region)+":"+token]=true
	if not check(players.size()==3 and seen_names.size()==3,"Each token exists once on the host: no unit duplication"):return
	for result_set in completions.values():
		for result in result_set.values():
			var text:=JSON.stringify(result)
			if not check(not text.contains(ALPHA) and not text.contains(BETA) and not text.contains(GAMMA),"Completion messages carry no raw token"):return
	finish(0)
