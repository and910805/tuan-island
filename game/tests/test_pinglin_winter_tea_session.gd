extends "res://tests/test_pingxi_wish_night_session.gd"
## 坪林・冬茶席的伺服器整合：真實 loopback WS 專服（同機）+ 兩個隔離 client Session（Alpha 帶自採霧竹茶，Beta 空手）。
##
## DISCLOSURE (preseeded fixtures, not played through): picnic=true, board=true, chapter_one.shipped=true, watered=true.
## Both players are written into region "maokong" at the transfer stop with travel_book.visited={home,maokong}; Alpha's bag
## holds 2 mist_tea, Beta's bag none. They RIDE to Pinglin and back with the real "transit" action.
## Clock: year index 0, winter 7 (day 48) 10:00; advanced to 17:00 by writing host.world.state.time (forward only).
## Host-side shortcuts: players are posed by writing x/y on the host. The replay day is not covered.
## The fixture save is the per-process user:// temp file removed in finish(); no player save is read or written.
const TEA=World.PINGLIN_WINTER_TEA
const PLG=World.PINGLIN
const KA:="pinglin-tea-alpha-4h7q"
const KB:="pinglin-tea-beta-8c2w"
const MAOKONG_STOP:=Vector2i(12,25)

func finish(code:int)->void:
	for index in range(sessions.size()-1,-1,-1):
		if not sessions[index].shutting_down:sessions[index].shutdown()
	for suffix in ["",".bak",".tmp",".bak.staged"]:
		if FileAccess.file_exists(path+suffix):DirAccess.remove_absolute(path+suffix)
	print("PINGLIN_WINTER_TEA_SESSION checks=%d exit=%d"%[checks,code])
	quit(code)

func own(s:Session)->Dictionary:
	var raw:Variant=s.snapshot.get(TEA.VIEW_KEY,{})
	return raw if raw is Dictionary else {}

func pub(s:Session)->Dictionary:
	var raw:Variant=s.snapshot.get(TEA.PUBLIC_KEY,{})
	return raw if raw is Dictionary else {}

func same(a:Variant,b:Variant)->bool:
	return JSON.stringify(a)==JSON.stringify(b)

func raw_json(host:Session)->String:
	return JSON.stringify(host.world.state.get(TEA.KEY,{}))

func bag(host:Session,token:String,item:String)->int:
	return int(host.world.state.players[token].inventory.get(item,0))

func work(host:Session,who:Session,token:String,site:String,extra:String)->Dictionary:
	at_site(host,token,PLG.SITES[site])
	return await act(who,TEA.ACTION,PLG.SITES[site],extra)

func privacy_ok(viewers:Array,tokens:Array)->bool:
	for v in viewers:
		if v.snapshot.has(TEA.KEY):return false
		var text:String=JSON.stringify(v.snapshot)
		for token in tokens:
			if text.contains(token):return false
		if region_of(v)==PLG.REGION:
			if not pub(v).own_brew.is_empty() or pub(v).can_brew or pub(v).can_claim or pub(v).claimed:return false
		elif v.snapshot.has(TEA.VIEW_KEY) or v.snapshot.has(TEA.PUBLIC_KEY):return false
	return true

func ride(who:Session,from_cell:Vector2i,to:String,label:String)->bool:
	var reply:Dictionary=await hop(who,from_cell,to)
	return check(reply.get("ok")==true and await wait_for(func():return region_of(who)==to),"%s rides to %s (%s)"%[label,to,reply.get("message","")])

func run()->void:
	var t_open:=stamp(1,TEA.OPEN_DAY,600.0)
	var t_show:=stamp(1,TEA.OPEN_DAY,float(TEA.SHOW_MINUTE))
	if not check(TEA.ACTION=="pinglin_winter_tea" and TEA.calendar(t_open).phase=="open" and int(TEA.calendar(t_open).year)==0,"Contract: open at 10:00, year 0"):return
	var fixture:=World.new()
	fixture.save_path=path
	fixture.state.picnic=true
	fixture.state.board=true
	fixture.state.chapter_one.shipped=true
	fixture.state.chapter_one.watered=true
	fixture.state.time=t_open
	for token in [KA,KB]:
		fixture.add_player(token,"坪林客")
		var person:Dictionary=fixture.state.players[token]
		person.region="maokong"
		person.travel_book.visited["maokong"]=true
		person.x=float(MAOKONG_STOP.x)+0.5
		person.y=float(MAOKONG_STOP.y)+0.5
	fixture.state.players[KA].inventory["mist_tea"]=2
	if not check(World.TRANSIT.tea_unlocked(fixture.state) and fixture.save(),"Fixture: tea route unlocked; world saved at day 48 10:00"):return
	var port:=free_port()
	var host:=make_session("PinglinHost","pinglin-host")
	if not check(port>0 and host.host(port,"坪林",path,ROOM,"127.0.0.1",true,"websocket")==OK,"Start the dedicated WS room on the fixture"):return
	var alpha:=make_session("Alpha",KA)
	var beta:=make_session("Beta",KB)
	var everyone:=[alpha,beta]
	var tokens:=[KA,KB]
	var address:="ws://127.0.0.1:%d"%port
	if not check(alpha.join(address,port,"坪林客",ROOM)==OK and beta.join(address,port,"坪林客",ROOM)==OK,"Join two isolated clients"):return
	if not check(await wait_for(func():return region_of(alpha)=="maokong" and region_of(beta)=="maokong" and not alpha.own_id.is_empty() and not beta.own_id.is_empty()),"Both start in maokong"):return
	if not check(not alpha.snapshot.has(TEA.VIEW_KEY) and not beta.snapshot.has(TEA.PUBLIC_KEY),"Maokong snapshots carry no tea view or board"):return
	for pair in [[alpha,KA],[beta,KB]]:
		place(host,pair[1],Vector2(MAOKONG_STOP)+Vector2(0.5,0.5))
		if not await ride(pair[0],MAOKONG_STOP,PLG.REGION,pair[1]):return
	if not check(await wait_for(func():return not own(alpha).is_empty() and not pub(beta).is_empty()),"Both arrive in pinglin with the private view and public board"):return
	# ---- Open day, before 17:00 ----
	var ans:=[TEA.temp_answer(0),TEA.steep_answer(0)]
	var before:=raw_json(host)
	var wrong:Dictionary=await work(host,alpha,KA,"brew","brew:%d:%d:1"%[(ans[0]+1)%3,ans[1]])
	if not check(wrong.get("ok")==false and raw_json(host)==before and bag(host,KA,"mist_tea")==2,"Wrong brew: refused, record untouched, no leaf lost"):return
	var no_leaf:Dictionary=await work(host,beta,KB,"brew",TEA.brew_extra(0,1))
	if not check(no_leaf.get("ok")==false and raw_json(host)==before and bag(host,KB,"mist_tea")==0,"Beta has no own leaf: harvested-tea brew refused, no progress"):return
	var free:Dictionary=await work(host,beta,KB,"brew",TEA.brew_extra(0,0))
	if not check(free.get("ok")==true and bag(host,KB,"mist_tea")==0 and same(host.world.state[TEA.KEY].shared[KB],[ans[0],ans[1],0]),"Free table-leaf brew succeeds and costs nothing"):return
	var homegrown:Dictionary=await work(host,alpha,KA,"brew",TEA.brew_extra(0,1))
	if not check(homegrown.get("ok")==true and bag(host,KA,"mist_tea")==1 and same(host.world.state[TEA.KEY].shared[KA],[ans[0],ans[1],1]),"Homegrown mist_tea brew accepted and costs exactly 1"):return
	var dup:Dictionary=await work(host,alpha,KA,"brew",TEA.brew_extra(0,1))
	var dup_free:Dictionary=await work(host,alpha,KA,"brew",TEA.brew_extra(0,0))
	if not check(dup.get("ok")==false and dup_free.get("ok")==false and bag(host,KA,"mist_tea")==1 and host.world.state[TEA.KEY].shared.size()==2,"Duplicate brews refused: no second charge, still one brew each"):return
	var early:Dictionary=await work(host,alpha,KA,"share","claim")
	if not check(early.get("ok")==false and bag(host,KA,TEA.REWARD)==0,"Refused: claim before the 17:00 show"):return
	if not check(await wait_for(func():return same(own(alpha).get("own_brew",[]),[ans[0],ans[1],1]) and same(own(beta).get("own_brew",[]),[ans[0],ans[1],0]) and int(pub(alpha).get("gallery_count",0))==2),"Private views show own brew only; public count is 2"):return
	if not check(privacy_ok(everyone,tokens),"Morning: raw record absent, no token, public view has no own data"):return
	# ---- 17:00 show ----
	host.world.state.time=t_show
	if not check(await wait_for(func():return snap_time(alpha)>=t_show and snap_time(beta)>=t_show and pub(alpha).get("watching",false)==true and pub(beta).get("watching",false)==true),"Clock to 17:00; both watch the show"):return
	if not check(PLG.residents(alpha.snapshot).size()==2 and PLG.residents(alpha.snapshot)==PLG.residents(beta.snapshot),"Both clients see the same local residents at sharing time"):return
	if not check(pub(alpha).gallery.size()==2 and not JSON.stringify(pub(alpha)).contains("Alpha") and privacy_ok(everyone,tokens),"Public snapshot at the show carries no identities"):return
	var at_brew:Dictionary=await work(host,alpha,KA,"brew","claim")
	if not check(at_brew.get("ok")==false and bag(host,KA,TEA.REWARD)==0,"Refused: claim at the brew table during the open day"):return
	var a_claim:Dictionary=await work(host,alpha,KA,"share","claim")
	var b_claim:Dictionary=await work(host,beta,KB,"share","claim")
	if not check(a_claim.get("ok")==true and b_claim.get("ok")==true and bag(host,KA,TEA.REWARD)==1 and bag(host,KB,TEA.REWARD)==1,"Both claim a tea mat at 17:00"):return
	var again:Dictionary=await work(host,alpha,KA,"share","claim")
	if not check(again.get("ok")==false and bag(host,KA,TEA.REWARD)==1 and bag(host,KB,TEA.REWARD)==1,"Refused: duplicate claim"):return
	if not check(await wait_for(func():return own(alpha).get("claimed",false)==true and own(beta).get("claimed",false)==true and int(inventory(alpha).get(TEA.REWARD,0))==1),"Own views and bag show the claim"):return
	if not check(privacy_ok(everyone,tokens),"After claims: raw record absent, no token"):return
	# ---- Return, save, reload ----
	for pair in [[alpha,KA],[beta,KB]]:
		place(host,pair[1],Vector2(PLG.STATION)+Vector2(0.5,0.5))
		if not await ride(pair[0],PLG.STATION,"maokong",pair[1]):return
	if not check(await wait_for(func():return not alpha.snapshot.has(TEA.VIEW_KEY) and not beta.snapshot.has(TEA.PUBLIC_KEY)) and privacy_ok(everyone,tokens),"Back in maokong: no tea view, board or record reaches clients"):return
	var saved:=raw_json(host)
	var loaded:=reload(host)
	if not check(loaded!=null and loaded.state.players.size()==2 and same(loaded.state.get(TEA.KEY,{}),JSON.parse_string(saved)) and TEA.valid(loaded.state.get(TEA.KEY,{}),float(loaded.state.time)),"Save and load keep the shared record"):return
	var kept:bool=int(loaded.state.players[KA].inventory.get("mist_tea",0))==1 and int(loaded.state.players[KA].inventory.get(TEA.REWARD,0))==1 and int(loaded.state.players[KB].inventory.get(TEA.REWARD,0))==1
	var view_a:Dictionary=TEA.view(loaded.state[TEA.KEY],KA,float(loaded.state.time))
	if not check(kept and same(view_a.own_brew,[ans[0],ans[1],1]) and view_a.claimed and view_a.gallery_count==2,"Loaded world keeps leaf count, mats, brews and claims"):return
	finish(0)
