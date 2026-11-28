extends SceneTree
## 馬公黃昏小攤：規則 API + World.act 直接測試（不經網路）。
##
## DISCLOSURE (preseeded fixtures, not played through): picnic=true; one fresh player is written at the home ferry
## cell (47,30) and rides the real "transit" act to magong; afterwards the test moves the player by writing x/y,
## sets coins / inventory counts and the world clock (state.time = (year-1)*56*1440 + day*1440 + minute) directly.
## The World saves to a per-process user:// temp file that is removed at the end; no player save is read or written.
const World=preload("res://scripts/world.gd")
const Audit=preload("res://scripts/economy_audit.gd")
const Day=preload("res://scripts/magong_fireworks.gd")
const Market=preload("res://scripts/market_stall.gd")
const TOK:="magong-stall-tester"
const HOME_FERRY:=Vector2i(47,30)
var path:="user://magong-stalls-%d.json"%OS.get_process_id()
var checks:=0
var failures:=0
var seq:=0

func expect(v:bool,m:String)->void:
	checks+=1
	if not v:
		failures+=1
		push_error("FAIL "+m)

func t(year:int,day:int,minute:float)->float:
	return float((year-1)*56*1440+day*1440)+minute

func cleanup()->void:
	for suffix in ["",".bak",".tmp",".bak.staged"]:
		if FileAccess.file_exists(path+suffix):DirAccess.remove_absolute(path+suffix)

## A world with the player standing in magong at the given clock.
func make(now:float,picnic:=true)->World:
	var w:=World.new()
	w.save_path=path
	w.state.picnic=true
	w.state.time=now
	w.add_player(TOK,"馬公客")
	w.state.players[TOK].x=float(HOME_FERRY.x)+0.5
	w.state.players[TOK].y=float(HOME_FERRY.y)+0.5
	var r:=w.act(TOK,"travel-%d"%seq,"transit",HOME_FERRY,Day.REGION)
	seq+=1
	expect(r.get("ok",false)==true and w.state.players[TOK].region==Day.REGION,"fixture rides the ferry to magong (%s)"%r.get("message",""))
	w.state.picnic=picnic
	return w

func stand(w:World,cell:Vector2i)->void:
	w.state.players[TOK].x=float(cell.x)+0.5
	w.state.players[TOK].y=float(cell.y)+0.5

func buy(w:World,cell:Vector2i,extra:String)->Dictionary:
	seq+=1
	return w.act(TOK,"stall-%d"%seq,Day.ACTION,cell,extra)

func snap(w:World)->String:
	var p:Dictionary=w.state.players[TOK]
	return JSON.stringify([p.coins,p.inventory,w.state.get(Day.KEY,{}),p.get("collection_acquired",{}),p.region,p.x,p.y])

func held(w:World,item:String)->int:
	return int(w.state.players[TOK].inventory.get(item,0))

func run()->void:
	var rice:Vector2i=Day.stall_cell("rice")
	var tea:Vector2i=Day.stall_cell("tea")
	var craft:Vector2i=Day.stall_cell("craft")
	var open:=t(1,16,1000)
	# ---- rules API ----
	expect(Day.STALL_IDS==["rice","tea","craft"] and rice==Vector2i(22,32) and tea==Vector2i(40,32) and craft==Vector2i(50,32) and Day.stall_cell("nope")==Vector2i(-1,-1),"stall ids / cells")
	expect(Day.stall_at(rice)=="rice" and Day.stall_at(tea)=="tea" and Day.stall_at(craft)=="craft" and Day.stall_at(Vector2i(1,1))=="","stall_at")
	expect(Day.buy_extra("rice")=="buy:rice" and Day.buy_id("buy:rice")=="rice" and Day.buy_id("buy:tea")=="tea" and Day.buy_id("buy:craft")=="craft","buy_extra / buy_id")
	for bad in ["","buy:","buy:rice:x","buy:RICE","buy: rice","buy:rice ","Buy:rice","rice","light:west:warm","buy:nope"]:
		expect(Day.buy_id(bad)=="","buy_id rejects '%s'"%bad)
	expect(Day.stall_offer("nope",1).is_empty(),"unknown offer empty")
	var expected:={"rice":["star_rice_ball",40,"阿汐"],"tea":["ginger_tea",45,"老潘"],"craft":["float_garland_kit",120,"珊珊"]}
	var sale:Dictionary=Market.sale_prices()
	for id in Day.STALL_IDS:
		var o1:=Day.stall_offer(id,1)
		var o2:=Day.stall_offer(id,2)
		var o3:=Day.stall_offer(id,3)
		expect(o1.item==expected[id][0] and o1.price==expected[id][1] and o1.vendor==expected[id][2] and o1.cell==Day.stall_cell(id) and o1.id==id,"offer %s fields"%id)
		expect(o2.item==o1.item and o2.price==o1.price and o2.vendor==o1.vendor and o2.name==o1.name,"offer %s year 2 keeps item/price"%id)
		expect(o1.dialogue!=o2.dialogue and o1.dialogue==o3.dialogue and not o1.dialogue.is_empty() and not o2.dialogue.is_empty(),"offer %s year 2 dialogue differs, rotates by parity"%id)
		expect(o1.price>int(sale.get(o1.item,0)),"offer %s price %d exceeds sale price %d"%[id,o1.price,int(sale.get(o1.item,0))])
		expect(World.NAMES.has(o1.item),"offer %s item has a display name"%id)
	# ---- stalls_open boundaries, both nights, years 1 and 2 ----
	for year in [1,2]:
		for day in [16,17]:
			expect(not Day.stalls_open(t(year,day,0)) and not Day.stalls_open(t(year,day,959)),"y%d d%d closed before 16:00"%[year,day])
			expect(Day.stalls_open(t(year,day,960)) and Day.stalls_open(t(year,day,1139)) and Day.stalls_open(t(year,day,1140)) and Day.stalls_open(t(year,day,1319)),"y%d d%d open 16:00..21:59"%[year,day])
			expect(not Day.stalls_open(t(year,day,1320)) and not Day.stalls_open(t(year,day,1439)),"y%d d%d closed at 22:00"%[year,day])
	expect(not Day.stalls_open(t(1,15,1000)) and not Day.stalls_open(t(1,18,1000)) and not Day.stalls_open(t(1,10,720)) and not Day.stalls_open(NAN) and not Day.stalls_open("x"),"other days / junk time closed")
	# ---- success: exact debit and grant, every stall ----
	for id in Day.STALL_IDS:
		var w:=make(open)
		var o:=Day.stall_offer(id,1)
		w.state.players[TOK].coins=500
		stand(w,Day.stall_cell(id))
		var before_rec:=JSON.stringify(w.state.get(Day.KEY,{}))
		var had:=held(w,o.item)
		var r:=buy(w,Day.stall_cell(id),Day.buy_extra(id))
		expect(r.get("ok",false)==true and r.get("event","")=="buy" and str(r.message).contains(o.vendor) and str(r.message).contains(str(World.NAMES[o.item])) and str(r.message).contains(str(o.price)),"%s buy ok, event buy, message names vendor/item/price (%s)"%[id,r.get("message","")])
		expect(int(w.state.players[TOK].coins)==500-int(o.price) and held(w,o.item)==had+1,"%s exact debit %d and one item"%[id,o.price])
		expect(JSON.stringify(w.state.get(Day.KEY,{}))==before_rec,"%s purchase leaves the fireworks record untouched"%id)
		# a second request id buys a second one
		var r2:=buy(w,Day.stall_cell(id),Day.buy_extra(id))
		expect(r2.get("ok",false)==true and held(w,o.item)==had+2 and int(w.state.players[TOK].coins)==500-2*int(o.price),"%s second request buys a second"%id)
	# same request id is replayed, not double-charged
	var wr:=make(open)
	wr.state.players[TOK].coins=500
	stand(wr,rice)
	var first:=wr.act(TOK,"stall-replay","magong_fireworks",rice,"buy:rice")
	var again:=wr.act(TOK,"stall-replay","magong_fireworks",rice,"buy:rice")
	expect(first.ok and again.ok and int(wr.state.players[TOK].coins)==460 and held(wr,"star_rice_ball")==1,"same request id replays one purchase, charged once")
	# ---- boundaries through World.act ----
	for pair in [[16,959,false],[16,960,true],[16,1319,true],[16,1320,false],[17,959,false],[17,960,true],[17,1319,true],[17,1320,false],[15,1000,false],[18,1000,false]]:
		var wb:=make(t(1,int(pair[0]),float(pair[1])))
		wb.state.players[TOK].coins=500
		stand(wb,tea)
		var s0:=snap(wb)
		var rb:=buy(wb,tea,"buy:tea")
		expect(rb.get("ok",false)==pair[2],"day %d minute %d buy ok==%s (%s)"%[pair[0],pair[1],str(pair[2]),rb.get("message","")])
		if not pair[2]:
			expect(str(rb.message)==Day.STALL_CLOSED and snap(wb)==s0,"day %d minute %d closed message, nothing changed"%[pair[0],pair[1]])
		else:
			expect(int(wb.state.players[TOK].coins)==455 and held(wb,"ginger_tea")==1,"day %d minute %d debits 45"%[pair[0],pair[1]])
	# ---- gates: every refusal is atomic ----
	var wg:=make(open)
	wg.state.players[TOK].coins=500
	stand(wg,rice)
	var sg0:=snap(wg)
	var refusals:Array=[
		["empty id","buy:",rice,Day.STALL_UNKNOWN],
		["trailing field","buy:rice:x",rice,Day.STALL_UNKNOWN],
		["upper case","buy:RICE",rice,Day.STALL_UNKNOWN],
		["unknown id","buy:soup",rice,Day.STALL_UNKNOWN],
		["space id","buy: rice",rice,Day.STALL_UNKNOWN],
		["tea payload at rice cell","buy:tea",rice,Day.STALL_FAR],
		["craft payload at rice cell","buy:craft",rice,Day.STALL_FAR],
		["rice payload at non-stall cell","buy:rice",Vector2i(30,30),Day.STALL_FAR],
		["rice payload at neighbour cell","buy:rice",rice+Vector2i(1,0),Day.STALL_FAR],
		["rice payload at tea cell","buy:rice",tea,Day.STALL_FAR],
	]
	for entry in refusals:
		var rr:=buy(wg,entry[2],entry[1])
		expect(rr.get("ok",true)==false and str(rr.message)==entry[3] and snap(wg)==sg0,"refused (%s): %s"%[entry[0],rr.get("message","")])
	# far / non-finite positions
	for pos in [Vector2(30.5,32.5),Vector2(22.5+Day.STALL_REACH+0.5,32.5),Vector2(NAN,32.5),Vector2(22.5,NAN),Vector2(INF,32.5),Vector2(-INF,-INF)]:
		wg.state.players[TOK].x=pos.x
		wg.state.players[TOK].y=pos.y
		var s1:=JSON.stringify([wg.state.players[TOK].coins,wg.state.players[TOK].inventory,wg.state.get(Day.KEY,{})])
		var rf:=buy(wg,rice,"buy:rice")
		expect(rf.get("ok",true)==false and str(rf.message)==Day.STALL_FAR and JSON.stringify([wg.state.players[TOK].coins,wg.state.players[TOK].inventory,wg.state.get(Day.KEY,{})])==s1,"far / non-finite position %s refused"%str(pos))
	wg.state.players[TOK].x=22.5+Day.STALL_REACH-0.05
	wg.state.players[TOK].y=32.5
	expect(buy(wg,rice,"buy:rice").get("ok",false)==true,"just inside reach buys")
	stand(wg,rice)
	# insufficient coins: 39 of 40, and non-number coins
	var wc:=make(open)
	stand(wc,rice)
	wc.state.players[TOK].coins=39
	var sc:=snap(wc)
	var rc:=buy(wc,rice,"buy:rice")
	expect(rc.get("ok",true)==false and str(rc.message).contains("鈴幣不夠") and snap(wc)==sc,"39 coins cannot buy the 40 coin rice ball")
	wc.state.players[TOK].coins=40
	expect(buy(wc,rice,"buy:rice").get("ok",false)==true and int(wc.state.players[TOK].coins)==0,"exactly 40 coins buys it, wallet 0")
	wc.state.players[TOK].coins=119
	stand(wc,craft)
	var sc2:=snap(wc)
	expect(buy(wc,craft,"buy:craft").get("ok",true)==false and snap(wc)==sc2,"119 coins cannot buy the 120 coin garland kit")
	wc.state.players[TOK].coins="lots"
	var sc3:=snap(wc)
	expect(buy(wc,craft,"buy:craft").get("ok",true)==false and snap(wc)==sc3,"non-number coins refused, nothing changes")
	# wrong region (home) and no picnic
	var wh:=make(open)
	wh.state.players[TOK].coins=500
	stand(wh,rice)
	wh.state.players[TOK].region=World.REGIONS.HOME
	var sh:=snap(wh)
	var rh:=buy(wh,rice,"buy:rice")
	expect(rh.get("ok",true)==false and str(rh.message).contains("先從望安渡口") and snap(wh)==sh,"buying at home is refused with the ferry hint")
	var wp:=make(open,false)
	wp.state.players[TOK].coins=500
	stand(wp,rice)
	var sp:=snap(wp)
	var rp:=buy(wp,rice,"buy:rice")
	expect(rp.get("ok",true)==false and str(rp.message).contains("先從望安渡口") and snap(wp)==sp,"no picnic: refused, nothing changes")
	# full stack
	var wf:=make(open)
	wf.state.players[TOK].coins=500
	stand(wf,rice)
	var limit:int=World.ITEM_CATALOG.stack_limit("star_rice_ball")
	expect(limit>0,"star_rice_ball stack limit is positive (%d; effectively unlimited, so the cap is forced by writing the count)"%limit)
	wf.state.players[TOK].inventory["star_rice_ball"]=limit
	var sf:=snap(wf)
	var rfull:=buy(wf,rice,"buy:rice")
	expect(rfull.get("ok",true)==false and str(rfull.message).contains("背包放不下") and snap(wf)==sf and int(wf.state.players[TOK].coins)==500,"full stack refused, coins and bag unchanged (%s)"%rfull.get("message",""))
	wf.state.players[TOK].inventory["star_rice_ball"]=limit-1
	expect(buy(wf,rice,"buy:rice").get("ok",false)==true and held(wf,"star_rice_ball")==limit,"one slot left: buys and reaches the limit")
	# year 2: same item and price through World
	var wy:=make(t(2,17,1100))
	wy.state.players[TOK].coins=500
	stand(wy,craft)
	var ry:=buy(wy,craft,"buy:craft")
	expect(ry.get("ok",false)==true and int(wy.state.players[TOK].coins)==380 and held(wy,"float_garland_kit")==1,"year 2 night 17 buys the garland kit for 120")
	# save -> reload keeps the purchase
	expect(wy.save(),"save after purchase")
	var back:=World.new()
	expect(back.load_world(path) and int(back.state.players[TOK].coins)==380 and int(back.state.players[TOK].inventory.get("float_garland_kit",0))==1,"reload keeps coins and item")
	# ---- economy audit ----
	var convs:Array=Audit.conversions()
	for id in Day.STALL_IDS:
		var o:=Day.stall_offer(id,1)
		var found:Dictionary={}
		for entry:Dictionary in convs:
			if str(entry.id)=="magong_stall:"+id:found=entry
		expect(not found.is_empty() and found.kind=="buy" and found.timed==true and int(found["in"].get(Audit.COIN,0))==int(o.price) and found["out"]=={o.item:1} and found.needs.is_empty(),"audit has timed buy conversion magong_stall:%s"%id)
		expect(Audit.best_sale(o.item)==0,"%s cannot be sold back (no loop)"%o.item)
	cleanup()
	print("MAGONG_STALLS checks=%d failures=%d"%[checks,failures])
	quit(1 if failures>0 or checks==0 else 0)

func _initialize()->void:
	run.call_deferred()
