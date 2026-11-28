extends "res://tests/test_pingxi_wish_night_session.gd"
## 麻豆柚園年度共用出貨的伺服器整合：真實 loopback WS 專服（同機）+ 四個隔離 client Session。
##
## DISCLOSURE (preseeded fixtures, not played through): picnic=true. Four players are created with World.add_player and
## given the salt-letter access chain through test_dongshi_harbor_session.seed_salt_access (the fixture the Meinong and
## Beimen sessions use), so World.SALT_PAN.route_open(state, token) holds for all four. The shared moon-supper table is
## the saved community.table = Community.CANDIDATES[0] (the fixture test_moon_supper_session uses).
## Alpha is written into region "beimen" on the bus stop with travel_book.visited={home,tianwei,beimen} and RIDES to Madou
## with the real "transit" action; Beta and Gamma are written into region "madou" with visited={home,yingge,tianwei,beimen,
## madou}; Delta stays at home and never visits Madou ("home" viewer and the ordinary-moon-supper player).
## The world clock starts at autumn year 1 day index 31 (Madou "upcoming"), 10:00.
## Everything else goes through the real Session.perform path (server-correlated action_completed receipts for the
## madou_supply and moon_supper actions, the server notice for "transit") and World save/load.
## Host-side shortcuts, all explicit: the world clock is advanced by writing host.world.state.time (forward only);
## players are posed by writing x/y on the host (walking is not under test; the sender's own pose is what the server
## must judge); the moon stall is blocked by writing a bench object onto the home layer (and removed again) to prove the
## table fallback. Extras are the literals "pick:N", "pack", "dispatch" and the moon verbs; a blank extra is never sent.
## The fixture save is the per-process user:// temp file removed in finish(); no player save is read or written.
const MS=World.MADOU_SUPPLY
const ORCH=World.MADOU
const MOON=World.MOON_SUPPER
const VENUE=World.MOON_SUPPER_VENUE
const COMM=preload("res://scripts/community.gd")
const FIXTURE=preload("res://tests/test_dongshi_harbor_session.gd")
const TA:="madou-supply-alpha-6k4s"
const TB:="madou-supply-beta-2w9m"
const TC:="madou-supply-gamma-8q3d"
const TD:="madou-supply-delta-5x7h"
const NONE:=Vector2i(-99999,-99999)
var receipts:Dictionary={}
var table:=Vector2i(-1,-1)
var stall_block:="not-run"

func finish(code:int)->void:
	for index in range(sessions.size()-1,-1,-1):
		if not sessions[index].shutting_down:sessions[index].shutdown()
	for suffix in ["",".bak",".tmp",".bak.staged"]:
		if FileAccess.file_exists(path+suffix):DirAccess.remove_absolute(path+suffix)
	print("MADOU_SUPPLY_SESSION checks=%d exit=%d stall_fallback=%s"%[checks,code,stall_block])
	quit(code)

func supply_json(host:Session)->String:
	return JSON.stringify(host.world.state.get(MS.KEY,{}))

func supply_record(host:Session)->Dictionary:
	var raw:Variant=host.world.state.get(MS.KEY,{})
	return raw if raw is Dictionary else {"invalid":true}

func moon_json(host:Session)->String:
	return JSON.stringify(host.world.state.get(MOON.KEY,{}))

func mview(session:Session)->Dictionary:
	var raw:Variant=session.snapshot.get(MS.VIEW_KEY,{})
	return raw if raw is Dictionary else {}

func delivery(session:Session)->Dictionary:
	var raw:Variant=session.snapshot.get(World.MADOU_DELIVERY_KEY,{})
	return raw if raw is Dictionary else {}

func moon_own(session:Session)->Dictionary:
	var raw:Variant=session.snapshot.get(MOON.VIEW_KEY,{})
	return raw if raw is Dictionary else {}

func platters(host:Session,token:String)->int:
	return int(host.world.state.players[token].inventory.get(MOON.KEEPSAKE,0))

## Typed and untyped arrays (host record vs. RPC snapshot vs. reloaded JSON) compare by content.
func same(a:Variant,b:Variant)->bool:
	return JSON.stringify(a)==JSON.stringify(b)

func site_pos(site:String)->Vector2:
	return Vector2(ORCH.SITES[site])+Vector2(0.5,0.5)

func row_site(index:int)->String:
	return ["tree_a","tree_b","tree_c"][index>>1]

func all_at(viewers:Array,t:float)->bool:
	for viewer in viewers:
		if snap_time(viewer)<t:return false
	return true

## Advance the host clock (forward only) and wait until every client's snapshot has reached it.
func sync_to(host:Session,t:float,viewers:Array)->bool:
	if float(host.world.state.time)>t:return false
	host.world.state.time=t
	return await wait_for(func():return all_at(viewers,t))

## One request, paced under the 12/s limit, resolved by its exact correlated server receipt.
func send(session:Session,action_name:String,cell:Vector2i,extra:String)->Dictionary:
	await create_timer(0.15).timeout
	var sequence:int=session.perform(action_name,cell,extra)
	if not await wait_for(func():return receipts[session].has(sequence)):return {"ok":null,"message":"no receipt"}
	return receipts[session][sequence]

## Pose the sender beside `site` and send a madou_supply `extra` for that same site cell.
func work(host:Session,who:Session,token:String,site:String,extra:String)->Dictionary:
	place(host,token,site_pos(site))
	return await send(who,MS.ACTION,ORCH.SITES[site],extra)

## Pose the sender at `at` (default: the shared table) and send a moon_supper `extra` for that cell.
func moon(host:Session,who:Session,token:String,extra:String,at:=NONE)->Dictionary:
	var cell:Vector2i=table if at==NONE else at
	place(host,token,Vector2(cell)+Vector2(0.5,0.5))
	return await send(who,MOON.ACTION,cell,extra)

## Ride one real transit hop: pose at the gate, hop, wait for the new region.
func ride(host:Session,who:Session,token:String,pose:Vector2,gate:Vector2i,destination:String)->bool:
	place(host,token,pose)
	var reply:Dictionary=await hop(who,gate,destination)
	if not check(reply.get("ok")==true,"%s rides %s -> %s (%s)"%[token,gate,destination,reply.get("message","")]):return false
	return check(await wait_for(func():return region_of(who)==destination),"%s arrives in %s"%[token,destination])

## plate -> gift -> finish -> claim at the table; the claim pays exactly one platter, or is refused (lifetime claim).
func supper_close(host:Session,who:Session,token:String,guest:String,expect_claim:bool)->bool:
	for step in ["plate","gift:%s"%guest,"finish"]:
		var result:Dictionary=await moon(host,who,token,step)
		if not check(result.get("ok")==true,"%s moon %s (%s)"%[token,step,result.get("message","")]):return false
	var before:=platters(host,token)
	var claim:Dictionary=await moon(host,who,token,"claim")
	if expect_claim:
		return check(claim.get("ok")==true and platters(host,token)==before+1,"%s claims one platter (%s)"%[token,claim.get("message","")])
	return check(claim.get("ok")==false and platters(host,token)==before,"%s: a second lifetime claim is refused (%s)"%[token,claim.get("message","")])

## No raw record, no token, and only the region-correct sanitized shipment fields reach any client.
func privacy_ok(viewers:Array,tokens:Array)->bool:
	for viewer in viewers:
		if viewer.snapshot.has(MS.KEY) or has_key(viewer.snapshot,MS.KEY):return false
		var text:String=JSON.stringify(viewer.snapshot)
		for token in tokens:
			if text.contains(token):return false
		var home:bool=region_of(viewer)==World.REGIONS.HOME
		if home and viewer.snapshot.has(MS.VIEW_KEY):return false
		if not home and viewer.snapshot.has(World.MADOU_DELIVERY_KEY):return false
		if viewer.snapshot.has(World.MADOU_DELIVERY_KEY):
			var keys:Array=delivery(viewer).keys()
			keys.sort()
			if keys!=["arrived","remaining"]:return false
		var seen:Dictionary=viewer.snapshot.get("players",{})
		for id in seen:
			var entry:Dictionary=seen[id]
			if entry.has(MS.KEY) or entry.has(MS.VIEW_KEY) or entry.has(World.MADOU_DELIVERY_KEY):return false
	return true

func run()->void:
	var t_early:=stamp(1,31,600.0) # autumn day index 31, 10:00: Madou not yet open
	var t_open:=stamp(1,35,480.0) # day 35, 08:00: Madou open and the moon supper open
	var t_y2_early:=stamp(2,3,600.0) # next year, long before the orchard opens
	var t_y2_open:=stamp(2,35,480.0)
	var ripe1:Array[int]=MS.ripe(1)
	var ripe2:Array[int]=MS.ripe(2)
	var stall:Vector2i=VENUE.SITES.stall
	var ferry:Vector2i=World.TRANSIT.points(World.REGIONS.HOME).ferry.cell
	# ---- Contract ----
	if not check(MS.ACTION=="madou_supply" and MS.KEY=="madou_supply" and MS.VIEW_KEY=="own_madou_supply" and World.MADOU_DELIVERY_KEY=="madou_supply_delivery" and ORCH.REGION=="madou" and MS.TRAVEL_MINUTES==90 and MOON.ACTION=="moon_supper","Contract: World.MADOU/.MADOU_SUPPLY/.MADOU_DELIVERY_KEY keys"):return
	if not check("madou" in World.TRANSIT.points("beimen").bus.links and World.TRANSIT.point_at("madou",ORCH.STATION)!="" and "beimen" in World.TRANSIT.points("madou")[World.TRANSIT.point_at("madou",ORCH.STATION)].links,"Contract: the Beimen bus links to Madou and back"):return
	if not check(MS.calendar(t_early).phase=="upcoming" and MS.calendar(t_open).phase=="open" and MS.calendar(t_y2_early).phase=="upcoming" and int(MS.calendar(t_y2_early).year)==2 and MS.calendar(t_y2_open).phase=="open" and MOON.calendar(t_open).phase=="open" and MOON.calendar(t_y2_open).phase=="open" and int(MOON.calendar(t_y2_open).year)==2,"Contract: Madou and the moon supper are both open on day 35 of years 1 and 2; day 31 is not"):return
	if not check(ripe1!=ripe2 and ripe1[0]!=ripe2[0],"Contract: year 2 has a different ripe answer in the first row"):return
	var spread:=true
	var tags:=["tree_a","tree_b","tree_c","pack","dock"]
	for i in tags.size():
		if ORCH.blocked(site_pos(tags[i])):spread=false
		for j in range(i+1,tags.size()):
			if site_pos(tags[i]).distance_to(site_pos(tags[j]))<=ORCH.REACH:spread=false
	if not check(spread,"Fixture poses: every work site is walkable and reaches only itself"):return
	# ---- Fixture ----
	var fixture:=World.new()
	fixture.save_path=path
	fixture.state.picnic=true
	fixture.state.time=t_early
	fixture.state.community={"table":COMM.cell_key(COMM.CANDIDATES[0])}
	for token in [TA,TB,TC,TD]:fixture.add_player(token,"麻豆客")
	FIXTURE.seed_salt_access(fixture,[TA,TB,TC,TD])
	var alpha_book:Dictionary=fixture.state.players[TA]
	alpha_book.region="beimen"
	for stop in ["tianwei","beimen"]:alpha_book.travel_book.visited[stop]=true
	alpha_book.x=float(FIXTURE.BUS.x)+0.5
	alpha_book.y=float(FIXTURE.BUS.y)+0.5
	for token in [TB,TC]:
		var person:Dictionary=fixture.state.players[token]
		person.region=ORCH.REGION
		for stop in ["yingge","tianwei","beimen",ORCH.REGION]:person.travel_book.visited[stop]=true
		person.x=ORCH.ARRIVAL.x
		person.y=ORCH.ARRIVAL.y
	var bare:=World.new()
	bare.add_player("madou-supply-bare","路人")
	if not check(World.SALT_PAN.route_open(fixture.state,TA) and World.SALT_PAN.route_open(fixture.state,TB) and World.SALT_PAN.route_open(fixture.state,TC) and World.SALT_PAN.route_open(fixture.state,TD) and not World.SALT_PAN.route_open(bare.state,"madou-supply-bare"),"Fixture: all four hold the salt letter; a fresh player does not"):return
	if not check(COMM.valid(fixture.state) and World.TRANSIT.valid(fixture.state.players[TA].travel_book) and fixture.save(),"Save a picnic world with the moon table, Alpha at Beimen, Beta+Gamma at Madou, Delta home"):return
	var seeded:=World.new()
	if not check(seeded.load_world(path) and seeded.state.players.size()==4 and seeded.state.players[TA].region=="beimen" and seeded.state.players[TB].region==ORCH.REGION and seeded.state.players[TD].region==World.REGIONS.HOME and absf(float(seeded.state.time)-t_early)<1.0 and not seeded.state.has(MS.KEY),"Fixture loads: no shipment yet, clock at day 31 10:00"):return
	var port:=free_port()
	if not check(port>0,"Allocate a loopback port"):return
	var host:=make_session("MadouHost","madou-host")
	if not check(host.host(port,"麻豆",path,ROOM,"127.0.0.1",true,"websocket")==OK and host.world.save_path==path,"Start the dedicated WS room on the fixture"):return
	table=COMM.table_cell(host.world.state)
	if not check(table!=COMM.NO_CELL,"The community table exists"):return
	var address:="ws://127.0.0.1:%d"%port
	var alpha:=make_session("Alpha",TA)
	var beta:=make_session("Beta",TB)
	var gamma:=make_session("Gamma",TC)
	var delta:=make_session("Delta",TD)
	var everyone:=[alpha,beta,gamma,delta]
	var tokens:=[TA,TB,TC,TD]
	for session in everyone:
		receipts[session]={}
		session.action_completed.connect(func(sequence:int,_action:String,result:Dictionary):receipts[session][sequence]=result)
	if not check(alpha.join(address,port,"麻豆客",ROOM)==OK and beta.join(address,port,"麻豆客",ROOM)==OK and gamma.join(address,port,"麻豆客",ROOM)==OK and delta.join(address,port,"麻豆客",ROOM)==OK,"Join four isolated clients"):return
	if not check(await wait_for(func():return not alpha.own_id.is_empty() and not beta.own_id.is_empty() and not gamma.own_id.is_empty() and not delta.own_id.is_empty() and region_of(alpha)=="beimen" and region_of(beta)==ORCH.REGION and region_of(gamma)==ORCH.REGION and region_of(delta)==World.REGIONS.HOME and not mview(beta).is_empty() and not mview(gamma).is_empty()),"Alpha is at Beimen, Beta+Gamma in Madou with a farm view, Delta at home"):return
	var players:Dictionary=host.world.state.players
	var want_keys:Array=MS.VIEW_KEYS.duplicate()
	want_keys.sort()
	var first_keys:Array=mview(beta).keys()
	first_keys.sort()
	if not check(first_keys==want_keys and mview(beta).phase=="upcoming" and int(mview(beta).year)==1 and same(mview(beta).picked,[]) and mview(beta).packed==false and mview(beta).dispatched==false and mview(beta).arrived==false,"Beta's fresh view: documented keys, upcoming, nothing picked or sent"):return
	if not check(mview(alpha).is_empty() and mview(delta).is_empty() and delivery(delta).is_empty(),"Beimen and home clients get no farm view and no delivery status yet"):return
	# ---- Before the window: nothing works, from any region ----
	var untouched:=supply_json(host)
	var early:Dictionary=await work(host,beta,TB,"tree_a","pick:%d"%ripe1[0])
	var from_beimen:Dictionary=await send(alpha,MS.ACTION,ORCH.SITES.tree_a,"pick:%d"%ripe1[0])
	var from_home:Dictionary=await send(delta,MS.ACTION,ORCH.SITES.tree_a,"pick:%d"%ripe1[0])
	if not check(early.get("ok")==false and from_beimen.get("ok")==false and from_home.get("ok")==false and supply_json(host)==untouched,"Refused: pick before the orchard opens, and from Beimen or home (%s)"%early.get("message","")):return
	# ---- Delta cannot shortcut to a stop never visited ----
	place(host,TD,Vector2(ferry)+Vector2(0.5,0.5))
	var delta_before:=journey_state(players[TD])
	var shortcut:Dictionary=await hop(delta,ferry,ORCH.REGION)
	if not check(shortcut.get("ok")==false and journey_state(players[TD])==delta_before and region_of(delta)==World.REGIONS.HOME,"Refused: unvisited home -> madou leaves Delta untouched"):return
	# ---- Alpha rides Beimen -> Madou for real ----
	if not await ride(host,alpha,TA,Vector2(FIXTURE.BUS)+Vector2(0.5,0.5),FIXTURE.BUS,ORCH.REGION):return
	if not check(players[TA].travel_book.visited.has(ORCH.REGION) and await wait_for(func():return not mview(alpha).is_empty()),"Alpha's travel book gains madou and Alpha gets the farm view"):return
	# ---- Open at day 35 ----
	if not check(await sync_to(host,t_open,everyone),"Clock to day 35 08:00 for every client"):return
	if not check(await wait_for(func():return mview(alpha).get("phase","")=="open" and mview(beta).get("phase","")=="open" and mview(gamma).get("phase","")=="open"),"Every farm view is in the open phase"):return
	if not check(same(mview(beta).ripe,ripe1) and same(mview(beta).picked,[]),"Open view shows year 1 ripe candidates and no picks"):return
	# Malformed extras and wrong poses leave the record untouched.
	var open_json:=supply_json(host)
	var bad_cases:Array=[["pick:6","tree_a"],["pick:x","tree_a"],["pick","tree_a"],["harvest","tree_a"],["pack:now","pack"],["dispatch:now","dock"]]
	for entry in bad_cases:
		var bad:Dictionary=await work(host,beta,TB,entry[1],entry[0])
		if not check(bad.get("ok")==false and supply_json(host)==open_json,"Refused: extra '%s' leaves the record untouched"%entry[0]):return
	place(host,TA,site_pos("tree_b"))
	var far_pick:Dictionary=await send(alpha,MS.ACTION,ORCH.SITES.tree_a,"pick:%d"%ripe1[0])
	place(host,TA,site_pos("tree_a"))
	var other_cell:Dictionary=await send(alpha,MS.ACTION,ORCH.SITES.tree_b,"pick:%d"%ripe1[0])
	var wrong_row:Dictionary=await work(host,alpha,TA,"tree_b","pick:%d"%ripe1[0])
	if not check(far_pick.get("ok")==false and other_cell.get("ok")==false and wrong_row.get("ok")==false and supply_json(host)==open_json,"Refused: pick from the wrong pose, wrong cell or another row's tree group"):return
	# ---- A wrong answer is refused and spends nothing ----
	var wrong0:int=ripe1[0]^1
	var unripe:Dictionary=await work(host,beta,TB,"tree_a","pick:%d"%wrong0)
	if not check(unripe.get("ok")==false and supply_json(host)==open_json and same(mview(beta).picked,[]),"Refused: the unripe fruit %d in row 1 (%s); nothing is spent"%[wrong0,unripe.get("message","")]):return
	var pick_a:Dictionary=await work(host,alpha,TA,"tree_a","pick:%d"%ripe1[0])
	if not check(pick_a.get("ok")==true and same(supply_record(host).get("picked"),[ripe1[0]]),"Alpha still picks the ripe fruit in row 1 after the refusal (%s)"%pick_a.get("message","")):return
	var pick_b:Dictionary=await work(host,beta,TB,"tree_b","pick:%d"%ripe1[1])
	if not check(pick_b.get("ok")==true and same(supply_record(host).get("picked"),[ripe1[0],ripe1[1]]),"Beta picks the ripe fruit in row 2 (%s)"%pick_b.get("message","")):return
	# ---- Duplicates and early pack/dispatch ----
	var two_json:=supply_json(host)
	var dup_same:Dictionary=await work(host,beta,TB,"tree_a","pick:%d"%ripe1[0])
	var dup_other:Dictionary=await work(host,alpha,TA,"tree_b","pick:%d"%ripe1[1])
	var dup_wrong:Dictionary=await work(host,beta,TB,"tree_a","pick:%d"%wrong0)
	var pack_early:Dictionary=await work(host,beta,TB,"pack","pack")
	var send_early:Dictionary=await work(host,alpha,TA,"dock","dispatch")
	if not check(dup_same.get("ok")==false and dup_other.get("ok")==false and dup_wrong.get("ok")==false and pack_early.get("ok")==false and send_early.get("ok")==false and supply_json(host)==two_json,"Refused: duplicate picks (either player), a row that is full, pack at 2/3 and dispatch before pack"):return
	var pick_c:Dictionary=await work(host,alpha,TA,"tree_c","pick:%d"%ripe1[2])
	if not check(pick_c.get("ok")==true and same(supply_record(host).get("picked"),ripe1),"Alpha picks the third row; all three ripe fruit are in the crate (%s)"%pick_c.get("message","")):return
	if not check(await wait_for(func():return same(mview(gamma).get("picked",[]),ripe1) and mview(gamma).get("packed",true)==false),"The spectator in Madou sees the shared picks"):return
	# ---- Different players pack and dispatch ----
	var picked_json:=supply_json(host)
	place(host,TB,site_pos("pack"))
	var pack_far:Dictionary=await send(beta,MS.ACTION,ORCH.SITES.dock,"pack")
	var dispatch_early:Dictionary=await work(host,beta,TB,"dock","dispatch")
	if not check(pack_far.get("ok")==false and dispatch_early.get("ok")==false and supply_json(host)==picked_json,"Refused: pack at the dock cell and dispatch before the crate is packed"):return
	var packed:Dictionary=await work(host,beta,TB,"pack","pack")
	if not check(packed.get("ok")==true and supply_record(host).has("packed") and not supply_record(host).has("dispatched"),"Beta packs the crate (%s)"%packed.get("message","")):return
	var pack_json:=supply_json(host)
	var repack:Dictionary=await work(host,alpha,TA,"pack","pack")
	var late_pick:Dictionary=await work(host,alpha,TA,"tree_a","pick:%d"%ripe1[0])
	place(host,TA,site_pos("pack"))
	var dispatch_far:Dictionary=await send(alpha,MS.ACTION,ORCH.SITES.dock,"dispatch")
	if not check(repack.get("ok")==false and late_pick.get("ok")==false and dispatch_far.get("ok")==false and supply_json(host)==pack_json,"Refused: a second pack, a pick after packing, and a dispatch from the pack shed"):return
	var sent:Dictionary=await work(host,alpha,TA,"dock","dispatch")
	if not check(sent.get("ok")==true and supply_record(host).has("dispatched") and MS.valid(supply_record(host),float(host.world.state.time)),"Alpha dispatches the crate Beta packed (%s)"%sent.get("message","")):return
	var record:=supply_record(host)
	var sent_at:int=int(record.dispatched)
	var arrive_at:=float(sent_at+MS.TRAVEL_MINUTES)
	if not check(int(record.packed)<=sent_at and int(record.year)==1 and same(record.picked,ripe1) and record.keys().size()==4,"The record holds year, picks, pack and dispatch stamps and nothing else"):return
	var sent_json:=supply_json(host)
	var resend:Dictionary=await work(host,beta,TB,"dock","dispatch")
	if not check(resend.get("ok")==false and supply_json(host)==sent_json,"Refused: a second dispatch"):return
	if not check(await wait_for(func():return mview(gamma).get("dispatched",false)==true and mview(gamma).get("arrived",true)==false and int(mview(gamma).get("remaining",0))>0 and int(mview(gamma).get("remaining",0))<=MS.TRAVEL_MINUTES and delivery(delta).has("remaining")),"Madou views show the crate in transit; the home client gets the delivery status"):return
	var home_status:=delivery(delta)
	if not check(home_status.arrived==false and int(home_status.remaining)>0 and int(home_status.remaining)<=MS.TRAVEL_MINUTES and not delta.snapshot.has(MS.VIEW_KEY),"Home status is only {arrived, remaining}; no farm view at home"):return
	var stray:Dictionary=await send(delta,MS.ACTION,ORCH.SITES.dock,"dispatch")
	if not check(stray.get("ok")==false and supply_json(host)==sent_json,"Refused: Delta at home cannot touch the shipment (%s)"%stray.get("message","")):return
	# ---- Alpha and Beta ride home; the ordinary moon supper is unaffected ----
	if not await ride(host,alpha,TA,ORCH.ARRIVAL,ORCH.STATION,World.REGIONS.HOME):return
	if not await ride(host,beta,TB,ORCH.ARRIVAL,ORCH.STATION,World.REGIONS.HOME):return
	if not check(await wait_for(func():return not moon_own(alpha).is_empty() and not moon_own(beta).is_empty() and not moon_own(delta).is_empty() and delivery(alpha).get("arrived",true)==false),"Alpha, Beta and Delta have a moon supper view; the crate is still on the road"):return
	if not check(moon_own(alpha).calendar.phase=="open" and moon_own(alpha).joined==false and moon_own(beta).joined==false,"Home views: the supper is open and nobody has joined"):return
	# Delta, who never touched Madou, joins and picks with the ordinary verbs.
	var wrong_pick:Dictionary=await moon(host,delta,TD,"pick:green")
	var d_join:Dictionary=await moon(host,delta,TD,"join")
	var d_pick:Dictionary=await moon(host,delta,TD,"pick:yellow")
	if not check(wrong_pick.get("ok")==false and d_join.get("ok")==true and d_pick.get("ok")==true,"Delta: a pick before joining is refused, then ordinary join and pick:yellow work"):return
	if not check(await wait_for(func():return moon_own(delta).get("joined",false)==true and moon_own(delta).get("picked",false)==true),"Delta's own view shows joined and picked"):return
	# ---- orchard before arrival is refused everywhere ----
	var moon_before:=moon_json(host)
	var early_stall:Dictionary=await moon(host,alpha,TA,"orchard",stall)
	var early_table:Dictionary=await moon(host,alpha,TA,"orchard")
	var early_delta:Dictionary=await moon(host,delta,TD,"orchard",stall)
	if not check(early_stall.get("ok")==false and early_table.get("ok")==false and early_delta.get("ok")==false and moon_json(host)==moon_before,"Refused: orchard before arrival at the stall, the table, and for Delta (%s)"%early_stall.get("message","")):return
	if not check(not moon_view_has(host,TA),"Alpha is neither joined nor picked after the refusals"):return
	if not check(await sync_to(host,float(sent_at)+60.0,everyone),"Clock 60 game minutes after dispatch for every client"):return
	if not check(await wait_for(func():return delivery(alpha).get("arrived",true)==false and int(delivery(alpha).get("remaining",0))>0),"Alpha's home status: still in transit"):return
	var mid_stall:Dictionary=await moon(host,alpha,TA,"orchard",stall)
	if not check(mid_stall.get("ok")==false and moon_json(host)==moon_before,"Refused: orchard 60 minutes after dispatch"):return
	# ---- Arrival: orchard brings join + picked at the live stall ----
	if not check(await sync_to(host,arrive_at+5.0,everyone),"Clock 95 game minutes after dispatch for every client"):return
	if not check(await wait_for(func():return delivery(alpha).get("arrived",false)==true and delivery(delta).get("arrived",false)==true and mview(gamma).get("arrived",false)==true),"Home and Madou clients see the crate has arrived"):return
	if not check(delivery(alpha).arrived==true and int(delivery(alpha).remaining)==0 and VENUE.site_open(live_home(host),"stall"),"Arrival: remaining 0 and the moon stall is live"):return
	var a_orchard:Dictionary=await moon(host,alpha,TA,"orchard",stall)
	if not check(a_orchard.get("ok")==true and host.world.moon_supper_view(TA).joined==true and host.world.moon_supper_view(TA).picked==true and host.world.moon_supper_view(TA).plated==false,"Alpha's orchard at the stall joins and picks (%s)"%a_orchard.get("message","")):return
	if not check(await wait_for(func():return moon_own(alpha).get("joined",false)==true and moon_own(alpha).get("picked",false)==true),"Alpha's own view shows joined and picked"):return
	var after_orchard:=moon_json(host)
	var again:Dictionary=await moon(host,alpha,TA,"orchard",stall)
	if not check(again.get("ok")==false and moon_json(host)==after_orchard,"Refused: a second orchard pick"):return
	# ---- The table is the fallback only when the stall is unavailable ----
	var live_refused:Dictionary=await moon(host,beta,TB,"orchard")
	if not check(live_refused.get("ok")==false and moon_json(host)==after_orchard and not moon_view_has(host,TB),"Refused: orchard at the table while the stall is live (%s)"%live_refused.get("message","")):return
	host.world.switch_region(World.REGIONS.HOME)
	var stall_key:=World.key(stall)
	var blocker:Dictionary={"type":"bench","owner":TB}
	host.world.state.objects[stall_key]=blocker.duplicate(true)
	if not check(not VENUE.site_open(host.world.state,"stall"),"Fixture: a bench makes the moon stall unavailable"):return
	var blocked_stall:Dictionary=await moon(host,beta,TB,"orchard",stall)
	var b_orchard:Dictionary=await moon(host,beta,TB,"orchard")
	host.world.switch_region(World.REGIONS.HOME)
	var kept:bool=host.world.state.objects.get(stall_key)==blocker
	host.world.state.objects.erase(stall_key)
	if not check(blocked_stall.get("ok")==false and b_orchard.get("ok")==true and kept and host.world.moon_supper_view(TB).joined==true and host.world.moon_supper_view(TB).picked==true,"With the stall blocked, Beta's orchard works at the table only (%s); the bench stays"%b_orchard.get("message","")):return
	if not check(VENUE.site_open(host.world.state,"stall"),"The bench is removed; the stall is live again"):return
	stall_block="beta used the table while a bench blocked the stall"
	# ---- Standard finish: plate, gift, finish, claim ----
	if not await supper_close(host,alpha,TA,"milu",true):return
	if not await supper_close(host,beta,TB,"aru",true):return
	if not await supper_close(host,delta,TD,"xiaoli",true):return
	if not check(await wait_for(func():return int(moon_own(alpha).get("table_count",0))==3 and moon_own(alpha).get("claimed",false)==true and moon_own(beta).get("claimed",false)==true and moon_own(delta).get("claimed",false)==true),"Three plates on the table; Alpha, Beta and Delta each hold a claimed keepsake"):return
	if not check(platters(host,TA)==1 and platters(host,TB)==1 and platters(host,TD)==1 and platters(host,TC)==0,"Exactly one platter each for the three diners; Gamma holds none"):return
	if not check(privacy_ok(everyone,tokens),"Year 1: no raw record, no token, only sanitized home status"):return
	# ---- Save round trip after arrival ----
	var saved:=reload(host)
	if not check(saved!=null and saved.state.players.size()==4,"Host saves and the file reloads with four players"):return
	var saved_now:=float(saved.state.time)
	if not check(MS.valid(saved.state.get(MS.KEY,{}),saved_now) and saved.state.get(MS.KEY,{})==JSON.parse_string(sent_json) and MS.view(saved.state.get(MS.KEY,{}),saved_now).arrived==true and MOON.valid(saved.state.get(MOON.KEY,{})) and int(saved.state.players[TA].inventory.get(MOON.KEEPSAKE,0))==1,"Reload keeps the arrived year-1 crate, the moon record and Alpha's platter"):return
	# ---- Year 2: the old shipment is unusable, new choices are needed ----
	if not check(await sync_to(host,t_y2_early,everyone),"Clock to year 2 day 3 for every client"):return
	if not check(await wait_for(func():return int(mview(gamma).get("year",-1))==2 and mview(gamma).get("phase","")=="upcoming" and not delta.snapshot.has(World.MADOU_DELIVERY_KEY) and not alpha.snapshot.has(World.MADOU_DELIVERY_KEY)),"Year 2: Madou is upcoming and no home client still shows last year's crate"):return
	var view2:=mview(gamma)
	if not check(same(view2.picked,[]) and view2.packed==false and view2.dispatched==false and view2.arrived==false and int(view2.remaining)==0,"Year 2: the view starts fresh (nothing carried over)"):return
	if not check(await sync_to(host,t_y2_open,everyone),"Clock to year 2 day 35 08:00 for every client"):return
	if not check(await wait_for(func():return mview(gamma).get("phase","")=="open" and same(mview(gamma).get("ripe",[]),ripe2)),"Year 2: Madou is open with the new ripe candidates"):return
	var stale_json:=supply_json(host)
	if not check(MS.valid(supply_record(host),float(host.world.state.time)) and int(supply_record(host).year)==1,"Year 2: the host still keeps the old record, valid and ignored"):return
	var stale_moon:=moon_json(host)
	var old_use:Dictionary=await moon(host,alpha,TA,"orchard",stall)
	if not check(old_use.get("ok")==false and moon_json(host)==stale_moon,"Refused: year 2 orchard cannot use year 1's arrived crate (%s)"%old_use.get("message","")):return
	# Ordinary join and pick:yellow still work for Delta in the new year.
	var d2_join:Dictionary=await moon(host,delta,TD,"join",stall)
	var d2_pick:Dictionary=await moon(host,delta,TD,"pick:yellow",stall)
	if not check(d2_join.get("ok")==true and d2_pick.get("ok")==true and await wait_for(func():return moon_own(delta).get("joined",false)==true and moon_own(delta).get("picked",false)==true and int(moon_own(delta).calendar.year)==2),"Year 2: Delta joins and picks yellow at the live stall with no shipment"):return
	# Last year's pack and dispatch cannot be reused either.
	var reuse_pack:Dictionary=await work(host,gamma,TC,"pack","pack")
	var reuse_send:Dictionary=await work(host,gamma,TC,"dock","dispatch")
	if not check(reuse_pack.get("ok")==false and reuse_send.get("ok")==false and supply_json(host)==stale_json,"Refused: year 2 cannot pack or dispatch with year 1's crate"):return
	# New choices: last year's answer for row 1 is wrong now; the new one is right.
	var old_answer:Dictionary=await work(host,gamma,TC,"tree_a","pick:%d"%ripe1[0])
	if not check(old_answer.get("ok")==false and supply_json(host)==stale_json,"Refused: year 1's ripe fruit %d is not ripe in year 2 (%s)"%[ripe1[0],old_answer.get("message","")]):return
	var new0:Dictionary=await work(host,gamma,TC,"tree_a","pick:%d"%ripe2[0])
	if not check(new0.get("ok")==true and int(supply_record(host).year)==2 and same(supply_record(host).get("picked"),[ripe2[0]]) and not supply_record(host).has("packed"),"Year 2: Gamma's new pick restarts the record in year 2 (%s)"%new0.get("message","")):return
	# Beta rides back to Madou with the shortcut for a visited stop and finishes the picks.
	if not await ride(host,beta,TB,Vector2(ferry)+Vector2(0.5,0.5),ferry,ORCH.REGION):return
	for row in [1,2]:
		var next_pick:Dictionary=await work(host,beta,TB,row_site(ripe2[row]),"pick:%d"%ripe2[row])
		if not check(next_pick.get("ok")==true,"Year 2: Beta picks row %d (%s)"%[row+1,next_pick.get("message","")]):return
	if not check(same(supply_record(host).get("picked"),ripe2) and await wait_for(func():return same(mview(beta).get("picked",[]),ripe2)),"Year 2: all three new picks are in the crate"):return
	var pack2:Dictionary=await work(host,gamma,TC,"pack","pack")
	var send2:Dictionary=await work(host,beta,TB,"dock","dispatch")
	if not check(pack2.get("ok")==true and send2.get("ok")==true and int(supply_record(host).year)==2 and MS.valid(supply_record(host),float(host.world.state.time)),"Year 2: Gamma packs and Beta dispatches (%s)"%send2.get("message","")):return
	var sent2:int=int(supply_record(host).dispatched)
	if not check(sent2>sent_at and int(supply_record(host).packed)<=sent2,"Year 2: the new stamps are newer than year 1's"):return
	if not check(await wait_for(func():return delivery(alpha).get("arrived",true)==false and int(delivery(alpha).get("remaining",0))>0 and mview(gamma).get("dispatched",false)==true),"Year 2: home shows the new crate in transit"):return
	var transit_json:=supply_json(host)
	var moon_y2:=moon_json(host)
	var early2:Dictionary=await moon(host,alpha,TA,"orchard",stall)
	if not check(early2.get("ok")==false and moon_json(host)==moon_y2,"Refused: year 2 orchard while the new crate is in transit (%s)"%early2.get("message","")):return
	# ---- Save round trip while in transit ----
	var mid:=reload(host)
	if not check(mid!=null and mid.state.players.size()==4,"Host saves mid-transit and the file reloads"):return
	var mid_now:=float(mid.state.time)
	var mid_view:=MS.view(mid.state.get(MS.KEY,{}),mid_now)
	if not check(MS.valid(mid.state.get(MS.KEY,{}),mid_now) and mid.state.get(MS.KEY,{})==JSON.parse_string(transit_json) and int(mid.state.get(MS.KEY,{}).year)==2 and mid_view.dispatched==true and mid_view.arrived==false and int(mid_view.remaining)>0,"Mid-transit reload: a valid year-2 record, dispatched, not arrived"):return
	# Gamma rides home during the transit; the crate keeps travelling.
	if not await ride(host,gamma,TC,ORCH.ARRIVAL,ORCH.STATION,World.REGIONS.HOME):return
	if not check(await wait_for(func():return not moon_own(gamma).is_empty() and delivery(gamma).get("arrived",true)==false),"Gamma is home and sees the crate still on the road"):return
	if not check(await sync_to(host,float(sent2)+float(MS.TRAVEL_MINUTES)+5.0,everyone),"Clock past the year-2 arrival for every client"):return
	if not check(await wait_for(func():return delivery(gamma).get("arrived",false)==true and delivery(alpha).get("arrived",false)==true and mview(beta).get("arrived",false)==true),"Year 2: the crate arrives for home and Madou clients"):return
	var landed:=reload(host)
	if not check(landed!=null and landed.state.players.size()==4,"Host saves after arrival and the file reloads"):return
	var landed_now:=float(landed.state.time)
	var landed_view:=MS.view(landed.state.get(MS.KEY,{}),landed_now)
	if not check(MS.valid(landed.state.get(MS.KEY,{}),landed_now) and landed.state.get(MS.KEY,{})==JSON.parse_string(transit_json) and landed_view.arrived==true and int(landed_view.remaining)==0 and same(landed_view.picked,ripe2) and int(landed_view.year)==2,"Post-arrival reload: the same year-2 record, arrived"):return
	# ---- Year 2 orchard + standard finish ----
	var g_orchard:Dictionary=await moon(host,gamma,TC,"orchard",stall)
	if not check(g_orchard.get("ok")==true and host.world.moon_supper_view(TC).joined==true and host.world.moon_supper_view(TC).picked==true,"Year 2: Gamma's orchard at the stall joins and picks (%s)"%g_orchard.get("message","")):return
	if not await supper_close(host,gamma,TC,"milu",true):return
	var a2_orchard:Dictionary=await moon(host,alpha,TA,"orchard",stall)
	if not check(a2_orchard.get("ok")==true and host.world.moon_supper_view(TA).picked==true and host.world.moon_supper_view(TA).claimed==true,"Year 2: Alpha's orchard works again; the lifetime claim is kept (%s)"%a2_orchard.get("message","")):return
	if not await supper_close(host,alpha,TA,"aru",false):return
	if not check(platters(host,TA)==1 and platters(host,TC)==1 and platters(host,TB)==1 and platters(host,TD)==1,"Year 2: Alpha's platter count stays 1, Gamma earns one"):return
	if not check(privacy_ok(everyone,tokens),"Year 2: no raw record, no token, only sanitized home status"):return
	# ---- Final round trip ----
	var final:=reload(host)
	if not check(final!=null and final.state.players.size()==4,"Final save reloads with four players"):return
	var final_now:=float(final.state.time)
	if not check(MS.valid(final.state.get(MS.KEY,{}),final_now) and final.state.get(MS.KEY,{})==JSON.parse_string(transit_json) and MOON.valid(final.state.get(MOON.KEY,{})) and int(final.state.players[TC].inventory.get(MOON.KEEPSAKE,0))==1 and int(final.state.players[TA].inventory.get(MOON.KEEPSAKE,0))==1,"Final reload: the year-2 crate and moon record are valid; platters persist"):return
	finish(0)

## Moon-supper view says joined or picked (host side).
func moon_view_has(host:Session,token:String)->bool:
	var view:Dictionary=host.world.moon_supper_view(token)
	return view.joined==true or view.picked==true

## The host's home-layer state, for the stall availability check.
func live_home(host:Session)->Dictionary:
	host.world.switch_region(World.REGIONS.HOME)
	return host.world.state
