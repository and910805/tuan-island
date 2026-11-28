extends SceneTree
## Rule tests for res://scripts/mine_lantern_night.gd（金瓜石・礦燈夜）。
## Public interface only: constants, fresh, valid, apply, view.
## Run: godot --headless --path game --script res://tests/test_mine_lantern_night.gd
const Night=preload("res://scripts/mine_lantern_night.gd")
const A:="lantern-alpha-r4d9"
const B:="lantern-beta-k8w1"
const C:="lantern-gamma-p2x6"
const D:="lantern-delta-h5n3"
const IDS:=[A,B,C,D]
const T0:=600.0
var checks:=0
var failures:=0

func expect(value:bool,message:String)->void:
	checks+=1
	if not value:
		failures+=1
		push_error("FAIL "+message)

func _init()->void:
	section_constants()
	section_shared_flow()
	section_timing_progress()
	section_wrong_order()
	section_bad_args()
	section_reward_idempotence()
	section_restart()
	section_json_reload()
	section_malformed()
	print("MINE_LANTERN_NIGHT_TESTS checks=%d failures=%d"%[checks,failures])
	quit(int(failures>0 or checks==0))

# ---------- helpers ----------

func act(rec:Dictionary,id:String,kind:String,t:float,arg:String="")->Dictionary:
	var r:Variant=Night.apply(rec,id,kind,t,arg)
	var out:Dictionary={}
	if typeof(r)==TYPE_DICTIONARY:
		out=r
	expect(typeof(r)==TYPE_DICTIONARY,"apply returns Dictionary for "+kind)
	expect(typeof(out.get("ok",null))==TYPE_BOOL,"apply has bool ok for "+kind)
	expect(typeof(out.get("reward",null))==TYPE_BOOL,"apply has bool reward for "+kind)
	if kind!="claim" or out.get("ok")!=true:
		expect(out.get("reward",null)==false,"no reward outside successful claim: "+kind)
	var m:Variant=out.get("message",null)
	expect(typeof(m)==TYPE_STRING and String(m)!="","apply has message for "+kind)
	var js:=JSON.stringify(out)
	for other in IDS:
		expect(js.find(other)==-1,"apply result hides ids for "+kind)
	expect(Night.valid(rec),"record stays valid after "+kind)
	return out

func okay(r:Dictionary)->bool:
	return r.get("ok")==true

func see(rec:Dictionary,id:String,t:float)->Dictionary:
	var v:Dictionary=Night.view(rec,id,t)
	var keys:=v.keys()
	keys.sort()
	var want:=["claimed","earned","joined","lamps","progress","stage","switches","targets"]
	expect(keys==want,"view has exactly the contract keys")
	expect(v.get("joined") is bool and v.get("earned") is bool and v.get("claimed") is bool,"view flags are bool")
	var lamps:Variant=v.get("lamps")
	expect(lamps is Array and (lamps as Array).size()==3,"view lamps array of 3")
	if lamps is Array:
		for x in lamps:
			expect(x is bool,"view lamp is bool")
	var sw:Variant=v.get("switches")
	expect(sw is Array and (sw as Array).size()==2,"view switches array of 2")
	if sw is Array:
		for s in sw:
			expect(s is String and String(s) in ["","left","right"],"view switch value")
	expect(v.get("targets")==["left","right"],"view targets")
	expect(String(v.get("stage","")) in ["idle","preparing","ready","rolling","arrived","unloaded"],"view stage enum")
	var p:Variant=v.get("progress")
	expect(p is float and float(p)>=0.0 and float(p)<=1.0,"view progress float 0..1")
	var js:=JSON.stringify(v)
	for other in IDS:
		expect(js.find(other)==-1,"view hides ids")
	return v

func snapshot(rec:Dictionary)->String:
	return JSON.stringify(rec,"",true)

func rejected(rec:Dictionary,id:String,kind:String,t:float,arg:String,label:String)->void:
	var before:=snapshot(rec)
	var r:=act(rec,id,kind,t,arg)
	expect(not okay(r),"rejected: "+label)
	expect(snapshot(rec)==before,"atomic on failure: "+label)

## 一人完成全部準備並發車。
func prepare_and_send(rec:Dictionary,id:String,t:float)->bool:
	var all:=true
	for s in ["0","1","2"]:
		all=okay(act(rec,id,"hang",t,s)) and all
	all=okay(act(rec,id,"switch",t,"0:left")) and all
	all=okay(act(rec,id,"switch",t,"1:right")) and all
	all=okay(act(rec,id,"send",t)) and all
	return all

# ---------- sections ----------

func section_constants()->void:
	expect(Night.KEY=="mine_lantern_night","KEY")
	expect(Night.VIEW_KEY=="own_mine_lantern_night","VIEW_KEY")
	expect(Night.ACTION=="mine_lantern_night","ACTION")
	expect(Night.KEEPSAKE=="rail_desk_lamp","KEEPSAKE")
	expect(Night.KEEPSAKE_NAME=="桌上礦燈","KEEPSAKE_NAME")
	expect(Night.ACTIONS==["join","hang","switch","send","unload","claim","restart"],"ACTIONS")
	expect(Night.TARGETS==["left","right"],"TARGETS from photo")
	expect(Night.TRAVEL_MINUTES==8,"TRAVEL_MINUTES")
	expect(Night.fresh()=={},"fresh is empty")
	expect(Night.valid(Night.fresh()),"fresh valid")
	var v:=see({},A,T0)
	expect(v.stage=="idle" and v.lamps==[false,false,false] and v.switches==["",""] and v.progress==0.0,"empty view idle")
	expect(not v.joined and not v.earned and not v.claimed,"empty view flags")

func section_shared_flow()->void:
	var rec:=Night.fresh()
	expect(okay(act(rec,A,"join",T0)),"A joins")
	expect(okay(act(rec,B,"join",T0)),"B joins")
	expect(okay(act(rec,C,"join",T0)),"C joins")
	var again:=act(rec,A,"join",T0)
	expect(okay(again) and again.get("rejoined")==true,"rejoin harmless")
	expect(see(rec,A,T0).stage=="preparing","preparing after join")
	expect(okay(act(rec,A,"hang",T0,"0")),"A hangs lamp 0")
	expect(see(rec,B,T0).lamps==[true,false,false],"B sees shared lamp")
	rejected(rec,B,"hang",T0,"0","lamp already hung")
	expect(okay(act(rec,B,"hang",T0,"2")),"B hangs lamp 2")
	expect(okay(act(rec,A,"hang",T0,"1")),"A hangs lamp 1")
	# C 扳錯一次再扳對：扳對的人記功。
	var wrong:=act(rec,C,"switch",T0,"0:right")
	expect(okay(wrong) and wrong.get("stage")=="preparing","wrong switch allowed but not ready")
	expect(okay(act(rec,C,"switch",T0,"0:left")),"C corrects switch 0")
	expect(okay(act(rec,B,"switch",T0,"1:right")),"B sets switch 1")
	var v:=see(rec,C,T0)
	expect(v.stage=="ready" and v.switches==["left","right"] and v.lamps==[true,true,true],"ready")
	# D 未加入：看得到公用狀態但階段 idle、不能操作。
	var vd:=see(rec,D,T0)
	expect(vd.stage=="idle" and not vd.joined and vd.lamps==[true,true,true],"D idle sees public state")
	rejected(rec,D,"send",T0,"","D cannot send before joining")
	expect(okay(act(rec,A,"send",T0+0.5)),"A sends")
	expect(see(rec,A,T0+1).stage=="rolling","rolling")
	rejected(rec,B,"switch",T0+2,"1:left","switch locked after send")
	rejected(rec,B,"send",T0+2,"","send twice")
	expect(okay(act(rec,D,"join",T0+3)),"D joins mid-ride")
	rejected(rec,D,"unload",T0+5,"","unload before arrival")
	expect(see(rec,D,T0+9).stage=="arrived","arrived after 8 min")
	var u:=act(rec,D,"unload",T0+9)
	expect(okay(u) and u.get("credited")==4 and u.get("earned_now")==true,"unload credits A,B,C plus unloader D")
	for id in IDS:
		expect(see(rec,id,T0+9).earned,"earned "+id)
	expect(see(rec,A,T0+9).stage=="unloaded" and see(rec,A,T0+9).progress==1.0,"unloaded stage")
	rejected(rec,A,"unload",T0+10,"","unload twice")
	expect((rec["earned"] as Array).size()==4,"no duplicate earned")

func section_timing_progress()->void:
	var rec:=Night.fresh()
	act(rec,A,"join",0.0)
	expect(see(rec,A,0.0).progress==0.0,"progress 0 before send")
	expect(prepare_and_send(rec,A,100.4),"send at fractional time")
	# 發車 = ceil(100.4) = 101；抵達 = 109。
	expect(see(rec,A,100.9).progress==0.0,"progress 0 right after send")
	expect(is_equal_approx(see(rec,A,103.0).progress,0.25),"progress 2/8")
	expect(is_equal_approx(see(rec,A,105.7).progress,0.5875),"visual progress is continuous between minute ticks")
	expect(see(rec,A,108.99).stage=="rolling","still rolling at 108.99")
	var early:=act(rec,A,"unload",108.0)
	expect(not okay(early) and String(early.message).find("1")!=-1,"early unload reports minutes")
	var va:=see(rec,A,109.0)
	expect(va.stage=="arrived" and va.progress==1.0,"arrived at sent+8")
	expect(see(rec,B,105.0).progress==0.5,"non-joined clients also see progress")
	# 時間倒退或異常值：不可能提前抵達。
	expect(see(rec,A,50.0).progress==0.0 and see(rec,A,50.0).stage=="rolling","backwards time clamps")
	expect(see(rec,A,NAN).stage=="rolling","NaN time treated as 0")
	expect(see(rec,A,INF).stage=="rolling","INF time treated as 0")
	rejected(rec,A,"unload",-5.0,"","negative time cannot unload")
	expect(okay(act(rec,A,"unload",109.0)),"unload on time")
	expect(see(rec,A,5000.0).progress==1.0,"unloaded progress stays 1")

func section_wrong_order()->void:
	var rec:=Night.fresh()
	for kind in ["hang","switch","send","unload","restart"]:
		rejected(rec,A,kind,T0,"0" if kind=="hang" else ("0:left" if kind=="switch" else ""),kind+" before join (empty)")
	expect(rec.is_empty(),"failed actions leave fresh record empty")
	rejected(rec,A,"claim",T0,"","claim on empty record")
	act(rec,A,"join",T0)
	rejected(rec,A,"send",T0,"","send with nothing prepared")
	act(rec,A,"hang",T0,"0")
	act(rec,A,"hang",T0,"1")
	act(rec,A,"switch",T0,"0:left")
	act(rec,A,"switch",T0,"1:right")
	rejected(rec,A,"send",T0,"","send missing one lamp")
	act(rec,A,"hang",T0,"2")
	act(rec,A,"switch",T0,"1:left")
	rejected(rec,A,"send",T0,"","send with wrong switch 1")
	rejected(rec,A,"switch",T0,"1:left","switch to same direction")
	act(rec,A,"switch",T0,"0:right")
	act(rec,A,"switch",T0,"1:right")
	rejected(rec,A,"send",T0,"","send with wrong switch 0")
	act(rec,A,"switch",T0,"0:left")
	rejected(rec,A,"unload",T0+100,"","unload before send")
	rejected(rec,A,"restart",T0,"","restart before unload")
	expect(okay(act(rec,A,"send",T0)),"send when ready")
	rejected(rec,A,"hang",T0+1,"0","hang after send")
	rejected(rec,A,"restart",T0+20,"","restart while arrived but not unloaded")
	rejected(rec,A,"claim",T0+20,"","claim before unload")
	# 天氣不是阻擋：介面沒有天氣參數，任何時刻都可操作。
	expect(okay(act(rec,A,"unload",T0+20)),"unload regardless of weather")

func section_bad_args()->void:
	var rec:=Night.fresh()
	rejected(rec,A,"join",T0,"x","join with arg")
	act(rec,A,"join",T0)
	for bad in [""," 0","0 ","3","-1","00","1.0","a","0:","٠","０"]:
		rejected(rec,A,"hang",T0,String(bad),"bad hang arg '%s'"%bad)
	for bad in ["","0","left","2:left","-1:left","0:LEFT","0:up","0:left:1"," 0:left","0:left ","00:left","0:","1:Right","０:left"]:
		rejected(rec,A,"switch",T0,String(bad),"bad switch arg '%s'"%bad)
	rejected(rec,A,"dance",T0,"","unknown kind")
	rejected(rec,A,"",T0,"","empty kind")
	rejected(rec,A,"JOIN",T0,"","uppercase kind")
	rejected(rec,"","hang",T0,"0","empty actor")
	rejected(rec," "+A,"hang",T0,"0","padded actor")
	rejected(rec,"x\ny","join",T0,"","control char actor")
	rejected(rec,"x".repeat(200),"join",T0,"","overlong actor")
	act(rec,A,"hang",T0,"0")
	act(rec,A,"hang",T0,"1")
	act(rec,A,"hang",T0,"2")
	act(rec,A,"switch",T0,"0:left")
	act(rec,A,"switch",T0,"1:right")
	rejected(rec,A,"send",T0,"go","send with arg")
	act(rec,A,"send",T0)
	rejected(rec,A,"unload",T0+8,"all","unload with arg")
	act(rec,A,"unload",T0+8)
	rejected(rec,A,"claim",T0+8,"lamp","claim with arg")
	rejected(rec,A,"restart",T0+8,"now","restart with arg")
	expect(see(rec,A,T0+8).stage=="unloaded","state only changed by valid steps")

func section_reward_idempotence()->void:
	var rec:=Night.fresh()
	for id in IDS:
		act(rec,id,"join",T0)
	act(rec,A,"hang",T0,"0")
	act(rec,A,"hang",T0,"1")
	act(rec,A,"hang",T0,"2")
	# B 扳錯（不記功）；C 扳對（記功）；D 只旁觀。
	act(rec,B,"switch",T0,"0:right")
	act(rec,C,"switch",T0,"0:left")
	act(rec,C,"switch",T0,"1:right")
	act(rec,A,"send",T0)
	var u:=act(rec,A,"unload",T0+8)
	expect(okay(u) and u.get("credited")==2,"A and C credited")
	expect(see(rec,C,T0+8).earned,"correct switcher earned")
	expect(not see(rec,B,T0+8).earned,"wrong switcher not earned")
	expect(not see(rec,D,T0+8).earned,"bystander not earned")
	var c1:=act(rec,C,"claim",T0+99999)
	expect(okay(c1) and c1.get("reward")==true and c1.get("keepsake")=="rail_desk_lamp","C claims later")
	var c2:=act(rec,C,"claim",T0+99999)
	expect(not okay(c2) and c2.get("reward")==false,"second claim refused")
	var vc:=see(rec,C,T0)
	expect(vc.earned and vc.claimed,"claimed implies earned in view")
	rejected(rec,B,"claim",T0,"","B never earned")
	# 下一批：C 再貢獻也不會再次 earned。
	act(rec,C,"restart",T0+10)
	expect(prepare_and_send(rec,C,T0+10),"C runs another batch")
	var u2:=act(rec,C,"unload",T0+18)
	expect(okay(u2) and u2.get("credited")==0 and u2.get("earned_now")==false,"claimed identity not re-credited")
	expect(not (rec["earned"] as Array).has(C) and (rec["claimed"] as Array).count(C)==1,"C only claimed once")
	rejected(rec,C,"claim",T0+19,"","third claim refused")
	expect(okay(act(rec,A,"claim",T0+20)),"A claims once")
	expect((rec["claimed"] as Array).size()==2 and (rec["earned"] as Array).is_empty(),"lifetime lists consistent")

func section_restart()->void:
	var rec:=Night.fresh()
	act(rec,A,"join",T0)
	act(rec,B,"join",T0)
	expect(prepare_and_send(rec,A,T0),"A batch one")
	expect(okay(act(rec,A,"unload",T0+8)),"A unloads")
	expect(okay(act(rec,B,"restart",T0+9)),"any joined can restart")
	var v:=see(rec,B,T0+9)
	expect(v.stage=="preparing" and v.lamps==[false,false,false] and v.switches==["",""] and v.progress==0.0,"restart resets cart")
	expect(v.joined and see(rec,A,T0+9).joined,"joined kept after restart")
	expect(see(rec,A,T0+9).earned,"earned kept after restart")
	rejected(rec,B,"restart",T0+9,"","restart twice")
	expect((rec["shared"]["batch"] as Array).is_empty(),"batch cleared")
	# 第二批只有 B：A 不因上一批再被記功（本已 earned）。
	expect(prepare_and_send(rec,B,T0+10),"B batch two")
	var u:=act(rec,B,"unload",T0+18)
	expect(okay(u) and u.get("credited")==1,"only B newly credited")

func section_json_reload()->void:
	var rec:=Night.fresh()
	act(rec,A,"join",T0)
	act(rec,B,"join",T0)
	act(rec,A,"hang",T0,"0")
	act(rec,A,"hang",T0,"1")
	act(rec,B,"hang",T0,"2")
	act(rec,B,"switch",T0,"0:left")
	act(rec,B,"switch",T0,"1:right")
	act(rec,A,"send",T0)
	var rt:Variant=JSON.parse_string(JSON.stringify(rec))
	expect(rt is Dictionary and Night.valid(rt),"mid-ride JSON round trip valid")
	var r2:Dictionary=rt
	expect(r2["shared"]["sent"] is float,"JSON makes sent float")
	var v:=see(r2,B,T0+4)
	expect(v.stage=="rolling" and is_equal_approx(v.progress,0.5),"reloaded progress")
	expect(okay(act(r2,B,"unload",T0+8)),"reloaded record unloadable")
	expect(see(r2,A,T0+8).earned and see(r2,B,T0+8).earned,"reloaded credits")
	var rt2:Variant=JSON.parse_string(JSON.stringify(r2))
	expect(Night.valid(rt2),"post-unload round trip valid")
	expect(okay(act(rt2,A,"restart",T0+9)),"restart after reload")
	# 最小格式：只有 earned / claimed。
	var minimal:Variant=JSON.parse_string('{"earned":[],"claimed":["%s"]}'%C)
	expect(Night.valid(minimal),"minimal record valid")
	var mv:=see(minimal,C,0.0)
	expect(mv.claimed and mv.earned and mv.stage=="idle","minimal view")
	expect(okay(act(minimal,C,"join",0.0)),"minimal gains shared")

func section_malformed()->void:
	for raw in [null,[],"x",3,1.5,true]:
		expect(not Night.valid(raw),"non-dict invalid: %s"%str(raw))
	var good:={"lamps":[true,true,true],"switches":["left","right"],"joined":[A,B],"batch":[A],"sent":100,"unloaded":false}
	expect(Night.valid({"earned":[],"claimed":[],"shared":good}),"baseline valid")
	expect(Night.valid({"earned":[],"claimed":[],"shared":{"lamps":[false,false,false],"switches":["right",""],"joined":[A],"batch":[],"sent":-1,"unloaded":false}}),"wrong switch without credit valid")
	var bads:Array=[
		{"earned":[]},
		{"claimed":[]},
		{"earned":[],"claimed":[],"extra":1},
		{"earned":[],"claimed":[],"models":{}},
		{"earned":[A],"claimed":[A]},
		{"earned":[A,A],"claimed":[]},
		{"earned":[""],"claimed":[]},
		{"earned":[3],"claimed":[]},
		{"earned":"A","claimed":[]},
		{"earned":[],"claimed":null},
		{"earned":[],"claimed":[],"shared":null},
		{"earned":[],"claimed":[],"shared":[]},
	]
	var mods:Array=[
		{"lamps":[true,true]},
		{"lamps":[true,true,true,true]},
		{"lamps":[1,1,1]},
		{"lamps":["true",true,true]},
		{"lamps":"111"},
		{"switches":["left"]},
		{"switches":["left","right","left"]},
		{"switches":["LEFT","right"]},
		{"switches":["up","right"]},
		{"switches":[0,"right"]},
		{"joined":[A,A]},
		{"joined":"A"},
		{"joined":[A,""]},
		{"batch":[C]},
		{"sent":-2},
		{"sent":1.5},
		{"sent":NAN},
		{"sent":INF},
		{"sent":"100"},
		{"sent":1.0e15},
		{"unloaded":1},
		{"unloaded":"false"},
		# 未準備好卻已發車／未發車卻已卸車／無人貢獻卻有燈。
		{"lamps":[true,false,true]},
		{"switches":["right","right"]},
		{"switches":["left",""]},
		{"sent":-1,"unloaded":true},
		{"batch":[]},
		{"sent":-1,"batch":[],"lamps":[true,false,false]},
	]
	for mod in mods:
		var b:Dictionary=good.duplicate(true)
		b.merge(mod,true)
		bads.append({"earned":[],"claimed":[],"shared":b})
	var missing:Dictionary=good.duplicate(true)
	missing.erase("sent")
	bads.append({"earned":[],"claimed":[],"shared":missing})
	var extra_key:Dictionary=good.duplicate(true)
	extra_key["owner"]=A
	bads.append({"earned":[],"claimed":[],"shared":extra_key})
	var idx:=0
	for raw in bads:
		idx+=1
		expect(not Night.valid(raw),"malformed #%d rejected"%idx)
		var rec:Dictionary=raw
		var before:=snapshot(rec)
		for kind in Night.ACTIONS:
			var arg:=""
			if kind=="hang":
				arg="0"
			elif kind=="switch":
				arg="0:left"
			var r:Variant=Night.apply(rec,A,kind,T0,arg)
			expect(r is Dictionary and r.get("ok")==false and r.get("reward")==false,"malformed #%d refuses %s"%[idx,kind])
		expect(snapshot(rec)==before,"malformed #%d untouched"%idx)
		var v:=see(rec,A,T0)
		expect(v.stage=="idle" and not v.earned and not v.joined,"malformed #%d safe view"%idx)
	# view 遇到奇怪身分也安全。
	var ok_rec:={"earned":[A],"claimed":[],"shared":good}
	var vbad:=see(ok_rec,"",T0)
	expect(not vbad.joined and not vbad.earned and vbad.stage=="idle","bad actor safe view")
	# 本地竄改：view 回傳的是副本，改它不影響紀錄。
	var vv:=see(ok_rec,A,T0)
	(vv.lamps as Array)[0]=false
	(vv.switches as Array)[0]="right"
	expect(snapshot(ok_rec).find("\"right\"")!=-1 and (ok_rec["shared"]["lamps"] as Array)[0]==true,"view copy isolates record")
	expect(see(ok_rec,A,T0).switches==["left","right"],"record unchanged after view tamper")
