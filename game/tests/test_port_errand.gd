extends "res://tests/network_egg_basket.gd"
## Chapter 20 渡口跑腿 (Port Errand): solo World.act tests, then a real loopback dedicated WS room
## with two clients (alpha/beta).
##
## Contract under test (World.PORT_ERRAND = P): ACTION/KEY "port_errand", VIEW_KEY "own_port_errand",
## PAY 24, BOARD (40,29), SITE (53,30). World.act extras: "accept" (board) / "inspect" (site) /
## "claim" (board). View step 0 available, 1 accepted, 2 inspected, 3 paid today.
##
## Rules covered: one payout per character per world day, an unfinished errand carries over midnight and
## the CLAIM date is the one that counts, no unlock/quest needed (fresh funds of 0 coins), actor reach
## <= 3.2 at the board and <= 2.4 at the site, home only. Duplicate request IDs replay the receipt and never
## pay twice (also after a save/load), refusals change nothing, and the bag is never touched.
##
## DISCLOSURE: positions are written straight onto the world's player records (solo: the World object,
## network: host.world.state.players[token]); nobody walks between the board and the site, so this does
## not prove the walking route is clear. Reach/tile/region rules are still exercised through the real
## World.act path (and, for the WS part, through the real network action path). Duplicate request IDs
## and the wrong-region case are solo-only: the session assigns increasing sequences itself and the WS
## client cannot repeat an ID or fake its region. The server clock is jumped by writing
## host.world.state.time (fixture, not gameplay). The server refuses more than 12 actions per second per
## client, so the WS part sleeps between groups of requests.
const P=World.PORT_ERRAND
const Shipping=preload("res://scripts/shipping.gd")
const ALPHA:="port-errand-alpha"
const BETA:="port-errand-beta"
const DAY:=1440.0
const NOON_OFFSET:=400.0
var host:Session
var address:=""
var tag:=""
var serial:=0
var solo_paths:Array=[]
var done:=false

func finish(code:int)->void:
	done=true
	for index in range(sessions.size()-1,-1,-1):
		if not sessions[index].shutting_down:sessions[index].shutdown()
	for base in [path]+solo_paths:
		for suffix in ["",".bak",".tmp"]:
			if FileAccess.file_exists(base+suffix):DirAccess.remove_absolute(base+suffix)
	print("PORT_ERRAND_TESTS checks=%d exit=%d"%[checks,code])
	quit(code)

func at_day(day:int)->float:
	return float(day)*DAY+NOON_OFFSET

# ---------------------------------------------------------------- solo helpers

func solo_world(time:float,coins:int=0)->World:
	var w:=World.new()
	serial+=1
	var file:String=OS.get_environment("TEMP").path_join("port-errand-solo-%s-%d.json"%[tag,serial])
	solo_paths.append(file)
	w.save_path=file
	w.state.time=time
	for token:String in [ALPHA,BETA]:
		w.add_player(token,"跑腿客")
		w.state.players[token].coins=coins
	return w

func stand(w:World,token:String,cell:Vector2i,dx:float=0.0,dy:float=0.0)->void:
	var person:Dictionary=w.state.players[token]
	person.x=float(cell.x)+0.5+dx
	person.y=float(cell.y)+0.5+dy

func go(w:World,token:String,cell:Vector2i,extra:String,id:String="")->Dictionary:
	serial+=1
	var rid:String=id if not id.is_empty() else "pe-%s-%d"%[tag,serial]
	return w.act(token,rid,P.ACTION,cell,extra)

func at_board(w:World,token:String,extra:String,id:String="")->Dictionary:
	stand(w,token,P.BOARD)
	return go(w,token,P.BOARD,extra,id)

func at_site(w:World,token:String,extra:String,id:String="")->Dictionary:
	stand(w,token,P.SITE)
	return go(w,token,P.SITE,extra,id)

func coins_of(w:World,token:String)->int:
	return int(w.state.players[token].get("coins",-1))

func rec(w:World,token:String)->Dictionary:
	var raw:Variant=w.state.players[token].get(P.KEY)
	if not raw is Dictionary:return {}
	return {"day":int(raw.day),"step":int(raw.step)}

func step_of(w:World,token:String)->int:
	return int(P.view(w.state.players[token].get(P.KEY),float(w.state.time)).step)

## Calls act as the player already stands, expects a refusal with `message`, and that the player
## record (coins, bag, errand record, receipts, position) is bit-for-bit unchanged.
func refused(w:World,token:String,cell:Vector2i,extra:String,message:String,label:String)->bool:
	var before:Dictionary=w.state.players[token].duplicate(true)
	var committed:int=int(w.state.get("committed",0))
	var r:=go(w,token,cell,extra)
	if not check(r.ok==false,label+": refused"):return false
	if not message.is_empty() and not check(str(r.message)==message,label+": message "+str(r.message)):return false
	return check(w.state.players[token]==before and int(w.state.get("committed",0))==committed,label+": nothing changed")

func reload(w:World)->World:
	var loaded:=World.new()
	loaded.save_path=""
	if not check(loaded.load_world(w.save_path),"Saved world loads"):return null
	loaded.save_path=w.save_path
	return loaded

# ---------------------------------------------------------------- solo tests

func solo_contract()->void:
	check(P.ACTION=="port_errand" and P.KEY=="port_errand" and P.VIEW_KEY=="own_port_errand","ACTION/KEY/VIEW_KEY constants")
	check(P.PAY==24 and P.BOARD==Vector2i(40,29) and P.SITE==Vector2i(53,30),"PAY/BOARD/SITE constants")
	check(P.REACH==2.4 and P.BOARD_REACH==3.2,"Interaction reach constants")

func solo_full_day()->void:
	var w:=solo_world(at_day(5),0)
	var bag:Dictionary=w.state.players[ALPHA].inventory.duplicate(true)
	check(not w.state.players[ALPHA].has(P.KEY) and coins_of(w,ALPHA)==0,"Fresh character: zero coins, no errand record, nothing unlocked")
	var fresh:=P.view(null,float(w.state.time))
	check(int(fresh.step)==0 and int(fresh.day)==5 and fresh.keys().size()==2,"Fresh view is step 0 on the current world day")
	stand(w,ALPHA,P.BOARD)
	if not refused(w,ALPHA,P.BOARD,"claim",P.NOT_ACCEPTED,"Claim before accepting"):return
	stand(w,ALPHA,P.SITE)
	if not refused(w,ALPHA,P.SITE,"inspect",P.NOT_ACCEPTED,"Inspect before accepting"):return
	var accepted:=at_board(w,ALPHA,"accept")
	if not check(accepted.ok==true,"Accept at the board with zero coins"):return
	check(rec(w,ALPHA)=={"day":5,"step":1} and step_of(w,ALPHA)==1 and coins_of(w,ALPHA)==0,"Accepted: record {5,1}, coins still 0")
	stand(w,ALPHA,P.BOARD)
	if not refused(w,ALPHA,P.BOARD,"accept",P.ALREADY_ACCEPTED,"Second accept"):return
	if not refused(w,ALPHA,P.BOARD,"claim",P.NOT_INSPECTED,"Claim before inspecting"):return
	if not refused(w,ALPHA,P.BOARD,"inspect",P.WRONG_SITE,"Inspect at the board tile"):return
	if not refused(w,ALPHA,P.SITE,"inspect",P.TOO_FAR,"Inspect the site from the board"):return
	stand(w,ALPHA,P.SITE)
	if not refused(w,ALPHA,P.SITE,"claim",P.WRONG_BOARD,"Claim at the site tile"):return
	if not refused(w,ALPHA,P.SITE,"accept",P.WRONG_BOARD,"Accept at the site tile"):return
	var inspected:=at_site(w,ALPHA,"inspect")
	if not check(inspected.ok==true,"Inspect at the site"):return
	check(rec(w,ALPHA)=={"day":5,"step":2} and step_of(w,ALPHA)==2 and coins_of(w,ALPHA)==0,"Inspected: record {5,2}, coins still 0")
	stand(w,ALPHA,P.SITE)
	if not refused(w,ALPHA,P.SITE,"inspect",P.ALREADY_INSPECTED,"Second inspect"):return
	stand(w,ALPHA,P.BOARD)
	if not refused(w,ALPHA,P.BOARD,"accept",P.ALREADY_ACCEPTED,"Accept while inspected"):return
	var paid:=at_board(w,ALPHA,"claim")
	if not check(paid.ok==true and str(paid.message).contains("24"),"Claim pays 24"):return
	check(coins_of(w,ALPHA)==24 and rec(w,ALPHA)=={"day":5,"step":3} and step_of(w,ALPHA)==3,"Paid: exactly 24 coins from 0, record {5,3}")
	stand(w,ALPHA,P.BOARD)
	if not refused(w,ALPHA,P.BOARD,"claim",P.ALREADY_PAID,"Second claim the same day"):return
	if not refused(w,ALPHA,P.BOARD,"accept",P.ALREADY_PAID,"Accept again the same day"):return
	stand(w,ALPHA,P.SITE)
	if not refused(w,ALPHA,P.SITE,"inspect",P.ALREADY_PAID,"Inspect again the same day"):return
	check(w.state.players[ALPHA].inventory==bag,"The bag is exactly what it was")
	check(coins_of(w,BETA)==0 and not w.state.players[BETA].has(P.KEY) and w.state.players[BETA].inventory==bag,"The other character is untouched")

func solo_midnight()->void:
	var w:=solo_world(at_day(5),0)
	var bag:Dictionary=w.state.players[ALPHA].inventory.duplicate(true)
	for extra in ["accept","inspect","claim"]:
		var r:=at_site(w,ALPHA,extra) if extra=="inspect" else at_board(w,ALPHA,extra)
		if not check(r.ok==true,"Day 5 "+extra):return
	check(coins_of(w,ALPHA)==24,"Day 5 payout")
	w.state.time=6.0*DAY-0.5
	check(step_of(w,ALPHA)==3,"Half a second before midnight the errand still reads paid")
	stand(w,ALPHA,P.BOARD)
	if not refused(w,ALPHA,P.BOARD,"accept",P.ALREADY_PAID,"Accept before midnight"):return
	w.state.time=6.0*DAY
	check(step_of(w,ALPHA)==0 and int(P.view(w.state.players[ALPHA].get(P.KEY),w.state.time).day)==6,"Exactly at midnight the new world day offers the errand again")
	for extra in ["accept","inspect","claim"]:
		var r:=at_site(w,ALPHA,extra) if extra=="inspect" else at_board(w,ALPHA,extra)
		if not check(r.ok==true,"Day 6 "+extra):return
	check(coins_of(w,ALPHA)==48 and rec(w,ALPHA)=={"day":6,"step":3},"Day 6 pays a second, separate 24")
	w.state.time=7.0*DAY-0.01
	check(step_of(w,ALPHA)==3,"The last instant of day 6 is still paid")
	stand(w,ALPHA,P.BOARD)
	if not refused(w,ALPHA,P.BOARD,"claim",P.ALREADY_PAID,"Claim late on day 6"):return
	check(w.state.players[ALPHA].inventory==bag and coins_of(w,ALPHA)==48,"Two paid days changed only the coins")

func solo_carry()->void:
	var w:=solo_world(at_day(3),0)
	if not check(at_board(w,ALPHA,"accept").ok==true,"Accept on day 3"):return
	w.state.time=at_day(5)
	check(step_of(w,ALPHA)==1 and rec(w,ALPHA)=={"day":3,"step":1},"An accepted errand survives two midnights")
	stand(w,ALPHA,P.BOARD)
	if not refused(w,ALPHA,P.BOARD,"claim",P.NOT_INSPECTED,"Day 5 claim still needs the inspection"):return
	if not check(at_site(w,ALPHA,"inspect").ok==true,"Inspect two days after accepting"):return
	check(rec(w,ALPHA)=={"day":3,"step":2} and coins_of(w,ALPHA)==0,"Inspection keeps the accept date and pays nothing")
	w.state.time=at_day(6)
	check(step_of(w,ALPHA)==2,"An inspected errand carries one more midnight")
	if not check(at_board(w,ALPHA,"claim").ok==true,"Claim on day 6"):return
	check(coins_of(w,ALPHA)==24 and rec(w,ALPHA)=={"day":6,"step":3},"The claim date (6) is recorded, not the accept date (3)")
	stand(w,ALPHA,P.BOARD)
	if not refused(w,ALPHA,P.BOARD,"accept",P.ALREADY_PAID,"Day 6 is already used by the carried errand"):return
	# Per character: beta does a complete, independent day 6 and alpha's pay is not shared.
	for extra in ["accept","inspect","claim"]:
		var r:=at_site(w,BETA,extra) if extra=="inspect" else at_board(w,BETA,extra)
		if not check(r.ok==true,"Beta day 6 "+extra):return
	check(coins_of(w,BETA)==24 and coins_of(w,ALPHA)==24 and rec(w,BETA)=={"day":6,"step":3},"Each character is paid once for day 6")
	w.state.time=at_day(7)
	check(step_of(w,ALPHA)==0 and step_of(w,BETA)==0,"Day 7 offers the errand to both")
	if not check(at_board(w,ALPHA,"accept").ok==true,"Alpha accepts on day 7"):return
	check(rec(w,ALPHA)=={"day":7,"step":1} and step_of(w,BETA)==0,"Only alpha's record moved")

func solo_coins()->void:
	var w:=solo_world(at_day(5),0)
	check(coins_of(w,ALPHA)==0,"Zero-coin start")
	for extra in ["accept","inspect"]:
		var r:=at_site(w,ALPHA,extra) if extra=="inspect" else at_board(w,ALPHA,extra)
		if not check(r.ok==true,"Zero-coin "+extra):return
	check(coins_of(w,ALPHA)==0,"Accepting and inspecting cost nothing")
	var person:Dictionary=w.state.players[ALPHA]
	person.coins=Shipping.MAX_COINS-P.PAY+1
	stand(w,ALPHA,P.BOARD)
	if not refused(w,ALPHA,P.BOARD,"claim",P.COIN_CAP,"Claim over the coin cap"):return
	check(step_of(w,ALPHA)==2,"A capped claim keeps the errand claimable")
	person.coins=Shipping.MAX_COINS-P.PAY
	if not check(go(w,ALPHA,P.BOARD,"claim").ok==true,"Claim up to exactly the cap"):return
	check(coins_of(w,ALPHA)==Shipping.MAX_COINS and step_of(w,ALPHA)==3,"Capped balance is exactly the maximum")

func solo_gates()->void:
	var w:=solo_world(at_day(5),0)
	var bag:Dictionary=w.state.players[ALPHA].inventory.duplicate(true)
	# Home only.
	w.state.players[ALPHA].region=World.REGIONS.LANYANG
	stand(w,ALPHA,P.BOARD)
	if not refused(w,ALPHA,P.BOARD,"accept",P.WRONG_REGION,"Accept in another region"):return
	check(not w.state.players[ALPHA].has(P.KEY),"No record was written away from home")
	w.state.players[ALPHA].region=World.REGIONS.HOME
	# Wrong tile, whatever the actor's position.
	stand(w,ALPHA,P.BOARD)
	if not refused(w,ALPHA,P.BOARD+Vector2i.RIGHT,"accept",P.WRONG_BOARD,"Accept on the next tile"):return
	if not refused(w,ALPHA,P.SITE,"accept",P.WRONG_BOARD,"Accept naming the site tile"):return
	stand(w,ALPHA,P.SITE)
	if not refused(w,ALPHA,P.SITE,"accept",P.WRONG_BOARD,"Accept standing at the site"):return
	# Bad extras at both tiles.
	for extra in ["","bogus","Accept","accept ","accept:1","claim2"]:
		stand(w,ALPHA,P.BOARD)
		if not refused(w,ALPHA,P.BOARD,extra,P.BAD_EXTRA,"Bad extra '%s' at the board"%extra):return
		stand(w,ALPHA,P.SITE)
		if not refused(w,ALPHA,P.SITE,extra,P.BAD_EXTRA,"Bad extra '%s' at the site"%extra):return
	# Reach at the board.
	stand(w,ALPHA,P.BOARD,3.3,0.0)
	if not refused(w,ALPHA,P.BOARD,"accept",P.TOO_FAR,"Accept 3.3 tiles away"):return
	stand(w,ALPHA,P.BOARD,2.4,2.4)
	if not refused(w,ALPHA,P.BOARD,"accept",P.TOO_FAR,"Accept diagonally beyond 3.2 tiles"):return
	stand(w,ALPHA,P.BOARD,0.0,-10.0)
	if not refused(w,ALPHA,P.BOARD,"accept",P.TOO_FAR,"Accept far away"):return
	stand(w,ALPHA,P.BOARD,3.1,0.0)
	if not check(go(w,ALPHA,P.BOARD,"accept").ok==true,"Accept from the usual board range of 3.1 tiles"):return
	# Reach at the site.
	stand(w,ALPHA,P.SITE,0.0,2.5)
	if not refused(w,ALPHA,P.SITE,"inspect",P.TOO_FAR,"Inspect 2.5 tiles away"):return
	stand(w,ALPHA,P.SITE,-1.8,-1.8)
	if not refused(w,ALPHA,P.SITE,"inspect",P.TOO_FAR,"Inspect diagonally 2.55 tiles away"):return
	stand(w,ALPHA,P.SITE,-2.3,0.0)
	if not check(go(w,ALPHA,P.SITE,"inspect").ok==true,"Inspect from 2.3 tiles"):return
	stand(w,ALPHA,P.BOARD,0.0,3.3)
	if not refused(w,ALPHA,P.BOARD,"claim",P.TOO_FAR,"Claim 3.3 tiles away"):return
	stand(w,ALPHA,P.BOARD,0.0,3.1)
	if not check(go(w,ALPHA,P.BOARD,"claim").ok==true,"Claim from 3.1 tiles"):return
	check(coins_of(w,ALPHA)==24 and w.state.players[ALPHA].inventory==bag,"Gates left only the one payout")
	# Request envelope.
	var before:Dictionary=w.state.players[BETA].duplicate(true)
	stand(w,BETA,P.BOARD)
	before=w.state.players[BETA].duplicate(true)
	check(w.act("ghost-player","ghost-1",P.ACTION,P.BOARD,"accept").ok==false,"An unknown player is refused")
	check(w.act(BETA,"",P.ACTION,P.BOARD,"accept").ok==false and w.act(BETA,"x".repeat(81),P.ACTION,P.BOARD,"accept").ok==false,"Empty and over-long request IDs are refused")
	check(w.state.players[BETA]==before and not w.state.players[BETA].has(P.KEY),"Bad envelopes changed nothing")

func solo_receipts()->void:
	var w:=solo_world(at_day(5),0)
	if not check(at_board(w,ALPHA,"accept","dup-accept").ok==true,"First request with an ID"):return
	var first:Dictionary=w.state.players[ALPHA].receipts["dup-accept"].duplicate(true)
	var committed:int=int(w.state.get("committed",0))
	var again:=at_board(w,ALPHA,"accept","dup-accept")
	check(again.ok==true and again==first,"A repeated ID returns the stored receipt")
	check(int(w.state.get("committed",0))==committed and rec(w,ALPHA)=={"day":5,"step":1},"The repeat did not run again")
	var other:=at_site(w,ALPHA,"inspect","dup-accept")
	check(other==first and rec(w,ALPHA)=={"day":5,"step":1},"Re-using an ID for another step replays the old receipt, not the new step")
	# A refusal is not a receipt, so the same ID may be retried once it becomes valid.
	stand(w,ALPHA,P.BOARD)
	if not refused(w,ALPHA,P.BOARD,"claim",P.NOT_INSPECTED,"Early claim"):return
	var early:=at_board(w,ALPHA,"claim","retry-claim")
	if not check(early.ok==false and not w.state.players[ALPHA].receipts.has("retry-claim"),"A refused claim leaves no receipt"):return
	if not check(at_site(w,ALPHA,"inspect","inspect-1").ok==true,"Inspect"):return
	var paid:=at_board(w,ALPHA,"claim","retry-claim")
	if not check(paid.ok==true and coins_of(w,ALPHA)==24,"The retried ID now pays"):return
	var committed_paid:int=int(w.state.get("committed",0))
	for round in 3:
		var replay:=at_board(w,ALPHA,"claim","retry-claim")
		check(replay==paid and coins_of(w,ALPHA)==24,"Claim replay %d returns the receipt without paying"%round)
	check(int(w.state.get("committed",0))==committed_paid,"Claim replays committed nothing")
	w.state.time=at_day(6)
	var next_day:=at_board(w,ALPHA,"claim","retry-claim")
	check(next_day==paid and coins_of(w,ALPHA)==24 and rec(w,ALPHA)=={"day":5,"step":3},"The receipt still replays the next day and pays nothing")
	check(step_of(w,ALPHA)==0,"The new day still offers a fresh errand")

func solo_reload()->void:
	var w:=solo_world(at_day(5),0)
	var bag:Dictionary=w.state.players[ALPHA].inventory.duplicate(true)
	if not check(at_board(w,ALPHA,"accept").ok==true and at_site(w,ALPHA,"inspect").ok==true,"Accept and inspect before saving"):return
	var loaded:=reload(w)
	if loaded==null:return
	var raw:Variant=loaded.state.players[ALPHA].get(P.KEY)
	check(raw is Dictionary and P.valid(raw) and rec(loaded,ALPHA)=={"day":5,"step":2} and step_of(loaded,ALPHA)==2 and coins_of(loaded,ALPHA)==0,"The inspected errand loads from the save")
	check(not loaded.state.players[BETA].has(P.KEY),"Beta has no record in the save")
	var claimed:=at_board(loaded,ALPHA,"claim","claim-after-load")
	if not check(claimed.ok==true and coins_of(loaded,ALPHA)==24,"Claim on the loaded world"):return
	var again:=reload(loaded)
	if again==null:return
	check(coins_of(again,ALPHA)==24 and rec(again,ALPHA)=={"day":5,"step":3} and step_of(again,ALPHA)==3,"The paid state loads from the save")
	var replay:=at_board(again,ALPHA,"claim","claim-after-load")
	check(replay.ok==true and replay==claimed and coins_of(again,ALPHA)==24,"Re-running the same request on a loaded save replays the receipt, no second payout")
	stand(again,ALPHA,P.BOARD)
	if not refused(again,ALPHA,P.BOARD,"claim",P.ALREADY_PAID,"A new claim ID on the loaded save"):return
	if not refused(again,ALPHA,P.BOARD,"accept",P.ALREADY_PAID,"Accept on the loaded save the same day"):return
	# Midnight after loading, and a carried errand across a reload.
	again.state.time=at_day(6)
	if not check(at_board(again,ALPHA,"accept").ok==true,"Accept on day 6 after loading"):return
	var carried:=reload(again)
	if carried==null:return
	check(rec(carried,ALPHA)=={"day":6,"step":1},"The day 6 accept loads from the save")
	carried.state.time=at_day(9)
	check(step_of(carried,ALPHA)==1,"The loaded accepted errand is still there on day 9")
	if not check(at_site(carried,ALPHA,"inspect").ok==true and at_board(carried,ALPHA,"claim").ok==true,"Finish the carried errand on day 9"):return
	check(coins_of(carried,ALPHA)==48 and rec(carried,ALPHA)=={"day":9,"step":3},"Second payout, dated by the claim")
	check(carried.state.players[ALPHA].inventory==bag,"Reloads and replays never touched the bag")

# ---------------------------------------------------------------- network helpers

func own(session:Session)->Dictionary:
	var value:Variant=session.snapshot.get(P.VIEW_KEY,{})
	return value if value is Dictionary else {}

func view_is(session:Session,step:int,day:int)->bool:
	var view:=own(session)
	return not view.is_empty() and int(view.get("step",-1))==step and int(view.get("day",-1))==day

func wait_view(session:Session,step:int,day:int)->bool:
	return await wait_for(func():return view_is(session,step,day))

func place(token:String,cell:Vector2i,dx:float=0.0,dy:float=0.0)->void:
	var person:Dictionary=host.world.state.players[token]
	person.x=float(cell.x)+0.5+dx
	person.y=float(cell.y)+0.5+dy

func wire(session:Session,token:String,cell:Vector2i,extra:String)->bool:
	place(token,cell)
	return await action(session,P.ACTION,cell,extra)

func footprint(token:String)->Dictionary:
	var person:Dictionary=host.world.state.players[token]
	return {"coins":person.get("coins"),"inventory":person.get("inventory",{}).duplicate(true)}

func host_coins(token:String)->int:
	return int(host.world.state.players[token].get("coins",-1))

func host_step(token:String)->int:
	var raw:Variant=host.world.state.players[token].get(P.KEY)
	return int(raw.step) if raw is Dictionary else 0

## Waits out the server's per-client rate window (12 actions per second, refusals included).
func calm()->void:
	await create_timer(1.1).timeout

## Private views only: no errand record or view on any public player row, no other key that mentions
## the errand, no raw token in a public row, and the private view carries just {step, day}.
func private_ok(viewers:Array)->bool:
	for viewer:Session in viewers:
		for row:Dictionary in viewer.snapshot.get("players",{}).values():
			if row.has(P.KEY) or row.has(P.VIEW_KEY):return false
			var text:=JSON.stringify(row)
			for token:String in [ALPHA,BETA]:
				if text.contains(token):return false
		for name in viewer.snapshot.keys():
			if str(name).contains("errand") and str(name)!=P.VIEW_KEY:return false
		var view:=own(viewer)
		if view.keys().size()!=2 or not view.has("step") or not view.has("day"):return false
	return true

func free_port()->int:
	var listener:=TCPServer.new()
	if listener.listen(0,"127.0.0.1")!=OK:return 0
	var port:=listener.get_local_port()
	listener.stop()
	return port

func start_room(port:int)->bool:
	host=make_session("ErrandHost%d"%sessions.size(),"port-errand-host")
	return host.host(port,"渡口跑腿",path,ROOM,"127.0.0.1",true,"websocket")==OK

# ---------------------------------------------------------------- network test

func network()->void:
	var fixture:=World.new()
	fixture.save_path=path
	fixture.state.time=at_day(5)
	for token:String in [ALPHA,BETA]:
		fixture.add_player(token,"跑腿客")
		fixture.state.players[token].x=float(P.BOARD.x)+0.5
		fixture.state.players[token].y=float(P.BOARD.y)+0.5
	fixture.state.players[ALPHA].coins=0
	fixture.state.players[BETA].coins=7
	if not check(fixture.save(),"Save a day-5 world: alpha 0 coins, beta 7, no progress of any kind"):return
	var port:=free_port()
	if not check(port>0,"Allocate loopback port"):return
	address="ws://127.0.0.1:%d"%port
	if not check(start_room(port),"Start real dedicated WS room"):return
	var alpha:=make_session("Alpha",ALPHA)
	var beta:=make_session("Beta",BETA)
	if not check(alpha.join(address,port,"跑腿客",ROOM)==OK and beta.join(address,port,"跑腿客",ROOM)==OK,"Join alpha and beta"):return
	if not check(await wait_for(func():return not alpha.own_id.is_empty() and not beta.own_id.is_empty() and not own(alpha).is_empty() and not own(beta).is_empty()),"Both clients entered with a private errand view"):return
	if not check(view_is(alpha,0,5) and view_is(beta,0,5),"Both start at step 0 on world day 5"):return
	if not check(private_ok([alpha,beta]),"Views are private and public rows carry no errand data"):return
	var alpha_before:=footprint(ALPHA)
	var beta_before:=footprint(BETA)
	# Refusals through the network path.
	place(ALPHA,P.BOARD)
	if not check(not await action(alpha,P.ACTION,P.BOARD,"claim") and not await action(alpha,P.ACTION,P.SITE,"inspect"),"Claim and inspect before accepting are refused"):return
	place(ALPHA,P.BOARD,5.0,0.0)
	if not check(not await action(alpha,P.ACTION,P.BOARD,"accept"),"Accept from five tiles away is refused"):return
	place(ALPHA,P.BOARD)
	if not check(not await action(alpha,P.ACTION,P.SITE,"accept") and not await action(alpha,P.ACTION,P.BOARD,"bogus"),"Wrong tile and unknown extra are refused"):return
	if not check(view_is(alpha,0,5) and footprint(ALPHA)==alpha_before and host_step(ALPHA)==0,"Refusals changed nothing"):return
	await calm()
	# Alpha's day; beta watches.
	if not check(await wire(alpha,ALPHA,P.BOARD,"accept") and await wait_view(alpha,1,5),"Alpha accepts at the board"):return
	if not check(view_is(beta,0,5),"Beta's view is unaffected by alpha's accept"):return
	if not check(not await wire(alpha,ALPHA,P.BOARD,"accept") and not await wire(alpha,ALPHA,P.BOARD,"claim"),"Duplicate accept and early claim are refused"):return
	place(ALPHA,P.BOARD)
	if not check(not await action(alpha,P.ACTION,P.SITE,"inspect"),"Inspecting the site from the board is refused"):return
	await calm()
	place(ALPHA,P.SITE,0.0,2.5)
	if not check(not await action(alpha,P.ACTION,P.SITE,"inspect"),"Inspecting from 2.5 tiles is refused"):return
	if not check(await wire(alpha,ALPHA,P.SITE,"inspect") and await wait_view(alpha,2,5),"Alpha inspects the site"):return
	if not check(host_coins(ALPHA)==0 and view_is(beta,0,5),"Still unpaid; beta untouched"):return
	if not check(await wire(alpha,ALPHA,P.BOARD,"claim") and await wait_view(alpha,3,5),"Alpha claims at the board"):return
	await calm()
	if not check(host_coins(ALPHA)==24 and host.world.state.players[ALPHA].inventory==alpha_before.inventory,"Alpha got exactly 24 coins from 0 and the bag is unchanged"):return
	if not check(not await wire(alpha,ALPHA,P.BOARD,"claim") and not await wire(alpha,ALPHA,P.BOARD,"accept"),"Alpha cannot be paid or re-accept the same day"):return
	if not check(host_coins(ALPHA)==24 and view_is(alpha,3,5) and footprint(BETA)==beta_before and view_is(beta,0,5),"Beta still has no progress and its funds are exactly as before"):return
	if not check(private_ok([alpha,beta]),"Views are still private"):return
	await calm()
	# Beta starts the same day but leaves the errand unfinished.
	if not check(not await wire(beta,BETA,P.BOARD,"claim"),"Beta cannot claim on alpha's progress"):return
	if not check(await wire(beta,BETA,P.BOARD,"accept") and await wait_view(beta,1,5),"Beta accepts independently"):return
	if not check(await wire(beta,BETA,P.SITE,"inspect") and await wait_view(beta,2,5),"Beta inspects the site"):return
	if not check(view_is(alpha,3,5) and host_coins(BETA)==7 and host_coins(ALPHA)==24,"Each client sees only its own step; funds unchanged for beta"):return
	if not check(private_ok([alpha,beta]),"Views stay private with different steps"):return
	# Save, restart across midnight.
	if not check(host.world.save(),"Save the room before the restart"):return
	var saved:=World.new()
	if not check(saved.load_world(path) and rec(saved,ALPHA)=={"day":5,"step":3} and rec(saved,BETA)=={"day":5,"step":2},"The save holds alpha's paid day and beta's unfinished errand"):return
	for session:Session in [alpha,beta,host]:session.shutdown()
	var port2:=free_port()
	if not check(port2>0,"Allocate a second loopback port"):return
	address="ws://127.0.0.1:%d"%port2
	if not check(start_room(port2),"Restart the dedicated room from the save"):return
	host.world.state.time=at_day(6) # test fixture: jump the server clock across midnight to day 6
	var alpha2:=make_session("Alpha2",ALPHA)
	var beta2:=make_session("Beta2",BETA)
	if not check(alpha2.join(address,port2,"跑腿客",ROOM)==OK and beta2.join(address,port2,"跑腿客",ROOM)==OK,"Rejoin after restart"):return
	if not check(await wait_view(alpha2,0,6) and await wait_view(beta2,2,6),"Day 6: alpha may work again, beta's unfinished errand carried over"):return
	if not check(host_coins(ALPHA)==24 and host_coins(BETA)==7,"Coins persisted through the restart"):return
	await calm()
	# Beta claims on day 6: the claim date is counted, so beta is paid for day 6 and cannot re-accept.
	if not check(await wire(beta2,BETA,P.BOARD,"claim") and await wait_view(beta2,3,6),"Beta claims the carried errand on day 6"):return
	if not check(host_coins(BETA)==31 and host_coins(ALPHA)==24,"Beta gained exactly 24 (7 to 31); alpha unchanged"):return
	if not check(not await wire(beta2,BETA,P.BOARD,"accept") and not await wire(beta2,BETA,P.BOARD,"claim"),"Beta's claim day counts: no second errand on day 6"):return
	await calm()
	# Alpha's second day, from scratch.
	if not check(view_is(alpha2,0,6) and host_step(ALPHA)==3,"Alpha is waiting for day 6 while beta is paid"):return
	if not check(await wire(alpha2,ALPHA,P.BOARD,"accept") and await wait_view(alpha2,1,6),"Alpha accepts again on day 6"):return
	if not check(await wire(alpha2,ALPHA,P.SITE,"inspect") and await wait_view(alpha2,2,6),"Alpha inspects again"):return
	if not check(await wire(alpha2,ALPHA,P.BOARD,"claim") and await wait_view(alpha2,3,6),"Alpha claims day 6"):return
	await calm()
	if not check(host_coins(ALPHA)==48 and host_coins(BETA)==31,"Second world day, second payout: alpha 48, beta 31"):return
	if not check(not await wire(alpha2,ALPHA,P.BOARD,"claim") and host_coins(ALPHA)==48,"Alpha's day-6 claim cannot repeat"):return
	if not check(host.world.state.players[ALPHA].inventory==alpha_before.inventory and host.world.state.players[BETA].inventory==beta_before.inventory,"Neither bag changed during the whole test"):return
	if not check(private_ok([alpha2,beta2]),"Views are private after the restart"):return
	# Midnight on the live server.
	host.world.state.time=at_day(7)
	if not check(await wait_view(alpha2,0,7) and await wait_view(beta2,0,7),"A live midnight reopens the errand for both clients"):return
	await calm()
	if not check(await wire(beta2,BETA,P.BOARD,"accept") and await wait_view(beta2,1,7) and view_is(alpha2,0,7),"Beta starts day 7; alpha is unaffected"):return
	if not check(host_coins(ALPHA)==48 and host_coins(BETA)==31 and private_ok([alpha2,beta2]),"Final funds are exact and views private"):return
	finish(0)

func run()->void:
	tag=Crypto.new().generate_random_bytes(6).hex_encode()
	path=OS.get_environment("TEMP").path_join("port-errand-network-%s.json"%tag)
	solo_contract()
	if done:return
	for solo:Callable in [solo_full_day,solo_midnight,solo_carry,solo_coins,solo_gates,solo_receipts,solo_reload]:
		solo.call()
		if done:return
	await network()
	if not done:finish(0)
