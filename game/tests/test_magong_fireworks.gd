extends SceneTree
## 澎湖・港灣花火夜純規則測試（不依賴 world/transit；時間以 now 傳入）。
const S=preload("res://scripts/magong_fireworks.gd")
const DAY:=1440.0
const YEAR:=56.0*1440.0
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

func t(year:int,day:int,minute:float)->float:
	return float(year-1)*YEAR+float(day)*DAY+minute

func has_token(v:Variant,tokens:Array)->bool:
	var text:=JSON.stringify(v)
	for tk in tokens:
		if text.contains(String(tk)):return true
	return false

func run()->void:
	var UP:=t(1,10,720);var INV:=t(1,15,600);var PRE:=t(1,16,959)
	var PREP1:=t(1,16,960);var PREP1B:=t(1,16,1060);var SHOW1:=t(1,16,1140);var SHOW1B:=t(1,16,1170)
	var AFTER1:=t(1,16,1320);var AFTER1B:=t(1,16,1350);var D17AM:=t(1,17,540)
	var PREP2:=t(1,17,990);var SHOW2:=t(1,17,1200);var CLOSED2:=t(1,17,1320);var D18:=t(1,18,720)
	# ---- contract ids / phases / boundaries ----
	expect(S.ACTION=="magong_fireworks" and S.KEY==S.ACTION and S.REGION=="magong" and S.VIEW_KEY=="own_magong_fireworks" and S.PUBLIC_KEY=="magong_fireworks_public" and S.REWARD=="magong_harbor_lamp","contract ids")
	expect(S.calendar(UP).phase=="upcoming" and S.calendar(INV).phase=="invite" and S.calendar(PRE).phase=="invite","upcoming/invite/pre-open")
	expect(S.calendar(PREP1).phase=="prep" and S.calendar(PREP1B).phase=="prep" and S.calendar(t(1,16,1139)).phase=="prep","prep 16:00..18:59")
	expect(S.calendar(SHOW1).phase=="show" and S.calendar(t(1,16,1319)).phase=="show" and S.calendar(SHOW1B).phase=="show","show 19:00..21:59")
	expect(S.calendar(AFTER1).phase=="interval" and S.calendar(D17AM).phase=="interval" and S.calendar(t(1,17,959)).phase=="interval","interval after night 16 until 16:00 on 17")
	expect(S.calendar(PREP2).phase=="prep" and S.calendar(SHOW2).phase=="show" and S.calendar(CLOSED2).phase=="closed" and S.calendar(D18).phase=="closed" and S.calendar(t(1,40,0)).phase=="closed","night 17 prep/show/closed")
	expect(S.calendar(t(1,15,959)).phase=="invite" and S.calendar(t(1,15,960)).phase=="invite" and S.calendar(t(1,14,1439)).phase=="upcoming","day 15 stays invite, day 14 upcoming")
	var c0:=S.calendar(SHOW1)
	expect(c0.year==1 and c0.day==16 and c0.minute==1140 and c0.night=="16" and S.calendar(PREP2).night=="17" and S.calendar(INV).night=="" and S.calendar(D18).night=="" and S.calendar(D17AM).night=="17","night field")
	expect(S.calendar(t(1,55,1439)).year==1 and S.calendar(t(2,0,0)).year==2 and S.calendar(t(2,0,0)).day==0 and S.calendar(t(2,16,1200)).year==2,"year rollover 55 -> 0")
	expect(S.calendar(-5.0).phase=="upcoming" and S.calendar("x").year==1 and S.calendar(NAN).year==1,"calendar tolerates junk time")
	expect(S.is_festival("prep") and S.is_festival("show") and not S.is_festival("interval") and not S.is_festival("invite"),"festival == prep|show")
	# ---- positions / helpers ----
	expect(S.walkable(S.STATION) and S.walkable(Vector2i(S.ARRIVAL)) and S.walkable(S.SITE_CELLS.board) and S.walkable(S.HOST_CELL),"station/arrival/board/host walkable")
	var all_ok:=true
	for k in S.WATCH_SPOTS:
		if not S.walkable(S.WATCH_SPOTS[k]):all_ok=false
	for k in S.SITE_CELLS:
		if not S.walkable(S.SITE_CELLS[k]):all_ok=false
	expect(all_ok,"sites and watch spots walkable")
	expect(not S.walkable(Vector2i(30,42)) and not S.walkable(Vector2i(22,40)) and not S.walkable(Vector2i(S.BOAT.position)) and not S.walkable(Vector2i(15,14)) and not S.walkable(Vector2i(5,5)) and S.walkable(Vector2i(19,38)) and S.walkable(Vector2i(46,40)),"bay/boat/building/out-of-bounds not walkable; piers are")
	expect(S.in_bounds(Vector2i(10,10)) and S.in_bounds(Vector2i(69,49)) and not S.in_bounds(Vector2i(70,49)) and not S.in_bounds(Vector2i(9,10)),"in_bounds")
	expect(S.site_at(S.SITE_CELLS.west)=="west" and S.site_at(S.SITE_CELLS.board)=="board" and S.site_at(Vector2i(1,1))=="" and S.spot_at(S.WATCH_SPOTS.pier)=="pier" and S.spot_at(S.WATCH_SPOTS.east)=="east" and S.spot_at(Vector2i(1,1))=="","site_at/spot_at")
	expect(S.in_reach(Vector2(S.SITE_CELLS.center)+Vector2(0.5,0.5),S.SITE_CELLS.center,S.REACH) and S.in_reach(Vector2(36.5,37.5),S.SITE_CELLS.center,S.REACH) and not S.in_reach(Vector2(36.5,39.5),S.SITE_CELLS.center,S.REACH) and not S.in_reach(Vector2(NAN,1),S.SITE_CELLS.center,S.REACH),"in_reach")
	expect(S.cue("light")=="action" and S.cue("hint")=="notice" and S.cue("keepsake")=="reward" and S.cue("nope")=="action" and S.cue("watch")==S.EVENT_CUES.watch,"cue")
	expect(S.track_for("prep")==S.TRACK_FESTIVAL and S.track_for("show")==S.TRACK_FESTIVAL and S.track_for("invite")==S.TRACK_DAILY and S.track_for("closed")==S.TRACK_DAILY and S.track_for("interval")==S.TRACK_DAILY,"track_for")
	expect(S.host_for(1)=="captain" and S.host_for(2)=="xiaoli" and S.host_for(3)=="captain" and S.HOST_NAMES.has("captain") and S.HOST_NAMES.has("xiaoli"),"host_for rotates")
	# ---- light ----
	var l0:=S.apply({},A,"light","west:warm",PREP1)
	expect(l0.ok and l0.event=="light" and not l0.reward and l0.message.contains("暖金") and l0.state.nights["16"].lanterns.west.color=="warm" and l0.state.nights["16"].lanterns.west.who.has(A) and l0.state.year==1,"first light sets colour, who, event light")
	var l1:=S.apply(l0.state,B,"light","west:ocean",PREP1B)
	expect(l1.ok and l1.event=="change" and l1.message.contains("海藍") and l1.state.nights["16"].lanterns.west.color=="ocean" and l1.state.nights["16"].lanterns.west.who.has(A) and l1.state.nights["16"].lanterns.west.who.has(B),"change colour adds helper")
	var l2:=S.apply(l1.state,A,"light","west:ocean",PREP1B)
	expect(not l2.ok and l2.message==S.SAME_COLOR and l2.event=="hint" and l2.state==l1.state,"same colour refused, state unchanged")
	var l3:=S.apply(l1.state,A,"light","center:coral",PREP1B)
	expect(l3.ok and l3.event=="light" and l3.message.contains("珊瑚紅") and l3.state.nights["16"].lanterns.size()==2,"second site lit")
	# night 17 independent
	var n17:=S.apply(l3.state,B,"light","west:coral",PREP2)
	expect(n17.ok and n17.event=="light" and n17.state.nights["17"].lanterns.west.color=="coral" and n17.state.nights["16"].lanterns.west.color=="ocean" and n17.state.nights["17"].lanterns.size()==1,"night 17 independent of night 16")
	# lock at 19:00
	var lock:=S.apply(l3.state,A,"light","east:warm",SHOW1)
	expect(not lock.ok and lock.message==S.LOCKED and lock.event=="hint" and lock.state==l3.state,"lock exactly at 19:00")
	expect(S.apply(l3.state,A,"light","west:warm",t(1,16,1139)).ok,"18:59 still prep")
	var over:=S.apply(l3.state,A,"light","east:warm",AFTER1)
	expect(not over.ok and over.message==S.OVER and over.event=="" and over.state==l3.state,"after night: packed away")
	expect(S.apply(l3.state,A,"light","east:warm",D17AM).message==S.OVER and S.apply(l3.state,A,"light","east:warm",CLOSED2).message==S.OVER and S.apply(l3.state,A,"light","east:warm",D18).message==S.OVER,"interval/closed all packed away")
	for ph in [UP,INV,PRE]:
		var no:=S.apply({},A,"light","west:warm",ph)
		expect(not no.ok and no.message==S.NOT_OPEN and no.event=="" and no.state.is_empty(),"not open before 16:00")
	for bad in ["","west","west:","west:pink",":warm","wast:warm","west:warm:x","board:warm"]:
		var br:=S.apply({},A,"light",bad,PREP1)
		expect(not br.ok and br.message==S.BAD_ARG and br.state.is_empty(),"bad light arg '%s'"%bad)
	expect(not S.apply({},A,"dance","x",PREP1).ok and S.apply({},A,"dance","x",PREP1).message==S.BAD_REQUEST,"unknown verb")
	expect(not S.apply({},"","light","west:warm",PREP1).ok and not S.apply({},"  x","light","west:warm",PREP1).ok,"bad actor refused")
	expect(not S.apply({"junk":1},A,"light","west:warm",PREP1).ok and S.apply({"junk":1},A,"light","west:warm",PREP1).state=={"junk":1},"bad record refused, copy returned")
	# ---- watch ----
	var w0:=S.apply({},A,"watch","pier",SHOW1)
	expect(w0.ok and w0.reward and w0.event=="keepsake" and w0.message.contains("老船長") and w0.message.contains(S.REWARD_NAME),"first watch grants keepsake (captain year 1)")
	expect(w0.state.keepsake.has(A) and w0.state.log[A]["1"].night=="16" and w0.state.log[A]["1"].palette==["warm","warm","warm"] and w0.state.nights["16"].watchers.has(A) and w0.state.nights["16"].lanterns.is_empty(),"watch with zero lanterns, empty-handed: default palette logged")
	var wd:=S.apply(w0.state,A,"watch","west",SHOW1B)
	expect(not wd.ok and wd.message==S.WATCH_DUP and wd.event=="hint" and not wd.reward and wd.state==w0.state,"dup watch same night refused")
	var wd2:=S.apply(w0.state,A,"watch","east",SHOW2)
	expect(not wd2.ok and wd2.message==S.WATCH_DUP and wd2.state==w0.state,"dup watch other night same year refused")
	var wl:=S.apply(l3.state,B,"watch","east",SHOW1)
	expect(wl.ok and wl.state.log[B]["1"].palette==["ocean","coral","warm"] and wl.reward,"watch logs palette from lit lanterns (west ocean, center coral, east default)")
	var wc:=S.apply(wl.state,C,"watch","west",SHOW1B)
	expect(wc.ok and wc.state.nights["16"].watchers.size()==2 and wc.state.keepsake.size()==2,"third player watches too")
	for ph in [UP,INV,PRE,AFTER1,D17AM,CLOSED2,D18]:
		var nw:=S.apply({},A,"watch","pier",ph)
		expect(not nw.ok and nw.message==S.WATCH_NOT_OPEN and nw.event=="" and nw.state.is_empty(),"watch refused outside show")
	var wp:=S.apply({},A,"watch","pier",PREP1B)
	expect(not wp.ok and wp.message==S.WATCH_NOT_OPEN and wp.event=="hint","watch during prep is a hint")
	for bad in ["","moon","board","Pier"]:
		expect(not S.apply({},A,"watch",bad,SHOW1).ok and S.apply({},A,"watch",bad,SHOW1).message==S.BAD_ARG,"bad watch arg '%s'"%bad)
	# year 2: logs again, no second keepsake, host xiaoli
	var Y2S:=t(2,16,1170)
	var y2:=S.apply(w0.state,A,"watch","west",Y2S)
	expect(y2.ok and not y2.reward and y2.event=="watch" and y2.state.log[A].has("1") and y2.state.log[A].has("2") and y2.state.year==2 and y2.state.keepsake.size()==1 and not y2.message.contains(S.REWARD_NAME),"year 2 logs again, no 2nd keepsake")
	var y2n:=S.apply(w0.state,B,"watch","west",Y2S)
	expect(y2n.ok and y2n.reward and y2n.message.contains("小栗"),"year 2 newcomer: keepsake from xiaoli")
	# ---- lazy rollover / archive ----
	var pre:=S.apply(l3.state,A,"watch","pier",SHOW1)
	var before_rollover:Dictionary=pre.state.duplicate(true)
	var rolled:=S.apply(pre.state,A,"light","center:ocean",t(2,16,1000))
	expect(rolled.ok and rolled.state.year==2 and rolled.state.archive.has("1") and rolled.state.archive["1"]["16"]==["ocean","coral","warm"] and not rolled.state.archive["1"].has("17") and rolled.state.nights.size()==1 and rolled.state.nights["16"].lanterns.size()==1,"rollover: archive[1][16] palette, nights reset, new light recorded")
	expect(rolled.state.log[A].has("1") and rolled.state.keepsake.has(A),"rollover keeps log and keepsake")
	expect(pre.state==before_rollover,"apply does not mutate its input")
	var arch_both:=S.apply(S.apply(l3.state,B,"light","west:coral",PREP2).state,B,"watch","pier",SHOW2)
	var rolled2:=S.apply(arch_both.state,A,"light","west:warm",t(2,15,0))
	expect(not rolled2.ok,"year 2 day 15 light refused (invite)")
	var rolled3:=S.apply(arch_both.state,A,"light","west:warm",t(2,16,1000))
	expect(rolled3.state.archive["1"].has("16") and rolled3.state.archive["1"].has("17") and rolled3.state.archive["1"]["17"][0]=="coral","rollover archives both nights that had activity")
	var late:=S.apply(l3.state,A,"watch","pier",t(1,16,1319))
	expect(late.ok and S.valid(late.state,t(1,16,1319)),"watch at 21:59")
	# d55 -> d56 boundary: record of year 1 viewed at last minute of year 1 vs first of year 2
	var pv_y1:=S.public_view(l3.state,t(1,55,1439));var pv_y2:=S.public_view(l3.state,t(2,0,0))
	expect(pv_y1.year==1 and pv_y1.nights["16"].lit==2 and not pv_y1.archive.has("1") and pv_y2.year==2 and pv_y2.nights["16"].lit==0 and pv_y2.archive.has("1") and pv_y2.archive["1"]["16"]==["ocean","coral","warm"],"d55 -> d56: derived archive without mutation")
	expect(S.state_of(l3.state,t(2,0,0)).archive.has("1") and S.state_of(l3.state,t(1,16,960)).year==1 and S.state_of({"junk":1},PREP1).is_empty() and S.state_of({},PREP1).is_empty()==false,"state_of rolls / rejects junk / blank gets year")
	# ---- valid ----
	expect(S.valid({}) and S.valid({},PREP1) and S.valid(w0.state) and S.valid(w0.state,SHOW1) and S.valid(rolled3.state,t(2,16,1000)),"valid accepts {} and real records")
	expect(not S.valid(y2.state,SHOW1),"future-year record invalid at now")
	expect(not S.valid(null) and not S.valid([]) and not S.valid("x") and not S.valid(3),"valid rejects non-dicts")
	var junk:Array=[{"year":1},{"year":0,"nights":{},"archive":{},"log":{},"keepsake":{}},{"year":-3,"nights":{},"archive":{},"log":{},"keepsake":{}},{"year":1.5,"nights":{},"archive":{},"log":{},"keepsake":{}},{"year":1,"nights":{"18":{"lanterns":{},"watchers":{}}},"archive":{},"log":{},"keepsake":{}},
		{"year":1,"nights":{"16":{"lanterns":{"north":{"color":"warm","who":{}}},"watchers":{}}},"archive":{},"log":{},"keepsake":{}},
		{"year":1,"nights":{"16":{"lanterns":{"west":{"color":"pink","who":{}}},"watchers":{}}},"archive":{},"log":{},"keepsake":{}},
		{"year":1,"nights":{"16":{"lanterns":{"west":{"color":"warm","who":{"":true}}},"watchers":{}}},"archive":{},"log":{},"keepsake":{}},
		{"year":1,"nights":{"16":{"lanterns":{},"watchers":{"a":false}}},"archive":{},"log":{},"keepsake":{}},
		{"year":1,"nights":{},"archive":{"x":{"16":["warm","warm","warm"]}},"log":{},"keepsake":{}},
		{"year":1,"nights":{},"archive":{"1":{"16":["warm","warm"]}},"log":{},"keepsake":{}},
		{"year":1,"nights":{},"archive":{"1":{}},"log":{},"keepsake":{}},
		{"year":1,"nights":{},"archive":{},"log":{"a":{"1":{"night":"16"}}},"keepsake":{}},
		{"year":1,"nights":{},"archive":{},"log":{"a":{"1":{"night":"18","palette":["warm","warm","warm"]}}},"keepsake":{}},
		{"year":1,"nights":{},"archive":{},"log":{"a":{}},"keepsake":{}},
		{"year":1,"nights":{},"archive":{},"log":{},"keepsake":{"a":1}},
		{"year":1,"nights":{},"archive":{},"log":{},"keepsake":{},"extra":1},
		{"year":100001,"nights":{},"archive":{},"log":{},"keepsake":{}}]
	var jn:=0
	for j in junk:
		jn+=1
		expect(not S.valid(j),"junk record %d rejected"%jn)
	var big:={}
	for i in S.MAX_PLAYERS+1:big["p%d"%i]=true
	expect(not S.valid({"year":1,"nights":{},"archive":{},"log":{},"keepsake":big}),"oversize keepsake rejected")
	var many_arch:={}
	for i in S.MAX_ARCHIVE+1:many_arch[str(i+1)]={"16":["warm","warm","warm"]}
	expect(not S.valid({"year":1,"nights":{},"archive":many_arch,"log":{},"keepsake":{}}),"oversize archive rejected")
	var long_actor:="".rpad(S.MAX_ACTOR_LEN+1,"x")
	expect(not S.valid({"year":1,"nights":{},"archive":{},"log":{},"keepsake":{long_actor:true}}),"over-long actor rejected")
	expect(S.valid({"year":1.0,"nights":{"16":{"lanterns":{"west":{"color":"warm","who":{"a":true}}},"watchers":{"a":true}}},"archive":{"1":{"17":["warm","coral","ocean"]}},"log":{"a":{"1":{"night":"16","palette":["warm","warm","warm"]}}},"keepsake":{"a":true}}),"float year accepted (JSON round trip)")
	var json_rt:Variant=JSON.parse_string(JSON.stringify(y2.state))
	expect(S.valid(json_rt,Y2S) and S.apply(json_rt,A,"light","west:warm",t(2,17,1000)).ok,"JSON round-tripped record valid and usable")
	var fl:=S.apply(json_rt,B,"watch","pier",t(2,17,1200))
	expect(fl.ok and fl.state.year==2 and typeof(fl.state.year)==TYPE_INT,"float year normalised to int on apply")
	# failed apply returns deep copy
	var fresh_copy:=S.apply(l3.state,A,"light","west:ocean",PREP1B)
	fresh_copy.state["year"]=99
	expect(l3.state.year==1,"failed state is a deep copy")
	# ---- public_view ----
	var tokens:=[A,B,C]
	var full:Dictionary=S.apply(S.apply(l3.state,B,"watch","pier",SHOW1).state,A,"watch","west",SHOW1B).state
	for now in [UP,INV,PREP1B,SHOW1,AFTER1,D17AM,SHOW2,D18,Y2S]:
		var pv:=S.public_view(full,now)
		expect(not has_token(pv,tokens) and not has_token(S.view(full,A,now).keys(),tokens),"public_view carries no actor strings at %s"%str(now))
	var pv_show:=S.public_view(full,SHOW1)
	expect(pv_show.phase=="show" and pv_show.festival and pv_show.show and pv_show.locked and pv_show.night=="16" and pv_show.host.id=="captain" and pv_show.host.name=="老船長" and pv_show.year==1 and pv_show.day==16,"public_view show header")
	expect(pv_show.palette==["ocean","coral","warm"] and pv_show.lanterns.west.color=="ocean" and pv_show.lanterns.west.lit and pv_show.lanterns.west.helpers==2 and pv_show.lanterns.center.helpers==1 and not pv_show.lanterns.east.lit and pv_show.lanterns.east.color=="" and pv_show.watchers==2,"public_view lanterns/palette/watchers")
	expect(pv_show.nights["16"].lit==2 and pv_show.nights["16"].watchers==2 and not pv_show.nights["16"].finished and not pv_show.nights["17"].finished and pv_show.nights["17"].lit==0 and pv_show.nights["17"].palette==["warm","warm","warm"],"public_view nights summary")
	var pv_prep:=S.public_view(full,PREP1B)
	expect(not pv_prep.locked and not pv_prep.show and pv_prep.festival,"prep unlocked")
	var pv_after:=S.public_view(full,AFTER1)
	expect(pv_after.phase=="interval" and pv_after.nights["16"].finished and not pv_after.nights["17"].finished and pv_after.palette==["ocean","coral","warm"] and pv_after.locked,"after night 16: finished, palette retained")
	var pv_17am:=S.public_view(full,D17AM)
	expect(pv_17am.night=="17" and pv_17am.nights["16"].finished and pv_17am.palette==["warm","warm","warm"],"day 17 morning shows night 17 (empty) defaults")
	var pv_c:=S.public_view(full,D18)
	expect(pv_c.phase=="closed" and pv_c.nights["16"].finished and pv_c.nights["17"].finished and pv_c.night=="" and pv_c.palette==["warm","warm","warm"],"closed day: last night (17, unlit) palette defaults")
	var pv_blank:=S.public_view({},UP)
	expect(pv_blank.phase=="upcoming" and pv_blank.palette==["warm","warm","warm"] and pv_blank.watchers==0 and pv_blank.archive.is_empty() and not pv_blank.lanterns.west.lit,"blank public view")
	expect(S.public_view({"junk":1},SHOW1).watchers==0 and S.public_view(null,SHOW1).phase=="show","public_view tolerates junk")
	expect(S.public_view(full,Y2S).host.id=="xiaoli" and S.public_view(full,Y2S).archive.has("1") and S.public_view(full,Y2S).nights["16"].lit==0,"year 2 host xiaoli, derived archive, nights blank")
	# ---- view ----
	var va:=S.view(full,A,SHOW1B)
	expect(va.phase=="show" and va.log["1"].night=="16","view basics")
	expect(va.watched_this_year and va.keepsake and va.years==[1],"view A: watched, keepsake, years")
	expect(va.lit_tonight==["west","center"],"view A lit_tonight is own sites (west warm then center coral)")
	var vc:=S.view(full,C,SHOW1B)
	expect(not vc.watched_this_year and not vc.keepsake and vc.years==[] and vc.log.is_empty() and vc.lit_tonight==[],"view stranger blank")
	var vy2:=S.view(full,A,Y2S)
	expect(not vy2.watched_this_year and vy2.keepsake and vy2.years==[1] and vy2.lit_tonight==[],"view year 2: not watched yet, keepsake and log kept")
	expect(S.view(full,"",SHOW1).years==[] and S.view({"junk":1},A,SHOW1).years==[],"view tolerates bad actor / junk record")
	# ---- JSON byte stability of state ----
	var dump:=JSON.stringify(S.state_of(full,SHOW1))
	expect(JSON.stringify(S.state_of(JSON.parse_string(JSON.stringify(full)),SHOW1))==dump,"state_of stable across JSON round trip")
	print("MAGONG_FIREWORKS checks=%d failures=%d"%[checks,failures])
	quit(1 if failures>0 or checks==0 else 0)

func _initialize()->void:
	run.call_deferred()
