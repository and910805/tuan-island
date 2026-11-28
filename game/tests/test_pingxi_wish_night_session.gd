extends "res://tests/test_pingxi_street_session.gd"
## 平溪十分許願夜的伺服器整合：真實 loopback WS 專服（同機）+ 兩個隔離 client Session。
##
## DISCLOSURE (preseeded fixtures, not played through): picnic=true; Alpha and Beta are written straight into
## region "pingxi" beside Pingxi.STATION with travel_book.visited={home,ruifang,pingxi} (the route is opened by
## preseed, nobody rides it here) and the world clock set to spring 7 (year 1, day index 6) at 16:40.
## Everything else goes through the real Session.perform path and World save/load: paint, release, refusals,
## the per-player private view/album, the public show clock and the save round trips.
## Host-side shortcuts, all explicit: the world clock is advanced by writing host.world.state.time (forward only);
## players are moved by writing region/x/y on the host (walking is not under test; a test-set pose replaces it).
## Alpha's first lamp is placed and lifted at home through real "build"/"remove" actions after that explicit pose;
## A suitable home tile must accept the lamp and removal must restore the original item.
## The fixture save is the per-process user:// temp file removed in finish(); no player save is read or written.
const Wish=World.PINGXI_WISH
const WISH_ACTION:="pingxi_wish_night"
const OPEN_DAY:=6
const HOME_CANDIDATES:=[Vector2i(36,34),Vector2i(37,36),Vector2i(41,36),Vector2i(34,37),Vector2i(44,33),Vector2i(36,39)]
var lamp_block:="not-run"

func finish(code:int)->void:
	for index in range(sessions.size()-1,-1,-1):
		if not sessions[index].shutting_down:sessions[index].shutdown()
	for suffix in ["",".bak",".tmp",".bak.staged"]:
		if FileAccess.file_exists(path+suffix):DirAccess.remove_absolute(path+suffix)
	print("PINGXI_WISH_SESSION checks=%d exit=%d lamp_place_lift=%s"%[checks,code,lamp_block])
	quit(code)

## year>=1, zero-based day of year, minute of day -> world time.
func stamp(year:int,day:int,minute:float)->float:
	return float((year-1)*56*1440+day*1440)+minute

## One request at a time, below the production 12-per-second limit; returns the server's first notice for it.
func act(session:Session,action:String,cell:Vector2i,extra:String="")->Dictionary:
	await create_timer(0.15).timeout
	var offset:int=notices[session].size()
	session.perform(action,cell,extra)
	if not await wait_for(func():return notices[session].size()>offset):return {"ok":null,"message":"no notice"}
	return notices[session][offset]

func rec(host:Session,token:String)->Dictionary:
	var raw:Variant=host.world.state.players[token].get(Wish.KEY,{})
	return raw if raw is Dictionary else {"invalid":true}

func snap_view(session:Session)->Dictionary:
	var raw:Variant=session.snapshot.get(Wish.VIEW_KEY,{})
	return raw if raw is Dictionary else {}

func album(session:Session)->Array:
	var raw:Variant=session.snapshot.get(Wish.ALBUM_KEY,[])
	return raw if raw is Array else []

func has_key(value:Variant,name:String)->bool:
	if value is Dictionary:
		for entry in value:
			if str(entry)==name or has_key(value[entry],name):return true
	elif value is Array:
		for item in value:
			if has_key(item,name):return true
	return false

func snapshot_has_view(session:Session)->bool:
	return session.snapshot.has(Wish.VIEW_KEY)

func snap_time(session:Session)->float:
	return float(session.snapshot.get("time",-1.0))

func lamps(host:Session,token:String)->int:
	host.world.switch_region(World.REGIONS.HOME)
	var total:int=int(host.world.state.players[token].inventory.get(Wish.LAMP,0))
	for object in host.world.state.objects.values():
		if object is Dictionary and object.get("type","")==Wish.LAMP and object.get("owner",token)==token:total+=1
	return total

func bag_lamps(host:Session,token:String)->int:
	return int(host.world.state.players[token].inventory.get(Wish.LAMP,0))

func at_site(host:Session,token:String,site:Vector2i)->void:
	place(host,token,Vector2(site)+Vector2(0.5,0.5))

## Save the live world and read it back into a fresh World; returns it or null.
func reload(host:Session)->World:
	if not host.world.save():return null
	var copy:=World.new()
	if not copy.load_world(path):return null
	return copy

func run()->void:
	var paper:Vector2i=Pingxi.SITES.paper
	var square:Vector2i=Pingxi.SITES.square
	var t0:=stamp(1,OPEN_DAY,1000.0) # spring 7, 16:40
	# ---- Contract ----
	if not check(Wish.ACTION==WISH_ACTION and Wish.KEY==WISH_ACTION and Wish.VIEW_KEY=="own_pingxi_wish_night" and Wish.ALBUM_KEY=="own_pingxi_wish_album" and World.PINGXI_STREET==Pingxi and Pingxi.REGION==PX,"Contract: World.PINGXI_WISH keys and World.PINGXI_STREET"):return
	if not check(paper!=square and Wish.calendar(t0).phase=="open" and Wish.show_progress(t0)==-1.0 and not Pingxi.blocked(paper) and not Pingxi.blocked(square),"Fixture time 16:40 is the open phase before the show; both sites are walkable"):return
	# ---- Fixture: valid host world, route opened by preseed ----
	var fixture:=World.new()
	fixture.save_path=path
	fixture.state.picnic=true
	fixture.state.time=t0
	for token in [PA,PB]:
		fixture.add_player(token,"平溪客")
		var person:Dictionary=fixture.state.players[token]
		person.region=PX
		person.travel_book.visited["ruifang"]=true
		person.travel_book.visited[PX]=true
		person.x=Pingxi.STATION.x+1.5
		person.y=Pingxi.STATION.y+0.5
	if not check(World.TRANSIT.valid(fixture.state.players[PA].travel_book) and fixture.save(),"Save a picnic world with both players near Pingxi.STATION at 16:40"):return
	var seeded:=World.new()
	if not check(seeded.load_world(path) and seeded.state.players.size()==2 and seeded.state.players[PA].region==PX and absf(float(seeded.state.time)-t0)<1.0,"Fixture loads: two players in pingxi, clock at spring 7 16:40"):return
	var port:=free_port()
	if not check(port>0,"Allocate a loopback port"):return
	var host:=make_session("WishHost","wish-host")
	if not check(host.host(port,"平溪",path,ROOM,"127.0.0.1",true,"websocket")==OK and host.world.save_path==path,"Start the dedicated WS room on the fixture"):return
	var address:="ws://127.0.0.1:%d"%port
	var alpha:=make_session("Alpha",PA)
	var beta:=make_session("Beta",PB)
	if not check(alpha.join(address,port,"平溪客",ROOM)==OK and beta.join(address,port,"平溪客",ROOM)==OK,"Join two isolated clients"):return
	if not check(await wait_for(func():return not alpha.own_id.is_empty() and not beta.own_id.is_empty() and region_of(alpha)==PX and region_of(beta)==PX and not snap_view(alpha).is_empty() and not snap_view(beta).is_empty()),"Both clients are in pingxi and receive their private wish view"):return
	var players:Dictionary=host.world.state.players
	if not check(players.size()==2 and alpha.own_id!=beta.own_id,"Host holds exactly two players"):return
	at_site(host,PA,paper)
	at_site(host,PB,paper)
	# ---- Same event timing for both clients ----
	if not check(await wait_for(func():return snap_view(alpha).get("phase","")=="open" and snap_view(beta).get("phase","")=="open"),"Both clients see the open phase at 16:40"):return
	var ta:=snap_time(alpha)
	var tb:=snap_time(beta)
	if not check(ta>=t0-1.0 and tb>=t0-1.0 and absf(ta-tb)<=3.0 and Wish.calendar(ta).phase==Wish.calendar(tb).phase and Wish.show_progress(ta)==-1.0 and Wish.show_progress(tb)==-1.0,"Both clients share the same clock (%.1f vs %.1f) and no show is running before 19:00"%[ta,tb]):return
	var view_a:=snap_view(alpha)
	var view_b:=snap_view(beta)
	if not check(view_a.can_paint==true and view_a.can_release==false and view_a.pattern=="" and view_a.finished==false and view_b.can_paint==true and view_b.can_release==false and view_b.pattern=="" and view_a.year==1 and view_a.host==view_b.host,"Both start year 1: can paint, cannot release, nothing chosen"):return
	if not check(album(alpha).is_empty() and album(beta).is_empty(),"Neither client has an album yet"):return
	# ---- Refusals: wrong site, out of reach, early release ----
	var a_before:=JSON.stringify(rec(host,PA))
	var refusals:Array=[
		["paint at the square cell while standing at the paper shop",paper,square,"paint:plum"],
		["release at the paper cell",paper,paper,"release"],
		["release at the square while standing at the paper shop",paper,square,"release"],
	]
	for entry in refusals:
		at_site(host,PA,entry[1])
		var reply:Dictionary=await act(alpha,WISH_ACTION,entry[2],entry[3])
		if not check(reply.get("ok")==false and JSON.stringify(rec(host,PA))==a_before and lamps(host,PA)==0,"Refused: %s (%s)"%[entry[0],reply.get("message","")]):return
	at_site(host,PA,Pingxi.STATION)
	var far:Dictionary=await act(alpha,WISH_ACTION,paper,"paint:plum")
	if not check(far.get("ok")==false and JSON.stringify(rec(host,PA))==a_before,"Refused: paint from the station, out of reach of the paper shop"):return
	at_site(host,PA,paper)
	var bad_pattern:Dictionary=await act(alpha,WISH_ACTION,paper,"paint:moon")
	var bad_verb:Dictionary=await act(alpha,WISH_ACTION,paper,"gift:plum")
	if not check(bad_pattern.get("ok")==false and bad_verb.get("ok")==false and JSON.stringify(rec(host,PA))==a_before,"Refused: unknown pattern and unknown verb leave the record alone"):return
	# Early release needs a chosen pattern to isolate the clock rule.
	var paint_a:Dictionary=await act(alpha,WISH_ACTION,paper,"paint:plum")
	at_site(host,PB,paper)
	var paint_b:Dictionary=await act(beta,WISH_ACTION,paper,"paint:river")
	if not check(paint_a.get("ok")==true and paint_b.get("ok")==true,"Alpha paints plum, Beta paints river independently (%s / %s)"%[paint_a.get("message",""),paint_b.get("message","")]):return
	if not check(rec(host,PA).get("pattern")=="plum" and rec(host,PB).get("pattern")=="river" and rec(host,PA).get("cards",[1])==[] and rec(host,PB).get("cards",[1])==[],"Host records: Alpha plum, Beta river, no cards"):return
	if not check(await wait_for(func():return snap_view(alpha).get("pattern","")=="plum" and snap_view(beta).get("pattern","")=="river"),"Each client's own view shows only its own pattern"):return
	if not check(snap_view(alpha).can_release==false and snap_view(beta).can_release==false,"Chosen but before 19:00: neither view can release"):return
	# Repaint toggles freely before release and stays private.
	var repaint:Dictionary=await act(alpha,WISH_ACTION,paper,"paint:star")
	var back:Dictionary=await act(alpha,WISH_ACTION,paper,"paint:plum")
	if not check(repaint.get("ok")==true and back.get("ok")==true and rec(host,PA).get("pattern")=="plum" and rec(host,PB).get("pattern")=="river","Alpha can change the motif before release; Beta is untouched"):return
	at_site(host,PA,square)
	var records_before:=JSON.stringify([rec(host,PA),rec(host,PB)])
	if not check(float(host.world.state.time)<stamp(1,OPEN_DAY,1140.0),"Still before 19:00 on the host clock"):return
	var early:Dictionary=await act(alpha,WISH_ACTION,square,"release")
	if not check(early.get("ok")==false and str(early.get("message","")).contains("19:00") and JSON.stringify([rec(host,PA),rec(host,PB)])==records_before and lamps(host,PA)==0,"Early release at the square is refused (%s)"%early.get("message","")):return
	# ---- Wrong region rejection ----
	var gate:Vector2i=World.TRANSIT.points("ruifang").rail.cell
	players[PA].region="ruifang"
	place(host,PA,Vector2(gate)+Vector2(0.5,0.5))
	if not check(await wait_for(func():return region_of(alpha)=="ruifang"),"Alpha is moved to RuiFang for the region check"):return
	var wrong_paint:Dictionary=await act(alpha,WISH_ACTION,paper,"paint:star")
	var wrong_release:Dictionary=await act(alpha,WISH_ACTION,square,"release")
	if not check(wrong_paint.get("ok")==false and wrong_release.get("ok")==false and JSON.stringify([rec(host,PA),rec(host,PB)])==records_before and lamps(host,PA)==0,"Paint/release outside pingxi are rejected and change nothing"):return
	if not check(not snapshot_has_view(alpha),"Alpha's RuiFang snapshot carries no pingxi wish view"):return
	players[PA].region=PX
	at_site(host,PA,square)
	if not check(await wait_for(func():return region_of(alpha)==PX and not snap_view(alpha).is_empty()),"Alpha is back in pingxi with the view restored"):return
	# ---- 19:03: the public show ----
	var show_time:=stamp(1,OPEN_DAY,1143.0)
	host.world.state.time=show_time
	if not check(await wait_for(func():return snap_time(alpha)>=show_time-0.5 and snap_time(beta)>=show_time-0.5),"Both clients receive the 19:03 clock"):return
	ta=snap_time(alpha)
	tb=snap_time(beta)
	var pa:=Wish.show_progress(ta)
	var pb:=Wish.show_progress(tb)
	if not check(pa>=0.0 and pa<1.0 and pb>=0.0 and pb<1.0 and absf(pa-pb)<=0.25 and absf(ta-tb)<=3.0,"Both clients are inside the same 14-minute public show (progress %.3f / %.3f)"%[pa,pb]):return
	if not check(await wait_for(func():return snap_view(alpha).get("can_release",false)==true and snap_view(beta).get("can_release",false)==true),"After 19:00 both views allow release"):return
	# ---- Alpha releases; Beta stays unfinished ----
	var release_a:Dictionary=await act(alpha,WISH_ACTION,square,"release")
	if not check(release_a.get("ok")==true,"Alpha releases at 19:03 (%s)"%release_a.get("message","")):return
	var a_record:Dictionary=rec(host,PA)
	var b_record:Dictionary=rec(host,PB)
	var a_cards:Array=a_record.get("cards",[])
	if not check(a_cards.size()==1 and int(a_cards[0].year)==1 and a_cards[0].pattern=="plum" and Wish.valid(a_record,float(host.world.state.time)),"Alpha's card: year 1, plum, record valid"):return
	var b_cards:Array=b_record.get("cards",[1])
	if not check(b_record.get("pattern")=="river" and b_cards.is_empty() and Wish.valid(b_record,float(host.world.state.time)),"Beta's record is still the unreleased river choice"):return
	if not check(bag_lamps(host,PA)==1 and bag_lamps(host,PB)==0 and lamps(host,PA)==1 and lamps(host,PB)==0,"Alpha holds exactly one lamp; Beta none"):return
	if not check(await wait_for(func():return snap_view(alpha).get("finished",false)==true and album(alpha).size()==1),"Alpha's client: finished view and a one-card album"):return
	view_a=snap_view(alpha)
	view_b=snap_view(beta)
	if not check(view_a.pattern=="plum" and view_a.can_paint==false and view_a.can_release==false and view_a.history.size()==1 and view_a.history[0].pattern=="plum","Alpha's view is finished with her own plum card"):return
	if not check(view_b.pattern=="river" and view_b.finished==false and view_b.can_release==true and view_b.can_paint==true and album(beta).is_empty() and not beta.snapshot.get("players",{}).get(beta.own_id,{}).get("inventory",{}).has(Wish.LAMP),"Beta remains unfinished with his private river pattern, no album, no lamp"):return
	# Only one lamp per player this year.
	var again:Dictionary=await act(alpha,WISH_ACTION,square,"release")
	if not check(again.get("ok")==false and JSON.stringify(rec(host,PA))==JSON.stringify(a_record) and lamps(host,PA)==1,"A second release the same year is refused; still one lamp"):return
	at_site(host,PA,paper)
	var late_paint:Dictionary=await act(alpha,WISH_ACTION,paper,"paint:river")
	at_site(host,PA,square)
	if not check(late_paint.get("ok")==false and JSON.stringify(rec(host,PA))==JSON.stringify(a_record),"Alpha cannot repaint after releasing"):return
	# ---- Raw record stays private ----
	for viewer in [alpha,beta]:
		if not check(not has_key(viewer.snapshot,Wish.KEY),"A client snapshot never contains the raw %s record"%Wish.KEY):return
		var seen:Dictionary=viewer.snapshot.get("players",{})
		for id in seen:
			if not check(not seen[id].has(Wish.KEY),"Player entry %s carries no raw wish record"%id):return
	if not check(not JSON.stringify(beta.snapshot).contains(PA) and not JSON.stringify(alpha.snapshot).contains(PB),"Snapshots carry no raw token of the other player"):return
	# ---- Save round trip between the annual events: Alpha done, Beta mid-flight ----
	var saved:=reload(host)
	if not check(saved!=null and saved.state.players.size()==2,"Host saves and the file reloads with two players"):return
	var now_saved:=float(saved.state.time)
	if not check(Wish.valid(saved.state.players[PA][Wish.KEY],now_saved) and Wish.valid(saved.state.players[PB][Wish.KEY],now_saved),"Reloaded records are valid for the saved clock"):return
	if not check(Wish.view(saved.state.players[PA][Wish.KEY],now_saved).finished==true and Wish.view(saved.state.players[PA][Wish.KEY],now_saved).pattern=="plum" and Wish.view(saved.state.players[PB][Wish.KEY],now_saved).finished==false and Wish.view(saved.state.players[PB][Wish.KEY],now_saved).pattern=="river","Reload: Alpha finished with plum, Beta unfinished with river"):return
	if not check(int(saved.state.players[PA].inventory.get(Wish.LAMP,0))==1 and int(saved.state.players[PB].inventory.get(Wish.LAMP,0))==0,"Reload: lamp counts unchanged (Alpha 1, Beta 0)"):return
	# ---- Alpha's first lamp placed and lifted at home (explicit home pose, real build/remove) ----
	players[PA].region=World.REGIONS.HOME
	if not check(await wait_for(func():return region_of(alpha)==World.REGIONS.HOME),"Alpha is posed at home by the host (explicit)"):return
	var placed_cell:=Vector2i(-1,-1)
	for cell in HOME_CANDIDATES:
		place(host,PA,Vector2(cell)+Vector2(1.5,0.5))
		var attempt:Dictionary=await act(alpha,"build",cell,Wish.LAMP)
		host.world.switch_region(World.REGIONS.HOME)
		if attempt.get("ok")==true and host.world.state.objects.get(World.key(cell),{}).get("type","")==Wish.LAMP:
			placed_cell=cell
			break
	if not check(placed_cell.x>=0,"A clear home tile accepts the lamp"):return
	if not check(bag_lamps(host,PA)==0 and lamps(host,PA)==1,"Placed Alpha's first lamp at %s: it left the bag; one lamp in total"%[placed_cell]):return
	var lift:Dictionary=await act(alpha,"remove",placed_cell,"")
	host.world.switch_region(World.REGIONS.HOME)
	if not check(lift.get("ok")==true and not host.world.state.objects.has(World.key(placed_cell)) and bag_lamps(host,PA)==1 and lamps(host,PA)==1,"Lifted the lamp: back in the bag; still exactly one lamp"):return
	lamp_block="placed+lifted at %s"%[placed_cell]
	players[PA].region=PX
	at_site(host,PA,square)
	if not check(await wait_for(func():return region_of(alpha)==PX and snap_view(alpha).get("finished",false)==true),"Alpha returns to pingxi, still finished"):return
	if not check(lamps(host,PA)==1,"Alpha still owns exactly one lamp after the home detour"):return
	# ---- Beta releases independently ----
	at_site(host,PB,square)
	var release_b:Dictionary=await act(beta,WISH_ACTION,square,"release")
	if not check(release_b.get("ok")==true and rec(host,PB).get("cards",[]).size()==1 and rec(host,PB).cards[0].pattern=="river","Beta releases his own river lamp (%s)"%release_b.get("message","")):return
	if not check(lamps(host,PB)==1 and lamps(host,PA)==1 and JSON.stringify(rec(host,PA))==JSON.stringify(a_record),"One lamp each; Alpha's record is untouched by Beta's release"):return
	if not check(await wait_for(func():return snap_view(beta).get("finished",false)==true and album(beta).size()==1 and album(beta)[0].pattern=="river" and album(alpha)[0].pattern=="plum"),"Each client's album holds only its own card"):return
	var beta_again:Dictionary=await act(beta,WISH_ACTION,square,"release")
	if not check(beta_again.get("ok")==false and lamps(host,PB)==1,"Beta cannot release twice in year 1"):return
	if not check(not has_key(alpha.snapshot,Wish.KEY) and not has_key(beta.snapshot,Wish.KEY),"Raw record still never reaches either client"):return
	# ---- Save round trip after both releases ----
	var saved_two:=reload(host)
	if not check(saved_two!=null and Wish.valid(saved_two.state.players[PA][Wish.KEY],float(saved_two.state.time)) and Wish.valid(saved_two.state.players[PB][Wish.KEY],float(saved_two.state.time)) and Wish.history(saved_two.state.players[PA][Wish.KEY])[0].pattern=="plum" and Wish.history(saved_two.state.players[PB][Wish.KEY])[0].pattern=="river","Second round trip keeps both year-1 cards"):return
	# ---- Second year: no extra lamp ----
	var year2:=stamp(2,OPEN_DAY,1143.0)
	host.world.state.time=year2
	if not check(await wait_for(func():return snap_time(alpha)>=year2-0.5 and snap_time(beta)>=year2-0.5 and snap_view(alpha).get("year",0)==2 and snap_view(beta).get("year",0)==2),"Both clients reach year 2, spring 7 19:03"):return
	if not check(snap_view(alpha).finished==false and snap_view(alpha).pattern=="" and snap_view(alpha).history.size()==1 and snap_view(beta).finished==false and album(alpha).size()==1,"Year 2 starts clean for both; history persists"):return
	at_site(host,PA,paper)
	var p2a:Dictionary=await act(alpha,WISH_ACTION,paper,"paint:star")
	at_site(host,PA,square)
	var r2a:Dictionary=await act(alpha,WISH_ACTION,square,"release")
	at_site(host,PB,paper)
	var p2b:Dictionary=await act(beta,WISH_ACTION,paper,"paint:plum")
	at_site(host,PB,square)
	var r2b:Dictionary=await act(beta,WISH_ACTION,square,"release")
	if not check(p2a.get("ok")==true and r2a.get("ok")==true and p2b.get("ok")==true and r2b.get("ok")==true,"Both paint and release again in year 2 (%s / %s)"%[r2a.get("message",""),r2b.get("message","")]):return
	if not check(rec(host,PA).cards.size()==2 and rec(host,PA).cards[1].year==1+1 and rec(host,PA).cards[1].pattern=="star" and rec(host,PB).cards.size()==2 and rec(host,PB).cards[1].pattern=="plum","Year 2 adds one card each (Alpha star, Beta plum)"):return
	if not check(lamps(host,PA)==1 and lamps(host,PB)==1 and bag_lamps(host,PA)+bag_lamps(host,PB)==2,"No second lamp in year 2: still one per player"):return
	if not check(await wait_for(func():return album(alpha).size()==2 and album(beta).size()==2),"Both albums now show two years"):return
	var again2:Dictionary=await act(alpha,WISH_ACTION,square,"release")
	if not check(again2.get("ok")==false and lamps(host,PA)==1,"A repeat release in year 2 is refused"):return
	if not check(not has_key(alpha.snapshot,Wish.KEY) and not has_key(beta.snapshot,Wish.KEY),"Raw record private through year 2"):return
	# ---- Final round trip ----
	var saved_three:=reload(host)
	if not check(saved_three!=null and Wish.valid(saved_three.state.players[PA][Wish.KEY],float(saved_three.state.time)) and Wish.history(saved_three.state.players[PA][Wish.KEY]).size()==2 and Wish.history(saved_three.state.players[PB][Wish.KEY]).size()==2 and int(saved_three.state.players[PA].inventory.get(Wish.LAMP,0))==1 and int(saved_three.state.players[PB].inventory.get(Wish.LAMP,0))==1,"Final reload: two cards each, one lamp each"):return
	finish(0)
