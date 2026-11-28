extends SceneTree
## Rules suite for res://scripts/xinshe_flower_market.gd (Chapter 19 新社・香菇與花市).
## Pure: no world, no files, no clock.
const Market=preload("res://scripts/xinshe_flower_market.gd")
const DAY:=1440.0
const A:="market-alpha"
const B:="market-beta"
var checks:=0
var failures:=0

func expect(value:bool,message:String)->void:
	checks+=1
	if not value:
		failures+=1
		push_error("FAIL "+message)

func finish()->void:
	print("XINSHE_FLOWER_MARKET_TESTS checks=%d failures=%d"%[checks,failures])
	quit(int(failures>0 or checks==0))

## Game time for 1-based year / 1-based day of year / minute of day.
static func T(year:int,day:int,minute:float=600.0)->float:
	return (float(year-1)*56.0+float(day-1))*DAY+minute

func act(state:Dictionary,who:String,verb:String,arg:String,now:float)->Dictionary:
	var r:Dictionary=Market.apply(state,who,verb,arg,now)
	expect(r.get("ok") is bool and r.get("message") is String and r.get("state") is Dictionary and r.get("finished") is bool,"result shape (%s %s)"%[verb,arg])
	if r.get("ok",false):expect(Market.valid(r.state),"state valid after ok %s %s"%[verb,arg])
	return r

func pick_all(state:Dictionary,who:String,ids:Array,now:float)->Dictionary:
	var s:=state
	for i in Market.CATEGORIES.size():
		var r:=act(s,who,"pick","%s:%s"%[Market.CATEGORIES[i],ids[i]],now)
		expect(r.ok,"pick %s"%ids[i])
		s=r.state
	return s

func _init()->void:
	# constants
	expect(Market.KEY=="xinshe_flower_market" and Market.ACTION==Market.KEY and Market.VIEW_KEY=="own_xinshe_flower_market","keys")
	expect(Market.INVITE_DAY==28 and Market.OPEN_FIRST==29 and Market.OPEN_LAST==30,"open days")
	expect(Market.REPLAY_FIRST==31 and Market.REPLAY_LAST==34 and Market.OPEN_MINUTE==540 and Market.CLOSE_MINUTE==1080,"replay and hours")

	# calendar: day numbers 1-based here, so autumn invite day (0-based 28) is 29
	expect(Market.calendar(T(1,28)).phase=="upcoming","day before invite is upcoming")
	expect(Market.calendar(T(1,29,0)).phase=="invite" and Market.calendar(T(1,29,1400)).phase=="invite","invite all day")
	expect(Market.calendar(T(1,30,539)).phase=="closed","before opening")
	expect(Market.calendar(T(1,30,540)).phase=="open" and Market.calendar(T(1,31,1079)).phase=="open","open window")
	expect(Market.calendar(T(1,31,1080)).phase=="closed","after closing")
	expect(Market.calendar(T(1,32,0)).phase=="replay" and Market.calendar(T(1,35,1400)).phase=="replay","replay all day")
	expect(Market.calendar(T(1,36)).phase=="closed" and Market.calendar(T(1,56)).phase=="closed","closed after replay")
	expect(Market.calendar(T(1,1)).year==1 and Market.calendar(T(2,1)).year==2 and Market.calendar(T(2,40)).year==2,"year one-based")
	expect(Market.calendar(T(2,29)).phase=="invite" and Market.calendar(T(2,30)).year==2,"next year invite")

	# samples
	var samples:=Market.samples()
	expect(samples.keys()==["mushrooms","fruit","flowers"],"three stations")
	for c:String in Market.CATEGORIES:
		expect(samples[c].size()==2,"two options at %s"%c)
		for entry:Dictionary in samples[c]:expect(entry.has("id") and entry.has("name") and entry.has("note") and entry.name!="" and entry.note!="","sample fields")
		expect(samples[c][0].id!=samples[c][1].id,"distinct ids at %s"%c)
	expect(samples.mushrooms[0].note!=samples.mushrooms[1].note,"mushroom traits differ")
	expect(samples.fruit[0].id=="grape" and samples.flowers[0].id=="oncidium" and samples.flowers[1].id=="lily","named samples")

	# fresh and valid
	var fresh:=Market.fresh()
	expect(Market.valid(fresh) and not Market.valid({}) and not Market.valid(7) and not Market.valid(null),"fresh valid, junk not")
	var bad:=fresh.duplicate(true)
	bad["key"]="other"
	expect(not Market.valid(bad),"wrong key invalid")
	bad=fresh.duplicate(true)
	bad["era"]=2
	expect(not Market.valid(bad),"wrong era invalid")
	bad=fresh.duplicate(true)
	bad["extra"]=1
	expect(not Market.valid(bad),"extra key invalid")

	# view before the market and with no state
	var v:=Market.view({},A,T(1,10))
	expect(v.phase=="upcoming" and v.year==1 and v.choices=={} and not v.submitted and v.feedback=="" and v.history==[],"upcoming view")
	expect(v.samples.size()==3 and not v.can_pick,"no picking when not open")
	expect(Market.view("garbage",A,T(1,31)).history==[],"garbage state falls back to fresh view")

	# closed / invite / upcoming refuse; state unchanged
	var r:=act({},A,"pick","mushrooms:thick_cap",T(1,29))
	expect(not r.ok and not r.finished,"invite day cannot pick")
	r=act({},A,"pick","mushrooms:thick_cap",T(1,31,1080))
	expect(not r.ok,"after close cannot pick")
	r=act({},A,"pick","mushrooms:thick_cap",T(1,40))
	expect(not r.ok,"closed phase cannot pick")

	# argument and verb validation
	var now:=T(1,30,600)
	r=act({},"","pick","mushrooms:thick_cap",now)
	expect(not r.ok,"empty actor refused")
	r=act({},A,"dance","",now)
	expect(not r.ok,"unknown verb refused")
	for arg in ["","mushrooms","mushrooms:","mushrooms:grape","soup:thick_cap","mushrooms:thick_cap:x",":thick_cap"]:
		r=act({},A,"pick",arg,now)
		expect(not r.ok,"bad pick arg '%s'"%arg)
	r=act({},A,"submit","x",now)
	expect(not r.ok,"submit with arg refused")
	r=act({},A,"submit","",now)
	expect(not r.ok and r.message!="","submit empty basket refused with friendly message")

	# picks and revision, no inventory, partial submit refused
	r=act({},A,"pick","mushrooms:thick_cap",now)
	expect(r.ok and not r.finished and r.state.choices.mushrooms=="thick_cap" and r.state.year==1 and r.state.actor==A,"first pick")
	var s:Dictionary=r.state
	r=act(s,A,"pick","mushrooms:crackle_cap",now)
	expect(r.ok and r.state.choices=={"mushrooms":"crackle_cap"},"revise pick")
	s=r.state
	v=Market.view(s,A,now)
	expect(v.phase=="open" and v.choices=={"mushrooms":"crackle_cap"} and v.can_pick and not v.can_submit,"view after one pick")
	r=act(s,A,"submit","",now)
	expect(not r.ok and r.state==s,"incomplete submit refused, state kept")
	expect(not JSON.stringify(r).contains(A+"x"),"no stray data")

	# complete and submit
	s=pick_all(s,A,["thick_cap","grape","lily"],now)
	expect(Market.view(s,A,now).can_submit,"can submit when complete")
	r=act(s,A,"submit","",now)
	expect(r.ok and r.finished and r.state.submitted and r.state.feedback!="" and r.state.history.size()==1,"submit grants record")
	expect(r.state.history[0].year==1 and r.state.history[0].choices==r.state.choices and r.state.history[0].memory==Market.memory_id(1),"history card")
	var done:Dictionary=r.state
	v=Market.view(done,A,now)
	expect(v.submitted and v.feedback==done.feedback and v.history.size()==1 and not v.can_pick and not v.can_submit,"submitted view")
	r=act(done,A,"submit","",now)
	expect(not r.ok and r.state==done and r.state.history.size()==1,"no second record per year")
	r=act(done,A,"pick","fruit:persimmon",now)
	expect(not r.ok and r.state==done,"no picks after submit")

	# replay keeps an unfinished basket; submit works there
	var replay:=T(1,33,100)
	r=act({},A,"pick","mushrooms:crackle_cap",T(1,30,700))
	s=r.state
	r=act(s,A,"pick","fruit:persimmon",T(1,31,700))
	s=r.state
	v=Market.view(s,A,replay)
	expect(v.phase=="replay" and v.choices=={"mushrooms":"crackle_cap","fruit":"persimmon"} and v.can_pick,"replay preserves unfinished basket")
	r=act(s,A,"pick","flowers:oncidium",replay)
	expect(r.ok,"pick during replay")
	r=act(r.state,A,"submit","",replay)
	expect(r.ok and r.finished,"submit during replay")

	# feedback varies with pairing, all eight distinct, deterministic
	var seen:={}
	for m in ["thick_cap","crackle_cap"]:
		for f in ["grape","persimmon"]:
			for fl in ["oncidium","lily"]:
				var text:=Market.feedback_for({"mushrooms":m,"fruit":f,"flowers":fl})
				expect(text!="" and not seen.has(text),"distinct feedback %s/%s/%s"%[m,f,fl])
				seen[text]=true
				expect(text==Market.feedback_for({"mushrooms":m,"fruit":f,"flowers":fl}),"feedback deterministic")
	expect(Market.feedback_for({"mushrooms":"thick_cap"})=="","incomplete choices have no feedback")

	# stale year: next year unfinished and submitted baskets reset, history kept apart
	var y2:=T(2,31,600)
	v=Market.view(done,A,y2)
	expect(v.year==2 and v.choices=={} and not v.submitted and v.feedback=="" and v.history.size()==1 and v.can_pick,"next year view is fresh with history")
	r=act(done,A,"pick","mushrooms:crackle_cap",y2)
	expect(r.ok and r.state.year==2 and r.state.choices=={"mushrooms":"crackle_cap"} and not r.state.submitted and r.state.history.size()==1,"next year new choices")
	s=pick_all(r.state,A,["crackle_cap","persimmon","oncidium"],y2)
	r=act(s,A,"submit","",y2)
	expect(r.ok and r.state.history.size()==2 and r.state.history[0].year==1 and r.state.history[1].year==2,"second year card separated")
	expect(r.state.history[0].choices!=r.state.history[1].choices and r.state.history[0].feedback!=r.state.history[1].feedback,"year cards independent")
	var two:Dictionary=r.state
	# an unfinished year 2 basket carried to year 3 is dropped, not archived
	r=act(two,A,"pick","fruit:grape",T(3,30,600))
	expect(r.ok and r.state.year==3 and r.state.history.size()==2 and r.state.choices=={"fruit":"grape"},"year 3 starts new")
	var partial:Dictionary=r.state
	v=Market.view(partial,A,T(4,31,600))
	expect(v.choices=={} and v.history.size()==2,"unfinished old basket not archived")

	# stale / future state refused
	r=act(two,A,"pick","fruit:grape",T(1,30,600))
	expect(not r.ok and r.state==two,"state newer than clock refused")
	expect(Market.view(two,A,T(1,30,600)).history==[],"future state view falls back to fresh")
	expect(not Market.within_clock(two,T(1,30)) and Market.within_clock(two,T(2,1)),"within_clock")

	# actor validation: other actor cannot use or view someone's state
	r=act(done,B,"pick","fruit:grape",y2)
	expect(not r.ok and r.state==done,"other actor refused")
	expect(Market.view(done,B,now).history==[] and not Market.view(done,B,now).submitted,"other actor sees nothing private")
	bad=done.duplicate(true)
	bad["key"]="x"
	r=act(bad,A,"pick","fruit:grape",y2)
	expect(not r.ok,"wrong key refused")
	bad=done.duplicate(true)
	bad["era"]=0
	r=act(bad,A,"pick","fruit:grape",y2)
	expect(not r.ok,"wrong era refused")
	bad=done.duplicate(true)
	bad["feedback"]="tampered"
	expect(not Market.valid(bad),"tampered feedback invalid")
	bad=done.duplicate(true)
	bad["history"]=[]
	expect(not Market.valid(bad),"submitted without card invalid")

	# JSON round trip (floats) stays valid and usable; apply does not mutate input
	var loaded:Variant=JSON.parse_string(JSON.stringify(two))
	expect(loaded is Dictionary and Market.valid(loaded),"JSON round trip valid")
	var before:=JSON.stringify(two)
	r=act(two,A,"pick","fruit:grape",T(2,32,0))
	expect(JSON.stringify(two)==before,"apply leaves input untouched")
	r=act(loaded,A,"pick","fruit:grape",T(3,31,600))
	expect(r.ok and r.state.year==3 and r.state.history[0].year==1,"round-tripped state keeps working")

	# view isolation
	var vv:=Market.view(done,A,now)
	vv.samples.mushrooms.clear()
	vv.history.clear()
	expect(Market.samples().mushrooms.size()==2 and Market.view(done,A,now).history.size()==1,"view returns copies")
	finish()
