extends SceneTree
## Rule tests for res://scripts/moon_supper.gd（中秋・柚香月宴），只透過公開介面：
## constants, fresh, valid, calendar, apply, view.
const Moon=preload("res://scripts/moon_supper.gd")
const Weather=preload("res://scripts/weather.gd")
const DAY:=1440.0
const YEAR:=56.0*1440.0
const INVITE:=34.0*DAY+600.0
const OPEN:=35.0*DAY+600.0
const OPEN_END:=38.0*DAY-0.001
const REPLAY:=38.0*DAY+600.0
const IDS:=["guest-alpha-q7k2","guest-beta-m4x9","guest-gamma-z1p8","guest-delta-c6w3","guest-eps-n5v0"]
const A:="guest-alpha-q7k2"
const B:="guest-beta-m4x9"
const C:="guest-gamma-z1p8"
const D:="guest-delta-c6w3"
const E:="guest-eps-n5v0"
const VIEW_KEYS:=["calendar","joined","picked","plated","guest","viewing","finished","earned","claimed","table_count","oven"]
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
	section_solo()
	section_view_only_then_prep()
	section_skip()
	section_duplicates()
	section_coop()
	section_transition()
	section_rollover()
	section_json_and_old_saves()
	section_malformed()
	section_identity_and_privacy()
	print("MOON_SUPPER_TESTS checks=%d failures=%d"%[checks,failures])
	quit(int(failures>0 or checks==0))

# ---------- helpers ----------

func act(rec:Dictionary,id:String,kind:String,t:float,arg:String="")->Dictionary:
	var r:Variant=Moon.apply(rec,id,kind,t,arg)
	var out:Dictionary={}
	if typeof(r)==TYPE_DICTIONARY:
		out=r
	expect(typeof(r)==TYPE_DICTIONARY,"apply returns Dictionary for "+kind)
	expect(typeof(out.get("ok",null))==TYPE_BOOL,"apply has bool ok for "+kind)
	expect(typeof(out.get("reward",null))==TYPE_BOOL,"apply has bool reward for "+kind)
	var m:Variant=out.get("message",null)
	expect(typeof(m)==TYPE_STRING and String(m)!="","apply has message for "+kind)
	return out

func okay(r:Dictionary)->bool:
	return typeof(r.get("ok",null))==TYPE_BOOL and bool(r["ok"])

func flag(d:Dictionary,key:String)->bool:
	var v:Variant=d.get(key,null)
	return typeof(v)==TYPE_BOOL and bool(v)

func num(d:Dictionary,key:String)->int:
	var v:Variant=d.get(key,null)
	if typeof(v)==TYPE_INT or typeof(v)==TYPE_FLOAT:
		return int(v)
	return -999

func txt(d:Dictionary,key:String)->String:
	var v:Variant=d.get(key,null)
	if typeof(v)==TYPE_STRING:
		return String(v)
	return "<missing>"

func fails(rec:Dictionary,id:String,kind:String,t:float,arg:String,msg:String)->Dictionary:
	var before:PackedByteArray=var_to_bytes(rec)
	var r:Dictionary=act(rec,id,kind,t,arg)
	expect(not okay(r),msg+" fails")
	expect(not flag(r,"reward"),msg+" gives no reward")
	expect(var_to_bytes(rec)==before,msg+" leaves record unchanged")
	return r

func passes(rec:Dictionary,id:String,kind:String,t:float,arg:String,msg:String)->Dictionary:
	var r:Dictionary=act(rec,id,kind,t,arg)
	expect(okay(r),msg+" ok")
	expect(bool(Moon.valid(rec)),msg+" keeps record valid")
	return r

func vw(rec:Dictionary,id:String,t:float)->Dictionary:
	var v:Variant=Moon.view(rec,id,t)
	if typeof(v)==TYPE_DICTIONARY:
		return v
	expect(false,"view returns Dictionary")
	return {}

func cal(t:float)->Dictionary:
	var c:Variant=Moon.calendar(t)
	if typeof(c)==TYPE_DICTIONARY:
		return c
	return {}

func new_rec()->Dictionary:
	var f:Variant=Moon.fresh()
	if typeof(f)==TYPE_DICTIONARY:
		return f
	return {}

func reload(rec:Dictionary)->Dictionary:
	var p:Variant=JSON.parse_string(JSON.stringify(rec))
	expect(typeof(p)==TYPE_DICTIONARY,"JSON round trip parses")
	if typeof(p)==TYPE_DICTIONARY:
		return p
	return {}

## join → pick → plate → gift(guest)
func prep(rec:Dictionary,id:String,t:float,guest:String="xiaoli")->void:
	passes(rec,id,"join",t,"","prep join")
	passes(rec,id,"pick",t,"yellow","prep pick")
	passes(rec,id,"plate",t,"","prep plate")
	passes(rec,id,"gift",t,guest,"prep gift")

func earned_record()->Dictionary:
	var rec:=new_rec()
	prep(rec,A,OPEN)
	passes(rec,A,"finish",OPEN,"","earned_record finish")
	return rec

# ---------- sections ----------

func section_constants()->void:
	var cm:Dictionary=(Moon as Script).get_script_constant_map()
	expect(String(cm.get("KEY",""))=="moon_supper","KEY")
	expect(String(cm.get("VIEW_KEY",""))=="own_moon_supper","VIEW_KEY")
	expect(String(cm.get("ACTION",""))=="moon_supper","ACTION")
	expect(String(cm.get("KEEPSAKE",""))=="pomelo_platter","KEEPSAKE")
	expect(String(cm.get("KEEPSAKE_NAME",""))=="文旦果盤","KEEPSAKE_NAME")
	expect(cm.get("GUESTS",{})=={"xiaoli":"小栗","milu":"米露","aru":"阿榆"},"GUESTS")
	expect(cm.get("ACTIONS",[])==["join","pick","plate","gift","view","finish","claim","bake","serve_cakes"],"ACTIONS")
	var picks:Dictionary=cm.get("PICKS",{})
	var pk:Array=picks.keys()
	pk.sort()
	expect(pk==["gold","green","yellow"],"three pick options")
	expect(String(picks.get("yellow",""))=="黃綠、拿起來沉甸甸","yellow clue text")
	expect(String(picks.get("green",""))!=String(picks.get("gold","")) and String(picks.get("green",""))!=String(picks.get("yellow","")),"clues distinct")
	expect(int(cm.get("YEAR_DAYS",0))==Weather.DAYS_PER_SEASON*4,"YEAR_DAYS matches Weather")
	var f:Variant=Moon.fresh()
	expect(typeof(f)==TYPE_DICTIONARY and (f as Dictionary).is_empty(),"fresh empty")
	expect(bool(Moon.valid(new_rec())),"fresh valid")

func section_calendar()->void:
	expect(Weather.season_on_day(34.0)=="autumn" and Weather.season_on_day(27.0)=="summer","day 34 is autumn, 27 summer")
	var cases:=[
		[0.0,"upcoming",1],
		[34.0*DAY-0.001,"upcoming",1],
		[34.0*DAY,"invite",1],
		[35.0*DAY-0.001,"invite",1],
		[35.0*DAY,"open",1],
		[OPEN_END,"open",1],
		[38.0*DAY,"replay",1],
		[YEAR-0.001,"replay",1],
		[YEAR,"upcoming",2],
		[YEAR+34.0*DAY,"invite",2],
		[YEAR+OPEN,"open",2],
		[YEAR+REPLAY,"replay",2],
		[-50.0,"upcoming",1],
		[NAN,"upcoming",1],
	]
	for cs in cases:
		var c:=cal(cs[0])
		expect(txt(c,"phase")==cs[1],"phase at %s is %s"%[str(cs[0]),cs[1]])
		expect(num(c,"year")==cs[2],"year at %s"%str(cs[0]))
	var rec:=new_rec()
	for kind in ["join","pick","plate","gift","view","finish"]:
		var arg:="yellow" if kind=="pick" else ("milu" if kind=="gift" else "")
		fails(rec,A,kind,10.0*DAY,arg,"upcoming "+kind)
		fails(rec,A,kind,INVITE,arg,"invite "+kind)
	expect(rec.is_empty(),"nothing written before open")
	var v:=vw(rec,A,INVITE)
	expect(txt(v.get("calendar",{}),"phase")=="invite","view calendar invite")

func section_solo()->void:
	var rec:=new_rec()
	fails(rec,A,"pick",OPEN,"yellow","pick before join")
	var r:=passes(rec,A,"join",OPEN,"","solo join")
	expect(not flag(r,"rejoined"),"first join not rejoined")
	var v:=vw(rec,A,OPEN)
	expect(flag(v,"joined") and not flag(v,"picked"),"joined in view")
	r=fails(rec,A,"pick",OPEN,"green","wrong green")
	expect(r.get("correct",null)==false,"green marked incorrect")
	expect(txt(r,"message").find("黃綠、拿起來沉甸甸")!=-1,"wrong pick shows correct clue")
	fails(rec,A,"pick",OPEN,"gold","wrong gold")
	fails(rec,A,"pick",OPEN,"Yellow","bad case pick")
	fails(rec,A,"pick",OPEN,"","empty pick")
	fails(rec,A,"plate",OPEN,"","plate before pick")
	r=passes(rec,A,"pick",OPEN,"yellow","retry yellow")
	expect(r.get("correct",null)==true,"yellow correct")
	fails(rec,A,"gift",OPEN,"xiaoli","gift before plate")
	r=passes(rec,A,"plate",OPEN,"","plate")
	expect(num(r,"table_count")==1,"plate result table count 1")
	fails(rec,A,"gift",OPEN,"","gift without guest")
	fails(rec,A,"gift",OPEN,"grandma","gift unknown resident")
	r=passes(rec,A,"gift",OPEN,"milu","gift milu")
	expect(txt(r,"guest")=="milu" and txt(r,"message").find("米露")!=-1,"gift names guest")
	fails(rec,A,"claim",OPEN,"","claim before finish")
	passes(rec,A,"view",OPEN,"","view")
	v=vw(rec,A,OPEN)
	expect(flag(v,"viewing") and not flag(v,"finished"),"viewing in view")
	fails(rec,A,"claim",OPEN,"","claim while viewing")
	r=passes(rec,A,"finish",OPEN,"","finish")
	expect(not flag(r,"skipped") and flag(r,"earned_now"),"finish earns")
	v=vw(rec,A,OPEN)
	expect(not flag(v,"viewing") and flag(v,"finished") and flag(v,"earned") and not flag(v,"claimed"),"earned in view")
	expect(txt(v,"guest")=="milu" and flag(v,"plated") and flag(v,"picked"),"guest milu in view")
	fails(rec,A,"claim",OPEN,"x","claim with arg")
	r=passes(rec,A,"claim",OPEN,"","claim")
	expect(flag(r,"reward") and txt(r,"keepsake")=="pomelo_platter","first claim rewards")
	v=vw(rec,A,OPEN)
	expect(flag(v,"claimed") and flag(v,"earned"),"claimed in view")
	fails(rec,A,"claim",OPEN+1.0,"","second claim")
	fails(rec,A,"claim",REPLAY,"","claim in replay after claimed")
	# 領取後仍可重看與改送，不會再發獎。
	r=passes(rec,A,"view",OPEN+2.0,"","rewatch after claim")
	expect(txt(r,"message").find("再看")!=-1,"rewatch message")
	r=passes(rec,A,"finish",OPEN+3.0,"","finish rewatch")
	expect(not flag(r,"earned_now"),"rewatch does not re-earn")
	r=passes(rec,A,"gift",OPEN+4.0,"aru","resend to aru")
	expect(not flag(r,"reward") and not flag(r,"earned_now"),"resend no reward")
	expect(txt(vw(rec,A,OPEN+4.0),"guest")=="aru","guest changed")
	fails(rec,A,"claim",OPEN+5.0,"","claim after resend")

func section_view_only_then_prep()->void:
	var rec:=new_rec()
	passes(rec,B,"view",OPEN,"","view without joining")
	var v:=vw(rec,B,OPEN)
	expect(flag(v,"viewing") and not flag(v,"joined"),"viewing without join")
	passes(rec,B,"finish",OPEN,"","finish view-only")
	v=vw(rec,B,OPEN)
	expect(flag(v,"finished") and not flag(v,"earned"),"view-only not earned")
	fails(rec,B,"claim",OPEN,"","view-only claim")
	expect(num(vw(rec,C,OPEN),"table_count")==0,"view-only does not set table")
	passes(rec,B,"join",OPEN+10.0,"","join after seeing")
	passes(rec,B,"pick",OPEN+10.0,"yellow","pick after seeing")
	passes(rec,B,"plate",OPEN+10.0,"","plate after seeing")
	var r:=passes(rec,B,"gift",OPEN+10.0,"aru","gift after seeing")
	expect(flag(r,"earned_now") and txt(r,"message").find("文旦果盤")!=-1,"gift after finish earns")
	r=passes(rec,B,"claim",OPEN+11.0,"","claim after late prep")
	expect(flag(r,"reward"),"late prep reward")

func section_skip()->void:
	var rec:=new_rec()
	var r:=passes(rec,C,"finish",OPEN,"","skip directly")
	expect(flag(r,"skipped"),"skip flagged")
	fails(rec,C,"finish",OPEN,"","finish twice")
	prep(rec,C,OPEN+1.0,"xiaoli")
	expect(flag(vw(rec,C,OPEN+1.0),"earned"),"skip then prep earns")
	r=passes(rec,C,"claim",OPEN+2.0,"","claim after skip")
	expect(flag(r,"reward"),"skip reward")

func section_duplicates()->void:
	var rec:=new_rec()
	passes(rec,A,"join",OPEN,"","join")
	var before:=var_to_bytes(rec)
	var r:=passes(rec,A,"join",OPEN+1.0,"","join again")
	expect(flag(r,"rejoined"),"rejoin flagged")
	expect(var_to_bytes(rec)==before,"rejoin byte identical")
	fails(rec,A,"join",OPEN,"now","join with arg")
	passes(rec,A,"pick",OPEN,"yellow","pick")
	fails(rec,A,"pick",OPEN,"yellow","pick twice")
	passes(rec,A,"plate",OPEN,"","plate")
	fails(rec,A,"plate",OPEN,"","plate twice")
	fails(rec,A,"plate",OPEN,"x","plate with arg")
	passes(rec,A,"gift",OPEN,"xiaoli","gift")
	fails(rec,A,"gift",OPEN,"xiaoli","gift same guest")
	passes(rec,A,"view",OPEN,"","view")
	before=var_to_bytes(rec)
	passes(rec,A,"view",OPEN,"","view again")
	expect(var_to_bytes(rec)==before,"view again byte identical")
	fails(rec,A,"view",OPEN,"moon","view with arg")
	fails(rec,A,"finish",OPEN,"x","finish with arg")
	fails(rec,A,"dance",OPEN,"","unknown action")
	fails(rec,A,"",OPEN,"","empty action")
	var earned:Array=rec.get("earned",[])
	expect(earned.is_empty(),"not earned before finish")
	passes(rec,A,"finish",OPEN,"","finish")
	earned=rec.get("earned",[])
	expect(earned.size()==1,"earned once")
	passes(rec,A,"gift",OPEN,"milu","resend before claim")
	earned=rec.get("earned",[])
	expect(earned.size()==1,"resend does not duplicate earned")
	expect((rec.get("table",[]) as Array).size()==1,"table has one entry")

func section_coop()->void:
	var rec:=new_rec()
	expect(num(vw(rec,E,OPEN),"table_count")==0,"empty table")
	prep(rec,A,OPEN,"xiaoli")
	prep(rec,B,OPEN+1.0,"milu")
	expect(num(vw(rec,E,OPEN+2.0),"table_count")==2,"outsider sees 2 at table")
	expect(num(vw(rec,"",OPEN+2.0),"table_count")==2,"anonymous view sees count")
	var va:=vw(rec,A,OPEN+2.0)
	var vb:=vw(rec,B,OPEN+2.0)
	expect(txt(va,"guest")=="xiaoli" and txt(vb,"guest")=="milu","each chose own guest")
	passes(rec,A,"finish",OPEN+3.0,"","A skip")
	expect(flag(vw(rec,A,OPEN+3.0),"earned") and not flag(vw(rec,B,OPEN+3.0),"earned"),"earned is personal")
	expect(not flag(vw(rec,B,OPEN+3.0),"finished"),"B unaffected by A finish")
	# 同一人重複不會灌水；只看戲的人不算。
	passes(rec,C,"view",OPEN+4.0,"","C watches")
	expect(num(vw(rec,E,OPEN+4.0),"table_count")==2,"watcher not counted")
	# 補辦的人只動個人進度。
	prep(rec,D,REPLAY,"aru")
	expect(flag(vw(rec,D,REPLAY),"plated"),"replay D plated")
	expect((rec.get("table",[]) as Array).size()==2,"replay plate not added to shared table")
	expect(num(vw(rec,E,REPLAY),"table_count")==0,"table count hidden in replay")
	expect(num(vw(rec,E,YEAR+OPEN),"table_count")==0,"stale table not shown next year")

func section_transition()->void:
	var rec:=new_rec()
	prep(rec,A,OPEN_END-5.0,"aru")
	passes(rec,A,"view",OPEN_END,"","view at last open moment")
	var r:=passes(rec,A,"finish",REPLAY,"","finish after open ended")
	expect(flag(r,"earned_now"),"finish across transition earns")
	# 正場擺盤、補辦期收尾送禮
	passes(rec,B,"join",OPEN,"","B join open")
	passes(rec,B,"pick",OPEN,"yellow","B pick open")
	passes(rec,B,"view",OPEN_END,"","B view open")
	passes(rec,B,"plate",REPLAY,"","B plate replay")
	expect((rec.get("table",[]) as Array).size()==1,"B replay plate not shared")
	passes(rec,B,"finish",REPLAY,"","B finish replay")
	r=passes(rec,B,"gift",REPLAY,"xiaoli","B gift replay")
	expect(flag(r,"earned_now"),"B earns in replay")
	# 補辦只開到年底
	fails(new_rec(),C,"join",YEAR+1.0,"","join after new year before festival")

func section_rollover()->void:
	var rec:=earned_record()
	prep(rec,B,OPEN,"milu")
	passes(rec,C,"join",OPEN,"","C joins")
	passes(rec,C,"view",OPEN,"","C viewing")
	var y2:=YEAR+5.0*DAY
	var va:=vw(rec,A,y2)
	expect(flag(va,"earned") and not flag(va,"claimed"),"missed earned kept into year 2")
	expect(not flag(va,"joined") and not flag(va,"finished") and txt(va,"guest")=="","year 1 progress hidden in year 2")
	expect(not flag(vw(rec,C,y2),"viewing"),"stale viewing not shown")
	fails(rec,B,"finish",y2,"","B cannot finish in year 2 upcoming")
	var r:=passes(rec,A,"claim",y2,"","claim missed keepsake in year 2")
	expect(flag(r,"reward"),"year 2 claim rewards")
	expect(num(rec,"year")==1,"claim does not roll year")
	r=passes(rec,B,"join",YEAR+OPEN,"","B joins year 2")
	expect(not flag(r,"rejoined"),"year 2 join is fresh")
	expect(num(rec,"year")==2,"record rolled to year 2")
	var vb:=vw(rec,B,YEAR+OPEN)
	expect(flag(vb,"joined") and not flag(vb,"plated") and txt(vb,"guest")=="","B year 2 fresh progress")
	expect(num(vw(rec,E,YEAR+OPEN),"table_count")==0,"year 2 table starts empty")
	expect(flag(vw(rec,A,YEAR+OPEN),"claimed"),"claimed persists")
	prep(rec,A,YEAR+OPEN,"xiaoli")
	r=passes(rec,A,"finish",YEAR+OPEN,"","A year 2 finish")
	expect(not flag(r,"earned_now"),"no re-earn after claim")
	fails(rec,A,"claim",YEAR+OPEN,"","no second lifetime claim")
	expect(num(vw(rec,E,YEAR+OPEN),"table_count")==1,"year 2 table counts only year 2 platers")
	# B 第一年已送但未收尾：第二年要重新完成
	expect(not flag(vw(rec,B,YEAR+OPEN),"earned"),"B partial year 1 not earned")
	# 未來年份的紀錄不可被舊時間改寫
	fails(rec,D,"join",OPEN,"","stale clock on newer record")

func section_json_and_old_saves()->void:
	var rec:=earned_record()
	prep(rec,B,OPEN,"aru")
	passes(rec,B,"view",OPEN,"","B viewing before save")
	var rl:=reload(rec)
	expect(bool(Moon.valid(rl)),"reloaded valid")
	expect(typeof(rl.get("year"))==TYPE_FLOAT,"reload turns year into float")
	var v1:=vw(rec,B,OPEN)
	var v2:=vw(rl,B,OPEN)
	expect(JSON.stringify(v1)==JSON.stringify(v2),"view equal after reload")
	expect(flag(v2,"viewing") and txt(v2,"guest")=="aru","viewing survives reload")
	expect(num(v2,"table_count")==2,"table count after reload")
	var before:=var_to_bytes(rl)
	passes(rl,B,"join",OPEN,"","rejoin after reload")
	expect(var_to_bytes(rl)==before,"rejoin after reload byte identical")
	var r:=passes(rl,B,"finish",OPEN,"","finish after reload")
	expect(flag(r,"earned_now"),"earn after reload")
	r=passes(rl,A,"claim",OPEN,"","claim after reload")
	expect(flag(r,"reward"),"reload claim reward")
	var rl2:=reload(rl)
	fails(rl2,A,"claim",OPEN,"","second claim after reload")
	# 舊存檔：上一年的紀錄重載後在新年使用
	var old:=reload(rl2)
	r=passes(old,C,"join",YEAR+OPEN,"","join on old-year save")
	expect(num(old,"year")==2,"old save rolled")
	expect(flag(vw(old,B,YEAR+OPEN),"earned"),"old save keeps earned")
	r=passes(old,B,"claim",YEAR+OPEN,"","claim from old save")
	expect(flag(r,"reward"),"old save claim reward")
	# 沒有任何月宴資料的舊存檔（空字典）
	var empty:Dictionary={}
	expect(bool(Moon.valid(empty)),"empty save valid")
	fails(empty,A,"claim",OPEN,"","claim on empty save")
	var ve:=vw(empty,A,OPEN)
	expect(not flag(ve,"joined") and num(ve,"table_count")==0,"empty save view defaults")

func check_bad(r:Dictionary,name:String)->void:
	expect(not bool(Moon.valid(r)),name+" invalid")
	var v:=vw(r,A,OPEN)
	for k in VIEW_KEYS:
		expect(v.has(k),name+" view still has "+k)
	expect(not flag(v,"joined") and not flag(v,"earned") and not flag(v,"claimed") and num(v,"table_count")==0,name+" view defaults")
	fails(r,A,"join",OPEN,"",name+" join")
	fails(r,B,"view",OPEN,"",name+" view action")
	fails(r,A,"claim",OPEN,"",name+" claim")

func section_malformed()->void:
	for raw in [null,[],"x",5,1.5]:
		expect(not bool(Moon.valid(raw)),"non-dictionary %s invalid"%str(raw))
	var base:=earned_record()
	prep(base,B,OPEN,"milu")
	expect(bool(Moon.valid(base)),"base valid")
	var keys:Array=base.keys()
	keys.sort()
	expect(keys==["claimed","earned","players","table","year"],"record keys")
	var r:Dictionary
	r=base.duplicate(true); r.erase("table"); check_bad(r,"missing table")
	r=base.duplicate(true); r["extra"]=1; check_bad(r,"extra key")
	r=base.duplicate(true); r["year"]=0; check_bad(r,"year 0")
	r=base.duplicate(true); r["year"]=1.5; check_bad(r,"fractional year")
	r=base.duplicate(true); r["year"]=NAN; check_bad(r,"NaN year")
	r=base.duplicate(true); r["year"]="1"; check_bad(r,"string year")
	r=base.duplicate(true); r["players"]=[]; check_bad(r,"players array")
	r=base.duplicate(true); r["table"]={}; check_bad(r,"table dict")
	r=base.duplicate(true); r["table"]=[B,B]; check_bad(r,"duplicate table")
	r=base.duplicate(true); r["table"]=[C]; check_bad(r,"table entry without player")
	r=base.duplicate(true); r["earned"]=[A,A]; check_bad(r,"duplicate earned")
	r=base.duplicate(true); r["claimed"]=[A]; check_bad(r,"earned and claimed overlap")
	r=base.duplicate(true); r["earned"]=[]; check_bad(r,"finished gift without earned")
	r=base.duplicate(true); r["claimed"]=[7]; check_bad(r,"non-string claimed")
	r=base.duplicate(true); r["earned"]=[A,""]; check_bad(r,"empty id in earned")
	r=base.duplicate(true); (r["players"] as Dictionary)[" "+C]=(r["players"][B] as Dictionary).duplicate(); check_bad(r,"padded actor key")
	r=base.duplicate(true); (r["players"][B] as Dictionary).erase("viewing"); check_bad(r,"state missing key")
	r=base.duplicate(true); (r["players"][B] as Dictionary)["extra"]=true; check_bad(r,"state extra key")
	r=base.duplicate(true); (r["players"][B] as Dictionary)["guest"]="grandma"; check_bad(r,"unknown guest")
	r=base.duplicate(true); (r["players"][B] as Dictionary)["guest"]=3; check_bad(r,"non-string guest")
	r=base.duplicate(true); (r["players"][B] as Dictionary)["joined"]=1; check_bad(r,"int flag")
	r=base.duplicate(true); (r["players"][B] as Dictionary)["picked"]=false; check_bad(r,"plated without picked")
	r=base.duplicate(true); (r["players"][B] as Dictionary)["joined"]=false; check_bad(r,"picked without joined")
	r=base.duplicate(true); (r["players"][B] as Dictionary)["plated"]=false; check_bad(r,"guest without plate")
	r=base.duplicate(true); r["players"][B]="ok"; check_bad(r,"state string")

func section_identity_and_privacy()->void:
	var rec:=new_rec()
	passes(rec,A,"join",OPEN,"","A join")
	for bad in [""," "+B,B+" ","a\nb","x\u0001",B.repeat(20)]:
		fails(rec,bad,"join",OPEN,"","bad actor join")
		fails(rec,bad,"view",OPEN,"","bad actor view")
		fails(rec,bad,"claim",OPEN,"","bad actor claim")
	var unicode_id:="玩家甲-01"
	passes(rec,unicode_id,"join",OPEN,"","unicode actor ok")
	for i in range(1,IDS.size()):
		prep(rec,IDS[i],OPEN+float(i),"milu")
	passes(rec,A,"pick",OPEN,"yellow","A pick")
	passes(rec,A,"plate",OPEN,"","A plate")
	passes(rec,A,"gift",OPEN,"aru","A gift")
	passes(rec,B,"finish",OPEN,"","B finish")
	passes(rec,B,"claim",OPEN,"","B claim")
	passes(rec,C,"view",OPEN,"","C view")
	var results:Array=[]
	results.append(act(rec,D,"finish",OPEN,""))
	results.append(act(rec,E,"gift",OPEN,"xiaoli"))
	results.append(act(rec,E,"finish",OPEN,""))
	results.append(act(rec,E,"claim",OPEN,""))
	results.append(act(rec,A,"plate",OPEN,""))
	for res in results:
		var js:=JSON.stringify(res)
		for id in IDS:
			expect(js.find(id)==-1,"apply result hides ids")
	for t in [INVITE,OPEN+20.0,REPLAY,YEAR+OPEN]:
		for id in IDS+[unicode_id,""]:
			var v:=vw(rec,id,t)
			var ks:Array=v.keys()
			ks.sort()
			var want:Array=VIEW_KEYS.duplicate()
			want.sort()
			expect(ks==want,"view has exactly contract keys")
			var c:Dictionary=v.get("calendar",{})
			expect(c.has("year") and txt(c,"phase") in ["upcoming","invite","open","replay"],"calendar shape")
			expect(txt(v,"guest")=="" or Moon.GUESTS.has(txt(v,"guest")),"guest is resident id or empty")
			var js:=JSON.stringify(v)
			var vs:=var_to_str(v)
			for other in IDS+[unicode_id]:
				expect(js.find(other)==-1 and vs.find(other)==-1,"view hides identities")
	expect(num(vw(rec,"",OPEN),"table_count")==5,"table count counts unique platers only")
	var src:String=FileAccess.get_file_as_string("res://scripts/moon_supper.gd")
	expect(src!="","source readable")
	for bad in ["http","Users","password","secret",".tw","OS.","Time.","randi","randf","FileAccess","inventory"]:
		expect(src.find(bad)==-1,"source has no '"+bad+"'")
	for id in IDS:
		expect(src.find(id)==-1,"source has no test id")
