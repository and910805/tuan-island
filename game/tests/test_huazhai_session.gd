extends "res://tests/network_egg_basket.gd"
## 第 19 章元宵・花宅燈路的伺服器整合：World.act（真實動作路徑、回收收據、存檔重載）與
## 真實 loopback WS 專服兩位玩家的本人 view。
##
## Contract (World.HUAZHAI = H): ACTION/KEY "huazhai_festival", VIEW_KEY "own_huazhai_festival",
## BOARD (40,29), STATION_CELLS {1:(34,27),2:(44,35),3:(49,32)}, extras "join" / "finale" at BOARD and
## "light:<stop>:<1-based answer>" at the stop's cell, reach 3.2, home region + picnic gate.
## First successful finale reward per identity grants exactly one KEEPSAKE ("huazhai_keepsake_lantern").
##
## DISCLOSURE (preseeded fixtures, not played through): picnic=true is written directly; the clock is
## written on world.state.time; positions are written on players[token].x/y (nobody walks, so the
## route to the board/lamps is not proven unobstructed). Reach and cell rules still go through act().
const H=World.HUAZHAI
const Shades=World.HUAZHAI_SHADES
const Weather=preload("res://scripts/weather.gd")
const ALPHA:="huazhai-net-alpha-7f3q"
const BETA:="huazhai-net-beta-9k2m"
const GAMMA:="huazhai-net-gamma-1x8z"
const DAY:=1440.0
const OPEN1:=9.0*1440.0+1080.0
const YEAR:=56.0*1440.0
var w:World
var rid:=0
var direct_path:="user://huazhai-direct-%d.json"%OS.get_process_id()
var stall_path:="user://huazhai-stall-%d.json"%OS.get_process_id()

func finish(code:int)->void:
	for index in range(sessions.size()-1,-1,-1):
		if not sessions[index].shutting_down:sessions[index].shutdown()
	for file in [path,direct_path,stall_path]:
		for suffix in ["",".bak",".tmp",".bak.staged"]:
			if FileAccess.file_exists(file+suffix):DirAccess.remove_absolute(file+suffix)
	print("HUAZHAI_SESSION checks=%d exit=%d"%[checks,code])
	quit(code)

## `at` is a cell (Vector2i, stand at cell+offset) or an exact world position (Vector2).
func place(world:World,token:String,at:Variant,offset:=Vector2(0.5,0.5))->void:
	var person:Dictionary=world.state.players[token]
	var spot:Vector2=at if at is Vector2 else Vector2(at)+offset
	person.x=spot.x
	person.y=spot.y

## Real World.act path with a fresh request id; the player stands on `stand` (defaults to the target).
func act(token:String,cell:Vector2i,extra:String,stand:Variant=null)->Dictionary:
	place(w,token,cell if stand==null else stand)
	rid+=1
	return w.act(token,"hz-%d"%rid,H.ACTION,cell,extra)

func okay(r:Dictionary)->bool:
	return r.get("ok")==true

func record()->Dictionary:
	var raw:Variant=w.state.get(H.KEY,{})
	return raw if raw is Dictionary else {}

func canon(value:Variant)->Variant:
	return JSON.parse_string(JSON.stringify(value))

func bag(token:String)->int:
	return int(w.state.players[token].inventory.get(H.KEEPSAKE,0))

func view(token:String)->Dictionary:
	return H.view(record(),token,float(w.state.time))

## Refusal that leaves the whole world state (record, bags, coins) byte-identical in JSON form.
func footprint()->String:
	var people:Dictionary={}
	for t:String in w.state.players:
		var person:Dictionary=w.state.players[t]
		people[t]={"coins":person.get("coins"),"inventory":person.get("inventory")}
	return JSON.stringify({"has":w.state.has(H.KEY),"record":w.state.get(H.KEY,null),"people":people},"",true)

func refused(token:String,cell:Vector2i,extra:String,message:String,stand:Variant=null)->bool:
	var before:=footprint()
	var r:=act(token,cell,extra,stand)
	return check(not okay(r) and footprint()==before,message+" (refused, nothing changed): "+str(r.get("message","")))

func new_world(save_path:String)->World:
	var world:=World.new()
	world.save_path=save_path
	world.state.picnic=true
	world.state.time=OPEN1-60.0
	for token in [ALPHA,BETA,GAMMA]:
		world.add_player(token,"花宅客")
		place(world,token,H.BOARD)
		world.state.players[token].coins=50
	return world

func run()->void:
	if not check(H.ACTION=="huazhai_festival" and H.KEY=="huazhai_festival" and H.VIEW_KEY=="own_huazhai_festival","Contract constants"):return
	if not check(H.BOARD==Vector2i(40,29) and H.STATION_CELLS=={1:Vector2i(34,27),2:Vector2i(44,35),3:Vector2i(49,32)},"Board and lamp cells match the contract"):return
	if not check(H.KEEPSAKE=="huazhai_keepsake_lantern" and str(World.NAMES.get(H.KEEPSAKE,""))=="花宅小燈","Keepsake item id and name"):return
	if not direct_world():return
	if not stall_world():return
	if not seasonal_world():return
	await network_part()

# ---------------------------------------------------------------- 手作燈攤 (batch 4)
## Contract: H.STALL_CELL (39,34), extra "buy:<id>" for id in H.STALL_OFFERS (positive int price), reach 3.2,
## open only while H.venue_phase(...)=="open" for that player (public night; afterwards own joined+unfinished).
const SPRING11:=10.0*1440.0+600.0
const CLOSE1:=9.0*1440.0+1380.0
const LAMP:="paper_tea_lamp"
const POT:="flower_pot"

func coins(token:String)->int:
	return int(w.state.players[token].coins)

func held(token:String,item:String)->int:
	return int(w.state.players[token].inventory.get(item,0))

func buy(token:String,item:String,stand:Variant=null)->Dictionary:
	return act(token,H.STALL_CELL,"buy:"+item,stand)

func free_cell()->Vector2i:
	for probe in range(0,16):
		var c:=Vector2i(50+probe%4,22+probe/4)
		if not w.blocked(c) and not w.state.objects.has(World.key(c)) and not w.state.objects.has(World.key(c+Vector2i(1,0))):return c
	return Vector2i(-1,-1)

func build_at(token:String,cell:Vector2i,kind:String)->Dictionary:
	place(w,token,cell,Vector2(1.5,0.5))
	rid+=1
	return w.act(token,"hz-%d"%rid,"build",cell,kind)

func remove_at(token:String,cell:Vector2i)->Dictionary:
	place(w,token,cell,Vector2(1.5,0.5))
	rid+=1
	return w.act(token,"hz-%d"%rid,"remove",cell,"")

func stall_world()->bool:
	if not check(H.STALL_CELL==Vector2i(39,34),"Stall cell matches the contract"):return false
	if not check(H.STALL_OFFERS.size()>=2 and not H.STALL_OFFERS.has(H.KEEPSAKE),"At least two goods; the keepsake is not sold"):return false
	for item:String in H.STALL_OFFERS:
		if not check(H.STALL_OFFERS[item] is int and int(H.STALL_OFFERS[item])>0,"Price of %s is a positive int"%item):return false
		if not check(World.BUILD.has(item) and World.NAMES.has(item),"%s is a named, placeable build kind"%item):return false
		if not check(not item.ends_with("_kit") and item not in ["lantern_post","mine_lantern",H.KEEPSAKE],"%s is not an event prize"%item):return false
	if not check(H.STALL_OFFERS.has(LAMP) and H.STALL_OFFERS.has(POT),"Goods are the paper tea lamp and the pottery flower pot"):return false
	w=new_world(stall_path)
	for t in [ALPHA,BETA,GAMMA]:w.state.players[t].coins=2000
	var lamp_price:=int(H.STALL_OFFERS[LAMP])
	var pot_price:=int(H.STALL_OFFERS[POT])
	# Gates.
	w.state.time=OPEN1
	w.state.picnic=false
	if not refused(GAMMA,H.STALL_CELL,"buy:"+LAMP,"Stall closed before the picnic"):return false
	w.state.picnic=true
	w.state.time=OPEN1-1.0
	if not check(w.huazhai_venue_phase(GAMMA)=="preparation","Preparation phase before 18:00"):return false
	if not refused(GAMMA,H.STALL_CELL,"buy:"+LAMP,"Stall not selling during preparation"):return false
	w.state.time=OPEN1
	if not check(w.huazhai_venue_phase(GAMMA)=="open","Open night is public for a non-member"):return false
	for bad in ["buy:","buy:"+H.KEEPSAKE,"buy:wood","buy:Paper_tea_lamp","buy: "+LAMP,"buy:"+LAMP+" ","buy:lantern_post_kit","buy:"+LAMP+":2"]:
		if not refused(GAMMA,H.STALL_CELL,bad,"Malformed or unsold goods '%s'"%bad):return false
	if not refused(GAMMA,H.BOARD,"buy:"+LAMP,"Buying at the board cell"):return false
	if not refused(GAMMA,H.STALL_CELL,"buy:"+LAMP,"Buying from 3.3 tiles",Vector2(H.STALL_CELL)+Vector2(0.5+3.3,0.5)):return false
	w.state.players[GAMMA].coins=lamp_price-1
	if not refused(GAMMA,H.STALL_CELL,"buy:"+LAMP,"Buying with one coin short"):return false
	w.state.players[GAMMA].coins=2000
	w.state.players[GAMMA].inventory[LAMP]=World.ITEM_CATALOG.stack_limit(LAMP)
	if not refused(GAMMA,H.STALL_CELL,"buy:"+LAMP,"Buying with a full stack"):return false
	w.state.players[GAMMA].inventory.erase(LAMP)
	# Purchase, same-id replay, normal repeat.
	var edge:=buy(GAMMA,LAMP,Vector2(H.STALL_CELL)+Vector2(0.5+3.15,0.5))
	if not check(okay(edge) and coins(GAMMA)==2000-lamp_price and held(GAMMA,LAMP)==1,"Buy at 3.15 tiles debits exactly once: "+str(edge.get("message",""))):return false
	place(w,GAMMA,H.STALL_CELL)
	var fixed:="hz-stall-fixed"
	var first:=w.act(GAMMA,fixed,H.ACTION,H.STALL_CELL,"buy:"+LAMP)
	if not check(okay(first) and held(GAMMA,LAMP)==2 and coins(GAMMA)==2000-2*lamp_price,"Second purchase with a new id"):return false
	var again:=w.act(GAMMA,fixed,H.ACTION,H.STALL_CELL,"buy:"+LAMP)
	if not check(held(GAMMA,LAMP)==2 and coins(GAMMA)==2000-2*lamp_price,"Resending the same request id buys nothing more: "+str(again)):return false
	if not check(okay(buy(GAMMA,POT)) and held(GAMMA,POT)==1 and coins(GAMMA)==2000-2*lamp_price-pot_price,"Flower pot purchase"):return false
	if not check(bag(GAMMA)==0 and not w.state.has(H.KEY),"Buying never grants the keepsake or touches the record"):return false
	# After 23:00 and the replay days: only own joined, unfinished players.
	if not check(okay(act(ALPHA,H.BOARD,"join")),"Alpha joins on the night"):return false
	w.state.time=CLOSE1+60.0
	if not refused(GAMMA,H.STALL_CELL,"buy:"+POT,"Non-member after 23:00"):return false
	if not check(w.huazhai_venue_phase(ALPHA)=="open" and okay(buy(ALPHA,POT)),"Joined, unfinished Alpha buys after 23:00"):return false
	w.state.time=SPRING11
	if not refused(BETA,H.STALL_CELL,"buy:"+POT,"Non-member on a replay day"):return false
	if not check(okay(act(BETA,H.BOARD,"join")) and okay(buy(BETA,POT)),"Beta joins the replay and buys"):return false
	if not check(okay(act(BETA,H.BOARD,"finale")) and bag(BETA)==1,"Beta finishes with the keepsake"):return false
	if not check(w.huazhai_venue_phase(BETA)=="" and w.huazhai_venue_phase(ALPHA)=="open","Finishing closes only Beta's replay venue"):return false
	if not refused(BETA,H.STALL_CELL,"buy:"+POT,"Finished Beta cannot keep the replay stall open"):return false
	if not check(okay(act(BETA,H.BOARD,"finale")) and bag(BETA)==1,"Beta may replay the finale alone, no second keepsake"):return false
	if not check(okay(buy(ALPHA,LAMP)),"Alpha (unfinished) still buys"):return false
	# Cross-year: lifetime claim does not stand in for this year's finish.
	w.state.time=YEAR+2.0*DAY
	if not refused(ALPHA,H.STALL_CELL,"buy:"+POT,"Last year's unfinished member in year-2 upcoming"):return false
	w.state.time=YEAR+SPRING11
	if not check(okay(act(BETA,H.BOARD,"join")),"Past claimant Beta joins the year-2 replay"):return false
	if not check(int(record().year)==2 and (record().done as Array).is_empty() and (record().claimed as Array)==[BETA],"Year-2 reset clears done, keeps the lifetime claim"):return false
	if not check(w.huazhai_venue_phase(BETA)=="open" and okay(buy(BETA,POT)),"Year-2 claimant has an open replay stall"):return false
	if not check(okay(act(BETA,H.BOARD,"finale")) and bag(BETA)==1 and w.huazhai_venue_phase(BETA)=="","Year-2 finale: no new keepsake, venue closes"):return false
	if not refused(BETA,H.STALL_CELL,"buy:"+POT,"Year-2 finished Beta"):return false
	# Placement: bought lamp places from the bag and returns as itself (no material refund).
	var cell:=free_cell()
	if not check(cell.x>=0,"Found a free cell for stall goods"):return false
	var materials:=["bamboo","cotton_cloth","copper_ingot"]
	for m in materials:w.state.players[GAMMA].inventory.erase(m)
	var built:=build_at(GAMMA,cell,LAMP)
	var obj:Dictionary=w.state.objects.get(World.key(cell),{})
	if not check(okay(built) and str(obj.get("type",""))==LAMP and obj.get(H.STALL_FIELD)==true and held(GAMMA,LAMP)==1,"Bought lamp placed from the bag: "+str(built.get("message",""))):return false
	if not check(World.SAVE_SCHEMA.validate(canon(w.state),World.CROPS,World.BUILD,World.RECIPES,World.SIZE,World.TREE_TIME),"Schema accepts the JSON form with a placed stall lamp"):return false
	if not check(w.save(),"Save with a placed stall lamp"):return false
	var reload:=World.new()
	if not check(reload.load_world(stall_path),"Reload with a placed stall lamp (schema accepts the field)"):return false
	w=reload
	if not check(w.state.objects.get(World.key(cell),{}).get(H.STALL_FIELD)==true,"Stall field survives reload"):return false
	var removed:=remove_at(GAMMA,cell)
	if not check(okay(removed) and held(GAMMA,LAMP)==2 and materials.all(func(m):return held(GAMMA,m)==0),"Removing returns the lamp, never materials: "+str(removed.get("message",""))):return false
	# A lamp built from materials keeps its normal refund.
	w.state.players[GAMMA].inventory.erase(LAMP)
	var cost:Dictionary=World.BUILD[LAMP]
	for m in materials:w.state.players[GAMMA].inventory[m]=int(cost[m])
	if not check(okay(build_at(GAMMA,cell,LAMP)) and not w.state.objects.get(World.key(cell),{}).has(H.STALL_FIELD),"Material-built lamp has no stall field"):return false
	if not check(okay(remove_at(GAMMA,cell)) and held(GAMMA,LAMP)==0 and materials.all(func(m):return held(GAMMA,m)==int(cost[m])),"Material-built lamp refunds its materials"):return false
	if not check(okay(build_at(GAMMA,cell,POT)) and held(GAMMA,POT)==0 and str(w.state.objects.get(World.key(cell),{}).get("type",""))==POT,"Bought flower pot places"):return false
	if not check(okay(remove_at(GAMMA,cell)) and held(GAMMA,POT)==1,"Flower pot returns as itself"):return false
	return true

# ---------------------------------------------------------------- seasonal rotation (planned API)
## Contract: H.stall_offers(time:float)->Dictionary = base H.STALL_OFFERS (unchanged) plus one 150-coin
## furniture: odd year huazhai_plum_lantern, even year huazhai_wave_lantern. World.act "buy:<id>" uses it for
## public night and replay alike; the other year's lantern is refused. Both stay placeable and refundable.
const PLUM:="huazhai_plum_lantern"
const WAVE:="huazhai_wave_lantern"
const SEASON_PRICE:=150

func offers_ok(time:float,here:String,there:String,label:String)->bool:
	var table:=H.stall_offers(time)
	for item:String in H.STALL_OFFERS:
		if not check(table.get(item)==H.STALL_OFFERS[item],"%s: base %s keeps its price"%[label,item]):return false
	if not check(int(table.get(here,-1))==SEASON_PRICE and table.get(here) is int,"%s: %s costs 150"%[label,here]):return false
	return check(not table.has(there) and table.size()==H.STALL_OFFERS.size()+1,"%s: only one seasonal lantern, not %s"%[label,there])

func seasonal_world()->bool:
	if not check(H.STALL_OFFERS=={"paper_tea_lamp":180,"flower_pot":45},"Base stall offers and prices remain"):return false
	for item in [PLUM,WAVE]:
		if not check(World.BUILD.has(item) and World.NAMES.has(item) and not H.STALL_OFFERS.has(item),"%s is named, placeable and not a base offer"%item):return false
	if not offers_ok(OPEN1,PLUM,WAVE,"Year 1") or not offers_ok(YEAR+OPEN1,WAVE,PLUM,"Year 2") or not offers_ok(2.0*YEAR+OPEN1,PLUM,WAVE,"Year 3"):return false
	w=new_world(stall_path)
	for t in [ALPHA,BETA,GAMMA]:w.state.players[t].coins=3000
	var cell:=free_cell()
	if not check(cell.x>=0,"Found a free cell for seasonal lanterns"):return false
	# Year 1 public night: plum sold once per request id, wave refused.
	w.state.time=OPEN1
	var start:=coins(GAMMA)
	if not refused(GAMMA,H.STALL_CELL,"buy:"+WAVE,"Wave lantern in an odd year"):return false
	place(w,GAMMA,H.STALL_CELL)
	var fixed:="hz-season-plum"
	var first:=w.act(GAMMA,fixed,H.ACTION,H.STALL_CELL,"buy:"+PLUM)
	var again:=w.act(GAMMA,fixed,H.ACTION,H.STALL_CELL,"buy:"+PLUM)
	if not check(okay(first) and held(GAMMA,PLUM)==1 and coins(GAMMA)==start-SEASON_PRICE,"Plum bought exactly once despite replay: "+str(first.get("message",""))+" / "+str(again)):return false
	if not check(okay(buy(GAMMA,PLUM)) and held(GAMMA,PLUM)==2 and coins(GAMMA)==start-2*SEASON_PRICE,"A new request id buys a second plum"):return false
	if not check(okay(buy(GAMMA,LAMP)) and coins(GAMMA)==start-2*SEASON_PRICE-int(H.STALL_OFFERS[LAMP]),"Base lamp keeps its old price beside the rotation"):return false
	# Year 1 replay day: member buys plum, still no wave.
	w.state.time=SPRING11
	if not check(okay(act(BETA,H.BOARD,"join")) and w.huazhai_venue_phase(BETA)=="open","Beta joins the year-1 replay"):return false
	if not refused(BETA,H.STALL_CELL,"buy:"+WAVE,"Wave lantern on an odd-year replay day"):return false
	var beta_start:=coins(BETA)
	if not check(okay(buy(BETA,PLUM)) and held(BETA,PLUM)==1 and coins(BETA)==beta_start-SEASON_PRICE,"Plum sold during the odd-year replay"):return false
	# Placement from the bag, save, reload, removal returns the same item.
	var materials:=["bamboo","cotton_cloth","copper_ingot","wood","stone"]
	for m in materials:w.state.players[GAMMA].inventory.erase(m)
	if not check(okay(build_at(GAMMA,cell,PLUM)) and held(GAMMA,PLUM)==1 and str(w.state.objects.get(World.key(cell),{}).get("type",""))==PLUM,"Bought plum lantern places from the bag"):return false
	if not check(not w.blocked(cell),"The placed plum lantern is walkable"):return false
	if not check(World.SAVE_SCHEMA.validate(canon(w.state),World.CROPS,World.BUILD,World.RECIPES,World.SIZE,World.TREE_TIME),"Schema accepts a placed plum lantern"):return false
	if not check(w.save(),"Save with a placed plum lantern"):return false
	var reload:=World.new()
	if not check(reload.load_world(stall_path),"Reload with a placed plum lantern"):return false
	w=reload
	if not check(str(w.state.objects.get(World.key(cell),{}).get("type",""))==PLUM,"Plum lantern survives reload"):return false
	# Year 2 public night (non-member): wave sold, plum refused, last year's plum still placeable/refundable.
	w.state.time=YEAR+OPEN1
	if not check(w.huazhai_venue_phase(GAMMA)=="open","Year 2 public night is open for a non-member"):return false
	if not refused(GAMMA,H.STALL_CELL,"buy:"+PLUM,"Plum lantern in an even year"):return false
	var y2:=coins(GAMMA)
	place(w,GAMMA,H.STALL_CELL)
	var wave_id:="hz-season-wave"
	var wave1:=w.act(GAMMA,wave_id,H.ACTION,H.STALL_CELL,"buy:"+WAVE)
	var wave2:=w.act(GAMMA,wave_id,H.ACTION,H.STALL_CELL,"buy:"+WAVE)
	if not check(okay(wave1) and held(GAMMA,WAVE)==1 and coins(GAMMA)==y2-SEASON_PRICE,"Wave bought exactly once despite replay: "+str(wave1.get("message",""))+" / "+str(wave2)):return false
	var removed:=remove_at(GAMMA,cell)
	if not check(okay(removed) and held(GAMMA,PLUM)==2 and materials.all(func(m):return held(GAMMA,m)==0),"Last year's plum refunds as itself, no materials: "+str(removed.get("message",""))):return false
	if not check(okay(build_at(GAMMA,cell,PLUM)) and okay(remove_at(GAMMA,cell)) and held(GAMMA,PLUM)==2,"Plum stays placeable and refundable in an even year"):return false
	if not check(okay(build_at(GAMMA,cell,WAVE)) and str(w.state.objects.get(World.key(cell),{}).get("type",""))==WAVE,"Wave lantern places"):return false
	if not check(not w.blocked(cell),"The placed wave lantern is walkable"):return false
	if not check(okay(remove_at(GAMMA,cell)) and held(GAMMA,WAVE)==1 and materials.all(func(m):return held(GAMMA,m)==0),"Wave lantern refunds as itself"):return false
	# Year 2 replay day: a joined member sees wave only.
	w.state.time=YEAR+SPRING11
	if not check(okay(act(ALPHA,H.BOARD,"join")) and int(record().year)==2 and w.huazhai_venue_phase(ALPHA)=="open","Alpha joins the year-2 replay"):return false
	if not refused(ALPHA,H.STALL_CELL,"buy:"+PLUM,"Plum lantern on an even-year replay day"):return false
	var alpha_start:=coins(ALPHA)
	if not check(okay(buy(ALPHA,WAVE)) and held(ALPHA,WAVE)==1 and coins(ALPHA)==alpha_start-SEASON_PRICE,"Wave sold during the even-year replay"):return false
	# Year 3 rotates back.
	w.state.time=2.0*YEAR+OPEN1
	if not refused(GAMMA,H.STALL_CELL,"buy:"+WAVE,"Wave lantern again refused in year 3"):return false
	if not check(okay(buy(GAMMA,PLUM)),"Plum is on sale again in year 3"):return false
	return true

# ---------------------------------------------------------------- direct World.act
func direct_world()->bool:
	w=new_world(direct_path)
	if not check(w.save(),"Save a fresh fixture"):return false
	# Gate: picnic.
	w.state.picnic=false
	w.state.time=OPEN1
	if not refused(ALPHA,H.BOARD,"join","Join refused before the picnic"):return false
	w.state.picnic=true
	# Too early (preparation day evening before 18:00).
	w.state.time=OPEN1-1.0
	if not refused(ALPHA,H.BOARD,"join","Join refused before 18:00 on the festival day"):return false
	if not check(not w.state.has(H.KEY),"No record written by refusals"):return false
	w.state.time=OPEN1
	# Wrong cell / too far / malformed.
	if not refused(ALPHA,H.STATION_CELLS[1],"join","Join refused at a lamp cell"):return false
	if not refused(ALPHA,H.BOARD,"join","Join refused from 3.3 tiles away",Vector2(H.BOARD)+Vector2(0.5+3.3,0.5)):return false
	for bad in ["","JOIN","join:1","finale:1","light","light:1","light:1:1:1","light:0:1","light:4:1","light:1:0","light:1:4","light:01:1","light: 1:1","light:a:b","dance"]:
		if not refused(ALPHA,H.BOARD if not bad.begins_with("light") else H.STATION_CELLS[1],bad,"Malformed extra '%s'"%bad):return false
	if not refused(ALPHA,H.STATION_CELLS[1],"light:1:1","Light before joining"):return false
	if not refused(ALPHA,H.BOARD,"finale","Finale before joining"):return false
	# Reach boundary: just inside 3.2 tiles is allowed (3.3 was refused above).
	var edge:=act(ALPHA,H.BOARD,"join",Vector2(H.BOARD)+Vector2(0.5+3.15,0.5))
	if not check(okay(edge),"Alpha joins at the board from 3.15 tiles: "+str(edge.get("message",""))):return false
	if not check(okay(act(BETA,H.BOARD,"join")),"Beta joins"):return false
	if not refused(ALPHA,H.BOARD,"join","Alpha cannot join twice"):return false
	var r:=record()
	if not check(int(r.get("year",0))==1 and (r.get("members",[]) as Array)==[ALPHA,BETA] and (r.get("lit",[1]) as Array).is_empty(),"Record year 1, two members, nothing lit"):return false
	# Lights: wrong place, far, wrong answer, non-member, same lamp twice.
	if not refused(BETA,H.BOARD,"light:1:1","Light at the board"):return false
	if not refused(BETA,H.STATION_CELLS[2],"light:1:1","Light lamp 1 from lamp 2's cell"):return false
	if not refused(BETA,H.STATION_CELLS[1],"light:1:1","Light from too far",Vector2(H.STATION_CELLS[1])+Vector2(0.5,0.5+3.5)):return false
	if not refused(BETA,H.STATION_CELLS[1],"light:1:2","Wrong riddle answer"):return false
	if not refused(GAMMA,H.STATION_CELLS[1],"light:1:1","Non-member light"):return false
	if not refused(ALPHA,H.STATION_CELLS[1],"finale","Finale at a lamp cell"):return false
	if not check(okay(act(ALPHA,H.STATION_CELLS[1],"light:1:1")),"Alpha lights lamp 1"):return false
	if not refused(BETA,H.STATION_CELLS[1],"light:1:1","Beta cannot relight the same shared lamp"):return false
	if not check(okay(act(BETA,H.STATION_CELLS[2],"light:2:2")),"Beta lights lamp 2"):return false
	if not check((record().get("lit",[]) as Array)==[1,2],"Both players see the shared lamps [1,2]"):return false
	var va:=view(ALPHA)
	var vb:=view(BETA)
	if not check(va.get("lit")==[1,2] and vb.get("lit")==[1,2] and int(va.get("guests",0))==2 and va.get("joined")==true and vb.get("joined")==true,"Shared progress in both own views"):return false
	# Public projection never carries the raw record.
	var home:=w.region_snapshot(World.REGIONS.HOME)
	if not check(not home.has(H.KEY) and not JSON.stringify(home).contains(H.KEY),"Region snapshot omits the raw record"):return false
	# Save + reload mid-festival.
	if not check(w.save(),"Save mid-festival"):return false
	var before_reload:Variant=canon(w.state.get(H.KEY))
	var w2:=World.new()
	if not check(w2.load_world(direct_path),"Reload the saved world"):return false
	var loaded:Variant=w2.state.get(H.KEY)
	if not check(loaded is Dictionary and typeof(loaded.year)==TYPE_INT and typeof((loaded.lit as Array)[0])==TYPE_INT,"Reload normalizes year/lit to int"):return false
	if not check(JSON.stringify(canon(loaded))==JSON.stringify(before_reload),"Reloaded record equals the saved record"):return false
	w=w2
	w.state.time=OPEN1+30.0
	if not check(okay(act(ALPHA,H.STATION_CELLS[3],"light:3:3")),"Alpha lights lamp 3 after reload"):return false
	# Finale: one reward, atomic with the bag cap.
	var limit:=World.ITEM_CATALOG.stack_limit(H.KEEPSAKE)
	if not check(limit>=1,"Keepsake has a positive stack limit"):return false
	w.state.players[BETA].inventory[H.KEEPSAKE]=limit
	if not refused(BETA,H.BOARD,"finale","Finale refused while the keepsake stack is full"):return false
	if not check(not (record().claimed as Array).has(BETA),"A refused finale does not mark the reward claimed"):return false
	w.state.players[BETA].inventory.erase(H.KEEPSAKE)
	var coins_before:=int(w.state.players[ALPHA].coins)
	rid+=1
	var fin_id:="hz-%d"%rid
	place(w,ALPHA,H.BOARD)
	var fin:=w.act(ALPHA,fin_id,H.ACTION,H.BOARD,"finale")
	if not check(okay(fin) and bag(ALPHA)==1,"Alpha's first finale grants exactly one keepsake: "+str(fin.get("message",""))):return false
	var replay:=w.act(ALPHA,fin_id,H.ACTION,H.BOARD,"finale")
	if not check(okay(replay) and bag(ALPHA)==1,"Replaying the same request id grants nothing more"):return false
	if not check(okay(act(ALPHA,H.BOARD,"finale")) and bag(ALPHA)==1,"A second finale gives no second keepsake"):return false
	if not check(int(w.state.players[ALPHA].coins)==coins_before,"Finale does not change coins"):return false
	if not check(okay(act(BETA,H.BOARD,"finale")) and bag(BETA)==1,"Beta's first finale grants one keepsake"):return false
	if not refused(GAMMA,H.BOARD,"finale","Non-member finale"):return false
	if not check(bag(GAMMA)==0,"Gamma got nothing"):return false
	# Privacy of the own view: no identity strings.
	for t in [ALPHA,BETA,GAMMA]:
		var text:=JSON.stringify(view(t))
		if not check(not text.contains(ALPHA) and not text.contains(BETA) and not text.contains(GAMMA) and not text.contains("answer"),"Own view for %s holds no identity or answer"%t):return false
	if not check(view(GAMMA).get("joined")==false and view(GAMMA).get("claimed")==false and int(view(GAMMA).get("guests",0))==2,"Gamma sees only the count"):return false
	# Placement of the keepsake.
	if not placement():return false
	# Next year: old record kept until a new edition opens; reward stays lifetime.
	if not check(w.save(),"Save after the finale"):return false
	var w3:=World.new()
	if not check(w3.load_world(direct_path),"Reload after the finale"):return false
	w=w3
	w.state.time=YEAR+2.0*DAY
	if not check(int(record().get("year",0))==1 and (record().get("lit",[]) as Array)==[1,2,3],"Year-1 record survives into year 2 before the festival"):return false
	if not refused(GAMMA,H.BOARD,"join","No join in year 2 before the festival"):return false
	if not check(okay(act(ALPHA,H.BOARD,"finale")) and bag(ALPHA)==1,"Year-1 member may still play the finale with no reward"):return false
	w.state.time=YEAR+OPEN1
	if not check(okay(act(GAMMA,H.BOARD,"join")),"Gamma opens the year-2 edition"):return false
	var r2:=record()
	if not check(int(r2.year)==2 and (r2.members as Array)==[GAMMA] and (r2.lit as Array).is_empty() and (r2.claimed as Array)==[ALPHA,BETA],"Year-2 reset keeps lifetime claims"):return false
	if not check(okay(act(ALPHA,H.BOARD,"join")) and okay(act(ALPHA,H.BOARD,"finale")) and bag(ALPHA)==1,"Alpha rejoins in year 2 but gets no second keepsake"):return false
	if not check(okay(act(GAMMA,H.BOARD,"finale")) and bag(GAMMA)==1,"Gamma gets a first keepsake in year 2"):return false
	# Old saves without the key load and give an empty view.
	var old:=new_world(direct_path)
	if not check(old.save(),"Save an old-style world without the record"):return false
	var w4:=World.new()
	if not check(w4.load_world(direct_path) and not w4.state.has(H.KEY),"Old save loads without the record"):return false
	var empty_view:=H.view(w4.state.get(H.KEY,{}),ALPHA,OPEN1)
	if not check(int(empty_view.year)==0 and int(empty_view.guests)==0 and empty_view.can_join==true,"Old save view is empty and joinable at open"):return false
	# Corrupt record is refused by the schema.
	var bad_state:Dictionary=canon(w4.state)
	bad_state[H.KEY]={"year":1,"members":[ALPHA,ALPHA],"lit":[],"claimed":[]}
	if not check(not World.SAVE_SCHEMA.validate(bad_state,World.CROPS,World.BUILD,World.RECIPES,World.SIZE,World.TREE_TIME),"Schema rejects a corrupt record"):return false
	var good_state:Dictionary=canon(w4.state)
	good_state[H.KEY]={"year":1.0,"members":[ALPHA],"lit":[2.0],"claimed":[]}
	if not check(World.SAVE_SCHEMA.validate(good_state,World.CROPS,World.BUILD,World.RECIPES,World.SIZE,World.TREE_TIME),"Schema accepts a JSON-float record"):return false
	return true

## The keepsake places as a normal non-blocking home decoration and returns on removal.
func placement()->bool:
	var cell:=Vector2i(52,24)
	var person:Dictionary=w.state.players[ALPHA]
	if not check(World.BUILD.has(H.KEEPSAKE),"Keepsake is a placeable build kind"):return false
	if not check(not World.trade_items().has(H.KEEPSAKE),"Keepsake cannot be traded"):return false
	var lantern_art:Texture2D=preload("res://scripts/souvenir_art.gd").piece("lantern_post")
	if not check(lantern_art!=null and preload("res://scripts/inventory_item_art.gd").icon(H.KEEPSAKE)==lantern_art,"Keepsake bag icon reuses the existing amber lantern art"):return false
	var found:=false
	for probe in range(0,12):
		var c:=Vector2i(50+probe%4,22+probe/4)
		if not w.blocked(c) and not w.state.objects.has(World.key(c)) and Vector2(c)!=Vector2(H.BOARD):
			cell=c
			found=true
			break
	if not check(found,"Found a free cell for the keepsake"):return false
	place(w,ALPHA,cell,Vector2(1.5,0.5))
	rid+=1
	var built:=w.act(ALPHA,"hz-%d"%rid,"build",cell,H.KEEPSAKE)
	if not check(okay(built) and str(w.state.objects.get(World.key(cell),{}).get("type",""))==H.KEEPSAKE and bag(ALPHA)==0,"Keepsake placed and consumed: "+str(built.get("message",""))):return false
	if not check(not w.blocked(cell),"Placed keepsake does not block"):return false
	rid+=1
	var removed:=w.act(ALPHA,"hz-%d"%rid,"remove",cell,"")
	if not check(okay(removed) and bag(ALPHA)==1 and not w.state.objects.has(World.key(cell)),"Removing returns exactly one keepsake: "+str(removed.get("message",""))):return false
	return true

# ---------------------------------------------------------------- loopback WS
func own(session:Session)->Dictionary:
	var value:Variant=session.snapshot.get(H.VIEW_KEY,{})
	return value if value is Dictionary else {}

func free_port()->int:
	var listener:=TCPServer.new()
	if listener.listen(0,"127.0.0.1")!=OK:return 0
	var port:=listener.get_local_port()
	listener.stop()
	return port

func perform(host:Session,session:Session,token:String,cell:Vector2i,extra:String)->bool:
	var person:Dictionary=host.world.state.players[token]
	person.x=cell.x+0.5
	person.y=cell.y+0.5
	var seen:int=notices[session].size()
	session.perform(H.ACTION,cell,extra)
	if not check(await wait_for(func():return notices[session].size()>seen),"Request got an authoritative notice"):return false
	return notices[session].back().ok

func network_part()->void:
	var fixture:=new_world(path)
	fixture.state.time=OPEN1-30.0
	if not check(fixture.save(),"Save the network fixture"):return
	var port:=free_port()
	if not check(port>0,"Allocate a loopback port"):return
	var host:=make_session("HuazhaiHost","huazhai-host")
	if not check(host.host(port,"花宅",path,ROOM,"127.0.0.1",true,"websocket")==OK,"Start the dedicated WS room"):return
	host.world.state.time=OPEN1-30.0
	var address:="ws://127.0.0.1:%d"%port
	var alpha:=make_session("Alpha",ALPHA)
	var beta:=make_session("Beta",BETA)
	if not check(alpha.join(address,port,"花宅客",ROOM)==OK and beta.join(address,port,"花宅客",ROOM)==OK,"Join alpha and beta"):return
	if not check(await wait_for(func():return not own(alpha).is_empty() and not own(beta).is_empty()),"Both clients receive their own huazhai view"):return
	var first_lamp:Vector2i=H.STATION_CELLS[1]
	if not check(1 in alpha.snapshot.get("huazhai_fit_stops",[]) and 1 in beta.snapshot.get("huazhai_fit_stops",[]),"Both see the preparation station"):return
	place(host.world,ALPHA,first_lamp)
	if not check(await action(alpha,Shades.ACTION,first_lamp,"1:friends"),"Alpha fits the first shade over the network"):return
	if not check(await wait_for(func():return alpha.snapshot.get(Shades.KEY)=={"1":"friends"} and beta.snapshot.get(Shades.KEY)=={"1":"friends"}),"Both players receive the same shade projection"):return
	host.world.state.time=OPEN1
	if not check(await wait_for(func():return own(alpha).get("can_join")==true and beta.snapshot.get("huazhai_fit_stops",[]).is_empty()),"The venue opens and removes the preparation stations"):return
	place(host.world,BETA,first_lamp)
	if not check(not await action(beta,Shades.ACTION,first_lamp,"1:home"),"Beta cannot change the shade once the festival opens"):return
	if not check(own(alpha).get("can_join")==true and own(alpha).get("joined")==false,"Open evening view allows joining"):return
	if not check(await perform(host,alpha,ALPHA,H.BOARD,"join"),"Alpha joins over the network"):return
	if not check(await perform(host,beta,BETA,H.BOARD,"join"),"Beta joins over the network"):return
	if not check(await wait_for(func():return own(alpha).get("joined")==true and own(beta).get("joined")==true and int(own(beta).get("guests",0))==2),"Both see themselves joined with two guests"):return
	if not check(await perform(host,alpha,ALPHA,H.STATION_CELLS[1],"light:1:1"),"Alpha lights lamp 1 over the network"):return
	if not check(not await perform(host,beta,BETA,H.STATION_CELLS[1],"light:1:1"),"Beta cannot relight lamp 1"):return
	if not check(not await perform(host,beta,BETA,H.STATION_CELLS[2],"light:2:1"),"Beta's wrong answer is refused"):return
	if not check(await wait_for(func():return own(beta).get("lit")==[1] and own(alpha).get("lit")==[1]),"Both clients see lamp 1 lit"):return
	if not check(await perform(host,beta,BETA,H.BOARD,"finale"),"Beta plays the finale"):return
	if not check(await wait_for(func():return alpha.snapshot.get("huazhai_public_show")==true and beta.snapshot.get("huazhai_public_show")==true),"The public turtle lights up for both players after one finale"):return
	if not check(await wait_for(func():return own(beta).get("claimed")==true and int(beta.snapshot.get("players",{}).get(beta.own_id,{}).get("inventory",{}).get(H.KEEPSAKE,0))==1),"Beta sees the claim and one keepsake"):return
	if not check(await wait_for(func():return own(alpha).get("claimed")==false),"Alpha's view does not show beta's claim as its own"):return
	# Stall over the network: the client's own snapshot gives the same venue phase as the server's World rule.
	if not check(await wait_for(func():return own(beta).get("finished")==true and own(alpha).get("finished")==false),"Own views carry this year's finish"):return
	for pair in [[alpha,ALPHA],[beta,BETA]]:
		if not check(H.venue_phase(pair[0].snapshot)==host.world.huazhai_venue_phase(pair[1]),"Client venue_phase matches World for %s"%pair[1]):return
	var pot_price:=int(H.STALL_OFFERS["flower_pot"])
	var before_coins:=int(host.world.state.players[ALPHA].coins)
	if not check(await perform(host,alpha,ALPHA,H.STALL_CELL,"buy:flower_pot"),"Alpha buys a flower pot over the network"):return
	if not check(await wait_for(func():return int(alpha.snapshot.get("players",{}).get(alpha.own_id,{}).get("coins",-1))==before_coins-pot_price and int(alpha.snapshot.get("players",{}).get(alpha.own_id,{}).get("inventory",{}).get("flower_pot",0))==1),"Alpha's snapshot shows the debit and the pot"):return
	if not check(int(host.world.state.players[ALPHA].coins)==before_coins-pot_price,"Server debited exactly once"):return
	# Seasonal rotation over the same wire (odd year 1 sells the plum lantern only).
	host.world.state.players[ALPHA].coins=1000
	var plum_before:=int(host.world.state.players[ALPHA].coins)
	if not check(await perform(host,alpha,ALPHA,H.STALL_CELL,"buy:"+PLUM),"Alpha buys the plum lantern over the network"):return
	if not check(not await perform(host,alpha,ALPHA,H.STALL_CELL,"buy:"+WAVE),"The wave lantern is refused in an odd year"):return
	if not check(await wait_for(func():return int(alpha.snapshot.get("players",{}).get(alpha.own_id,{}).get("coins",-1))==plum_before-SEASON_PRICE and int(alpha.snapshot.get("players",{}).get(alpha.own_id,{}).get("inventory",{}).get(PLUM,0))==1),"Alpha's snapshot shows one plum lantern and one 150 debit"):return
	if not check(int(host.world.state.players[ALPHA].coins)==plum_before-SEASON_PRICE and int(host.world.state.players[ALPHA].inventory.get(WAVE,0))==0,"Server debited once and sold no wave lantern"):return
	host.world.state.time=YEAR+OPEN1
	if not check(await wait_for(func():return int(own(alpha).get("calendar",{}).get("year",0))==2 and int(own(beta).get("calendar",{}).get("year",0))==2),"Both clients receive the new calendar year"):return
	if not check(not await perform(host,alpha,ALPHA,H.STALL_CELL,"buy:"+PLUM),"A stale plum order is rejected under the new year's stock"):return
	if not check(await perform(host,alpha,ALPHA,H.STALL_CELL,"buy:"+WAVE),"The same client can buy the second year's wave lantern"):return
	if not check(await wait_for(func():
		var player:Dictionary=alpha.snapshot.get("players",{}).get(alpha.own_id,{})
		var items:Dictionary=player.get("inventory",{})
		return int(player.get("coins",-1))==plum_before-2*SEASON_PRICE and int(items.get(PLUM,0))==1 and int(items.get(WAVE,0))==1),"The client retains both years' lanterns with exactly two debits"):return
	for viewer in [alpha,beta]:
		var text:=JSON.stringify(viewer.snapshot)
		if not check(not viewer.snapshot.has(H.KEY),"Snapshot carries no raw huazhai record"):return
		if not check(not text.contains(ALPHA) and not text.contains(BETA),"No raw token in any client snapshot"):return
	finish(0)
