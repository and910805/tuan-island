extends "res://tests/test_pingxi_wish_night_session.gd"
## 七股・候鳥日的伺服器整合：真實 loopback WS 專服（同機）+ 兩個隔離 client Session（Alpha 觀察者、Beta 旁觀者）。
##
## DISCLOSURE (preseeded fixtures, not played through): picnic=true. Both players are created with World.add_player and
## given the salt-letter access chain through test_dongshi_harbor_session.seed_salt_access (the same fixture the Madou,
## Meinong and Beimen sessions use), so World.SALT_PAN.route_open(state, token) holds for both.
## Both players are written into region "beimen" on the bus stop with travel_book.visited={home,tianwei,beimen}; they then
## RIDE to Qigu with the real "transit" action (Alpha first, Beta later); the travel book gains "qigu" from that ride.
## The world clock starts at year 1 day index 39 (invite day) 10:00.
## Everything else goes through the real Session.perform path (server-correlated action_completed receipts for every
## qigu_bird_day action, the server notice for "transit") and World save/load.
## Host-side shortcuts, all explicit: the world clock is advanced by writing host.world.state.time (forward only);
## players are posed by writing x/y on the host (walking is not under test; the sender's own pose is what the server must
## judge). Extras are the literals "observe:<scene>:<pick>" and "claim"; a blank extra is never sent.
## Weather is derived from the clock only (day 40 of every year is rainy, day 41 is cloudy); no weather state is written.
## The fixture save is the per-process user:// temp file removed in finish(); no player save is read or written.
const BD=World.QIGU_BIRD_DAY
const QG=World.QIGU
const Flyover=preload("res://scripts/qigu_flyover_ui.gd")
const FIXTURE=preload("res://tests/test_dongshi_harbor_session.gd")
const BA:="qigu-bird-alpha-3r8k"
const BB:="qigu-bird-beta-7m2x"
const VIEW_KEYS:=["can_claim","can_observe","choices","claimed","cues","marks","minute","mode","phase","watching","year"]
var receipts:Dictionary={}

func finish(code:int)->void:
	for index in range(sessions.size()-1,-1,-1):
		if not sessions[index].shutting_down:sessions[index].shutdown()
	for suffix in ["",".bak",".tmp",".bak.staged"]:
		if FileAccess.file_exists(path+suffix):DirAccess.remove_absolute(path+suffix)
	print("QIGU_BIRD_DAY_SESSION checks=%d exit=%d"%[checks,code])
	quit(code)

func bird_json(host:Session)->String:
	return JSON.stringify(host.world.state.get(BD.KEY,{}))

func bird_raw(host:Session)->Dictionary:
	var raw:Variant=host.world.state.get(BD.KEY,{})
	return raw if raw is Dictionary else {"invalid":true}

func own_view(session:Session)->Dictionary:
	var raw:Variant=session.snapshot.get(BD.VIEW_KEY,{})
	return raw if raw is Dictionary else {}

func pub_view(session:Session)->Dictionary:
	var raw:Variant=session.snapshot.get(BD.PUBLIC_KEY,{})
	return raw if raw is Dictionary else {}

func plaques(host:Session,token:String)->int:
	return int(host.world.state.players[token].inventory.get(BD.REWARD,0))

func same(a:Variant,b:Variant)->bool:
	return JSON.stringify(a)==JSON.stringify(b)

func site_pos(site:String)->Vector2:
	return Vector2(QG.SITES[site])+Vector2(0.5,0.5)

func sorted_keys(view:Dictionary)->Array:
	var keys:Array=view.keys()
	keys.sort()
	return keys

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
func send(session:Session,cell:Vector2i,extra:String)->Dictionary:
	await create_timer(0.15).timeout
	var sequence:int=session.perform(BD.ACTION,cell,extra)
	if not await wait_for(func():return receipts[session].has(sequence)):return {"ok":null,"message":"no receipt"}
	return receipts[session][sequence]

## Pose the sender beside `pose_site` and send `extra` addressed to the cell of `cell_site`.
func work(host:Session,who:Session,token:String,pose_site:String,cell_site:String,extra:String)->Dictionary:
	place(host,token,site_pos(pose_site))
	return await send(who,QG.SITES[cell_site],extra)

func observe(host:Session,who:Session,token:String,site:String,scene:int,pick:int)->Dictionary:
	return await work(host,who,token,site,site,"observe:%d:%d"%[scene,pick])

## Ride one real transit hop from the Beimen bus stop to Qigu.
func ride_to_qigu(host:Session,who:Session,token:String)->bool:
	place(host,token,Vector2(FIXTURE.BUS)+Vector2(0.5,0.5))
	var reply:Dictionary=await hop(who,FIXTURE.BUS,QG.REGION)
	if not check(reply.get("ok")==true,"%s rides Beimen -> qigu (%s)"%[token,reply.get("message","")]):return false
	return check(await wait_for(func():return region_of(who)==QG.REGION and not own_view(who).is_empty()),"%s arrives in qigu with the private bird-day view"%token)

## No raw record, no token; only the region-correct sanitized projections reach any client.
func privacy_ok(viewers:Array,tokens:Array)->bool:
	var want:Array=VIEW_KEYS.duplicate()
	want.sort()
	for viewer in viewers:
		var public_snapshot:Dictionary=viewer.snapshot.duplicate()
		var access:Variant=public_snapshot.get("own_festival_access",{}).get(BD.KEY,false)
		if not access is bool:return false
		public_snapshot.erase("own_festival_access")
		if has_key(public_snapshot,BD.KEY):return false
		var text:String=JSON.stringify(viewer.snapshot)
		for token in tokens:
			if text.contains(token):return false
		var seen:Dictionary=viewer.snapshot.get("players",{})
		for id in seen:
			var entry:Dictionary=seen[id]
			if entry.has(BD.KEY) or entry.has(BD.VIEW_KEY) or entry.has(BD.PUBLIC_KEY):return false
		if region_of(viewer)==QG.REGION:
			if sorted_keys(own_view(viewer))!=want or sorted_keys(pub_view(viewer))!=want:return false
			if pub_view(viewer).can_claim!=false or pub_view(viewer).claimed!=false:return false
		elif viewer.snapshot.has(BD.VIEW_KEY) or viewer.snapshot.has(BD.PUBLIC_KEY):return false
	return true

func run()->void:
	var t_invite:=stamp(1,BD.INVITE_DAY,600.0) # day 39 10:00: invite only
	var t_rain:=stamp(1,BD.OPEN_FIRST,600.0) # day 40 10:00: open, rainy (indoor paper)
	var t_dry:=stamp(1,BD.OPEN_LAST,540.0) # day 41 09:00: open, cloudy (shared outdoor board)
	var t_dusk:=stamp(1,BD.OPEN_LAST,1080.0) # day 41 18:00: dusk bird show
	var t_replay:=stamp(1,BD.REPLAY_FIRST,600.0) # day 42 10:00: indoor replay
	var t_y2:=stamp(2,BD.OPEN_LAST,540.0) # year 2 day 41 09:00
	var ans:Array=[BD.answer(0,0),BD.answer(1,0),BD.answer(2,0)]
	var ans2:Array=[BD.answer(0,1),BD.answer(1,1),BD.answer(2,1)]
	var shelter:Vector2i=QG.SITES.shelter
	# ---- Contract ----
	if not check(BD.ACTION=="qigu_bird_day" and BD.KEY=="qigu_bird_day" and BD.VIEW_KEY=="own_qigu_bird_day" and BD.PUBLIC_KEY=="qigu_bird_day_public" and QG.REGION=="qigu" and World.QIGU==QG,"Contract: World.QIGU and World.QIGU_BIRD_DAY keys"):return
	if not check("qigu" in World.TRANSIT.points("beimen").bus.links and World.TRANSIT.point_at("qigu",QG.STATION)!="" and "beimen" in World.TRANSIT.points("qigu")[World.TRANSIT.point_at("qigu",QG.STATION)].links,"Contract: the Beimen bus links to Qigu and back"):return
	if not check(BD.calendar(t_invite).phase=="invite" and BD.calendar(t_rain).phase=="open" and BD.calendar(t_dry).phase=="open" and BD.calendar(t_dusk).phase=="open" and BD.calendar(t_replay).phase=="replay" and BD.calendar(t_y2).phase=="open" and int(BD.calendar(t_y2).year)==1,"Contract: invite day 39, open days 40-41, replay day 42, year 2 day 41"):return
	if not check(World.WEATHER.at(t_rain,QG.REGION).raining and not World.WEATHER.at(t_dry,QG.REGION).raining and not World.WEATHER.at(t_y2,QG.REGION).raining,"Contract: day 40 is rainy; day 41 is dry in years 1 and 2"):return
	if not check(ans!=ans2 and ans[0]!=ans2[0] and ans[1]!=ans2[1] and ans[2]!=ans2[2],"Contract: year 2 has different answers in every scene"):return
	var spread:=true
	for site in QG.ORDER:
		if QG.blocked(site_pos(site)):spread=false
		for other in QG.ORDER:
			if other!=site and site_pos(site).distance_to(site_pos(other))<=QG.REACH:spread=false
	if not check(spread and QG.ARRIVAL.distance_to(site_pos("board"))>QG.REACH and QG.ARRIVAL.distance_to(site_pos("shelter"))>QG.REACH,"Fixture poses: every site is walkable, reaches only itself, and the arrival point reaches none"):return
	# ---- Fixture ----
	var fixture:=World.new()
	fixture.save_path=path
	fixture.state.picnic=true
	fixture.state.time=t_invite
	for token in [BA,BB]:fixture.add_player(token,"七股客")
	FIXTURE.seed_salt_access(fixture,[BA,BB])
	for token in [BA,BB]:
		var person:Dictionary=fixture.state.players[token]
		person.region="beimen"
		for stop in ["tianwei","beimen"]:person.travel_book.visited[stop]=true
		person.x=float(FIXTURE.BUS.x)+0.5
		person.y=float(FIXTURE.BUS.y)+0.5
	var bare:=World.new()
	bare.add_player("qigu-bird-bare","路人")
	if not check(World.SALT_PAN.route_open(fixture.state,BA) and World.SALT_PAN.route_open(fixture.state,BB) and not World.SALT_PAN.route_open(bare.state,"qigu-bird-bare"),"Fixture: both players hold the salt letter; a fresh player does not"):return
	if not check(World.TRANSIT.valid(fixture.state.players[BA].travel_book) and not fixture.state.players[BA].travel_book.visited.has(QG.REGION) and fixture.save(),"Save a picnic world with both players on the Beimen bus stop, qigu unvisited"):return
	var seeded:=World.new()
	if not check(seeded.load_world(path) and seeded.state.players.size()==2 and seeded.state.players[BA].region=="beimen" and absf(float(seeded.state.time)-t_invite)<1.0 and not seeded.state.has(BD.KEY),"Fixture loads: no bird-day record yet, clock at day 39 10:00"):return
	var port:=free_port()
	if not check(port>0,"Allocate a loopback port"):return
	var host:=make_session("QiguHost","qigu-host")
	if not check(host.host(port,"七股",path,ROOM,"127.0.0.1",true,"websocket")==OK and host.world.save_path==path,"Start the dedicated WS room on the fixture"):return
	var address:="ws://127.0.0.1:%d"%port
	var alpha:=make_session("Alpha",BA)
	var beta:=make_session("Beta",BB)
	var everyone:=[alpha,beta]
	var tokens:=[BA,BB]
	for session in everyone:
		receipts[session]={}
		session.action_completed.connect(func(sequence:int,_action:String,result:Dictionary):receipts[session][sequence]=result)
	if not check(alpha.join(address,port,"七股客",ROOM)==OK and beta.join(address,port,"七股客",ROOM)==OK,"Join two isolated clients"):return
	if not check(await wait_for(func():return not alpha.own_id.is_empty() and not beta.own_id.is_empty() and region_of(alpha)=="beimen" and region_of(beta)=="beimen"),"Both clients start at Beimen"):return
	var players:Dictionary=host.world.state.players
	if not check(players.size()==2 and alpha.own_id!=beta.own_id and not alpha.snapshot.has(BD.VIEW_KEY) and not beta.snapshot.has(BD.PUBLIC_KEY),"Beimen snapshots carry no bird-day view or public board"):return
	# ---- Alpha rides Beimen -> Qigu for real ----
	if not await ride_to_qigu(host,alpha,BA):return
	if not check(players[BA].travel_book.visited.has(QG.REGION) and not players[BB].travel_book.visited.has(QG.REGION),"Alpha's travel book gains qigu; Beta's does not"):return
	if not check(own_view(alpha).phase=="invite" and own_view(alpha).can_observe==false and own_view(alpha).mode=="none" and pub_view(alpha).phase=="invite" and same(own_view(alpha).marks,[false,false,false]),"Invite day: Alpha's view has a phase but nothing to observe"):return
	# ---- Invite day: nothing works ----
	var untouched:=bird_json(host)
	var invite_try:Dictionary=await observe(host,alpha,BA,"scope0",0,ans[0])
	var invite_claim:Dictionary=await work(host,alpha,BA,"board","board","claim")
	if not check(invite_try.get("ok")==false and invite_claim.get("ok")==false and bird_json(host)==untouched and not host.world.state.has(BD.KEY),"Refused: observe and claim on invite day leave no record (%s)"%invite_try.get("message","")):return
	# ---- Day 40 10:00: open and rainy -> indoor paper ----
	if not check(await sync_to(host,t_rain,everyone),"Clock to day 40 10:00 for every client"):return
	if not check(await wait_for(func():return own_view(alpha).get("phase","")=="open" and own_view(alpha).get("mode","")=="indoor"),"Rainy open day: Alpha's view is indoor"):return
	if not check(not Flyover.can_watch(alpha.snapshot) and not QG.host_present(alpha.snapshot),"A rainy day never opens the ceremony"):return
	# Origin refusal: Beta is still on the Beimen bus. A correct indoor answer at the shelter pose changes nothing.
	var origin_before:=bird_json(host)
	var from_beimen:Dictionary=await work(host,beta,BB,"shelter","shelter","observe:0:%d"%ans[0])
	if not check(from_beimen.get("ok")==false and region_of(beta)=="beimen" and bird_json(host)==origin_before and plaques(host,BB)==0,"Refused: a correct observe sent from Beimen (%s)"%from_beimen.get("message","")):return
	var from_beimen_claim:Dictionary=await work(host,beta,BB,"board","board","claim")
	if not check(from_beimen_claim.get("ok")==false and bird_json(host)==origin_before and plaques(host,BB)==0,"Refused: a claim sent from Beimen"):return
	if not await ride_to_qigu(host,beta,BB):return
	if not check(players[BB].travel_book.visited.has(QG.REGION) and own_view(beta).mode=="indoor","Beta rides to qigu for real and sees the indoor mode"):return
	# Wrong site / far / malformed extras on the rainy day.
	var rain_before:=bird_json(host)
	var at_scope:Dictionary=await observe(host,alpha,BA,"scope0",0,ans[0])
	var scope_for_shelter:Dictionary=await work(host,alpha,BA,"scope0","shelter","observe:0:%d"%ans[0])
	place(host,BA,QG.ARRIVAL)
	var from_arrival:Dictionary=await send(alpha,shelter,"observe:0:%d"%ans[0])
	var wrong_pick:Dictionary=await observe(host,alpha,BA,"shelter",0,(ans[0]+1)%3)
	if not check(at_scope.get("ok")==false and scope_for_shelter.get("ok")==false and from_arrival.get("ok")==false and wrong_pick.get("ok")==false and bird_json(host)==rain_before,"Refused: rain at an outdoor scope, a shelter cell from the scope, from the arrival point, and a wrong answer (%s)"%wrong_pick.get("message","")):return
	var bad_cases:Array=["observe:3:0","observe:0:3","observe:0","observe:0:0:0","observe:-1:0","observe:01:0","watch:0:0","claim:now"]
	for bad_extra in bad_cases:
		var bad:Dictionary=await work(host,alpha,BA,"shelter","shelter",bad_extra)
		if not check(bad.get("ok")==false and bird_json(host)==rain_before,"Refused: extra '%s' leaves the record untouched"%bad_extra):return
	var early_claim:Dictionary=await work(host,alpha,BA,"shelter","shelter","claim")
	if not check(early_claim.get("ok")==false and bird_json(host)==rain_before and plaques(host,BA)==0,"Refused: claim with no paper marks (%s)"%early_claim.get("message","")):return
	var rain_obs:Dictionary=await observe(host,alpha,BA,"shelter",0,ans[0])
	if not check(rain_obs.get("ok")==true,"Alpha records scene 1 on the rainy paper (%s)"%rain_obs.get("message","")):return
	var raw:Dictionary=bird_raw(host)
	if not check(BD.valid(raw,float(host.world.state.time)) and sorted_keys(raw)==BD.RECORD_KEYS and int(raw.year)==0 and same(raw.board,[false,false,false]) and raw.contributors.is_empty() and same(raw.personal,{BA:[true,false,false]}) and raw.claimed.is_empty(),"Raw record keeps Alpha's personal paper marks (by token) and a blank shared board"):return
	if not check(await wait_for(func():return same(own_view(alpha).get("marks",[]),[true,false,false])),"Alpha's own view shows her private mark"):return
	if not check(same(own_view(beta).marks,[false,false,false]) and same(pub_view(alpha).marks,[false,false,false]) and same(pub_view(beta).marks,[false,false,false]),"Rain: Beta's view and the public projection show no marks (paper is private)"):return
	if not check(privacy_ok(everyone,tokens),"Rain day: raw record absent, no token, only the documented sanitized keys"):return
	var rain_json:=bird_json(host)
	var rain_dup:Dictionary=await observe(host,alpha,BA,"shelter",0,ans[0])
	var rain_early:Dictionary=await work(host,alpha,BA,"shelter","shelter","claim")
	if not check(rain_dup.get("ok")==false and rain_early.get("ok")==false and bird_json(host)==rain_json and plaques(host,BA)==0,"Refused: a repeated mark and a claim at 1/3"):return
	# ---- Day 41 09:00: dry -> shared outdoor board ----
	if not check(await sync_to(host,t_dry,everyone),"Clock to day 41 09:00 for every client"):return
	if not check(await wait_for(func():return own_view(alpha).get("mode","")=="outdoor" and own_view(beta).get("mode","")=="outdoor" and pub_view(beta).get("mode","")=="outdoor"),"Dry open day: both views are outdoor"):return
	if not check(QG.route_target(alpha.snapshot)=="scope0" and QG.route_target(beta.snapshot)=="scope0","Both routes start at the first outdoor observation"):return
	if not check(same(own_view(alpha).marks,[false,false,false]) and own_view(alpha).watching==false and pub_view(beta).watching==false,"Outdoor: Alpha's paper marks do not show on the shared board; no show before 17:00"):return
	var dry_before:=bird_json(host)
	var shelter_dry:Dictionary=await observe(host,alpha,BA,"shelter",1,ans[1])
	var scope_wrong:Dictionary=await work(host,alpha,BA,"scope1","scope0","observe:0:%d"%ans[0])
	var scope_other:Dictionary=await work(host,alpha,BA,"scope0","scope1","observe:1:%d"%ans[1])
	var scope_scene:Dictionary=await work(host,alpha,BA,"scope0","scope0","observe:1:%d"%ans[1])
	var deck:Dictionary=await observe(host,alpha,BA,"deck",2,ans[2])
	var unripe:Dictionary=await observe(host,alpha,BA,"scope0",0,(ans[0]+2)%3)
	if not check(shelter_dry.get("ok")==false and scope_wrong.get("ok")==false and scope_other.get("ok")==false and scope_scene.get("ok")==false and deck.get("ok")==false and unripe.get("ok")==false and bird_json(host)==dry_before,"Refused: shelter outdoors, wrong-pose scope, far scope cell, another scene's scope, the deck, and a wrong answer (%s)"%unripe.get("message","")):return
	var board_a0:Dictionary=await observe(host,alpha,BA,"scope0",0,ans[0])
	if not check(board_a0.get("ok")==true and same(bird_raw(host).board,[true,false,false]) and same(bird_raw(host).contributors,{BA:true}),"Alpha marks scene 1 on the shared board (%s)"%board_a0.get("message","")):return
	# Beta is a viewer with no task: the shared board, shown by the server, is visible to him.
	if not check(await wait_for(func():return same(pub_view(beta).get("marks",[]),[true,false,false]) and same(own_view(beta).get("marks",[]),[true,false,false])),"Beta, who has done nothing, sees Alpha's board mark in both his projections"):return
	if not check(QG.route_target(beta.snapshot)=="scope1","Another player's observation updates the next suggested stop"):return
	if not check(own_view(beta).can_claim==false and own_view(beta).claimed==false and own_view(beta).can_observe==true,"Beta can see the board and may observe, but cannot claim yet"):return
	var one_mark_json:=bird_json(host)
	var viewer_claim_early:Dictionary=await work(host,beta,BB,"board","board","claim")
	if not check(viewer_claim_early.get("ok")==false and plaques(host,BB)==0 and bird_json(host)==one_mark_json,"Refused: Beta's claim while the board is 1/3 (%s)"%viewer_claim_early.get("message","")):return
	var board_dup:Dictionary=await observe(host,alpha,BA,"scope0",0,ans[0])
	if not check(board_dup.get("ok")==false,"Refused: a second mark of scene 1 on the board"):return
	var board_a1:Dictionary=await observe(host,alpha,BA,"scope1",1,ans[1])
	var board_a2:Dictionary=await observe(host,alpha,BA,"scope2",2,ans[2])
	if not check(board_a1.get("ok")==true and board_a2.get("ok")==true and same(bird_raw(host).board,[true,true,true]) and same(bird_raw(host).contributors,{BA:true}),"Alpha completes scenes 2 and 3 on the board (%s)"%board_a2.get("message","")):return
	if not check(await wait_for(func():return same(pub_view(beta).get("marks",[]),[true,true,true]) and own_view(beta).get("can_observe",true)==false and own_view(alpha).get("can_claim",false)==true),"Everyone sees a complete board; only the contributor can claim"):return
	if not check(QG.route_target(alpha.snapshot)=="board" and QG.route_target(beta.snapshot)=="deck","Claimant gets the reward board while a spectator gets the viewing deck"):return
	if not check(own_view(beta).can_claim==false and own_view(beta).claimed==false and same(own_view(beta).marks,[true,true,true]),"Beta's view: full board, but no claim (he did not take part)"):return
	var done_json:=bird_json(host)
	var viewer_claim:Dictionary=await work(host,beta,BB,"board","board","claim")
	var viewer_claim_shelter:Dictionary=await work(host,beta,BB,"shelter","shelter","claim")
	if not check(viewer_claim.get("ok")==false and viewer_claim_shelter.get("ok")==false and plaques(host,BB)==0 and bird_json(host)==done_json,"Refused: the pure viewer's claim at the board and the shelter (%s)"%viewer_claim.get("message","")):return
	# Claim only at the board or the shelter, near the sender.
	var claim_scope:Dictionary=await work(host,alpha,BA,"scope0","scope0","claim")
	var claim_deck:Dictionary=await work(host,alpha,BA,"deck","deck","claim")
	place(host,BA,QG.ARRIVAL)
	var claim_far:Dictionary=await send(alpha,QG.SITES.board,"claim")
	var claim_pose:Dictionary=await work(host,alpha,BA,"shelter","board","claim")
	if not check(claim_scope.get("ok")==false and claim_deck.get("ok")==false and claim_far.get("ok")==false and claim_pose.get("ok")==false and plaques(host,BA)==0 and bird_json(host)==done_json,"Refused: claim at a scope, at the deck, from the arrival point, and a board cell from the shelter"):return
	# ---- Dusk bird show: a viewer needs no task ----
	if not check(await sync_to(host,t_dusk,everyone),"Clock to day 41 18:00 for every client"):return
	if not check(await wait_for(func():return pub_view(beta).get("watching",false)==true and own_view(beta).get("watching",false)==true and pub_view(alpha).get("watching",false)==true),"Dusk: both clients see the bird show"):return
	if not check(Flyover.can_watch(alpha.snapshot) and Flyover.can_watch(beta.snapshot) and QG.host_present(beta.snapshot),"The same ceremony is offered to a contributor and a spectator"):return
	if not check(own_view(beta).claimed==false and own_view(beta).can_claim==false and same(own_view(beta).marks,[true,true,true]) and pub_view(beta).phase=="open" and pub_view(beta).minute>=BD.SHOW_MINUTE,"Beta watches the show without any task, claim or mark of his own"):return
	# ---- Alpha claims once ----
	var claimed:Dictionary=await work(host,alpha,BA,"board","board","claim")
	if not check(claimed.get("ok")==true and plaques(host,BA)==1 and plaques(host,BB)==0 and same(bird_raw(host).claimed,{BA:true}),"Alpha claims the plaque at the board (%s)"%claimed.get("message","")):return
	if not check(await wait_for(func():return own_view(alpha).get("claimed",false)==true and own_view(alpha).get("can_claim",true)==false and int(inventory(alpha).get(BD.REWARD,0))==1),"Alpha's own view and bag show the plaque"):return
	if not check(own_view(beta).claimed==false and int(inventory(beta).get(BD.REWARD,0))==0 and pub_view(alpha).claimed==false,"Beta has no plaque; the public projection never shows claimed"):return
	var after_claim:=bird_json(host)
	var claim_twice:Dictionary=await work(host,alpha,BA,"shelter","shelter","claim")
	var claim_twice_board:Dictionary=await work(host,alpha,BA,"board","board","claim")
	if not check(claim_twice.get("ok")==false and claim_twice_board.get("ok")==false and plaques(host,BA)==1 and bird_json(host)==after_claim,"Refused: a second claim at the shelter or the board; still one plaque"):return
	var raw_done:=bird_raw(host)
	if not check(BD.valid(raw_done,float(host.world.state.time)) and sorted_keys(raw_done)==BD.RECORD_KEYS and same(raw_done.board,[true,true,true]) and same(raw_done.contributors,{BA:true}) and same(raw_done.personal,{BA:[true,false,false]}) and same(raw_done.claimed,{BA:true}),"Raw record: year 1 board, contributor, rainy paper and claim, all keyed by token"):return
	if not check(privacy_ok(everyone,tokens),"Dry day: raw record absent, no token, only the documented sanitized keys"):return
	# ---- Save round trip after the claim ----
	var saved:=reload(host)
	if not check(saved!=null and saved.state.players.size()==2,"Host saves and the file reloads with two players"):return
	var saved_now:=float(saved.state.time)
	if not check(BD.valid(saved.state.get(BD.KEY,{}),saved_now) and same(saved.state.get(BD.KEY,{}),JSON.parse_string(after_claim)) and int(saved.state.players[BA].inventory.get(BD.REWARD,0))==1 and int(saved.state.players[BB].inventory.get(BD.REWARD,0))==0,"Reload keeps the year-1 record and Alpha's single plaque"):return
	var saved_view:=BD.view(saved.state.get(BD.KEY,{}),BA,saved_now,false)
	if not check(saved_view.claimed==true and saved_view.can_claim==false and same(saved_view.marks,[true,true,true]),"Reload: Alpha's recomputed view is claimed with a full board"):return
	# ---- Day 42: indoor replay is personal; Beta earns his own plaque ----
	if not check(await sync_to(host,t_replay,everyone),"Clock to day 42 10:00 for every client"):return
	if not check(await wait_for(func():return own_view(beta).get("phase","")=="replay" and own_view(beta).get("mode","")=="indoor" and own_view(alpha).get("mode","")=="indoor"),"Replay day: both views are indoor"):return
	if not check(QG.route_target(alpha.snapshot)=="shelter" and QG.route_target(beta.snapshot)=="shelter","Both players get the shelter route during replay"):return
	if not check(same(own_view(beta).marks,[false,false,false]) and same(own_view(alpha).marks,[true,false,false]) and same(pub_view(beta).marks,[false,false,false]),"Replay: Beta's paper is blank, Alpha's rainy mark is hers, the public paper is blank"):return
	var replay_before:=bird_json(host)
	var replay_scope:Dictionary=await observe(host,beta,BB,"scope1",1,ans[1])
	var replay_claim_early:Dictionary=await work(host,beta,BB,"shelter","shelter","claim")
	if not check(replay_scope.get("ok")==false and replay_claim_early.get("ok")==false and bird_json(host)==replay_before and plaques(host,BB)==0,"Refused: an outdoor scope in replay and a claim with a blank paper"):return
	for scene in [0,1]:
		var step:Dictionary=await observe(host,beta,BB,"shelter",scene,ans[scene])
		if not check(step.get("ok")==true,"Beta records replay scene %d at the shelter (%s)"%[scene+1,step.get("message","")]):return
	var two_marks:Dictionary=await work(host,beta,BB,"shelter","shelter","claim")
	if not check(two_marks.get("ok")==false and plaques(host,BB)==0,"Refused: a replay claim at 2/3"):return
	var last:Dictionary=await observe(host,beta,BB,"shelter",2,ans[2])
	if not check(last.get("ok")==true and same(bird_raw(host).personal[BB],[true,true,true]) and same(bird_raw(host).board,[true,true,true]) and same(bird_raw(host).contributors,{BA:true}),"Beta completes his own paper; the shared board and contributors are untouched (%s)"%last.get("message","")):return
	if not check(await wait_for(func():return own_view(beta).get("can_claim",false)==true and same(own_view(beta).get("marks",[]),[true,true,true]) and own_view(alpha).get("can_claim",true)==false),"Beta can claim; Alpha (already claimed) cannot"):return
	var replay_claim:Dictionary=await work(host,beta,BB,"board","board","claim")
	if not check(replay_claim.get("ok")==true and plaques(host,BB)==1 and plaques(host,BA)==1 and same(bird_raw(host).claimed,{BA:true,BB:true}),"Beta claims his plaque in the replay (%s)"%replay_claim.get("message","")):return
	var replay_done:=bird_json(host)
	var replay_again:Dictionary=await work(host,beta,BB,"shelter","shelter","claim")
	var alpha_replay:Dictionary=await work(host,alpha,BA,"shelter","shelter","claim")
	if not check(replay_again.get("ok")==false and alpha_replay.get("ok")==false and plaques(host,BA)==1 and plaques(host,BB)==1 and bird_json(host)==replay_done,"Refused: a repeated claim by either player; one plaque each"):return
	if not check(await wait_for(func():return own_view(beta).get("claimed",false)==true and int(inventory(beta).get(BD.REWARD,0))==1),"Beta's own view and bag show his plaque"):return
	if not check(privacy_ok(everyone,tokens),"Replay: raw record absent, no token, only the documented sanitized keys"):return
	var reloaded:=reload(host)
	if not check(reloaded!=null and BD.valid(reloaded.state.get(BD.KEY,{}),float(reloaded.state.time)) and same(reloaded.state.get(BD.KEY,{}),JSON.parse_string(replay_done)) and int(reloaded.state.players[BA].inventory.get(BD.REWARD,0))==1 and int(reloaded.state.players[BB].inventory.get(BD.REWARD,0))==1,"Reload keeps both claims and one plaque each"):return
	# ---- Year 2: boards reset, the lifetime claim is kept ----
	if not check(await sync_to(host,t_y2,everyone),"Clock to year 2 day 41 09:00 for every client"):return
	if not check(await wait_for(func():return own_view(alpha).get("year",-1)==1 and own_view(alpha).get("mode","")=="outdoor" and own_view(beta).get("year",-1)==1),"Year 2: both views are an outdoor open day"):return
	if not check(same(own_view(alpha).marks,[false,false,false]) and own_view(alpha).claimed==true and own_view(alpha).can_claim==false and own_view(beta).claimed==true and same(pub_view(beta).marks,[false,false,false]),"Year 2: a blank board, claims remembered, nothing to claim"):return
	if not check(int(bird_raw(host).year)==0 and BD.valid(bird_raw(host),float(host.world.state.time)),"Year 2: the host still holds the year-1 record, valid and ignored"):return
	var y1_json:=bird_json(host)
	var old_answer:Dictionary=await observe(host,alpha,BA,"scope0",0,ans[0])
	if not check(old_answer.get("ok")==false and bird_json(host)==y1_json,"Refused: year 1's answer in year 2 (%s)"%old_answer.get("message","")):return
	for scene in 3:
		var site:String="scope%d"%scene
		var next:Dictionary=await observe(host,beta if scene==1 else alpha,BB if scene==1 else BA,site,scene,ans2[scene])
		if not check(next.get("ok")==true,"Year 2: Players split scene %d (%s)"%[scene+1,next.get("message","")]):return
	var raw2:=bird_raw(host)
	if not check(int(raw2.year)==1 and same(raw2.board,[true,true,true]) and same(raw2.contributors,{BA:true,BB:true}) and raw2.personal.is_empty() and same(raw2.claimed,{BA:true,BB:true}) and BD.valid(raw2,float(host.world.state.time)),"Year 2: the record rolled over; board and contributors are new, claims carried"):return
	var again2:Dictionary=await work(host,alpha,BA,"board","board","claim")
	if not check(again2.get("ok")==false and plaques(host,BA)==1 and plaques(host,BB)==1,"Refused: a year-2 claim; the plaque is once per player for good"):return
	if not check(privacy_ok(everyone,tokens),"Year 2: raw record absent, no token, only the documented sanitized keys"):return
	var final:=reload(host)
	if not check(final!=null and BD.valid(final.state.get(BD.KEY,{}),float(final.state.time)) and int(final.state.get(BD.KEY,{}).year)==1 and int(final.state.players[BA].inventory.get(BD.REWARD,0))==1 and int(final.state.players[BB].inventory.get(BD.REWARD,0))==1,"Final reload: a valid year-2 record and one plaque each"):return
	finish(0)
