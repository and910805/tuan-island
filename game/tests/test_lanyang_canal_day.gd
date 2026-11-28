extends SceneTree
## Regression suite for res://scripts/lanyang_canal_day.gd (pure module).
const Canal=preload("res://scripts/lanyang_canal_day.gd")
var checks:=0
var failures:=0

func expect(value:bool,message:String)->void:
	checks+=1
	if not value:
		failures+=1
		push_error("FAIL "+message)

func finish()->void:
	print("LANYANG_CANAL_DAY_TESTS checks=%d failures=%d"%[checks,failures])
	quit(int(failures>0 or checks==0))

func _initialize()->void:
	contract()
	calendar()
	ordered_shared()
	replay()
	claims()
	rotation()
	validation()
	finish()

func at(day:int,minute:int,year:int=0)->float:
	return float((year*56+day)*1440+minute)

func ok(rec:Dictionary,actor:String,extra:String,t:float)->bool:
	var r:=Canal.apply(rec,actor,extra,t)
	if r.ok==true:
		rec.clear()
		rec.merge(r.state)
	return r.ok==true

func contract()->void:
	expect(Canal.ACTION=="lanyang_canal_day" and Canal.PUBLIC_KEY=="lanyang_canal_day_public" and Canal.VIEW_KEY=="own_lanyang_canal_day","keys")
	expect(Canal.REWARD=="lanyang_sluice_model" and Canal.TITLE=="宜蘭・春圳開水日","reward/title")
	expect(Canal.valid(null) and Canal.valid({}),"empty valid")

func calendar()->void:
	expect(Canal.calendar(at(3,600)).phase=="upcoming","upcoming")
	expect(Canal.calendar(at(4,0)).phase=="invite" and Canal.calendar(at(4,1300)).phase=="invite","invite day")
	expect(Canal.calendar(at(5,539)).phase=="invite","invite before 09:00 on event day")
	expect(Canal.calendar(at(5,540)).phase=="open" and Canal.calendar(at(5,1379)).phase=="open","open")
	expect(Canal.calendar(at(5,1380)).phase=="closed","closed night")
	expect(Canal.calendar(at(6,540)).phase=="replay" and Canal.calendar(at(7,1139)).phase=="replay","replay")
	expect(Canal.calendar(at(6,1140)).phase=="closed" and Canal.calendar(at(8,600)).phase=="closed","replay closed")
	expect(Canal.calendar(at(5,600,3)).year==3 and Canal.calendar(at(5,600,3)).phase=="open","year index")

func ordered_shared()->void:
	var r:={}
	expect(not ok(r,"a","gate:0",at(5,500)) and not ok(r,"a","gate:0",at(4,600)),"no opening before 09:00")
	expect(not ok(r,"a","gate:1",at(5,600)),"gate 2 needs gate 1")
	var msg:=String(Canal.apply(r,"a","gate:2",at(5,600)).message)
	expect(msg.contains("依序"),"order message zh-TW")
	expect(ok(r,"a","gate:0",at(5,600)) and not ok(r,"a","gate:0",at(5,601)),"gate once")
	expect(not ok(r,"b","gate:2",at(5,610)),"cannot skip for others")
	expect(ok(r,"b","gate:1",at(5,620)),"another actor continues shared")
	var pub:=Canal.shared_view(r,at(5,630))
	expect(pub.marks==[600,620,-1] and pub.count==2 and pub.next_gate==2 and pub.complete==false,"public flow timestamps")
	expect(not str(pub).contains("\"a\"") and not str(pub).contains("\"b\""),"public has no identity")
	expect(not ok(r,"c","gate:0",at(5,1380)) and not ok(r,"c","gate:2",at(5,1400)),"closed night")
	expect(ok(r,"c","gate:2",at(5,700)),"third gate")
	pub=Canal.shared_view(r,at(5,800))
	expect(pub.complete and pub.next_gate==3 and pub.watching==false,"all open")
	expect(Canal.shared_view(r,at(5,1150)).watching and Canal.shared_view(r,at(5,1380)).watching==false,"evening show window")
	var empty:={}
	expect(Canal.shared_view(empty,at(5,1150)).watching and Canal.shared_view(empty,at(5,1150)).count==0,"watch without completion")
	for bad in ["","3","-1","x"," 1"]:
		expect(not ok(r,"a",bad,at(5,700)),"bad extra '%s'"%bad)
	var before:=r.duplicate(true)
	ok(r,"a","gate:0",at(5,700))
	expect(r==before,"failure leaves record")

func replay()->void:
	var r:={}
	expect(not ok(r,"a","gate:0",at(6,500)) and not ok(r,"a","gate:0",at(6,1140)),"replay window")
	expect(not ok(r,"a","gate:1",at(6,600)) and ok(r,"a","gate:0",at(6,600)) and ok(r,"a","gate:1",at(6,610)),"personal ordered")
	var v:=Canal.view(r,"a",at(6,620))
	expect(v.phase=="replay" and v.marks==[600,610,-1] and v.next_gate==2 and v.can_claim==false,"personal view")
	var w:=Canal.view(r,"b",at(6,620))
	expect(w.marks==[-1,-1,-1] and w.next_gate==0,"others independent")
	expect(Canal.shared_view(r,at(6,620)).count==0,"replay does not touch shared")
	expect(ok(r,"a","gate:2",at(6,700)) and Canal.view(r,"a",at(6,701)).can_claim,"replay finisher can claim")
	expect(not Canal.view(r,"b",at(6,701)).can_claim and not ok(r,"b","claim",at(6,701)),"others cannot")

func claims()->void:
	var r:={}
	ok(r,"a","gate:0",at(5,600))
	expect(not Canal.view(r,"a",at(5,610)).can_claim and not ok(r,"a","claim",at(5,610)),"no claim before all gates")
	ok(r,"b","gate:1",at(5,610))
	ok(r,"a","gate:2",at(5,620))
	expect(Canal.view(r,"a",at(5,630)).can_claim and Canal.view(r,"b",at(5,630)).can_claim,"every contributor after all gates")
	expect(not Canal.view(r,"z",at(5,630)).can_claim and not ok(r,"z","claim",at(5,630)),"bystander cannot")
	var c:=Canal.apply(r,"a","claim",at(5,640))
	expect(c.ok and c.reward.item=="lanyang_sluice_model" and c.reward.count==1,"reward")
	r=c.state
	expect(Canal.view(r,"a",at(5,650)).claimed and not Canal.view(r,"a",at(5,650)).can_claim,"claimed view")
	expect(not ok(r,"a","claim",at(5,650)),"claim once")
	expect(ok(r,"b","claim",at(7,300)),"claim later")
	# replay finisher who is also awarded cannot claim again
	for i in 3:ok(r,"a","gate:%d"%i,at(6,600+i))
	expect(not ok(r,"a","claim",at(6,700)),"lifetime single award")

func rotation()->void:
	var r:={}
	for i in 3:ok(r,"a","gate:%d"%i,at(5,600+i))
	ok(r,"a","claim",at(5,700))
	expect(Canal.shared_view(r,at(5,600,1)).count==0 and Canal.shared_view(r,at(5,600,1)).year==1,"next year fresh view")
	expect(not ok(r,"a","claim",at(6,600,1)),"old eligibility gone")
	expect(ok(r,"a","gate:0",at(5,600,1)) and r.year==1 and r.gates==[600,-1,-1],"year rolls")
	expect(r.awarded==["a"],"awards survive rotation")
	for i in range(1,3):ok(r,"a","gate:%d"%i,at(5,600+i,1))
	expect(Canal.view(r,"a",at(5,700,1)).claimed and not ok(r,"a","claim",at(5,700,1)),"no second award in new year")
	expect(not ok(r,"a","gate:0",at(5,600,0)),"stale time refused")

func validation()->void:
	var r:={}
	for i in 3:ok(r,"a","gate:%d"%i,at(5,600+i))
	ok(r,"a","claim",at(5,700))
	ok(r,"b","gate:0",at(6,600))
	var json:=JSON.new()
	expect(json.parse(JSON.stringify(r))==OK,"json parses")
	var loaded:Variant=json.data
	expect(Canal.valid(loaded),"valid after round trip")
	expect(Canal.view(loaded,"a",at(6,610)).claimed and Canal.view(loaded,"b",at(6,610)).marks==[600,-1,-1],"view after reload")
	expect(Canal.apply(loaded,"b","gate:1",at(6,620)).ok==true,"apply after reload")
	var good:={"year":0,"gates":[1,-1,-1],"contributors":["a"],"personal":{},"awarded":[]}
	expect(Canal.valid(good),"good record")
	var patches:Array=[
		{"year":-5},{"year":"0"},{"year":0.5},{"year":true},{"year":1e30},
		{"gates":[-1,5,-1]},{"gates":[1,2]},{"gates":[1,-1,"x"]},{"gates":[1,1500,-1]},{"gates":"abc"},
		{"contributors":[]},{"contributors":["a","a"]},{"contributors":[""]},{"contributors":[1]},{"contributors":"a"},
		{"personal":[]},{"personal":{"":[1,-1,-1]}},{"personal":{"b":[-1,3,-1]}},{"personal":{"b":[1]}},
		{"awarded":["x","x"]},{"awarded":"x"},{"awarded":[null]},
	]
	for p in patches:
		var m:=good.duplicate(true)
		for k in p.keys():m[k]=p[k]
		expect(not Canal.valid(m),"invalid %s"%str(p))
	var missing:=good.duplicate(true)
	missing.erase("awarded")
	var extra:=good.duplicate(true)
	extra["more"]=1
	expect(not Canal.valid(missing) and not Canal.valid(extra),"keys exact")
	for junk in [[],"x",5,true,1.5]:
		expect(not Canal.valid(junk),"junk %s"%str(junk))
	var bad:={"year":0,"gates":[-1,5,-1],"contributors":[],"personal":{},"awarded":[]}
	var keep:=bad.duplicate(true)
	var res:=Canal.apply(bad,"a","gate:0",at(5,600))
	expect(res.ok==false and bad==keep and res.state==keep and res.message is String and res.reward=={},"corrupt refused untouched")
	expect(Canal.view(bad,"a",at(5,600)).marks==[-1,-1,-1],"corrupt view falls back")
	expect(not ok({},"","gate:0",at(5,600)),"empty actor")
