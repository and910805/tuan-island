extends SceneTree
## Rules suite for res://scripts/flower_parade.gd (Chapter 19 田尾花車散步日), tested through its
## public contract only: constants, calendar, fresh, valid, view, apply.
## Pure: no world, no files, no clock.
const Parade=preload("res://scripts/flower_parade.gd")
const DAY:=1440.0
const A:="parade-alpha-4c1e"
const B:="parade-beta-8d2f"
const C:="parade-gamma-0a7b"
const D:="parade-delta-6e93"
const VIEW_KEYS:=["joined","calendar","batch_year","batch_theme","needs","flowers","starter","stage","progress","can_start","earned","claimed"]
var checks:=0
var failures:=0

func expect(value:bool,message:String)->void:
	checks+=1
	if not value:
		failures+=1
		push_error("FAIL "+message)

func finish()->void:
	print("FLOWER_PARADE_TESTS checks=%d failures=%d"%[checks,failures])
	quit(int(failures>0 or checks==0))

## Game time for 1-based year / day of year / minute of day.
static func T(year:int,day:int,minute:float=600.0)->float:
	return (float(year-1)*56.0+float(day-1))*DAY+minute

func act(rec:Dictionary,who:String,kind:String,now:float,arg:String="")->Dictionary:
	var r:Variant=Parade.apply(rec,who,kind,now,arg)
	expect(r is Dictionary,"apply returns a Dictionary (%s)"%kind)
	var out:Dictionary=r if r is Dictionary else {}
	expect(out.get("ok") is bool and out.get("reward") is bool,"result has bool ok and reward (%s)"%kind)
	expect(out.get("message") is String and String(out.get("message",""))!="","result has a message (%s)"%kind)
	expect(not JSON.stringify(out).contains("parade-"),"result names no actor (%s)"%kind)
	if bool(out.get("ok",false)):
		expect(valid_after(rec),"record stays valid after ok %s"%kind)
	return out

func valid_after(rec:Dictionary)->bool:
	return Parade.valid(rec) and Parade.valid(JSON.parse_string(JSON.stringify(rec)))

func ok(rec:Dictionary,who:String,kind:String,now:float,arg:String,label:String)->Dictionary:
	var r:=act(rec,who,kind,now,arg)
	expect(bool(r.get("ok",false)),"%s (got '%s')"%[label,str(r.get("message",""))])
	expect(r.has("consume")==(kind=="add") and r.has("grant")==(kind in ["claim","starter"]),"%s: consume only on add, grant only on claim / starter"%label)
	return r

func fails(rec:Dictionary,who:String,kind:String,now:float,arg:String,label:String,message:String="")->void:
	var before:=var_to_bytes(rec)
	var r:=act(rec,who,kind,now,arg)
	expect(not bool(r.get("ok",true)),label+" is refused")
	expect(message=="" or r.get("message")==message,"%s: message '%s' (got '%s')"%[label,message,str(r.get("message",""))])
	expect(not r.has("consume") and not r.has("grant") and r.get("reward")==false,label+": no consume, grant or reward")
	expect(var_to_bytes(rec)==before,label+" leaves the record byte-identical")

func V(rec:Dictionary,who:String,now:float)->Dictionary:
	return Parade.view(rec,who,now)

func _init()->void:
	section_contract()
	section_calendar()
	section_fresh_view()
	section_locked()
	section_journey()
	section_start_window()
	section_starter()
	section_credit_rules()
	section_year_change()
	section_privacy()
	section_validation()
	section_bad_input()
	finish()

# ----------------------------------------------------------------- contract --

func section_contract()->void:
	expect(Parade.KEY=="flower_parade" and Parade.ACTION=="flower_parade" and Parade.VIEW_KEY=="own_flower_parade","KEY / ACTION / VIEW_KEY")
	expect(Parade.KEEPSAKE=="flower_cart_mini" and Parade.KEEPSAKE_NAME=="換花小推車","keepsake id and name")
	expect(Parade.FLOWERS==["bluebell","orange_blossom","chime_herb"],"FLOWERS")
	expect(Parade.ACTIONS==["join","starter","add","start","watch","claim","restart"],"ACTIONS")
	expect(Parade.NEEDS=={"color":{"bluebell":1,"orange_blossom":1},"scent":{"orange_blossom":1,"chime_herb":1},"wind":{"bluebell":1,"chime_herb":1}},"NEEDS per theme")
	expect(Parade.fresh()=={} and Parade.valid(Parade.fresh()),"fresh is {} and valid")

# ----------------------------------------------------------------- calendar --

func section_calendar()->void:
	for day in range(1,57):
		var c:=Parade.calendar(T(1,day))
		var want:="upcoming" if day<=11 else ("open" if day<=14 else "replay")
		expect(c.get("phase")==want,"day %d is %s (got %s)"%[day,want,str(c.get("phase"))])
		expect(c.get("year") is int and c.get("year")==1,"day %d is year 1"%day)
	expect(Parade.calendar(T(1,11,1439.9)).phase=="upcoming" and Parade.calendar(T(1,12,0.0)).phase=="open","open begins at midnight into spring 12")
	expect(Parade.calendar(T(1,14,1439.9)).phase=="open" and Parade.calendar(T(1,15,0.0)).phase=="replay","replay begins at midnight after spring 14")
	expect(Parade.calendar(T(2,1,0.0)).year==2 and Parade.calendar(T(2,1,0.0)).phase=="upcoming","year 2 day 1 is upcoming again")
	var want_theme:=["color","scent","wind","color","scent","wind"]
	for y in range(1,7):
		var c:=Parade.calendar(T(y,12))
		expect(c.theme==want_theme[y-1],"year %d theme %s"%[y,want_theme[y-1]])
		expect(c.name is String and String(c.name)!="" and c.name==Parade.NAMES[c.theme],"year %d has a name"%y)
		expect(c.keys().size()==4 and c.has("year") and c.has("phase") and c.has("theme") and c.has("name"),"calendar has exactly year/phase/theme/name")
	for bad:float in [-5.0,NAN,INF,-INF]:
		expect(Parade.calendar(bad).year==1 and Parade.calendar(bad).phase=="upcoming","calendar(%s) clamps to day 1"%str(bad))

# --------------------------------------------------------------- fresh view --

func section_fresh_view()->void:
	var v:=V({},A,T(1,12))
	expect(v.keys().size()==VIEW_KEYS.size(),"view has exactly the documented keys")
	for k:String in VIEW_KEYS:
		expect(v.has(k),"view has "+k)
	expect(v.joined==false and v.starter==false and v.earned==false and v.claimed==false,"fresh: not joined, no starter, nothing earned")
	expect(v.stage=="idle" and v.progress==0.0 and v.progress is float,"fresh: idle, progress 0.0")
	expect(v.needs=={"bluebell":1,"orange_blossom":1} and v.flowers=={"bluebell":0,"orange_blossom":0},"fresh year 1: color needs, flowers same keys at 0")
	expect(v.batch_year==1 and v.batch_theme=="color","fresh batch follows the calendar")
	expect(V({},A,T(2,20)).needs=={"orange_blossom":1,"chime_herb":1},"fresh year 2: scent needs")
	expect(V({},A,T(3,20)).needs=={"bluebell":1,"chime_herb":1},"fresh year 3: wind needs")

# ------------------------------------------------------------------- locked --

func section_locked()->void:
	var rec:={}
	for day in [1,5,11]:
		fails(rec,A,"join",T(1,day,1200.0),"","join on upcoming day %d"%day,Parade.LOCKED)
	ok(rec,A,"join",T(1,12),"","join on spring 12")
	for kind in ["starter","start","restart"]:
		fails(rec,A,kind,T(2,3,1200.0),"","%s while upcoming"%kind,Parade.LOCKED)
	fails(rec,A,"add",T(2,3,1200.0),"orange_blossom","add while upcoming",Parade.LOCKED)
	fails(rec,B,"join",T(2,11,1439.0),"","join on year 2 day 11",Parade.LOCKED)

# ------------------------------------------------------------------ journey --

func section_journey()->void:
	var rec:={}
	var t0:=T(1,12,600.0)
	ok(rec,A,"join",t0,"","alpha joins")
	fails(rec,A,"join",t0,"","alpha joins twice",Parade.ALREADY_JOINED)
	ok(rec,B,"join",t0,"","beta joins")
	fails(rec,C,"add",t0,"bluebell","non-member add",Parade.NOT_JOINED)
	var r:=ok(rec,A,"add",t0,"bluebell","alpha adds bluebell")
	expect(r.consume=={"bluebell":1} and r.reward==false,"add consumes exactly one bluebell")
	expect(V(rec,A,t0).stage=="decorating" and V(rec,A,t0).flowers=={"bluebell":1,"orange_blossom":0},"decorating with one bluebell")
	fails(rec,B,"add",t0,"bluebell","duplicate bluebell",Parade.DUPLICATE)
	fails(rec,B,"add",t0,"chime_herb","chime herb is not a color need",Parade.NOT_NEEDED)
	fails(rec,B,"start",t0,"","start while decorating",Parade.NOT_READY)
	fails(rec,B,"watch",t0,"","watch before start",Parade.NOT_STARTED)
	fails(rec,B,"restart",t0,"","restart before celebration",Parade.NOT_CELEBRATED)
	r=ok(rec,B,"add",t0,"orange_blossom","beta adds orange blossom")
	expect(r.consume=={"orange_blossom":1},"consume names the added flower")
	expect(V(rec,A,t0).stage=="ready","full batch is ready")
	fails(rec,A,"add",t0,"orange_blossom","add when full (duplicate)",Parade.DUPLICATE)
	fails(rec,A,"start",T(1,12,1019.0),"","start at 16:59 on an open day",Parade.NOT_TIME)
	var go:=T(1,12,1020.0)
	ok(rec,A,"start",go,"","alpha starts at 17:00")
	fails(rec,B,"start",go+1.0,"","second start",Parade.ROLLING)
	fails(rec,B,"add",go+1.0,"bluebell","add while rolling",Parade.BUSY)
	var last:=-1.0
	var smooth:=true
	for i in range(0,101):
		var p:float=V(rec,A,go+float(i)*0.1).progress
		if p<last or p<0.0 or p>1.0:smooth=false
		last=p
	expect(smooth and is_equal_approx(V(rec,A,go+5.0).progress,0.5) and is_equal_approx(V(rec,A,go+2.5).progress,0.25),"progress rises continuously 0→1 over ten minutes")
	expect(V(rec,A,go+9.99).stage=="rolling" and V(rec,A,go+10.0).stage=="arrived" and V(rec,A,go+10.0).progress==1.0,"rolling until ten full minutes, then arrived")
	expect(V(rec,A,go-50.0).progress==0.0,"a clock before the start reads progress 0")
	fails(rec,A,"watch",go+9.99,"","watch before arrival",Parade.STILL_ROLLING)
	fails(rec,C,"watch",go+10.0,"","non-member watch",Parade.NOT_JOINED)
	ok(rec,C,"join",go+10.0,"","gamma joins late")
	ok(rec,C,"watch",go+10.0,"","gamma watches the arrival")
	expect(V(rec,C,go+10.0).stage=="celebrated" and V(rec,C,go+20.0).progress==1.0,"celebrated stays at progress 1")
	for who in [A,B,C]:
		expect(V(rec,who,go+11.0).earned and not V(rec,who,go+11.0).claimed,"%s earned (contributor / launcher / watcher)"%who)
	ok(rec,D,"join",go+11.0,"","delta joins after the watch")
	expect(not V(rec,D,go+11.0).earned,"delta did not watch: not earned")
	fails(rec,D,"claim",go+11.0,"","delta claims without credit",Parade.NOT_EARNED)
	ok(rec,D,"watch",go+12.0,"","delta watches late")
	expect(V(rec,D,go+12.0).earned,"a late watcher of a qualifying celebrated cart is credited")
	r=ok(rec,A,"claim",go+12.0,"","alpha claims")
	expect(r.reward==true and r.grant=={"flower_cart_mini":1},"claim rewards one flower_cart_mini")
	fails(rec,A,"claim",go+13.0,"","alpha claims twice",Parade.ALREADY_CLAIMED)
	ok(rec,A,"restart",go+13.0,"","alpha restarts after celebration")
	expect(V(rec,B,go+13.0).stage=="idle" and V(rec,B,go+13.0).earned and not V(rec,B,go+13.0).claimed,"restart keeps beta's unclaimed credit")
	r=ok(rec,B,"claim",go+14.0,"","beta claims after restart")
	expect(r.reward==true,"beta's retained credit pays out")
	fails(rec,A,"restart",go+14.0,"","restart of an idle batch",Parade.NOT_CELEBRATED)
	# Lifetime unique: alpha contributes and watches a second parade, still no second keepsake.
	var t2:=T(1,20,300.0)
	ok(rec,A,"add",t2,"bluebell","second batch: alpha bluebell")
	ok(rec,A,"add",t2,"orange_blossom","second batch: alpha orange blossom")
	ok(rec,A,"start",t2,"","second batch starts in replay at 05:00")
	ok(rec,A,"watch",t2+10.0,"","second batch watched")
	fails(rec,A,"claim",t2+11.0,"","alpha second lifetime claim",Parade.ALREADY_CLAIMED)
	expect(V(rec,A,t2+11.0).claimed and V(rec,A,t2+11.0).earned,"alpha shows earned and claimed")

# ------------------------------------------------------------- start window --

func section_start_window()->void:
	var cases:={T(1,12,0.0):false,T(1,12,1019.99):false,T(1,12,1020.0):true,T(1,12,1439.9):true,
		T(1,13,600.0):false,T(1,13,1100.0):true,T(1,14,1439.9):true,T(1,15,0.0):true,T(1,30,3.0):true,T(1,56,1439.0):true,
		T(2,1,1200.0):false,T(2,11,1300.0):false}
	for t:float in cases:
		expect(Parade.start_window(t)==cases[t] and V({},A,t).can_start==cases[t],"start window at %.2f is %s"%[t,str(cases[t])])
		var rec:={}
		ok(rec,A,"join",T(1,12),"","window setup join")
		ok(rec,A,"add",T(1,12),"bluebell","window setup bluebell")
		ok(rec,A,"add",T(1,12),"orange_blossom","window setup orange blossom")
		if cases[t]:
			ok(rec,A,"start",t,"","start at %.2f"%t)
		else:
			fails(rec,A,"start",t,"","start at %.2f"%t)

# ------------------------------------------------------------------ starter --

func section_starter()->void:
	var rec:={}
	var t:=T(1,13,700.0)
	fails(rec,A,"starter",t,"","starter before joining",Parade.NOT_JOINED)
	ok(rec,A,"join",t,"","alpha joins")
	ok(rec,B,"join",t,"","beta joins")
	ok(rec,B,"add",t,"orange_blossom","beta brings an orange blossom")
	var r:=ok(rec,A,"starter",t,"","alpha takes the starter basket")
	expect(r.grant=={"bluebell":1} and not r.reward,"starter provides only the missing flower")
	expect(V(rec,A,t).flowers=={"bluebell":0,"orange_blossom":1},"starter does not fill the cart")
	expect(V(rec,A,t).starter and not V(rec,B,t).starter,"starter flag is per actor")
	ok(rec,A,"add",t,"bluebell","alpha puts a bluebell on the cart")
	fails(rec,B,"starter",t,"","starter when already full",Parade.FULL)
	expect(not V(rec,B,t).starter,"a refused starter does not use the year's basket")
	ok(rec,A,"start",T(1,13,1100.0),"","start")
	fails(rec,B,"starter",T(1,13,1101.0),"","starter while rolling",Parade.BUSY)
	ok(rec,A,"watch",T(1,13,1110.0),"","watch")
	ok(rec,A,"restart",T(1,13,1111.0),"","restart")
	fails(rec,A,"starter",T(1,20),"","second starter in year 1",Parade.STARTER_TAKEN)
	r=ok(rec,B,"starter",T(1,20),"","beta's own starter in year 1")
	expect(r.grant=={"bluebell":1,"orange_blossom":1},"empty cart starter supplies each needed flower")
	expect(V(rec,A,T(2,12)).starter==false,"starter allotment renews in a new year")
	r=ok(rec,A,"starter",T(2,12),"","alpha's year 2 starter")
	expect(r.grant=={"orange_blossom":1,"chime_herb":1} and V(rec,A,T(2,12)).batch_theme=="scent","year 2 starter reflects scent needs")

func section_credit_rules()->void:
	var rec:={}
	var t:=T(1,30)
	for who in [A,B,C,D]:ok(rec,who,"join",t,"","join "+who)
	ok(rec,A,"starter",t,"","A takes materials")
	ok(rec,A,"add",t,"orange_blossom","A places an orange blossom")
	ok(rec,C,"add",t,"bluebell","C places a bluebell")
	ok(rec,B,"start",t,"","B launches")
	ok(rec,D,"watch",t+10.0,"","D watches")
	for who in [A,B,C,D]:
		expect(V(rec,who,t+11.0).earned,"contributors, launcher and watcher qualify")
		ok(rec,who,"claim",t+11.0,"","claim once "+who)
		fails(rec,who,"claim",t+11.0,"","claim twice "+who,Parade.ALREADY_CLAIMED)
	ok(rec,A,"restart",t+13.0,"","restart")
	expect(V(rec,A,t+13.0).claimed,"restart retains the lifetime award")

func section_year_change()->void:
	# Partial year-1 batch survives into year 2 and keeps its color theme.
	var rec:={}
	ok(rec,A,"join",T(1,40),"","join")
	ok(rec,A,"add",T(1,40),"bluebell","year 1 bluebell")
	for t:float in [T(2,1),T(2,11,1439.0),T(2,12),T(2,30)]:
		var v:=V(rec,A,t)
		expect(v.batch_year==1 and v.batch_theme=="color" and v.needs=={"bluebell":1,"orange_blossom":1} and v.flowers=={"bluebell":1,"orange_blossom":0},"unfinished year 1 batch kept at %.0f"%t)
		expect(v.calendar.theme=="scent","the calendar still shows the year 2 theme")
	fails(rec,A,"add",T(2,30),"chime_herb","year 2 flower on a year 1 batch",Parade.NOT_NEEDED)
	ok(rec,A,"add",T(2,30),"orange_blossom","finish the year 1 batch in year 2")
	ok(rec,A,"start",T(2,30),"","start the old batch")
	ok(rec,A,"watch",T(2,30)+10.0,"","watch the old batch")
	ok(rec,A,"restart",T(2,31),"","restart picks up the current theme")
	expect(V(rec,A,T(2,31)).batch_theme=="scent" and V(rec,A,T(2,31)).needs=={"orange_blossom":1,"chime_herb":1},"restart begins year 2's scent batch")
	# A cart started near the end of year 1 rolls into year 2's locked days: watch still allowed.
	rec={}
	ok(rec,A,"join",T(1,56,1435.0),"","join late year 1")
	ok(rec,A,"add",T(1,56,1435.0),"bluebell","bluebell")
	ok(rec,A,"add",T(1,56,1435.0),"orange_blossom","orange blossom")
	ok(rec,A,"start",T(1,56,1435.0),"","start five minutes before the year ends")
	expect(V(rec,A,T(2,1,3.0)).stage=="rolling" and V(rec,A,T(2,1,5.0)).stage=="arrived","the cart rolls on into year 2")
	ok(rec,A,"watch",T(2,1,5.0),"","watching is allowed on a locked day")
	fails(rec,A,"restart",T(2,1,6.0),"","restart on a locked day",Parade.LOCKED)
	ok(rec,A,"restart",T(2,12),"","restart on year 2 open day")
	expect(V(rec,A,T(2,12)).batch_theme=="scent","…to the scent theme")
	# Empty, unstarted batch follows the calendar and migrates on the next write.
	rec={}
	ok(rec,A,"join",T(1,30),"","join")
	expect(V(rec,A,T(3,20)).batch_theme=="wind" and V(rec,A,T(3,20)).batch_year==3,"an empty batch follows the current year in view")
	ok(rec,A,"add",T(3,20),"chime_herb","a wind flower lands in a migrated batch")
	expect(int(rec.year)==3,"the write migrated the empty batch to year 3")

# ------------------------------------------------------------------ privacy --

func section_privacy()->void:
	var rec:={}
	var t:=T(1,12,1100.0)
	for who in [A,B,C]:ok(rec,who,"join",t,"","join")
	ok(rec,A,"add",t,"bluebell","add")
	ok(rec,B,"starter",t,"","starter")
	ok(rec,B,"add",t,"orange_blossom","put the second flower on the cart")
	ok(rec,C,"start",t,"","start")
	ok(rec,A,"watch",t+10.0,"","watch")
	for who in [A,B,C,D,"","  "]:
		var text:=JSON.stringify(V(rec,who,t+11.0))
		expect(not text.contains("parade-"),"view for '%s' carries no actor id"%who)
	var stranger:=V(rec,D,t+11.0)
	expect(not stranger.joined and not stranger.earned and not stranger.claimed and not stranger.starter,"a stranger sees only the shared cart")
	expect(V(rec,"",t+11.0).joined==false,"empty actor is never joined")

# --------------------------------------------------------------- validation --

func section_validation()->void:
	for bad:Variant in [null,0,1.5,"{}",[],[{}],true]:
		expect(not Parade.valid(bad),"valid rejects %s"%str(bad))
	for invalid_json:String in ["{bad json","[1,2",""]:
		var parsed:=JSON.new()
		expect(parsed.parse(invalid_json)!=OK and not Parade.valid(parsed.data),"malformed JSON is rejected")
	expect(Parade.valid(JSON.parse_string("{}")),"valid accepts parsed {}")
	# A real record with every field populated.
	var rec:={}
	var t:=T(1,12,1100.0)
	for who in [A,B]:ok(rec,who,"join",t,"","join")
	ok(rec,A,"add",t,"bluebell","add")
	ok(rec,B,"starter",t,"","starter")
	ok(rec,B,"add",t,"orange_blossom","put the second flower on the cart")
	ok(rec,A,"start",t,"","start")
	ok(rec,B,"watch",t+10.0,"","watch")
	ok(rec,A,"claim",t+10.0,"","claim")
	var base:Dictionary=JSON.parse_string(JSON.stringify(rec))
	expect(Parade.valid(base),"JSON round-trip (ints as floats) is valid")
	expect(V(base,B,t+11.0)==V(rec,B,t+11.0),"view of the round-tripped record matches")
	var reloaded:=base.duplicate(true)
	ok(reloaded,A,"restart",t+12.0,"","apply works on a round-tripped record")
	expect(reloaded.year is int and (reloaded.starters as Dictionary)[B] is int,"a successful write normalises JSON floats to int")
	# [label, key, value]; key "slots/<flower>" / "starters/<id>" writes inside; value ERASE removes.
	var bad_cases:=[
		["missing key","credits",ERASE],["extra key","note",1],
		["year 0","year",0],["year 1.5","year",1.5],["year text","year","1"],["year NaN","year",NAN],["year bool","year",true],
		["members empty","members",[]],["members dup","members",[A,A]],["members padded id","members",[A+" ",B]],
		["members not array","members",{A:true}],["member non-string","members",[A,B,7]],
		["slots not dict","slots",[]],
		["slot off theme","slots/chime_herb",{"by":A,"starter":false}],
		["slot unknown flower","slots/rose",{"by":A,"starter":false}],
		["slot by stranger","slots/bluebell",C],
		["slot starter not bool","slots/bluebell",{"by":A,"starter":0}],
		["slot extra key","slots/bluebell",{"by":A,"starter":false,"x":1}],
		["slot empty actor","slots/bluebell",""],
		["started partial","slots/bluebell",ERASE],
		["launcher stranger","launcher",C],["launcher empty while started","launcher",""],["launcher not string","launcher",null],
		["started_at negative","started_at",-2.0],["started_at NaN","started_at",NAN],["started_at INF","started_at",INF],
		["started_at text","started_at","5"],["not started but launcher","started_at",-1],
		["celebrated not bool","celebrated",1],
		["starters not dict","starters",[]],["starters stranger","starters/"+C,1],
		["starters year 0","starters/"+B,0],["starters year fraction","starters/"+B,1.5],
		["credits stranger","credits",[A,B,C]],["credits dup","credits",[A,A]],
		["claimed without credit","credits",[B]],["claimed not array","claimed",A],
	]
	for row:Array in bad_cases:
		var label:String=row[0]
		var bad:Dictionary=base.duplicate(true)
		tamper(bad,String(row[1]),row[2])
		expect(not Parade.valid(bad),"valid rejects: "+label)
		if label not in ["year NaN","started_at NaN","started_at INF"]:
			expect(not Parade.valid(JSON.parse_string(JSON.stringify(bad))),"valid rejects after JSON: "+label)
		for kind in Parade.ACTIONS:
			fails(bad,A,kind,t+12.0,"bluebell" if kind=="add" else "","%s on tampered record (%s)"%[kind,label],Parade.BAD_RECORD)
		var v:=V(bad,A,t+12.0)
		expect(v.stage=="idle" and not v.joined and not v.earned,"view of a tampered record (%s) reads as empty"%label)
	# Unstarted record must have launcher "" and not celebrated.
	var idle:={}
	ok(idle,A,"join",t,"","join")
	var bad_idle:=idle.duplicate(true)
	bad_idle["celebrated"]=true
	expect(not Parade.valid(bad_idle),"valid rejects celebrated without a start")
	bad_idle=idle.duplicate(true)
	bad_idle["launcher"]=A
	expect(not Parade.valid(bad_idle),"valid rejects a launcher without a start")

const ERASE:="<erase>"

static func tamper(r:Dictionary,key:String,value:Variant)->void:
	var target:Dictionary=r
	var leaf:=key
	if key.contains("/"):
		target=r[key.get_slice("/",0)]
		leaf=key.get_slice("/",1)
	if value is String and value==ERASE:
		target.erase(leaf)
	else:
		target[leaf]=value

# ---------------------------------------------------------------- bad input --

func section_bad_input()->void:
	var rec:={}
	var t:=T(1,12,1100.0)
	ok(rec,A,"join",t,"","join")
	for who in [""," ",A+" "," "+A,"x".repeat(300)]:
		fails(rec,who,"add",t,"bluebell","bad actor '%s'"%who.left(12),Parade.NO_ACTOR)
	for kind in ["","JOIN","join ","add:bluebell","dance"]:
		fails(rec,A,kind,t,"","bad action '%s'"%kind,Parade.BAD_ACTION)
	for kind in ["join","starter","start","watch","claim","restart"]:
		fails(rec,A,kind,t,"bluebell","%s with an argument"%kind,Parade.BAD_ARG)
	for f in ["","rose","Bluebell","bluebell ","bluebell:1"]:
		fails(rec,A,"add",t,f,"add '%s'"%f,Parade.BAD_FLOWER)
	for bad_t:float in [NAN,INF,-INF,-1.0,2.0e15]:
		fails(rec,A,"join",bad_t,"","time %s"%str(bad_t),Parade.BAD_TIME)
