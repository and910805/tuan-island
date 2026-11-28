extends SceneTree
## Headless: godot --headless --path game --script res://tests/test_dragon_boat_riverbank.gd
## 宜蘭河岸端午攤位：純規則（DragonBank）與 World.act("dragon_boat_stall", cell, "site:item") 的整合。
const World=preload("res://scripts/world.gd")
const Bank=preload("res://scripts/dragon_boat_riverbank.gd")
const Boat=preload("res://scripts/dragon_boat_festival.gd")
const Catalog=preload("res://scripts/item_catalog.gd")
const Weather=preload("res://scripts/weather.gd")
const REGION:="lanyang"
const SNACK:="festival_rice_dumpling"
const CRAFT_ODD:="river_sachet"
const CRAFT_EVEN:="river_woven_sachet"
const SITES:=["snacks","crafts","host"]
var w
var checks:=0
var failures:=0
var seq:=0
func expect(value:bool,message:String) -> void:
	checks+=1
	if not value:failures+=1;push_error("FAIL "+message)
func at_time(year:int,doy:int) -> float:
	return float(((year-1)*Boat.YEAR_DAYS+doy)*int(Weather.DAY_SECONDS))+100.0
func act(who:String,action:String,p:Vector2i,extra:String="",rid:String="") -> Dictionary:
	seq+=1
	return w.act(who,rid if rid!="" else "bank-%d"%seq,action,p,extra)
func snap() -> Dictionary:
	# 宜蘭圖層的唯讀快照（World 本身負責檢查 _region）。
	w.switch_region(REGION)
	var s:Dictionary=w.state.duplicate(true)
	w.switch_region("home")
	return s
func set_time(year:int,doy:int) -> void:w.state.time=at_time(year,doy)
func put(who:String,pos:Vector2,region:String=REGION) -> void:
	w.state.players[who].region=region;w.state.players[who].x=pos.x;w.state.players[who].y=pos.y
func cell_of(site:String) -> Vector2i:return Bank.sites(snap())[site]
func near(who:String,cell:Vector2i) -> void:put(who,Vector2(cell)+Vector2(0.5,0.5))
func person(who:="alice") -> Dictionary:return w.state.players[who]
func price(site:String,time:float,item:String) -> int:
	# offers 的確切形狀由規則模組決定；容忍 {item:cost}、{items:{...}} 與 [{item,cost}]。
	var o:Variant=Bank.offers(site,time)
	if o is Dictionary:
		if o.has(item):
			var v:Variant=o[item]
			return int(v.get("cost",v.get("price",-1))) if v is Dictionary else int(v)
		for key in ["items","offers","stock"]:
			if o.has(key):
				var inner:Variant=o[key]
				if inner is Dictionary and inner.has(item):return int(inner[item])
				if inner is Array:
					for e in inner:
						if e is Dictionary and str(e.get("item",e.get("id","")))==item:return int(e.get("cost",e.get("price",-1)))
		if str(o.get("item",o.get("id","")))==item:return int(o.get("cost",o.get("price",-1)))
	elif o is Array:
		for e in o:
			if e is Dictionary and str(e.get("item",e.get("id","")))==item:return int(e.get("cost",e.get("price",-1)))
	return -1
func stripped(s:Dictionary) -> Dictionary:
	var c:Dictionary=s.duplicate(true)
	for t in c.players:c.players[t].erase("receipts")
	return c
func reject(who:String,cell:Vector2i,extra:String,label:String) -> void:
	var before:=stripped(w.state)
	var r:=act(who,Bank.ACTION,cell,extra)
	expect(r.get("ok")!=true and str(r.get("message",""))!="",label+" rejected with message")
	expect(stripped(w.state)==before,label+" leaves state untouched")
func _initialize() -> void:
	var path:=OS.get_environment("TEMP")
	if path=="":path=OS.get_user_data_dir()
	path=path.replace("\\","/")+"/dragon-bank-test-%d.json"%Time.get_ticks_usec()
	w=World.new();w.save_path=path
	w.add_player("alice","米");w.add_player("bob","豆")
	w.state.picnic=true
	person().coins=500
	# ---- 常數與新物品 ID ----
	expect(Bank.ACTION=="dragon_boat_stall" and Bank.PREFIX=="dragon_bank:" and is_equal_approx(Bank.REACH,3.2),"constants")
	for id in [SNACK,CRAFT_ODD,CRAFT_EVEN]:
		expect(Catalog.stack_limit(id)>0 and Catalog.can_hold(id,1),"World knows item "+id)
	# ---- 時序：夏 4–6 日開放，且需要野餐 ----
	for t in [[1,16,false],[1,17,true],[1,18,true],[1,19,true],[1,20,false],[2,17,true],[2,0,false]]:
		set_time(t[0],t[1])
		expect(Bank.is_public(snap())==t[2],"timeline year %d day %d public=%s"%[t[0],t[1],str(t[2])])
	set_time(1,18);w.state.picnic=false
	expect(not Bank.is_public(snap()),"no stalls before the picnic")
	w.state.picnic=true
	expect(Bank.is_public(snap()),"picnic + festival window opens stalls")
	set_time(1,20)
	expect(Bank.sites(snap()).is_empty() or not Bank.is_public(snap()),"closed window offers no usable stall")
	set_time(1,18)
	# ---- 場地：三個相異、清空的格子，點位置中心 ----
	var sites:=Bank.sites(snap())
	expect(sites.size()==3,"three sites")
	var seen:={}
	w.switch_region(REGION)
	for s in SITES:
		expect(sites.has(s) and sites[s] is Vector2i,"site "+s+" is a Vector2i")
		var c:Vector2i=sites.get(s,Vector2i(-1,-1))
		expect(not seen.has(c),"site "+s+" distinct");seen[c]=true
		expect(w.is_land(c) and not w.blocked(c),"site "+s+" is clear land")
		expect(absi(c.x-32)<=12 and absi(c.y-23)<=12,"site "+s+" stays near the west bank")
	w.switch_region("home")
	var pts:=Bank.points(snap())
	for s in SITES:
		expect(pts.get(Bank.PREFIX+s,Vector2.ZERO)==Vector2(sites[s])+Vector2(0.5,0.5),"point centered for "+s)
	expect(Bank.sites(snap())==sites,"sites deterministic")
	for s in SITES:expect(str(Bank.TITLES.get(s,""))!="","title for "+s)
	# ---- 年度工藝輪替與價格 ----
	for y in [1,2,3,4]:
		var tm:=at_time(y,18)
		var item:=CRAFT_ODD if y%2==1 else CRAFT_EVEN
		var other:=CRAFT_EVEN if y%2==1 else CRAFT_ODD
		expect(price("snacks",tm,SNACK)==24,"snack costs 24 in year %d"%y)
		expect(price("crafts",tm,item)==90,"craft %s costs 90 in year %d"%[item,y])
		expect(price("crafts",tm,other)==-1,"year %d does not sell %s"%[y,other])
		expect(price("snacks",tm,item)==-1 and price("crafts",tm,SNACK)==-1,"stock stays on its own stall")
		expect(str(Bank.story("host",tm))!="" and str(Bank.story("snacks",tm))!="","story text year %d"%y)
	expect(Bank.story("crafts",at_time(1,18))!=Bank.story("crafts",at_time(2,18)),"story varies by year")
	# ---- 純購買 API ----
	var snapshot:=snap()
	var snack_cell:Vector2i=sites.snacks
	var here:=Vector2(snack_cell)+Vector2(0.5,0.5)
	var tm1:=at_time(1,18)
	var ok1:Dictionary=Bank.purchase(snapshot,"snacks",SNACK,snack_cell,here,100,0,99)
	expect(ok1.get("ok")==true and int(ok1.get("cost",-1))==24,"pure purchase ok cost 24")
	expect(Bank.purchase(snapshot,"snacks",SNACK,snack_cell,here,23,0,99).get("ok")!=true,"pure: 23 coins insufficient")
	expect(Bank.purchase(snapshot,"snacks",SNACK,snack_cell,here,24,0,99).get("ok")==true,"pure: exact coins ok")
	expect(Bank.purchase(snapshot,"snacks",SNACK,snack_cell,here,100,99,99).get("ok")!=true,"pure: full inventory rejected")
	expect(Bank.purchase(snapshot,"snacks",SNACK,sites.crafts,here,100,0,99).get("ok")!=true,"pure: wrong cell rejected")
	expect(Bank.purchase(snapshot,"snacks",SNACK,snack_cell,here+Vector2(5,0),100,0,99).get("ok")!=true,"pure: out of reach")
	expect(Bank.purchase(snapshot,"snacks",CRAFT_ODD,snack_cell,here,100,0,99).get("ok")!=true,"pure: wrong stock")
	expect(Bank.purchase(snapshot,"host",SNACK,sites.host,Vector2(sites.host)+Vector2(0.5,0.5),100,0,99).get("ok")!=true,"pure: host sells nothing")
	expect(Bank.purchase(snapshot,"nowhere",SNACK,snack_cell,here,100,0,99).get("ok")!=true,"pure: unknown site")
	set_time(1,20)
	expect(Bank.purchase(snap(),"snacks",SNACK,snack_cell,here,100,0,99).get("ok")!=true,"pure: closed after festival")
	set_time(1,18)
	# ---- World.act：成功購買（精確格、金額、數量） ----
	var coins0:=int(person().coins)
	near("alice",snack_cell)
	var r:=act("alice",Bank.ACTION,snack_cell,"snacks:"+SNACK)
	expect(r.get("ok")==true,"act: buy dumpling "+str(r.get("message","")))
	expect(int(person().coins)==coins0-24 and int(person().inventory.get(SNACK,0))==1,"act: exactly 24 coins for exactly one dumpling")
	var craft_cell:Vector2i=sites.crafts
	near("alice",craft_cell)
	var c1:=int(person().coins)
	expect(act("alice",Bank.ACTION,craft_cell,"crafts:"+CRAFT_ODD).get("ok")==true,"act: year 1 sachet")
	expect(int(person().coins)==c1-90 and int(person().inventory.get(CRAFT_ODD,0))==1,"act: sachet 90 coins, amount 1")
	# ---- 重播：同一 request id 不再扣款 ----
	near("alice",snack_cell)
	var c2:=int(person().coins)
	var first:=act("alice",Bank.ACTION,snack_cell,"snacks:"+SNACK,"bank-replay")
	var again:=act("alice",Bank.ACTION,snack_cell,"snacks:"+SNACK,"bank-replay")
	expect(first.get("ok")==true and again==first,"replay returns the original receipt")
	expect(int(person().coins)==c2-24 and int(person().inventory.get(SNACK,0))==2,"replay charges and grants once")
	# ---- 拒絕且不改動狀態 ----
	reject("alice",craft_cell,"crafts:"+SNACK,"stock of another stall")
	reject("alice",craft_cell,"crafts:"+CRAFT_EVEN,"wrong-year craft")
	reject("alice",snack_cell,"crafts:"+CRAFT_ODD,"cell/site mismatch")
	reject("alice",Vector2i(snack_cell.x+1,snack_cell.y),"snacks:"+SNACK,"non-site cell")
	reject("alice",sites.host,"host:"+SNACK,"host has no stock")
	for bad in ["","snacks","snacks:","snacks:"+SNACK+":2",":"+SNACK,"nowhere:"+SNACK,"snacks:nothing"]:
		reject("alice",snack_cell,bad,"invalid extra '"+bad+"'")
	put("alice",Vector2(snack_cell)+Vector2(6,0))
	reject("alice",snack_cell,"snacks:"+SNACK,"out of reach")
	near("alice",snack_cell)
	put("alice",Vector2(snack_cell)+Vector2(0.5,0.5),"home")
	reject("alice",snack_cell,"snacks:"+SNACK,"wrong region")
	near("alice",snack_cell)
	var purse:int=person().coins
	person().coins=23
	reject("alice",snack_cell,"snacks:"+SNACK,"insufficient coins")
	person().coins=24
	expect(act("alice",Bank.ACTION,snack_cell,"snacks:"+SNACK).get("ok")==true and int(person().coins)==0,"exact coins pay out to zero")
	person().coins=purse
	person().inventory[SNACK]=Catalog.stack_limit(SNACK)
	reject("alice",snack_cell,"snacks:"+SNACK,"full inventory")
	person().inventory[SNACK]=2
	set_time(1,16)
	reject("alice",snack_cell,"snacks:"+SNACK,"before festival")
	set_time(1,20)
	reject("alice",snack_cell,"snacks:"+SNACK,"after festival")
	set_time(1,18);w.state.picnic=false
	reject("alice",snack_cell,"snacks:"+SNACK,"before picnic")
	w.state.picnic=true
	# ---- 另一年：偶數年換成編織香包 ----
	set_time(2,18)
	var s2:=Bank.sites(snap())
	near("alice",s2.crafts)
	var c3:=int(person().coins)
	expect(act("alice",Bank.ACTION,s2.crafts,"crafts:"+CRAFT_EVEN).get("ok")==true,"act: year 2 woven sachet")
	expect(int(person().coins)==c3-90 and int(person().inventory.get(CRAFT_EVEN,0))==1,"act: woven sachet 90 coins, amount 1")
	reject("alice",s2.crafts,"crafts:"+CRAFT_ODD,"year 2 no longer sells odd sachet")
	# ---- 占用時讓位：既有玩家建物佔住主要格，攤位改用備案；每個備案都須空曠 ----
	set_time(1,18)
	var base:=Bank.sites(snap())
	var taken:Vector2i=base.snacks
	w.state.regions[REGION].objects["%d,%d"%[taken.x,taken.y]]={"type":"chair","owner":"bob","items":{}}
	var moved:=Bank.sites(snap())
	expect(not moved.has("snacks") or moved.snacks!=taken,"occupied snack site gives way")
	if moved.has("snacks"):
		var alt:Vector2i=moved.snacks
		w.switch_region(REGION)
		expect(w.is_land(alt) and not w.blocked(alt),"fallback is clear land")
		w.switch_region("home")
		expect(alt!=moved.get("crafts") and alt!=moved.get("host"),"fallback does not collide with another stall")
		near("alice",alt)
		var c4:=int(person().coins)
		expect(act("alice",Bank.ACTION,alt,"snacks:"+SNACK).get("ok")==true and int(person().coins)==c4-24,"act: buy at fallback cell")
		reject("alice",taken,"snacks:"+SNACK,"old occupied cell")
	for s in ["crafts","host"]:
		expect(not moved.has(s) or moved[s]==base[s] or moved[s]!=taken,"other stall "+s+" never lands on the occupied cell")
	var unique:={}
	for s in moved:
		expect(not unique.has(moved[s]),"stalls never share a cell");unique[moved[s]]=true
	# ---- 重載：背包與金幣保留 ----
	var inv:Dictionary=person().inventory.duplicate(true)
	var coins_saved:int=int(person().coins)
	expect(w.save(),"world saves to the isolated temp path")
	var loaded=World.new()
	expect(loaded.load_world(path),"world reloads")
	var lp:Dictionary=loaded.state.players.alice
	expect(int(lp.coins)==coins_saved,"reload keeps coins")
	for id in [SNACK,CRAFT_ODD,CRAFT_EVEN]:
		expect(int(lp.inventory.get(id,0))==int(inv.get(id,0)),"reload keeps "+id)
	var place_at:=Vector2i(20,25)
	put("alice",Vector2(place_at)+Vector2(0.5,0.5),"home")
	var placed:=act("alice","build",place_at,CRAFT_ODD)
	expect(placed.get("ok")==true and w.state.objects.get(World.key(place_at),{}).get("type")==CRAFT_ODD,"Purchased sachet is placeable through Build")
	person().mine_energy=65
	put("alice",Vector2(28.5,25.5),"mine_1")
	var bowls:=int(person().inventory.get(SNACK,0))
	var eaten:=act("alice",World.KITCHEN_STOVE.EAT_ACTION,Vector2i(28,25),SNACK)
	expect(eaten.get("ok")==true and int(person().mine_energy)==90 and int(person().inventory.get(SNACK,0))==bowls-1,"One dumpling restores 25 mine stamina")
	for suffix in ["",".bak",".tmp"]:
		if FileAccess.file_exists(path+suffix):DirAccess.remove_absolute(path+suffix)
	print("DRAGON_BANK checks=%d failures=%d"%[checks,failures])
	quit(0 if failures==0 else 1)
