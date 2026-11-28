extends SceneTree
## Rule tests for res://scripts/wangan_chime_fair.gd（望安風鈴交換日），只透過公開介面。
const Fair=preload("res://scripts/wangan_chime_fair.gd")
const Weather=preload("res://scripts/weather.gd")
const DAY:=1440.0
const YEAR:=56.0*1440.0
const FEST:=39.0*DAY
const OPEN:=FEST+540.0
const SHOW:=FEST+1080.0
const LAST_SHOW:=FEST+1319.0
const CLOSE:=FEST+1320.0
const REPLAY:=40.0*DAY
const REPLAY_END:=42.0*DAY
const A:="guest-alpha-q7k2"
const B:="guest-beta-m4x9"
const C:="guest-gamma-z1p8"
const IDS:=[A,B,C]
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
	section_observation()
	section_exchange()
	section_show_and_photo()
	section_replay()
	section_two_actors()
	section_rollover()
	section_json()
	section_malformed()
	section_identity_and_source()
	print("WANGAN_CHIME_FAIR_TESTS checks=%d failures=%d"%[checks,failures])
	quit(int(failures>0 or checks==0))

# ---------- helpers ----------

func act(rec:Dictionary,id:String,verb:String,t:float,arg:String="")->Dictionary:
	var r:Variant=Fair.apply(rec,id,verb,t,arg)
	var out:Dictionary={}
	if typeof(r)==TYPE_DICTIONARY:
		out=r
	expect(typeof(r)==TYPE_DICTIONARY,"apply returns Dictionary for "+verb)
	expect(typeof(out.get("ok",null))==TYPE_BOOL,"apply has bool ok for "+verb)
	expect(typeof(out.get("message",null))==TYPE_STRING and String(out.get("message",""))!="","apply has message for "+verb)
	if out.has("consume"):
		expect(typeof(out["consume"])==TYPE_STRING and out.has("ok") and bool(out["ok"]),"consume is an item id string only on success")
	return out

func okay(r:Dictionary)->bool:
	return typeof(r.get("ok",null))==TYPE_BOOL and bool(r["ok"])

func passes(rec:Dictionary,id:String,verb:String,t:float,arg:String,msg:String)->Dictionary:
	var r:=act(rec,id,verb,t,arg)
	expect(okay(r),msg+" ok")
	expect(bool(Fair.valid(rec)),msg+" keeps record valid")
	return r

func fails(rec:Dictionary,id:String,verb:String,t:float,arg:String,msg:String)->Dictionary:
	var before:PackedByteArray=var_to_bytes(rec)
	var r:=act(rec,id,verb,t,arg)
	expect(not okay(r),msg+" fails")
	expect(not r.has("consume"),msg+" asks for no consume")
	expect(var_to_bytes(rec)==before,msg+" leaves record unchanged")
	return r

func vw(rec:Dictionary,id:String,t:float)->Dictionary:
	var v:Variant=Fair.view(rec,id,t)
	if typeof(v)==TYPE_DICTIONARY:
		return v
	expect(false,"view returns Dictionary")
	return {}

func flag(d:Dictionary,key:String)->bool:
	var v:Variant=d.get(key,null)
	return typeof(v)==TYPE_BOOL and bool(v)

func txt(d:Dictionary,key:String)->String:
	var v:Variant=d.get(key,null)
	if typeof(v)==TYPE_STRING:
		return String(v)
	return "<missing>"

func phase_at(t:float)->String:
	return txt(Fair.calendar(t),"phase")

func new_rec()->Dictionary:
	return Fair.fresh()

func reload(rec:Dictionary)->Dictionary:
	var p:Variant=JSON.parse_string(JSON.stringify(rec))
	expect(typeof(p)==TYPE_DICTIONARY,"JSON round trip parses")
	if typeof(p)==TYPE_DICTIONARY:
		return p
	return {}

# ---------- sections ----------

func section_constants()->void:
	var cm:Dictionary=(Fair as Script).get_script_constant_map()
	expect(String(cm.get("KEY",""))=="wangan_chime_fair","KEY")
	expect(String(cm.get("ACTION",""))=="wangan_chime_fair","ACTION")
	expect(String(cm.get("VIEW_KEY",""))=="wangan_chime_fair_view","VIEW_KEY")
	expect(int(cm.get("OPEN_FIRST",0))==39 and int(cm.get("OPEN_LAST",0))==39,"festival is doy 39")
	expect(int(cm.get("INVITE_DAY",0))==38,"invite is the day before")
	expect(int(cm.get("YEAR_DAYS",0))==Weather.DAYS_PER_SEASON*4,"YEAR_DAYS matches Weather")
	expect(Weather.season_on_day(39.0)=="autumn" and Weather.season_on_day(27.0)=="summer","doy 39 is autumn")
	expect(39==Weather.DAYS_PER_SEASON*2+11,"doy 39 is the 12th day of autumn")
	var mats:Dictionary=cm.get("MATERIALS",{})
	expect(mats=={"knot":"fiber","grain":"wood"},"MATERIALS keyed by style")
	for s in mats:
		expect(s in Fair.STYLES and not (s in Fair.FREE_STYLES),"custom style "+String(s)+" is not a free style")
	expect(Fair.FREE_STYLES.size()==3,"three free styles")
	for s in Fair.STYLES:
		expect(Fair.STYLE_NAMES.has(s),"style has a name")
	expect(Fair.fresh().is_empty() and bool(Fair.valid(Fair.fresh())),"fresh is empty and valid")
	for y in range(1,8):
		var g:Array=Fair.guests_for(y)
		expect(g.size()>=2 and g[0]!=g[1],"year %d has two distinct guests"%y)
		expect(Fair.guests_for(y)!=Fair.guests_for(y+1),"guests rotate year %d to next"%y)
		for id in g:
			expect(Fair.GUEST_NAMES.has(id),"guest has a name")

func section_calendar()->void:
	var cases:=[
		[0.0,"upcoming",1],
		[37.0*DAY+1439.0,"upcoming",1],
		[38.0*DAY,"invite",1],
		[FEST-0.001,"invite",1],
		[FEST,"invite",1],
		[OPEN-0.001,"invite",1],
		[OPEN,"open",1],
		[SHOW,"open",1],
		[CLOSE-0.001,"open",1],
		[CLOSE,"closed",1],
		[REPLAY-0.001,"closed",1],
		[REPLAY,"replay",1],
		[REPLAY_END-0.001,"replay",1],
		[REPLAY_END,"closed",1],
		[YEAR-0.001,"closed",1],
		[YEAR,"upcoming",2],
		[YEAR+OPEN,"open",2],
		[YEAR+REPLAY,"replay",2],
		[-50.0,"upcoming",1],
		[NAN,"upcoming",1],
	]
	for cs in cases:
		var c:Dictionary=Fair.calendar(cs[0])
		expect(txt(c,"phase")==cs[1],"phase at %s is %s"%[str(cs[0]),cs[1]])
		expect(int(c.get("year",-1))==cs[2],"year at %s"%str(cs[0]))
	expect(Fair.calendar(OPEN).size()==2,"calendar has exactly phase and year")
	var rec:=new_rec()
	for verb in ["exchange","show","photo"]:
		var arg:="xiaoli:shell" if verb=="exchange" else ("xiaoli" if verb=="photo" else "")
		for t in [10.0*DAY,38.0*DAY,OPEN-1.0]:
			fails(rec,A,verb,t,arg,"before open "+verb)
	expect(rec.is_empty(),"nothing written before open")
	expect(not flag(vw(rec,A,OPEN-1.0),"can_exchange") and not flag(vw(rec,A,OPEN-1.0),"can_show"),"view locked before open")
	expect(flag(vw(rec,A,OPEN),"can_exchange") and not flag(vw(rec,A,OPEN),"can_show"),"open morning: exchange yes, show not yet")
	expect(flag(vw(rec,A,SHOW),"can_show"),"show visible at 18:00")
	expect(not flag(vw(rec,A,CLOSE),"can_show") and not flag(vw(rec,A,CLOSE),"can_exchange"),"stalls closed at 22:00")

func section_observation()->void:
	var rec:=new_rec()
	passes(rec,A,"show",SHOW,"","watch without exchanging")
	var v:=vw(rec,A,SHOW)
	expect(flag(v,"shown") and (v["exchange"] as Dictionary).is_empty() and (v["memento"] as Dictionary).is_empty(),"observer has no exchange or memento")
	expect(flag(v,"photo"),"photo available after show")
	var g:String=String(Fair.guests_for(1)[0])
	var r:=passes(rec,A,"photo",SHOW,g,"photo without exchange")
	expect(not r.has("consume"),"photo never consumes")
	v=vw(rec,A,SHOW)
	expect(not flag(v,"photo") and (v["collage"] as Array).size()==1,"collage holds the photo")
	expect((v["memento"] as Dictionary).is_empty(),"photo alone gives no memento")

func section_exchange()->void:
	var rec:=new_rec()
	var gs:Array=Fair.guests_for(1)
	var g:String=gs[0]
	var other:String=gs[1]
	fails(rec,A,"exchange",OPEN,"","empty arg")
	fails(rec,A,"exchange",OPEN,g,"missing style")
	fails(rec,A,"exchange",OPEN,g+":","empty style")
	fails(rec,A,"exchange",OPEN,":shell","empty guest")
	fails(rec,A,"exchange",OPEN,g+":shell:x","extra part")
	fails(rec,A,"exchange",OPEN,g+":Shell","bad case style")
	fails(rec,A,"exchange",OPEN,g+":gold","unknown style")
	fails(rec,A,"exchange",OPEN,"grandma:shell","unknown guest")
	var absent:String=""
	for id in Fair.GUEST_POOL:
		if not (id in gs):
			absent=id
	fails(rec,A,"exchange",OPEN,absent+":shell","guest not rotating this year")
	fails(rec,A,"dance",OPEN,"","unknown verb")
	fails(rec,A,"",OPEN,"","empty verb")
	expect(rec.is_empty(),"failed exchanges write nothing")
	# 空手：三種免費樣式不消耗任何東西。
	var r:=passes(rec,A,"exchange",OPEN,g+":shell","free exchange")
	expect(not r.has("consume"),"free style consumes nothing")
	expect(flag(r,"first_memento") and txt(r,"message").find("手帳")!=-1,"first exchange goes to the journal")
	expect(not r.has("keepsake") and not r.has("item") and not r.has("reward"),"memento is not an item")
	var v:=vw(rec,A,OPEN)
	expect(not flag(v,"can_exchange"),"no second exchange offered")
	expect(txt(v["exchange"],"style")=="shell" and txt(v["exchange"],"guest")==g,"receipt shows exchange")
	expect(txt(v["memento"],"guest")==g,"memento is the first exchange")
	fails(rec,A,"exchange",OPEN+1.0,other+":wave","second exchange in a year")
	fails(rec,A,"exchange",OPEN+1.0,g+":shell","duplicate exchange")
	# 自備材料：只回傳 item id，由世界檢查並扣除。
	for style in Fair.MATERIALS:
		var rec2:=new_rec()
		r=passes(rec2,B,"exchange",OPEN,other+":"+String(style),"custom "+String(style))
		expect(txt(r,"consume")==String(Fair.MATERIALS[style]),"custom "+String(style)+" asks for its material")
	# 三種免費樣式可被不同人重複選用。
	var rec3:=new_rec()
	for i in Fair.FREE_STYLES.size():
		var id:="free-actor-%d"%i
		r=passes(rec3,id,"exchange",OPEN,g+":shell","reuse shell")
		expect(not r.has("consume"),"shell reused without consume")
	for s in Fair.FREE_STYLES:
		var rec4:=new_rec()
		r=passes(rec4,A,"exchange",OPEN,other+":"+String(s),"free style "+String(s))
		expect(not r.has("consume"),"free style "+String(s)+" is free")

func section_show_and_photo()->void:
	var rec:=new_rec()
	var g:String=String(Fair.guests_for(1)[1])
	passes(rec,A,"exchange",OPEN,g+":wave","exchange first")
	fails(rec,A,"show",OPEN,"","show before 18:00")
	fails(rec,A,"photo",OPEN,g,"photo before show")
	fails(rec,A,"show",SHOW,"now","show with arg")
	passes(rec,A,"show",SHOW,"","show at 18:00")
	var before:=var_to_bytes(rec)
	passes(rec,A,"show",SHOW+5.0,"","watch again")
	expect(var_to_bytes(rec)==before,"watching again is byte identical")
	fails(rec,A,"photo",SHOW,"","photo needs a guest")
	fails(rec,A,"photo",SHOW,"grandma","photo unknown guest")
	var absent:String=""
	for id in Fair.GUEST_POOL:
		if not (id in Fair.guests_for(1)):
			absent=id
	fails(rec,A,"photo",SHOW,absent,"photo with non-rotating guest")
	passes(rec,A,"photo",SHOW+1.0,g,"photo after show")
	fails(rec,A,"photo",SHOW+2.0,g,"duplicate photo in a year")
	fails(rec,A,"photo",SHOW+2.0,String(Fair.guests_for(1)[0]),"second photo with another guest")
	expect((vw(rec,A,SHOW+2.0)["collage"] as Array).size()==1,"one photo in collage")
	# 收攤邊界：22:00 前開始看，收攤後還能合照；22:00 才想開演就來不及。
	var rb:=new_rec()
	passes(rb,B,"show",LAST_SHOW,"","show one minute before close")
	expect(flag(vw(rb,B,CLOSE),"photo") and not flag(vw(rb,B,CLOSE),"can_show"),"closing while watching: photo still offered, show closed")
	passes(rb,B,"photo",CLOSE+10.0,g,"photo after the stalls closed")
	var rc:=new_rec()
	fails(rc,C,"show",CLOSE,"","show at 22:00")
	fails(rc,C,"exchange",CLOSE,g+":shell","exchange at 22:00")
	fails(rc,C,"photo",CLOSE,g,"photo without show at 22:00")

func section_replay()->void:
	var rec:=new_rec()
	var g:String=String(Fair.guests_for(1)[0])
	# 補玩：直接看演出，不必先交換。
	passes(rec,A,"show",REPLAY,"","replay show immediately")
	expect(flag(vw(rec,A,REPLAY),"can_show") and flag(vw(rec,A,REPLAY),"shown"),"replay show visible at once")
	passes(rec,A,"photo",REPLAY,g,"replay photo")
	passes(rec,A,"exchange",REPLAY+10.0,g+":star","replay exchange after show")
	var first:Dictionary=vw(rec,A,REPLAY)["memento"]
	expect(txt(first,"style")=="star","replay exchange becomes first memento")
	# 補玩最後一刻與結束。
	passes(rec,B,"exchange",REPLAY_END-0.001,g+":wave","exchange in last replay moment")
	fails(rec,B,"show",REPLAY_END,"","show after replay ended")
	fails(rec,C,"exchange",REPLAY_END,g+":wave","exchange after replay ended")
	# 補玩前，正場中看過演出的人，收攤後仍可合照一次。
	var rec2:=new_rec()
	passes(rec2,C,"show",SHOW,"","C shows in open")
	passes(rec2,C,"photo",REPLAY_END+10.0,g,"C photo after replay ended (closed phase)")
	expect(not flag(vw(rec2,C,REPLAY_END+20.0),"photo"),"no second photo offer")

func section_two_actors()->void:
	var rec:=new_rec()
	var gs:Array=Fair.guests_for(1)
	passes(rec,A,"exchange",OPEN,String(gs[0])+":shell","A exchanges")
	expect(flag(vw(rec,B,OPEN),"can_exchange"),"B can still exchange after A")
	passes(rec,B,"exchange",OPEN+1.0,String(gs[1])+":knot","B exchanges own choice")
	var va:=vw(rec,A,SHOW)
	var vb:=vw(rec,B,SHOW)
	expect(txt(va["exchange"],"guest")==gs[0] and txt(vb["exchange"],"guest")==gs[1],"each picked own guest")
	expect(txt(va["exchange"],"style")=="shell" and txt(vb["exchange"],"style")=="knot","each picked own style")
	passes(rec,A,"show",SHOW,"","A shows")
	expect(flag(vw(rec,A,SHOW),"shown") and not flag(vw(rec,B,SHOW),"shown"),"show is personal")
	expect(not flag(vw(rec,B,SHOW),"photo"),"B has no photo without watching")
	fails(rec,B,"photo",SHOW,String(gs[0]),"B cannot photo on A's show")
	passes(rec,A,"photo",SHOW,String(gs[1]),"A photo")
	expect((vw(rec,B,SHOW)["collage"] as Array).is_empty(),"A's photo is not in B's collage")
	passes(rec,C,"show",SHOW,"","C watches only")
	expect((vw(rec,C,SHOW)["memento"] as Dictionary).is_empty(),"C has no memento")
	expect(txt(vw(rec,A,SHOW)["memento"],"guest")==gs[0] and txt(vw(rec,B,SHOW)["memento"],"guest")==gs[1],"mementos stay personal")
	# 同一人不能替別人行動：身分各自獨立，別人的動作不改我的進度。
	var before:=JSON.stringify(vw(rec,B,SHOW))
	passes(rec,C,"photo",SHOW,String(gs[0]),"C photo")
	expect(JSON.stringify(vw(rec,B,SHOW))==before,"C's actions leave B's view unchanged")

func section_rollover()->void:
	var rec:=new_rec()
	var y1:Array=Fair.guests_for(1)
	var y2:Array=Fair.guests_for(2)
	passes(rec,A,"exchange",OPEN,String(y1[0])+":shell","year 1 exchange")
	passes(rec,A,"show",SHOW,"","year 1 show")
	passes(rec,A,"photo",SHOW,String(y1[1]),"year 1 photo")
	passes(rec,B,"show",SHOW,"","B year 1 show")
	var v:=vw(rec,A,YEAR+10.0*DAY)
	expect(int(v["year"])==2 and (v["exchange"] as Dictionary).is_empty(),"year 2 view hides year 1 exchange")
	expect(not flag(v,"shown") and not flag(v,"photo"),"year 2 progress is fresh")
	expect(txt(v["memento"],"guest")==y1[0] and (v["collage"] as Array).size()==1,"memento and collage persist")
	expect(v["guests"]==y2 and y2!=y1,"year 2 guests rotate")
	# 去年的人在新年遊戲日之前不能動作；舊時間不能改寫新年紀錄。
	fails(rec,A,"exchange",YEAR+10.0*DAY,String(y2[0])+":shell","year 2 before festival")
	passes(rec,A,"exchange",YEAR+OPEN,String(y2[1])+":wave","year 2 exchange")
	expect(int(rec["year"])==2,"record rolled to year 2")
	fails(rec,A,"exchange",YEAR+OPEN+1.0,String(y2[0])+":shell","one exchange in year 2")
	var absent2:String=""
	for id in Fair.GUEST_POOL:
		if not (id in y2):
			absent2=id
	var rec2:=rec.duplicate(true)
	fails(rec2,B,"exchange",YEAR+OPEN,absent2+":shell","year 1 guest not offered in year 2")
	v=vw(rec,A,YEAR+OPEN)
	expect(txt(v["memento"],"guest")==y1[0] and txt(v["memento"],"style")=="shell","memento stays the first ever one")
	expect(txt(v["exchange"],"guest")==y2[1],"year 2 receipt is separate")
	passes(rec,A,"show",YEAR+SHOW,"","year 2 show")
	passes(rec,A,"photo",YEAR+SHOW,String(y2[0]),"year 2 photo is allowed once per year")
	expect((vw(rec,A,YEAR+SHOW)["collage"] as Array).size()==2,"collage grows to two years")
	# B 只在第一年看過演出，第二年重新開始。
	expect(not flag(vw(rec,B,YEAR+SHOW),"shown"),"B year 1 show does not carry over")
	fails(rec,B,"photo",YEAR+SHOW,String(y2[0]),"B photo without year 2 show")
	fails(rec,A,"show",SHOW,"","stale clock on newer record")
	fails(rec,A,"exchange",OPEN,String(y1[0])+":shell","stale clock exchange on newer record")
	# 補玩期的紀錄屬於同一年；年底不會被當成下一年。
	var rr:=new_rec()
	passes(rr,A,"show",REPLAY,"","replay creates year 1 record")
	expect(int(rr["year"])==1,"replay belongs to its own year")
	expect(not flag(vw(rr,A,YEAR),"shown"),"new year starts clean")

func section_json()->void:
	var rec:=new_rec()
	var gs:Array=Fair.guests_for(1)
	passes(rec,A,"exchange",OPEN,String(gs[0])+":grain","exchange")
	passes(rec,A,"show",SHOW,"","show")
	passes(rec,A,"photo",SHOW,String(gs[1]),"photo")
	passes(rec,B,"show",SHOW,"","B show")
	var rl:=reload(rec)
	expect(bool(Fair.valid(rl)),"reloaded valid")
	expect(typeof(rl.get("year"))==TYPE_FLOAT,"reload turns year into float")
	expect(JSON.stringify(vw(rec,A,SHOW))==JSON.stringify(vw(rl,A,SHOW)),"view equal after reload")
	expect(typeof(vw(rl,A,SHOW)["memento"]["year"])==TYPE_INT,"view years are ints after reload")
	fails(rl,A,"exchange",SHOW,String(gs[0])+":shell","no duplicate exchange after reload")
	fails(rl,A,"photo",SHOW,String(gs[0]),"no duplicate photo after reload")
	passes(rl,B,"photo",SHOW,String(gs[0]),"B photo after reload")
	var old:=reload(rl)
	passes(old,A,"exchange",YEAR+OPEN,String(Fair.guests_for(2)[0])+":shell","old-year save works in year 2")
	expect(int(old["year"])==2 and (vw(old,A,YEAR+OPEN)["collage"] as Array).size()==1,"old save keeps collage")
	var empty:Dictionary={}
	expect(bool(Fair.valid(empty)),"empty save valid")
	var ve:=vw(empty,A,OPEN)
	expect(not flag(ve,"shown") and (ve["memento"] as Dictionary).is_empty(),"empty save view defaults")

func check_bad(r:Dictionary,name:String)->void:
	expect(not bool(Fair.valid(r)),name+" invalid")
	var v:=vw(r,A,OPEN)
	for k in Fair.VIEW_KEYS:
		expect(v.has(k),name+" view still has "+k)
	expect(not flag(v,"shown") and (v["memento"] as Dictionary).is_empty(),name+" view defaults")
	fails(r,A,"exchange",OPEN,String(Fair.guests_for(1)[0])+":shell",name+" exchange")
	fails(r,B,"show",SHOW,"",name+" show")

func section_malformed()->void:
	for raw in [null,[],"x",5,1.5]:
		expect(not bool(Fair.valid(raw)),"non-dictionary %s invalid"%str(raw))
	var base:=new_rec()
	var gs:Array=Fair.guests_for(1)
	passes(base,A,"exchange",OPEN,String(gs[0])+":shell","base exchange")
	passes(base,A,"show",SHOW,"","base show")
	passes(base,A,"photo",SHOW,String(gs[1]),"base photo")
	var keys:Array=base.keys()
	keys.sort()
	expect(keys==["memories","players","year"],"record keys")
	var r:Dictionary
	r=base.duplicate(true); r["extra"]=1; check_bad(r,"extra key")
	r=base.duplicate(true); r.erase("memories"); check_bad(r,"missing memories")
	r=base.duplicate(true); r["year"]=0; check_bad(r,"year 0")
	r=base.duplicate(true); r["year"]=1.5; check_bad(r,"fractional year")
	r=base.duplicate(true); r["year"]=NAN; check_bad(r,"NaN year")
	r=base.duplicate(true); r["year"]="1"; check_bad(r,"string year")
	r=base.duplicate(true); r["players"]=[]; check_bad(r,"players array")
	r=base.duplicate(true); r["memories"]=[]; check_bad(r,"memories array")
	r=base.duplicate(true); (r["players"][A] as Dictionary)["extra"]=true; check_bad(r,"state extra key")
	r=base.duplicate(true); (r["players"][A] as Dictionary).erase("shown"); check_bad(r,"state missing key")
	r=base.duplicate(true); (r["players"][A] as Dictionary)["shown"]=1; check_bad(r,"int flag")
	r=base.duplicate(true); (r["players"][A] as Dictionary)["shown"]=false; check_bad(r,"photo without show")
	r=base.duplicate(true); (r["players"][A] as Dictionary)["exchange"]="x"; check_bad(r,"string exchange")
	r=base.duplicate(true); (r["players"][A]["exchange"] as Dictionary)["guest"]="grandma"; check_bad(r,"unknown guest")
	r=base.duplicate(true); (r["players"][A]["exchange"] as Dictionary)["style"]="gold"; check_bad(r,"unknown style")
	r=base.duplicate(true); (r["players"][A]["exchange"] as Dictionary)["topic"]=99; check_bad(r,"topic out of range")
	r=base.duplicate(true); (r["players"][A]["exchange"] as Dictionary)["year"]=2; check_bad(r,"exchange from another year")
	r=base.duplicate(true); (r["memories"][A]["memento"] as Dictionary).clear(); check_bad(r,"exchange without memento")
	r=base.duplicate(true); (r["memories"][A] as Dictionary)["collage"]=[]; check_bad(r,"photo without collage entry")
	r=base.duplicate(true); (r["memories"][A] as Dictionary)["extra"]=1; check_bad(r,"memory extra key")
	r=base.duplicate(true); (r["memories"][A]["collage"] as Array).append({"year":1,"guest":"milu"}); check_bad(r,"duplicate collage year")
	r=base.duplicate(true); (r["memories"][A]["collage"] as Array).append({"year":5,"guest":"nobody"}); check_bad(r,"unknown collage guest")
	r=base.duplicate(true); r["players"][" "+B]=(r["players"][A] as Dictionary).duplicate(true); check_bad(r,"padded actor key")
	r=base.duplicate(true); r["players"][B]="ok"; check_bad(r,"state string")

func section_identity_and_source()->void:
	var rec:=new_rec()
	var g:String=String(Fair.guests_for(1)[0])
	passes(rec,A,"show",SHOW,"","A show")
	for bad in [""," "+B,B+" ","a\nb","x\u0001",B.repeat(20)]:
		fails(rec,bad,"show",SHOW,"","bad actor show")
		fails(rec,bad,"exchange",OPEN,g+":shell","bad actor exchange")
	passes(rec,"玩家甲-01","exchange",OPEN,g+":star","unicode actor ok")
	passes(rec,B,"exchange",OPEN,g+":shell","B exchange")
	passes(rec,C,"show",SHOW,"","C show")
	for t in [OPEN-1.0,OPEN,SHOW,CLOSE,REPLAY,YEAR+OPEN]:
		for id in IDS+["玩家甲-01",""," "]:
			var v:=vw(rec,id,t)
			var ks:Array=v.keys()
			ks.sort()
			var want:Array=Fair.VIEW_KEYS.duplicate()
			want.sort()
			expect(ks==want,"view has exactly contract keys")
			expect(typeof(v["phase"])==TYPE_STRING and typeof(v["year"])==TYPE_INT,"phase string, year int")
			expect(typeof(v["guests"])==TYPE_ARRAY and (v["guests"] as Array).size()>=2,"at least two guests")
			expect(typeof(v["styles"])==TYPE_ARRAY and (v["styles"] as Array)==Fair.STYLES,"styles listed")
			expect(typeof(v["can_show"])==TYPE_BOOL and typeof(v["photo"])==TYPE_BOOL and typeof(v["can_exchange"])==TYPE_BOOL,"bool fields")
			var js:=JSON.stringify(v)
			var vs:=var_to_str(v)
			for other in IDS+["玩家甲-01"]:
				expect(js.find(other)==-1 and vs.find(other)==-1,"view hides identities")
	for res in [act(rec,A,"exchange",OPEN,g+":wave"),act(rec,B,"photo",OPEN,g),act(rec,C,"exchange",OPEN,g+":knot")]:
		var js:=JSON.stringify(res)
		for id in IDS:
			expect(js.find(id)==-1,"apply result hides ids")
	var src:String=FileAccess.get_file_as_string("res://scripts/wangan_chime_fair.gd")
	expect(src!="","source readable")
	for bad in ["http","Users","password","secret",".tw","OS.","Time.","randi","randf","FileAccess","inventory"]:
		expect(src.find(bad)==-1,"source has no '"+bad+"'")
	for id in IDS:
		expect(src.find(id)==-1,"source has no test id")
