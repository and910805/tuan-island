extends "res://tests/test_pingxi_wish_night_session.gd"
## 新港・陶彩日的伺服器整合：真實 loopback WS 專服（同機）+ 兩個隔離 client Session（Alpha、Beta 各自送出不同彩磚）。
##
## DISCLOSURE (preseeded fixtures, not played through): picnic=true. Both players are created with World.add_player, given the
## salt-letter chain through test_dongshi_harbor_session.seed_salt_access, and written into region "dongshi" on the harbor bus
## stop with travel_book.visited={home,tianwei,beimen,dongshi}. They RIDE to Xingang and back with the real "transit" action.
## Clock: year index 0 (zero-based), spring 3 10:00; advanced to 17:00 by writing host.world.state.time (forward only).
## Host-side shortcuts: players are posed by writing x/y on the host. The replay day is not covered.
## The fixture save is the per-process user:// temp file removed in finish(); no player save is read or written.
const TD=World.XINGANG_TILE_DAY
const XG=World.XINGANG
const FIXTURE=preload("res://tests/test_dongshi_harbor_session.gd")
const HB=preload("res://scripts/dongshi_harbor.gd")
const TA:="xingang-tile-alpha-5t2p"
const TB:="xingang-tile-beta-9d6k"
const KEYS:=["can_claim","can_submit","claimed","focus","gallery","minute","own_tile","palettes","patterns","phase","watching","year"]

func finish(code:int)->void:
	for index in range(sessions.size()-1,-1,-1):
		if not sessions[index].shutting_down:sessions[index].shutdown()
	for suffix in ["",".bak",".tmp",".bak.staged"]:
		if FileAccess.file_exists(path+suffix):DirAccess.remove_absolute(path+suffix)
	print("XINGANG_TILE_DAY_SESSION checks=%d exit=%d"%[checks,code])
	quit(code)

func own(s:Session)->Dictionary:
	var raw:Variant=s.snapshot.get(TD.VIEW_KEY,{})
	return raw if raw is Dictionary else {}

func pub(s:Session)->Dictionary:
	var raw:Variant=s.snapshot.get(TD.PUBLIC_KEY,{})
	return raw if raw is Dictionary else {}

func same(a:Variant,b:Variant)->bool:
	return JSON.stringify(a)==JSON.stringify(b)

func raw_json(host:Session)->String:
	return JSON.stringify(host.world.state.get(TD.KEY,{}))

func design(host:Session,token:String)->String:
	return str(host.world.state.players[token].get(World.XINGANG_PLAQUE.FIELD,""))

func plaques(host:Session,token:String)->int:
	return int(host.world.state.players[token].inventory.get(TD.REWARD,0))

func all_at(viewers:Array,t:float)->bool:
	for v in viewers:
		if snap_time(v)<t:return false
	return true

func work(host:Session,who:Session,token:String,site:String,extra:String)->Dictionary:
	at_site(host,token,XG.SITES[site])
	return await act(who,TD.ACTION,XG.SITES[site],extra)

## No raw record, no token, no identity; only sanitized projections reach clients in Xingang.
func privacy_ok(viewers:Array,tokens:Array)->bool:
	var want:Array=KEYS.duplicate()
	want.sort()
	for v in viewers:
		var snap:Dictionary=v.snapshot.duplicate()
		if not snap.get("own_festival_access",{}).get(TD.KEY,false) is bool:return false
		snap.erase("own_festival_access")
		if has_key(snap,TD.KEY):return false
		var text:String=JSON.stringify(v.snapshot)
		for token in tokens:
			if text.contains(token):return false
		if region_of(v)==XG.REGION:
			var a:Array=own(v).keys();a.sort()
			var b:Array=pub(v).keys();b.sort()
			if a!=want or b!=want or not pub(v).own_tile.is_empty() or pub(v).can_claim or pub(v).can_submit or pub(v).claimed:return false
		elif v.snapshot.has(TD.VIEW_KEY) or v.snapshot.has(TD.PUBLIC_KEY):return false
	return true

func ride(who:Session,from_cell:Vector2i,to:String,label:String)->bool:
	var reply:Dictionary=await hop(who,from_cell,to)
	return check(reply.get("ok")==true and await wait_for(func():return region_of(who)==to),"%s rides to %s (%s)"%[label,to,reply.get("message","")])

func run()->void:
	var t_morning:=stamp(1,TD.OPEN_FIRST,600.0)
	var t_show:=stamp(1,TD.OPEN_FIRST,float(TD.SHOW_MINUTE))
	if not check(TD.ACTION=="xingang_tile_day" and TD.VIEW_KEY=="own_xingang_tile_day" and TD.PUBLIC_KEY=="xingang_tile_day_public" and World.XINGANG_PLAQUE.FIELD=="xingang_plaque_design" and TD.calendar(t_morning).phase=="open" and int(TD.calendar(t_morning).year)==0,"Contract: World.XINGANG_TILE_DAY keys, zero-based year 0, open at 10:00"):return
	var fixture:=World.new()
	fixture.save_path=path
	fixture.state.picnic=true
	fixture.state.time=t_morning
	for token in [TA,TB]:fixture.add_player(token,"新港客")
	FIXTURE.seed_salt_access(fixture,[TA,TB])
	for token in [TA,TB]:
		var person:Dictionary=fixture.state.players[token]
		person.region=HB.REGION
		for stop in ["tianwei","beimen",HB.REGION]:person.travel_book.visited[stop]=true
		person.x=float(HB.STATION.x)+0.5
		person.y=float(HB.STATION.y)+0.5
	if not check(World.SALT_PAN.route_open(fixture.state,TA) and World.SALT_PAN.route_open(fixture.state,TB) and fixture.save(),"Fixture: both players hold the salt letter; picnic world saved at day 1 10:00"):return
	var port:=free_port()
	var host:=make_session("XingangHost","xingang-host")
	if not check(port>0 and host.host(port,"新港",path,ROOM,"127.0.0.1",true,"websocket")==OK,"Start the dedicated WS room on the fixture"):return
	var alpha:=make_session("Alpha",TA)
	var beta:=make_session("Beta",TB)
	var everyone:=[alpha,beta]
	var tokens:=[TA,TB]
	var address:="ws://127.0.0.1:%d"%port
	if not check(alpha.join(address,port,"新港客",ROOM)==OK and beta.join(address,port,"新港客",ROOM)==OK,"Join two isolated clients"):return
	if not check(await wait_for(func():return region_of(alpha)==HB.REGION and region_of(beta)==HB.REGION and not alpha.own_id.is_empty() and not beta.own_id.is_empty()),"Both clients start in dongshi with no tile view"):return
	if not check(not alpha.snapshot.has(TD.VIEW_KEY) and not beta.snapshot.has(TD.PUBLIC_KEY),"Dongshi snapshots carry no tile view or board"):return
	for pair in [[alpha,TA],[beta,TB]]:
		place(host,pair[1],Vector2(HB.STATION)+Vector2(0.5,0.5))
		if not await ride(pair[0],HB.STATION,XG.REGION,pair[1]):return
	if not check(await wait_for(func():return not own(alpha).is_empty() and not pub(beta).is_empty()) and host.world.state.players[TA].travel_book.visited.has(XG.REGION),"Both arrive in xingang with the private view and public board"):return
	# ---- Before 17:00: two different schemes at the bench ----
	var before:=raw_json(host)
	var far:Dictionary=await work(host,alpha,TA,"memory","tile:0:0")
	var at_kiln:Dictionary=await work(host,alpha,TA,"kiln","tile:0:0")
	var bad:Dictionary=await work(host,alpha,TA,"bench","tile:3:0")
	var early:Dictionary=await work(host,alpha,TA,"kiln","claim")
	if not check(far.get("ok")==false and at_kiln.get("ok")==false and bad.get("ok")==false and early.get("ok")==false and raw_json(host)==before,"Refused: tile from the wrong site, a bad choice, a claim before the show; record untouched"):return
	var a_done:Dictionary=await work(host,alpha,TA,"bench","tile:0:0")
	var b_done:Dictionary=await work(host,beta,TB,"bench","tile:1:2")
	if not check(a_done.get("ok")==true and b_done.get("ok")==true and same(host.world.state[TD.KEY].tiles,{TA:[0,0],TB:[1,2]}),"Alpha (0,0) and Beta (1,2) each submit a different scheme"):return
	var twice:Dictionary=await work(host,alpha,TA,"bench","tile:2:2")
	if not check(twice.get("ok")==false and same(host.world.state[TD.KEY].tiles[TA],[0,0]),"Refused: a second tile from Alpha"):return
	if not check(await wait_for(func():return same(own(alpha).get("own_tile",[]),[0,0]) and same(own(beta).get("own_tile",[]),[1,2])),"Each private view shows only its own tile"):return
	if not check(pub(alpha).gallery.is_empty() and pub(beta).gallery.is_empty() and own(alpha).gallery.is_empty() and not own(alpha).can_submit and not own(alpha).watching,"Before 17:00 the board is hidden and the kiln is closed"):return
	if not check(privacy_ok(everyone,tokens),"Morning: raw record absent, no token, only boolean own_festival_access"):return
	# ---- 17:00 show ----
	var live:=[alpha,beta]
	host.world.state.time=t_show
	if not check(await wait_for(func():return all_at(live,t_show) and pub(alpha).get("watching",false)==true and pub(beta).get("watching",false)==true),"Clock to 17:00 for both clients; both watch the kiln"):return
	if not check(World.XINGANG.host_present(alpha.snapshot) and World.XINGANG.host_present(beta.snapshot),"Everyone sees the kiln host at the same session time"):return
	if not check(await wait_for(func():return same(pub(alpha).get("gallery",[]),[[0,0],[1,2]]) and same(pub(beta).get("gallery",[]),[[0,0],[1,2]])),"Public board shows both tiles sorted by content"):return
	if not check(not JSON.stringify(pub(alpha)).contains(TA) and not JSON.stringify(pub(alpha)).contains(TB) and privacy_ok(everyone,tokens),"Public board carries no identities; raw record stays private"):return
	var shown:=raw_json(host)
	var at_bench:Dictionary=await work(host,alpha,TA,"bench","claim")
	var late_tile:Dictionary=await work(host,alpha,TA,"bench","tile:0:1")
	if not check(at_bench.get("ok")==false and late_tile.get("ok")==false and plaques(host,TA)==0 and raw_json(host)==shown,"Refused: claim at the bench and a tile after the show"):return
	# ---- Kiln: one plaque each, exact design saved ----
	var a_claim:Dictionary=await work(host,alpha,TA,"kiln","claim")
	var b_claim:Dictionary=await work(host,beta,TB,"kiln","claim")
	if not check(a_claim.get("ok")==true and b_claim.get("ok")==true and plaques(host,TA)==1 and plaques(host,TB)==1,"Both contributors claim a plaque at the kiln"):return
	if not check(design(host,TA)=="00" and design(host,TB)=="12" and host.world.state.players[TA].get(World.XINGANG_PLAQUE.FIELD) is String,"Each player's xingang_plaque_design is the exact two-digit color+pattern"):return
	var a_again:Dictionary=await work(host,alpha,TA,"kiln","claim")
	var b_again:Dictionary=await work(host,beta,TB,"kiln","claim")
	if not check(a_again.get("ok")==false and b_again.get("ok")==false and plaques(host,TA)==1 and plaques(host,TB)==1 and design(host,TA)=="00" and design(host,TB)=="12","Refused: duplicate claims; still one plaque and unchanged designs"):return
	if not check(await wait_for(func():return own(alpha).get("claimed",false)==true and own(beta).get("claimed",false)==true and int(inventory(alpha).get(TD.REWARD,0))==1),"Own views and bag show the claim"):return
	if not check(privacy_ok(everyone,tokens),"After claims: raw record absent, no token, only boolean own_festival_access"):return
	# ---- Return and load ----
	for pair in [[alpha,TA],[beta,TB]]:
		place(host,pair[1],Vector2(XG.STATION)+Vector2(0.5,0.5))
		if not await ride(pair[0],XG.STATION,HB.REGION,pair[1]):return
	if not check(await wait_for(func():return not alpha.snapshot.has(TD.VIEW_KEY) and not beta.snapshot.has(TD.PUBLIC_KEY)) and privacy_ok(everyone,tokens),"Back in dongshi: no tile view, board or record reaches the clients"):return
	var saved_json:=raw_json(host)
	var loaded:=reload(host)
	if not check(loaded!=null and not loaded.recovered_from_backup,"Load the current main save"):return
	if not check(loaded.state.players.size()==2 and TD.valid(loaded.state.get(TD.KEY,{}),float(loaded.state.time)) and same(loaded.state.get(TD.KEY,{}),JSON.parse_string(saved_json)),"Save and load keep the shared record"):return
	var ok_players:=true
	for pair in [[TA,"00"],[TB,"12"]]:
		var back:Dictionary=loaded.state.players[pair[0]]
		ok_players=ok_players and str(back.get(World.XINGANG_PLAQUE.FIELD,""))==pair[1] and int(back.inventory.get(TD.REWARD,0))==1
	if not check(ok_players and same(TD.view(loaded.state[TD.KEY],TA,float(loaded.state.time)).own_tile,[0,0]) and same(TD.view(loaded.state[TD.KEY],TB,float(loaded.state.time)).own_tile,[1,2]),"Loaded world keeps both plaques, designs and tiles"):return
	finish(0)
