extends SceneTree
## 彰化鹿港・午時立蛋純規則測試（不依賴 world/transit；時間以 now、主機毫秒以 ms 傳入）。
const S=preload("res://scripts/lukang_egg_day.gd")
const A:="guest-a-tok"
const B:="guest-b-tok"
const C:="guest-c-tok"
var checks:=0
var failures:=0

func expect(v:bool,m:String)->void:
	checks+=1
	if not v:
		failures+=1
		push_error("FAIL "+m)

func t(year:int,day:int,minute:int)->float:
	return S.stamp(year,day,minute)

func text_has(v:Variant,tokens:Array)->bool:
	var text:=JSON.stringify(v)
	for tk in tokens:
		if text.contains(String(tk)):return true
	return false

## 一步：回傳 apply 結果；呼叫端自行承接 state/attempts。
func step(rec:Variant,att:Dictionary,actor:String,verb:String,arg:String,now:float,ms:int)->Dictionary:
	return S.apply(rec,att,actor,verb,arg,now,ms)

## 開始並（可選）把 tilt 直接改成 target+gap（模擬一連串輕推的結果）。
func begin(rec:Variant,att:Dictionary,actor:String,arg:String,now:float,ms:int,gap:int=999)->Dictionary:
	var r:=step(rec,att,actor,"start",arg,now,ms)
	if r.ok and gap!=999:
		var a:Dictionary=r.attempts[actor]
		a["tilt"]=int(a["target"])+gap
		r.attempts[actor]=a
	return r

func run()->void:
	var OPEN:=t(1,18,630)
	# ---- contract ids ----
	expect(S.ACTION=="lukang_egg_day" and S.KEY==S.ACTION and S.REGION=="lukang" and S.VIEW_KEY=="own_lukang_egg_day" and S.PUBLIC_KEY=="lukang_egg_day_public","contract ids")
	# ---- phases + boundaries ----
	expect(S.calendar(15120.0).phase=="upcoming" and S.calendar(t(1,16,1439)).phase=="upcoming" and S.calendar(t(1,17,0)).phase=="invite" and S.calendar(25080.0).phase=="invite","upcoming -> invite at day 17")
	expect(S.calendar(26519.0).phase=="invite" and S.calendar(26520.0).phase=="open" and S.calendar(26580.0).phase=="open" and S.calendar(t(1,18,599)).phase=="invite" and S.calendar(t(1,18,600)).phase=="open","open at 10:00 (599/600)")
	expect(S.calendar(26879.0).phase=="open" and S.calendar(26880.0).phase=="interval" and S.calendar(t(1,18,959)).phase=="open" and S.calendar(t(1,18,960)).phase=="interval","open until 16:00 (959/960)")
	expect(S.calendar(27959.0).phase=="interval" and S.calendar(27960.0).phase=="makeup" and S.calendar(28260.0).phase=="makeup" and S.calendar(t(1,19,959)).phase=="makeup","day 19 interval -> makeup")
	expect(S.calendar(28320.0).phase=="closed" and S.calendar(29520.0).phase=="closed" and S.calendar(t(1,19,960)).phase=="closed" and S.calendar(t(1,40,0)).phase=="closed" and S.calendar(t(1,55,1439)).phase=="closed","closed after day 19 until year end")
	expect(S.calendar(t(2,0,0)).year==2 and S.calendar(t(2,0,0)).phase=="upcoming" and S.calendar(107280.0).year==2 and S.calendar(107280.0).phase=="open","year 2 rollover (55 -> 0)")
	expect(S.calendar(-5.0).phase=="upcoming" and S.calendar("x").year==1 and S.calendar(NAN).year==1,"calendar tolerates junk time")
	expect(S.calendar(26639.0).gong==false and S.calendar(26640.0).gong==true and S.calendar(26669.0).gong and not S.calendar(26670.0).gong and S.calendar(26670.0).phase=="open","gong window 719/720 .. 749/750")
	expect(not S.calendar(t(1,19,725)).gong and not S.calendar(t(1,17,725)).gong,"gong only on the main day")
	expect(S.is_festival("open") and S.is_festival("makeup") and not S.is_festival("interval") and not S.is_festival("closed") and not S.is_festival("invite"),"festival == open|makeup")
	expect(S.host_for(1)=="xiuzhi" and S.host_for(2)=="azhe" and S.track_for("open")==S.TRACK_FESTIVAL and S.track_for("closed")==S.TRACK_DAILY,"host rotation and track")
	# ---- positions / helpers ----
	expect(S.walkable(S.STATION) and S.walkable(Vector2i(S.ARRIVAL)) and S.walkable(S.HOST_CELL) and not S.walkable(Vector2i(0,0)),"station/arrival/host walkable, outside not")
	var sites_ok:=true
	for k in S.SITE_CELLS:
		if S.site_at(S.SITE_CELLS[k])!=k:sites_ok=false
	expect(sites_ok and S.site_at(Vector2i(1,1))=="" and not S.walkable(S.SITE_CELLS.west) and S.in_bounds(S.STATION),"site_at round trip; table cell is a solid prop")
	expect(S.in_reach(Vector2(42.5,26.5),S.SITE_CELLS.west,S.REACH) and not S.in_reach(Vector2(NAN,1),S.SITE_CELLS.west,S.REACH) and not S.in_reach(Vector2(30,30),S.SITE_CELLS.west,S.REACH),"in_reach")
	expect(S.cue("stamp")=="lukang_woodfish" and S.cue("balanced")=="lukang_woodfish" and S.cue("nope")=="action","cue mapping")
	# ---- puzzle determinism ----
	var inside:=true
	var far:=true
	for n in 30:
		var p:=S.puzzle(1,A,"west",n)
		if absi(int(p.target))>S.TARGET_RANGE or int(p.tilt)<S.TILT_MIN or int(p.tilt)>S.TILT_MAX:inside=false
		if absi(int(p.tilt)-int(p.target))<2:far=false
	expect(inside and far,"puzzle range, never within tolerance 1")
	expect(JSON.stringify(S.puzzle(1,A,"west",3))==JSON.stringify(S.puzzle(1,A,"west",3)),"puzzle deterministic")
	var base:=[];var by_year:=[];var by_actor:=[];var by_table:=[];var by_try:=[]
	for n in 12:
		base.append(S.puzzle(1,A,"west",n));by_year.append(S.puzzle(2,A,"west",n));by_actor.append(S.puzzle(1,B,"west",n));by_table.append(S.puzzle(1,A,"east",n));by_try.append(S.puzzle(1,A,"west",n+1))
	expect(JSON.stringify(base)!=JSON.stringify(by_year) and JSON.stringify(base)!=JSON.stringify(by_actor) and JSON.stringify(base)!=JSON.stringify(by_table) and JSON.stringify(base)!=JSON.stringify(by_try),"puzzle sequences differ by year, actor, table, try")
	# ---- start ----
	var raw:Dictionary={}
	var r:=step(raw,{},A,"start","west:standard",t(1,16,700),0)
	expect(not r.ok and r.message==S.NOT_OPEN and r.state=={} and r.attempts.is_empty() and not r.stamp,"start refused when not open")
	for when in [t(1,18,599),t(1,18,960),t(1,19,599),t(1,19,960),t(1,20,700)]:
		expect(not step(raw,{},A,"start","west:standard",when,0).ok,"start refused outside festival phase %s"%when)
	for bad in ["","west","west:fast","north:standard","west:standard:x","WEST:standard"]:
		var rb:=step(raw,{},A,"start",bad,OPEN,0)
		expect(not rb.ok and rb.message==S.BAD_ARG and rb.attempts.is_empty(),"bad start arg refused: %s"%bad)
	expect(not step(raw,{},A,"dance","",OPEN,0).ok and not step(raw,{},"","start","west:standard",OPEN,0).ok and not step("junk",{},A,"start","west:standard",OPEN,0).ok,"unknown verb / empty actor / junk record refused")
	r=step(raw,{},A,"start","west:standard",OPEN,1000)
	expect(r.ok and r.event=="start" and r.attempts.has(A) and r.attempts[A].table=="west" and r.attempts[A].mode=="standard" and r.state=={} and not r.stamp,"start ok, state untouched")
	var p0:=S.puzzle(1,A,"west",0)
	expect(r.attempts[A].target==p0.target and r.attempts[A].tilt==p0.tilt and r.attempts[A].try==0 and r.attempts[A].start_ms==1000,"first try uses puzzle(year,actor,table,0)")
	var att:Dictionary=r.attempts
	var r2:=step(raw,att,A,"start","east:assisted",OPEN,2000)
	expect(r2.ok and r2.attempts[A].table=="east" and r2.attempts[A].try==1 and r2.attempts[A].start_ms==2000 and not r2.attempts[A].is_empty(),"start replaces own attempt and advances the try counter")
	expect(JSON.stringify(att[A])==JSON.stringify(r.attempts[A]),"input attempts are not mutated")
	# makeup phase also starts
	expect(step(raw,{},A,"start","east:assisted",t(1,19,700),0).ok,"makeup phase can start")
	# ---- nudge ----
	var n1:=step(raw,att,A,"nudge","1",OPEN,3000)
	expect(n1.ok and n1.event=="nudge" and n1.attempts[A].tilt==clampi(att[A].tilt+1,-12,12) and n1.attempts[A].nudges==1 and n1.attempts[A].touch_ms==3000,"nudge +1")
	expect(step(raw,att,A,"nudge","+2",OPEN,3000).ok and step(raw,att,A,"nudge","-2",OPEN,3000).ok and step(raw,att,A,"nudge","+1",OPEN,3000).ok,"nudge accepts +1/+2/-2")
	for bad in ["0","3","-3","1.5","x","","2 "]:
		expect(not step(raw,att,A,"nudge",bad,OPEN,3000).ok,"nudge arg refused: %s"%bad)
	var nn:=step(raw,{},A,"nudge","1",OPEN,0)
	expect(not nn.ok and nn.message==S.NO_ATTEMPT,"nudge without attempt")
	var clamp_att:Dictionary=att.duplicate(true)
	clamp_att[A].tilt=11
	expect(step(raw,clamp_att,A,"nudge","2",OPEN,10).attempts[A].tilt==12,"tilt clamps at TILT_MAX")
	clamp_att[A].tilt=-11
	expect(step(raw,clamp_att,A,"nudge","-2",OPEN,10).attempts[A].tilt==-12,"tilt clamps at TILT_MIN")
	# MAX_NUDGES
	var cur:Dictionary=att
	var all_ok:=true
	for i in S.MAX_NUDGES:
		var rn:=step(raw,cur,A,"nudge","1" if i%2==0 else "-1",OPEN,3000)
		if not rn.ok:all_ok=false
		cur=rn.attempts
	expect(all_ok and cur[A].nudges==S.MAX_NUDGES,"MAX_NUDGES nudges are accepted")
	var over:=step(raw,cur,A,"nudge","1",OPEN,3000)
	expect(not over.ok and over.message==S.TOO_MANY and over.attempts.has(A) and over.attempts[A].nudges==S.MAX_NUDGES and over.attempts[A].tilt==cur[A].tilt,"nudge past MAX_NUDGES refused, attempt kept")
	# ---- standard timeout at 90 000 ms ----
	var ts:=step(raw,{},A,"start","west:standard",OPEN,5000)
	expect(step(raw,ts.attempts,A,"nudge","1",OPEN,5000+S.STANDARD_LIMIT_MS).ok,"standard nudge at exactly 90 000 ms is allowed")
	var to:=step(raw,ts.attempts,A,"nudge","1",OPEN,5000+S.STANDARD_LIMIT_MS+1)
	expect(not to.ok and to.event=="timeout" and to.message==S.TIMEOUT and not to.attempts.has(A) and to.state==raw,"standard nudge past 90 000 ms times out and discards")
	var ts2:=step(raw,{},A,"start","west:standard",OPEN,5000)
	var to2:=step(raw,ts2.attempts,A,"settle","",OPEN,5000+S.STANDARD_LIMIT_MS+1)
	expect(not to2.ok and to2.event=="timeout" and not to2.attempts.has(A),"standard settle past 90 000 ms times out even if balanced")
	var ts3:=begin(raw,{},A,"west:standard",OPEN,5000,0)
	expect(step(raw,ts3.attempts,A,"settle","",OPEN,5000+S.STANDARD_LIMIT_MS).ok,"standard settle at exactly 90 000 ms succeeds")
	# assisted: untimed until TTL
	var as1:=begin(raw,{},A,"west:assisted",OPEN,0,1)
	expect(step(raw,as1.attempts,A,"settle","",OPEN,S.ATTEMPT_TTL_MS).ok,"assisted has no time limit up to the TTL")
	var ex:=step(raw,as1.attempts,A,"settle","",OPEN,S.ATTEMPT_TTL_MS+1)
	expect(not ex.ok and ex.message==S.NO_ATTEMPT and not ex.attempts.has(A),"idle attempt expires after ATTEMPT_TTL_MS (touch_ms)")
	var kept:=step(raw,as1.attempts,A,"nudge","1",OPEN,S.ATTEMPT_TTL_MS-5)
	expect(kept.ok and step(raw,kept.attempts,A,"settle","",OPEN,S.ATTEMPT_TTL_MS+500000).message!=S.NO_ATTEMPT,"nudge refreshes touch_ms")
	expect(not S.expire(as1.attempts,S.ATTEMPT_TTL_MS+1).has(A) and S.expire(as1.attempts,S.ATTEMPT_TTL_MS).has(A) and S.expire("junk",0).is_empty() and S.expire({"x":5,"y":{}},0).is_empty(),"expire drops stale and junk entries")
	# ---- MAX_ATTEMPTS eviction ----
	var many:Dictionary={}
	var fine:=true
	for i in S.MAX_ATTEMPTS+6:
		var rm:=step(raw,many,"p%d"%i,"start","west:assisted",OPEN,1000+i)
		if not rm.ok:fine=false
		many=rm.attempts
	var live:=0
	for k in many:
		if k!=S.TRIES_KEY:live+=1
	expect(fine and live==S.MAX_ATTEMPTS and many.has("p%d"%(S.MAX_ATTEMPTS+5)) and not many.has("p0") and not many.has("p5") and many.has("p6"),"attempts capped at MAX_ATTEMPTS, oldest evicted")
	# ---- cancel ----
	var cn:=step(raw,{},A,"cancel","",OPEN,0)
	expect(cn.ok and cn.event=="cancel" and cn.attempts.is_empty() and cn.state==raw,"cancel with no attempt is ok")
	var cn2:=step(raw,att,A,"cancel","",t(1,3,0),9)
	expect(cn2.ok and not cn2.attempts.has(A) and cn2.event=="cancel","cancel discards own attempt (any phase)")
	var two:Dictionary=step(raw,att,B,"start","east:assisted",OPEN,10).attempts
	expect(step(raw,two,B,"cancel","",OPEN,11).attempts.has(A),"cancel keeps others' attempts")
	# ---- miss keeps attempt; success discards ----
	var ms1:=begin(raw,{},A,"west:standard",OPEN,0,-3)
	var miss:=step(raw,ms1.attempts,A,"settle","",OPEN,100)
	expect(not miss.ok and miss.event=="miss" and miss.attempts.has(A) and miss.state==raw and miss.message.contains("往右一點"),"miss keeps the attempt, hints right when tilt < target")
	var ms2:=begin(raw,{},A,"west:standard",OPEN,0,4)
	expect(step(raw,ms2.attempts,A,"settle","",OPEN,100).message.contains("往左一點"),"miss hints left when tilt > target")
	var win:=step(raw,begin(raw,{},A,"west:standard",OPEN,0,0).attempts,A,"settle","",OPEN,12345)
	expect(win.ok and win.stamp and win.event=="stamp" and not win.attempts.has(A) and win.message.contains("12.3") and win.message.contains(S.SITE_LABELS.west),"standard success: stamp, attempt discarded, seconds in message (%s)"%win.message)
	expect(win.state.tables.west.balanced==1 and win.state.tables.east.balanced==0 and win.state.log[A]["1"].balanced and not win.state.log[A]["1"].tasted and win.state.log[A]["1"].mode=="standard" and win.state.log[A]["1"].elapsed_ms==12345 and win.state.log[A]["1"].table=="west","record after standard success")
	expect(S.valid(win.state) and S.valid(win.state,OPEN) and not text_has(win.state.tables,[A]),"record valid; table counts carry no actor")
	var again:=step(win.state,win.attempts,A,"settle","",OPEN,20000)
	expect(not again.ok and again.message==S.NO_ATTEMPT and again.state==win.state,"repeat settle: no attempt, nothing counted twice")
	# ---- tolerance ----
	expect(not step(raw,begin(raw,{},A,"west:standard",OPEN,0,1).attempts,A,"settle","",OPEN,10).ok and not step(raw,begin(raw,{},A,"west:standard",OPEN,0,-1).attempts,A,"settle","",OPEN,10).ok,"standard tolerance 0: gap 1 misses")
	expect(step(raw,begin(raw,{},A,"west:assisted",OPEN,0,1).attempts,A,"settle","",OPEN,10).ok and step(raw,begin(raw,{},A,"west:assisted",OPEN,0,-1).attempts,A,"settle","",OPEN,10).ok,"assisted tolerance 1: gap 1 succeeds")
	expect(not step(raw,begin(raw,{},A,"west:assisted",OPEN,0,2).attempts,A,"settle","",OPEN,10).ok,"assisted gap 2 misses")
	# ---- grace settle ----
	var gr:Dictionary=begin(raw,{},A,"west:assisted",t(1,18,959),0,0).attempts
	expect(step(raw,gr,A,"settle","",t(1,18,960),500).ok and step(raw,gr,A,"settle","",t(1,18,989),500).ok,"settle ok in the grace window (16:00..16:29)")
	var late:=step(raw,gr,A,"settle","",t(1,18,990),500)
	expect(not late.ok and late.message==S.CLOSED_TABLE and not late.attempts.has(A) and late.state==raw,"settle at 16:30 refused, attempt discarded")
	expect(not step(raw,gr,A,"nudge","1",t(1,18,990),500).ok and step(raw,gr,A,"nudge","1",t(1,18,970),500).ok,"nudge follows the same grace rule")
	var gr2:Dictionary=begin(raw,{},A,"west:assisted",t(1,19,959),0,0).attempts
	expect(step(raw,gr2,A,"settle","",t(1,19,989),500).ok and not step(raw,gr2,A,"settle","",t(1,19,990),500).ok,"grace on the makeup day")
	var carry:Dictionary=begin(raw,{},A,"west:assisted",t(1,18,959),0,0).attempts
	expect(step(raw,carry,A,"settle","",t(1,19,700),500).ok,"a day-18 attempt can still settle during makeup (festival)")
	expect(not step(raw,carry,A,"settle","",t(1,20,5),500).ok,"but not on a closed day")
	# ---- stamp once per year ----
	var s1:=step(raw,begin(raw,{},A,"west:assisted",OPEN,0,0).attempts,A,"settle","",OPEN,50)
	expect(s1.stamp and s1.state.log[A]["1"].mode=="assisted" and s1.state.log[A]["1"].elapsed_ms==-1 and s1.state.tables.west.balanced==1,"assisted success stamps and keeps elapsed -1")
	var s2:=step(s1.state,begin(s1.state,{},A,"east:standard",OPEN,0,0).attempts,A,"settle","",OPEN,7000)
	expect(s2.ok and not s2.stamp and s2.event=="balanced" and s2.state.tables.east.balanced==1 and s2.state.tables.west.balanced==1 and s2.state.log[A]["1"].mode=="standard" and s2.state.log[A]["1"].elapsed_ms==7000 and s2.state.log[A]["1"].table=="east","second balance: no second stamp; standard upgrades the entry")
	var s3:=step(s2.state,begin(s2.state,{},A,"west:standard",OPEN,0,0).attempts,A,"settle","",OPEN,9000)
	expect(s3.state.log[A]["1"].elapsed_ms==7000 and s3.state.log[A]["1"].table=="east" and s3.state.tables.west.balanced==2,"slower standard does not replace the best time")
	var s4:=step(s3.state,begin(s3.state,{},A,"west:standard",OPEN,0,0).attempts,A,"settle","",OPEN,3000)
	expect(s4.state.log[A]["1"].elapsed_ms==3000 and s4.state.log[A]["1"].table=="west","faster standard replaces the best time")
	var s5:=step(s4.state,begin(s4.state,{},A,"west:assisted",OPEN,0,0).attempts,A,"settle","",OPEN,10)
	expect(s5.state.log[A]["1"].mode=="standard" and s5.state.log[A]["1"].elapsed_ms==3000,"assisted never downgrades a standard entry")
	# taste
	var ta:=step(raw,{},B,"taste","taste",OPEN,0)
	expect(ta.ok and ta.stamp and ta.event=="stamp" and ta.state.tasted==1 and ta.state.log[B]["1"].tasted and not ta.state.log[B]["1"].balanced and ta.state.log[B]["1"].mode=="" and ta.state.log[B]["1"].elapsed_ms==-1,"taste-only gets the stamp")
	var tb:=step(ta.state,{},B,"taste","taste",OPEN,1)
	expect(tb.ok and tb.event=="taste" and tb.message==S.TASTE_DUP and not tb.stamp and tb.state==ta.state,"second taste: ok, unchanged, no stamp")
	var tc:=step(ta.state,begin(ta.state,{},B,"west:assisted",OPEN,0,0).attempts,B,"settle","",OPEN,5)
	expect(tc.ok and not tc.stamp and tc.event=="balanced" and tc.state.log[B]["1"].balanced and tc.state.log[B]["1"].tasted and tc.state.tasted==1,"taste then balance: one stamp only")
	var td:=step(s1.state,{},A,"taste","taste",OPEN,0)
	expect(td.ok and not td.stamp and td.event=="taste" and td.state.tasted==1 and td.state.log[A]["1"].balanced and td.state.log[A]["1"].tasted,"balance then taste: one stamp only")
	expect(not step(raw,{},B,"taste","taste",t(1,18,599),0).ok and not step(raw,{},B,"taste","taste",t(1,18,960),0).ok and step(raw,{},B,"taste","taste",t(1,19,700),0).ok and not step(raw,{},B,"taste","sip",OPEN,0).ok,"taste only while festival, arg must be 'taste'")
	# year rollover
	var y2now:=107280.0
	var y2:=step(tc.state,begin(tc.state,{},B,"east:assisted",y2now,0,0).attempts,B,"settle","",y2now,5)
	expect(y2.ok and y2.stamp and y2.state.year==2 and y2.state.tasted==0 and y2.state.tables.east.balanced==1 and y2.state.tables.west.balanced==0 and y2.state.archive["1"].balanced==1 and y2.state.archive["1"].tasted==1 and y2.state.log[B].has("1") and y2.state.log[B].has("2"),"year 2 stamps again; year 1 archived, counts reset, log permanent")
	var yo:=S.public_view(tc.state,{},y2now)
	expect(yo.year==2 and yo.host.id=="azhe" and yo.tasted==0 and yo.tables.west.balanced==0 and yo.archive.has("1") and yo.phase=="open","public view derives the new year without writing")
	expect(S.state_of(tc.state,y2now).year==2 and S.state_of(tc.state).year==1 and tc.state.year==1,"state_of rolls lazily on a copy")
	expect(S.valid(y2.state,y2now) and not S.valid(y2.state,OPEN),"valid(record, now) rejects a record newer than the clock")
	var fut:=step(y2.state,{},B,"taste","taste",OPEN,0)
	expect(not fut.ok and fut.message==S.FUTURE and fut.state==y2.state,"a record newer than now is refused untouched")
	# failure leaves a deep copy of raw (and does not mutate it)
	var snapshot:=JSON.stringify(tc.state)
	var fl:=step(tc.state,{},B,"nudge","1",OPEN,0)
	expect(not fl.ok and JSON.stringify(fl.state)==snapshot and JSON.stringify(tc.state)==snapshot,"failure returns an equal copy; input untouched")
	fl.state["year"]=99
	expect(JSON.stringify(tc.state)==snapshot,"failure state is a deep copy")
	# ---- valid() ----
	expect(S.valid({}) and S.valid(S.fresh()) and not S.valid(null) and not S.valid([]) and not S.valid("x") and not S.valid(5),"valid: {} yes, non-dict no")
	var good:Dictionary=tc.state.duplicate(true)
	expect(S.valid(good) and S.valid(JSON.parse_string(JSON.stringify(good))),"valid survives a JSON round trip (ints load as float)")
	var junk:=[]
	var j:=good.duplicate(true);j["extra"]=1;junk.append(j)
	j=good.duplicate(true);j.erase("tasted");junk.append(j)
	j=good.duplicate(true);j["year"]=0;junk.append(j)
	j=good.duplicate(true);j["year"]=1.5;junk.append(j)
	j=good.duplicate(true);j["year"]=S.MAX_YEAR+1;junk.append(j)
	j=good.duplicate(true);j["tasted"]=-1;junk.append(j)
	j=good.duplicate(true);j["tasted"]=NAN;junk.append(j)
	j=good.duplicate(true);j["tables"]["north"]={"balanced":1};junk.append(j)
	j=good.duplicate(true);j["tables"]["west"]={"balanced":-3};junk.append(j)
	j=good.duplicate(true);j["tables"]["west"]={"balanced":1,"x":1};junk.append(j)
	j=good.duplicate(true);j["archive"]["x"]={"balanced":1,"tasted":1};junk.append(j)
	j=good.duplicate(true);j["archive"]["01"]={"balanced":1,"tasted":1};junk.append(j)
	j=good.duplicate(true);j["archive"]["2"]={"balanced":1};junk.append(j)
	j=good.duplicate(true);j["log"][B]["1"]["mode"]="turbo";junk.append(j)
	j=good.duplicate(true);j["log"][B]["1"]["table"]="north";junk.append(j)
	j=good.duplicate(true);j["log"][B]["1"]["elapsed_ms"]=-2;junk.append(j)
	j=good.duplicate(true);j["log"][B]["1"]["elapsed_ms"]=S.MAX_ELAPSED_MS+1;junk.append(j)
	j=good.duplicate(true);j["log"][B]["1"]["balanced"]="yes";junk.append(j)
	j=good.duplicate(true);j["log"][B]["1"]["extra"]=1;junk.append(j)
	j=good.duplicate(true);j["log"][B]={};junk.append(j)
	j=good.duplicate(true);j["log"][""]={"1":{"balanced":true,"tasted":false,"mode":"","elapsed_ms":-1,"table":""}};junk.append(j)
	j=good.duplicate(true);j["log"][" pad "]={"1":{"balanced":true,"tasted":false,"mode":"","elapsed_ms":-1,"table":""}};junk.append(j)
	j=good.duplicate(true);j["log"]["#tries"]={"1":{"balanced":true,"tasted":false,"mode":"","elapsed_ms":-1,"table":""}};junk.append(j)
	j=good.duplicate(true);j["log"]["x".repeat(S.MAX_ACTOR_LEN+1)]={"1":{"balanced":true,"tasted":false,"mode":"","elapsed_ms":-1,"table":""}};junk.append(j)
	var all_bad:=true
	for i in junk.size():
		if S.valid(junk[i]):
			all_bad=false
			push_error("junk record %d accepted"%i)
	expect(all_bad,"valid rejects %d junk shapes"%junk.size())
	var big:=good.duplicate(true)
	for i in S.MAX_PLAYERS+1:big["log"]["p%d"%i]={"1":{"balanced":true,"tasted":false,"mode":"","elapsed_ms":-1,"table":""}}
	expect(not S.valid(big),"valid rejects more than MAX_PLAYERS actors")
	var years:=good.duplicate(true)
	years["log"][B]={}
	for i in S.MAX_LOG_YEARS+1:years["log"][B][str(i+1)]={"balanced":true,"tasted":false,"mode":"","elapsed_ms":-1,"table":""}
	expect(not S.valid(years),"valid rejects more than MAX_LOG_YEARS years for one actor")
	var arch:=good.duplicate(true)
	for i in S.MAX_ARCHIVE+1:arch["archive"][str(i+10)]={"balanced":1,"tasted":0}
	expect(not S.valid(arch),"valid rejects more than MAX_ARCHIVE years")
	var corrupt:=step(junk[0],{},A,"taste","taste",OPEN,0)
	expect(not corrupt.ok and corrupt.message==S.BAD_RECORD and JSON.stringify(corrupt.state)==JSON.stringify(junk[0]),"apply refuses an invalid record untouched")
	# bounded counters
	var capped:=good.duplicate(true)
	capped["tables"]["west"]={"balanced":S.MAX_COUNT}
	capped["tasted"]=S.MAX_COUNT
	var cap_r:=step(capped,begin(capped,{},C,"west:assisted",OPEN,0,0).attempts,C,"settle","",OPEN,5)
	expect(cap_r.ok and cap_r.state.tables.west.balanced==S.MAX_COUNT and S.valid(cap_r.state),"table counter saturates at MAX_COUNT")
	var cap_t:=step(capped,{},C,"taste","taste",OPEN,0)
	expect(cap_t.ok and cap_t.state.tasted==S.MAX_COUNT,"taste counter saturates at MAX_COUNT")
	var full:=good.duplicate(true)
	for i in S.MAX_PLAYERS-full.log.size():full["log"]["q%d"%i]={"1":{"balanced":true,"tasted":false,"mode":"","elapsed_ms":-1,"table":""}}
	expect(S.valid(full) and not step(full,{},C,"taste","taste",OPEN,0).ok and step(full,{},B,"taste","taste",OPEN,0).ok==true,"a full log refuses new actors, existing ones still fine")
	# ---- public / own views ----
	var live_att:Dictionary=step(raw,step(raw,{},A,"start","west:standard",OPEN,0).attempts,B,"start","west:assisted",OPEN,0).attempts
	var pub:=S.public_view(tc.state,live_att,OPEN)
	expect(pub.phase=="open" and pub.festival and not pub.gong and pub.year==1 and pub.host.id=="xiuzhi" and pub.host.name==S.HOST_NAMES.xiuzhi and pub.tables.west.playing==2 and pub.tables.east.playing==0 and pub.tables.west.balanced==1 and pub.tasted==1,"public view shape and counts")
	expect(not text_has(pub,[A,B,C,"guest-"]) and not pub.has("log") and not pub.has("attempts"),"public view has no actor strings")
	expect(S.public_view({},{},t(1,18,725)).gong and S.public_view("junk",{},OPEN).tables.west.balanced==0 and S.public_view({},"junk",OPEN).tables.west.playing==0,"public view tolerates junk and shows the gong")
	var own:=S.view(tc.state,live_att,A,OPEN,4000)
	expect(own.phase=="open" and not own.stamp_this_year and own.attempt.table=="west" and own.attempt.mode=="standard" and own.attempt.tolerance==0 and own.attempt.limit_ms==S.STANDARD_LIMIT_MS and own.attempt.remaining_ms==S.STANDARD_LIMIT_MS-4000 and own.attempt.elapsed_ms==4000 and own.attempt.has("target") and own.attempt.has("tilt"),"own view: standard attempt with remaining time")
	var own_b:=S.view(tc.state,live_att,B,OPEN,4000)
	expect(own_b.stamp_this_year and own_b.balanced_this_year and own_b.tasted_this_year and own_b.years==[1] and own_b.log["1"].mode=="assisted" and own_b.attempt.limit_ms==0 and own_b.attempt.remaining_ms==-1 and own_b.attempt.tolerance==1,"own view: stamp this year, assisted attempt untimed")
	expect(S.view(tc.state,live_att,C,OPEN,0).attempt.is_empty() and not S.view(tc.state,live_att,C,OPEN,0).stamp_this_year and S.view(tc.state,live_att,A,OPEN,S.ATTEMPT_TTL_MS+1).attempt.is_empty() and S.view(tc.state,live_att,"",OPEN,0).log.is_empty(),"own view: others' attempts hidden, expired hidden, junk actor safe")
	expect(not S.view(tc.state,{},A,y2now,0).stamp_this_year and S.view(tc.state,{},B,y2now,0).years==[1],"stamp_this_year derives from the current year")
	expect(S.view(win.state,{},A,OPEN,0).stamp_this_year and not text_has(S.view(win.state,{},A,OPEN,0),["guest-"]),"own view stamp; no actor string")
	print("LUKANG_EGG_DAY checks=%d failures=%d"%[checks,failures])
	quit(1 if failures>0 or checks==0 else 0)

func _initialize()->void:
	run.call_deferred()
