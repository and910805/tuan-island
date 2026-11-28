extends "res://tests/network_egg_basket.gd"
## 田尾・花車散步日 的伺服器整合：真實 loopback WS 專服 + 兩位隔離 client Session
## （模式同 test_tea_travel_exhibit_session.gd，輔助函式沿用 network_egg_basket.gd）。
##
## Contract: World.FLOWER_PARADE ACTION/KEY/VIEW_KEY/KEEPSAKE, World.FLOWER_PARADE_VENUE CELLS board/cart/finish.
## Every action is acted at World.FLOWER_PARADE_VENUE.CELLS[station]; extra = "<kind>[:<arg>]".
##
## DISCLOSURE (preseeded fixtures, not played through):
##  - Offline World: chapter one flags written directly; both actors get a completed TeaCeramics comparison and a
##    COMPLETE FlowerNursery record (own_record(state,token).complete == true, built to satisfy FlowerNursery.valid:
##    letter/intro/planted/harvested/saved/shipped/complete + a completed public garden with both as contributors).
##    Both start in region "tianwei" with NO bluebell/orange_blossom/chime_herb, no keepsake, no flower_parade record.
##    Saved and SaveSchema-validated.
##  - Clock: state.time seeded to 11*1440+17*60+20 (spring day 12, 17:20) BEFORE the host starts; never written afterwards.
##    The ride's ten game minutes are really waited out (server ticks one game minute per second).
##  - Positions: written on host.world.state.players[token].x/y before every request (nobody walks).
##  - Furniture / wrong calendar day / wrong region checks use a SEPARATE offline World loaded from the saved room file
##    (World.act directly, never saved), not a third network client.
const Schema=preload("res://scripts/save_schema.gd")
const M=World.FLOWER_PARADE
const Venue=World.FLOWER_PARADE_VENUE
const Nursery=World.FLOWER_NURSERY
const ALPHA:="flower-parade-alpha-4h8s"
const BETA:="flower-parade-beta-9j2q"
const START_TIME:=16880.0 # 11*1440+17*60+20
const BASIC:=["bluebell","orange_blossom","chime_herb"]
const RIDE_MINUTES:=10.0
var completions:Dictionary={}
var offline_seq:=0

func finish(code:int)->void:
	for index in range(sessions.size()-1,-1,-1):
		if not sessions[index].shutting_down:sessions[index].shutdown()
	for suffix in ["",".bak",".tmp",".bak.staged"]:
		if FileAccess.file_exists(path+suffix):DirAccess.remove_absolute(path+suffix)
	print("FLOWER_PARADE_SESSION checks=%d exit=%d"%[checks,code])
	quit(code)

# ---------------------------------------------------------------- fixture --

func centre(cell:Vector2i)->Vector2:
	return Vector2(cell)+Vector2(0.5,0.5)

func place(world:World,token:String,spot:Vector2)->void:
	world.state.players[token].x=spot.x
	world.state.players[token].y=spot.y

func seed_world()->bool:
	var w:=World.new()
	w.save_path=path
	w.state.picnic=true
	w.state.board=true
	w.state.chapter_one={"shipped":true,"watered":true,"harvests":{},"starter_claims":{}}
	w.state.time=START_TIME
	var nursery:Dictionary=Nursery.fresh()
	var garden:Dictionary=nursery.garden
	garden.given=Nursery.GARDEN_NEEDS.duplicate(true)
	garden.complete=true
	garden.completed_at=100.0
	var total:=0
	for item in Nursery.GARDEN_NEEDS:total+=int(Nursery.GARDEN_NEEDS[item])
	garden.contributors={ALPHA:total/2,BETA:total-total/2}
	for token in [ALPHA,BETA]:
		w.add_player(token,"花車客")
		var tea:Dictionary=World.TEA_CERAMICS.FRESH.duplicate(true)
		tea.merge({"intro":true,"potter":true,"reused":true,"reuse_count":1,"trials":{"jar":true,"fiber":true},"tea_discussed":true,"comparison_complete":true},true)
		w.state.tea_ceramics.players[token]=tea
		for stop in ["maokong","yingge","tianwei"]:w.state.players[token].travel_book.visited[stop]=true
		var rec:Dictionary=Nursery.FRESH.duplicate(true)
		for field in ["letter","intro","shipped","complete"]:rec[field]=true
		for kind in Nursery.FLOWERS:
			rec.planted[kind]=true
			rec.harvested[kind]=1
			rec.saved[kind]=true
		nursery.players[token]=rec
		var p:Dictionary=w.state.players[token]
		p["region"]="tianwei"
		p["x"]=centre(Venue.CELLS.board).x
		p["y"]=centre(Venue.CELLS.board).y
		for item in BASIC+[str(M.KEEPSAKE)]:p.inventory.erase(item)
	w.state.flower_nursery=nursery
	w.state.erase(M.KEY)
	w.active_tokens.clear()
	if not w.save():return false
	var parsed:Variant=JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed is Dictionary and not parsed.has(M.KEY) and Schema.validate(parsed,World.CROPS,World.BUILD,World.RECIPES,World.SIZE,World.TREE_TIME)

# ---------------------------------------------------------------- helpers --

func own(session:Session)->Dictionary:
	var value:Variant=session.snapshot.get(M.VIEW_KEY,{})
	return value if value is Dictionary else {}

func held(session:Session)->int:
	return int(session.snapshot.get("players",{}).get(session.own_id,{}).get("inventory",{}).get(M.KEEPSAKE,0))

func free_port()->int:
	var listener:=TCPServer.new()
	if listener.listen(0,"127.0.0.1")!=OK:return 0
	var port:=listener.get_local_port()
	listener.stop()
	return port

func record(host:Session)->Dictionary:
	var raw:Variant=host.world.state.get(M.KEY,{})
	return raw if raw is Dictionary else {}

func bag(host:Session,token:String)->Dictionary:
	return host.world.state.players[token].inventory

func count(host:Session,token:String,item:String)->int:
	return int(bag(host,token).get(item,0))

func flowers(session:Session)->Dictionary:
	var v:Variant=own(session).get("flowers",{})
	return v if v is Dictionary else {}

func stage(session:Session)->String:
	return str(own(session).get("stage",""))

func send_raw(session:Session,cell:Vector2i,extra:String)->Dictionary:
	await create_timer(0.12).timeout # stay under the server's 12 requests/second limit
	var sequence:=session.perform(M.ACTION,cell,extra)
	if not await wait_for(func():return completions[session].has(sequence)):return {"ok":null}
	return completions[session][sequence]

func act(host:Session,session:Session,token:String,station:String,extra:String)->bool:
	place(host.world,token,centre(Venue.CELLS[station]))
	return (await send_raw(session,Venue.CELLS[station],extra)).get("ok")==true

## Refused and the authoritative record plus both bags are byte-identical afterwards.
func refused(host:Session,session:Session,cell:Vector2i,extra:String,label:String)->bool:
	var before:=JSON.stringify([record(host),bag(host,ALPHA),bag(host,BETA)])
	var result:=await send_raw(session,cell,extra)
	return check(result.get("ok")==false and JSON.stringify([record(host),bag(host,ALPHA),bag(host,BETA)])==before,"Refused and unchanged: "+label)

func leak_free(viewers:Array,label:String)->bool:
	for viewer in viewers:
		var text:=JSON.stringify(viewer.snapshot)
		if not check(not viewer.snapshot.has(M.KEY) and not text.contains(ALPHA) and not text.contains(BETA),label+": no raw parade record or actor token in snapshot"):return false
		if not check(own(viewer).get("available")==true and not own(viewer).has("players") and not own(viewer).has("crews") and not own(viewer).has("claimed_by"),label+": own view carries no shared player table"):return false
	return true

## A fresh offline copy of the saved room, standing in `region`; never saved.
func offline(token:String,region:String)->World:
	var w:=World.new()
	if not w.load_world(path):return null
	w.state.players[token].region=region
	w.switch_region(region)
	return w

func offline_act(w:World,token:String,action:String,cell:Vector2i,extra:String)->Dictionary:
	offline_seq+=1
	return w.act(token,"fp-offline-%d"%offline_seq,action,cell,extra)

# -------------------------------------------------------------------- run --

func run()->void:
	if not check(M.ACTION=="flower_parade" and M.KEY=="flower_parade" and M.VIEW_KEY=="own_flower_parade" and str(M.KEEPSAKE)!="" and Venue.CHANGE_ACTION=="flower_cart_switch","Contract constants"):return
	if not check(Venue.CELLS.size()==3 and Venue.REACH>0.0 and Venue.CELLS.board==Vector2i(16,25) and Venue.CELLS.cart==Vector2i(30,22) and Venue.CELLS.finish==Vector2i(30,21) and Venue.REGION=="tianwei","Venue cells"):return
	if not check(seed_world(),"Seed complete nursery for both, both in Tianwei with no flowers, spring day 12 17:20; SaveSchema accepts"):return
	if not check(Nursery.own_record(World.new().state,ALPHA).complete==false,"Sanity: an unknown actor is not nursery-complete"):return
	var port:=free_port()
	if not check(port>0,"Allocate a loopback port"):return
	var host:=make_session("ParadeHost","parade-host")
	if not check(host.host(port,"花車散步日",path,ROOM,"127.0.0.1",true,"websocket")==OK,"Start the dedicated WS room"):return
	var address:="ws://127.0.0.1:%d"%port
	var alpha:=make_session("Alpha",ALPHA)
	var beta:=make_session("Beta",BETA)
	for s in [alpha,beta]:
		completions[s]={}
		s.action_completed.connect(func(sequence:int,action:String,result:Dictionary):if action==M.ACTION:completions[s][sequence]=result)
	if not check(alpha.join(address,port,"花車客",ROOM)==OK and beta.join(address,port,"花車客",ROOM)==OK,"Join alpha and beta"):return
	if not check(await wait_for(func():return not own(alpha).is_empty() and not own(beta).is_empty()),"Both clients receive their own parade view"):return
	if not check(str(alpha.snapshot.get("region_id",""))=="tianwei" and str(beta.snapshot.get("region_id",""))=="tianwei","Both are in Tianwei"):return
	if not check(Nursery.own_record(host.world.state,ALPHA).complete==true and Nursery.own_record(host.world.state,BETA).complete==true,"Host: both nursery records complete"):return
	for s in [alpha,beta]:
		if not check(own(s).available==true and own(s).joined==false and own(s).starter==false and stage(s)=="idle" and own(s).earned==false and own(s).claimed==false,"Fresh view: available, not joined, idle"):return
		if not check(str(own(s).get("calendar",{}).get("phase",""))=="open" and int(own(s).get("calendar",{}).get("year",-1))==1,"Calendar is open, year 1"):return
	if not leak_free([alpha,beta],"Fresh"):return
	var board:Vector2i=Venue.CELLS.board
	var cart:Vector2i=Venue.CELLS.cart
	var finish_cell:Vector2i=Venue.CELLS.finish

	# ---- Refusals before joining (nothing written).
	place(host.world,ALPHA,centre(board))
	if not check(await refused(host,alpha,board,"starter","Starter before joining"),"Starter before join"):return
	place(host.world,ALPHA,centre(cart))
	if not check(await refused(host,alpha,cart,"add:bluebell","Add before joining"),"Add before join"):return
	if not check(await refused(host,alpha,cart,"start","Start before joining"),"Start before join"):return
	place(host.world,ALPHA,centre(finish_cell))
	if not check(await refused(host,alpha,finish_cell,"watch","Watch before joining"),"Watch before join"):return
	if not check(await refused(host,alpha,finish_cell,"claim","Claim before earning"),"Claim before earned"):return
	if not check(not host.world.state.has(M.KEY),"No parade record created by refusals"):return
	# Not in the correct location.
	place(host.world,ALPHA,centre(board)+Vector2(Venue.REACH+3.0,0.0))
	if not check(await refused(host,alpha,board,"join","Join from far away"),"Far join"):return
	place(host.world,ALPHA,centre(board))
	if not check(await refused(host,alpha,cart,"join","Join sent at the cart cell"),"Join at the cart"):return
	if not check(await refused(host,alpha,finish_cell,"join","Join sent at the finish cell"),"Join at the finish"):return
	if not check(await refused(host,alpha,Vector2i(0,0),"join","Join sent at a cell that is no station"),"Join at no station"):return
	place(host.world,ALPHA,centre(cart))
	if not check(await refused(host,alpha,board,"join","Join sent at the board while standing at the cart"),"Join out of reach of board"):return
	for bad in ["dance","","join:","join:x:y","add:","starter:","restart:"]:
		if not check(await refused(host,alpha,board,bad,"bad extra '%s' at the board"%bad),"bad extra"):return
	if not check(not host.world.state.has(M.KEY),"Still no parade record after location and extra refusals"):return

	# ---- Both join (separate players), take starters.
	if not check(await act(host,alpha,ALPHA,"board","join"),"Alpha joins at the board"):return
	if not check(await act(host,beta,BETA,"board","join"),"Beta joins at the board"):return
	if not check(await wait_for(func():return own(alpha).joined==true and own(beta).joined==true),"Both views show joined"):return
	# Not enough flowers: nobody has any yet.
	for item in BASIC:
		if not check(count(host,ALPHA,item)==0 and count(host,BETA,item)==0,"Both bags start with no "+item):return
	place(host.world,BETA,centre(cart))
	if not check(await refused(host,beta,cart,"add:bluebell","Add bluebell with an empty bag"),"Not enough bluebell"):return
	if not check(await refused(host,beta,cart,"add:orange_blossom","Add orange_blossom with an empty bag"),"Not enough orange_blossom"):return
	if not check(await refused(host,beta,cart,"add:chime_herb","Add a flower the theme does not need"),"Unneeded flower"):return
	for bad in ["add","add:rose","add:BLUEBELL","dance"]:
		if not check(await refused(host,beta,cart,bad,"bad cart extra '%s'"%bad),"bad cart extra"):return
	if not check(await refused(host,beta,cart,"start","Start an empty cart"),"Start empty"):return
	# Wrong place for the starter.
	place(host.world,ALPHA,centre(board))
	if not check(await refused(host,alpha,cart,"starter","Starter sent at the cart cell"),"Starter at the cart"):return
	place(host.world,ALPHA,centre(board)+Vector2(Venue.REACH+3.0,0.0))
	if not check(await refused(host,alpha,board,"starter","Starter from far away"),"Far starter"):return
	if not check(await act(host,alpha,ALPHA,"board","starter"),"Alpha takes the starter bundle"):return
	if not check(await act(host,beta,BETA,"board","starter"),"Beta takes the starter bundle"):return
	if not check(await wait_for(func():return own(alpha).starter==true and own(beta).starter==true),"Both views show the starter taken"):return
	if not check(await refused(host,alpha,board,"starter","Starter twice"),"Starter twice"):return
	var needs:Dictionary=own(alpha).get("needs",{})
	if not check(needs.size()==2 and needs.has("bluebell") and needs.has("orange_blossom"),"Year 1 needs bluebell and orange_blossom "+str(needs)):return
	for token in [ALPHA,BETA]:
		for flower in needs:
			if not check(count(host,token,flower)>=int(needs[flower]),"Starter put "+flower+" in the bag of "+token):return
	if not leak_free([alpha,beta],"Starter"):return

	# ---- The cart: each player puts in one flower.
	var alpha_blue:=count(host,ALPHA,"bluebell")
	var beta_orange:=count(host,BETA,"orange_blossom")
	var alpha_orange:=count(host,ALPHA,"orange_blossom")
	var beta_blue:=count(host,BETA,"bluebell")
	place(host.world,ALPHA,centre(cart)+Vector2(Venue.REACH+3.0,0.0))
	if not check(await refused(host,alpha,cart,"add:bluebell","Add from far away"),"Far add"):return
	place(host.world,ALPHA,centre(board))
	if not check(await refused(host,alpha,board,"add:bluebell","Add sent at the board cell"),"Add at the board"):return
	if not check(await refused(host,alpha,finish_cell,"add:bluebell","Add sent at the finish cell"),"Add at the finish"):return
	if not check(await refused(host,alpha,cart,"add:bluebell","Add sent at the cart while standing at the board"),"Add out of reach"):return
	if not check(await act(host,alpha,ALPHA,"cart","add:bluebell"),"Alpha adds a bluebell"):return
	if not check(count(host,ALPHA,"bluebell")==alpha_blue-1 and count(host,ALPHA,"orange_blossom")==alpha_orange,"Alpha's bag paid exactly one bluebell"):return
	if not check(await wait_for(func():return int(flowers(beta).get("bluebell",0))==1),"Beta also sees the bluebell on the cart"):return
	if not check(await refused(host,alpha,cart,"add:bluebell","Bluebell is already full"),"Bluebell over-full"):return
	if not check(await refused(host,alpha,cart,"start","Start with half the flowers"),"Start while decorating"):return
	if not check(stage(alpha)!="ready" and stage(alpha)!="rolling","Not ready with one flower"):return
	if not check(await act(host,beta,BETA,"cart","add:orange_blossom"),"Beta adds an orange_blossom"):return
	if not check(count(host,BETA,"orange_blossom")==beta_orange-1 and count(host,BETA,"bluebell")==beta_blue,"Beta's bag paid exactly one orange_blossom"):return
	if not check(await wait_for(func():return stage(alpha)=="ready" and stage(beta)=="ready"),"Both views show the cart ready"):return
	if not check(await refused(host,beta,cart,"add:orange_blossom","Orange_blossom is already full"),"Orange over-full"):return
	if not check(await refused(host,alpha,board,"starter","Starter after ready"),"Starter after ready"):return
	if not leak_free([alpha,beta],"Ready"):return

	# ---- Start at the cart; wrong places and early actions refused.
	place(host.world,ALPHA,centre(cart)+Vector2(Venue.REACH+3.0,0.0))
	if not check(await refused(host,alpha,cart,"start","Start from far away"),"Far start"):return
	place(host.world,ALPHA,centre(finish_cell))
	if not check(await refused(host,alpha,finish_cell,"start","Start sent at the finish cell"),"Start at the finish"):return
	if not check(await refused(host,alpha,board,"start","Start sent at the board cell"),"Start at the board"):return
	if not check(await act(host,alpha,ALPHA,"cart","start"),"Alpha starts the cart"):return
	var ride_start:=float(host.world.state.time)
	if not check(await wait_for(func():return stage(alpha)=="rolling" and stage(beta)=="rolling"),"Both views show the cart rolling"):return
	if not check(await refused(host,beta,cart,"start","Start twice"),"Start twice"):return
	# Wrong time: the cart has not arrived.
	place(host.world,BETA,centre(finish_cell))
	if not check(await refused(host,beta,finish_cell,"claim","Claim while still rolling"),"Early claim"):return
	if not check(own(beta).earned==false,"Nothing earned while rolling"):return
	if not check(await refused(host,beta,finish_cell,"restart","Restart while rolling"),"Early restart"):return
	if not check(float(own(alpha).get("progress",-1.0))>=0.0 and float(own(alpha).get("progress",2.0))<1.0,"Progress is below one at the start of the ride"):return
	if not leak_free([alpha,beta],"Rolling"):return

	# ---- Backup and recovery: the rolling cart survives a damaged primary save.
	if not check(host.world.save() and host.world.save() and FileAccess.file_exists(path+".bak"),"Two host saves leave a backup of the rolling state"):return
	var good_text:=FileAccess.get_file_as_string(path)
	var damaged:=FileAccess.open(path,FileAccess.WRITE)
	if not check(damaged!=null,"Open the primary save to damage it"):return
	damaged.store_string("{not json")
	damaged.close()
	var recovered:=World.new()
	if not check(recovered.load_world(path) and recovered.recovered_from_backup,"A damaged primary recovers from the backup"):return
	var recovered_record:Variant=recovered.state.get(M.KEY,{})
	if not check(recovered_record is Dictionary and M.valid(recovered_record),"Recovered parade record is valid"):return
	var rec_view:Dictionary=M.view(recovered_record,ALPHA,float(recovered.state.time))
	if not check(rec_view.get("joined")==true and str(rec_view.get("stage",""))in["rolling","arrived"],"Recovered view: Alpha is joined and the cart is on the road"):return
	if not check(Nursery.own_record(recovered.state,BETA).complete==true,"Recovered nursery gate survives"):return
	var restored:=FileAccess.open(path,FileAccess.WRITE)
	restored.store_string(good_text)
	restored.close()
	var again:=World.new()
	if not check(again.load_world(path) and not again.recovered_from_backup and M.valid(again.state.get(M.KEY,{})),"Primary save restored for the rest of the run"):return

	# ---- Ten real game minutes on the road.
	if not check(await wait_for(func():return float(host.world.state.time)>=ride_start+RIDE_MINUTES and stage(alpha)=="arrived" and stage(beta)=="arrived",60.0),"The cart arrives after the real ten game minutes"):return
	if not check(float(host.world.state.time)>=ride_start+RIDE_MINUTES,"At least ten game minutes passed since the start"):return
	if not check(float(own(alpha).get("progress",0.0))>=1.0,"Progress reached one"):return

	# ---- Watch at the finish, then claim (each exactly once).
	place(host.world,ALPHA,centre(finish_cell)+Vector2(Venue.REACH+3.0,0.0))
	if not check(await refused(host,alpha,finish_cell,"watch","Watch from far away"),"Far watch"):return
	place(host.world,ALPHA,centre(cart))
	if not check(await refused(host,alpha,cart,"watch","Watch sent at the cart cell"),"Watch at the cart"):return
	if not check(await refused(host,alpha,board,"watch","Watch sent at the board cell"),"Watch at the board"):return
	place(host.world,ALPHA,centre(finish_cell))
	if not check(await refused(host,alpha,finish_cell,"claim","Claim before watching"),"Claim before watching"):return
	if not check(await act(host,alpha,ALPHA,"finish","watch"),"Alpha watches the arrival"):return
	if not check(await wait_for(func():return own(alpha).earned==true),"Alpha's view shows the keepsake earned"):return
	if not check(await wait_for(func():return own(beta).earned==true and own(beta).claimed==false),"Beta also earned the reward by decorating the same cart"):return
	if not check(count(host,ALPHA,M.KEEPSAKE)==0,"Earning alone grants nothing"):return
	if not check(await act(host,beta,BETA,"finish","watch"),"Beta watches the arrival"):return
	if not check(await wait_for(func():return own(beta).earned==true),"Beta's view shows the keepsake earned"):return
	if not leak_free([alpha,beta],"Earned"):return

	place(host.world,ALPHA,centre(finish_cell)+Vector2(Venue.REACH+3.0,0.0))
	if not check(await refused(host,alpha,finish_cell,"claim","Claim from far away"),"Claim reach"):return
	place(host.world,ALPHA,centre(finish_cell))
	if not check(await refused(host,alpha,cart,"claim","Claim sent at the cart cell"),"Claim wrong cell"):return
	if not check(await refused(host,alpha,finish_cell,"claim:x","Claim with an argument"),"Claim argument"):return
	var claim_seq:=alpha.perform(M.ACTION,finish_cell,"claim")
	if not check(await wait_for(func():return completions[alpha].has(claim_seq) and completions[alpha][claim_seq].ok==true),"Alpha claims"):return
	if not check(await wait_for(func():return held(alpha)==1 and own(alpha).claimed==true),"Alpha holds one cart keepsake"):return
	if not check(await refused(host,alpha,finish_cell,"claim","Second claim") and held(alpha)==1,"A second claim is refused"):return
	alpha.request_action.rpc_id(1,claim_seq,M.ACTION,finish_cell,"claim",str(alpha.snapshot.get("region_id","")),int(alpha.snapshot.players[alpha.own_id].get("travel_epoch",0)))
	for i in range(20):await process_frame
	if not check(count(host,ALPHA,M.KEEPSAKE)==1,"A resent claim sequence grants nothing more"):return
	if not check(own(beta).earned==true and own(beta).claimed==false and held(beta)==0,"Beta's flags are private and untouched by Alpha's claim"):return
	if not check(await act(host,beta,BETA,"finish","claim") and await wait_for(func():return held(beta)==1 and own(beta).claimed==true),"Beta claims"):return
	if not check(await refused(host,beta,finish_cell,"claim","Beta claims twice") and held(beta)==1,"Beta cannot claim twice"):return
	if not check(own(alpha).claimed==true and own(beta).claimed==true,"Both views show claimed"):return
	if not leak_free([alpha,beta],"Claimed"):return

	# ---- Save + reload.
	var expect_bags:={}
	for token in [ALPHA,BETA]:expect_bags[token]=JSON.stringify(bag(host,token),"",true)
	if not check(host.world.save(),"Host saves"):return
	var saved:=World.new()
	if not check(saved.load_world(path) and not saved.recovered_from_backup,"Reload the saved room from the primary file"):return
	var rec:Variant=saved.state.get(M.KEY,{})
	if not check(rec is Dictionary and M.valid(rec),"Reloaded parade record is valid"):return
	for token in [ALPHA,BETA]:
		if not check(int(saved.state.players[token].inventory.get(M.KEEPSAKE,0))==1,"Reloaded bag holds one keepsake for "+token):return
		if not check(JSON.stringify(saved.state.players[token].inventory,"",true)==expect_bags[token],"Reloaded bag is identical to the live bag for "+token):return
		var view:Dictionary=M.view(rec,token,float(saved.state.time))
		if not check(view.get("claimed")==true and view.get("joined")==true,"Reloaded view: claimed for "+token):return
		if not check(Nursery.own_record(saved.state,token).complete==true,"Reloaded nursery record still complete for "+token):return
	var parsed:Variant=JSON.parse_string(FileAccess.get_file_as_string(path))
	if not check(parsed is Dictionary and Schema.validate(parsed,World.CROPS,World.BUILD,World.RECIPES,World.SIZE,World.TREE_TIME),"Saved file passes SaveSchema"):return

	# ---- Offline checks on a copy of the saved room (never saved).
	var wrong_day:=offline(ALPHA,"tianwei")
	if not check(wrong_day!=null,"Load an offline copy"):return
	place(wrong_day,ALPHA,centre(board))
	wrong_day.state.erase(M.KEY)
	wrong_day.state.time=0.0
	if not check(offline_act(wrong_day,ALPHA,M.ACTION,board,"join").get("ok")==false and not wrong_day.state.has(M.KEY),"Wrong calendar day (day 1): join refused, nothing written"):return
	wrong_day.state.time=START_TIME+3.0*1440.0
	if not check(offline_act(wrong_day,ALPHA,M.ACTION,board,"join").get("ok")==true,"A visitor who missed the open days can join the replay from summer day 1"):return
	wrong_day.state.erase(M.KEY)
	wrong_day.state.time=START_TIME
	if not check(offline_act(wrong_day,ALPHA,M.ACTION,board,"join").get("ok")==true,"Control: the same join on day 12 is accepted"):return
	var elsewhere:=offline(ALPHA,World.REGIONS.HOME)
	if not check(elsewhere!=null,"Load an offline copy at home"):return
	elsewhere.state.erase(M.KEY)
	elsewhere.state.time=START_TIME
	place(elsewhere,ALPHA,centre(board))
	if not check(offline_act(elsewhere,ALPHA,M.ACTION,board,"join").get("ok")==false and not elsewhere.state.has(M.KEY),"Wrong region: join refused at home"):return
	var locked:=offline(ALPHA,"tianwei")
	locked.state.erase(M.KEY)
	locked.state.time=START_TIME
	locked.state.flower_nursery.players[ALPHA].complete=false
	place(locked,ALPHA,centre(board))
	if not check(offline_act(locked,ALPHA,M.ACTION,board,"join").get("ok")==false and not locked.state.has(M.KEY),"Without the nursery gate the parade is closed"):return

	# ---- Reward furniture on the offline copy: build, switch bloom (owner only), remove.
	var home:=offline(ALPHA,World.REGIONS.HOME)
	var spot:=Vector2i(-1,-1)
	for probe in 40:
		var c:=Vector2i(50+probe%4,22+probe/4)
		if not home.blocked(c) and not home.state.objects.has(World.key(c)) and not home.state.objects.has(World.key(c+Vector2i.RIGHT)):
			spot=c
			break
	if not check(spot.x>=0,"A free home cell for the keepsake"):return
	place(home,ALPHA,Vector2(spot.x+1.5,spot.y+0.5))
	var built:=offline_act(home,ALPHA,"build",spot,str(M.KEEPSAKE))
	if not check(built.get("ok")==true and str(home.state.objects.get(World.key(spot),{}).get("type",""))==str(M.KEEPSAKE) and int(home.state.players[ALPHA].inventory.get(M.KEEPSAKE,0))==0,"The keepsake is built at home: "+str(built.get("message",""))):return
	var placed:Dictionary=home.state.objects[World.key(spot)]
	var blooms:Array=Venue.FLOWERS
	var seen:Array=[str(placed.get("parade_bloom",blooms[0]))]
	for step in blooms.size():
		var changed:=offline_act(home,ALPHA,Venue.CHANGE_ACTION,spot,"")
		if not check(changed.get("ok")==true,"Switch bloom %d: %s"%[step,str(changed.get("message",""))]):return
		seen.append(str(home.state.objects[World.key(spot)].get("parade_bloom","")))
	if not check(seen[1]==blooms[1] and seen[2]==blooms[2] and seen[3]==blooms[0] and seen[3]==seen[0],"The bloom cycles through every flower and wraps: "+str(seen)):return
	var keep:=str(home.state.objects[World.key(spot)].get("parade_bloom",""))
	var changed_save:Variant=JSON.parse_string(JSON.stringify(home.state))
	if not check(changed_save is Dictionary and Schema.validate(changed_save,World.CROPS,World.BUILD,World.RECIPES,World.SIZE,World.TREE_TIME),"A home save with the chosen flower validates"):return
	changed_save.objects[World.key(spot)]["parade_bloom"]="not_a_flower"
	if not check(not Schema.validate(changed_save,World.CROPS,World.BUILD,World.RECIPES,World.SIZE,World.TREE_TIME),"An unknown planted flower is rejected by the save validator"):return
	if not check(offline_act(home,ALPHA,Venue.CHANGE_ACTION,spot,"x").get("ok")==false and str(home.state.objects[World.key(spot)].get("parade_bloom",""))==keep,"Switch with an argument is refused"):return
	place(home,ALPHA,Vector2(spot.x+1.5+Venue.REACH+3.0,spot.y+0.5))
	if not check(offline_act(home,ALPHA,Venue.CHANGE_ACTION,spot,"").get("ok")==false and str(home.state.objects[World.key(spot)].get("parade_bloom",""))==keep,"Switch from far away is refused"):return
	place(home,BETA,Vector2(spot.x+1.5,spot.y+0.5))
	home.state.players[BETA].region=World.REGIONS.HOME
	if not check(offline_act(home,BETA,Venue.CHANGE_ACTION,spot,"").get("ok")==false and str(home.state.objects[World.key(spot)].get("parade_bloom",""))==keep,"A non-owner cannot switch the bloom"):return
	place(home,ALPHA,Vector2(spot.x+1.5,spot.y+0.5))
	var empty_cell:=Vector2i(spot.x+3,spot.y)
	if not check(offline_act(home,ALPHA,Venue.CHANGE_ACTION,empty_cell,"").get("ok")==false,"Switching an empty cell is refused"):return
	var removed:=offline_act(home,ALPHA,"remove",spot,"")
	if not check(removed.get("ok")==true and int(home.state.players[ALPHA].inventory.get(M.KEEPSAKE,0))==1 and not home.state.objects.has(World.key(spot)),"Removing the keepsake refunds it once: "+str(removed.get("message",""))):return
	finish(0)
