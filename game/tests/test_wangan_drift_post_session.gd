extends "res://tests/network_egg_basket.gd"
## 望安風鈴漂流郵局的伺服器整合：真實 loopback WS 專服（同機）+ 三位隔離的 client Session。
##
## Contract (World.WANGAN_DRIFT_POST = P, World.WANGAN_DRIFT_VENUE = V): ACTION "wangan_drift_post", raw record KEY
## "wangan_drift_post" (server only), VIEW_KEY "own_wangan_drift_post". Verbs: "send:<phrase>:<stamp>:<recipient>" where
## the recipient is "resident" or the recipient's PUBLIC Session id (own_id / page.nearby[].id; Session translates it
## to the private token before World sees it), and "claim". The desk cell is V.cell_for(world.state) (it moves under rain).
##
## DISCLOSURE (preseeded fixtures, not played through): picnic=true is saved; the clock is written on host.world.state.time
## (year 1, 0-based day 25 = festival day, 11:00 inside the 09:00-18:00 send window; then day 26 06:00 before the mail
## hour; then day 26 08:00; then year 2 festival 11:00). Positions are written on the authoritative
## host.world.state.players[token].x/y at the CURRENT desk (nobody walks, the desk is re-read before every action).
## Everything else goes through the real Session.perform correlated completion path, the Mail page in each client's
## own snapshot view, the real save file on disk, World load and a real disconnect/reconnect.
##
## EXPECTED DELIVERY (root owns the fix): the friend's incoming letter, the resident's reply AND the sender's own
## receipt all appear only from day 26 08:00; none appears when the letter is sent.
const P=World.WANGAN_DRIFT_POST
const V=World.WANGAN_DRIFT_VENUE
const NO_AT:=Vector2i(-99999,-99999)
const ALPHA:="drift-net-alpha-5m2q"
const BETA:="drift-net-beta-9x4k"
const GAMMA:="drift-net-gamma-3w7z"
const TOKENS:=[ALPHA,BETA,GAMMA]
const DAY:=1440.0
const YEAR:=56.0*1440.0
const FEST:=25.0*1440.0
const SEND_TIME:=FEST+660.0
const EARLY_MAIL:=26.0*1440.0+360.0
const MAIL:=26.0*1440.0+480.0
const YEAR2_SEND:=YEAR+FEST+660.0
var completions:Dictionary={}
var present:Array=[]

func finish(code:int)->void:
	for index in range(sessions.size()-1,-1,-1):
		if not sessions[index].shutting_down:sessions[index].shutdown()
	for suffix in ["",".bak",".tmp",".bak.staged"]:
		if FileAccess.file_exists(path+suffix):DirAccess.remove_absolute(path+suffix)
	print("WANGAN_DRIFT_POST_SESSION checks=%d exit=%d"%[checks,code])
	quit(code)

func own(session:Session)->Dictionary:
	var value:Variant=session.snapshot.get(P.VIEW_KEY,{})
	return value if value is Dictionary else {}

func rows(session:Session)->Array:
	var value:Variant=own(session).get("mail",[])
	return value if value is Array else []

func stamps_of(host:Session,token:String)->int:
	return int(host.world.state.players[token].inventory.get(P.REWARD,0))

func acquired(host:Session,token:String)->bool:
	return host.world.state.players[token].get("collection_acquired",{}).has(P.REWARD)

func snap_time(session:Session)->float:
	return float(session.snapshot.get("time",-1.0))

func record(host:Session)->Dictionary:
	var raw:Variant=host.world.state.get(P.KEY,{})
	return raw if raw is Dictionary else {"invalid":true}

func desk_cell(host:Session)->Vector2i:
	return V.cell_for(host.world.state)

func desk_pos(host:Session)->Vector2:
	return Vector2(desk_cell(host))+Vector2(0.5,0.5)

func place(world:World,token:String,spot:Vector2)->void:
	world.state.players[token].x=spot.x
	world.state.players[token].y=spot.y

## Everyone who is "at the post" stands on the current desk cell (the desk moves when it rains).
func settle(host:Session)->void:
	for token in present:place(host.world,token,desk_pos(host))

func free_port()->int:
	var listener:=TCPServer.new()
	if listener.listen(0,"127.0.0.1")!=OK:return 0
	var port:=listener.get_local_port()
	listener.stop()
	return port

func watch(session:Session)->void:
	completions[session]={}
	session.action_completed.connect(func(sequence:int,action:String,result:Dictionary):if action==P.ACTION:completions[session][sequence]=result)

## One request, paced under the server's 12/s limit, resolved by its exact correlated completion.
func send(host:Session,session:Session,extra:String,at:=NO_AT)->Dictionary:
	await create_timer(0.12).timeout
	settle(host)
	var sequence:=session.perform(P.ACTION,desk_cell(host) if at==NO_AT else at,extra)
	if not await wait_for(func():return completions[session].has(sequence)):return {"ok":null}
	return completions[session][sequence]

func refused(host:Session,session:Session,extra:String,note:String,at:=NO_AT)->bool:
	var before:=JSON.stringify(record(host))
	var result:=await send(host,session,extra,at)
	return check(result.get("ok")==false and JSON.stringify(record(host))==before,"Refused (%s): %s"%[note,str(result.get("message",""))])

func clean(viewer:Session,ids:Array)->bool:
	var text:=JSON.stringify(viewer.snapshot)
	if viewer.snapshot.has(P.KEY) or text.contains("\"%s\""%P.KEY):return false
	for token in TOKENS:
		if text.contains(token):return false
	var page:=own(viewer).duplicate(true)
	page.erase("nearby")
	var page_text:=JSON.stringify(page)
	for id in ids:
		if id!=viewer.own_id and page_text.contains(str(id)):return false
	return true

func row_ok(row:Variant,label:String,message:String,stamp:String)->bool:
	return row is Dictionary and row.keys().size()==4 and int(row.get("year",0))==1 and row.get("label","")==label and row.get("message","")==message and row.get("stamp","")==stamp

func run()->void:
	path="user://wangan-drift-post-session-%d.json"%OS.get_process_id()
	if not check(P.ACTION=="wangan_drift_post" and P.KEY=="wangan_drift_post" and P.VIEW_KEY=="own_wangan_drift_post" and P.REGION=="home" and P.REWARD=="wangan_harbor_stamp","Contract constants"):return
	if not check(P.calendar(SEND_TIME).phase=="open" and P.calendar(SEND_TIME).year==1 and not P.watching(SEND_TIME) and P.calendar(EARLY_MAIL).phase=="closed" and P.delivery_time(1)==MAIL and P.calendar(YEAR2_SEND).year==2 and P.calendar(YEAR2_SEND).phase=="open","Fixture clocks: year 1 festival 11:00 open, day 26 06:00 before the mail hour, 08:00 mail, year 2 festival open"):return
	# ---- Fixture: valid host world with the picnic done and three players ----
	var fixture:=World.new()
	fixture.save_path=path
	fixture.state.picnic=true
	fixture.state.time=SEND_TIME
	for token in TOKENS:
		fixture.add_player(token,"漂流客")
		fixture.state.players[token].inventory.erase(P.REWARD)
	if not check(fixture.save() and fixture.state.get(P.KEY,{}).is_empty(),"Save a picnic world with three players and no drift post record"):return
	var port:=free_port()
	if not check(port>0,"Allocate a loopback port"):return
	var host:=make_session("DriftHost","drift-host")
	if not check(host.host(port,"漂流",path,ROOM,"127.0.0.1",true,"websocket")==OK and host.world.save_path==path,"Start the dedicated WS room on the isolated save"):return
	host.world.state.time=SEND_TIME
	var address:="ws://127.0.0.1:%d"%port
	var alpha:=make_session("Alpha",ALPHA)
	var beta:=make_session("Beta",BETA)
	var gamma:=make_session("Gamma",GAMMA)
	for s in [alpha,beta,gamma]:watch(s)
	if not check(alpha.join(address,port,"漂流客",ROOM)==OK and beta.join(address,port,"漂流客",ROOM)==OK and gamma.join(address,port,"漂流客",ROOM)==OK,"Join three isolated clients"):return
	if not check(await wait_for(func():return not alpha.own_id.is_empty() and not beta.own_id.is_empty() and not gamma.own_id.is_empty() and host.peers.size()==3),"All three clients are in the room"):return
	if not check(alpha.own_id==ALPHA.sha256_text().left(16) and beta.own_id==BETA.sha256_text().left(16) and gamma.own_id==GAMMA.sha256_text().left(16) and alpha.own_id!=beta.own_id,"Public Session ids are the hashed ids, not the tokens"):return
	present=[ALPHA,BETA,GAMMA]
	settle(host)
	host.world.state.time=SEND_TIME
	var ids:=[alpha.own_id,beta.own_id,gamma.own_id]
	if not check(await wait_for(func():return own(alpha).get("phase","")=="open" and own(alpha).get("can_send",false)==true and own(alpha).get("nearby",[]).size()==2 and own(beta).get("can_send",false)==true and own(gamma).get("can_send",false)==true),"Open festival: each client sees its own post page and may send"):return
	# ---- Fresh view contract ----
	var page:=own(alpha)
	for key in P.VIEW_KEYS:
		if not check(page.has(key),"Own view has contract key %s"%key):return
	if not check(page.sent==false and page.pending==false and page.claimed==false and page.can_claim==false and rows(alpha).is_empty() and page.year==1 and page.desk==[desk_cell(host).x,desk_cell(host).y],"Fresh own view: nothing sent, empty mail, desk at the server desk cell"):return
	var nearby_ids:Array=[]
	for entry in page.nearby:
		if not check(entry is Dictionary and entry.keys().size()==2 and entry.has("id") and entry.has("name"),"A nearby entry is exactly public id + display name"):return
		nearby_ids.append(entry.id)
	nearby_ids.sort()
	var expected_ids:=[beta.own_id,gamma.own_id]
	expected_ids.sort()
	if not check(nearby_ids==expected_ids and not JSON.stringify(page.nearby).contains(ALPHA) and not JSON.stringify(page.nearby).contains(BETA),"Alpha's nearby list is exactly Beta and Gamma by public id (not itself, no token)"):return
	if not check(record(host).is_empty(),"Nothing recorded yet"):return
	# ---- Refusals: wrong cell, distance, malformed and freeform arguments leave the record empty ----
	if not await refused(host,alpha,"send:calm:shell:resident","wrong cell",desk_cell(host)+Vector2i(3,0)):return
	place(host.world,ALPHA,desk_pos(host)+Vector2(6.0,0.0))
	var far_before:=JSON.stringify(record(host))
	var far:=alpha.perform(P.ACTION,desk_cell(host),"send:calm:shell:resident")
	if not check(await wait_for(func():return completions[alpha].has(far)) and completions[alpha][far].get("ok")==false and JSON.stringify(record(host))==far_before,"Send from 6 tiles away is refused"):return
	place(host.world,ALPHA,desk_pos(host))
	var malformed:=["","send","send:calm","send:calm:shell","send:calm:shell:","send::shell:resident","send:calm::resident","send:hello world:shell:resident","send:calm:star:resident","send:CALM:shell:resident","send:calm:shell:resident:extra","send:calm:shell: resident","send:calm:shell:hi there","send:calm:shell:Resident","wave:calm:shell:resident","claim:now"]
	for extra in malformed:
		if not await refused(host,alpha,extra,"malformed/freeform '%s'"%extra.c_escape()):return
	if not await refused(host,alpha,"claim","claim with nothing received"):return
	# ---- Recipient refusals: self, bogus public id, raw token, remote player ----
	if not await refused(host,alpha,"send:calm:shell:"+alpha.own_id,"to oneself by public id"):return
	if not await refused(host,alpha,"send:calm:shell:"+ALPHA,"to oneself by raw token"):return
	if not await refused(host,alpha,"send:calm:shell:0123456789abcdef","unknown public id"):return
	if not await refused(host,alpha,"send:calm:shell:"+BETA,"raw private token instead of the public id"):return
	present=[ALPHA,BETA]
	place(host.world,GAMMA,desk_pos(host)+Vector2(9.0,0.0))
	if not check(await wait_for(func():return own(alpha).get("nearby",[]).size()==1 and own(alpha).nearby[0].id==beta.own_id),"Alpha's nearby list drops remote Gamma"):return
	if not await refused(host,alpha,"send:calm:shell:"+gamma.own_id,"remote recipient (nine tiles from the desk)"):return
	if not check(own(alpha).can_send==true and own(alpha).sent==false and record(host).is_empty(),"After all refusals Alpha may still send and nothing was written"):return
	# ---- Solo resident letter (Gamma), then Gamma leaves so it is absent ----
	present=[ALPHA,BETA,GAMMA]
	settle(host)
	var resident:=await send(host,gamma,"send:bell:wave:resident")
	if not check(resident.get("ok")==true and not JSON.stringify(resident).contains(GAMMA),"Gamma sends a preset letter to the resident"):return
	if not check(await wait_for(func():return own(gamma).get("sent",false)==true and own(gamma).pending==true and own(gamma).can_send==false),"Gamma's view: sent and the reply is pending"):return
	if not check(rows(gamma).is_empty() and own(gamma).can_claim==false,"The resident's reply is not in the mailbox yet"):return
	if not check(record(host).posts.size()==1 and record(host).posts[0].sender==GAMMA and record(host).posts[0].target=="resident" and record(host).posts[0].phrase=="bell" and record(host).posts[0].stamp=="wave",String("Host record holds Gamma's preset letter to resident")):return
	var gamma_count:=host.peers.size()
	gamma.shutdown()
	if not check(await wait_for(func():return host.peers.size()==gamma_count-1),"Host saw Gamma disconnect"):return
	present=[ALPHA,BETA]
	if not check(await wait_for(func():return own(alpha).get("nearby",[]).size()==1 and own(alpha).nearby[0].id==beta.own_id),"Alpha's nearby list now holds only Beta"):return
	if not await refused(host,alpha,"send:calm:shell:"+gamma.own_id,"absent recipient (disconnected public id)"):return
	# ---- Friend letter Alpha -> Beta by public id ----
	var friend:=await send(host,alpha,"send:calm:shell:"+beta.own_id)
	if not check(friend.get("ok")==true and not JSON.stringify(friend).contains(BETA) and not JSON.stringify(friend).contains(beta.own_id),"Alpha sends a preset letter to Beta by public Session id"):return
	var posts:Array=record(host).posts
	if not check(posts.size()==2 and posts[1].sender==ALPHA and posts[1].target==BETA and posts[1].phrase=="calm" and posts[1].stamp=="shell" and int(posts[1].year)==1 and posts[1].keys().size()==5,"Host record stores the private token target for the chosen recipient (translated from the public id)"):return
	if not check(await wait_for(func():return own(alpha).get("sent",false)==true and own(alpha).can_send==false),"Alpha's view shows the letter sent"):return
	# The sender receipt is delivered next morning like everything else: nothing is in any mailbox yet.
	if not check(rows(alpha).is_empty() and own(alpha).can_claim==false and rows(beta).is_empty() and own(beta).can_claim==false and own(beta).sent==false and own(beta).pending==false,"No receipt for Alpha and no letter for Beta at send time"):return
	if not await refused(host,beta,"claim","claim before anything was delivered"):return
	# ---- One send per year, to anyone ----
	if not await refused(host,alpha,"send:calm:shell:"+beta.own_id,"same letter again"):return
	if not await refused(host,alpha,"send:tide:wave:resident","second letter to the resident in the same year"):return
	if not await refused(host,alpha,"send:bell:wave:"+beta.own_id,"different letter to the friend in the same year"):return
	if not check(record(host).posts.size()==2 and own(alpha).sent==true,"Still one letter per sender this year"):return
	if not check(clean(alpha,ids) and clean(beta,ids),"Before morning: clients carry no raw record, token or other player's letter"):return
	# ---- Before 08:00 on day 26 nothing is delivered ----
	host.world.state.time=EARLY_MAIL
	if not check(await wait_for(func():return snap_time(alpha)>=EARLY_MAIL-1.0 and snap_time(beta)>=EARLY_MAIL-1.0 and own(alpha).get("phase","")=="closed"),"Day 26 06:00 reaches the clients"):return
	if not check(rows(alpha).is_empty() and rows(beta).is_empty() and own(alpha).can_claim==false and own(beta).can_claim==false and own(beta).sent==false,"At 06:00 neither the receipt nor the incoming letter is delivered"):return
	if not await refused(host,beta,"claim","claim at 06:00 with no delivered letter"):return
	if not await refused(host,alpha,"claim","sender claim at 06:00 with no delivered receipt"):return
	# ---- 08:00: everything arrives, only to the right person ----
	host.world.state.time=MAIL
	if not check(await wait_for(func():return rows(alpha).size()==1 and rows(beta).size()==1),"At 08:00 the receipt reaches Alpha and the letter reaches Beta"):return
	if not check(row_ok(rows(beta)[0],P.LABEL_INCOMING,P.PHRASES.calm,"shell"),"Beta's Mail row: the friend's preset letter, fixed label, no sender"):return
	if not check(row_ok(rows(alpha)[0],P.LABEL_RECEIPT,P.PHRASES.calm,"shell"),"Alpha's Mail row: the sender receipt, fixed label"):return
	if not check(own(alpha).can_claim==true and own(beta).can_claim==true and own(beta).sent==false and own(alpha).sent==true,"Alpha and Beta may now claim; Beta never sent"):return
	var friend_text:=JSON.stringify(rows(beta))+JSON.stringify(rows(alpha))
	if not check(not friend_text.contains(ALPHA) and not friend_text.contains(BETA) and not friend_text.contains(alpha.own_id) and not friend_text.contains(beta.own_id) and not friend_text.contains(gamma.own_id),"Mail rows carry no token or public id"):return
	# ---- Gamma comes back online later: the resident's reply was waiting ----
	var back_gamma:=make_session("GammaBack",GAMMA)
	watch(back_gamma)
	if not check(back_gamma.join(address,port,"漂流客",ROOM)==OK,"Reconnect Gamma's profile after 08:00"):return
	if not check(await wait_for(func():return back_gamma.own_id==gamma.own_id and rows(back_gamma).size()==1),"Gamma's reply arrived while offline"):return
	present=[ALPHA,BETA,GAMMA]
	settle(host)
	if not check(row_ok(rows(back_gamma)[0],P.host_of(1)+P.LABEL_RETURN,P.REPLIES.bell+"\n"+P.story_of(1),"wave") and own(back_gamma).pending==false and own(back_gamma).sent==true and own(back_gamma).can_claim==true,"Gamma's mailbox contains the resident's reply and story after delivery"):return
	# Gamma, a bystander near the desk when Alpha mailed, sees nothing of Alpha's or Beta's mail.
	var gamma_text:=JSON.stringify(rows(back_gamma))
	if not check(not gamma_text.contains(P.PHRASES.calm) and not gamma_text.contains(P.LABEL_INCOMING) and not gamma_text.contains(P.LABEL_RECEIPT) and not JSON.stringify(rows(beta)).contains(P.REPLIES.bell) and not JSON.stringify(rows(alpha)).contains(P.REPLIES.bell),"Each mailbox holds only its owner's letter"):return
	for viewer in [alpha,beta,back_gamma]:
		if not check(clean(viewer,ids),"Delivered state: no raw record, token or other player's letter in a snapshot"):return
	# ---- Receipt and reward collectible once per person, at the desk only ----
	place(host.world,BETA,desk_pos(host)+Vector2(6.0,0.0))
	var remote_before:=JSON.stringify(record(host))
	var remote_claim:=beta.perform(P.ACTION,desk_cell(host),"claim")
	if not check(await wait_for(func():return completions[beta].has(remote_claim)) and completions[beta][remote_claim].get("ok")==false and stamps_of(host,BETA)==0 and JSON.stringify(record(host))==remote_before,"A claim from six tiles away is refused and pays nothing"):return
	if not await refused(host,beta,"claim:extra","claim with an argument"):return
	var claim_b:=await send(host,beta,"claim")
	if not check(claim_b.get("ok")==true and stamps_of(host,BETA)==1 and acquired(host,BETA) and stamps_of(host,ALPHA)==0 and stamps_of(host,GAMMA)==0,"Beta claims the stamp once for the received letter"):return
	if not await refused(host,beta,"claim","Beta's second claim"):return
	var home_box:=desk_cell(host)+Vector2i(0,2)
	var box_key:=World.key(home_box)
	if not check(not host.world.state.objects.has(box_key),"The temporary home mailbox cell is free"):return
	host.world.state.objects[box_key]={"type":World.RESIDENT_GOALS.MAILBOX_KIND,"owner":BETA,"items":{}}
	if not await refused(host,alpha,"claim","Someone else's wooden mailbox",home_box):return
	host.world.state.objects[box_key].owner=ALPHA
	var claim_a:=await send(host,alpha,"claim",home_box)
	host.world.state.objects.erase(box_key)
	if not check(claim_a.get("ok")==true and stamps_of(host,ALPHA)==1 and acquired(host,ALPHA) and stamps_of(host,BETA)==1,"Alpha claims the stamp at his wooden mailbox"):return
	if not await refused(host,alpha,"claim","Alpha's second claim"):return
	var claim_g:=await send(host,back_gamma,"claim")
	if not check(claim_g.get("ok")==true and stamps_of(host,GAMMA)==1 and acquired(host,GAMMA),"Gamma claims the stamp once for the resident's reply"):return
	if not await refused(host,back_gamma,"claim","Gamma's second claim"):return
	if not check(stamps_of(host,ALPHA)==1 and stamps_of(host,BETA)==1 and stamps_of(host,GAMMA)==1 and record(host).claims.size()==3,"Exactly one stamp each and three claims recorded"):return
	if not check(await wait_for(func():return own(alpha).claimed==true and own(alpha).can_claim==false and own(beta).claimed==true and own(beta).can_claim==false and own(back_gamma).claimed==true and own(back_gamma).can_claim==false),"Views report claimed and no further claim"):return
	if not check(rows(alpha).size()==1 and rows(beta).size()==1 and rows(back_gamma).size()==1,"Claiming leaves each mailbox readable"):return
	# ---- Privacy across every channel ----
	for viewer in [alpha,beta,back_gamma]:
		if not check(clean(viewer,ids),"Final snapshot: no raw record, token or other player's letter"):return
	for set_of in completions.values():
		for result in set_of.values():
			var line:=JSON.stringify(result)
			for token in TOKENS:
				if not check(not line.contains(token),"Completion messages carry no raw token"):return
			for id in ids:
				if not check(not line.contains(id),"Completion messages carry no public id"):return
	for set_of in notices.values():
		for notice in set_of:
			var line:=JSON.stringify(notice)
			for token in TOKENS:
				if not check(not line.contains(token),"Notices carry no raw token"):return
	# ---- Save: inspect the real file, reload the room ----
	if not check(host.world.save(),"Host saves"):return
	if not check(FileAccess.file_exists(path),"The save file exists on disk"):return
	var parsed:Variant=JSON.parse_string(FileAccess.get_file_as_string(path))
	if not check(parsed is Dictionary and (parsed as Dictionary).has(P.KEY) and parsed[P.KEY] is Dictionary,"The save file parses and holds the drift post record"):return
	var on_disk:Dictionary=parsed[P.KEY]
	if not check(P.valid(on_disk,MAIL) and on_disk.keys().size()==2 and on_disk.posts.size()==2 and on_disk.claims.size()==3 and int(on_disk.claims[ALPHA])==1 and int(on_disk.claims[BETA])==1 and int(on_disk.claims[GAMMA])==1,"File record is valid: two letters, three claims in year 1"):return
	if not check(on_disk.posts[0].sender==GAMMA and on_disk.posts[0].target=="resident" and on_disk.posts[1].sender==ALPHA and on_disk.posts[1].target==BETA and on_disk.posts[1].phrase=="calm","File posts: Gamma's resident letter and Alpha's friend letter to Beta"):return
	if not check(int(parsed.players[BETA].inventory.get(P.REWARD,0))==1 and int(parsed.players[ALPHA].inventory.get(P.REWARD,0))==1 and int(parsed.players[GAMMA].inventory.get(P.REWARD,0))==1 and parsed.players[BETA].collection_acquired.has(P.REWARD),"File bags hold one stamp each and the collection acquisition"):return
	var saved:=World.new()
	if not check(saved.load_world(path),"Reload the saved room"):return
	var reloaded:Dictionary=saved.state.get(P.KEY,{})
	if not check(P.valid(reloaded,float(saved.state.time)) and reloaded.posts.size()==2 and reloaded.claims.size()==3,"Reloaded record is valid"):return
	var beta_back:=P.view(reloaded,BETA,float(saved.state.time))
	if not check(beta_back.mail.size()==1 and beta_back.claimed==true and beta_back.can_claim==false and beta_back.mail[0].label==P.LABEL_INCOMING,"Reloaded Beta view: the incoming letter, claimed"):return
	if not check(not JSON.stringify(beta_back).contains(ALPHA) and not JSON.stringify(P.view(reloaded,GAMMA,float(saved.state.time))).contains(P.PHRASES.calm),"Reloaded views leak no other player"):return
	# ---- Reconnect Alpha: everything settled, repeats refused ----
	var count:=host.peers.size()
	alpha.shutdown()
	if not check(await wait_for(func():return host.peers.size()==count-1),"Host saw Alpha disconnect"):return
	var back:=make_session("AlphaBack",ALPHA)
	watch(back)
	if not check(back.join(address,port,"漂流客",ROOM)==OK,"Reconnect Alpha's profile"):return
	if not check(await wait_for(func():return back.own_id==ids[0] and own(back).get("sent",false)==true and rows(back).size()==1),"Reconnected view restores Alpha's sent letter and receipt"):return
	present=[ALPHA,BETA,GAMMA]
	settle(host)
	if not check(own(back).claimed==true and own(back).can_claim==false and own(back).can_send==false and row_ok(rows(back)[0],P.LABEL_RECEIPT,P.PHRASES.calm,"shell") and stamps_of(host,ALPHA)==1 and clean(back,ids),"Reconnect: receipt, claim and send all settled; snapshot private"):return
	var settled:=JSON.stringify(record(host))
	if not await refused(host,back,"claim","claim after reconnect"):return
	if not await refused(host,back,"send:calm:shell:"+beta.own_id,"send again after reconnect"):return
	if not check(JSON.stringify(record(host))==settled and stamps_of(host,ALPHA)==1,"Reconnect repeats change nothing"):return
	# ---- Next year: one more letter, once ----
	host.world.state.time=YEAR2_SEND
	if not check(await wait_for(func():return snap_time(back)>=YEAR2_SEND-1.0 and own(back).get("year",0)==2 and own(back).get("can_send",false)==true),"Year 2 festival: Alpha may send again"):return
	if not check(own(back).sent==false and rows(back).size()==1 and own(back).claimed==true,"Year 2: last year's receipt stays, the lifetime claim stays used"):return
	var again:=await send(host,back,"send:tide:shell:resident")
	if not check(again.get("ok")==true and record(host).posts.size()==3 and int(record(host).posts[2].year)==2,"Alpha's year 2 letter to the resident is recorded"):return
	if not await refused(host,back,"send:calm:wave:resident","second letter in year 2"):return
	if not check(await wait_for(func():return own(back).sent==true and own(back).pending==true and rows(back).size()==1),"Year 2 view: sent and pending, the new reply is not delivered yet"):return
	if not check(P.valid(record(host),YEAR2_SEND+5.0) and clean(back,ids),"Final record is valid and the snapshot is private"):return
	finish(0)
