extends "res://tests/test_pingxi_wish_night_session.gd"
## 美濃白玉蘿蔔日的伺服器整合：真實 loopback WS 專服（同機）+ 四個隔離 client Session。
##
## DISCLOSURE (preseeded fixtures, not played through): picnic=true. Four players are created with World.add_player and
## given the salt-letter access chain through test_dongshi_harbor_session.seed_salt_access (the same fixture the Beimen
## tasting session uses), so World.SALT_PAN.route_open(state, token) reads .letter == true for all four.
## Alpha, Beta and Gamma are written straight into region "meinong" with travel_book.visited={home,yingge,tianwei,beimen,
## meinong} (nobody rides the route); Delta stays at home (the "other region" viewer). The world clock starts on winter
## day index 45 of year 1 (radish year 0), 08:20. A seeded stone stove stands at a home cell; Alpha and Gamma carry exactly
## 2 radish + 1 sea_salt (the dried-radish recipe cost) and nothing else of that kind.
## Everything else goes through the real Session.perform path and World save/load: pull/sort/deliver/claim/taste,
## refusals, the shared record, each client's private view, the persisted recipe flag and the real "queue_cook".
## Host-side shortcuts, all explicit: the world clock is advanced by writing host.world.state.time (forward only);
## players are posed by writing region/x/y on the host (walking is not under test; the sender's own pose is what the
## server must judge); mine_energy is written before each taste to observe the +20 / cap-100 rule.
## The fixture save is the per-process user:// temp file removed in finish(); no player save is read or written.
## Extras are the literals "pull:N", "sort:SIZE", "deliver:soup|dry", "taste", "claim"; a blank extra is never sent.
const RADISH=World.MEINONG_DAY
const FARM=World.MEINONG_FARM
const FIXTURE=preload("res://tests/test_dongshi_harbor_session.gd")
const TA:="meinong-radish-alpha-7m3q"
const TB:="meinong-radish-beta-2x9d"
const TC:="meinong-radish-gamma-5k8w"
const TD:="meinong-radish-delta-4v6h"
const SIZES:=["small","medium","large"]
const STOVE_CELL:=Vector2i(36,34)
var stove_block:="not-run"

func finish(code:int)->void:
	for index in range(sessions.size()-1,-1,-1):
		if not sessions[index].shutting_down:sessions[index].shutdown()
	for suffix in ["",".bak",".tmp",".bak.staged"]:
		if FileAccess.file_exists(path+suffix):DirAccess.remove_absolute(path+suffix)
	print("MEINONG_RADISH_DAY_SESSION checks=%d exit=%d cooking=%s"%[checks,code,stove_block])
	quit(code)

func day_json(host:Session)->String:
	return JSON.stringify(host.world.state.get(RADISH.KEY,{}))

func day_record(host:Session)->Dictionary:
	var raw:Variant=host.world.state.get(RADISH.KEY,{})
	return raw if raw is Dictionary else {"invalid":true}

func mview(session:Session)->Dictionary:
	var raw:Variant=session.snapshot.get(RADISH.VIEW_KEY,{})
	return raw if raw is Dictionary else {}

func spot_of(site:String)->Vector2:
	return Vector2(FARM.SITES[site])+Vector2(0.5,0.5)

func all_at(viewers:Array,t:float)->bool:
	for viewer in viewers:
		if snap_time(viewer)<t:return false
	return true

## Advance the host clock (forward only) and wait until every client's snapshot has reached it.
func sync_to(host:Session,t:float,viewers:Array)->bool:
	if float(host.world.state.time)>t:return false
	host.world.state.time=t
	return await wait_for(func():return all_at(viewers,t))

## Pose the sender beside `site` and send `extra` for that same site cell.
func work(host:Session,who:Session,token:String,site:String,extra:String)->Dictionary:
	place(host,token,spot_of(site))
	return await act(who,RADISH.ACTION,FARM.SITES[site],extra)

## Plot index of `size` in patch 0 (甲田) or 1 (乙田) for the radish year.
func pidx(year:int,patch:int,size:String)->int:
	var lay:Array=RADISH.layout(year)
	for i in 3:
		if lay[patch*3+i]==size:return patch*3+i
	return -1

func energy(host:Session,token:String)->int:
	return int(host.world.state.players[token].get("mine_energy",-1))

func stock(host:Session,token:String,item:String)->int:
	return int(host.world.state.players[token].inventory.get(item,0))

func knows(host:Session,token:String)->bool:
	return World.has_recipe(host.world.state.players[token],World.MEINONG_DISH)

func stove(host:Session)->Dictionary:
	host.world.switch_region(World.REGIONS.HOME)
	var raw:Variant=host.world.state.objects.get(World.key(STOVE_CELL),{})
	return raw if raw is Dictionary else {}

## No raw record, no recipe/meal fields and no token of any player in anything a client can see.
func privacy_ok(viewers:Array,tokens:Array)->bool:
	for viewer in viewers:
		if viewer.snapshot.has(RADISH.KEY):return false
		var text:String=JSON.stringify(viewer.snapshot)
		for token in tokens:
			if text.contains(token):return false
		var seen:Dictionary=viewer.snapshot.get("players",{})
		for id in seen:
			var entry:Dictionary=seen[id]
			if entry.has(RADISH.KEY) or entry.has(RADISH.VIEW_KEY) or entry.has(World.MEINONG_RECIPE_FLAG) or entry.has("meinong_meal_year"):return false
			if id!=viewer.own_id and entry.has("inventory"):return false
	return true

func run()->void:
	var t_wait:=stamp(1,45,500.0) # 08:20, before opening
	var t_open:=stamp(1,45,600.0) # 10:00
	var t_pre:=stamp(1,45,1000.0) # 16:40, before the shared meal
	var t_meal:=stamp(1,45,1090.0) # 18:10
	var t_y2:=stamp(2,46,600.0) # next radish year, replay day, 10:00
	# ---- Contract ----
	if not check(RADISH.ACTION=="meinong_radish_day" and RADISH.KEY=="meinong_radish_day" and RADISH.VIEW_KEY=="own_meinong_radish_day" and FARM.REGION=="meinong" and RADISH.REGION==FARM.REGION and World.MEINONG_DISH=="meinong_dried_radish" and World.MEINONG_RECIPE_FLAG=="meinong_dry_recipe","Contract: World.MEINONG_DAY/.MEINONG_FARM/.MEINONG_DISH/.MEINONG_RECIPE_FLAG keys"):return
	if not check(RADISH.calendar(t_wait).phase=="waiting" and RADISH.calendar(t_open).phase=="open" and RADISH.calendar(t_pre).phase=="open" and RADISH.calendar(t_meal).phase=="open" and int(RADISH.calendar(t_open).year)==0 and RADISH.calendar(t_y2).phase=="replay" and int(RADISH.calendar(t_y2).year)==1 and RADISH.layout(0)!=RADISH.layout(1),"Contract: 08:20 waiting, 10:00/16:40/18:10 open in year 0, next year day 46 is a replay with a new layout"):return
	var sites_ok:=true
	for site in FARM.ORDER:
		if FARM.blocked(spot_of(site)):sites_ok=false
	if not check(sites_ok and spot_of("soup").distance_to(spot_of("dry"))>FARM.REACH and spot_of("soup").distance_to(spot_of("sort"))>FARM.REACH and spot_of("patch_a").distance_to(spot_of("patch_b"))>FARM.REACH and spot_of("sort").distance_to(spot_of("dry"))>FARM.REACH,"Fixture poses: every site pose is walkable and reaches only its own site"):return
	# ---- Fixture ----
	var fixture:=World.new()
	fixture.save_path=path
	fixture.state.picnic=true
	fixture.state.time=t_wait
	for token in [TA,TB,TC,TD]:fixture.add_player(token,"美濃客")
	FIXTURE.seed_salt_access(fixture,[TA,TB,TC,TD])
	for token in [TA,TB,TC]:
		var person:Dictionary=fixture.state.players[token]
		person.region=FARM.REGION
		for stop in ["yingge","tianwei","beimen",FARM.REGION]:person.travel_book.visited[stop]=true
		person.x=FARM.ARRIVAL.x
		person.y=FARM.ARRIVAL.y
	for token in [TA,TC]:
		fixture.state.players[token].inventory.radish=2
		fixture.state.players[token].inventory.sea_salt=1
	fixture.state.objects[World.key(STOVE_CELL)]={"type":"stove","owner":TA,"items":{}}
	var bare:=World.new()
	bare.add_player("meinong-radish-bare","路人")
	if not check(World.SALT_PAN.route_open(fixture.state,TA) and World.SALT_PAN.route_open(fixture.state,TB) and World.SALT_PAN.route_open(fixture.state,TC) and World.SALT_PAN.route_open(fixture.state,TD) and not World.SALT_PAN.route_open(bare.state,"meinong-radish-bare"),"Fixture: all four hold the salt letter; a fresh player does not"):return
	if not check(World.TRANSIT.valid(fixture.state.players[TA].travel_book) and World.TRANSIT.valid(fixture.state.players[TD].travel_book) and fixture.save(),"Save a picnic world with three players on the Meinong farm and one at home"):return
	var seeded:=World.new()
	if not check(seeded.load_world(path) and seeded.state.players.size()==4 and seeded.state.players[TA].region==FARM.REGION and seeded.state.players[TD].region==World.REGIONS.HOME and absf(float(seeded.state.time)-t_wait)<1.0 and World.SALT_PAN.route_open(seeded.state,TC),"Fixture loads: three in meinong, one at home, clock at winter 45 08:20, salt letters intact"):return
	var port:=free_port()
	if not check(port>0,"Allocate a loopback port"):return
	var host:=make_session("RadishHost","radish-host")
	if not check(host.host(port,"美濃",path,ROOM,"127.0.0.1",true,"websocket")==OK and host.world.save_path==path,"Start the dedicated WS room on the fixture"):return
	var address:="ws://127.0.0.1:%d"%port
	var alpha:=make_session("Alpha",TA)
	var beta:=make_session("Beta",TB)
	var gamma:=make_session("Gamma",TC)
	var delta:=make_session("Delta",TD)
	if not check(alpha.join(address,port,"美濃客",ROOM)==OK and beta.join(address,port,"美濃客",ROOM)==OK and gamma.join(address,port,"美濃客",ROOM)==OK and delta.join(address,port,"美濃客",ROOM)==OK,"Join four isolated clients"):return
	var farmers:=[alpha,beta,gamma]
	var everyone:=[alpha,beta,gamma,delta]
	var tokens:=[TA,TB,TC,TD]
	if not check(await wait_for(func():return not alpha.own_id.is_empty() and not beta.own_id.is_empty() and not gamma.own_id.is_empty() and not delta.own_id.is_empty() and region_of(alpha)==FARM.REGION and region_of(beta)==FARM.REGION and region_of(gamma)==FARM.REGION and region_of(delta)==World.REGIONS.HOME and not mview(alpha).is_empty() and not mview(beta).is_empty() and not mview(gamma).is_empty()),"Three clients are in meinong with a private radish view; Delta is at home"):return
	var players:Dictionary=host.world.state.players
	if not check(players.size()==4 and alpha.own_id!=beta.own_id and beta.own_id!=gamma.own_id,"Host holds exactly four players"):return
	var view_keys:=["carry","claimed","delivered","eligible","meal","phase","plots","shared","sorted","tasted","year"]
	var first:=mview(alpha).keys()
	first.sort()
	if not check(first==view_keys and mview(alpha).phase=="waiting" and mview(alpha).plots==RADISH.layout(0) and mview(alpha).carry==[] and mview(alpha).delivered=="" and mview(alpha).meal==false and mview(alpha).tasted==false,"Alpha's fresh view: documented keys, waiting, year-0 layout, nothing carried or tasted"):return
	# ---- Before 09:00 nothing works ----
	var before_open:=day_json(host)
	var early:Dictionary=await work(host,alpha,TA,"patch_a","pull:%d"%pidx(0,0,"small"))
	if not check(early.get("ok")==false and day_json(host)==before_open,"Refused: pull at 08:20 (%s); record untouched"%early.get("message","")):return
	# ---- Open at 10:00 ----
	if not check(await sync_to(host,t_open,everyone),"Clock to 10:00 for every client"):return
	if not check(await wait_for(func():return mview(alpha).get("phase","")=="open" and mview(beta).get("phase","")=="open" and mview(gamma).get("phase","")=="open"),"Every farm view is in the open phase"):return
	if not check(absf(snap_time(alpha)-snap_time(beta))<=3.0 and RADISH.calendar(snap_time(alpha)).phase==RADISH.calendar(snap_time(beta)).phase,"Both clients share the clock"):return
	var small_a:=pidx(0,0,"small")
	# Malformed extras are refused with the record untouched (a blank extra is deliberately never used).
	var bad_cases:Array=[["pull:9","patch_a"],["pull:x","patch_a"],["pull","patch_a"],["sort:tiny","sort"],["deliver:tea","dry"],["deliver","dry"],["dance","sort"],["taste:x","soup"]]
	for entry in bad_cases:
		var bad:Dictionary=await work(host,beta,TB,entry[1],entry[0])
		if not check(bad.get("ok")==false and day_json(host)==before_open,"Refused: Beta extra '%s' leaves the record untouched"%entry[0]):return
	# Sender position and target cell are judged for the sender.
	place(host,TA,spot_of("sort"))
	var far_pull:Dictionary=await act(alpha,RADISH.ACTION,FARM.SITES.patch_a,"pull:%d"%small_a)
	place(host,TA,spot_of("patch_b"))
	var other_patch:Dictionary=await act(alpha,RADISH.ACTION,FARM.SITES.patch_a,"pull:%d"%small_a)
	place(host,TA,spot_of("patch_a"))
	var wrong_cell:Dictionary=await act(alpha,RADISH.ACTION,FARM.SITES.patch_b,"pull:%d"%small_a)
	var wrong_patch:Dictionary=await act(alpha,RADISH.ACTION,FARM.SITES.patch_a,"pull:%d"%pidx(0,1,"small"))
	if not check(far_pull.get("ok")==false and other_patch.get("ok")==false and wrong_cell.get("ok")==false and wrong_patch.get("ok")==false and day_json(host)==before_open,"Refused: pull from the wrong pose, wrong cell or the other patch's plot (%s)"%wrong_patch.get("message","")):return
	# ---- Alpha pulls each size in patch_a ----
	for size in SIZES:
		var pull:Dictionary=await work(host,alpha,TA,"patch_a","pull:%d"%pidx(0,0,size))
		if not check(pull.get("ok")==true,"Alpha pulls the %s radish in patch_a (%s)"%[size,pull.get("message","")]):return
	if not check(await wait_for(func():
		var carry:Array=mview(alpha).get("carry",[]).duplicate()
		carry.sort()
		return carry==["large","medium","small"]),"Alpha's own view shows all three sizes in hand"):return
	if not check(mview(beta).carry==[] and mview(gamma).carry==[] and mview(alpha).plots[small_a]=="","Others' views carry nothing; the pulled plot is blank for Alpha"):return
	if not check(await wait_for(func():return mview(beta).get("plots",[])[small_a]=="" and mview(gamma).get("plots",[])[small_a]==""),"The shared plots show the pulled plot as blank to everyone"):return
	# ---- Second player, same slot: refused ----
	var pulled:=day_json(host)
	var same_slot:Dictionary=await work(host,beta,TB,"patch_a","pull:%d"%small_a)
	if not check(same_slot.get("ok")==false and day_json(host)==pulled,"Refused: Beta pulls the slot Alpha already emptied (%s)"%same_slot.get("message","")):return
	# ---- Beta at the sort shed: cannot sort what Alpha holds; sorts his own pulls of every shared size ----
	var steal:Dictionary=await work(host,beta,TB,"sort","sort:small")
	if not check(steal.get("ok")==false and day_json(host)==pulled,"Refused: Beta cannot sort the radish in Alpha's hand (%s)"%steal.get("message","")):return
	for size in SIZES:
		var pull_b:Dictionary=await work(host,beta,TB,"patch_b","pull:%d"%pidx(0,1,size))
		if not check(pull_b.get("ok")==true,"Beta pulls the %s radish in patch_b (%s)"%[size,pull_b.get("message","")]):return
	for size in ["small","medium"]:
		var sort_b:Dictionary=await work(host,beta,TB,"sort","sort:%s"%size)
		if not check(sort_b.get("ok")==true,"Beta sorts %s at the shed (%s)"%[size,sort_b.get("message","")]):return
	var two_sorted:=day_json(host)
	var early_deliver:Dictionary=await work(host,alpha,TA,"dry","deliver:dry")
	if not check(early_deliver.get("ok")==false and day_json(host)==two_sorted,"Refused: delivery with only two sizes sorted (%s)"%early_deliver.get("message","")):return
	var duplicate_sort:Dictionary=await work(host,alpha,TA,"sort","sort:small")
	if not check(duplicate_sort.get("ok")==false and day_json(host)==two_sorted,"Refused: Alpha's duplicate small is not sorted again (%s)"%duplicate_sort.get("message","")):return
	var sort_large:Dictionary=await work(host,beta,TB,"sort","sort:large")
	if not check(sort_large.get("ok")==true,"Beta sorts the last size (%s)"%sort_large.get("message","")):return
	if not check(await wait_for(func():
		var sorted:Dictionary=mview(gamma).get("sorted",{})
		return sorted.get("small",0)==1 and sorted.get("medium",0)==1 and sorted.get("large",0)==1 and mview(beta).get("carry",[1])==[]),"Every client sees all three sizes sorted; Beta's hand is empty"):return
	var all_sorted:=day_json(host)
	var more_pull:Dictionary=await work(host,beta,TB,"patch_b","pull:%d"%pidx(0,1,"small"))
	var more_sort:Dictionary=await work(host,alpha,TA,"sort","sort:medium")
	if not check(more_pull.get("ok")==false and more_sort.get("ok")==false and day_json(host)==all_sorted,"Refused: no more pulling or sorting once every size is sorted"):return
	# ---- Before delivery nothing can be claimed or tasted ----
	var claim_early:Dictionary=await work(host,alpha,TA,"dry","claim")
	var taste_early:Dictionary=await work(host,alpha,TA,"soup","taste")
	if not check(claim_early.get("ok")==false and taste_early.get("ok")==false and not knows(host,TA) and day_json(host)==all_sorted,"Refused: claim before delivery and taste with nothing delivered (%s)"%taste_early.get("message","")):return
	# ---- Alpha delivers dry; the destination pose is judged ----
	place(host,TA,spot_of("dry"))
	var deliver_wrong:Dictionary=await act(alpha,RADISH.ACTION,FARM.SITES.soup,"deliver:dry")
	var deliver_soup_at_dry:Dictionary=await act(alpha,RADISH.ACTION,FARM.SITES.dry,"deliver:soup")
	if not check(deliver_wrong.get("ok")==false and deliver_soup_at_dry.get("ok")==false and day_json(host)==all_sorted,"Refused: delivery at the wrong cell or to a destination whose site is elsewhere"):return
	var delivered:Dictionary=await act(alpha,RADISH.ACTION,FARM.SITES.dry,"deliver:dry")
	if not check(delivered.get("ok")==true and day_record(host).get("delivered")=="dry" and RADISH.valid(day_record(host),float(host.world.state.time)),"Alpha delivers dry (%s)"%delivered.get("message","")):return
	var after_delivery:=day_json(host)
	var again:Dictionary=await work(host,beta,TB,"soup","deliver:soup")
	if not check(again.get("ok")==false and day_json(host)==after_delivery,"Refused: a second delivery to the soup"):return
	if not check(await wait_for(func():return mview(gamma).get("delivered","")=="dry" and mview(alpha).get("eligible",false)==true and mview(beta).get("eligible",false)==true),"Clients see the public delivery; both contributors are eligible"):return
	if not check(mview(gamma).eligible==false and mview(gamma).claimed==false and mview(gamma).carry==[],"The spectator is not eligible and carries nothing"):return
	# ---- Claim: contributors only, once each, recipe flag stays private ----
	var gamma_claim:Dictionary=await work(host,gamma,TC,"dry","claim")
	if not check(gamma_claim.get("ok")==false and not knows(host,TC) and day_json(host)==after_delivery,"Refused: Gamma never helped, so no claim (%s)"%gamma_claim.get("message","")):return
	place(host,TA,spot_of("sort"))
	var claim_far:Dictionary=await act(alpha,RADISH.ACTION,FARM.SITES.sort,"claim")
	if not check(claim_far.get("ok")==false and not knows(host,TA) and day_json(host)==after_delivery,"Refused: claim at the sort shed, which is neither dry nor soup"):return
	var claim_a:Dictionary=await work(host,alpha,TA,"dry","claim")
	var claim_b:Dictionary=await work(host,beta,TB,"dry","claim")
	if not check(claim_a.get("ok")==true and claim_b.get("ok")==true and str(claim_a.get("message","")).contains("蘿蔔乾") and knows(host,TA) and knows(host,TB) and not knows(host,TC) and not knows(host,TD),"Alpha and Beta claim and learn the recipe; Gamma and Delta do not (%s)"%claim_a.get("message","")):return
	if not check(day_record(host).get("claimed",[]).size()==2 and players[TA].get(World.MEINONG_RECIPE_FLAG,false)==true and not players[TC].has(World.MEINONG_RECIPE_FLAG),"Two claims are on record; only the claimers carry the private flag"):return
	var claimed:=day_json(host)
	var claim_again:Dictionary=await work(host,alpha,TA,"dry","claim")
	if not check(claim_again.get("ok")==false and day_json(host)==claimed,"Refused: Alpha claims a second time"):return
	if not check(await wait_for(func():return mview(alpha).get("claimed",false)==true and mview(beta).get("claimed",false)==true and alpha.snapshot.get("own_meinong_recipe",false)==true and beta.snapshot.get("own_meinong_recipe",false)==true),"Alpha and Beta see their own claim and recipe"):return
	if not check(mview(gamma).claimed==false and not gamma.snapshot.has("own_meinong_recipe") and not delta.snapshot.has("own_meinong_recipe"),"Gamma and Delta see no recipe"):return
	# ---- Taste: not before 18:00, then +20 capped at 100, once per year ----
	players[TA].mine_energy=90
	players[TB].mine_energy=50
	if not check(await sync_to(host,t_pre,everyone),"Clock to 16:40 for every client"):return
	if not check(await wait_for(func():return mview(alpha).get("delivered","")=="dry" and mview(alpha).get("meal",true)==false),"Delivered but before 18:00: no shared meal yet"):return
	var early_taste:Dictionary=await work(host,alpha,TA,"soup","taste")
	if not check(early_taste.get("ok")==false and energy(host,TA)==90 and mview(alpha).tasted==false,"Refused: taste at 16:40 (%s); energy unchanged"%early_taste.get("message","")):return
	if not check(await sync_to(host,t_meal,everyone),"Clock to 18:10 for every client"):return
	if not check(await wait_for(func():return mview(alpha).get("meal",false)==true and mview(beta).get("meal",false)==true and mview(gamma).get("meal",false)==true),"The shared meal opens for everyone after 18:00"):return
	var wrong_taste:Dictionary=await work(host,alpha,TA,"dry","taste")
	place(host,TA,spot_of("dry"))
	var far_taste:Dictionary=await act(alpha,RADISH.ACTION,FARM.SITES.soup,"taste")
	var arg_taste:Dictionary=await work(host,alpha,TA,"soup","taste:x")
	if not check(wrong_taste.get("ok")==false and far_taste.get("ok")==false and arg_taste.get("ok")==false and energy(host,TA)==90,"Refused: taste from the wrong pose or with an argument; energy unchanged"):return
	var taste_a:Dictionary=await work(host,alpha,TA,"soup","taste")
	var taste_b:Dictionary=await work(host,beta,TB,"soup","taste")
	if not check(taste_a.get("ok")==true and taste_b.get("ok")==true and energy(host,TA)==100 and energy(host,TB)==70,"Taste: Alpha 90 -> 100 (capped), Beta 50 -> 70 (+20) (%s)"%taste_a.get("message","")):return
	var retaste:Dictionary=await work(host,alpha,TA,"soup","taste")
	if not check(retaste.get("ok")==false and energy(host,TA)==100 and str(retaste.get("message","")).contains("喝過"),"Refused: a second bowl in the same year (%s)"%retaste.get("message","")):return
	players[TB].mine_energy=10
	var retaste_b:Dictionary=await work(host,beta,TB,"soup","taste")
	if not check(retaste_b.get("ok")==false and energy(host,TB)==10,"Refused: Beta's repeat bowl leaves energy untouched"):return
	if not check(await wait_for(func():return mview(alpha).get("tasted",false)==true and mview(beta).get("tasted",false)==true and mview(gamma).get("tasted",true)==false),"Views mark who tasted: Alpha and Beta yes, Gamma no"):return
	# ---- Region scope and privacy (year 1) ----
	if not check(mview(delta).is_empty() and not delta.snapshot.has(RADISH.VIEW_KEY) and not delta.snapshot.has("own_meinong_recipe"),"The home client gets no farm view and no recipe"):return
	var stray:Dictionary=await act(delta,RADISH.ACTION,FARM.SITES.patch_a,"pull:%d"%pidx(0,0,"medium"))
	if not check(stray.get("ok")==false and day_json(host)==claimed,"Refused: Delta, in another region, cannot touch the farm record (%s)"%stray.get("message","")):return
	if not check(privacy_ok(everyone,tokens),"Year 1: no raw %s record, recipe flag, meal field or token reaches any client"%RADISH.KEY):return
	for viewer in farmers:
		var view_text:String=JSON.stringify(mview(viewer))
		for token in tokens:
			if not check(not view_text.contains(token),"A farm view holds no player identity"):return
	# ---- Save round trip ----
	var saved:=reload(host)
	if not check(saved!=null and saved.state.players.size()==4,"Host saves and the file reloads with four players"):return
	if not check(RADISH.valid(saved.state.get(RADISH.KEY,{}),float(saved.state.time)) and saved.state.get(RADISH.KEY,{}).get("delivered")=="dry" and saved.state.get(RADISH.KEY,{}).get("claimed",[]).size()==2,"Reload keeps a valid delivered record with two claims"):return
	if not check(World.has_recipe(saved.state.players[TA],World.MEINONG_DISH) and World.has_recipe(saved.state.players[TB],World.MEINONG_DISH) and not World.has_recipe(saved.state.players[TC],World.MEINONG_DISH) and int(saved.state.players[TA].get("meinong_meal_year",-1))==0,"Reload keeps the recipe for the claimers only, and Alpha's tasted year"):return
	# ---- Year 2: replay day, completed through the soup ----
	if not check(await sync_to(host,t_y2,everyone),"Clock to the next radish year, replay day 46"):return
	if not check(await wait_for(func():return mview(alpha).get("year",-1)==1 and mview(beta).get("year",-1)==1 and mview(gamma).get("year",-1)==1 and mview(gamma).get("phase","")=="replay"),"Every farm view reaches year 1 in the replay phase"):return
	if not check(mview(gamma).plots==RADISH.layout(1) and mview(gamma).delivered=="" and mview(gamma).meal==false and mview(alpha).claimed==false and mview(alpha).tasted==false and mview(alpha).eligible==false,"A new year starts fresh: new layout, nothing delivered, no meal, claim and taste reset"):return
	if not check(knows(host,TA) and knows(host,TB) and not knows(host,TC),"The recipe persists into the next year, still only for the claimers"):return
	var no_meal:Dictionary=await work(host,gamma,TC,"soup","taste")
	if not check(no_meal.get("ok")==false,"Refused: no meal before something is delivered in the new year (%s)"%no_meal.get("message","")):return
	for size in SIZES:
		var pull2:Dictionary=await work(host,beta,TB,"patch_a","pull:%d"%pidx(1,0,size))
		if not check(pull2.get("ok")==true,"Year 2: Beta pulls the %s radish in patch_a (%s)"%[size,pull2.get("message","")]):return
	for size in SIZES:
		var sort2:Dictionary=await work(host,alpha,TA,"sort","sort_shared:%s"%size)
		if not check(sort2.get("ok")==true,"Year 2: Alpha sorts Beta’s shared %s (%s)"%[size,sort2.get("message","")]):return
	if not check(await wait_for(func():return mview(beta).get("carry",[1]).is_empty() and mview(alpha).get("sorted",{}).values().count(1)==3),"Year 2: shared sorting clears Beta’s basket on both clients"):return
	var deliver2:Dictionary=await work(host,beta,TB,"soup","deliver:soup")
	if not check(deliver2.get("ok")==true and day_record(host).get("delivered")=="soup" and int(day_record(host).get("year",-1))==1 and RADISH.valid(day_record(host),float(host.world.state.time)),"Year 2: Beta completes the replay through the soup (%s)"%deliver2.get("message","")):return
	var claim2:Dictionary=await work(host,beta,TB,"soup","claim")
	if not check(claim2.get("ok")==true and day_record(host).get("claimed",[]).size()==1 and knows(host,TB),"Year 2: Beta claims again and keeps the recipe (%s)"%claim2.get("message","")):return
	# ---- The spectator sees the outcome and may taste, but learns no recipe ----
	if not check(await wait_for(func():return mview(gamma).get("delivered","")=="soup" and mview(gamma).get("meal",false)==true and mview(alpha).get("delivered","")=="soup"),"Year 2: the spectator and Alpha see the soup delivery and the meal"):return
	var view_c:=mview(gamma)
	var sorted_c:Dictionary=view_c.sorted
	if not check(sorted_c.small==1 and sorted_c.medium==1 and sorted_c.large==1 and view_c.carry==[] and view_c.eligible==false and view_c.claimed==false and view_c.phase=="replay" and view_c.year==1,"Year 2: Gamma's view shows the public outcome but nothing earned"):return
	var gamma_claim2:Dictionary=await work(host,gamma,TC,"soup","claim")
	var gamma_deliver:Dictionary=await work(host,gamma,TC,"soup","deliver:dry")
	if not check(gamma_claim2.get("ok")==false and gamma_deliver.get("ok")==false and not knows(host,TC),"Year 2: Gamma can neither claim nor deliver again"):return
	players[TC].mine_energy=60
	players[TA].mine_energy=40
	var taste_c:Dictionary=await work(host,gamma,TC,"soup","taste")
	var taste_a2:Dictionary=await work(host,alpha,TA,"soup","taste")
	if not check(taste_c.get("ok")==true and energy(host,TC)==80 and taste_a2.get("ok")==true and energy(host,TA)==60,"Year 2: the spectator tastes (60 -> 80) and Alpha tastes again in the new year (40 -> 60)"):return
	var retaste_c:Dictionary=await work(host,gamma,TC,"soup","taste")
	if not check(retaste_c.get("ok")==false and energy(host,TC)==80 and not knows(host,TC) and not players[TC].has(World.MEINONG_RECIPE_FLAG),"Year 2: the spectator's repeat is refused and no recipe appears"):return
	if not check(await wait_for(func():return mview(gamma).get("tasted",false)==true and mview(alpha).get("tasted",false)==true) and not gamma.snapshot.has("own_meinong_recipe"),"Year 2: Gamma's view says tasted, still without a recipe"):return
	if not check(privacy_ok(everyone,tokens),"Year 2: no raw record, recipe flag, meal field or token reaches any client"):return
	# ---- Cooking at the home stove: the recipe gates it, then it queues for real ----
	for pair in [[gamma,TC],[alpha,TA]]:
		var who:Session=pair[0]
		var token:String=pair[1]
		players[token].region=World.REGIONS.HOME
		if not check(await wait_for(func():return region_of(who)==World.REGIONS.HOME),"%s is posed at home by the host (explicit)"%token):return
		if token==TC and not check(not who.snapshot.has(RADISH.VIEW_KEY),"Region-scoped: the home snapshot carries no farm view"):return
		place(host,token,Vector2(STOVE_CELL)+Vector2(1.5,0.5))
		var cook:Dictionary=await act(who,"queue_cook",STOVE_CELL,World.MEINONG_DISH)
		if token==TC:
			if not check(cook.get("ok")==false and not stove(host).has("cooking") and stock(host,TC,"radish")==2 and stock(host,TC,"sea_salt")==1,"Refused: Gamma has the materials but not the recipe (%s); stock and stove unchanged"%cook.get("message","")):return
		else:
			if not check(cook.get("ok")==true and stove(host).has("cooking") and not World.cooking_idle(stove(host)) and JSON.stringify(stove(host).cooking).contains(World.MEINONG_DISH) and stock(host,TA,"radish")==0 and stock(host,TA,"sea_salt")==0,"Alpha queues the dried radish at the home stove (%s); materials are spent"%cook.get("message","")):return
	stove_block="queued %s at %s"%[World.MEINONG_DISH,STOVE_CELL]
	if not check(await wait_for(func():return alpha.snapshot.get("own_meinong_recipe",false)==true) and not alpha.snapshot.has(RADISH.VIEW_KEY),"At home Alpha still sees the recipe and no farm view"):return
	# ---- Final round trip ----
	var final:=reload(host)
	if not check(final!=null and final.state.players.size()==4,"Final save reloads with four players"):return
	var final_now:=float(final.state.time)
	if not check(RADISH.valid(final.state.get(RADISH.KEY,{}),final_now) and final.state.get(RADISH.KEY,{}).get("delivered")=="soup" and int(final.state.get(RADISH.KEY,{}).get("year",-1))==1,"Final reload: a valid year-1 soup record"):return
	if not check(final.state.players[TA].get(World.MEINONG_RECIPE_FLAG,false)==true and final.state.players[TB].get(World.MEINONG_RECIPE_FLAG,false)==true and World.has_recipe(final.state.players[TA],World.MEINONG_DISH) and World.has_recipe(final.state.players[TB],World.MEINONG_DISH),"Final reload: the learned recipe survives for Alpha and Beta"):return
	if not check(not World.has_recipe(final.state.players[TC],World.MEINONG_DISH) and not World.has_recipe(final.state.players[TD],World.MEINONG_DISH),"Final reload: Gamma and Delta still have no recipe"):return
	if not check(int(final.state.players[TC].get("meinong_meal_year",-1))==1 and int(final.state.players[TA].get("meinong_meal_year",-1))==1,"Final reload: the tasted year persists"):return
	var queued_stove:Variant=final.state.objects.get(World.key(STOVE_CELL),{})
	if not check(queued_stove is Dictionary and (queued_stove as Dictionary).has("cooking") and JSON.stringify(queued_stove.cooking).contains(World.MEINONG_DISH),"Final reload: the queued dried-radish job is still on the stove"):return
	var ready_at := float(host.world.state.time)+float(World.RECIPES[World.MEINONG_DISH].time)+1.0
	if not check(await sync_to(host,ready_at,everyone),"Advance the real queue until the dish is ready"):return
	var dried:Dictionary=await act(alpha,"claim_cook",STOVE_CELL,"")
	if not check(dried.get("ok")==true and stock(host,TA,World.MEINONG_DISH)==2,"Alpha claims two servings of dried radish from the home stove"):return
	stove_block="cooked and claimed two %s at %s"%[World.MEINONG_DISH,STOVE_CELL]
	finish(0)
