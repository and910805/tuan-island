extends "res://tests/network_egg_basket.gd"
## 金瓜石・礦燈夜 的伺服器整合：真實 loopback WS 專服 + 兩位隔離 client Session
## （模式同 test_salt_mirror_night_session.gd，種子模式同 test_ore_route_session.gd）。
##
## Contract: World.MINE_LANTERN ACTION "mine_lantern_night", VIEW_KEY "own_mine_lantern_night", KEEPSAKE "rail_desk_lamp".
## Every action is acted at World.MINE_LANTERN_VENUE.CELLS[station]; extra = "<kind>[:<arg>]".
##
## DISCLOSURE (preseeded fixtures, not played through):
##  - Offline World: both actors get a COMPLETED ore route record written directly
##    (state.ore_route.players[token]={stage:0,day:1,count:1,total:1}, as test_ore_route_session.gd leaves it after one
##    unloaded cart) and region="jinguashi" with x/y beside the board written directly. Saved + SaveSchema-validated.
##    No mine_lantern_night record exists at start.
##  - Positions: written on host.world.state.players[token].x/y before every request (nobody walks; clients never send
##    movement). Cell choice, reach, order, switches and every step go through the real network action path.
##  - Clock: never written. The eight travel game minutes are really waited out (server ticks one game minute per second).
const Schema=preload("res://scripts/save_schema.gd")
const Route=preload("res://scripts/ore_route.gd")
const M=World.MINE_LANTERN
const Venue=World.MINE_LANTERN_VENUE
const ALPHA:="lantern-net-alpha-4h8s"
const BETA:="lantern-net-beta-9j2q"
var completions:Dictionary={}

func finish(code:int)->void:
	for index in range(sessions.size()-1,-1,-1):
		if not sessions[index].shutting_down:sessions[index].shutdown()
	for suffix in ["",".bak",".tmp",".bak.staged"]:
		if FileAccess.file_exists(path+suffix):DirAccess.remove_absolute(path+suffix)
	print("MINE_LANTERN_SESSION checks=%d exit=%d"%[checks,code])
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
	for token in [ALPHA,BETA]:
		w.add_player(token,"礦燈客")
		var p:Dictionary=w.state.players[token]
		p["region"]=Route.REGION
		p["x"]=centre(Venue.CELLS.board).x
		p["y"]=centre(Venue.CELLS.board).y
	w.state[Route.STATE_KEY]={"players":{
		ALPHA:{"stage":0,"day":Route.today(w.state),"count":1,"total":1},
		BETA:{"stage":0,"day":Route.today(w.state),"count":1,"total":1}}}
	w.active_tokens.clear()
	if not w.save():return false
	var parsed:Variant=JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed is Dictionary and not parsed.has(M.KEY) and Route.valid(parsed.duplicate(true)) and Schema.validate(parsed,World.CROPS,World.BUILD,World.RECIPES,World.SIZE,World.TREE_TIME)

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

func shared(host:Session)->Dictionary:
	var raw:Variant=record(host).get("shared",{})
	return raw if raw is Dictionary else {}

func send_raw(session:Session,cell:Vector2i,extra:String)->Dictionary:
	await create_timer(0.12).timeout # stay under the server's 12 requests/second limit
	var sequence:=session.perform(M.ACTION,cell,extra)
	if not await wait_for(func():return completions[session].has(sequence)):return {"ok":null}
	return completions[session][sequence]

## Stand at the station's own cell centre, then act there.
func act(host:Session,session:Session,token:String,station:String,extra:String)->bool:
	place(host.world,token,centre(Venue.CELLS[station]))
	return (await send_raw(session,Venue.CELLS[station],extra)).get("ok")==true

## Refused and the authoritative record is byte-identical afterwards.
func refused(host:Session,session:Session,cell:Vector2i,extra:String,label:String)->bool:
	var before:=JSON.stringify(record(host))
	var result:=await send_raw(session,cell,extra)
	return check(result.get("ok")==false and JSON.stringify(record(host))==before,"Refused and unchanged: "+label)

func leak_free(viewers:Array,label:String)->bool:
	var want:=["available","claimed","earned","joined","lamps","progress","stage","switches","targets"]
	for viewer in viewers:
		var text:=JSON.stringify(viewer.snapshot)
		var keys:=own(viewer).keys()
		keys.sort()
		if not check(not viewer.snapshot.has(M.KEY) and not text.contains(ALPHA) and not text.contains(BETA),label+": no raw record or actor token in snapshot"):return false
		if not check(keys==want,label+": own view carries only the contract keys "+str(keys)):return false
		var view_text:=JSON.stringify(own(viewer))
		if not check(not view_text.contains("batch") and not view_text.contains("joined\":[") and not view_text.contains("sent"),label+": own view has no batch list or raw timing"):return false
	return true

# -------------------------------------------------------------------- run --

func run()->void:
	if not check(M.ACTION=="mine_lantern_night" and M.KEY=="mine_lantern_night" and M.VIEW_KEY=="own_mine_lantern_night" and M.KEEPSAKE=="rail_desk_lamp" and M.TRAVEL_MINUTES==8,"Contract constants"):return
	if not check(Venue.CELLS.size()==7 and Venue.REACH>0.0 and Venue.CELLS.board==Vector2i(33,20) and Venue.CELLS.platform==Vector2i(14,22),"Venue cells"):return
	if not check(seed_world(),"Seed completed ore route and Jinguashi location for both; SaveSchema accepts"):return
	var port:=free_port()
	if not check(port>0,"Allocate a loopback port"):return
	var host:=make_session("LanternHost","lantern-host")
	if not check(host.host(port,"礦燈夜",path,ROOM,"127.0.0.1",true,"websocket")==OK,"Start the dedicated WS room"):return
	var address:="ws://127.0.0.1:%d"%port
	var alpha:=make_session("Alpha",ALPHA)
	var beta:=make_session("Beta",BETA)
	for s in [alpha,beta]:
		completions[s]={}
		s.action_completed.connect(func(sequence:int,action:String,result:Dictionary):if action==M.ACTION:completions[s][sequence]=result)
	if not check(alpha.join(address,port,"礦燈客",ROOM)==OK and beta.join(address,port,"礦燈客",ROOM)==OK,"Join alpha and beta"):return
	if not check(await wait_for(func():return not own(alpha).is_empty() and not own(beta).is_empty()),"Both clients receive their own lantern view in 金瓜石"):return
	for s in [alpha,beta]:
		if not check(str(s.snapshot.get("region_id",""))==Route.REGION and own(s).available==true,"Client is in 金瓜石 and the venue is available"):return
		if not check(own(s).stage=="idle" and own(s).joined==false and own(s).lamps==[false,false,false] and own(s).switches==["",""] and own(s).targets==["left","right"],"Fresh view: idle, nothing hung, switches unset"):return
	if not leak_free([alpha,beta],"Fresh"):return
	var cells:Dictionary=Venue.CELLS
	var board:Vector2i=cells.board
	var platform:Vector2i=cells.platform

	# ---- Refusals before joining (nothing written).
	for token in [ALPHA,BETA]:place(host.world,token,centre(board))
	if not check(await refused(host,alpha,board,"send","Send before joining"),"Send before join"):return
	if not check(await refused(host,alpha,cells.lamp0,"hang:0","Hang before joining"),"Hang before join"):return
	if not check(not host.world.state.has(M.KEY),"No lantern record created by refusals"):return
	# Far: right cell but out of reach.
	place(host.world,ALPHA,centre(board)+Vector2(Venue.REACH+3.0,0.0))
	if not check(await refused(host,alpha,board,"join","Join from far away"),"Far join"):return
	place(host.world,ALPHA,centre(board))
	# Wrong cell: the cell must be the station of that action, even when standing on it.
	if not check(await refused(host,alpha,platform,"join","Join sent at the platform cell"),"Wrong cell join"):return
	for bad in ["join:1","hang","hang:3","hang:-1","hang:00","switch","switch:0","switch:2:left","switch:0:up","switch:0:LEFT","send:x","unload:x","claim:x","restart:x","dance",""]:
		if not check(await refused(host,alpha,board,bad,"bad extra '%s'"%bad),"bad extra"):return
	for s in [alpha,beta]:
		var token:=ALPHA if s==alpha else BETA
		if not check(await act(host,s,token,"board","join"),"Join at the board"):return
	if not check(await wait_for(func():return own(alpha).joined==true and own(beta).joined==true and own(alpha).stage=="preparing"),"Both joined, preparing"):return
	if not check(await act(host,alpha,ALPHA,"board","join") and (shared(host).joined as Array).size()==2,"A repeated join is harmless"):return

	# ---- Far and wrong cells for the stations after joining.
	place(host.world,ALPHA,centre(cells.lamp0)+Vector2(Venue.REACH+3.0,0.0))
	if not check(await refused(host,alpha,cells.lamp0,"hang:0","Hang lamp 0 from far away"),"Far hang"):return
	place(host.world,ALPHA,centre(cells.lamp1))
	if not check(await refused(host,alpha,cells.lamp1,"hang:0","Hang lamp 0 at lamp 1's cell"),"Mismatched hang cell"):return
	if not check(await refused(host,alpha,cells.lamp0,"hang:0","Hang lamp 0 while standing at lamp 1 (wrong position)"),"Wrong position hang"):return
	place(host.world,ALPHA,centre(cells.switch0))
	if not check(await refused(host,alpha,cells.switch1,"switch:1:left","Switch 1 requested while at switch 0"),"Far switch"):return
	if not check(await refused(host,alpha,cells.switch0,"switch:1:left","Switch 1 sent at switch 0's cell"),"Wrong switch cell"):return
	place(host.world,ALPHA,centre(board))
	if not check(await refused(host,alpha,board,"send","Send with nothing prepared"),"Send unprepared"):return
	if not check(await refused(host,alpha,board,"unload","Unload sent at the board"),"Unload at board"):return
	place(host.world,ALPHA,centre(platform))
	if not check(await refused(host,alpha,platform,"unload","Unload before any send"),"Unload before send"):return
	if not check(await refused(host,alpha,platform,"claim","Claim before earning"),"Claim before earned"):return
	if not check(await refused(host,alpha,platform,"restart","Restart sent at the platform"),"Restart wrong cell"):return
	if not check(own(alpha).lamps==[false,false,false] and own(alpha).stage=="preparing","Nothing moved yet"):return

	# ---- Split preparation: alpha hangs 0 and 1, beta hangs 2.
	if not check(await act(host,alpha,ALPHA,"lamp0","hang:0"),"Alpha hangs lamp 0"):return
	if not check(await act(host,alpha,ALPHA,"lamp1","hang:1"),"Alpha hangs lamp 1"):return
	if not check(await wait_for(func():return own(beta).lamps==[true,true,false]),"Beta sees alpha's two shared lamps"):return
	if not check(await refused(host,beta,cells.lamp0,"hang:0","Lamp 0 already hung") ,"Lamp already hung"):return
	if not check(await act(host,beta,BETA,"lamp2","hang:2"),"Beta hangs lamp 2"):return
	if not check(await wait_for(func():return own(alpha).lamps==[true,true,true] and own(beta).lamps==[true,true,true]),"Both see three lamps hung"):return
	if not check(own(alpha).stage=="preparing","Lamps alone do not make the cart ready"):return

	# ---- Two switches: wrong settings first; the send is refused (no dispatch).
	if not check(await act(host,beta,BETA,"switch1","switch:1:left"),"Beta sets switch 1 wrong (left)"):return
	if not check(await act(host,alpha,ALPHA,"switch0","switch:0:right"),"Alpha sets switch 0 wrong (right)"):return
	if not check(await wait_for(func():return own(beta).switches==["right","left"] and own(alpha).switches==["right","left"] and own(alpha).stage=="preparing"),"Both see the wrong switches, still preparing"):return
	place(host.world,ALPHA,centre(board))
	if not check(await refused(host,alpha,board,"send","Send with wrong switches"),"Wrong switch no dispatch"):return
	if not check(await refused(host,beta,cells.switch1,"switch:1:left","Switch 1 to the same direction"),"Same direction"):return
	if not check(float(shared(host).sent)<0.0 and own(alpha).stage=="preparing" and own(alpha).progress==0.0,"Wrong switches never dispatched the cart"):return
	if not check(await act(host,alpha,ALPHA,"switch0","switch:0:left"),"Alpha fixes switch:0:left"):return
	place(host.world,ALPHA,centre(board))
	if not check(await refused(host,alpha,board,"send","Send with only switch 0 fixed"),"Half-fixed switches"):return
	if not check(await act(host,beta,BETA,"switch1","switch:1:right"),"Beta fixes switch:1:right"):return
	if not check(await wait_for(func():return own(alpha).stage=="ready" and own(beta).stage=="ready" and own(alpha).switches==["left","right"]),"Both see the cart ready"):return
	if not check(not own(alpha).earned and not own(beta).earned,"Nobody has earned before unloading"):return
	if not leak_free([alpha,beta],"Ready"):return

	# ---- Send at the board, then wait out eight game minutes.
	place(host.world,BETA,centre(board)+Vector2(Venue.REACH+3.0,0.0))
	if not check(await refused(host,beta,board,"send","Send from far away"),"Far send"):return
	place(host.world,BETA,centre(platform))
	if not check(await refused(host,beta,platform,"send","Send sent at the platform cell"),"Wrong send cell"):return
	if not check(await act(host,alpha,ALPHA,"board","send"),"Alpha sends the cart at the board"):return
	var sent:=float(shared(host).sent)
	if not check(sent>=0.0 and await wait_for(func():return own(alpha).stage=="rolling" and own(beta).stage=="rolling"),"Both see the cart rolling"):return
	if not check(own(alpha).progress>=0.0 and own(alpha).progress<1.0 and own(alpha).progress==own(beta).progress,"Both clients agree on the progress"):return
	if not check(await refused(host,beta,board,"send","Send twice"),"Send twice"):return
	if not check(await refused(host,beta,cells.switch1,"switch:1:left","Switch locked after send"),"Switch lock"):return
	place(host.world,BETA,centre(platform))
	if not check(await refused(host,beta,platform,"unload","Unload while rolling"),"Early unload"):return
	if not check(await wait_for(func():return float(host.world.state.time)>=sent+4.0,15.0),"Four game minutes after the send"):return
	if float(host.world.state.time)<sent+float(M.TRAVEL_MINUTES):
		if not check(await refused(host,beta,platform,"unload","Unload at half way"),"Half-way unload"):return
		if not check(own(beta).stage=="rolling" and own(beta).progress>0.0,"Still rolling, progress moving"):return
	if not check(await wait_for(func():return float(host.world.state.time)>=sent+float(M.TRAVEL_MINUTES),15.0),"Eight game minutes elapsed"):return
	if not check(await wait_for(func():return own(alpha).stage=="arrived" and own(beta).stage=="arrived" and own(alpha).progress==1.0),"Both see the cart arrived"):return
	if not check(not own(alpha).earned and not own(beta).earned,"Arrival alone earns nothing"):return

	# ---- Unload at the platform (by beta, not the sender): both are credited.
	place(host.world,BETA,centre(platform)+Vector2(Venue.REACH+3.0,0.0))
	if not check(await refused(host,beta,platform,"unload","Unload from far away"),"Far unload"):return
	place(host.world,BETA,centre(board))
	if not check(await refused(host,beta,platform,"unload","Unload requested while standing at the board"),"Wrong position unload"):return
	if not check(await refused(host,beta,board,"unload","Unload sent at the board cell"),"Wrong unload cell"):return
	if not check(await act(host,beta,BETA,"platform","unload"),"Beta unloads at the platform"):return
	if not check(await wait_for(func():return own(alpha).stage=="unloaded" and own(beta).stage=="unloaded" and own(alpha).earned==true and own(beta).earned==true),"Both see unloaded and both earned"):return
	if not check(own(alpha).claimed==false and own(beta).claimed==false and held(alpha)==0 and held(beta)==0,"Earned, not yet claimed, no keepsake"):return
	if not check(await refused(host,alpha,platform,"unload","Unload twice"),"Unload twice"):return
	if not check((record(host).earned as Array).size()==2 and (record(host).claimed as Array).is_empty(),"Authoritative lists: two earned, none claimed"):return
	if not leak_free([alpha,beta],"Unloaded"):return

	# ---- Claims: each exactly once.
	place(host.world,ALPHA,centre(platform)+Vector2(Venue.REACH+3.0,0.0))
	if not check(await refused(host,alpha,platform,"claim","Claim from far away"),"Claim reach"):return
	place(host.world,ALPHA,centre(platform))
	if not check(await refused(host,alpha,board,"claim","Claim sent at the board cell"),"Claim wrong cell"):return
	place(host.world,ALPHA,centre(platform))
	var claim_seq:=alpha.perform(M.ACTION,platform,"claim")
	if not check(await wait_for(func():return completions[alpha].has(claim_seq) and completions[alpha][claim_seq].ok==true),"Alpha claims"):return
	if not check(await wait_for(func():return held(alpha)==1 and own(alpha).claimed==true),"Alpha holds one rail desk lamp"):return
	if not check(await refused(host,alpha,platform,"claim","Second claim") and held(alpha)==1,"A second claim is refused"):return
	alpha.request_action.rpc_id(1,claim_seq,M.ACTION,platform,"claim",str(alpha.snapshot.get("region_id","")),int(alpha.snapshot.players[alpha.own_id].get("travel_epoch",0)))
	for i in range(20):await process_frame
	if not check(int(host.world.state.players[ALPHA].inventory.get(M.KEEPSAKE,0))==1,"A resent claim sequence grants nothing more"):return
	if not check(own(beta).earned==true and own(beta).claimed==false and held(beta)==0,"Beta's earned/claimed flags are private and untouched"):return
	if not check(await act(host,beta,BETA,"platform","claim") and await wait_for(func():return held(beta)==1 and own(beta).claimed==true),"Beta claims"):return
	if not check(await refused(host,beta,platform,"claim","Beta claims twice") and held(beta)==1,"Beta cannot claim twice"):return
	if not check((record(host).earned as Array).is_empty() and (record(host).claimed as Array).size()==2,"Authoritative lists: nothing earned, two claimed"):return
	if not check(own(alpha).claimed==true and own(beta).claimed==true,"Both views show claimed"):return
	if not leak_free([alpha,beta],"Claimed"):return

	# ---- Save + reload.
	if not check(host.world.save(),"Host saves"):return
	var saved:=World.new()
	if not check(saved.load_world(path),"Reload the saved room"):return
	var rec:Dictionary=saved.state.get(M.KEY,{})
	var claimed:Array=(rec.get("claimed",[]) as Array).duplicate()
	claimed.sort()
	var want:=[ALPHA,BETA]
	want.sort()
	if not check(M.valid(rec) and claimed==want and (rec.earned as Array).is_empty(),"Reloaded record: both claimed once, none earned"):return
	if not check(int(saved.state.players[ALPHA].inventory.get(M.KEEPSAKE,0))==1 and int(saved.state.players[BETA].inventory.get(M.KEEPSAKE,0))==1,"Reloaded bags hold one lamp each"):return
	if not check(Route.total(saved.state,ALPHA)==1 and Route.total(saved.state,BETA)==1,"Reloaded ore route records survive"):return
	var parsed:Variant=JSON.parse_string(FileAccess.get_file_as_string(path))
	if not check(parsed is Dictionary and Schema.validate(parsed,World.CROPS,World.BUILD,World.RECIPES,World.SIZE,World.TREE_TIME),"Saved file passes SaveSchema"):return
	var after_a:Dictionary=M.view(rec,ALPHA,float(saved.state.time))
	var after_b:Dictionary=M.view(rec,BETA,float(saved.state.time))
	if not check(after_a.claimed==true and after_b.claimed==true and after_a.earned==true and after_b.earned==true and after_a.stage=="unloaded","Reloaded views: both claimed, cart unloaded"):return
	finish(0)
