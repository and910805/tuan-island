extends SceneTree
## Regression suite for res://scripts/jibei_weir_day.gd (pure module).
const Music=preload("res://scripts/scene_music.gd")
const Weir=preload("res://scripts/jibei_weir_day.gd")
var checks:=0
var failures:=0

func expect(value:bool,message:String)->void:
	checks+=1
	if not value:
		failures+=1
		push_error("FAIL "+message)

func finish()->void:
	print("JIBEI_WEIR_DAY_TESTS checks=%d failures=%d"%[checks,failures])
	quit(int(failures>0 or checks==0))

func _initialize()->void:
	contract()
	gates()
	stations()
	watch_claim()
	restart_late()
	atomic()
	validation()
	var soundtrack:=load("res://assets/music/jibei.ogg") as AudioStreamOggVorbis
	expect(Music.track_for("jibei",720.0)=="jibei" and Music.track_for("home",720.0)=="home","Jibei selects its own soundtrack")
	expect(soundtrack!=null and absf(soundtrack.get_length()-54.86)<0.5,"Original coastal audio loop imports")
	finish()

func ok(rec:Dictionary,actor:String,kind:String,model:bool=false,arg:String="")->bool:
	return Weir.apply(rec,actor,kind,model,arg).ok==true

func fill(rec:Dictionary,actor:String)->void:
	for i in 3:
		expect(ok(rec,actor,"inspect",i==1,str(i)),"fill %d"%i)

func contract()->void:
	expect(Weir.KEY=="jibei_weir_day" and Weir.ACTION=="jibei_weir_day" and Weir.VIEW_KEY=="own_jibei_weir_day","keys")
	expect(Weir.KEEPSAKE=="weir_scene_tray" and Weir.KEEPSAKE_NAME=="小石滬景盤","keepsake")
	expect(Weir.ACTIONS==["join","inspect","watch","claim","restart"],"actions")
	var f:=Weir.fresh()
	expect(Weir.valid(f) and Weir.valid(null),"fresh valid")
	var v:=Weir.view(f,"a",false)
	expect(v.keys().size()==6 and v.joined==false and v.model==false and v.stage=="idle" and v.stations==["","",""] and v.earned==false and v.claimed==false,"fresh view")
	expect(Weir.view(null,"a",true).model==true and Weir.view("junk","a",true).stage=="idle","view fallback")
	expect(not Weir.apply(f,"a","bogus",false).has("zzz") and not ok(f,"a","bogus"),"unknown kind")

func gates()->void:
	var r:=Weir.fresh()
	expect(not ok(r,"a","inspect",false,"0") and not ok(r,"a","watch") and not ok(r,"a","claim") and not ok(r,"a","restart"),"must join first")
	expect(r==Weir.fresh(),"refusals leave record")
	expect(not ok(r,"","join"),"empty actor")
	expect(ok(r,"a","join") and not ok(r,"a","join"),"join once")
	expect(Weir.view(r,"a",false).joined and not Weir.view(r,"b",false).joined,"joined per actor")
	for bad in ["","3","-1","x","1.0"," 1","01"]:
		expect(not ok(r,"a","inspect",false,bad),"bad arg '%s'"%bad)
	expect(not ok(r,"a","watch") and not ok(r,"a","restart") and not ok(r,"a","claim"),"early actions refused")
	var m:=Weir.apply(r,"a","claim",false)
	expect(m.ok==false and m.message is String and m.reward=={},"refusal shape")

func stations()->void:
	var r:=Weir.fresh()
	ok(r,"a","join")
	ok(r,"b","join")
	expect(ok(r,"a","inspect",false,"0") and Weir.view(r,"a",false).stage=="survey" and r.stations==["field","",""],"field entry")
	expect(not ok(r,"b","inspect",true,"0") and not ok(r,"b","inspect",false,"0"),"duplicate refused in either mode")
	expect(r.stations==["field","",""],"duplicate leaves entry")
	expect(ok(r,"b","inspect",true,"2") and r.stations==["field","","model"],"model entry; switching keeps progress")
	expect(ok(r,"a","inspect",false,"1") and Weir.view(r,"a",true).stage=="ready","ready after 3")
	expect(Weir.view(r,"b",true).stations==["field","field","model"] and Weir.view(r,"b",true).model==true,"shared stations")
	expect(not ok(r,"a","inspect",false,"1") and not ok(r,"a","inspect",true,"2"),"no entries when full")
	# view is a copy
	var v:=Weir.view(r,"a",false)
	v.stations[0]="x"
	expect(r.stations[0]=="field","view stations copied")
	# identity never in view
	for key in v.keys():
		expect(not (v[key] is String and (v[key]=="a" or v[key]=="b")),"no identity in view")
	expect(not str(v).contains("\"a\"") and not str(v).contains("\"b\""),"no actor string in view")

func watch_claim()->void:
	var r:=Weir.fresh()
	for who in ["a","b","c","d"]:ok(r,who,"join")
	ok(r,"a","inspect",false,"0")
	ok(r,"b","inspect",true,"1")
	expect(not ok(r,"c","watch"),"watch needs 3 credits")
	ok(r,"a","inspect",false,"2")
	expect(Weir.view(r,"c",false).earned==false,"not earned yet")
	expect(not ok(r,"z","watch"),"outsider cannot watch")
	expect(ok(r,"c","watch") and Weir.view(r,"c",false).stage=="watched","watch")
	expect(not ok(r,"c","watch") and not ok(r,"d","watch"),"watch once")
	expect(Weir.view(r,"a",false).earned and Weir.view(r,"b",false).earned and Weir.view(r,"c",false).earned,"contributors and watcher earn")
	expect(not Weir.view(r,"d",false).earned and not ok(r,"d","claim"),"bystander does not earn")
	expect(not ok(r,"d","inspect",false,"0"),"no inspect after watched")
	var c:=Weir.apply(r,"a","claim",false)
	expect(c.ok==true and c.reward.item=="weir_scene_tray" and c.reward.name=="小石滬景盤" and c.reward.count==1,"claim reward")
	expect(Weir.view(r,"a",false).claimed and not Weir.view(r,"b",false).claimed,"claimed per actor")
	var again:=Weir.apply(r,"a","claim",false)
	expect(again.ok==false and again.reward=={},"claim once")
	expect(ok(r,"b","claim") and ok(r,"c","claim"),"others claim")
	expect(Weir.valid(r),"valid after flow")

func restart_late()->void:
	var r:=Weir.fresh()
	ok(r,"a","join")
	fill(r,"a")
	ok(r,"a","watch")
	ok(r,"a","claim")
	expect(not ok(r,"late","restart"),"late not joined yet")
	ok(r,"late","join")
	expect(ok(r,"late","restart") and Weir.view(r,"late",false).stage=="survey" and Weir.view(r,"late",false).stations==["","",""],"restart resets stations")
	expect(Weir.view(r,"a",false).earned and Weir.view(r,"a",false).claimed and Weir.view(r,"a",false).joined,"awards and membership preserved")
	expect(not ok(r,"a","claim"),"no second lifetime claim after restart")
	expect(not ok(r,"a","restart"),"restart only after watched")
	fill(r,"late")
	expect(not Weir.view(r,"a",false).stage=="idle" and ok(r,"late","watch"),"late participant completes")
	expect(Weir.view(r,"late",false).earned and ok(r,"late","claim") and not ok(r,"late","claim"),"late participant claims once")
	expect(Weir.valid(r),"valid after second round")

func atomic()->void:
	var r:=Weir.fresh()
	ok(r,"a","join")
	ok(r,"a","inspect",false,"1")
	var before:=r.duplicate(true)
	ok(r,"a","inspect",true,"1")
	ok(r,"a","join")
	ok(r,"a","watch")
	ok(r,"a","claim")
	ok(r,"a","restart")
	ok(r,"a","inspect",false,"9")
	expect(r==before,"failures change nothing")
	# a corrupt record is refused and left alone
	var bad:={"watched":false,"stations":["field","",""],"members":["a"],"contributors":[],"earned":[],"claimed":[]}
	var keep:=bad.duplicate(true)
	expect(not ok(bad,"a","inspect",false,"1") and bad==keep,"corrupt record untouched")
	expect(Weir.view(bad,"a",false).stage=="idle","view of corrupt record falls back")
	var empty:={}
	expect(not ok(empty,"a","join") and empty.is_empty(),"empty dict refused")

func validation()->void:
	var r:=Weir.fresh()
	ok(r,"a","join")
	ok(r,"b","join")
	fill(r,"a")
	ok(r,"b","watch")
	ok(r,"a","claim")
	# JSON round trip
	var json:=JSON.new()
	expect(json.parse(JSON.stringify(r))==OK,"json parses")
	var loaded:Variant=json.data
	expect(loaded is Dictionary and Weir.valid(loaded) and loaded==r,"valid after round trip")
	expect(Weir.view(loaded,"a",false).claimed and Weir.view(loaded,"b",false).earned,"view after reload")
	expect(Weir.apply(loaded,"b","claim",false).ok==true,"apply after reload")
	# bad JSON through the instance parser, so no engine error is logged
	var broken:=JSON.new()
	expect(broken.parse("{\"watched\":")!=OK,"truncated json rejected")
	var wrong:=JSON.new()
	expect(wrong.parse("[1,2,")!=OK,"bad array json")
	expect(Weir.valid(Weir.fresh()),"fresh valid")
	var base:=Weir.fresh()
	var bad:Array=[]
	for k in Weir.RECORD_KEYS:
		var m:=base.duplicate(true)
		m.erase(k)
		bad.append(m)
	var extra:=base.duplicate(true)
	extra["more"]=1
	bad.append(extra)
	var patches:Array=[
		{"watched":"no"},{"watched":1},{"watched":null},
		{"stations":["","",""," "]},{"stations":["",""]},{"stations":["","","x"]},{"stations":"abc"},{"stations":[1,"",""]},{"stations":[null,"",""]},
		{"members":"a"},{"members":[""]},{"members":["a","a"]},{"members":[1]},
		{"members":["a"],"contributors":["b"],"stations":["field","",""]},
		{"members":["a"],"earned":["b"]},
		{"members":["a"],"earned":[],"claimed":["a"]},
		{"watched":true},
		{"members":["a"],"contributors":["a"]},
		{"members":["a"],"stations":["field","",""]},
		{"contributors":{}},
	]
	for p in patches:
		var m:=base.duplicate(true)
		for k in p.keys():m[k]=p[k]
		bad.append(m)
	bad.append_array([{},[],"x",5,true,1.5])
	for i in bad.size():
		expect(not Weir.valid(bad[i]),"invalid record %d"%i)
	expect(Weir.valid({"watched":true,"stations":["field","model","field"],"members":["a"],"contributors":["a"],"earned":["a"],"claimed":["a"]}),"good full record")
	expect(Weir.valid({"watched":false,"stations":["","",""],"members":["a"],"contributors":[],"earned":["a"],"claimed":[]}),"restarted record valid")
