extends SceneTree
## Rule tests for res://scripts/salt_mirror_night.gd（北門・鹽田鏡夜）。
## Public interface only: constants, fresh, valid, apply, view.
## Run: godot --headless --path game --script res://tests/test_salt_mirror_night.gd
const Mirror=preload("res://scripts/salt_mirror_night.gd")
const A:="mirror-alpha-q7c2"
const B:="mirror-beta-z3v8"
const C:="mirror-gamma-m1k5"
const IDS:=[A,B,C]
const T0:=600.0
## 從 START [0,3,1] 調到 TARGETS [2,1,3] 的六步。
const SOLVE:=["0:up","0:up","1:down","1:down","2:up","2:up"]
var checks:=0
var failures:=0

func expect(value:bool,message:String)->void:
	checks+=1
	if not value:
		failures+=1
		push_error("FAIL "+message)

func _init()->void:
	section_constants()
	section_shared_two_actors()
	section_rain_models()
	section_timing()
	section_wrong_adjustment()
	section_reward_idempotence()
	section_legacy_save()
	section_malformed()
	print("SALT_MIRROR_NIGHT_TESTS checks=%d failures=%d"%[checks,failures])
	quit(int(failures>0 or checks==0))

# ---------- helpers ----------

func act(rec:Dictionary,id:String,kind:String,t:float,model:bool,arg:String="")->Dictionary:
	var r:Variant=Mirror.apply(rec,id,kind,t,model,arg)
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
	expect(Mirror.valid(rec),"record stays valid after "+kind)
	return out

func okay(r:Dictionary)->bool:
	return r.get("ok")==true

func see(rec:Dictionary,id:String,t:float,model:bool)->Dictionary:
	var v:Dictionary=Mirror.view(rec,id,t,model)
	var keys:=v.keys()
	keys.sort()
	var want:=["claimed","earned","joined","levels","minutes","model","stage","targets"]
	expect(keys==want,"view has exactly the contract keys")
	expect(v.get("model") is bool and v.get("joined") is bool and v.get("earned") is bool and v.get("claimed") is bool,"view flags are bool")
	expect(v.get("levels") is Array and (v["levels"] as Array).size()==3,"view levels array")
	expect(v.get("targets")==[2,1,3],"view targets")
	expect(String(v.get("stage","")) in ["idle","tuning","settling","ready","watched"],"view stage enum")
	expect(v.get("minutes") is int,"view minutes int")
	var js:=JSON.stringify(v)
	for other in IDS:
		expect(js.find(other)==-1,"view hides ids")
	return v

## 依序執行，回傳全部是否成功。
func run(rec:Dictionary,id:String,steps:Array,t:float,model:bool)->bool:
	var all:=true
	for s in steps:
		all=okay(act(rec,id,"adjust",t,model,String(s))) and all
	return all

func snapshot(rec:Dictionary)->String:
	return JSON.stringify(rec,"",true)

func rejected(rec:Dictionary,id:String,kind:String,t:float,model:bool,arg:String,label:String)->void:
	var before:=snapshot(rec)
	var r:=act(rec,id,kind,t,model,arg)
	expect(not okay(r),"rejected: "+label)
	expect(snapshot(rec)==before,"atomic on failure: "+label)

# ---------- sections ----------

func section_constants()->void:
	expect(Mirror.KEY=="salt_mirror_night","KEY")
	expect(Mirror.VIEW_KEY=="own_salt_mirror_night","VIEW_KEY")
	expect(Mirror.ACTION=="salt_mirror_night","ACTION")
	expect(Mirror.KEEPSAKE=="salt_mirror_tray","KEEPSAKE")
	expect(Mirror.KEEPSAKE_NAME=="鏡面鹽盤","KEEPSAKE_NAME")
	expect(Mirror.ACTIONS==["join","adjust","watch","claim","restart"],"ACTIONS")
	expect(Mirror.START_LEVELS==[0,3,1],"START_LEVELS")
	expect(Mirror.TARGETS==[2,1,3],"TARGETS")
	expect(Mirror.SETTLE_MINUTES==5,"SETTLE_MINUTES")
	expect(Mirror.fresh()=={},"fresh is empty")
	expect(Mirror.valid(Mirror.fresh()),"fresh valid")
	var v:=see({},A,T0,false)
	expect(v.stage=="idle" and v.levels==[0,3,1] and not v.joined and not v.earned,"empty view idle")

func section_shared_two_actors()->void:
	var rec:=Mirror.fresh()
	expect(okay(act(rec,A,"join",T0,false)),"A joins shared")
	expect(okay(act(rec,B,"join",T0,false)),"B joins shared")
	var again:=act(rec,A,"join",T0,false)
	expect(okay(again) and again.get("rejoined")==true,"rejoin harmless")
	expect(see(rec,A,T0,false).stage=="tuning","A tuning")
	# 兩人分工調同一組公用池。
	expect(run(rec,A,["0:up","0:up"],T0+1,false),"A sets pool 0")
	expect(see(rec,B,T0+1,false).levels==[2,3,1],"B sees A's change on shared pools")
	expect(run(rec,B,["1:down","1:down","2:up","2:up"],T0+2,false),"B sets pools 1 and 2")
	var v:=see(rec,A,T0+2,false)
	expect(v.levels==[2,1,3] and v.stage=="settling" and v.minutes==5,"shared settling 5 min")
	# 未加入者看得到公用水位但階段是 idle。
	var vc:=see(rec,C,T0+2,false)
	expect(vc.stage=="idle" and not vc.joined and vc.levels==[2,1,3],"C idle but sees public levels")
	rejected(rec,A,"watch",T0+6,false,"","watch before settle")
	rejected(rec,C,"watch",T0+8,false,"","C cannot watch before joining")
	var w:=act(rec,A,"watch",T0+7,false)
	expect(okay(w) and w.get("credited")==2 and w.get("earned_now")==true,"A watch credits A and B")
	expect(see(rec,A,T0+7,false).earned and see(rec,B,T0+7,false).earned,"both earned")
	expect(see(rec,B,T0+7,false).stage=="watched","B sees watched")
	# 看完後 C 加入只能 rewatch，不記功。
	expect(okay(act(rec,C,"join",T0+8,false)),"C joins later")
	var rw:=act(rec,C,"watch",T0+8,false)
	expect(okay(rw) and rw.get("rewatch")==true and rw.get("credited")==0,"C rewatch no credit")
	expect(not see(rec,C,T0+8,false).earned,"C not earned via rewatch")
	rejected(rec,C,"adjust",T0+8,false,"0:down","adjust after watch needs restart")
	# C 重新開始，自己調一批。
	expect(okay(act(rec,C,"restart",T0+9,false)),"C restarts")
	var vr:=see(rec,C,T0+9,false)
	expect(vr.levels==[0,3,1] and vr.stage=="tuning","restart resets pools")
	expect(see(rec,A,T0+9,false).earned,"restart keeps A earned")
	rejected(rec,C,"restart",T0+9,false,"","restart only after watch")
	expect(run(rec,C,SOLVE,T0+10,false),"C solves")
	var wc:=act(rec,C,"watch",T0+15,false)
	expect(okay(wc) and wc.get("credited")==1,"only C newly credited")
	var earned:Array=rec["earned"]
	expect(earned.size()==3 and earned.count(A)==1 and earned.count(B)==1,"no duplicate earned")
	expect(not rec.has("models"),"fair weather never touches models")

func section_rain_models()->void:
	var rec:=Mirror.fresh()
	# 晴天先在公用池做一半。
	expect(okay(act(rec,A,"join",T0,false)),"A joins shared")
	expect(run(rec,A,["0:up"],T0,false),"A shared partial")
	# 下雨：各自的室內模型。
	rejected(rec,A,"adjust",T0+1,true,"0:up","model adjust needs model join")
	var mv:=see(rec,A,T0+1,true)
	expect(mv.model==true and mv.stage=="idle" and mv.levels==[0,3,1],"model view before join")
	expect(okay(act(rec,A,"join",T0+1,true)),"A joins model")
	expect(okay(act(rec,B,"join",T0+1,true)),"B joins model")
	expect(run(rec,A,SOLVE,T0+2,true),"A solves model alone")
	expect(run(rec,B,["2:down"],T0+2,true),"B adjusts own model")
	expect(see(rec,A,T0+2,true).levels==[2,1,3],"A model levels")
	expect(see(rec,B,T0+2,true).levels==[0,3,0],"B model independent")
	expect(see(rec,A,T0+2,false).levels==[1,3,1],"shared untouched by models")
	expect(not see(rec,B,T0+2,false).joined,"B model join does not join shared")
	rejected(rec,B,"watch",T0+20,true,"","B model unbalanced")
	var w:=act(rec,A,"watch",T0+7,true)
	expect(okay(w) and w.get("credited")==1,"model watch credits only owner")
	expect(not see(rec,B,T0+7,true).earned,"B not credited by A model")
	# 天氣轉晴：A 的公用進度仍在，私人模型也仍在。
	var sv:=see(rec,A,T0+8,false)
	expect(sv.joined and sv.levels==[1,3,1] and sv.stage=="tuning" and sv.earned,"shared progress kept across weather")
	expect(see(rec,A,T0+8,true).stage=="watched","model progress kept across weather")
	# 模型 restart 只影響自己的模型。
	expect(okay(act(rec,A,"restart",T0+9,true)),"A restarts model")
	expect(see(rec,A,T0+9,true).levels==[0,3,1],"A model reset")
	expect(see(rec,B,T0+9,true).levels==[0,3,0],"B model unchanged")
	expect(see(rec,A,T0+9,false).levels==[1,3,1],"shared unchanged by model restart")
	expect((rec["models"] as Dictionary).size()==2,"two private models")
	var rt:Variant=JSON.parse_string(JSON.stringify(rec))
	expect(Mirror.valid(rt),"rain record JSON round trip valid")

func section_timing()->void:
	var rec:=Mirror.fresh()
	act(rec,A,"join",0.0,false)
	expect(run(rec,A,SOLVE.slice(0,5),100.0,false),"five steps")
	expect(okay(act(rec,A,"adjust",100.4,false,"2:up")),"final step at fractional time")
	# since = ceil(100.4) = 101；可看時間 = 106。
	expect(see(rec,A,100.9,false).minutes==5,"5 min left right after")
	expect(see(rec,A,103.0,false).minutes==3,"3 min left")
	expect(see(rec,A,105.99,false).stage=="settling" and see(rec,A,105.99,false).minutes==1,"still settling at 105.99")
	var early:=act(rec,A,"watch",105.0,false)
	expect(not okay(early) and String(early.message).find("1")!=-1,"early watch reports minutes")
	expect(see(rec,A,106.0,false).stage=="ready","ready at since+5")
	# 時間倒退或異常值：不可能提前完成。
	expect(see(rec,A,50.0,false).minutes==5,"time going backwards clamps to full wait")
	expect(see(rec,A,NAN,false).stage=="settling","NaN time treated as 0")
	# 平衡後再調走再調回：重新等待。
	expect(run(rec,A,["0:down"],106.0,false),"break balance")
	expect(see(rec,A,106.0,false).stage=="tuning","tuning after change")
	expect(run(rec,A,["0:up"],107.0,false),"restore balance")
	var v:=see(rec,A,110.0,false)
	expect(v.stage=="settling" and v.minutes==2,"wait restarted from last change")
	rejected(rec,A,"watch",111.0,false,"","watch before restarted wait")
	expect(okay(act(rec,A,"watch",112.0,false)),"watch after restarted wait")
	expect(okay(act(rec,A,"watch",2000.0,false)),"rewatch any later time")

func section_wrong_adjustment()->void:
	var rec:=Mirror.fresh()
	rejected(rec,A,"adjust",T0,false,"0:up","adjust before join (empty record)")
	expect(rec.is_empty(),"failed action leaves fresh record empty")
	rejected(rec,A,"watch",T0,false,"","watch before join")
	rejected(rec,A,"restart",T0,false,"","restart before join")
	rejected(rec,A,"join",T0,false,"x","join with arg")
	act(rec,A,"join",T0,false)
	for bad in ["","3:up","-1:up","0:left","0:UP","0:up:1"," 0:up","0:up ","00:up","0","up","0:","1.0:up","٠:up","0:+1"]:
		rejected(rec,A,"adjust",T0,false,String(bad),"bad arg '%s'"%bad)
	rejected(rec,A,"dance",T0,false,"","unknown kind")
	rejected(rec,A,"",T0,false,"","empty kind")
	rejected(rec,"",  "adjust",T0,false,"0:up","empty actor")
	rejected(rec," "+A,"adjust",T0,false,"0:up","padded actor")
	rejected(rec,"x\ny","join",T0,false,"","control char actor")
	rejected(rec,A,"adjust",T0,false,"0:down","pool 0 below min")
	expect(run(rec,A,["1:up"],T0,false),"pool 1 to 4")
	rejected(rec,A,"adjust",T0,false,"1:up","pool 1 above max")
	rejected(rec,A,"watch",T0+60,false,"","watch while tuning")
	rejected(rec,A,"watch",T0+60,false,"now","watch with arg")
	rejected(rec,A,"claim",T0,false,"","claim before earned")
	rejected(rec,A,"claim",T0,false,"tray","claim with arg")
	expect(see(rec,A,T0,false).levels==[0,4,1],"levels only changed by valid steps")

func section_reward_idempotence()->void:
	var rec:=Mirror.fresh()
	act(rec,A,"join",T0,false)
	act(rec,B,"join",T0,false)
	run(rec,A,["0:up","0:up","1:down","1:down","2:up"],T0,false)
	run(rec,B,["2:up"],T0,false)
	# B 調過也記功，即使由 A 觀看。
	expect(okay(act(rec,A,"watch",T0+5,false)),"A watches")
	var vb:=see(rec,B,T0+5,false)
	expect(vb.earned and not vb.claimed,"B earned not claimed")
	# 之後從工寮領取：不受天氣（model）或時間影響。
	var c1:=act(rec,B,"claim",T0+99999,true)
	expect(okay(c1) and c1.get("reward")==true and c1.get("keepsake")=="salt_mirror_tray","B claims later from shed")
	var c2:=act(rec,B,"claim",T0+99999,false)
	expect(not okay(c2) and c2.get("reward")==false,"second claim refused")
	var vb2:=see(rec,B,T0,true)
	expect(vb2.earned and vb2.claimed,"claimed implies earned in view")
	# 再玩一批：B 不會再次進入 earned。
	act(rec,B,"restart",T0+6,false)
	run(rec,B,SOLVE,T0+6,false)
	var w:=act(rec,B,"watch",T0+11,false)
	expect(okay(w) and w.get("credited")==0 and w.get("earned_now")==false,"claimed identity not re-credited")
	expect(not (rec["earned"] as Array).has(B) and (rec["claimed"] as Array).count(B)==1,"B only in claimed once")
	rejected(rec,B,"claim",T0+12,false,"","third claim refused")
	# 雨天模型也不能再讓 B 拿第二份。
	act(rec,B,"join",T0,true)
	run(rec,B,SOLVE,T0,true)
	var wm:=act(rec,B,"watch",T0+5,true)
	expect(okay(wm) and wm.get("credited")==0,"model watch no second keepsake")
	rejected(rec,B,"claim",T0+6,true,"","model claim refused after lifetime claim")
	expect(okay(act(rec,A,"claim",T0,false)),"A claims once")
	var claimed:Array=rec["claimed"]
	expect(claimed.size()==2 and (rec["earned"] as Array).is_empty(),"lifetime lists consistent")

func section_legacy_save()->void:
	# 舊存檔：只有公用池、沒有 models，經 JSON 重載後數字成為浮點。
	var legacy:Variant=JSON.parse_string('{"earned":["%s"],"claimed":[],"shared":{"levels":[2,1,2],"joined":["%s","%s"],"batch":["%s"],"since":40,"watched":false}}'%[A,A,B,B])
	expect(legacy is Dictionary,"legacy parses")
	var rec:Dictionary=legacy
	expect(Mirror.valid(rec),"legacy without models valid")
	var v:=see(rec,B,41.0,false)
	expect(v.levels==[2,1,2] and v.levels[0] is int and v.stage=="tuning","legacy floats read as ints")
	expect(see(rec,A,41.0,false).earned,"legacy earned preserved")
	expect(okay(act(rec,B,"adjust",50.0,false,"2:up")),"legacy record playable")
	expect(see(rec,B,52.0,false).minutes==3,"legacy timing")
	expect(okay(act(rec,B,"join",52.0,true)),"legacy record gains a model")
	expect(rec.has("models") and rec.has("shared"),"both coexist")
	expect(okay(act(rec,A,"claim",60.0,false)),"legacy earned claimable")
	# 最小舊格式：只有 earned / claimed。
	var minimal:Variant=JSON.parse_string('{"earned":[],"claimed":["%s"]}'%C)
	expect(Mirror.valid(minimal),"minimal legacy valid")
	var mv:=see(minimal,C,0.0,false)
	expect(mv.claimed and mv.earned and mv.stage=="idle","minimal legacy view")
	var round_trip:Variant=JSON.parse_string(JSON.stringify(rec))
	expect(Mirror.valid(round_trip),"round trip after play valid")

func section_malformed()->void:
	for raw in [null,[],"x",3,1.5,true]:
		expect(not Mirror.valid(raw),"non-dict invalid: %s"%str(raw))
	var good_board:={"levels":[2,1,3],"joined":[A],"batch":[A],"since":10,"watched":true}
	expect(Mirror.valid({"earned":[A],"claimed":[],"shared":good_board}),"baseline valid")
	var bads:Array=[
		{"earned":[]},
		{"claimed":[]},
		{"earned":[],"claimed":[],"extra":1},
		{"earned":[A],"claimed":[A]},
		{"earned":[A,A],"claimed":[]},
		{"earned":[""],"claimed":[]},
		{"earned":[3],"claimed":[]},
		{"earned":"A","claimed":[]},
		{"earned":[],"claimed":null},
		{"earned":[],"claimed":[],"shared":null},
		{"earned":[],"claimed":[],"shared":[]},
		{"earned":[],"claimed":[],"models":[]},
	]
	var board_mods:Array=[
		{"levels":[2,1]},
		{"levels":[2,1,3,0]},
		{"levels":[5,1,3]},
		{"levels":[-1,1,3]},
		{"levels":[1.5,1,3]},
		{"levels":[NAN,1,3]},
		{"levels":[INF,1,3]},
		{"levels":["2",1,3]},
		{"levels":"213"},
		{"joined":[A,A]},
		{"joined":"A"},
		{"batch":[B]},
		{"since":-1},
		{"since":1.5},
		{"since":NAN},
		{"since":"10"},
		{"since":1.0e15},
		{"watched":1},
		{"watched":"true"},
		{"watched":true,"levels":[2,1,2]},
		{"watched":false,"levels":[2,1,2],"batch":[]},
	]
	for mod in board_mods:
		var b:Dictionary=good_board.duplicate(true)
		b.merge(mod,true)
		bads.append({"earned":[],"claimed":[],"shared":b})
	var missing:Dictionary=good_board.duplicate(true)
	missing.erase("since")
	bads.append({"earned":[],"claimed":[],"shared":missing})
	var extra_key:Dictionary=good_board.duplicate(true)
	extra_key["owner"]=A
	bads.append({"earned":[],"claimed":[],"shared":extra_key})
	# 私人模型：只能由主人加入，鍵必須是合法身分。
	bads.append({"earned":[],"claimed":[],"models":{A:{"levels":[0,3,1],"joined":[B],"batch":[],"since":0,"watched":false}}})
	bads.append({"earned":[],"claimed":[],"models":{A:{"levels":[0,3,1],"joined":[A,B],"batch":[],"since":0,"watched":false}}})
	bads.append({"earned":[],"claimed":[],"models":{"":{"levels":[0,3,1],"joined":[""],"batch":[],"since":0,"watched":false}}})
	bads.append({"earned":[],"claimed":[],"models":{A:null}})
	var idx:=0
	for raw in bads:
		idx+=1
		expect(not Mirror.valid(raw),"malformed #%d rejected"%idx)
		var rec:Dictionary=raw
		var before:=snapshot(rec)
		for kind in ["join","adjust","watch","restart","claim"]:
			var r:Variant=Mirror.apply(rec,A,kind,T0,false,"0:up" if kind=="adjust" else "")
			expect(r is Dictionary and r.get("ok")==false and r.get("reward")==false,"malformed #%d refuses %s"%[idx,kind])
		expect(snapshot(rec)==before,"malformed #%d untouched"%idx)
		var v:=see(rec,A,T0,false)
		expect(v.stage=="idle" and not v.earned,"malformed #%d safe view"%idx)
	# 合法私人模型做為對照。
	expect(Mirror.valid({"earned":[],"claimed":[],"models":{A:{"levels":[0,3,1],"joined":[A],"batch":[],"since":0,"watched":false}}}),"valid model baseline")
	# view 遇到奇怪身分也安全。
	var ok_rec:={"earned":[A],"claimed":[],"shared":good_board}
	var vbad:=see(ok_rec,"",T0,true)
	expect(not vbad.joined and not vbad.earned and vbad.stage=="idle","bad actor safe view")
