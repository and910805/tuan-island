extends SceneTree
## Rule tests for res://scripts/moon_supper_guests.gd（中秋・柚香月宴 受邀居民傍晚入座）。
## Public interface: KEY, roster(record,time), pose(snapshot,id,default_cell) (+ seats helper).
const Guests=preload("res://scripts/moon_supper_guests.gd")
const Moon=preload("res://scripts/moon_supper.gd")
const Community=preload("res://scripts/community.gd")
const Shipping=preload("res://scripts/shipping.gd")
const Venue=preload("res://scripts/moon_supper_venue.gd")
const DAY:=1440.0
const YEAR:=56.0*1440.0
const OPEN:=35.0*DAY
const HOMES:={"xiaoli":Vector2i(43,29),"milu":Vector2i(44,31),"aru":Vector2i(38,29)}
const POSE_KEYS:=["at_table","cell","facing","position","walking"]
var checks:=0
var failures:=0

func expect(value:bool,message:String)->void:
	checks+=1
	if not value:
		failures+=1
		push_error("FAIL "+message)

func _init()->void:
	section_constants()
	section_roster()
	section_schedule()
	section_motion()
	section_seats()
	section_joins()
	section_privacy()
	section_missing()
	section_replay()
	section_blockage()
	section_setup_dialogue()
	print("MOON_SUPPER_GUESTS_TESTS checks=%d failures=%d"%[checks,failures])
	quit(int(failures>0 or checks==0))

# ---------- helpers ----------

func state(guest:String)->Dictionary:
	return {"joined":true,"picked":true,"plated":true,"guest":guest,"viewing":false,"finished":false}

func record(guests:Dictionary,year:int=1)->Dictionary:
	var players:={}
	var table:=[]
	for who in guests:
		players[who]=state(guests[who])
		table.append(who)
	var r:={"year":year,"players":players,"table":table,"earned":[],"claimed":[]}
	expect(Moon.valid(r),"helper record is valid")
	return r

func snap(rec:Dictionary,tod:float,table:String="39,30",day:float=OPEN)->Dictionary:
	return {"region_id":"home","picnic":true,"community":{"table":table},"time":day+tod,Moon.KEY:rec}

func all_three()->Dictionary:
	return record({"p-one":"aru","p-two":"xiaoli","p-three":"milu","p-four":"aru"})

func pose(s:Dictionary,id:String)->Dictionary:
	return Guests.pose(s,id,HOMES[id])

func same(a:Array,b:Array)->bool:
	if a.size()!=b.size():return false
	for i in a.size():
		if str(a[i])!=str(b[i]):return false
	return true

func forbidden(c:Vector2i,table:Vector2i)->bool:
	return c==table or c==Vector2i(40,29) or c in Shipping.CANDIDATES or c in Venue.SITES.values() \
		or (c in HOMES.values())

# ---------- sections ----------

func section_constants()->void:
	expect(Guests.KEY=="moon_supper_evening_guests","fixed public key")
	expect(Guests.START==1080.0 and Guests.LEAVE==1320.0 and Guests.END<=1350.0,"schedule anchors")

func section_roster()->void:
	var r:=all_three()
	expect(same(Guests.roster(r,OPEN+1200.0),["xiaoli","milu","aru"]),"canonical order and unique")
	expect(same(Guests.roster(record({"aru":"milu","xiaoli":""}),OPEN+1200.0),["milu"]),"player named like a resident is not a guest")
	expect(same(Guests.roster(record({"p-a":"aru","p-b":"xiaoli"}),OPEN+1200.0),["xiaoli","aru"]),"subset keeps canonical order")
	expect(Guests.roster({},OPEN+1200.0).is_empty(),"fresh record empty")
	expect(Guests.roster(null,OPEN+1200.0).is_empty(),"null record empty")
	expect(Guests.roster({"year":1},OPEN+1200.0).is_empty(),"invalid record empty")
	var bad:=all_three()
	bad.players["p-one"].guest="ghost"
	expect(Guests.roster(bad,OPEN+1200.0).is_empty(),"unknown guest invalidates record")
	expect(Guests.roster(r,34.0*DAY+1200.0).is_empty(),"invite day: no guests")
	expect(Guests.roster(r,38.0*DAY+1200.0).is_empty(),"replay: no guests")
	expect(Guests.roster(r,YEAR+OPEN+1200.0).is_empty(),"stale year record: no guests")
	expect(same(Guests.roster(record({"p":"milu"},2),YEAR+OPEN+1200.0),["milu"]),"current year record works")
	var typed:Array[String]=Guests.roster(r,OPEN+1200.0)
	expect(typed.size()==3,"returns Array[String]")

func section_schedule()->void:
	var r:=all_three()
	expect(Guests.roster(r,OPEN+1079.9).is_empty(),"empty before 18:00")
	expect(Guests.roster(r,OPEN+1080.0).size()==3,"active at 18:00")
	expect(Guests.roster(r,OPEN+1349.0).size()==3,"active until return")
	expect(Guests.roster(r,OPEN+1350.0).is_empty(),"empty at 22:30")
	expect(Guests.roster(r,OPEN+600.0).is_empty(),"empty at noon")
	for id:String in HOMES:
		expect(pose(snap(r,1079.0),id).is_empty(),id+" no override before window")
		expect(pose(snap(r,1350.0),id).is_empty(),id+" no override after window")
		expect(pose(snap(r,1110.0),id).get("at_table")==true,id+" seated by 18:30")
		expect(pose(snap(r,1319.0),id).get("at_table")==true,id+" still seated before 22:00")
		var home:Dictionary=pose(snap(r,1349.9),id)
		expect(home.get("walking")==false and home.get("at_table")==false and home.get("cell")==HOMES[id],id+" home by 22:30")

func section_motion()->void:
	var r:=all_three()
	for table:String in ["39,30","39,31","40,31"]:
		var tcell:=Community.table_cell({"community":{"table":table}})
		for id:String in HOMES:
			var start:Dictionary=pose(snap(r,1080.0,table),id)
			expect(start.get("position")==Vector2(HOMES[id])+Vector2(0.5,0.5),id+"@"+table+" starts at home")
			if start.is_empty():continue
			var prev:Vector2=start.position
			var saw_walk_out:=false
			var saw_walk_back:=false
			var t:=1080.0
			while t<1350.0:
				var p:Dictionary=pose(snap(r,t,table),id)
				expect(p.keys().size()==5,"pose shape")
				if p.is_empty():break
				var pos:Vector2=p.position
				expect(pos.distance_to(prev)<=0.5,id+"@"+table+" continuous at %.2f"%t)
				expect(p.cell==Vector2i(floori(pos.x),floori(pos.y)),"cell is floor of position")
				expect(not forbidden(p.cell,tcell) or p.cell==HOMES[id],id+"@"+table+" never stands on facilities %s"%str(p.cell))
				expect(absi(p.facing.x)+absi(p.facing.y)==1,"facing is a unit direction")
				if p.walking and t<1200.0:saw_walk_out=true
				if p.walking and t>1200.0:saw_walk_back=true
				expect(not (p.walking and p.at_table),"walking and seated are exclusive")
				if t>1110.0 and t<1320.0:expect(p.at_table,"seated through the evening")
				prev=pos
				t+=0.25
			expect(saw_walk_out and saw_walk_back,id+"@"+table+" walks both directions")
			var seat:Dictionary=pose(snap(r,1200.0,table),id)
			var d:Vector2i=tcell-seat.get("cell",Vector2i(-9,-9))
			expect(maxi(absi(d.x),absi(d.y))==1,id+"@"+table+" seat is beside the table")
			expect(seat.get("facing")==(Vector2i(signi(d.x),0) if d.x!=0 else Vector2i(0,signi(d.y))),"seated resident faces table")
	# 出門錯開：小栗先走，阿榆後走。
	var x:Dictionary=pose(snap(r,1083.0),"xiaoli")
	var a:Dictionary=pose(snap(r,1083.0),"aru")
	expect(x.get("walking")==true and a.get("walking")==false and a.get("cell")==HOMES.aru,"departures are staggered")

func section_seats()->void:
	for table:String in ["39,30","39,31","40,31"]:
		var s:=snap(all_three(),1200.0,table)
		var tcell:=Community.table_cell(s)
		var seen:={}
		for id:String in HOMES:
			var p:Dictionary=pose(s,id)
			expect(not p.is_empty(),id+" seated at "+table)
			if p.is_empty():continue
			expect(not seen.has(p.cell),"unique seat at "+table)
			seen[p.cell]=true
			expect(p.cell!=tcell and not (p.cell in Community.CANDIDATES),"seat not on any table cell")
		expect(seen.size()==3,"three seats at "+table)

func section_joins()->void:
	var all:=all_three()
	for id:String in HOMES:
		var solo:=record({"p-solo":id})
		for t:float in [1080.0,1084.5,1090.0,1200.0,1325.0,1340.0]:
			expect(pose(snap(solo,t),id)==pose(snap(all,t),id),id+" pose independent of other invitations at %.1f"%t)
		expect(pose(snap(solo,1200.0),"xiaoli" if id!="xiaoli" else "milu").is_empty(),"uninvited residents untouched")
	# 晚到的邀請：直接出現在當下的確定位置。
	var late:Dictionary=pose(snap(record({"p":"milu"}),1250.0),"milu")
	expect(late.get("at_table")==true and late.get("walking")==false,"late invitation uses current deterministic pose")
	expect(pose(snap(all,1200.0),"aru")==pose(snap(all,1200.0),"aru"),"stable repeated query")

func section_privacy()->void:
	var r:=all_three()
	var got:=Guests.roster(r,OPEN+1200.0)
	for id in got:expect(id in ["xiaoli","milu","aru"],"roster only resident ids")
	var client:={"region_id":"home","picnic":true,"community":{"table":"39,30"},"time":OPEN+1200.0,
		Guests.KEY:["p-two","aru","Eric","aru"]}
	expect(pose(client,"aru").get("at_table")==true,"client uses public abstract roster")
	expect(pose(client,"xiaoli").is_empty(),"player ids in public roster ignored")
	client[Guests.KEY]=[]
	client[Moon.KEY]=r
	expect(pose(client,"aru").is_empty(),"public roster wins over private record")
	client[Guests.KEY]="aru"
	expect(pose(client,"aru").is_empty(),"malformed public roster is empty")
	for v in pose(snap(r,1200.0),"milu").values():
		expect(not (v is String),"pose carries no strings")
	expect(pose(snap(r,1200.0),"milu").keys().size()==POSE_KEYS.size(),"pose has exactly five keys")

func section_missing()->void:
	var r:=all_three()
	var s:=snap(r,1200.0)
	expect(not pose(s,"milu").is_empty(),"baseline pose present")
	var t:=s.duplicate(true);t.erase("picnic")
	expect(pose(t,"milu").is_empty(),"no picnic: no override")
	t=s.duplicate(true);t.picnic="yes"
	expect(pose(t,"milu").is_empty(),"picnic must be bool true")
	t=s.duplicate(true);t.community={"table":""}
	expect(pose(t,"milu").is_empty(),"no table: no override")
	t=s.duplicate(true);t.community={"table":"41,30"}
	expect(pose(t,"milu").is_empty(),"non-candidate table: no override")
	t=s.duplicate(true);t.region_id="jinguashi"
	expect(pose(t,"milu").is_empty(),"other region: no override")
	t=s.duplicate(true);t.erase("time")
	expect(pose(t,"milu").is_empty(),"missing time: no override")
	t=s.duplicate(true);t.erase(Moon.KEY)
	expect(pose(t,"milu").is_empty(),"no roster info: no override")
	expect(Guests.pose(s,"milu",Vector2i(10,10)).is_empty(),"unexpected default cell: no authored path")
	expect(Guests.pose(s,"milu",Vector2i(42,28)).get("at_table",false),"The earlier village story's alternate daily spot can still reach dinner")
	expect(Guests.pose(s,"lingpopo",Vector2i(38,29)).is_empty(),"unknown resident: no override")

func section_replay()->void:
	var r:=all_three()
	for day:float in [34.0,38.0,40.0,55.0]:
		expect(pose(snap(r,1200.0,"39,30",day*DAY),"milu").is_empty(),"no pose on day %d"%int(day))
	var client:={"region_id":"home","picnic":true,"community":{"table":"39,30"},"time":38.0*DAY+1200.0,Guests.KEY:["milu"]}
	expect(pose(client,"milu").is_empty(),"stale public roster ignored outside open phase")

func section_setup_dialogue()->void:
	var Village=load("res://scripts/village.gd")
	var r:=all_three()
	for id:String in HOMES:
		var setup:String=Village.moon_supper_greeting(snap(r,1000.0),id)
		var seated:String=Village.moon_supper_greeting(snap(r,1200.0),id)
		expect(setup!="" and seated!="" and setup!=seated,id+" setup line differs from evening line")
		expect(Village.moon_supper_greeting(snap(r,899.0),id)=="","no setup line before 15:00")
		expect(Village.moon_supper_greeting(snap(r,1000.0,"39,30",34.0*DAY),id)=="","no setup line on invite day")
		expect(Village.moon_supper_greeting(snap(r,1000.0,"39,30",38.0*DAY),id)=="","no setup line on replay day")
	var away:=snap(r,1000.0);away.region_id="jinguashi"
	expect(Village.moon_supper_greeting(away,"milu")=="","no setup line away from the venue region")
	expect(Village.moon_supper_greeting(snap(r,1000.0),"lingpopo")=="","other residents unaffected")

func section_blockage()->void:
	var r:=all_three()
	var base:=snap(r,1200.0)
	var seat:Vector2i=pose(base,"milu").get("cell",Vector2i(-1,-1))
	expect(seat==Vector2i(40,30),"milu's preferred seat at table 39,30")
	# 首選座位被物件佔住：改坐替補位，座位仍不重複。
	var s:=base.duplicate(true)
	s["objects"]={"%d,%d"%[seat.x,seat.y]:{"type":"chair"}}
	var moved:Dictionary=pose(s,"milu")
	expect(moved.get("cell")==Vector2i(38,31),"blocked seat falls back")
	expect(moved.get("cell")!=pose(s,"aru").get("cell") and moved.get("cell")!=pose(s,"xiaoli").get("cell"),"fallback seat unique")
	for layer:String in ["crops","forest","roofs"]:
		s=base.duplicate(true)
		s[layer]={"%d,%d"%[seat.x,seat.y]:{}}
		expect(pose(s,"milu").get("cell")==Vector2i(38,31),layer+" rejects seat")
	s=base.duplicate(true)
	s["ground"]={"%d,%d"%[seat.x,seat.y]:{"type":"path"}}
	expect(pose(s,"milu")==pose(base,"milu"),"floor tiles do not block")
	# 全部座位都被擋：不覆寫，居民留在原位。
	s=base.duplicate(true)
	var objs:={}
	for c:Vector2i in [Vector2i(39,29),Vector2i(40,30),Vector2i(38,30),Vector2i(38,31)]:objs["%d,%d"%[c.x,c.y]]={"type":"crate"}
	s["objects"]=objs
	for id:String in HOMES:expect(pose(s,id).is_empty(),id+" no seat: no override")
	# 家門口被圍住：沒有路線就不覆寫。
	s=base.duplicate(true)
	objs={}
	for c:Vector2i in [Vector2i(42,29),Vector2i(44,29),Vector2i(43,28),Vector2i(43,30)]:objs["%d,%d"%[c.x,c.y]]={"type":"fence"}
	s["objects"]=objs
	expect(pose(s,"xiaoli").is_empty(),"enclosed home: no override")
	expect(pose(s,"aru").get("at_table")==true,"others unaffected by xiaoli's enclosure")
	# 路線繞過物件，途中不踩到被擋的格子。
	var wall:=snap(r,0.0)
	wall["objects"]={"42,28":{"type":"crate"}}
	var t:=1080.0
	while t<1110.0:
		wall.time=OPEN+t
		var p:Dictionary=pose(wall,"xiaoli")
		expect(not p.is_empty() and p.get("cell")!=Vector2i(42,28),"route avoids placed object at %.2f"%t)
		t+=0.25
	# 預設佔用：長桌、告示板、出貨箱、攤位與烤爐永遠不是座位。
	for table:String in ["39,30","39,31","40,31"]:
		var seats:Dictionary=Guests.seats(snap(r,1200.0,table),Community.table_cell(snap(r,1200.0,table)))
		for id in seats:
			expect(not forbidden(seats[id],Community.table_cell(snap(r,1200.0,table))),"default occupancy never a seat")
