extends SceneTree
## Rule tests for res://scripts/wangan_lighthouse.gd（望安燈塔守夜），只透過公開介面。
const Light=preload("res://scripts/wangan_lighthouse.gd")
const DAY:=1440.0
const YEAR:=56.0*1440.0
const FEST:=26.0*DAY
const OPEN:=FEST+1080.0
const LAST:=FEST+1379.0
const CLOSE:=FEST+1380.0
const REPLAY:=27.0*DAY+480.0
const REPLAY_END:=27.0*DAY+1020.0
const A:="guest-alpha-q7k2"
const B:="guest-beta-m4x9"
const C:="guest-gamma-z1p8"
var checks:=0
var failures:=0

func expect(value:bool,message:String)->void:
	checks+=1
	if not value:
		failures+=1
		push_error("FAIL "+message)

func _init()->void:
	section_constants()
	section_calendar()
	section_public_route()
	section_observer()
	section_replay()
	section_late_launch()
	section_rollover()
	section_views()
	section_json()
	section_malformed()
	print("WANGAN_LIGHTHOUSE_TESTS checks=%d failures=%d"%[checks,failures])
	quit(int(failures>0 or checks==0))

# ---------- helpers ----------

func act(rec:Variant,id:String,verb:String,arg:String,t:float)->Dictionary:
	var r:Variant=Light.apply(rec,id,verb,arg,t)
	var out:Dictionary={}
	if typeof(r)==TYPE_DICTIONARY:
		out=r
	expect(typeof(r)==TYPE_DICTIONARY,"apply returns Dictionary for "+verb)
	expect(typeof(out.get("ok",null))==TYPE_BOOL,"apply has bool ok for "+verb)
	expect(typeof(out.get("message",null))==TYPE_STRING and String(out.get("message",""))!="","apply has message for "+verb)
	expect(typeof(out.get("state",null))==TYPE_DICTIONARY,"apply has state for "+verb)
	expect(not out.has("consume") and not out.has("reward"),"apply never grants items")
	return out

func okay(r:Dictionary)->bool:
	return bool(r.get("ok",false))

func st(r:Dictionary)->Dictionary:
	return r.get("state",{})

## 成功：回傳新 state，輸入不變。
func passes(rec:Dictionary,id:String,verb:String,arg:String,t:float,msg:String)->Dictionary:
	var before:PackedByteArray=var_to_bytes(rec)
	var r:=act(rec,id,verb,arg,t)
	expect(okay(r),msg+" ok")
	expect(var_to_bytes(rec)==before,msg+" does not mutate input")
	expect(Light.valid(st(r)),msg+" keeps state valid")
	return r

func fails(rec:Dictionary,id:String,verb:String,arg:String,t:float,msg:String)->Dictionary:
	var before:PackedByteArray=var_to_bytes(rec)
	var r:=act(rec,id,verb,arg,t)
	expect(not okay(r),msg+" fails")
	expect(var_to_bytes(rec)==before,msg+" leaves input unchanged")
	expect(var_to_bytes(st(r))==before,msg+" returns unchanged state")
	return r

func vw(rec:Dictionary,id:String,t:float)->Dictionary:
	var v:Variant=Light.view(rec,id,t)
	if typeof(v)==TYPE_DICTIONARY:
		return v
	expect(false,"view returns Dictionary")
	return {}

func sv(rec:Dictionary,t:float)->Dictionary:
	var v:Variant=Light.shared_view(rec,t)
	if typeof(v)==TYPE_DICTIONARY:
		return v
	expect(false,"shared_view returns Dictionary")
	return {}

func inspect_all(rec:Dictionary,id:String,t:float)->Dictionary:
	var cur:=rec
	for i in 3:
		cur=st(passes(cur,id,"inspect",str(i),t,"inspect "+str(i)))
	return cur

## 正場：A 檢查全部，B 出航；回傳出航後的紀錄。
func launched_record(t:float)->Dictionary:
	var rec:=inspect_all({},A,OPEN)
	return st(passes(rec,B,"launch","",t,"launch"))

func year_of(t:float)->int:
	return int(Light.calendar(t)["year"])

# ---------- sections ----------

func section_constants()->void:
	expect(Light.KEY=="wangan_lighthouse" and Light.ACTION=="wangan_lighthouse","key and action")
	expect(Light.VIEW_KEY=="own_wangan_lighthouse","view key")
	expect(Light.OPEN_FIRST==26 and Light.OPEN_LAST==26,"open day is summer 13")
	expect(Light.INVITE_DAY==25,"invite day")
	expect(Light.REPLAY_FIRST==27 and Light.REPLAY_LAST==27,"replay day")
	expect(Light.OPEN_MINUTE==1080 and Light.CLOSE_MINUTE==1380,"open minutes")
	expect(Light.REPLAY_OPEN==480 and Light.REPLAY_CLOSE==1020,"replay minutes")
	expect(Light.BOAT_MINUTES==8,"boat minutes")
	expect(Light.fresh().is_empty() and Light.valid(Light.fresh()),"fresh is the valid old empty record")

func section_calendar()->void:
	var cases:=[[0.0,"upcoming"],[24.0*DAY+1200.0,"upcoming"],[25.0*DAY,"invite"],[25.0*DAY+1300.0,"invite"],
		[FEST,"invite"],[OPEN-1.0,"invite"],[OPEN,"open"],[LAST,"open"],[CLOSE,"closed"],[27.0*DAY,"closed"],
		[REPLAY-1.0,"closed"],[REPLAY,"replay"],[REPLAY_END-1.0,"replay"],[REPLAY_END,"closed"],[28.0*DAY,"closed"],[YEAR-1.0,"closed"]]
	for c in cases:
		expect(String(Light.calendar(float(c[0]))["phase"])==String(c[1]),"phase at %s is %s"%[str(c[0]),String(c[1])])
	var cal:=Light.calendar(OPEN+30.0)
	expect(int(cal["year"])==0 and int(cal["minute"])==1110,"calendar returns year and minute")
	expect(year_of(YEAR+OPEN)==1 and String(Light.calendar(YEAR+OPEN)["phase"])=="open","next year opens again")
	expect(String(Light.calendar(-5.0)["phase"])=="upcoming" and String(Light.calendar(NAN)["phase"])=="upcoming","bad time is safe")

func section_public_route()->void:
	var rec:={}
	fails(rec,A,"inspect","0",FEST+600.0,"inspect before opening")
	fails(rec,A,"inspect","0",CLOSE,"inspect after close")
	fails(rec,A,"launch","",OPEN,"launch before checks")
	fails(rec,A,"inspect","3",OPEN,"point out of range")
	fails(rec,A,"inspect","-1",OPEN,"negative point")
	fails(rec,A,"inspect","x",OPEN,"non numeric point")
	fails(rec,A,"inspect","01",OPEN,"padded point")
	fails(rec,A,"inspect","",OPEN,"missing point")
	fails(rec,A,"dance","",OPEN,"unknown verb")
	fails(rec,"","inspect","0",OPEN,"empty actor")
	# 順序不限，分工
	rec=st(passes(rec,A,"inspect","2",OPEN,"A checks 2"))
	rec=st(passes(rec,B,"inspect","0",OPEN+1.0,"B checks 0"))
	expect(bool(sv(rec,OPEN+2.0)["light"]) and sv(rec,OPEN+2.0)["checked"]==[true,false,true],"checks shared by everyone")
	var again:=passes(rec,B,"inspect","0",OPEN+2.0,"re-inspect is harmless")
	expect(var_to_bytes(st(again))==var_to_bytes(rec),"re-inspect changes nothing")
	fails(rec,C,"launch","",OPEN+3.0,"launch with one point missing")
	rec=st(passes(rec,C,"inspect","1",OPEN+3.0,"C checks 1"))
	fails(rec,C,"launch","x",OPEN+4.0,"launch takes no argument")
	var go:=passes(rec,C,"launch","",OPEN+4.0,"any visitor launches")
	rec=st(go)
	fails(rec,A,"launch","",OPEN+5.0,"no duplicate launch")
	fails(rec,B,"launch","",OPEN+6.0,"no duplicate launch by another")
	expect(float(rec["launch"])==OPEN+4.0,"launch stamp is the authoritative time")
	var s0:=sv(rec,OPEN+4.0)
	var s4:=sv(rec,OPEN+8.0)
	var s8:=sv(rec,OPEN+12.0)
	expect(bool(s0["launched"]) and is_equal_approx(float(s0["boat_progress"]),0.0) and not bool(s0["boat_arrived"]),"boat starts at 0")
	expect(is_equal_approx(float(s4["boat_progress"]),0.5),"boat halfway after four minutes")
	expect(is_equal_approx(float(s8["boat_progress"]),1.0) and bool(s8["boat_arrived"]),"boat arrives after eight minutes")
	expect(is_equal_approx(float(sv(rec,OPEN+250.0)["boat_progress"]),1.0),"progress stays clamped at 1 for the evening")
	expect(not sv(rec,OPEN+500.0)["launched"],"the no-longer-live boat is hidden the following day")
	expect(float(s8["launch_start"])==OPEN+4.0,"public launch stamp")
	# 靠岸前不能 remember
	fails(rec,A,"remember","",OPEN+11.0,"remember while boat at sea")
	fails(rec,A,"remember","x",OPEN+13.0,"remember takes no argument")
	var a1:=passes(rec,A,"remember","",OPEN+12.0,"contributor A remembers")
	var b1:=passes(st(a1),B,"remember","",OPEN+13.0,"contributor B remembers")
	var c1:=passes(st(b1),C,"remember","",OPEN+14.0,"launcher C remembers")
	var done:=st(c1)
	expect((done["cards"] as Dictionary).size()==3,"three personal cards")
	fails(done,A,"remember","",OPEN+20.0,"no duplicate card")
	for id in [A,B,C]:
		var v:=vw(done,id,OPEN+20.0)
		expect(bool(v["remembered"]) and (v["cards"] as Array).size()==1,"card visible to "+id)
		expect(not bool(v["can_remember"]),"nothing more to remember for "+id)

func section_observer()->void:
	var rec:=launched_record(OPEN+10.0)
	var v:=vw(rec,C,OPEN+30.0)
	expect(bool(v["can_watch"]) and bool(v["light"]) and bool(v["boat_arrived"]),"observer watches the whole show")
	expect(not bool(v["contributed"]) and not bool(v["can_remember"]),"observer has no memory action")
	fails(rec,C,"remember","",OPEN+30.0,"observer cannot remember")
	expect((rec["cards"] as Dictionary).is_empty(),"observer gets no card")
	var va:=vw(rec,A,OPEN+30.0)
	expect(bool(va["contributed"]) and bool(va["can_remember"]),"contributor can remember")
	expect(bool(vw(rec,B,OPEN+30.0)["contributed"]),"launcher counts as contributor")
	# 檢查過的旁觀者仍能看
	var shared:=sv(rec,OPEN+30.0)
	expect(not shared.has("actor") and not shared.has("contributors") and not shared.has("cards"),"shared view has no identity")
	expect(var_to_str(shared).find(A)<0 and var_to_str(shared).find(B)<0,"shared view mentions no actor id")

func section_replay()->void:
	# 正場只做一半
	var rec:=st(passes({},A,"inspect","0",OPEN,"public partial"))
	expect(not bool(vw(rec,A,REPLAY)["light"]),"no public light in daylight")
	expect(not sv(rec,REPLAY)["checked"][0],"public checks hidden in replay")
	fails(rec,A,"launch","",REPLAY,"no launch in replay")
	fails(rec,A,"remember","",REPLAY,"replay remember needs own checks")
	fails(rec,A,"inspect","0",REPLAY-1.0,"no replay before 08:00")
	fails(rec,A,"inspect","0",REPLAY_END,"no replay after 17:00")
	rec=st(passes(rec,A,"inspect","0",REPLAY,"replay point 0"))
	rec=st(passes(rec,A,"inspect","1",REPLAY+1.0,"replay point 1"))
	fails(rec,A,"remember","",REPLAY+2.0,"two points not enough")
	rec=st(passes(rec,A,"inspect","2",REPLAY+2.0,"replay point 2"))
	var v:=vw(rec,A,REPLAY+3.0)
	expect(v["mode"]=="replay" and v["points"]==[true,true,true] and bool(v["can_remember"]),"replay view shows own checks")
	# 別人不受影響
	expect(vw(rec,B,REPLAY+3.0)["points"]==[false,false,false] and not bool(vw(rec,B,REPLAY+3.0)["can_remember"]),"replay progress is private")
	rec=st(passes(rec,A,"remember","",REPLAY+4.0,"replay finish"))
	expect(bool(vw(rec,A,REPLAY+5.0)["remembered"]),"replay card remembered")
	fails(rec,A,"remember","",REPLAY+6.0,"replay no duplicate")
	# 另一人完全不需出航，單人補辦
	var solo:=inspect_all({},C,REPLAY)
	solo=st(passes(solo,C,"remember","",REPLAY+1.0,"solo replay"))
	expect((solo["cards"] as Dictionary).has(C) and not (solo["cards"] as Dictionary).has(A),"solo replay card")
	# 正場完成者補辦不重複
	var pub:=launched_record(OPEN+10.0)
	pub=st(passes(pub,A,"remember","",OPEN+30.0,"public card first"))
	pub=inspect_all(pub,A,REPLAY)
	fails(pub,A,"remember","",REPLAY+10.0,"replay does not duplicate same-year card")
	expect((vw(pub,A,REPLAY+10.0)["cards"] as Array).size()==1,"still one card")

func section_late_launch()->void:
	var rec:=inspect_all({},A,OPEN)
	rec=st(passes(rec,A,"launch","",LAST,"launch at 22:59"))
	expect(bool(sv(rec,CLOSE)["light"]) and not bool(sv(rec,CLOSE)["boat_arrived"]),"encore light stays after close")
	fails(rec,A,"remember","",CLOSE,"boat still at sea at close")
	var late:=LAST+8.0
	expect(String(Light.calendar(late)["phase"])=="closed","arrival is after close")
	expect(bool(sv(rec,late)["boat_arrived"]),"boat arrives after close")
	expect(bool(vw(rec,A,late)["can_remember"]),"late launch can still finish")
	rec=st(passes(rec,A,"remember","",late,"late finish"))
	fails(rec,A,"remember","",late+1.0,"late no duplicate")
	# 午夜後與隔日白天不再有公共燈與船
	expect(not bool(sv(rec,27.0*DAY+1.0)["light"]),"no public light after midnight")
	expect(not bool(sv(rec,27.0*DAY+100.0)["launched"]),"no public boat after midnight")
	# 收場後沒出航則沒有加演
	var idle:=inspect_all({},A,OPEN)
	expect(not bool(sv(idle,CLOSE+5.0)["light"]),"no encore without launch")
	fails(idle,A,"launch","",CLOSE+5.0,"cannot launch after close")
	# 午夜前的靠岸仍可 remember，午夜後不行
	var mid:=inspect_all({},A,OPEN)
	mid=st(passes(mid,A,"launch","",LAST,"launch just before close"))
	fails(mid,A,"remember","",27.0*DAY+10.0,"too late after midnight")

func section_rollover()->void:
	var rec:=launched_record(OPEN+10.0)
	rec=st(passes(rec,A,"remember","",OPEN+30.0,"year zero card"))
	var next:=YEAR+OPEN
	var v:=vw(rec,A,next)
	expect(not bool(v["launched"]) and v["points"]==[false,false,false],"next year starts clean")
	expect((v["cards"] as Array).size()==1 and int(v["cards"][0]["year"])==0,"old card survives the year")
	rec=st(passes(rec,A,"inspect","1",next,"next year inspect"))
	expect(int(rec["year"])==1 and rec["checks"]==[false,true,false],"record rolled to new year")
	expect((rec["cards"] as Dictionary).has(A),"cards kept after roll")
	rec=st(passes(rec,A,"inspect","0",next+1.0,"p0"))
	rec=st(passes(rec,A,"inspect","2",next+2.0,"p2"))
	rec=st(passes(rec,A,"launch","",next+3.0,"launch year one"))
	rec=st(passes(rec,A,"remember","",next+20.0,"year one card"))
	expect((rec["cards"][A] as Array).size()==2,"one card per year")
	fails(rec,A,"inspect","0",OPEN,"record from a newer year than now fails")

func section_views()->void:
	var dv:=vw({},A,0.0)
	for k in ["phase","year","minute","light","checked","launched","launch_start","boat_progress","boat_arrived","mode","points","contributed","remembered","cards","can_inspect","can_launch","can_remember","can_watch"]:
		expect(dv.has(k),"view has "+k)
	expect(dv["phase"]=="upcoming" and not bool(dv["can_inspect"]) and (dv["cards"] as Array).is_empty(),"idle view")
	expect(dv["mode"]=="none" and dv["checked"]==[false,false,false],"idle mode")
	var inv:=vw({},A,25.0*DAY+10.0)
	expect(inv["phase"]=="invite" and not bool(inv["can_inspect"]),"invite view")
	var open:=vw({},A,OPEN)
	expect(open["phase"]=="open" and bool(open["can_inspect"]) and bool(open["can_watch"]) and not bool(open["can_launch"]),"open view")
	var rec:=inspect_all({},A,OPEN)
	var ready:=vw(rec,C,OPEN+1.0)
	expect(bool(ready["can_launch"]) and ready["mode"]=="public","launch offered to anyone after three checks")
	expect(vw(rec,A,OPEN+1.0)["points"]==[true,true,true],"public points")
	expect(not bool(sv(rec,FEST+100.0)["light"]),"no light before open")
	expect(not bool(vw(rec,A,YEAR+100.0)["can_launch"]),"bad actor view safe")
	var bad:=vw(rec,"",OPEN+1.0)
	expect(not bool(bad["contributed"]) and (bad["cards"] as Array).is_empty(),"invalid actor view is empty")
	var sh:=sv({},OPEN)
	expect(bool(sh["light"]) and sh["checked"]==[false,false,false] and not bool(sh["launched"]),"shared view of fresh festival")
	expect(is_equal_approx(float(sh["boat_progress"]),0.0),"no boat progress yet")

func section_json()->void:
	var rec:=launched_record(OPEN+10.0)
	rec=st(passes(rec,A,"remember","",OPEN+30.0,"card before json"))
	rec=st(passes(rec,C,"inspect","1",REPLAY,"replay entry before json"))
	var parsed:Variant=JSON.parse_string(JSON.stringify(rec))
	expect(typeof(parsed)==TYPE_DICTIONARY and Light.valid(parsed),"JSON round-trip stays valid")
	var back:Dictionary=parsed if typeof(parsed)==TYPE_DICTIONARY else {}
	expect(var_to_str(vw(back,A,OPEN+40.0))==var_to_str(vw(rec,A,OPEN+40.0)),"view identical after JSON")
	expect(var_to_str(vw(back,A,REPLAY+40.0))==var_to_str(vw(rec,A,REPLAY+40.0)),"replay view identical after JSON")
	var more:=passes(back,B,"remember","",OPEN+50.0,"continue after JSON")
	expect((st(more)["cards"] as Dictionary).has(B),"JSON state keeps working")
	fails(back,A,"remember","",OPEN+50.0,"duplicate card still refused after JSON")
	var e:Variant=JSON.parse_string(JSON.stringify({}))
	expect(typeof(e)==TYPE_DICTIONARY and Light.valid(e),"old empty record survives JSON")
	var first:=passes({},A,"inspect","0",OPEN,"old empty record works")
	expect(int(st(first)["year"])==0,"fresh record takes current year")

func section_malformed()->void:
	var good:=launched_record(OPEN+10.0)
	var cases:Array=[]
	var m:=good.duplicate(true)
	m.erase("cards")
	cases.append(m)
	m=good.duplicate(true)
	m["extra"]=1
	cases.append(m)
	m=good.duplicate(true)
	m["checks"]=[true,true]
	cases.append(m)
	m=good.duplicate(true)
	m["checks"]=[true,"yes",true]
	cases.append(m)
	m=good.duplicate(true)
	m["year"]=-1
	cases.append(m)
	m=good.duplicate(true)
	m["year"]=1.5
	cases.append(m)
	m=good.duplicate(true)
	m["launch"]="soon"
	cases.append(m)
	m=good.duplicate(true)
	m["checks"]=[true,false,true]
	cases.append(m)
	m=good.duplicate(true)
	m["launch"]=YEAR+5.0
	cases.append(m)
	m=good.duplicate(true)
	m["contributors"]={"":true}
	cases.append(m)
	m=good.duplicate(true)
	m["contributors"]={A:false}
	cases.append(m)
	m=good.duplicate(true)
	m["cards"]={A:[0,0]}
	cases.append(m)
	m=good.duplicate(true)
	m["cards"]={A:[5]}
	cases.append(m)
	m=good.duplicate(true)
	m["cards"]={A:[]}
	cases.append(m)
	m=good.duplicate(true)
	m["replay"]={A:{"checks":[true,false,false],"done":true}}
	cases.append(m)
	m=good.duplicate(true)
	m["replay"]={A:{"checks":[true,true,true]}}
	cases.append(m)
	for i in cases.size():
		expect(not Light.valid(cases[i]),"malformed record %d rejected"%i)
		var r:=act(cases[i],A,"inspect","0",OPEN)
		expect(not okay(r),"malformed record %d blocks apply"%i)
	expect(not Light.valid("x") and not Light.valid(null) and not Light.valid([]),"non dictionary rejected")
	var r2:=Light.apply("x",A,"inspect","0",OPEN)
	expect(not bool(r2["ok"]) and typeof(r2["state"])==TYPE_DICTIONARY,"non dictionary raw fails safely")
	expect(Light.valid(good),"reference record valid")
	# 實際 apply 不會改輸入，clone 獨立
	var before:PackedByteArray=var_to_bytes(good)
	var res:=act(good,A,"remember","",OPEN+30.0)
	(st(res)["cards"] as Dictionary).clear()
	expect(var_to_bytes(good)==before,"returned state is an independent clone")
	for bad_actor in ["a\nb"," a","x".repeat(129)]:
		fails(good,bad_actor,"inspect","0",OPEN+30.0,"bad actor id")
