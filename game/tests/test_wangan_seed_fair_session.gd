extends "res://tests/test_nanliao_kite_day_session.gd"

const SeedFair:=World.WANGAN_SEED_FAIR

func seed_view(client:Session) -> Dictionary:
	return client.snapshot.get(SeedFair.VIEW_KEY,{})

func run() -> void:
	var fixture:=World.new()
	fixture.save_path=path
	fixture.state.picnic=true
	fixture.state.board=true
	fixture.state.time=stamp(1,SeedFair.OPEN_DAY,500.0)
	var stops:=SeedFair.sites(fixture.state)
	var blocked:Dictionary={}
	for cell:Vector2i in SeedFair.CANDIDATES.desk:blocked[World.key(cell)]=true
	if not check(SeedFair.sites({"objects":blocked}).desk==World.HUAZHAI.BOARD,"Old occupied sites retain the board fallback"):return
	for token:String in [NA,NB]:
		fixture.add_player(token,"來換苗")
		var person:Dictionary=fixture.state.players[token]
		person.inventory.radish=1
		person.x=stops.desk.x+0.5
		person.y=stops.desk.y+0.5
	fixture.state.players[NA].collection.crops.radish=true
	if not check(fixture.save(),"Save isolated fixture"):return
	var port:=free_port()
	var host:=make_session("SeedFairHost","seed-fair-host")
	if not check(host.host(port,"望安",path,ROOM,"127.0.0.1",true,"websocket")==OK,"Start WebSocket host"):return
	var address:="ws://127.0.0.1:%d"%port
	var alpha:=make_session("SeedFairAlpha",NA)
	var beta:=make_session("SeedFairBeta",NB)
	if not check(alpha.join(address,port,"收成者",ROOM)==OK and beta.join(address,port,"幫忙者",ROOM)==OK,"Connect two independent clients"):return
	if not check(await wait_for(func():return seed_view(alpha).get("phase")=="invite" and seed_view(beta).get("phase")=="invite"),"Clients see the market invitation"):return
	if not check((await act(alpha,SeedFair.ACTION,stops.desk,"trade:radish")).ok==false,"The invitation does not open trading"):return
	if not check(await clock(host,stamp(1,SeedFair.OPEN_DAY,SeedFair.OPEN_MINUTE),[alpha,beta]),"Open the fair after rain"):return
	if not check(await wait_for(func():return not seed_view(alpha).sites.is_empty() and not seed_view(beta).sites.is_empty()),"Both clients receive the active sites"):return
	var programme:=SeedFair.program(1)
	var first:Dictionary=host.world.state.players[NA]
	var guest:Dictionary=host.world.state.players[NB]
	if not check(seed_view(alpha).sites==seed_view(beta).sites and seed_view(alpha).held==["radish"] and seed_view(beta).held.is_empty(),"Locations are shared while available trades are personal"):return
	if not check((await act(beta,SeedFair.ACTION,stops.desk,"trade:radish")).ok==false and int(guest.inventory.radish)==1,"Owning an unharvested crop is insufficient"):return
	if not check((await act(alpha,SeedFair.ACTION,stops.desk,"trade:radish")).ok==true and int(first.inventory.get(programme.seed,0))==3,"Exchange converts one earned crop into three seeds"):return
	if not check((await act(alpha,SeedFair.ACTION,stops.desk,"trade:radish")).ok==false and int(first.inventory.get(programme.seed,0))==3,"Same player cannot repeat the annual exchange"):return
	if not check((await act(beta,SeedFair.ACTION,stops.desk,"take")).ok==true,"A guest without harvested crops can help the market"):return
	for role:String in SeedFair.SIGNS:
		var at:Vector2i=stops[role]
		place(host,NB,Vector2(at)+Vector2(0.5,0.5))
		if role=="root":
			if not check((await act(beta,SeedFair.ACTION,at,"return:root:leaf")).ok==false and int(guest[SeedFair.KEY].returned)==0,"Wrong sign remains available"):return
		if not check((await act(beta,SeedFair.ACTION,at,"return:"+role+":"+role)).ok==true,"Return the "+role+" sign"):return
	if not check(await wait_for(func():return int(seed_view(beta).record.returned)==SeedFair.ALL and int(seed_view(alpha).record.returned)==0),"Each snapshot has only its own matching progress"):return
	if not check(int(guest.inventory.get(programme.helper_seed,0))==3 and int(first.inventory.get(programme.helper_seed,0))==0,"Helping rewards the volunteer only"):return
	var saved:=reload(host)
	if not check(saved!=null and saved.state.players[NA][SeedFair.KEY].exchanged and int(saved.state.players[NB][SeedFair.KEY].returned)==SeedFair.ALL,"Persist both independent progress records"):return
	if not check(await clock(host,stamp(1,SeedFair.OPEN_DAY,SeedFair.CLOSE_MINUTE),[alpha,beta]),"Close the market"):return
	if not check((await act(alpha,SeedFair.ACTION,stops.desk,"take")).ok==false,"The closed market accepts no new actions"):return
	finish(0)

func finish(code:int) -> void:
	print("WANGAN_SEED_FAIR_SESSION checks=%d exit=%d"%[checks,code])
	super.finish(code)
