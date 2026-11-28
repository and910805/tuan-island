extends SceneTree
## 府城七夕祝福小街純規則測試（不依賴 transit/regions/world；時間以 now 傳入）。
const S=preload("res://scripts/fucheng_qixi_day.gd")
const STAR=preload("res://scripts/wangan_star_night.gd")
const LIGHTHOUSE=preload("res://scripts/wangan_lighthouse.gd")
const DRIFT=preload("res://scripts/wangan_drift_post.gd")
const OYSTER=preload("res://scripts/dongshi_oyster_day.gd")
const MAGONG=preload("res://scripts/magong_fireworks.gd")
const KITE=preload("res://scripts/nanliao_kite_day.gd")
const LUKANG=preload("res://scripts/lukang_egg_day.gd")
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

func at(day:int,minute:float,year:int=1)->float:
	return float((year-1)*56+day)*DAY+minute

func act(rec:Variant,who:String,verb:String,arg:String,now:float)->Dictionary:
	return S.apply(rec,who,now,verb,arg)

func _init()->void:
	_contract()
	_calendar()
	_protagonists()
	_refusals()
	_request_safety()
	_pick_rules()
	_watch_rules()
	_reward_once()
	_years_and_archive()
	_persistence()
	_views()
	print("FUCHENG_QIXI_RULES checks=%d failures=%d exit=%d"%[checks,failures,1 if failures>0 or checks==0 else 0])
	quit(1 if failures>0 or checks==0 else 0)

func _contract()->void:
	expect(S.KEY=="fucheng_qixi_day" and S.ACTION==S.KEY and S.REGION=="fucheng","keys")
	expect(S.VIEW_KEY=="own_fucheng_qixi_day" and S.PUBLIC_KEY=="fucheng_qixi_day_public","view keys")
	expect(S.TITLE=="府城七夕祝福小街" and S.REWARD=="fucheng_qixi_blessing" and S.REWARD_NAME!="","names")
	expect(S.VERBS==["paper","tea","watch"] and S.SITES_BY_VERB.size()==3,"verbs")
	for verb in S.VERBS:expect(S.SITE_LABELS.has(S.SITES_BY_VERB[verb]),"site label "+verb)
	expect(S.SITE_LABELS.has("guide") and S.SITE_LABELS.size()==4,"guide, paper, tea, stage sites")
	expect(S.valid(S.fresh()) and S.fresh()=={"cards":{},"history":{},"kept":{}},"fresh record")
	expect(S.EVIDENCE.url.begins_with("https://publications.culture.tainan.gov.tw/") and S.EVIDENCE.use=="journal_context_only","evidence source is context only")

func _calendar()->void:
	# stable dates: any change here is a deliberate save/calendar migration
	expect(S.INVITE_DAY==26 and S.MAIN_DAY==27 and S.CATCHUP_DAY==28 and S.YEAR_DAYS==56,"stable dates")
	expect(S.MAIN_DAY>=14 and S.MAIN_DAY<=27,"primary date is in summer")
	expect(S.SCENE_MINUTE==1050 and S.SCENE_END>S.SCENE_MINUTE and S.OPEN_MINUTE<S.SCENE_MINUTE,"scene is 17:30 or later")
	# free of every other summer formal day, and the existing Wangan Qixi night and its replays stay untouched
	expect(STAR.OPEN_FIRST==20 and STAR.OPEN_LAST==20 and STAR.REPLAY_FIRST==21 and STAR.REPLAY_LAST==22,"wangan qixi night unchanged")
	var spans:={"star":[STAR.OPEN_FIRST,STAR.REPLAY_LAST],"lighthouse":[LIGHTHOUSE.OPEN_FIRST,LIGHTHOUSE.OPEN_LAST],
		"drift":[DRIFT.OPEN_FIRST,DRIFT.OPEN_LAST],"oyster":[OYSTER.OPEN_FIRST,OYSTER.OPEN_LAST],
		"magong":[MAGONG.OPEN_FIRST,MAGONG.OPEN_LAST],"kite":[KITE.OPEN_DAY,KITE.OPEN_DAY],"lukang":[LUKANG.MAIN_DAY,LUKANG.MAIN_DAY]}
	for id in spans:
		var span:Array=spans[id]
		expect(S.MAIN_DAY<int(span[0]) or S.MAIN_DAY>int(span[1]),"main day free of %s"%id)
		expect(S.CATCHUP_DAY<int(span[0]) or S.CATCHUP_DAY>int(span[1]),"catch-up free of %s"%id)
	expect(S.calendar(0.0)=={"year":1,"phase":"upcoming"} and S.calendar(at(25,1000.0))["phase"]=="upcoming","upcoming")
	expect(S.calendar(at(26,0.0))["phase"]=="invite" and S.calendar(at(27,899.0))["phase"]=="invite","invite until open")
	expect(S.calendar(at(27,900.0))["phase"]=="open" and S.calendar(at(27,1289.0))["phase"]=="open","open window")
	expect(S.calendar(at(27,1290.0))["phase"]=="closed","closed 21:30")
	expect(S.calendar(at(28,599.0))["phase"]=="closed" and S.calendar(at(28,600.0))["phase"]=="catchup","catch-up opens 10:00")
	expect(S.calendar(at(28,1019.0))["phase"]=="catchup" and S.calendar(at(28,1020.0))["phase"]=="closed","catch-up closes 17:00")
	expect(S.calendar(at(29,700.0))["phase"]=="closed","one catch-up only")
	expect(S.calendar(at(27,1000.0,2))=={"year":2,"phase":"open"},"calendar repeats next year")
	expect(S.calendar(-1.0)["year"]==1 and S.calendar("x")["phase"]=="upcoming" and S.calendar(NAN)["phase"]=="upcoming","bad time")
	var pv:=S.public_view({},at(27,1049.0))
	expect(not pv.show and S.public_view({},at(27,1050.0)).show and S.public_view({},at(27,1109.0)).show and not S.public_view({},at(27,1110.0)).show,"scene 17:30-18:30")
	expect(not S.public_view({},at(28,700.0)).show,"no scene on catch-up")
	for ph in ["upcoming","invite","open","show","catchup","closed"]:expect(S.guide_line(ph,1)!="" and S.guide_line(ph,2)!="","guide "+ph)

func _protagonists()->void:
	var p1:=S.protagonist_for_year(1)
	var p2:=S.protagonist_for_year(2)
	expect(p1.id!=p2.id and p1.name!=p2.name and p1.aspiration!=p2.aspiration,"two distinct protagonists and aspirations")
	expect(S.protagonist_for_year(3).id==p1.id and S.protagonist_for_year(4).id==p2.id and S.protagonist_for_year(0).id==p2.id,"rotation")
	for p in S.PROTAGONISTS:
		var ep:Array=S.EPISODES[p.id]
		expect(ep.size()==3 and ep[0].beat=="portrait" and ep[1].beat=="tea_table" and ep[2].beat=="blessing","3 beats "+p.id)
		for beat in ep:expect(str(beat.text)!="" and str(beat.text).length()<=40,"short readable line "+p.id)
		expect((S.FOLLOWUPS[p.id] as Array).size()>=2,"follow-up lines "+p.id)
	expect(S.episode(1)!=S.episode(2) and S.episode(1)==S.episode(3),"episode rotates with year")
	expect(not bool(S.follow_up(1).has) and not bool(S.follow_up(0).has),"year 1 has no previous protagonist")
	for y in range(2,12):
		var f:=S.follow_up(y)
		expect(bool(f.has) and f["from"]==S.protagonist_for_year(y-1).id and f.name==S.protagonist_for_year(y-1).name and str(f.text)!="","follow-up from previous protagonist year %d"%y)
		expect(f["from"]!=S.protagonist_for_year(y).id,"follow-up is not the current protagonist %d"%y)
	expect(S.follow_up(2).text!=S.follow_up(4).text,"follow-up varies on the same protagonist")
	# every return, even a visitor with no card and no action, hears it; no competition involved
	for y in [2,3,6]:
		var v:=S.view(S.fresh(),"nobody",at(27,1000.0,y))
		expect(v.follow_up==S.follow_up(y) and v.follow_up.has,"visitor hears follow-up year %d"%y)
		expect(S.view(S.fresh(),A,at(28,700.0,y)).follow_up.has,"catch-up day also carries follow-up %d"%y)
	# no ceremony claims or disputed-origin assertions in any story text
	var all:=""
	for k in S.EPISODES:all+=str(S.EPISODES[k])
	for k in S.FOLLOWUPS:all+=str(S.FOLLOWUPS[k])
	for ph in ["upcoming","invite","open","show","catchup","closed"]:all+=S.guide_line(ph,1)+S.guide_line(ph,2)
	for word in ["起源","由來","傳說","據說","文化局","成年禮"]:expect(not all.contains(word),"no origin claim: "+word)

func _refusals()->void:
	var rec:=S.fresh()
	for t in [0.0,at(26,1000.0),at(27,899.0),at(27,1290.0),at(28,500.0),at(28,1020.0),at(29,700.0)]:
		for verb in S.VERBS:
			var r:=act(rec,A,verb,"jade" if verb=="paper" else "",t)
			expect(not bool(r.ok) and r.message==S.NOT_OPEN and r.record==rec and r.consume=="" and r.give=={},"closed refuses %s at %s"%[verb,t])
	expect(bool(act(rec,A,"paper","jade",at(27,1000.0)).ok) and bool(act(rec,A,"tea","",at(28,700.0)).ok),"open and catch-up accept")

func _request_safety()->void:
	var rec:=S.fresh()
	var noon:=at(27,1000.0)
	expect(act(rec,A,"dance","",noon).message==S.BAD_VERB,"bad verb")
	for who in ["","  x"," x","x ","a\nb","a\tb","x".repeat(S.MAX_ACTOR_LEN+1)]:
		var r:=act(rec,who,"tea","",noon)
		expect(not bool(r.ok) and r.message==S.BAD_TOKEN and r.record==rec and r.give=={},"bad token %s"%who.json_escape())
	expect(bool(act(rec,"x".repeat(S.MAX_ACTOR_LEN),"tea","",noon).ok),"max length token ok")
	for arg in ["","nope","JADE","jade ","red","0","jade:gold"]:
		var r:=act(rec,A,"paper",arg,noon)
		expect(not bool(r.ok) and r.message==S.BAD_COLOR and r.record==rec and r.give=={},"bad color '%s'"%arg)
	for arg in ["jade","x"," "]:
		expect(act(rec,A,"tea",arg,noon).message==S.BAD_ARG and act(rec,A,"watch",arg,at(27,1060.0)).message==S.BAD_ARG,"no arg for tea/watch '%s'"%arg)
	for junk in [null,1,"x",[],{},{"cards":{}},{"cards":{},"history":{},"kept":{},"x":1},{"cards":[],"history":{},"kept":{}},{"cards":{"":{}},"history":{},"kept":{}}]:
		expect(not S.valid(junk),"junk invalid %s"%str(junk))
		var r:=act(junk,A,"tea","",noon)
		expect(not bool(r.ok) and r.message==S.BAD_RECORD and r.consume=="" and r.give=={},"junk refused %s"%str(junk))
	var future:=_mk(A,5,"tea","",true)
	var fr:=act(future,A,"tea","",noon)
	expect(S.valid(future) and not S.within_clock(future,noon) and S.within_clock(future,at(27,1000.0,6)),"within_clock")
	expect(not bool(fr.ok) and fr.message==S.FUTURE and fr.record==future,"future record refused")
	expect(S.public_view(future,noon).papers==0 and S.view(future,A,noon).trail.is_empty(),"views ignore future record")
	var snap:=future.duplicate(true)
	act(future,B,"tea","",at(27,1000.0,6))
	expect(future==snap,"apply does not mutate its input")
	var full:=S.fresh()
	for i in S.MAX_PLAYERS:full["cards"]["p%d"%i]={"year":1,"day":27,"pick":"","color":"","watched":false}
	expect(S.valid(full),"full record valid")
	var over:=act(full,"newcomer","tea","",noon)
	expect(not bool(over.ok) and over.message==S.BAD_RECORD and over.record==full,"new player refused at capacity")
	expect(bool(act(full,"p7","tea","",noon).ok),"existing player still works at capacity")

## 指定一位玩家在第 year 年已選 pick 的紀錄；kept 表示已領過紀念品。
func _mk(who:String,year:int,pick:String,color:String,kept:bool,watched:bool=false)->Dictionary:
	var rec:=S.fresh()
	rec["cards"][who]={"year":year,"day":27,"pick":pick,"color":color,"watched":watched}
	if kept:rec["kept"][who]=year
	return rec

func _pick_rules()->void:
	var t:=at(27,1000.0)
	var p:=act(S.fresh(),A,"paper","gold",t)
	expect(bool(p.ok) and p.consume=="" and p.record.cards[A].pick=="paper" and p.record.cards[A].color=="gold","free paper, chosen color")
	var seen:={}
	for c in S.COLORS:
		var r:=act(S.fresh(),A,"paper",c,t)
		expect(bool(r.ok) and r.consume=="" and r.record.cards[A].color==c and str(r.message).contains(S.COLOR_NAMES[c]),"color "+c)
		seen[c]=true
	expect(seen.size()==S.COLORS.size(),"every color usable")
	var tea:=act(S.fresh(),A,"tea","",t)
	expect(bool(tea.ok) and tea.consume=="" and tea.record.cards[A].pick=="tea" and tea.record.cards[A].color=="","free tea")
	# either/or: one pick a year, no switching, no second reward
	for second in [["paper","jade"],["tea",""],["paper","gold"]]:
		for first in [p,tea]:
			var r:=act(first.record,A,second[0],second[1],t)
			expect(not bool(r.ok) and r.message==S.ALREADY_PICKED and r.record==first.record and r.give=={},"either/or %s after %s"%[second[0],first.record.cards[A].pick])
	# before the finale only: from 17:30 the main-day pick is closed, catch-up is not
	var before:=act(S.fresh(),A,"tea","",at(27,1049.0))
	var late:=act(S.fresh(),A,"tea","",at(27,1050.0))
	expect(bool(before.ok) and not bool(late.ok) and late.message==S.PICK_CLOSED and late.record==S.fresh(),"pick closes at 17:30")
	expect(not bool(act(S.fresh(),A,"paper","jade",at(27,1200.0)).ok) and act(S.fresh(),A,"paper","jade",at(27,1200.0)).message==S.PICK_CLOSED,"pick closed after scene too")
	expect(bool(act(S.fresh(),A,"paper","jade",at(28,1000.0)).ok),"catch-up picks any time in window")
	# the bad color is judged before the clock, same record, no state change
	expect(act(S.fresh(),A,"paper","x",at(27,1200.0)).message==S.BAD_COLOR,"bad color reported first")
	# two players do not interfere
	var b:=act(p.record,B,"tea","",t)
	expect(bool(b.ok) and b.record.cards[A]==p.record.cards[A] and b.give=={"item":S.REWARD,"count":1},"B own pick and reward")

func _watch_rules()->void:
	var rec:=S.fresh()
	var early:=act(rec,A,"watch","",at(27,1049.0))
	expect(not bool(early.ok) and early.message==S.NO_SCENE and early.record==rec,"scene waits for 17:30")
	var w:=act(rec,A,"watch","",at(27,1050.0))
	expect(bool(w.ok) and w.give=={} and w.consume=="" and w.record.cards[A].watched and w.record.cards[A].pick=="" and not w.record.kept.has(A),"no-prep visitor watches, no reward")
	var again:=act(w.record,A,"watch","",at(27,1100.0))
	expect(not bool(again.ok) and again.message==S.ALREADY_WATCHED and again.record==w.record,"watch once")
	var over:=act(rec,A,"watch","",at(27,1110.0))
	expect(not bool(over.ok) and over.message==S.SCENE_OVER and over.record==rec,"scene over at 18:30")
	var cu:=act(rec,A,"watch","",at(28,800.0))
	expect(not bool(cu.ok) and cu.message==S.NO_SCENE_CATCHUP and cu.record==rec,"no scene on catch-up")
	# watching does not block a pick before the finale, and a pick does not block watching
	var tea:=act(rec,A,"tea","",at(27,1000.0))
	var both:=act(tea.record,A,"watch","",at(27,1060.0))
	expect(bool(both.ok) and both.record.cards[A].pick=="tea" and both.record.cards[A].watched and both.give=={},"pick then watch")
	var late:=act(w.record,A,"tea","",at(27,1100.0))
	expect(not bool(late.ok) and late.message==S.PICK_CLOSED and late.record==w.record,"watching first forecloses the pick")

func _reward_once()->void:
	var t:=at(27,1000.0)
	var first:=act(S.fresh(),A,"paper","jade",t)
	expect(first.give=={"item":S.REWARD,"count":1} and str(first.message).contains(S.REWARD_NAME) and first.record.kept[A]==1,"first pick gives keepsake")
	var rec:Dictionary=first.record
	for verb in [["paper","gold"],["tea",""]]:
		var r:=act(rec,A,verb[0],verb[1],t)
		expect(not bool(r.ok) and r.give=={},"no double issuance same year %s"%verb[0])
	var makeup:=act(rec,A,"tea","",at(28,700.0))
	expect(not bool(makeup.ok) and makeup.give=={} and makeup.record==rec,"catch-up same year cannot re-issue")
	# transactional: the host that fails to give discards the record and tries again with the old one
	var retry:=act(S.fresh(),A,"paper","jade",t)
	expect(retry.give==first.give and retry.record==first.record,"identical retry from the uncommitted record")
	# next year and later: still no new keepsake
	var y2:=at(27,1000.0,2)
	var next:=act(rec,A,"tea","",y2)
	expect(bool(next.ok) and next.give=={} and next.record.kept[A]==1 and not str(next.message).contains(S.REWARD_NAME),"later years keep the one keepsake")
	var y3:=act(next.record,A,"paper","indigo",at(27,1000.0,3))
	expect(bool(y3.ok) and y3.give=={} and y3.record.kept[A]==1,"third year no keepsake")
	# another player is independent; a watcher-only year then first pick later still earns exactly one
	var viewer:=act(S.fresh(),C,"watch","",at(27,1060.0))
	var next_year:=act(viewer.record,C,"tea","",at(27,1000.0,2))
	expect(bool(next_year.ok) and next_year.give.has("item") and next_year.record.kept[C]==2,"watcher-only first pick later earns one")
	expect(not bool(act(next_year.record,C,"paper","jade",at(28,700.0,2)).ok),"and not again")
	# a watcher who missed the pick can still take it on the catch-up day, exactly one keepsake
	var then:=act(viewer.record,C,"tea","",at(28,700.0))
	expect(bool(then.ok) and then.give.has("item") and then.record.cards[C].watched and then.record.cards[C].pick=="tea","catch-up pick after watching")
	expect(not bool(act(then.record,C,"paper","jade",at(28,800.0)).ok),"no second pick that catch-up")

func _years_and_archive()->void:
	var rec:=S.fresh()
	var gives:=0
	var who:={}
	for y in range(1,13):
		var r:=act(rec,A,"paper" if y%2==1 else "tea","jade" if y%2==1 else "",at(27,1000.0,y))
		expect(bool(r.ok),"year %d pick"%y)
		rec=r.record
		if r.give.has("item"):gives+=1
		who[S.protagonist_for_year(y).id]=true
		expect(rec.cards[A].year==y and S.valid(rec),"year %d card"%y)
		expect(rec.history.get(A,[]).size()<=S.MAX_HISTORY,"history bounded %d"%y)
	expect(gives==1 and who.size()==2,"one keepsake in 12 years, both protagonists")
	var years:Array=[]
	for c in rec.history[A]:years.append(int(c.year))
	expect(years==[11,10,9,8,7,6,5,4],"history newest first, oldest dropped")
	expect(S.valid(rec) and rec.kept[A]==1,"kept survives history trimming")
	expect(not rec.history[A].any(func(c):return int(c.year)==1),"the kept year itself was trimmed from history and the record is still valid")
	# an untouched old card is dropped, not archived
	var idle:=_mk(B,1,"","",false)
	var ni:=act(idle,B,"tea","",at(27,1000.0,2))
	expect(bool(ni.ok) and not ni.record.history.has(B) and ni.record.cards[B].year==2,"untouched card not archived")
	# a watcher-only card is archived
	var wr:=_mk(B,1,"","",false,true)
	var nw:=act(wr,B,"tea","",at(27,1000.0,2))
	expect(nw.record.history[B].size()==1 and nw.record.history[B][0].watched,"watched card archived")
	# next year starts a fresh card; catch-up of the new year is a new year's own
	var v:=S.view(rec,A,at(27,1000.0,13))
	expect(v.can_paper and v.can_tea and v.pick=="" and v.trail.size()==S.MAX_HISTORY+1 and v.follow_up.has,"next year opens fresh, trail kept")
	expect(S.view(rec,A,at(28,700.0,13)).can_tea,"next year catch-up opens too")

func _persistence()->void:
	var t:=at(27,1000.0)
	var rec:Dictionary=act(S.fresh(),A,"paper","gold",t).record
	rec=act(rec,A,"tea","",at(27,1000.0,2)).record
	rec=act(rec,B,"watch","",at(27,1060.0,2)).record
	var parsed:Variant=JSON.parse_string(JSON.stringify(rec))
	expect(parsed is Dictionary and S.valid(parsed) and S.valid(rec),"JSON round trip valid")
	var norm:=S.normalize(parsed)
	expect(norm==rec and typeof(norm.cards[A].year)==TYPE_INT and typeof(norm.kept[A])==TYPE_INT and typeof(norm.history[A][0].day)==TYPE_INT,"normalize restores ints")
	# offline parity: a float-loaded record and the native record produce identical results and views
	for step in [["tea",""],["paper","jade"],["watch",""]]:
		var n:=at(27,1060.0,2) if step[0]=="watch" else at(27,1000.0,2)
		var a:=act(parsed,C,step[0],step[1],n)
		var b:=act(rec,C,step[0],step[1],n)
		expect(a.ok==b.ok and a.message==b.message and a.record==b.record and a.give==b.give and a.consume==b.consume,"offline parity %s"%step[0])
	expect(S.view(parsed,A,at(28,700.0,2))==S.view(rec,A,at(28,700.0,2)) and S.public_view(parsed,t)==S.public_view(rec,t),"view parity")
	expect(S.journal(parsed,A)==S.journal(rec,A),"journal parity")
	var after:=act(parsed,C,"tea","",at(27,1000.0,2))
	var again:Variant=JSON.parse_string(JSON.stringify(after.record))
	expect(S.valid(again) and S.normalize(again)==after.record,"second round")
	var bad:Dictionary={}
	var m:=rec.duplicate(true)
	m.kept[A]=3
	bad["kept year with no card"]=m
	m=rec.duplicate(true)
	m.kept[A]=2
	m.cards[A].pick=""
	bad["kept without pick"]=m
	m=rec.duplicate(true)
	m.kept["ghost"]=1
	bad["kept without card"]=m
	m=rec.duplicate(true)
	m.history["ghost"]=[]
	bad["history without card"]=m
	m=rec.duplicate(true)
	m.history[A][0].year=2
	bad["history not older"]=m
	m=rec.duplicate(true)
	m.history[A][0].pick=""
	m.history[A][0].color=""
	bad["history idle card"]=m
	m=rec.duplicate(true)
	m.cards[A].pick="coffee"
	bad["unknown pick"]=m
	m=rec.duplicate(true)
	m.history[A][0].color="neon"
	bad["unknown color"]=m
	m=rec.duplicate(true)
	m.cards[A].color="gold"
	bad["color on tea"]=m
	m=rec.duplicate(true)
	m.cards[A].day=NAN
	bad["nan day"]=m
	m=rec.duplicate(true)
	m.cards[A].year=1.5
	bad["fractional year"]=m
	m=rec.duplicate(true)
	m.cards[A].day=56
	bad["day out of range"]=m
	m=rec.duplicate(true)
	m.cards[A].extra=1
	bad["extra key"]=m
	m=rec.duplicate(true)
	m.cards[A].watched=1
	bad["watched not bool"]=m
	m=rec.duplicate(true)
	var old:Array=[]
	for i in S.MAX_HISTORY+1:old.append(m.history[A][0].duplicate(true))
	m.history[A]=old
	bad["history too long"]=m
	for label in bad:
		expect(not S.valid(bad[label]),"invalid: "+String(label))
		var r:=act(bad[label],C,"tea","",t)
		expect(not bool(r.ok) and r.message==S.BAD_RECORD and r.consume=="" and r.give=={},"refused: "+String(label))
	expect(S.valid(rec.duplicate(true)),"control still valid")

func _views()->void:
	var inv:=S.view(S.fresh(),A,at(26,700.0))
	expect(inv.phase=="invite" and not inv.can_paper and not inv.can_tea and not inv.can_watch,"invite view: no actions")
	var v0:=S.view(S.fresh(),A,at(27,1000.0))
	expect(v0.phase=="open" and v0.can_paper and v0.can_tea and not v0.can_watch and v0.episode.is_empty() and v0.colors==S.COLORS,"open view")
	expect(v0[S.VIEW_KEY].can_paper and v0.title==S.TITLE and v0.protagonist=="xiaotang","own view keys")
	var v1:=S.view(S.fresh(),A,at(27,1060.0))
	expect(v1.show and v1.can_watch and not v1.can_paper and not v1.can_tea and v1.episode.size()==3 and v1.line==S.guide_line("show",1),"scene view: watch only, episode lines")
	var picked:Dictionary=act(S.fresh(),A,"paper","indigo",at(27,1000.0)).record
	var v2:=S.view(picked,A,at(27,1000.0))
	expect(v2.pick=="paper" and v2.color_name=="靛藍" and not v2.can_paper and not v2.can_tea and v2.reward_claimed and v2.trail.size()==1,"picked view")
	var watched:Dictionary=act(picked,A,"watch","",at(27,1060.0)).record
	var v3:=S.view(watched,A,at(27,1200.0))
	expect(v3.watched and v3.episode.size()==3 and not v3.can_watch and not S.view(S.fresh(),B,at(27,1200.0)).episode.size()==3,"episode replays only for those who watched")
	expect(S.view(picked,A,at(28,700.0)).can_tea==false and S.view(S.fresh(),A,at(28,700.0)).can_paper,"catch-up view")
	expect(not S.view(picked,A,at(29,700.0)).can_paper and S.view(picked,A,at(29,700.0)).phase=="closed","closed view")
	expect(S.view(picked,"",at(27,1000.0)).trail.is_empty() and not S.view(picked,"",at(27,1000.0)).can_paper,"bad token view empty")
	expect(S.public_view({"year":"x"},at(27,1000.0)).year==1 and S.public_view(null,at(27,1000.0)).papers==0,"public survives junk")
	var rec:Dictionary=act(picked,B,"tea","",at(27,1000.0)).record
	rec=act(rec,B,"watch","",at(27,1060.0)).record
	var pv:=S.public_view(rec,at(27,1060.0))
	expect(pv.papers==1 and pv.teas==1 and pv.watchers==1 and not str(pv).contains(A) and not str(pv).contains(B),"public counts, no tokens")
	expect(S.public_view(rec,at(27,1000.0,2)).papers==0,"new year's counts start empty")
	# trail: per-player, readable, bounded, no other player's data
	var j:=S.journal(rec,A)
	expect(j.trail.size()==1 and j.kept and j.evidence.use=="journal_context_only" and str(j.trail[0].line).contains("靛藍") and str(j.trail[0].line).contains("小棠"),"journal trail line")
	expect(S.journal(rec,C).is_empty() and not str(S.journal(rec,A)).contains(B),"journal is per-player")
	var many:=S.fresh()
	for y in range(1,13):many=act(many,A,"tea","",at(27,1000.0,y)).record
	var big:=S.journal(many,A)
	expect(big.trail.size()==S.MAX_HISTORY+1 and big.trail[0].year==12 and big.trail[0].protagonist_name!=big.trail[1].protagonist_name,"journal bounded, alternating protagonists")
