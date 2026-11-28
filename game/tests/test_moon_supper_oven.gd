extends SceneTree
## Rule tests for the optional mooncake oven in res://scripts/moon_supper.gd（中秋・柚香月宴 第二階段）。
## Public interface only: constants, fresh, valid, apply, view.
## Contract: actions "bake" (arg sesame|bean) and "serve_cakes" (no arg); view.oven =
## {stage idle|baking|ready, flavor ""|sesame|bean, minutes 0..8, served >=0}; no identities anywhere.
const Moon=preload("res://scripts/moon_supper.gd")
const DAY:=1440.0
const YEAR:=56.0*1440.0
const INVITE:=34.0*DAY+600.0
const OPEN:=35.0*DAY+600.0
const OPEN_END:=38.0*DAY-0.001
const REPLAY:=38.0*DAY+600.0
const A:="oven-alpha-r3t8"
const B:="oven-beta-k9w2"
const C:="oven-gamma-p4n6"
const D:="oven-delta-h7j1"
const E:="oven-eps-x5m0"
const IDS:=[A,B,C,D,E]
const OVEN_VIEW_KEYS:=["flavor","minutes","served","stage"]
var checks:=0
var failures:=0

func expect(value:bool,message:String)->void:
	checks+=1
	if not value:
		failures+=1
		push_error("FAIL "+message)

func _init()->void:
	section_constants()
	section_gating()
	section_public_shared()
	section_flow_untouched()
	section_replay_private()
	section_rollover()
	section_json_and_legacy()
	section_malformed()
	section_clock_edges()
	print("MOON_SUPPER_OVEN_TESTS checks=%d failures=%d"%[checks,failures])
	quit(int(failures>0 or checks==0))

# ---------- helpers ----------

func act(rec:Dictionary,id:String,kind:String,t:float,arg:String="")->Dictionary:
	var r:Variant=Moon.apply(rec,id,kind,t,arg)
	var out:Dictionary={}
	if typeof(r)==TYPE_DICTIONARY:
		out=r
	expect(typeof(r)==TYPE_DICTIONARY,"apply returns Dictionary for "+kind)
	expect(typeof(out.get("ok",null))==TYPE_BOOL,"apply has bool ok for "+kind)
	if kind!="claim":
		expect(out.get("reward",null)==false,"non-claim apply never rewards for "+kind)
	var m:Variant=out.get("message",null)
	expect(typeof(m)==TYPE_STRING and String(m)!="","apply has message for "+kind)
	var js:=JSON.stringify(out)
	for other in IDS:
		expect(js.find(other)==-1,"apply result hides ids for "+kind)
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
	expect(okay(r),msg+" ok ("+txt(r,"message")+")")
	expect(bool(Moon.valid(rec)),msg+" keeps record valid")
	return r

## Own view's oven block, with shape and privacy checked every time.
func oven(rec:Dictionary,id:String,t:float)->Dictionary:
	var v:Variant=Moon.view(rec,id,t)
	if typeof(v)!=TYPE_DICTIONARY:
		expect(false,"view returns Dictionary")
		return {}
	var vd:Dictionary=v
	var js:=JSON.stringify(vd)
	var vs:=var_to_str(vd)
	for other in IDS:
		expect(js.find(other)==-1 and vs.find(other)==-1,"view hides identities")
	var o:Variant=vd.get("oven",null)
	expect(typeof(o)==TYPE_DICTIONARY,"view has oven object")
	if typeof(o)!=TYPE_DICTIONARY:
		return {}
	var od:Dictionary=o
	var ks:Array=od.keys()
	ks.sort()
	expect(ks==OVEN_VIEW_KEYS,"oven view has exactly contract keys")
	expect(typeof(od.get("minutes"))==TYPE_INT and typeof(od.get("served"))==TYPE_INT,"oven numbers are ints")
	expect(num(od,"minutes")>=0 and num(od,"minutes")<=8 and num(od,"served")>=0,"oven numbers in range")
	expect(txt(od,"stage") in ["idle","baking","ready"],"oven stage enum")
	expect(txt(od,"flavor") in ["","sesame","bean"],"oven flavor enum")
	expect((txt(od,"stage")=="idle")==(txt(od,"flavor")==""),"flavor empty iff idle")
	expect((txt(od,"stage")=="baking")==(num(od,"minutes")>0),"minutes positive iff baking")
	return od

func is_oven(o:Dictionary,stage:String,flavor:String,minutes:int,served:int)->bool:
	return txt(o,"stage")==stage and txt(o,"flavor")==flavor and num(o,"minutes")==minutes and num(o,"served")==served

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

func prep(rec:Dictionary,id:String,t:float,guest:String="xiaoli")->void:
	passes(rec,id,"join",t,"","prep join")
	passes(rec,id,"pick",t,"yellow","prep pick")
	passes(rec,id,"plate",t,"","prep plate")
	passes(rec,id,"gift",t,guest,"prep gift")

# ---------- sections ----------

func section_constants()->void:
	var cm:Dictionary=(Moon as Script).get_script_constant_map()
	var acts:Array=cm.get("ACTIONS",[])
	expect("bake" in acts and "serve_cakes" in acts,"oven actions listed")
	for old in ["join","pick","plate","gift","view","finish","claim"]:
		expect(old in acts,"existing action kept: "+old)
	var fk:Array=(cm.get("FLAVORS",{}) as Dictionary).keys()
	fk.sort()
	expect(fk==["bean","sesame"],"two flavors")
	expect(int(cm.get("BAKE_MINUTES",0))==8,"bake minutes 8")
	expect(int(cm.get("CAKES_PER_TRAY",0))==4,"4 cakes per tray")
	expect(is_oven(oven(new_rec(),A,OPEN),"idle","",0,0),"fresh view oven idle")

func section_gating()->void:
	var rec:=new_rec()
	fails(rec,A,"bake",10.0*DAY,"sesame","upcoming bake")
	fails(rec,A,"bake",INVITE,"sesame","invite bake")
	fails(rec,A,"serve_cakes",INVITE,"","invite serve")
	expect(rec.is_empty(),"nothing written before open")
	fails(rec,A,"bake",OPEN,"sesame","bake before join")
	fails(rec,A,"serve_cakes",OPEN,"","serve before join")
	expect(rec.is_empty(),"refused oven actions do not create record")
	passes(rec,A,"join",OPEN,"","A join")
	expect(not rec.has("oven"),"oven key absent until used")
	for bad in ["","Sesame","lotus","sesame:bean"," bean"]:
		fails(rec,A,"bake",OPEN,bad,"bake arg '"+bad+"'")
	fails(rec,A,"serve_cakes",OPEN,"x","serve with arg")
	fails(rec,A,"serve_cakes",OPEN,"","serve empty oven")
	fails(rec,A,"bake ",OPEN,"sesame","padded action")
	expect(not rec.has("oven"),"refusals leave oven key absent")

func section_public_shared()->void:
	var rec:=new_rec()
	passes(rec,A,"join",OPEN,"","A join")
	var r:=passes(rec,A,"bake",OPEN,"sesame","A bakes sesame")
	expect(is_oven(r.get("oven",{}),"baking","sesame",8,0),"bake result oven baking 8")
	expect(rec.has("oven"),"shared oven stored on record")
	for id in [A,B,E,""]:
		expect(is_oven(oven(rec,id,OPEN),"baking","sesame",8,0),"everyone sees shared tray baking")
	expect(is_oven(oven(rec,E,OPEN+3.5),"baking","sesame",5,0),"minutes count down")
	# 未赴宴不能烤；赴宴後也不能搶已在烤的爐（race）
	fails(rec,B,"bake",OPEN+1.0,"bean","B bakes without joining")
	passes(rec,B,"join",OPEN+1.0,"","B join")
	fails(rec,B,"bake",OPEN+1.0,"bean","B bake race refused")
	fails(rec,A,"bake",OPEN+1.0,"sesame","A duplicate bake refused")
	expect(txt(oven(rec,B,OPEN+1.0),"flavor")=="sesame","race did not change flavor")
	fails(rec,B,"serve_cakes",OPEN+7.999,"","serve before timer")
	expect(is_oven(oven(rec,B,OPEN+7.999),"baking","sesame",1,0),"one minute left just before")
	expect(is_oven(oven(rec,B,OPEN+8.0),"ready","sesame",0,0),"ready at exactly 8 minutes")
	fails(rec,B,"bake",OPEN+8.0,"bean","bake over a ready tray refused")
	fails(rec,E,"serve_cakes",OPEN+8.0,"","outsider cannot serve")
	r=passes(rec,B,"serve_cakes",OPEN+9.0,"","different joined player serves")
	expect(not flag(r,"already") and is_oven(r.get("oven",{}),"idle","",0,4),"serve result shows 4 served")
	for id in [A,B,E]:
		expect(is_oven(oven(rec,id,OPEN+9.0),"idle","",0,4),"everyone sees 4 cakes")
	var before:=var_to_bytes(rec)
	r=passes(rec,A,"serve_cakes",OPEN+9.0,"","duplicate serve")
	expect(flag(r,"already"),"duplicate serve flagged")
	expect(var_to_bytes(rec)==before,"duplicate serve byte identical")
	expect(is_oven(oven(rec,A,OPEN+9.0),"idle","",0,4),"duplicate serve does not double count")
	# 第二盤：時間無條件進位，保證烤滿 8 分鐘
	passes(rec,B,"bake",OPEN+10.5,"bean","B bakes bean at fractional minute")
	expect(is_oven(oven(rec,A,OPEN+10.5),"baking","bean",8,4),"fractional start capped at 8")
	expect(txt(oven(rec,A,OPEN+18.4),"stage")=="baking","not ready before 8 full minutes")
	fails(rec,A,"serve_cakes",OPEN+18.4,"","serve 7.9 minutes in")
	expect(is_oven(oven(rec,A,OPEN+19.0),"ready","bean",0,4),"ready after 8 full minutes")
	passes(rec,A,"serve_cakes",OPEN+19.0,"","baker of first tray serves second")
	expect(is_oven(oven(rec,C,OPEN+19.0),"idle","",0,8),"served accumulates to 8")
	var shared:Dictionary=rec.get("oven",{})
	var js:=JSON.stringify(shared)
	for id in IDS:
		expect(js.find(id)==-1,"shared oven storage holds no identities")

func section_flow_untouched()->void:
	var rec:=new_rec()
	prep(rec,A,OPEN,"milu")
	passes(rec,A,"bake",OPEN,"bean","bake mid-flow")
	var v:Dictionary=Moon.view(rec,A,OPEN)
	expect(flag(v,"plated") and txt(v,"guest")=="milu" and not flag(v,"earned"),"bake does not alter supper flow")
	expect(num(v,"table_count")==1,"table count unaffected by oven")
	var r:=passes(rec,A,"finish",OPEN+1.0,"","finish while baking")
	expect(flag(r,"earned_now"),"still earns with tray in oven")
	r=passes(rec,A,"claim",OPEN+2.0,"","claim while baking")
	expect(flag(r,"reward") and txt(r,"keepsake")=="pomelo_platter","claim reward unchanged")
	passes(rec,A,"serve_cakes",OPEN+8.0,"","serve after claim")
	r=passes(rec,A,"serve_cakes",OPEN+8.0,"","duplicate serve after claim")
	expect(not flag(r,"reward"),"oven never rewards")
	expect(flag(Moon.view(rec,A,OPEN+8.0),"claimed"),"claimed kept")
	fails(rec,A,"claim",OPEN+9.0,"","no second claim via oven")
	# 只烤月餅、不做果盤的人不會得到紀念品
	passes(rec,B,"join",OPEN,"","B join only")
	passes(rec,B,"bake",OPEN+9.0,"sesame","B bakes")
	passes(rec,B,"serve_cakes",OPEN+17.0,"","B serves")
	passes(rec,B,"finish",OPEN+17.0,"","B finish")
	expect(not flag(Moon.view(rec,B,OPEN+17.0),"earned"),"oven alone does not earn")

func section_replay_private()->void:
	var rec:=new_rec()
	passes(rec,A,"join",OPEN,"","A join open")
	passes(rec,A,"bake",OPEN,"sesame","A open bake")
	passes(rec,A,"serve_cakes",OPEN+8.0,"","A open serve")
	# 正場結束前又放進一盤，跨進補辦期
	passes(rec,A,"bake",OPEN_END-2.0,"bean","late open bake")
	var shared_before:=var_to_bytes(rec.get("oven",{}))
	expect(is_oven(oven(rec,A,REPLAY),"idle","",0,0),"replay hides shared tray from A")
	expect(is_oven(oven(rec,E,REPLAY),"idle","",0,0),"replay hides shared tray from outsider")
	fails(rec,A,"serve_cakes",REPLAY,"","shared leftover not servable in replay")
	# 補辦：單人用自己的烤盤
	fails(rec,D,"bake",REPLAY,"sesame","replay bake before join")
	passes(rec,D,"join",REPLAY,"","D replay join")
	var r:=passes(rec,D,"bake",REPLAY,"sesame","D private bake")
	expect(is_oven(r.get("oven",{}),"baking","sesame",8,0),"D private result")
	passes(rec,A,"bake",REPLAY+1.0,"bean","A private bake does not race D")
	expect(is_oven(oven(rec,D,REPLAY+1.0),"baking","sesame",7,0),"D sees own tray")
	expect(is_oven(oven(rec,A,REPLAY+1.0),"baking","bean",8,0),"A sees own tray")
	expect(is_oven(oven(rec,E,REPLAY+1.0),"idle","",0,0),"outsider sees nothing in replay")
	passes(rec,E,"join",REPLAY+2.0,"","E replay join")
	expect(is_oven(oven(rec,E,REPLAY+9.0),"idle","",0,0),"E sees no one else's tray")
	fails(rec,E,"serve_cakes",REPLAY+9.0,"","E cannot serve D's private tray")
	fails(rec,D,"bake",REPLAY+2.0,"bean","D duplicate private bake")
	fails(rec,D,"serve_cakes",REPLAY+7.5,"","D early private serve")
	r=passes(rec,D,"serve_cakes",REPLAY+8.0,"","D solo serve")
	expect(is_oven(r.get("oven",{}),"idle","",0,4),"D private served 4")
	var before:=var_to_bytes(rec)
	r=passes(rec,D,"serve_cakes",REPLAY+8.0,"","D duplicate private serve")
	expect(flag(r,"already") and var_to_bytes(rec)==before,"duplicate private serve harmless")
	expect(is_oven(oven(rec,A,REPLAY+8.0),"baking","bean",1,0),"A unaffected by D serve")
	expect(var_to_bytes(rec.get("oven",{}))==shared_before,"late trays never touch shared oven")
	# 即使時鐘被調回正場，看到的也只有共用烤盤
	expect(is_oven(oven(rec,D,OPEN+20.0),"baking","bean",8,4),"rewound open view shows only shared tray")
	expect(num(oven(rec,D,OPEN_END),"served")==4,"rewound open view never adds D's cakes")
	expect(num(Moon.view(rec,E,REPLAY+8.0),"table_count")==0,"table count still hidden in replay")

func section_rollover()->void:
	var rec:=new_rec()
	prep(rec,A,OPEN,"aru")
	passes(rec,A,"finish",OPEN,"","A finish")
	passes(rec,A,"bake",OPEN,"sesame","A bakes year 1")
	passes(rec,B,"join",REPLAY,"","B replay join")
	passes(rec,B,"bake",REPLAY,"bean","B private bake year 1")
	expect(is_oven(oven(rec,A,YEAR+OPEN),"idle","",0,0),"year 2 open shows idle before any write")
	expect(is_oven(oven(rec,B,YEAR+REPLAY),"idle","",0,0),"year 1 private tray hidden in year 2")
	fails(rec,A,"bake",YEAR+INVITE,"sesame","year 2 invite bake")
	var r:=passes(rec,A,"claim",YEAR+5.0*DAY,"","cross-year claim still works")
	expect(flag(r,"reward"),"cross-year claim rewards")
	expect(rec.has("oven") and num(rec,"year")==1,"claim does not roll oven")
	passes(rec,C,"join",YEAR+OPEN,"","C joins year 2")
	expect(num(rec,"year")==2 and not rec.has("oven"),"rollover clears shared oven key")
	expect(not (rec.get("players",{}) as Dictionary).has(B),"rollover clears private trays")
	fails(rec,A,"bake",YEAR+OPEN,"sesame","A must rejoin in year 2")
	passes(rec,C,"bake",YEAR+OPEN,"bean","C bakes year 2")
	expect(is_oven(oven(rec,A,YEAR+OPEN),"baking","bean",8,0),"year 2 shared starts from 0 served")
	expect(flag(Moon.view(rec,A,YEAR+OPEN),"claimed"),"claimed survives oven rollover")
	fails(rec,D,"bake",OPEN,"sesame","stale clock on newer record")

func section_json_and_legacy()->void:
	var rec:=new_rec()
	passes(rec,A,"join",OPEN,"","A join")
	passes(rec,A,"bake",OPEN+0.25,"bean","A bake")
	passes(rec,B,"join",REPLAY,"","B join")
	passes(rec,B,"bake",REPLAY,"sesame","B bake")
	var rl:=reload(rec)
	expect(bool(Moon.valid(rl)),"reloaded oven record valid")
	expect(typeof((rl.get("oven",{}) as Dictionary).get("start"))==TYPE_FLOAT,"reload turns start into float")
	for t in [OPEN+3.0,OPEN+9.0,REPLAY+2.0]:
		for id in [A,B,E]:
			expect(JSON.stringify(Moon.view(rec,id,t))==JSON.stringify(Moon.view(rl,id,t)),"view equal after reload")
	fails(rl,B,"bake",REPLAY+1.0,"bean","race after reload")
	passes(rl,B,"serve_cakes",REPLAY+8.0,"","private serve after reload")
	var rl2:=reload(rl)
	var before:=var_to_bytes(rl2)
	passes(rl2,B,"serve_cakes",REPLAY+8.0,"","duplicate serve after reload")
	expect(var_to_bytes(rl2)==before,"duplicate serve after reload byte identical")
	expect(num(oven(rl2,B,REPLAY+8.0),"served")==4,"served survives reload")
	# 第一階段的存檔（沒有任何 oven 鍵），含 JSON 浮點
	var legacy:Dictionary=JSON.parse_string('{"year":1.0,"players":{"%s":{"joined":true,"picked":true,"plated":true,"guest":"milu","viewing":false,"finished":true}},"table":["%s"],"earned":["%s"],"claimed":[]}'%[A,A,A])
	expect(bool(Moon.valid(legacy)),"phase-one fixture valid")
	expect(is_oven(oven(legacy,A,OPEN),"idle","",0,0),"legacy view oven idle")
	passes(legacy,A,"bake",OPEN,"sesame","bake on legacy save")
	expect(legacy.has("oven") and (legacy["players"][A] as Dictionary).size()==6,"legacy shared bake adds only record oven")
	var r:=passes(legacy,A,"claim",OPEN,"","legacy claim")
	expect(flag(r,"reward"),"legacy earned claim rewards")
	expect(bool(Moon.valid({})),"empty save valid")
	expect(is_oven(oven({},A,OPEN),"idle","",0,0),"empty save oven idle")

func check_bad(r:Dictionary,name:String)->void:
	expect(not bool(Moon.valid(r)),name+" invalid")
	expect(is_oven(oven(r,A,OPEN),"idle","",0,0),name+" view oven defaults")
	expect(is_oven(oven(r,B,REPLAY),"idle","",0,0),name+" replay view oven defaults")
	fails(r,A,"bake",OPEN+20.0,"bean",name+" bake")
	fails(r,A,"serve_cakes",OPEN+20.0,"",name+" serve")
	fails(r,B,"serve_cakes",REPLAY+20.0,"",name+" private serve")
	fails(r,A,"join",OPEN,"",name+" join")

func section_malformed()->void:
	var base:=new_rec()
	passes(base,A,"join",OPEN,"","A join")
	passes(base,A,"bake",OPEN,"sesame","A bake")
	passes(base,A,"serve_cakes",OPEN+8.0,"","A serve")
	passes(base,A,"bake",OPEN+9.0,"bean","A bake again")
	passes(base,B,"join",REPLAY,"","B join")
	passes(base,B,"bake",REPLAY,"sesame","B private bake")
	expect(bool(Moon.valid(base)),"oven base valid")
	var r:Dictionary
	r=base.duplicate(true); r["oven"]="hot"; check_bad(r,"oven string")
	r=base.duplicate(true); r["oven"]={}; check_bad(r,"oven empty dict")
	r=base.duplicate(true); r["oven"]["flavor"]="lotus"; check_bad(r,"unknown flavor")
	r=base.duplicate(true); r["oven"]["flavor"]=1; check_bad(r,"non-string flavor")
	r=base.duplicate(true); r["oven"]["start"]=-1; check_bad(r,"negative start")
	r=base.duplicate(true); r["oven"]["start"]=10.5; check_bad(r,"fractional start")
	r=base.duplicate(true); r["oven"]["start"]=NAN; check_bad(r,"NaN start")
	r=base.duplicate(true); r["oven"]["start"]="9"; check_bad(r,"string start")
	r=base.duplicate(true); r["oven"]["served"]=5; check_bad(r,"served not multiple of 4")
	r=base.duplicate(true); r["oven"]["served"]=-4; check_bad(r,"negative served")
	r=base.duplicate(true); r["oven"]["served"]=1.0e9; check_bad(r,"huge served")
	r=base.duplicate(true); r["oven"]["flavor"]=""; check_bad(r,"idle with start")
	r=base.duplicate(true); r["oven"]["extra"]=1; check_bad(r,"oven extra key")
	r=base.duplicate(true); (r["oven"] as Dictionary).erase("served"); check_bad(r,"oven missing key")
	r=base.duplicate(true); r["oven"]["by"]=A; (r["oven"] as Dictionary).erase("served"); check_bad(r,"oven with actor field")
	r=base.duplicate(true); r["ovens"]=r["oven"]; check_bad(r,"extra record key beside oven")
	r=base.duplicate(true); r["players"][B]["oven"]["served"]=2; check_bad(r,"private served odd")
	r=base.duplicate(true); r["players"][B]["oven"]=[]; check_bad(r,"private oven array")
	r=base.duplicate(true); r["players"][B]["joined"]=false; check_bad(r,"private oven without join")
	r=base.duplicate(true); r["players"][B]["extra"]=true; check_bad(r,"state extra key beside oven")
	r=base.duplicate(true); (r["players"][B] as Dictionary).erase("viewing"); check_bad(r,"oven state missing key")

func section_clock_edges()->void:
	var rec:=new_rec()
	passes(rec,A,"join",OPEN,"","A join")
	passes(rec,A,"bake",OPEN+100.0,"sesame","A bake late")
	expect(is_oven(oven(rec,A,OPEN+50.0),"baking","sesame",8,0),"rewound clock never exceeds 8 minutes")
	fails(rec,A,"serve_cakes",OPEN+50.0,"","rewound clock cannot serve")
	expect(is_oven(oven(rec,A,OPEN+100000.0),"idle","",0,0),"far future leaves open phase")
	var r2:=new_rec()
	passes(r2,A,"join",OPEN,"","A join for NaN")
	fails(r2,A,"bake",NAN,"bean","NaN time treated as day 0 (upcoming)")
	expect(is_oven(oven(r2,A,NAN),"idle","",0,0),"NaN view idle")
	var src:String=FileAccess.get_file_as_string("res://scripts/moon_supper.gd")
	for bad in ["OS.","Time.","randi","randf","FileAccess","inventory"]:
		expect(src.find(bad)==-1,"source has no '"+bad+"'")
