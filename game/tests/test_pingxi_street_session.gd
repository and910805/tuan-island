extends "res://tests/test_dadaocheng_street_session.gd"
## 平溪十分的伺服器整合：真實 loopback WS 專服（同機）+ 隔離 client Session，重用大稻埕測試的 helper。
##
## DISCLOSURE (preseeded fixtures, not played through): picnic=true; Alpha and Beta are written straight into
## region "ruifang" next to the rail gate (14,19) with travel_book.visited={home,ruifang}. The fixture save is
## written by World.save() and then the "pingxi" region layer is removed from the JSON to mimic a room saved
## before this route existed; the load/migration path must restore it. Nobody walks. Transit, arrival, scoped
## snapshots, protected-cell refusals, save and reconnect use the real Session.perform path and World save/load.
## The fixture save is a per-process user:// temp file removed in finish(); no player save is read or written.
const Pingxi=preload("res://scripts/pingxi_street.gd")
const PA:="pingxi-net-alpha-4q7d"
const PB:="pingxi-net-beta-8w2n"
const PX:="pingxi"

func finish(code:int)->void:
	for index in range(sessions.size()-1,-1,-1):
		if not sessions[index].shutting_down:sessions[index].shutdown()
	for suffix in ["",".bak",".tmp",".bak.staged"]:
		if FileAccess.file_exists(path+suffix):DirAccess.remove_absolute(path+suffix)
	print("PINGXI_STREET_SESSION checks=%d exit=%d"%[checks,code])
	quit(code)

## Everything a refused build/farm attempt could touch at one cell.
func footprint(host:Session,cell:Vector2i)->String:
	var layers:Dictionary=host.world._layers_of(PX)
	var parts:Array=[]
	for field in layers:parts.append(layers[field].get(World.key(cell),null))
	return JSON.stringify(parts)

func run()->void:
	var points:Dictionary=World.TRANSIT.points("ruifang")
	if not check(Pingxi.REGION==PX and points.rail.cell==GATE and PX in points.rail.links and World.TRANSIT.points(PX).rail.cell==Pingxi.STATION and World.TRANSIT.points(PX).rail.links==["ruifang"],"Contract: ruifang rail gate links to pingxi; pingxi rail station links only back to ruifang"):return
	if not check(PX in World.TRANSIT.ROUTE and PX in World.REGIONS.ALL and Pingxi.STATION!=World.DADAOCHENG_STREET.STATION and Pingxi.BOUNDS!=World.DADAOCHENG_STREET.BOUNDS,"Pingxi is a distinct normal route region (own station and bounds)"):return
	if not check(not Pingxi.blocked(Pingxi.ARRIVAL) and not Pingxi.blocked(Pingxi.STATION+Vector2i.RIGHT) and path.begins_with("user://egg-network-"),"Pingxi.ARRIVAL is walkable and the fixture save is the isolated temp path"):return
	# Fixture world, then strip the pingxi layer from the file.
	var fixture:=World.new()
	fixture.save_path=path
	fixture.state.picnic=true
	for token in [PA,PB]:
		fixture.add_player(token,"平溪客")
		var person:Dictionary=fixture.state.players[token]
		person.region="ruifang"
		person.travel_book.visited["ruifang"]=true
		person.x=float(GATE.x)+0.5
		person.y=float(GATE.y)+0.5
	if not check(fixture.save(),"Save a picnic world with Alpha+Beta at the RuiFang gate"):return
	var parser:=JSON.new()
	if not check(parser.parse(FileAccess.get_file_as_string(path))==OK and parser.data is Dictionary and parser.data.regions.has(PX),"Fresh save carries a pingxi layer"):return
	var old_data:Dictionary=parser.data
	old_data.regions.erase(PX)
	var writer:=FileAccess.open(path,FileAccess.WRITE)
	if not check(writer!=null,"Rewrite the fixture without the pingxi layer"):return
	writer.store_string(JSON.stringify(old_data))
	writer.close()
	for suffix in [".bak",".tmp",".bak.staged"]:
		if FileAccess.file_exists(path+suffix):DirAccess.remove_absolute(path+suffix)
	parser=JSON.new()
	if not check(parser.parse(FileAccess.get_file_as_string(path))==OK and not parser.data.regions.has(PX),"The on-disk fixture lacks the pingxi layer"):return
	var migrated:=World.new()
	if not check(migrated.load_world(path) and migrated.state.regions.has(PX) and migrated.state.regions[PX]==World.REGIONS.fresh() and migrated.state.players.size()==2,"Migration on load adds an empty pingxi layer and keeps both players"):return
	var port:=free_port()
	if not check(port>0,"Allocate a loopback port"):return
	var host:=make_session("PingxiHost","pingxi-host")
	if not check(host.host(port,"平溪",path,ROOM,"127.0.0.1",true,"websocket")==OK and host.world.save_path==path and host.world.state.regions.has(PX),"Start the dedicated WS room on the old save; host world has the pingxi layer"):return
	var address:="ws://127.0.0.1:%d"%port
	var alpha:=make_session("Alpha",PA)
	var beta:=make_session("Beta",PB)
	if not check(alpha.join(address,port,"平溪客",ROOM)==OK and beta.join(address,port,"平溪客",ROOM)==OK,"Join two isolated clients"):return
	if not check(await wait_for(func():return not alpha.own_id.is_empty() and not beta.own_id.is_empty() and region_of(alpha)=="ruifang" and region_of(beta)=="ruifang"),"Alpha+Beta enter RuiFang"):return
	var players:Dictionary=host.world.state.players
	if not check(players.size()==2,"Host holds exactly two players"):return
	place(host,PA,Vector2(GATE)+Vector2(0.5,0.5))
	place(host,PB,Vector2(GATE)+Vector2(0.5,0.5))
	if not check(await wait_for(func():return others(alpha).size()==1 and others(beta).size()==1),"Alpha and Beta see each other in RuiFang"):return
	var alpha_gear:=carried(host,PA)
	var beta_gear:=carried(host,PB)
	var beta_spot:=spot(host,PB)
	# Refusals.
	var alpha_before:=journey_state(players[PA])
	if not check((await hop(alpha,GATE+Vector2i(6,0),PX)).get("ok")==false and journey_state(players[PA])==alpha_before,"Transit to pingxi from a non-station cell is refused"):return
	# Alpha rides to Pingxi.
	if not check((await hop(alpha,GATE,PX)).get("ok")==true and await wait_for(func():return region_of(alpha)==PX),"Alpha transits RuiFang gate -> pingxi"):return
	var arrived:=spot(host,PA)
	if not check(players[PA].region==PX and not Pingxi.blocked(arrived) and arrived.distance_to(Pingxi.ARRIVAL)<=3.0,"Alpha arrives on safe ground beside Pingxi.ARRIVAL"):return
	if not check(players[PA].travel_book.visited.has(PX) and players[PA].travel_book.visited.has("ruifang") and int(players[PA].travel_epoch)==1,"Alpha's travel book gains pingxi; epoch advanced once"):return
	if not check(carried(host,PA)==alpha_gear,"Alpha's inventory and coins are unchanged by the trip"):return
	# Beta sees only its own region.
	if not check(await wait_for(func():return others(alpha).is_empty() and others(beta).is_empty()),"Alpha alone in Pingxi; Beta no longer sees Alpha"):return
	if not check(region_of(beta)=="ruifang" and players[PB].region=="ruifang" and int(players[PB].travel_epoch)==0 and spot(host,PB)==beta_spot and carried(host,PB)==beta_gear,"Beta stays in RuiFang: same spot, epoch and bag"):return
	if not check(not beta.snapshot.get("players",{}).has(alpha.own_id),"Beta's snapshot omits Alpha entirely"):return
	# No farming or building on public walking cells (arrival cell and station-side cell).
	var walk:=Pingxi.cell(arrived)
	for cell in [walk,Pingxi.cell(Pingxi.ARRIVAL),Vector2i(Pingxi.PATH.position.x+3,Pingxi.PATH.position.y)]:
		if not check(not Pingxi.blocked(cell) and Pingxi.protected(cell),"Cell %s is public walkable ground"%[cell]):return
		place(host,PA,Vector2(cell)+Vector2(0.5,0.5))
		var shape:=footprint(host,cell)
		var before:=carried(host,PA)
		var crops_before:int=host.world._layers_of(PX).crops.size()
		for attempt in [["hoe",""],["seed","radish"],["build","bench"],["build","wall"],["plant_tree",""]]:
			await create_timer(0.10).timeout
			var seen:int=notices[alpha].size()
			alpha.perform(attempt[0],cell,attempt[1])
			if not check(await wait_for(func():return notices[alpha].size()>seen),"%s at %s is answered"%[attempt[0],cell]):return
			if not check(notices[alpha].back().ok==false,"%s at public cell %s is refused (%s)"%[attempt[0],cell,notices[alpha].back().message]):return
		if not check(footprint(host,cell)==shape and host.world._layers_of(PX).crops.size()==crops_before and carried(host,PA)==before and before==alpha_gear,"Refusals leave cell %s and inventory untouched"%[cell]):return
	place(host,PA,arrived)
	# Beta follows and meets Alpha.
	if not check((await hop(beta,GATE,PX)).get("ok")==true and await wait_for(func():return region_of(beta)==PX),"Beta follows to pingxi"):return
	if not check(await wait_for(func():return others(beta).size()==1 and others(alpha).size()==1),"Beta sees exactly Alpha in Pingxi, and Alpha sees Beta"):return
	var beta_view:Dictionary=beta.snapshot.players[others(beta)[0]]
	if not check(absf(float(beta_view.get("x",-1.0))-arrived.x)<0.01 and absf(float(beta_view.get("y",-1.0))-arrived.y)<0.01,"The player Beta sees stands where Alpha does"):return
	if not check(not Pingxi.blocked(spot(host,PB)) and carried(host,PB)==beta_gear,"Beta stands on safe ground with an unchanged bag"):return
	# No shortcut elsewhere; only ruifang is linked.
	place(host,PA,Vector2(Pingxi.STATION)+Vector2(0.5,0.5))
	var street_before:=journey_state(players[PA])
	if not check((await hop(alpha,Pingxi.STATION,"toucheng")).get("ok")==false and (await hop(alpha,Pingxi.STATION,"dadaocheng")).get("ok")==false and journey_state(players[PA])==street_before,"From pingxi an unlinked toucheng/dadaocheng is refused"):return
	# Return to RuiFang.
	var return_ticket := await hop(alpha,Pingxi.STATION,"ruifang")
	if not check(return_ticket.get("ok")==true and await wait_for(func():return region_of(alpha)=="ruifang"),"Alpha returns pingxi -> ruifang (%s)"%return_ticket.get("message","")):return
	var home_spot:=spot(host,PA)
	if not check(players[PA].region=="ruifang" and home_spot.distance_to(World.TRANSIT.arrival(PX,"ruifang"))<=3.0 and int(players[PA].travel_epoch)==2 and carried(host,PA)==alpha_gear,"Alpha is back in RuiFang at the return arrival, bag unchanged"):return
	if not check(await wait_for(func():return others(alpha).is_empty() and others(beta).is_empty()),"Alpha (RuiFang) and Beta (Pingxi) no longer see each other"):return
	# Save + reload.
	if not check(host.world.save(),"Host saves"):return
	var saved:=World.new()
	if not check(saved.load_world(path) and saved.state.players.size()==2 and saved.state.players[PA].region=="ruifang" and saved.state.players[PB].region==PX and saved.state.regions.has(PX),"Reloaded save: Alpha ruifang, Beta pingxi, pingxi layer persisted"):return
	if not check(saved.state.players[PA].travel_book.visited.has(PX) and World.TRANSIT.valid(saved.state.players[PA].travel_book) and JSON.stringify([saved.state.players[PA].inventory,saved.state.players[PA].coins])==alpha_gear,"Reloaded travel book is valid, remembers pingxi, bag unchanged"):return
	# Reconnect.
	alpha.shutdown()
	if not check(await wait_for(func():return host.peers.size()==2),"Host saw Alpha disconnect"):return
	var back:=make_session("AlphaBack",PA)
	if not check(back.join(address,port,"平溪客",ROOM)==OK,"Reconnect Alpha's profile"):return
	if not check(await wait_for(func():return not back.own_id.is_empty() and region_of(back)=="ruifang"),"Reconnected Alpha is in RuiFang"):return
	if not check(players.size()==2 and spot(host,PA).distance_to(home_spot)<0.01 and int(players[PA].travel_epoch)==2 and carried(host,PA)==alpha_gear,"Reconnect: same position, epoch and bag, still two players"):return
	if not check(others(back).is_empty() and region_of(beta)==PX,"Reconnected Alpha does not see Beta; Beta still in Pingxi"):return
	if not check((await hop(back,GATE,PX)).get("ok")==true and await wait_for(func():return region_of(back)==PX and others(beta).size()==1),"After reconnect Alpha rides to pingxi again and meets Beta"):return
	if not check(carried(host,PA)==alpha_gear and carried(host,PB)==beta_gear,"Both bags are still exactly as seeded"):return
	for result_set in completions.values():
		for result in result_set.values():
			var text:=JSON.stringify(result)
			if not check(not text.contains(PA) and not text.contains(PB),"Completion messages carry no raw token"):return
	finish(0)
