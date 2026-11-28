extends "res://tests/test_nanliao_kite_day_session.gd"

const Tide := World.NANLIAO_TIDE
const SEAT_FIELD := World.RESIDENT_GOALS.MASTER_BENCH_SEAT

func tide_page(client:Session) -> Dictionary:
	return client.snapshot.get(Tide.VIEW_KEY,{})

func land_fish(host:Session,client:Session,token:String,water:Vector2i,standard:bool) -> bool:
	if not check((await act(client,"fish_start",water,"standard" if standard else "")).get("ok")==true,"Cast reaches the server"):return false
	var person:Dictionary=host.world.state.players[token]
	var cast:Dictionary=person.get("fishing",{})
	if not check(not cast.is_empty() and not cast.has("rod"),"Borrowed rod applies to the eligible cast"):return false
	var ready:=float(cast.ready)
	if not check(await clock(host,ready,[client]),"Wait for the fish to bite"):return false
	if standard:
		for _beat in 12:
			if not person.has("fishing"):break
			var next:=float(host.world.state.time)+1.0
			if not check(await clock(host,next,[client]),"Advance the tracking window"):return false
			if not check((await act(client,"fish_catch",water)).get("ok")==true,"Adjust the line or reel"):return false
	else:
		if not check((await act(client,"fish_catch",water)).get("ok")==true,"Reel in the borrowed rod"):return false
	return check(not person.has("fishing") and await wait_for(func():return int(tide_page(client).get("score",0))==1),"Reel records a private fish print")

func run() -> void:
	var fixture:=World.new()
	fixture.save_path=path
	fixture.state.picnic=true
	fixture.state.board=true
	fixture.state.chapter_one.shipped=true
	fixture.state.chapter_one.watered=true
	fixture.state.time=stamp(1,Tide.OPEN_DAY,500.0)
	var names:={NA:"舟舟",NB:"泥泥"}
	for token:String in names:
		fixture.add_player(token,names[token])
		var person:Dictionary=fixture.state.players[token]
		person.region=Tide.REGION
		person.travel_book.visited.yingge=true
		person.travel_book.visited[Tide.REGION]=true
		person.x=Tide.BOARD.x+0.5
		person.y=Tide.BOARD.y-0.5
		person.inventory.precision_rod=1
	if not check(fixture.save(),"Save valid travel and fishing fixtures"):return
	var port:=free_port()
	var host:=make_session("TideHost","tide-host")
	if not check(host.host(port,"南寮",path,ROOM,"127.0.0.1",true,"websocket")==OK,"Start dedicated WebSocket host"):return
	var address:="ws://127.0.0.1:%d"%port
	var alpha:=make_session("TideAlpha",NA)
	var beta:=make_session("TideBeta",NB)
	if not check(alpha.join(address,port,names[NA],ROOM)==OK and beta.join(address,port,names[NB],ROOM)==OK,"Connect two clients"):return
	if not check(await wait_for(func():return tide_page(alpha).get("phase")=="invite" and tide_page(beta).get("phase")=="invite"),"Both clients see the morning invitation"):return
	if not check((await act(alpha,Tide.ACTION,Tide.BOARD,"join")).get("ok")==false,"Cannot borrow before 09:00"):return
	if not check(await clock(host,stamp(1,Tide.OPEN_DAY,Tide.OPEN_MINUTE),[alpha,beta]),"Open the fair"):return
	place(host,NA,Vector2(Tide.WATCH)+Vector2(0.5,0.5))
	place(host,NB,Vector2(Tide.WATCH)+Vector2(1.5,0.5))
	if not check((await act(alpha,Tide.ACTION,Tide.WATCH,"sit")).get("ok")==true,"Taking an empty seat requires no sign-up"):return
	if not check((await act(beta,Tide.ACTION,Tide.WATCH,"sit")).get("ok")==false,"Second angler cannot take the same seat"):return
	var nearby:=Tide.WATCH+Vector2i.DOWN
	if not check((await act(beta,Tide.ACTION,nearby,"sit")).get("ok")==true,"The second spectator can sit next to the first"):return
	if not check(await wait_for(func():return beta.snapshot.players.get(alpha.own_id,{}).get(SEAT_FIELD,{}).get("cell")==World.key(Tide.WATCH)),"The other client sees the first sitter"):return
	var standing_copy:=reload(host)
	if not check(standing_copy!=null and not standing_copy.state.players[NA].has(SEAT_FIELD) and not standing_copy.state.players[NB].has(SEAT_FIELD),"A disk save does not keep temporary seats occupied"):return
	if not check((await act(alpha,Tide.ACTION,Tide.WATCH,"stand")).get("ok")==true and (await act(beta,Tide.ACTION,nearby,"stand")).get("ok")==true,"Each player can release their own seat"):return
	for token:String in names:place(host,token,Vector2(Tide.BOARD)+Vector2(0.5,-0.5))
	if not check((await act(alpha,Tide.ACTION,Tide.BOARD,"join")).get("ok")==true and (await act(beta,Tide.ACTION,Tide.BOARD,"join")).get("ok")==true,"Each player can borrow a rod"):return
	var annual:=Tide.target(1)
	var pin:Vector2i=annual.pin
	var water:=Vector2i(18,pin.y)
	place(host,NA,Vector2(pin)+Vector2(0.5,0.5))
	place(host,NB,Vector2(pin)+Vector2(0.5,1.5))
	if not check((await act(alpha,"fish_start",water)).get("ok")==true,"Regular fishing still works before the contest"):return
	var person:Dictionary=host.world.state.players[NA]
	if not check(person.fishing.get("rod")=="precision_rod","The borrowed gear only applies to an eligible cast"):return
	if not check(await clock(host,float(person.fishing.ready),[alpha]),"Wait for an ordinary catch"):return
	if not check((await act(alpha,"fish_catch",water)).get("ok")==true and int(person.fish_caught)==1 and tide_page(alpha).score==0,"Ordinary catch keeps fish and does not award a print"):return
	if not check(await clock(host,stamp(1,Tide.OPEN_DAY,Tide.CAST_MINUTE),[alpha,beta]),"Open the evening fishing window"):return
	if not await land_fish(host,alpha,NA,water,true):return
	if not check(tide_page(beta).prints.is_empty() and int(tide_page(alpha).score)==1,"One player's catch only writes their own album"):return
	if not await land_fish(host,beta,NB,water,false):return
	if not check(await wait_for(func():return tide_page(alpha).get("standings",[]).size()==2 and tide_page(beta).get("standings",[]).size()==2),"Both players see the same harbor standings"):return
	var standings:Array=tide_page(alpha).standings
	if not check(standings==tide_page(beta).standings and standings.all(func(row):return row.name in names.values() and int(row.score)==1),"Public standings contain only the same two current-year names and scores"):return
	for token:String in names:place(host,token,Vector2(Tide.BOARD)+Vector2(0.5,-0.5))
	if not check((await act(alpha,Tide.ACTION,Tide.BOARD,"claim")).get("ok")==true and (await act(alpha,Tide.ACTION,Tide.BOARD,"claim")).get("ok")==false,"The first fish lantern cannot be claimed twice"):return
	var saved:=reload(host)
	if not check(saved!=null and saved.state.players[NA][Tide.KEY].claimed and not saved.state.players[NB][Tide.KEY].claimed,"Reload restores each player's claim and separate fish print"):return
	for public_player:Dictionary in beta.snapshot.players.values():
		if not check(not public_player.has(Tide.KEY),"Peer data excludes raw event histories"):return
	person.region=World.REGIONS.HOME
	if not check(await wait_for(func():return region_of(alpha)==World.REGIONS.HOME),"Move to home to display the reward"):return
	var placed:=Vector2i(-1,-1)
	for cell:Vector2i in HOME_CANDIDATES:
		place(host,NA,Vector2(cell)+Vector2(1.5,0.5))
		if (await act(alpha,"build",cell,Tide.REWARD)).get("ok")==true:
			placed=cell
			break
	if not check(placed.x>=0 and (await act(alpha,"remove",placed)).get("ok")==true,"Place and lift the lantern at home"):return
	if not check(int(person.inventory.get(Tide.REWARD,0))==1,"Placement and removal preserve one souvenir"):return
	place(host,NB,Vector2(Tide.WATCH)+Vector2(0.5,0.5))
	if not check((await act(beta,Tide.ACTION,Tide.WATCH,"sit")).get("ok")==true,"Sit before closing"):return
	if not check(await clock(host,stamp(1,Tide.OPEN_DAY,Tide.CLOSE_MINUTE-1.0),[beta]),"Approach the fair's closing time"):return
	if not check(await wait_for(func():return tide_page(beta).get("phase")=="closed" and not beta.snapshot.players.get(beta.own_id,{}).has(SEAT_FIELD)),"Closing releases the seat in the live client"):return
	if not check((await act(beta,Tide.ACTION,Tide.WATCH,"sit")).get("ok")==false,"The closed fair does not offer seat actions"):return
	finish(0)

func finish(code:int) -> void:
	print("NANLIAO_TIDE_FAIR_SESSION checks=%d exit=%d"%[checks,code])
	super.finish(code)
