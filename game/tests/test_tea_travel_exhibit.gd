extends SceneTree
## Rule tests for res://scripts/tea_travel_exhibit.gd（第十九章・茶旅展）。
## Public interface only: constants, fresh, valid, apply, view.
## Run: godot --headless --path game --script res://tests/test_tea_travel_exhibit.gd
const Expo=preload("res://scripts/tea_travel_exhibit.gd")
const A:="teaexpo-alpha-q7m2"
const B:="teaexpo-beta-z3k8"
const C:="teaexpo-gamma-w5j1"
const D:="teaexpo-delta-n9v4"
const IDS:=[A,B,C,D]
const T0:=900.0
var checks:=0
var failures:=0

func expect(value:bool,message:String)->void:
	checks+=1
	if not value:
		failures+=1
		push_error("FAIL "+message)

func _init()->void:
	section_constants()
	section_firing()
	section_cargo_privacy()
	section_tea_and_serve_hints()
	section_full_flow()
	section_claim()
	section_restart()
	section_reconnect_and_reload()
	section_bad_args()
	section_malformed()
	print("TEA_TRAVEL_EXHIBIT_TESTS checks=%d failures=%d"%[checks,failures])
	quit(int(failures>0 or checks==0))

# ---------- helpers ----------

func act(rec:Dictionary,id:String,kind:String,t:float,arg:String="")->Dictionary:
	var r:Variant=Expo.apply(rec,id,kind,t,arg)
	var out:Dictionary={}
	if typeof(r)==TYPE_DICTIONARY:
		out=r
	expect(typeof(r)==TYPE_DICTIONARY,"apply returns Dictionary for "+kind)
	expect(typeof(out.get("ok",null))==TYPE_BOOL,"apply has bool ok for "+kind)
	expect(typeof(out.get("reward",null))==TYPE_BOOL,"apply has bool reward for "+kind)
	if kind!="claim" or out.get("ok")!=true:
		expect(out.get("reward",null)==false,"no reward outside successful claim: "+kind)
	if out.get("ok")!=true:
		expect(not out.has("consume"),"failed %s never consumes"%kind)
	var m:Variant=out.get("message",null)
	expect(typeof(m)==TYPE_STRING and String(m)!="","apply has message for "+kind)
	var js:=JSON.stringify(out)
	for other in IDS:
		expect(js.find(other)==-1,"apply result hides ids for "+kind)
	expect(Expo.valid(rec),"record stays valid after "+kind)
	return out

func ok(r:Dictionary)->bool:
	return r.get("ok")==true

## A failing action must leave the record byte-identical.
func refuse(rec:Dictionary,id:String,kind:String,t:float,arg:String,message:String)->Dictionary:
	var before:=rec.duplicate(true)
	var r:=act(rec,id,kind,t,arg)
	expect(not ok(r),message)
	expect(rec==before,"unchanged after refusal: "+message)
	return r

func see(rec:Dictionary,id:String,t:float)->Dictionary:
	var v:Dictionary=Expo.view(rec,id,t)
	var keys:=v.keys()
	keys.sort()
	var want:=Expo.VIEW_KEYS.duplicate()
	want.sort()
	expect(keys==want,"view has exactly VIEW_KEYS")
	var js:=JSON.stringify(v)
	for other in IDS:
		expect(js.find(other)==-1,"view hides ids")
	return v

## Fire, wait, pack one cup of colour into id's private crate.
func make_cup(rec:Dictionary,id:String,color:String,t:float)->float:
	var r:=act(rec,id,"fire",t,color)
	expect(ok(r) and r.get("consume")=={"clay":1},"fire %s consumes one clay"%color)
	var done:=ceilf(t)+Expo.FIRE_MINUTES
	expect(ok(act(rec,id,"pack",done,color)),"pack %s when done"%color)
	return done

# ---------- sections ----------

func section_constants()->void:
	expect(Expo.KEY=="tea_travel_exhibit" and Expo.ACTION=="tea_travel_exhibit","key/action")
	expect(Expo.VIEW_KEY=="own_tea_travel_exhibit","view key")
	expect(Expo.KEEPSAKE=="two_tone_tea_cup" and Expo.KEEPSAKE_NAME=="雙色茶杯","keepsake")
	expect(Expo.ACTIONS==["join","fire","pack","deliver","tea","serve","claim","restart"],"actions")
	expect(Expo.FIRE_MINUTES==5,"five minute firing")
	expect(Expo.fresh()=={} and Expo.valid(Expo.fresh()),"fresh is empty and valid")
	var v:=see({},A,T0)
	expect(v.joined==false and v.firing=={"jade":-1,"amber":-1} and v.earned==false and v.claimed==false,"fresh view idle")

func section_firing()->void:
	var rec:={}
	refuse(rec,A,"fire",T0,"jade","must join before firing")
	expect(ok(act(rec,A,"join",T0)),"join")
	var t:=T0+0.4  # start rounds up to T0+1
	var r:=act(rec,A,"fire",t,"jade")
	expect(ok(r) and r.consume=={"clay":1},"fire jade consumes one clay")
	expect(ok(act(rec,A,"fire",t,"amber")),"amber slot fires in parallel")
	refuse(rec,A,"fire",t,"jade","busy slot cannot refire")
	expect(see(rec,A,t).firing=={"jade":6,"amber":6},"fractional start rounds up: ready at T0+6")
	expect(see(rec,A,T0+1.0).firing.jade==5,"five full minutes from the rounded start")
	expect(see(rec,A,T0+5.9).firing.jade==1,"elapsed uses floor")
	refuse(rec,A,"pack",T0+5.99,"jade","cannot pack before 5 full minutes")
	expect(see(rec,A,T0+6.0).firing=={"jade":0,"amber":0},"zero means ready")
	refuse(rec,A,"fire",T0+6.0,"jade","ready slot must be packed before refiring")
	expect(ok(act(rec,A,"pack",T0+6.0,"jade")),"pack jade")
	refuse(rec,A,"pack",T0+6.0,"jade","empty slot cannot pack")
	var v:=see(rec,A,T0+6.0)
	expect(v.firing=={"jade":-1,"amber":0} and v.cargo=={"jade":1,"amber":0},"jade idle, amber still waiting")
	expect(see(rec,A,T0+500.0).firing.amber==0,"finished cup waits indefinitely")

func section_cargo_privacy()->void:
	var rec:={}
	for id in [A,B]:
		act(rec,id,"join",T0)
	make_cup(rec,A,"jade",T0)
	make_cup(rec,A,"amber",T0)
	expect(ok(act(rec,B,"fire",T0,"jade")),"B fires own slot")
	refuse(rec,B,"pack",T0,"amber","B cannot pack own empty slot")
	var va:=see(rec,A,T0+10)
	var vb:=see(rec,B,T0+10)
	expect(va.cargo=={"jade":1,"amber":1} and vb.cargo=={"jade":0,"amber":0},"cargo is private per actor")
	expect(va.firing=={"jade":-1,"amber":-1} and vb.firing.jade==0,"firing is private per actor")
	refuse(rec,B,"deliver",T0+10,"","B cannot deliver A's crate")
	var r:=act(rec,A,"deliver",T0+10)
	expect(ok(r) and r.get("delivered")==2,"A delivers everything carried")
	expect(see(rec,B,T0+10).delivered=={"jade":1,"amber":1},"delivered cups are shared stock")
	expect(see(rec,A,T0+10).cargo=={"jade":0,"amber":0},"crate emptied")
	refuse(rec,A,"deliver",T0+10,"","empty crate cannot deliver")
	var outsider:=see(rec,D,T0+10)
	expect(outsider.joined==false and outsider.delivered=={"jade":1,"amber":1} and outsider.cargo=={"jade":0,"amber":0},"outsider sees shared stock only")

func section_tea_and_serve_hints()->void:
	var rec:={}
	act(rec,A,"join",T0)
	refuse(rec,B,"tea",T0,"light","unjoined cannot set tea")
	var r:=act(rec,A,"tea",T0,"light")
	expect(ok(r) and r.consume=={"tea_light":1},"tea light debits one roasted light tea")
	r=act(rec,A,"tea",T0,"deep")
	expect(ok(r) and r.consume=={"tea_deep":1},"tea deep debits one roasted deep tea")
	expect(see(rec,A,T0).tea=={"light":1,"deep":1},"shared tea stock")
	make_cup(rec,A,"jade",T0)
	make_cup(rec,A,"amber",T0)
	act(rec,A,"deliver",T0+10)
	# Wrong pairings: soft hint, no consume, record untouched.
	for bad in ["chacha:deep:jade","chacha:light:amber","chacha:deep:amber","xinghe:light:amber","xinghe:deep:jade"]:
		var h:=refuse(rec,A,"serve",T0+10,bad,"wrong pairing refused: "+bad)
		expect(h.get("hint")==true and not h.has("consume"),"soft hint without consume: "+bad)
	expect(see(rec,A,T0+10).tea=={"light":1,"deep":1} and see(rec,A,T0+10).delivered=={"jade":1,"amber":1},"stocks untouched by hints")
	# Missing stock is a plain refusal, not a hint.
	var rec2:={}
	act(rec2,A,"join",T0)
	var m:=refuse(rec2,A,"serve",T0,"chacha:light:jade","no tea, no serve")
	expect(not m.has("hint"),"missing stock is not a pairing hint")
	act(rec2,A,"tea",T0,"light")
	refuse(rec2,A,"serve",T0,"chacha:light:jade","no cup, no serve")

func section_full_flow()->void:
	var rec:={}
	for id in [A,B,C]:
		expect(ok(act(rec,id,"join",T0)),"join "+id.substr(8,4))
	# C fires but never delivers; must not block.
	expect(ok(act(rec,C,"fire",T0,"jade")),"C fires and walks away")
	make_cup(rec,A,"jade",T0)
	make_cup(rec,B,"amber",T0)
	act(rec,A,"deliver",T0+6)
	act(rec,B,"deliver",T0+6)
	act(rec,B,"tea",T0+6,"light")
	act(rec,A,"tea",T0+6,"deep")
	var r:=act(rec,A,"serve",T0+7,"chacha:light:jade")
	expect(ok(r) and r.get("credited")==0 and not r.has("consume"),"first guest served, no credit yet, World debit none")
	var v:=see(rec,A,T0+7)
	expect(v.served==["chacha"] and v.notes==["chacha"],"served and note recorded")
	expect(v.tea=={"light":0,"deep":1} and v.delivered=={"jade":0,"amber":1},"serve burns one tea and one cup")
	refuse(rec,B,"serve",T0+7,"chacha:light:jade","guest served once per batch")
	refuse(rec,A,"restart",T0+7,"","cannot restart after one guest")
	refuse(rec,A,"claim",T0+7,"","no claim before both guests")
	r=act(rec,B,"serve",T0+8,"xinghe:deep:amber")
	expect(ok(r) and r.get("credited")==2 and r.get("earned_now")==true,"second guest credits A and B")
	expect(see(rec,A,T0+8).earned and see(rec,B,T0+8).earned,"contributors earned")
	expect(not see(rec,C,T0+8).earned,"fire-only participant not credited")
	expect(see(rec,C,T0+8).firing.jade==0,"C's firing untouched by others' flow")
	expect(see(rec,A,T0+8).served==["chacha","xinghe"],"view served order stable")

func section_claim()->void:
	var rec:=completed_record()
	refuse(rec,D,"claim",T0+20,"","non-contributor cannot claim")
	refuse(rec,A,"claim",T0+20,"x","claim takes no arg")
	var r:=act(rec,A,"claim",T0+20)
	expect(ok(r) and r.reward==true and r.get("keepsake")==Expo.KEEPSAKE,"claim grants keepsake")
	expect(see(rec,A,T0+20).claimed and see(rec,A,T0+20).earned,"claimed shows earned too")
	var again:=refuse(rec,A,"claim",T0+20,"","claim only once")
	expect(again.reward==false,"second claim no reward")
	refuse({},A,"claim",T0,"","fresh record has nothing to claim")
	# Lifetime: a second completed batch does not re-credit A.
	act(rec,A,"restart",T0+21)
	run_batch(rec,A,T0+30)
	refuse(rec,A,"claim",T0+50,"","lifetime once even after another batch")
	expect(ok(act(rec,B,"claim",T0+50)),"B's unclaimed credit survives restarts")

func section_restart()->void:
	var rec:=completed_record()
	# Leftovers that must survive.
	act(rec,C,"join",T0+20)
	expect(ok(act(rec,C,"fire",T0+20,"amber")),"C starts firing before restart")
	make_cup(rec,B,"jade",T0+20)
	act(rec,A,"tea",T0+20,"deep")
	make_cup(rec,A,"jade",T0+20)
	act(rec,A,"deliver",T0+26)
	var before:=see(rec,B,T0+26)
	refuse(rec,D,"restart",T0+26,"","outsider cannot restart")
	refuse(rec,A,"restart",T0+26,"now","restart takes no arg")
	expect(ok(act(rec,A,"restart",T0+26)),"restart after both guests")
	var after:=see(rec,B,T0+26)
	expect(after.served==[] and after.notes==["chacha","xinghe"],"served cleared, notes persist")
	expect(after.cargo==before.cargo and after.cargo.jade==1,"private cargo preserved")
	expect(after.delivered==before.delivered and after.tea==before.tea,"leftover stocks preserved")
	expect(see(rec,C,T0+26).firing.amber>=0,"unfinished firing preserved")
	expect(after.earned==true,"unclaimed credit preserved")
	refuse(rec,A,"restart",T0+26,"","cannot restart twice")
	# Contributions after completion count for the next batch (A delivered at T0+26 before restart).
	act(rec,A,"claim",T0+26)
	run_batch(rec,D,T0+40)
	expect(see(rec,D,T0+60).earned,"next batch credits its own contributors")

func section_reconnect_and_reload()->void:
	var rec:={}
	act(rec,A,"join",T0)
	make_cup(rec,A,"jade",T0)
	act(rec,A,"fire",T0+6,"amber")
	var r:=act(rec,A,"join",T0+7)
	expect(ok(r) and r.get("rejoined")==true,"rejoin is idempotent")
	expect(see(rec,A,T0+7).cargo.jade==1 and see(rec,A,T0+7).firing.amber>0,"reconnect keeps crate and kiln")
	var parsed:Variant=JSON.parse_string(JSON.stringify(rec))
	expect(parsed is Dictionary and Expo.valid(parsed),"JSON round trip stays valid (floats)")
	var loaded:Dictionary=parsed
	expect(see(loaded,A,T0+7)==see(rec,A,T0+7),"reloaded view identical")
	expect(ok(act(loaded,A,"pack",T0+12,"amber")),"reloaded firing finishes")
	expect(ok(act(loaded,A,"deliver",T0+12)) and see(loaded,A,T0+12).delivered=={"jade":1,"amber":1},"reloaded crate delivers")

func section_bad_args()->void:
	var rec:={}
	refuse(rec,A,"join",T0,"x","join takes no arg")
	act(rec,A,"join",T0)
	refuse(rec,A,"dance",T0,"","unknown action")
	refuse(rec,"",  "join",T0,"","empty actor")
	refuse(rec," "+B,"join",T0,"","padded actor")
	for bad in ["","red","jade:1","JADE"]:
		refuse(rec,A,"fire",T0,bad,"bad fire arg "+bad)
		refuse(rec,A,"pack",T0,bad,"bad pack arg "+bad)
	for bad in ["","green","light:1"]:
		refuse(rec,A,"tea",T0,bad,"bad tea arg "+bad)
	refuse(rec,A,"deliver",T0,"x","deliver takes no arg")
	for bad in ["","chacha","chacha:light","bob:light:jade","chacha:light:jade:x","chacha:green:jade","chacha:light:red"]:
		var r:=refuse(rec,A,"serve",T0,bad,"bad serve arg "+bad)
		expect(not r.has("hint"),"malformed serve is not a hint: "+bad)
	var weird:=act(rec,A,"fire",NAN,"jade")
	expect(ok(weird) and see(rec,A,0.0).firing.jade>=0,"non-finite now is clamped")

func section_malformed()->void:
	var good:=completed_record()
	expect(Expo.valid(good),"completed record valid")
	expect(not Expo.valid(null) and not Expo.valid([]) and not Expo.valid("x"),"non-dict rejected")
	var cases:Array=[]
	var m:Dictionary
	m=good.duplicate(true); m["foreign"]=1; cases.append([m,"extra key"])
	m=good.duplicate(true); m.erase("notes"); cases.append([m,"missing key"])
	m=good.duplicate(true); m.cups.jade=-1; cases.append([m,"negative cups"])
	m=good.duplicate(true); m.cups.jade=1.5; cases.append([m,"fractional cups"])
	m=good.duplicate(true); m.cups.ruby=1; cases.append([m,"unknown cup colour"])
	m=good.duplicate(true); m.tea.light=Expo.MAX_STOCK+1; cases.append([m,"tea over cap"])
	m=good.duplicate(true); m.served=["chacha","chacha"]; cases.append([m,"duplicate served"])
	m=good.duplicate(true); m.served=["stranger"]; m.notes=["stranger"]; cases.append([m,"unknown guest"])
	m=good.duplicate(true); m.notes=[]; cases.append([m,"served without note"])
	m=good.duplicate(true); m.batch=[D]; cases.append([m,"batch member not joined"])
	m=good.duplicate(true); m.claimed=[A]; cases.append([m,"earned and claimed overlap"])
	m=good.duplicate(true); m.crews[A].cargo.jade="1"; cases.append([m,"string cargo"])
	m=good.duplicate(true); m.crews[A].firing.jade=-2; cases.append([m,"bad firing start"])
	m=good.duplicate(true); m.crews[A].firing.erase("amber"); cases.append([m,"missing slot"])
	m=good.duplicate(true); m.crews[A]["note"]=1; cases.append([m,"extra crew key"])
	m=good.duplicate(true); m.crews[""]=good.crews[A].duplicate(true); cases.append([m,"empty crew id"])
	m=good.duplicate(true); m.earned=[A,A]; cases.append([m,"duplicate earned"])
	m=good.duplicate(true); m.crews[A].firing.jade=INF; cases.append([m,"infinite firing"])
	for c in cases:
		expect(not Expo.valid(c[0]),"reject "+String(c[1]))
		var copy:Dictionary=(c[0] as Dictionary).duplicate(true)
		var r:Dictionary=Expo.apply(c[0],A,"join",T0,"")
		expect(r.get("ok")==false and c[0]==copy,"apply refuses malformed: "+String(c[1]))
		expect(Expo.view(c[0],A,T0).joined==false,"view degrades on malformed: "+String(c[1]))

# ---------- fixtures ----------

## A and B complete one batch; both earned, nobody claimed.
func completed_record()->Dictionary:
	var rec:={}
	for id in [A,B]:
		act(rec,id,"join",T0)
	make_cup(rec,A,"jade",T0)
	make_cup(rec,B,"amber",T0)
	act(rec,A,"deliver",T0+6)
	act(rec,B,"deliver",T0+6)
	act(rec,A,"tea",T0+6,"light")
	act(rec,B,"tea",T0+6,"deep")
	expect(ok(act(rec,A,"serve",T0+7,"chacha:light:jade")),"fixture serve chacha")
	expect(ok(act(rec,B,"serve",T0+7,"xinghe:deep:amber")),"fixture serve xinghe")
	return rec

## id joins and single-handedly completes a batch from scratch.
func run_batch(rec:Dictionary,id:String,t:float)->void:
	act(rec,id,"join",t)
	make_cup(rec,id,"jade",t)
	make_cup(rec,id,"amber",t)
	act(rec,id,"deliver",t+6)
	act(rec,id,"tea",t+6,"light")
	act(rec,id,"tea",t+6,"deep")
	expect(ok(act(rec,id,"serve",t+7,"chacha:light:jade")),"batch serve chacha")
	expect(ok(act(rec,id,"serve",t+7,"xinghe:deep:amber")),"batch serve xinghe")
