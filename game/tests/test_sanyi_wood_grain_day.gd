extends SceneTree
## 三義・木紋工坊日純規則測試（不依賴 transit/regions/world；時間以 now 傳入）。
const S=preload("res://scripts/sanyi_wood_grain_day.gd")
const YUANLI=preload("res://scripts/yuanli_weaving_day.gd")
const XINPU=preload("res://scripts/xinpu_persimmon_day.gd")
const FAIR=preload("res://scripts/xinshe_flower_market.gd")
const CHIME=preload("res://scripts/wangan_chime_fair.gd")
const HARVEST=preload("res://scripts/wangan_harvest_show.gd")
const BIRDS=preload("res://scripts/qigu_bird_day.gd")
const MOON=preload("res://scripts/moon_supper.gd")
const DONGGANG=preload("res://scripts/donggang_shipwright.gd")
const CHISHANG=preload("res://scripts/chishang_rice_feast.gd")
const DAY:=1440.0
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

## 第 year 年、年內第 day 天、當日第 minute 分鐘（year 從 1 起算）。
func at(day:int,minute:float,year:int=1)->float:
	return float((year-1)*56+day)*DAY+minute

func act(rec:Variant,who:String,verb:String,arg:String,now:float)->Dictionary:
	return S.apply(rec,who,now,verb,arg)

func good_dir(rec:Dictionary,who:String,now:float)->String:
	var year:int=int(S.calendar(now).year)
	var idx:int=S.clue_index(year,int(rec["made"].get(who,0)))
	var p:Variant=rec["plaques"].get(who)
	if p is Dictionary and int(p["year"])==year:idx=int(p["clue"])
	return String(S.clue(year,idx)["grain"])

## 刻、蓋、掛一塊；回傳最後一步（hang）的結果，consume 改為 stamp 的 consume。
func make(rec:Dictionary,who:String,t_make:float,arg:String,t_hang:float)->Dictionary:
	var cur:Dictionary=rec
	var r:=act(cur,who,"carve",good_dir(cur,who,t_make),t_make)
	expect(bool(r.ok),"make carve: "+str(r.message))
	cur=r.record
	r=act(cur,who,"stamp",arg,t_make)
	expect(bool(r.ok),"make stamp: "+str(r.message))
	var consumed:String=str(r.consume)
	cur=r.record
	r=act(cur,who,"hang","",t_hang)
	expect(bool(r.ok),"make hang: "+str(r.message))
	r["consume"]=consumed
	return r

## 去年已掛一塊、終身已掛 made 塊的紀錄（用來指定今年看到哪條線索）。
func craft(prev_year:int,made:int)->Dictionary:
	var rec:=S.fresh()
	rec["plaques"][A]={"year":prev_year,"day":31,"teacher":S.teacher_for_year(prev_year)["id"],"clue":0,"carved":true,"stain":"natural","hung":true}
	rec["made"][A]=made
	return rec

func _init()->void:
	var main_noon:=at(31,720.0)
	var evening:=at(31,1020.0)
	var late_evening:=at(31,1100.0)
	var catch_noon:=at(33,720.0)
	_contract()
	_calendar(main_noon,evening,catch_noon)
	_teachers_and_banks()
	_refusals(main_noon,catch_noon)
	_request_safety(main_noon)
	_incorrect_and_flow(main_noon,evening)
	_stains(main_noon,late_evening)
	_two_players(main_noon,late_evening)
	_repeat_and_catchup(main_noon,late_evening,catch_noon)
	_years_and_history()
	_banks_matrix()
	_persistence(main_noon)
	_views(main_noon,evening,late_evening)
	print("SANYI_WOOD_GRAIN_RULES checks=%d failures=%d exit=%d"%[checks,failures,1 if failures>0 or checks==0 else 0])
	quit(1 if failures>0 or checks==0 else 0)

func _contract()->void:
	expect(S.KEY=="sanyi_wood_grain_day" and S.ACTION==S.KEY and S.REGION=="sanyi","keys")
	expect(S.VIEW_KEY=="own_sanyi_wood_grain_day" and S.PUBLIC_KEY=="sanyi_wood_grain_day_public","view keys")
	expect(S.TITLE=="苗栗三義・木紋工坊日" and S.REWARD=="sanyi_window_plaque" and S.REWARD_NAME!="","names")
	expect(S.VERBS==["carve","stamp","hang"] and S.SITES_BY_VERB.size()==3,"verbs")
	for verb in S.VERBS:expect(S.SITE_LABELS.has(S.SITES_BY_VERB[verb]),"site label "+verb)
	expect(S.EXTRAS==["wood","plank"] and S.STAIN_ARGS==["free","wood","plank"],"stain args use existing item ids")
	expect(S.valid(S.fresh()) and S.fresh()=={"plaques":{},"history":{},"made":{}},"fresh record")
	# the date is independent of every other formal festival day in the same season
	expect(S.INVITE_DAY<S.MAIN_DAY and S.MAIN_DAY<S.CATCHUP_DAY,"date order")
	expect(S.MAIN_DAY>=28 and S.CATCHUP_DAY<=41 and S.INVITE_DAY>=28,"all in autumn")
	var spans:={"yuanli":[YUANLI.OPEN_FIRST,YUANLI.OPEN_LAST],"xinpu":[XINPU.OPEN_FIRST,XINPU.OPEN_LAST],
		"fair":[FAIR.OPEN_FIRST,FAIR.OPEN_LAST],"chime":[CHIME.OPEN_FIRST,CHIME.OPEN_LAST],
		"harvest":[HARVEST.OPEN_FIRST,HARVEST.OPEN_LAST],"birds":[BIRDS.OPEN_FIRST,BIRDS.OPEN_LAST],
		"moon":[MOON.OPEN_FIRST,MOON.OPEN_LAST],"donggang":[DONGGANG.OPEN_FIRST,DONGGANG.OPEN_LAST],
		"chishang":[CHISHANG.EVENT_DAY,CHISHANG.EVENT_DAY]}
	for id in spans:
		var span:Array=spans[id]
		expect(S.MAIN_DAY<int(span[0]) or S.MAIN_DAY>int(span[1]),"main day is free of %s open days"%id)

func _calendar(main_noon:float,evening:float,catch_noon:float)->void:
	expect(S.calendar(0.0)=={"year":1,"phase":"upcoming"},"upcoming")
	expect(S.calendar(at(29,1000.0))["phase"]=="upcoming","day before invite")
	expect(S.calendar(at(30,0.0))["phase"]=="invite" and S.calendar(at(31,599.0))["phase"]=="invite","invite until open")
	expect(S.calendar(at(31,600.0))["phase"]=="open" and S.calendar(at(31,1199.0))["phase"]=="open","open window")
	expect(S.calendar(at(31,1200.0))["phase"]=="closed" and S.calendar(at(32,700.0))["phase"]=="closed","closed after")
	expect(S.calendar(at(33,599.0))["phase"]=="closed","catch-up not before 10:00")
	expect(S.calendar(at(33,600.0))["phase"]=="catchup" and S.calendar(at(33,1019.0))["phase"]=="catchup","catch-up window")
	expect(S.calendar(at(33,1020.0))["phase"]=="closed" and S.calendar(at(34,700.0))["phase"]=="closed","catch-up closes at 17:00")
	expect(S.calendar(at(0,0.0,2))=={"year":2,"phase":"upcoming"} and S.calendar(at(31,700.0,2))=={"year":2,"phase":"open"},"year 2 repeats the calendar")
	expect(S.calendar(-1.0)["year"]==1 and S.calendar("x")["phase"]=="upcoming" and S.calendar(NAN)["phase"]=="upcoming","bad time")
	expect(not bool(S.public_view({},main_noon).show) and bool(S.public_view({},evening).show),"evening display starts 17:00")
	expect(not bool(S.public_view({},catch_noon).show) and bool(S.public_view({},catch_noon).gallery_open),"catch-up needs no evening")
	for ph in ["upcoming","invite","open","show","catchup","closed"]:expect(S.guide_line(ph,1)!="" and S.guide_line(ph,2)!="","guide "+ph)
	expect(S.guide_line("open",1)!=S.guide_line("open",2),"guide differs per teacher")

func _teachers_and_banks()->void:
	var t1:=S.teacher_for_year(1)
	var t2:=S.teacher_for_year(2)
	expect(t1["id"]!=t2["id"] and t1["name"]!=t2["name"] and t1["pattern"]!=t2["pattern"],"two distinct teachers and patterns")
	expect(S.teacher_for_year(3)["id"]==t1["id"] and S.teacher_for_year(4)["id"]==t2["id"] and S.teacher_for_year(0)["id"]==t2["id"],"teacher rotation")
	for t in S.TEACHERS:
		expect(S.BANKS.has(t["id"]) and (S.BANKS[t["id"]] as Array).size()==S.BANK_SIZE and S.PATTERN_NAMES.has(t["pattern"]),"bank shape "+str(t["id"]))
		var dirs:={}
		for e in S.BANKS[t["id"]]:
			dirs[e["dir"]]=true
			expect(S.DIRS.has(e["dir"]) and str(e["text"])!="","bank entry")
		expect(dirs.size()==S.BANK_SIZE,"each bank covers all directions "+str(t["id"]))
	for i in S.BANK_SIZE:expect(S.clue(1,i)["grain"]!=S.clue(2,i)["grain"] and S.clue(1,i)["text"]!=S.clue(2,i)["text"],"same slot differs between teachers %d"%i)
	expect(S.clue(1,3)["index"]==0 and S.clue(1,-1)["index"]==S.BANK_SIZE-1,"clue index wraps")
	var seen:={}
	for made in 6:seen[S.clue_index(1,made)]=true
	expect(seen.size()==S.BANK_SIZE,"clue rotates with made")
	expect(S.clue_index(1,0)!=S.clue_index(1,1) and S.clue_index(1,0)!=S.clue_index(2,0),"clue varies across plaques and years")
	expect(S.resident_line("ripple",0)!=S.resident_line("ripple",1) and S.resident_line("ring",0)!=S.resident_line("ripple",0),"resident lines")
	expect(S.DIR_NAMES.size()==S.DIRS.size() and S.STAIN_NAMES.size()==3 and S.STAIN_BY_ARG.size()==3,"names")

func _refusals(main_noon:float,catch_noon:float)->void:
	var rec:=S.fresh()
	for t in [0.0,at(30,700.0),at(31,500.0),at(31,1200.0),at(32,700.0),at(33,500.0),at(33,1020.0),at(0,0.0,2)]:
		var r:=act(rec,A,"carve",good_dir(rec,A,main_noon),t)
		expect(not bool(r.ok) and r.message==S.NOT_OPEN and r.record==rec and r.consume=="" and r.give=={},"closed refuses at %s"%t)
	expect(bool(act(rec,A,"carve",good_dir(rec,A,main_noon),main_noon).ok) and bool(act(rec,A,"carve",good_dir(rec,A,catch_noon),catch_noon).ok),"open and catch-up accept")

func _request_safety(main_noon:float)->void:
	var rec:=S.fresh()
	var before:=rec.duplicate(true)
	var dir:=good_dir(rec,A,main_noon)
	expect(not bool(act(rec,A,"dance","",main_noon).ok) and act(rec,A,"dance","",main_noon).message==S.BAD_VERB,"bad verb")
	for who in ["","  x"," x","x ","a\nb","a\tb","x".repeat(S.MAX_ACTOR_LEN+1)]:
		var r:=act(rec,who,"carve",dir,main_noon)
		expect(not bool(r.ok) and r.message==S.BAD_TOKEN and r.record==rec,"bad token %s"%who.json_escape())
	expect(bool(act(rec,"x".repeat(S.MAX_ACTOR_LEN),"carve",dir,main_noon).ok),"max length token ok")
	for arg in ["","nope","HORIZONTAL","horizontal ","horizontal:x","0"]:
		var r:=act(rec,A,"carve",arg,main_noon)
		expect(not bool(r.ok) and r.message==S.BAD_DIR and r.record==rec,"bad carve arg '%s'"%arg)
	var carved:Dictionary=act(rec,A,"carve",dir,main_noon).record
	for arg in ["","nope","Free","sweet_potato","hardwood","wood "]:
		var r:=act(carved,A,"stamp",arg,main_noon)
		expect(not bool(r.ok) and r.message==S.BAD_STAIN and r.record==carved and r.consume=="","bad stamp arg '%s'"%arg)
	var stamped:Dictionary=act(carved,A,"stamp","free",main_noon).record
	expect(act(stamped,A,"hang","x",at(31,1100.0)).message==S.BAD_ARG,"hang takes no arg")
	for junk in [null,1,"x",[],{},{"plaques":{}},{"plaques":{},"history":{},"made":{},"x":1},{"plaques":[],"history":{},"made":{}},{"plaques":{"":{}},"history":{},"made":{}}]:
		expect(not S.valid(junk),"junk invalid %s"%str(junk))
		var r:=act(junk,A,"carve",dir,main_noon)
		expect(not bool(r.ok) and r.message==S.BAD_RECORD and r.consume=="" and r.give=={},"junk refused %s"%str(junk))
	var future:=craft(5,1)
	var fr:=act(future,A,"carve",dir,main_noon)
	expect(S.valid(future) and not S.within_clock(future,main_noon) and S.within_clock(future,at(31,700.0,6)),"within_clock")
	expect(not bool(fr.ok) and fr.message==S.FUTURE and fr.record==future,"future record refused")
	expect(S.public_view(future,main_noon).hung_count==0 and S.view(future,A,main_noon).made==0,"views ignore future record")
	# the passed-in record is never mutated, even on success
	var snap:=stamped.duplicate(true)
	act(stamped,A,"hang","",at(31,1100.0))
	act(stamped,B,"carve",dir,main_noon)
	expect(stamped==snap and before==rec,"apply does not mutate its input")
	# capacity
	var full:=S.fresh()
	for i in S.MAX_PLAYERS:
		full["plaques"]["p%d"%i]={"year":1,"day":31,"teacher":S.teacher_for_year(1)["id"],"clue":0,"carved":false,"stain":"","hung":false}
	expect(S.valid(full),"full record valid")
	var over:=act(full,"newcomer","carve",dir,main_noon)
	expect(not bool(over.ok) and over.message==S.BAD_RECORD and over.record==full,"new player refused at capacity")
	expect(bool(act(full,"p7","carve",String(S.clue(1,0)["grain"]),main_noon).ok),"existing player still works at capacity")

func _incorrect_and_flow(main_noon:float,evening:float)->void:
	var rec:=S.fresh()
	var good:=good_dir(rec,A,main_noon)
	var clue:=S.clue(1,S.clue_index(1,0))
	# order: stamp and hang before carving
	var s0:=act(rec,A,"stamp","free",main_noon)
	expect(not bool(s0.ok) and s0.message==S.NEED_CARVE and s0.record==rec,"stamp before carve")
	var h0:=act(rec,A,"hang","",evening)
	expect(not bool(h0.ok) and h0.message==S.NEED_CARVE and h0.record==rec,"hang before carve")
	# wrong directions: friendly hint, no change, unlimited retries, no timer
	var wrong_dirs:Array=[]
	for d in S.DIRS:
		if d!=good:wrong_dirs.append(d)
	var cur:=rec
	for i in 12:
		var w:String=wrong_dirs[i%wrong_dirs.size()]
		var r:=act(cur,A,"carve",w,main_noon+float(i)*30.0)
		expect(not bool(r.ok) and r.record==rec and String(r.message).contains(String(clue["text"])) and r.consume=="" and r.give=={},"wrong direction retry %d"%i)
	var ok1:=act(cur,A,"carve",good,main_noon)
	expect(bool(ok1.ok) and ok1.record["plaques"][A]["carved"]==true and ok1.record["plaques"][A]["teacher"]==S.teacher_for_year(1)["id"],"right direction after retries")
	var again:=act(ok1.record,A,"carve",good,main_noon)
	expect(not bool(again.ok) and again.message==S.ALREADY_CARVED and again.record==ok1.record,"carve twice refused")
	var h1:=act(ok1.record,A,"hang","",evening)
	expect(not bool(h1.ok) and h1.message==S.NEED_STAMP and h1.record==ok1.record,"hang before stamp")
	var st:=act(ok1.record,A,"stamp","free",main_noon)
	expect(bool(st.ok) and st.consume=="" and st.give=={} and st.record["plaques"][A]["stain"]=="natural","free stamp")
	var st2:=act(st.record,A,"stamp","wood",main_noon)
	expect(not bool(st2.ok) and st2.message==S.ALREADY_STAMPED and st2.consume=="" and st2.record==st.record,"stamp twice refused, nothing to consume")
	# slow pacing: hang before the evening gallery is a friendly no, state kept
	var early:=act(st.record,A,"hang","",at(31,1019.0))
	expect(not bool(early.ok) and early.message==S.NO_GALLERY and early.record==st.record and early.give=={},"hang waits for 17:00")
	var hung: Dictionary = act(st.record,A,"hang","",evening)
	expect(bool(hung.ok) and hung.record["plaques"][A]["hung"]==true and hung.record["made"][A]==1,"hang at 17:00")
	expect(hung.give=={"item":S.REWARD,"count":1} and str(hung.message).contains(S.REWARD_NAME),"first hang gives the reward")

func _stains(main_noon:float,late_evening:float)->void:
	var seen:={}
	for arg in S.STAIN_ARGS:
		var who := "stain-" + str(arg)
		var r:=make(S.fresh(),who,main_noon,arg,late_evening)
		var stain:String=r.record["plaques"][who]["stain"]
		seen[stain]=true
		expect(r.consume==("" if arg=="free" else arg) and S.STAIN_NAMES.has(stain),"consume metadata for "+arg)
	expect(seen.size()==3,"three distinct stains")
	var carved:Dictionary=act(S.fresh(),A,"carve",good_dir(S.fresh(),A,main_noon),main_noon).record
	var wood:=act(carved,A,"stamp","wood",main_noon)
	var plank:=act(carved,A,"stamp","plank",main_noon)
	expect(wood.consume=="wood" and plank.consume=="plank" and wood.record!=plank.record and wood.record!=carved,"paid stamp returns exactly one consume id")
	expect(S.EXTRAS.has(wood.consume) and S.EXTRAS.has(plank.consume) and not wood.record.has("inventory") and not wood.record.has("consume"),"no inventory writes in the record")
	# free path never needs materials: solo player finishes with consume ""
	var solo:=make(S.fresh(),A,main_noon,"free",late_evening)
	expect(solo.consume=="" and solo.give["item"]==S.REWARD,"solo free workshop wood")

func _two_players(main_noon:float,late_evening:float)->void:
	var a: Dictionary = make(S.fresh(),A,main_noon,"free",late_evening)
	var b:=make(a.record,B,main_noon,"wood",late_evening)
	expect(b.give=={"item":S.REWARD,"count":1},"second player has own reward")
	var rec:Dictionary=b.record
	expect(rec["plaques"].size()==2 and rec["plaques"][A]["stain"]=="natural" and rec["plaques"][B]["stain"]=="scrap_brown","each keeps own plaque")
	expect(rec["made"][A]==1 and rec["made"][B]==1,"each counted once")
	var pv:=S.public_view(rec,late_evening)
	expect(pv.hung_count==2 and pv.gallery.size()==2 and pv.show and pv.gallery_open,"two samples on the shelf")
	expect(not str(pv).contains(A) and not str(pv).contains(B),"public view has no token")
	for sample in pv.gallery:expect(str(sample["line"])!="" and sample["stain_name"]!="" and not sample.has("token"),"anonymous sample")
	# interleaved: B cannot hang A's plaque or touch it; a bystander has nothing to hang
	var mid:Dictionary=act(S.fresh(),A,"carve",good_dir(S.fresh(),A,main_noon),main_noon).record
	var bs:=act(mid,B,"stamp","free",main_noon)
	expect(not bool(bs.ok) and bs.message==S.NEED_CARVE and bs.record==mid,"B cannot stamp A's carving")
	var bc:=act(mid,B,"carve",good_dir(mid,B,main_noon),main_noon)
	expect(bool(bc.ok) and bc.record["plaques"][A]==mid["plaques"][A] and bc.record["plaques"].size()==2,"B's carve leaves A's plaque alone")
	var none:=act(rec,C,"hang","",late_evening)
	expect(not bool(none.ok) and none.message==S.NEED_CARVE and none.give=={} and none.record==rec,"bystander cannot hang")
	var empty_view:=S.view(rec,C,late_evening)
	expect(not empty_view.hung and empty_view.made==0 and empty_view.history.is_empty() and not empty_view.reward_claimed,"stranger own view")

func _repeat_and_catchup(main_noon:float,late_evening:float,catch_noon:float)->void:
	var first:=make(S.fresh(),A,main_noon,"free",late_evening)
	var rec:Dictionary=first.record
	var dir:=good_dir(rec,A,main_noon)
	for verb in ["carve","stamp","hang"]:
		var arg:String=dir if verb=="carve" else ("free" if verb=="stamp" else "")
		var r:=act(rec,A,verb,arg,late_evening)
		expect(not bool(r.ok) and r.message==S.SAME_DAY and r.record==rec and r.give=={} and r.consume=="","same-day %s rejects"%verb)
	var next:=act(rec,A,"carve",dir,catch_noon)
	expect(not bool(next.ok) and next.message==S.YEAR_DONE and next.record==rec,"catch-up day: this year's plaque is done")
	var nh:=act(rec,A,"hang","",catch_noon)
	expect(not bool(nh.ok) and nh.give=={} and nh.record==rec,"no second reward")
	# missed the evening: carve and stamp on the main day, hang during the catch-up window
	var carve:=act(S.fresh(),B,"carve",good_dir(S.fresh(),B,main_noon),main_noon)
	var stamp:=act(carve.record,B,"stamp","plank",main_noon)
	var cu:=act(stamp.record,B,"hang","",at(33,601.0))
	expect(bool(cu.ok) and cu.record["plaques"][B]["day"]==33 and cu.give["item"]==S.REWARD,"hang during catch-up window")
	# and a newcomer can do everything on the catch-up day alone, without any gallery wait
	var solo:=make(S.fresh(),C,catch_noon,"free",catch_noon)
	expect(bool(solo.ok) and solo.give["item"]==S.REWARD and S.valid(solo.record),"solo catch-up")
	var cv:=S.view(stamp.record,B,catch_noon)
	expect(cv.can_hang and not cv.can_carve and not cv.can_stamp,"catch-up view allows hanging")
	# the catch-up day is not an extra try: B hung on the 33rd, same day repeats say so
	expect(act(cu.record,B,"carve",good_dir(cu.record,B,catch_noon),catch_noon).message==S.SAME_DAY,"catch-up same-day repeat")

func _years_and_history()->void:
	var rec:=S.fresh()
	var gives:=0
	var teachers:={}
	for year in range(1,13):
		var t:=at(31,1100.0,year)
		var r:=make(rec,A,t,"free",t)
		rec=r.record
		if r.give.has("item"):gives+=1
		teachers[rec["plaques"][A]["teacher"]]=true
		expect(rec["plaques"][A]["year"]==year and rec["made"][A]==year and S.valid(rec),"year %d plaque"%year)
		expect(rec["history"].get(A,[]).size()<=S.MAX_HISTORY,"history bounded at year %d"%year)
	expect(gives==1,"reward only the first time in a lifetime")
	expect(teachers.size()==2,"both teachers appeared")
	expect(rec["history"][A].size()==S.MAX_HISTORY and rec["made"][A]==12,"history capped, lifetime count kept")
	var years:Array=[]
	for card in rec["history"][A]:years.append(int(card["year"]))
	expect(years==[11,10,9,8,7,6,5,4],"history newest first, oldest dropped")
	var vw:=S.view(rec,A,at(31,1100.0,12))
	expect(vw.history.size()==S.MAX_HISTORY+1 and vw.history[0]["year"]==12 and vw.history[1]["year"]==11 and vw.reward_claimed,"own view history includes current")
	expect(vw.history[0]["teacher_name"]!=vw.history[1]["teacher_name"],"history shows alternating teachers")
	# an unhung old plaque is dropped, not archived
	var half:=act(S.fresh(),B,"carve",good_dir(S.fresh(),B,at(31,700.0)),at(31,700.0))
	var y2:=at(31,700.0,2)
	var restart:=act(half.record,B,"carve",good_dir(half.record,B,y2),y2)
	expect(bool(restart.ok) and not restart.record["history"].has(B) and restart.record["plaques"][B]["year"]==2,"unhung plaque is not kept")
	# last year's finished plaque shows in the view of the new year before any action
	var next_view:=S.view(rec,A,at(31,700.0,13))
	expect(next_view.history.size()==S.MAX_HISTORY+1 and next_view.can_carve and not next_view.hung,"new year starts fresh but keeps the shelf at home")

func _banks_matrix()->void:
	var seen:={}
	for year in [2,3]:
		for made in [1,2,3]:
			var t:=at(31,700.0,year)
			var rec:=craft(year-1,made)
			var idx:=S.clue_index(year,made)
			var good:String=S.clue(year,idx)["grain"]
			seen["%d:%d"%[year,idx]]=true
			var v:=S.view(rec,A,t)
			expect(v.clue["index"]==idx and v.clue["grain"]==good and v.teacher==S.teacher_for_year(year)["id"],"view shows the clue %d/%d"%[year,made])
			for d in S.DIRS:
				var r:=act(rec,A,"carve",d,t)
				expect(bool(r.ok)==(d==good),"direction %s for year %d clue %d"%[d,year,idx])
				if bool(r.ok):
					expect(r.record["plaques"][A]["clue"]==idx and r.record["history"][A].size()==1 and r.record["made"][A]==made,"carve archives the old plaque")
				else:
					expect(r.record==rec and String(r.message).contains(String(S.clue(year,idx)["text"])),"wrong direction keeps record")
	expect(seen.size()==6,"every clue slot of both teachers was exercised")
	# a clue chosen for a plaque stays with that plaque across days
	var start:=craft(1,1)
	var carved:Dictionary=act(start,A,"carve",String(S.clue(2,S.clue_index(2,1))["grain"]),at(31,700.0,2)).record
	var later:=S.view(carved,A,at(33,700.0,2))
	expect(later.clue["index"]==carved["plaques"][A]["clue"],"clue fixed per plaque across days")

func _persistence(main_noon:float)->void:
	var a:Dictionary=make(S.fresh(),A,at(31,700.0),"free",at(31,1100.0)).record
	var rec:Dictionary=make(a,A,at(31,700.0,2),"wood",at(31,1100.0,2)).record
	rec=make(rec,B,at(31,700.0,2),"plank",at(31,1100.0,2)).record
	var text:=JSON.stringify(rec)
	var parsed:Variant=JSON.parse_string(text)
	expect(parsed is Dictionary and S.valid(parsed) and S.valid(rec),"JSON round trip is valid")
	var year_two:=at(33,700.0,2)
	var norm:=S.normalize(parsed)
	expect(norm==rec and typeof(norm["plaques"][A]["year"])==TYPE_INT and typeof(norm["made"][A])==TYPE_INT and typeof(norm["history"][A][0]["clue"])==TYPE_INT,"normalize restores ints")
	var after:=act(parsed,C,"carve",good_dir(norm,C,year_two),year_two)
	expect(bool(after.ok) and typeof(after.record["plaques"][A]["day"])==TYPE_INT and S.valid(after.record),"apply on a float-loaded record returns ints")
	expect(S.view(parsed,A,year_two).history.size()==2,"view reads a float-loaded record")
	var again:Variant=JSON.parse_string(JSON.stringify(after.record))
	expect(S.valid(again) and S.normalize(again)==after.record,"second persistence round")
	var bad_cases:Dictionary={}
	var m:=rec.duplicate(true)
	m["made"][A]=1
	bad_cases["made below hung count"]=m
	m=rec.duplicate(true)
	m["history"][A][0]["year"]=2
	bad_cases["history not older than plaque"]=m
	m=rec.duplicate(true)
	m["history"][A][0]["hung"]=false
	bad_cases["history entry not hung"]=m
	m=rec.duplicate(true)
	m["plaques"][A]["stain"]="neon"
	bad_cases["unknown stain"]=m
	m=rec.duplicate(true)
	m["plaques"][B]["stain"]=""
	bad_cases["hung without stain"]=m
	m=rec.duplicate(true)
	m["plaques"][B]["carved"]=false
	bad_cases["stain without carving"]=m
	m=rec.duplicate(true)
	m["plaques"][A]["teacher"]="nobody"
	bad_cases["wrong teacher"]=m
	m=rec.duplicate(true)
	m["plaques"][A]["teacher"]=S.teacher_for_year(1)["id"]
	bad_cases["teacher not for that year"]=m
	m=rec.duplicate(true)
	m["plaques"][A]["clue"]=S.BANK_SIZE
	bad_cases["clue out of range"]=m
	m=rec.duplicate(true)
	m["plaques"][A]["day"]=NAN
	bad_cases["nan day"]=m
	m=rec.duplicate(true)
	m["plaques"][A]["year"]=1.5
	bad_cases["fractional year"]=m
	m=rec.duplicate(true)
	m["plaques"][A]["extra"]=1
	bad_cases["extra plaque key"]=m
	m=rec.duplicate(true)
	m["made"]["ghost"]=1
	bad_cases["made without plaque"]=m
	m=rec.duplicate(true)
	m["history"]["ghost"]=[]
	bad_cases["history without plaque"]=m
	m=rec.duplicate(true)
	m["made"][A]=S.MAX_MADE+1
	bad_cases["made too large"]=m
	m=rec.duplicate(true)
	var cards:Array=[]
	for i in S.MAX_HISTORY+1:cards.append(m["history"][A][0].duplicate(true))
	m["history"][A]=cards
	bad_cases["history too long"]=m
	for label in bad_cases:
		expect(not S.valid(bad_cases[label]),"invalid: "+String(label))
		var r:=act(bad_cases[label],C,"carve",good_dir(S.fresh(),C,main_noon),main_noon)
		expect(not bool(r.ok) and r.message==S.BAD_RECORD and r.consume=="" and r.give=={},"refused: "+String(label))
	expect(S.valid(rec.duplicate(true)),"control record still valid")

func _views(main_noon:float,evening:float,late_evening:float)->void:
	var inv:=S.view(S.fresh(),A,at(30,700.0))
	expect(inv.phase=="invite" and not inv.can_carve and not inv.can_stamp and not inv.can_hang,"invite day view: no actions")
	var v0:=S.view(S.fresh(),A,main_noon)
	expect(v0.phase=="open" and v0.can_carve and not v0.can_stamp and not v0.can_hang and v0.clue.text!="" and v0.choices==S.DIRS,"open view")
	expect(v0[S.VIEW_KEY].can_carve and v0.extras==S.EXTRAS and v0.stain_args==S.STAIN_ARGS and v0.title==S.TITLE,"own view keys")
	var carved:Dictionary=act(S.fresh(),A,"carve",good_dir(S.fresh(),A,main_noon),main_noon).record
	var v1:=S.view(carved,A,main_noon)
	expect(v1.carved and not v1.can_carve and v1.can_stamp and not v1.can_hang,"carved view")
	var stamped:Dictionary=act(carved,A,"stamp","plank",main_noon).record
	var v2:=S.view(stamped,A,main_noon)
	expect(v2.stain=="board_ink" and v2.stain_name!="" and not v2.can_stamp and not v2.can_hang,"stamped view waits for the gallery")
	var v3:=S.view(stamped,A,evening)
	expect(v3.can_hang and v3.show and v3.line==S.guide_line("show",1),"evening view can hang")
	var hung:Dictionary=act(stamped,A,"hang","",late_evening).record
	var v4:=S.view(hung,A,late_evening)
	expect(v4.hung and v4.hung_today and not v4.can_hang and not v4.can_carve and v4.reward_claimed and v4.made==1,"hung view")
	expect(S.view(hung,A,at(33,700.0)).hung_today==false and S.view(hung,A,at(33,700.0)).hung,"next day: hung, not today")
	var closed:=S.view(stamped,A,at(32,700.0))
	expect(not closed.can_carve and not closed.can_stamp and not closed.can_hang and closed.phase=="closed","closed view")
	expect(S.view(hung,"",late_evening).made==0 and S.view(hung,"",late_evening).history.is_empty(),"bad token view is empty")
	expect(S.public_view({"year":"x"},main_noon).year==1 and S.public_view(null,main_noon).hung_count==0,"public view survives junk")
	expect(S.view(S.fresh(),A,main_noon).get("gallery")==[] and S.public_view(hung,main_noon).gallery.size()==1,"gallery lists this year's hung samples")
	expect(S.public_view(hung,at(31,700.0,2)).gallery.is_empty(),"new year's shelf starts empty")
	# many samples: the shelf shows a bounded number but the count is true
	var crowd:=S.fresh()
	for i in 15:
		var who:="c%d"%i
		crowd["plaques"][who]={"year":1,"day":31,"teacher":S.teacher_for_year(1)["id"],"clue":0,"carved":true,"stain":"natural","hung":true}
		crowd["made"][who]=1
	var cp:=S.public_view(crowd,late_evening)
	expect(S.valid(crowd) and cp.hung_count==15 and cp.gallery.size()==S.GALLERY_LIMIT,"shelf is bounded, count is exact")
