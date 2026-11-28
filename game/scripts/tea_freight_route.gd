extends RefCounted
## The Maokong packing bench and Wangan receiver share a sealed crate.
## The persisted contributor keys are server-only. The timetable needs no tick to deliver.

const Tea=preload("res://scripts/tea_ceramics.gd")
const Revisit=preload("res://scripts/tea_revisit.gd")
const Weather=preload("res://scripts/weather.gd")
const Shipping=preload("res://scripts/shipping.gd")
const KEY:="tea_freight_route"
const LOAD:="tea_freight_load"
const DISPATCH:="tea_freight_dispatch"
const RECEIVE:="tea_freight_receive"
const ACTIONS:=[LOAD,DISPATCH,RECEIVE]
const STYLES:=["light","deep"]
const QUOTA:=2
const DEPARTURE:=960
const TRAVEL:=90
const LIMIT:=1000000000

static func view(state:Dictionary,token:String="")->Dictionary:
	var cargo:Dictionary=state.get(KEY,{})
	var bins:Dictionary=cargo.get("bins",{})
	var done:=int(cargo.get("completed",0))
	return {"loaded":_loaded(bins),"mine":bins.get(token,{}).duplicate(),
		"completed":done,"number":done+1,"departure":int(cargo.get("departure",-1)),
		"last_at":int(cargo.get("last_at",-1)),"last_payment":int(cargo.get("last_paid",{}).get(token,-1))}

static func _loaded(bins:Dictionary)->Dictionary:
	var total:={"light":0,"deep":0}
	for batch:Dictionary in bins.values():
		for style:String in STYLES:total[style]+=int(batch.get(style,0))
	return total

static func full(route:Dictionary)->bool:
	return int(route.loaded.light)==QUOTA and int(route.loaded.deep)==QUOTA

static func stage(route:Dictionary,now:float)->String:
	var departure:=int(route.departure)
	if departure<0:return "ready" if full(route) else "loading"
	if now>=departure+TRAVEL:return "arrived"
	return "onboard" if now>=departure else "queued"

static func next_departure(now:float)->int:
	var departure:=int(Weather.day_index(now)*Weather.DAY_SECONDS)+DEPARTURE
	return departure if now<=departure else departure+int(Weather.DAY_SECONDS)

static func apply(state:Dictionary,token:String,action:String,cell:Vector2i,extra:String,region:String)->Dictionary:
	var site:=Tea.RECEIVER if action==RECEIVE else Tea.PACKER
	var station:="home" if action==RECEIVE else Tea.MAOKONG
	var person:Dictionary=state.players[token]
	if region!=station or cell!=site or Vector2(person.x,person.y).distance_to(Vector2(site)+Vector2(0.5,0.5))>3.2:
		return _result(false,"請到渡口找小栗驗收。" if action==RECEIVE else "請到貓空包裝台辦理。")
	if not Revisit.house_open(state):return _result(false,"風鈴節開幕並完成茶罐大單後，才會開通渡口茶運。")
	var current:=view(state)
	if int(current.completed)>=LIMIT:return _result(false,"茶運紀錄已滿。")
	var request:=extra.split(":",true)
	var expected:=str(current.number)
	if request.size()!=(2 if action==LOAD else 1) or request[0]!=expected:
		return _result(false,"茶運批號已變更，請重新查看這一箱。")
	var phase:=stage(current,float(state.time))
	var record:Dictionary=state.get(KEY,{"completed":0,"departure":-1,"bins":{},"last_at":-1,"last_paid":{}})
	match action:
		LOAD:
			var style:String=request[1]
			if style not in STYLES:return _result(false,"請選淺焙或深焙茶。")
			if phase!="loading" or int(current.loaded[style])>=QUOTA:return _result(false,"這一款已裝滿，先確認另一款的進度。")
			var inventory:Dictionary=person.inventory
			var item:="tea_"+style
			if int(inventory.get(item,0))<1 or int(inventory.get("fiber",0))<1:
				return _result(false,"每份要用一份焙茶和一份纖維。")
			for id in [item,"fiber"]:
				inventory[id]=int(inventory[id])-1
				if inventory[id]==0:inventory.erase(id)
			var own:Dictionary=record.bins.get(token,{"light":0,"deep":0})
			own[style]=int(own[style])+1
			record.bins[token]=own
			state[KEY]=record
			return _result(true,"已把一份茶裝進渡口茶運的共用貨箱。")
		DISPATCH:
			if phase!="ready":return _result(false,"裝滿兩種焙茶才能排上班船。")
			record.departure=next_departure(float(state.time))
			state[KEY]=record
			return _result(true,"貨箱已排上班船。到岸後請找小栗驗收。")
		RECEIVE:
			if phase!="arrived":return _result(false,"貨箱還沒到望安。")
			var paid:Dictionary={}
			for contributor:String in record.bins:
				var bin:Dictionary=record.bins[contributor]
				var member:Dictionary=state.players[contributor]
				var payment:=0
				for style:String in STYLES:payment+=int(bin[style])*Tea.price_for(style,"fiber")
				paid[contributor]=mini(Shipping.MAX_COINS-int(member.coins),payment)
				member.coins=int(member.coins)+paid[contributor]
			state[KEY]={"completed":int(record.completed)+1,"departure":-1,"bins":{},
				"last_at":floori(float(state.time)),"last_paid":paid}
			return _result(true,"這一箱已驗收，茶款已分給出貨的島民。下一箱開始收貨。")
	return _result(false,"請重新查看茶運狀態。")

static func _result(ok:bool,message:String)->Dictionary:
	return {"ok":ok,"message":message}

static func valid(s:Dictionary)->bool:
	if not s.has(KEY):return true
	var record:Variant=s[KEY]
	if not Revisit.house_open(s) or not record is Dictionary or record.size()!=5:return false
	if not _whole(record.get("completed"),0,LIMIT) or not _whole(record.get("departure"),-1,1000000000000):return false
	if not _whole(record.get("last_at"),-1,floori(float(s.time))):return false
	var paid:Variant=record.get("last_paid")
	if not paid is Dictionary or paid.size()>2*QUOTA:return false
	var delivered:=int(record.completed)>0
	if delivered!=(int(record.last_at)>=0) or delivered==paid.is_empty():return false
	var max_paid:=QUOTA*(Tea.price_for("light","fiber")+Tea.price_for("deep","fiber"))
	var paid_total:=0
	for token in paid:
		if not s.players.has(token) or not _whole(paid[token],0,max_paid):return false
		paid_total+=int(paid[token])
	if paid_total>max_paid:return false
	var bins:Variant=record.get("bins")
	if not bins is Dictionary or bins.size()>2*QUOTA:return false
	for token in bins:
		var counts:Variant=bins[token]
		if not s.players.has(token) or not counts is Dictionary or counts.size()!=STYLES.size():return false
		for style:String in STYLES:
			if not _whole(counts.get(style),0,QUOTA):return false
		if int(counts.light)+int(counts.deep)==0:return false
	var phase:=view(s)
	for style:String in STYLES:
		if phase.loaded[style]>QUOTA:return false
	var departure:=int(record.departure)
	return departure==-1 or (full(phase) and departure>0 and departure%int(Weather.DAY_SECONDS)==DEPARTURE)

static func _whole(value:Variant,low:int,high:int)->bool:
	return (value is int or value is float) and is_finite(float(value)) and value>=low and value<=high and int(value)==value
