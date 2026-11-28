extends SceneTree
const S=preload("res://scripts/xinpu_persimmon_day.gd")
const DAY:=1440.0
const YEAR:=56.0*1440.0
const INVITE:=37.0*DAY+600.0
const MORNING:=38.0*DAY+600.0
const SHOW:=38.0*DAY+1080.0
const LATE_NIGHT:=38.0*DAY+1200.0
const REPLAY:=39.0*DAY+600.0
const A:="guest-a"
const B:="guest-b"
const C:="guest-c"
var checks:=0
var failures:=0

func expect(v:bool,m:String)->void:
	checks+=1
	if not v:
		failures+=1
		push_error("FAIL "+m)

func act(rec:Variant,who:String,verb:String,arg:String,now:float,rainy:bool=false)->Dictionary:
	return S.apply(rec,who,verb,arg,now,rainy)

## 連續成功動作；回傳最後狀態。
func run(rec:Variant,who:String,steps:Array,now:float,rainy:bool=false)->Dictionary:
	var cur:Variant=rec
	for s in steps:
		var r:=act(cur,who,s[0],s[1],now,rainy)
		expect(bool(r.ok),"step %s %s: %s"%[s[0],s[1],r.message])
		cur=r.state
	return cur

func _init()->void:
	# contract
	expect(S.REGION=="xinpu" and S.KEY=="xinpu_persimmon_day" and S.ACTION==S.KEY,"keys")
	expect(S.VIEW_KEY=="own_xinpu_persimmon_day" and S.PUBLIC_KEY=="xinpu_persimmon_day_public","view keys")
	expect(S.REWARD=="xinpu_persimmon_basket" and S.TITLE=="新埔・柿餅曬秋日","reward title")
	expect(S.GRID_SIZE==Vector2i(80,60) and S.BOUNDS==Rect2i(12,13,48,32) and S.STATION==Vector2i(15,28) and S.ARRIVAL==Vector2(16.5,28.5),"geometry")
	expect(S.SITE_CELLS=={"guide":Vector2i(20,28),"prep":Vector2i(29,27),"racks":Vector2i(39,27),"shelter":Vector2i(47,27),"table":Vector2i(54,28)} and S.REACH==2.8,"sites")
	for site in S.SITE_CELLS:expect(S.BOUNDS.has_point(S.SITE_CELLS[site]),"site in bounds "+site)
	expect(S.BOUNDS.has_point(Vector2i(S.ARRIVAL)) and S.in_bounds(S.STATION),"arrival and station in bounds")
	expect(S.INVITE_DAY==37 and S.OPEN_FIRST==38 and S.OPEN_LAST==38 and S.REPLAY_FIRST==39 and S.REPLAY_LAST==39,"days")
	expect(S.OPEN_MINUTE==540 and S.CLOSE_MINUTE==1260 and S.SHOW_MINUTE==1080 and S.REPLAY_OPEN==540 and S.REPLAY_CLOSE==1020,"minutes")
	expect(S.in_reach(Vector2(29.5,27.5),"prep") and S.in_reach(Vector2(29.5+2.8,27.5),"prep") and not S.in_reach(Vector2(29.5+2.9,27.5),"prep"),"reach")
	expect(not S.in_reach(Vector2(NAN,1),"prep") and not S.in_reach(Vector2.ZERO,"nowhere"),"reach bad")
	expect(S.site_of("dry")=="racks" and S.site_of("claim")=="table" and S.site_of("x")=="","site_of")
	# calendar
	expect(S.calendar(0.0)=={"year":1,"phase":"upcoming"},"year 1 starts upcoming")
	expect(S.calendar(37.0*DAY)["phase"]=="invite" and S.calendar(38.0*DAY-1.0)["phase"]=="invite","invite day")
	expect(S.calendar(38.0*DAY+539.0)["phase"]=="invite" and S.calendar(38.0*DAY+540.0)["phase"]=="open","open start")
	expect(S.calendar(38.0*DAY+1259.0)["phase"]=="open" and S.calendar(38.0*DAY+1260.0)["phase"]=="closed","open end")
	expect(S.calendar(39.0*DAY+539.0)["phase"]=="closed" and S.calendar(39.0*DAY+540.0)["phase"]=="replay","replay start")
	expect(S.calendar(39.0*DAY+1019.0)["phase"]=="replay" and S.calendar(39.0*DAY+1020.0)["phase"]=="closed","replay end")
	expect(S.calendar(40.0*DAY+600.0)["phase"]=="closed" and S.calendar(YEAR-1.0)["phase"]=="closed","after")
	expect(S.calendar(YEAR)=={"year":2,"phase":"upcoming"} and S.calendar(YEAR+MORNING)=={"year":2,"phase":"open"},"year 2")
	expect(S.calendar(-5.0)["year"]==1 and S.calendar("x")["phase"]=="upcoming" and S.calendar(NAN)["phase"]=="upcoming","bad time")
	# winds deterministic and distinct per year
	for y in [1,2,3,4]:
		var w:=S.winds(y)
		expect(w.size()==3 and w[0]!=w[1] and w[1]!=w[2] and w[0]!=w[2],"winds distinct")
		expect(w==S.winds(y),"winds deterministic")
	expect(S.winds(1)!=S.winds(2),"winds rotate")
	# validity
	expect(S.valid({}) and S.valid(S.fresh()),"empty valid")
	expect(not S.valid(null) and not S.valid([]) and not S.valid("x") and not S.valid({"year":1}),"types/partial")
	var empty:=S.state_of({},MORNING)
	expect(S.valid(empty) and S.valid(empty,MORNING) and not S.valid(S.state_of({},YEAR+MORNING),MORNING),"state_of and future")
	var bad:=empty.duplicate(true);bad["extra"]=1
	expect(not S.valid(bad),"extra key")
	bad=empty.duplicate(true);bad["year"]=0
	expect(not S.valid(bad),"year 0")
	bad=empty.duplicate(true);bad["trays"]=[0,0,4]
	expect(not S.valid(bad),"tray range")
	bad=empty.duplicate(true);bad["trays"]=[0,0]
	expect(not S.valid(bad),"tray size")
	bad=empty.duplicate(true);bad["done"]=true
	expect(not S.valid(bad),"done needs ready trays")
	bad=empty.duplicate(true);bad["who"]={"":true}
	expect(not S.valid(bad),"empty actor")
	bad=empty.duplicate(true);bad["cards"]={A:[1]}
	expect(not S.valid(bad),"card without claimed")
	bad=empty.duplicate(true);bad["cards"]={A:[2,1]};bad["claimed"]={A:true}
	expect(not S.valid(bad),"unsorted cards")
	bad=empty.duplicate(true);bad["earned"]={A:2}
	expect(not S.valid(bad),"earned year mismatch")
	bad=empty.duplicate(true);bad["claimed"]={A:true}
	expect(not S.valid(bad),"claimed without card")
	bad=empty.duplicate(true);bad["trays"]=[0.5,0,0]
	expect(not S.valid(bad),"fractional tray")
	# calendar gates
	var r:=act({},A,"prep","0",INVITE)
	expect(not r.ok and r.message==S.NOT_OPEN and r.state=={} and not r.reward,"invite day closed")
	r=act({},A,"prep","0",38.0*DAY+300.0)
	expect(not r.ok and r.message==S.NOT_OPEN,"before open")
	r=act({},A,"prep","0",LATE_NIGHT)
	expect(not r.ok and r.message==S.LATE,"no prep after 18:00")
	r=act({},A,"prep","0",40.0*DAY+600.0)
	expect(not r.ok and r.message==S.NOT_OPEN,"closed")
	# result keys
	r=act({},A,"prep","1",MORNING)
	expect(r.ok and r.keys().size()==4 and r.has("ok") and r.has("message") and r.has("state") and r.has("reward"),"result keys")
	expect(r.state.trays==[0,1,0] and r.state.year==1 and r.state.who.has(A) and r.message=="你把第 2 盤柿子挑好、削皮，整齊放上竹盤。","prep result")
	expect(S.valid(r.state) and S.valid(r.state,MORNING),"state valid")
	# sequential rules
	var rec:Dictionary=r.state
	r=act(rec,A,"prep","1",MORNING)
	expect(not r.ok and r.message==S.PREP_DONE and r.state==rec,"repeat prep")
	r=act(rec,A,"dry","0",MORNING)
	expect(not r.ok and r.message==S.NOT_PREPPED,"dry before prep")
	r=act(rec,A,"shelter","1",MORNING,true)
	expect(r.ok and r.state.trays==[0,3,0],"prepared straight into shelter in rain")
	r=act(rec,A,"shelter","1",MORNING,false)
	expect(not r.ok and r.message==S.NO_RAIN and r.state==rec,"shelter closed on dry open day")
	r=act(rec,A,"shelter","0",MORNING,true)
	expect(not r.ok and r.message==S.NOT_PREPPED,"shelter raw tray")
	r=act(rec,A,"dry","1",MORNING,true)
	expect(not r.ok and r.message==S.RAINING,"no racks in rain")
	var wrong:=""
	for d in S.RACKS:
		if d!=S.wind(1,1):wrong=d
	r=act(rec,A,"dry","1:"+wrong,MORNING)
	expect(not r.ok and r.message==S.WRONG_RACK and r.state==rec,"wrong rack rejected")
	r=act(rec,A,"dry","1:"+S.wind(1,1),MORNING)
	expect(r.ok and r.state.trays==[0,2,0],"right rack")
	var racked:Dictionary=r.state
	r=act(racked,A,"dry","1",MORNING)
	expect(not r.ok and r.message==S.RACK_DONE,"already racked")
	r=act(racked,A,"shelter","1",MORNING,true)
	expect(r.ok and r.state.trays==[0,3,0],"rack to shelter on rain")
	r=act(r.state,A,"shelter","1",MORNING,true)
	expect(not r.ok and r.message==S.SHELTER_DONE,"already sheltered")
	r=act(r.state,A,"dry","1",MORNING)
	expect(not r.ok and r.message==S.SHELTER_DONE,"dry sheltered tray")
	# solo full play on a sunny open day: prep, dry (bare and suffix), claim
	var solo:=run({},A,[["prep","0"],["prep","1"],["prep","2"],["dry","0"],["dry","1:"+S.wind(1,1)],["dry","2"]],MORNING)
	expect(solo.done and solo.earned.has(A) and solo.trays==[2,2,2],"solo dry complete")
	var pre:=act(solo,A,"claim","",MORNING-60.0*10.0)
	expect(not pre.ok,"claim before open fails")
	r=act(solo,A,"claim","",MORNING)
	expect(r.ok and r.reward and r.message==S.GOT_FIRST and r.state.cards[A]==[1] and r.state.claimed.has(A) and not r.state.earned.has(A),"claim first")
	var claimed:Dictionary=r.state
	r=act(claimed,A,"claim","",MORNING)
	expect(not r.ok and r.message==S.CARD_HAVE and not r.reward and r.state==claimed,"claim twice")
	r=act(claimed,A,"prep","0",MORNING)
	expect(not r.ok and r.message==S.CARD_HAVE,"carded actor blocked on done board")
	# tasting: no writes, claim allowed
	r=act(solo,A,"claim","",SHOW)
	expect(r.ok and r.reward,"claim at tasting")
	r=act(solo,A,"claim","",LATE_NIGHT)
	expect(r.ok,"claim until 21:00")
	r=act(solo,A,"claim","",38.0*DAY+1260.0)
	expect(not r.ok and r.message==S.NOT_OPEN,"claim after close")
	# solo in rain: prep x3 then shelter x3 -> claim
	var rainy_solo:=run({},A,[["prep","0"],["prep","1"],["prep","2"],["shelter","0"],["shelter","1"],["shelter","2"]],MORNING,true)
	expect(rainy_solo.done and rainy_solo.trays==[3,3,3],"rain solo done")
	r=act(rainy_solo,A,"claim","",MORNING,true)
	expect(r.ok and r.reward,"rain solo claim")
	# rain after 18:00: shelter still works so no lock; prep does not
	var evening:=run({},A,[["prep","0"],["prep","1"],["prep","2"],["dry","0"],["dry","1"]],MORNING)
	r=act(evening,A,"dry","2",SHOW)
	expect(not r.ok and r.message==S.LATE,"no dry at 18:00")
	r=act(evening,A,"shelter","2",SHOW,true)
	expect(r.ok and r.state.trays==[2,2,3],"rain after 18:00 can still shelter a prepared tray")
	r=act(evening,A,"shelter","2",SHOW,false)
	expect(not r.ok and r.message==S.NO_RAIN,"no shelter after 18:00 without rain")
	# rain transition: racked trays during rain count only when sheltered
	var half:=run({},A,[["prep","0"],["prep","1"],["prep","2"],["dry","0"],["dry","1"]],MORNING)
	r=act(half,A,"shelter","2",SHOW,true)
	expect(r.ok and r.state.trays==[2,2,3] and not r.state.done,"racked trays are wet in rain: board not done")
	var wet:Dictionary=r.state
	r=act(wet,A,"shelter","0",SHOW,true)
	r=act(r.state,A,"shelter","1",SHOW,true)
	expect(r.ok and r.state.done and r.state.earned.has(A),"rain evening finishes by shelter")
	var rv:=S.view(wet,A,SHOW,true)
	expect(rv.ready==[false,false,true] and not rv.done and rv.actions[0]==["shelter"] and rv.actions[2].is_empty(),"rain view ready/actions")
	var sunv:=S.view(wet,A,MORNING,false)
	expect(sunv.ready==[true,true,true] and sunv.actions[0].is_empty(),"same board sunny ready flags")
	# replay continues the same board; rain/no rain both finish; solo
	var day_one:=run({},A,[["prep","0"],["dry","0"]],MORNING)
	var replay_state:=run(day_one,A,[["prep","1"],["shelter","1"],["prep","2"],["dry","2"]],REPLAY)
	expect(replay_state.done and replay_state.trays==[2,3,2],"replay continues board and allows shelter without rain")
	r=act(replay_state,A,"claim","",REPLAY)
	expect(r.ok and r.reward,"replay claim")
	r=act(replay_state,A,"claim","",39.0*DAY+1020.0)
	expect(not r.ok,"replay claim after close")
	r=act(day_one,A,"dry","1",REPLAY,true)
	expect(not r.ok and r.message==S.RAINING,"replay in rain: racks closed")
	var replay_rain:=run(day_one,A,[["prep","1"],["prep","2"],["shelter","1"],["shelter","2"]],REPLAY,true)
	expect(not replay_rain.done and replay_rain.trays==[2,3,3],"replay in rain: wet rack tray still pending")
	replay_rain=run(replay_rain,A,[["shelter","0"]],REPLAY,true)
	expect(replay_rain.done and replay_rain.trays==[3,3,3],"replay in rain: shelter finishes the existing board")
	# coop: two actors, one board, both earn
	var coop:=run({},A,[["prep","0"],["prep","1"]],MORNING)
	coop=run(coop,B,[["prep","2"],["dry","0"],["dry","1"]],MORNING)
	expect(not coop.done and coop.who.has(A) and coop.who.has(B),"coop in progress")
	r=act(coop,B,"claim","",MORNING)
	expect(not r.ok and r.message==S.NOT_DONE,"participant claim before done")
	r=act(coop,C,"claim","",MORNING)
	expect(not r.ok and r.message==S.NO_PART,"watcher cannot claim")
	coop=run(coop,A,[["dry","2"]],MORNING)
	expect(coop.done and coop.earned.has(A) and coop.earned.has(B) and not coop.earned.has(C),"both earn")
	r=act(coop,A,"prep","0",MORNING)
	expect(not r.ok and r.message==S.WAIT_CLAIM,"earned actor repeat on done board")
	var cv:=S.view(coop,C,MORNING)
	expect(cv.fresh_board and cv.own_trays==[0,0,0] and cv.actions[0]==["prep"] and not cv.can_claim,"newcomer sees fresh board")
	var av:=S.view(coop,A,MORNING)
	expect(av.can_claim and av.earned and av.actions[0].is_empty(),"earner sees claim")
	# newcomer restarts reusable board, earned preserved
	r=act(coop,C,"prep","0",MORNING)
	expect(r.ok and r.state.trays==[1,0,0] and not r.state.done and r.state.who.keys()==[C] and r.state.earned.has(A) and r.state.earned.has(B),"newcomer restarts board")
	var c_after:Dictionary=r.state
	r=act(c_after,A,"claim","",MORNING)
	expect(r.ok and r.reward,"A still claims after restart")
	r=act(coop,C,"dry","0",MORNING)
	expect(not r.ok and r.message==S.NOT_PREPPED and r.state==coop,"failed newcomer action does not reset board")
	r=act(c_after,B,"claim","",MORNING)
	expect(r.ok and r.reward,"B claims")
	# save / reconnect via JSON, floats
	var text:=JSON.stringify(coop)
	var back:Variant=JSON.parse_string(text)
	expect(S.valid(back,MORNING),"json roundtrip valid")
	r=act(back,A,"claim","",MORNING)
	expect(r.ok and r.reward and r.state.cards[A]==[1] and r.state.year==1 and typeof(r.state.year)==TYPE_INT and typeof(r.state.trays[0])==TYPE_INT,"clean ints after json")
	expect(S.view(back,A,MORNING).earned==S.view(coop,A,MORNING).earned,"view stable across reload")
	# cross-year: cards kept, board reset, no second reward
	var y1:Dictionary=act(coop,A,"claim","",MORNING).state
	expect(S.valid(y1),"y1 valid")
	var y2v:=S.view(y1,A,YEAR+MORNING)
	expect(y2v.year==2 and y2v.cards==1 and y2v.claimed and not y2v.card and y2v.trays==[0,0,0] and not y2v.done,"year 2 view resets board keeps card")
	expect(S.valid(y1,YEAR+MORNING) and not S.valid(S.state_of({},YEAR+MORNING),MORNING),"future record invalid")
	r=act(S.state_of({},YEAR+MORNING),A,"prep","0",MORNING)
	expect(not r.ok and r.message==S.FUTURE,"future year rejected")
	var y2:=run(y1,A,[["prep","0"],["prep","1"],["prep","2"],["dry","0"],["dry","1"],["dry","2"]],YEAR+MORNING)
	expect(y2.year==2 and y2.cards[A]==[1] and y2.done and y2.earned[A]==2,"year 2 board from empty")
	r=act(y2,A,"claim","",YEAR+MORNING)
	expect(r.ok and not r.reward and r.message==S.GOT_CARD and r.state.cards[A]==[1,2],"second year card no second basket")
	expect(act(r.state,A,"claim","",YEAR+MORNING).message==S.CARD_HAVE,"year 2 double claim")
	var y2_b:=act(y1,B,"prep","0",YEAR+MORNING)
	expect(y2_b.ok and y2_b.state.trays==[1,0,0] and not y2_b.state.who.has(A),"B starts a clean year 2 board")
	# reward lifetime once: B's first claim later gives reward once only
	var rb:=act(c_after,B,"claim","",MORNING)
	expect(rb.ok and rb.reward and rb.state.claimed.has(B),"B first reward")
	# public view: no identities, watch without play
	var pv:=S.public_view(coop,SHOW)
	var blob:=JSON.stringify(pv)
	expect(not blob.contains(A) and not blob.contains(B) and not blob.contains("guest"),"public view has no tokens")
	expect(pv.watching and pv.tasting and not pv.can_write and pv.done and pv.participants==2 and pv.finished==2,"public tasting view")
	expect(pv.winds==S.winds(1) and pv.line==S.GUIDE_LINES.tasting and pv.title==S.TITLE,"public clue")
	var watch:=S.view(coop,C,SHOW)
	expect(not watch.joined and not watch.can_claim and watch.watching,"watcher view")
	expect(not S.public_view({},MORNING).watching and S.public_view({},MORNING).trays==[0,0,0],"public from empty")
	expect(S.public_view("garbage",MORNING).trays==[0,0,0] and S.view(null,"",MORNING).actions==[[],[],[]],"malformed record safe in views")
	expect(S.view({},A,INVITE).line==S.GUIDE_LINES.invite and S.view({},A,INVITE).actions==[[],[],[]],"invite view")
	expect(S.public_view({},REPLAY).line==S.GUIDE_LINES.replay and S.public_view({},REPLAY).shelter_open,"replay view")
	expect(S.public_view({},MORNING,true).shelter_open and not S.public_view({},MORNING,false).shelter_open,"shelter follows rain")
	# malformed requests leave record untouched
	var base:=run({},A,[["prep","0"]],MORNING)
	var junk:=[["prep",""],["prep","3"],["prep","-1"],["prep","01"],["prep","1.0"],["prep"," 1"],["prep","+1"],["prep","1:east"],["prep","١"],["dry","1:north"],["dry","1:"],["dry",":east"],["dry","1:east:x"],["shelter","0:east"],["claim","x"],["claim","0"],["nope","0"],["","0"],["PREP","0"]]
	for j in junk:
		r=act(base,A,j[0],j[1],MORNING,true)
		expect(not r.ok and r.state==base and not r.reward,"junk %s %s"%[j[0],j[1]])
	r=act(base,"",  "prep","1",MORNING)
	expect(not r.ok and r.message==S.BAD_ACTOR,"empty actor")
	r=act(base," a","prep","1",MORNING)
	expect(not r.ok and r.message==S.BAD_ACTOR,"padded actor")
	r=act(base,"a\nb","prep","1",MORNING)
	expect(not r.ok,"control actor")
	r=act(base,"x".repeat(129),"prep","1",MORNING)
	expect(not r.ok,"long actor")
	r=act({"year":1},A,"prep","1",MORNING)
	expect(not r.ok and r.message==S.BAD_RECORD and r.state=={"year":1},"malformed record")
	r=act("oops",A,"prep","1",MORNING)
	expect(not r.ok and r.message==S.BAD_RECORD and r.state=={},"non-dict record")
	r=act({},A,"prep","1",1.0e300)
	expect(not r.ok,"absurd time rejected")
	r=act({},A,"prep","1",NAN)
	expect(not r.ok and r.message==S.NOT_OPEN,"nan time")
	# input not mutated
	var snap:=base.duplicate(true)
	act(base,B,"prep","1",MORNING)
	act(base,A,"prep","1",MORNING)
	expect(base==snap,"apply does not mutate input")
	print("XINPU_PERSIMMON_DAY_TESTS checks=%d failures=%d"%[checks,failures])
	quit(int(failures>0))
