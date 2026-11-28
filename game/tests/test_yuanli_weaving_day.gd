extends SceneTree
## 苑裡・灣麗編席日純規則測試（不依賴 transit/regions/world；時間以 now 傳入）。
const S=preload("res://scripts/yuanli_weaving_day.gd")
const DAY:=1440.0
const YEAR:=56.0*1440.0
const INVITE:=28.0*DAY+600.0
const MORNING:=29.0*DAY+600.0
const SHOW:=29.0*DAY+1020.0
const LATE:=29.0*DAY+1100.0
const REPLAY:=30.0*DAY+600.0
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

func act(rec:Variant,who:String,verb:String,arg:String,now:float)->Dictionary:
	return S.apply(rec,who,verb,arg,now)

func good_sort(rec:Dictionary,who:String,now:float)->Dictionary:
	var year:int=int(S.calendar(now).year)
	var idx:int=int(rec.get("sorted",0))
	var no:int=int(rec.get("stack_no",0))
	var bin:=S.bin_for(S.bundle_kind(year,no,idx))
	return act(rec,who,"sort","%d:%s"%[idx,bin],now)

## 分好一疊（3 束）。
func prep_stack(rec:Variant,who:String,now:float)->Dictionary:
	var cur:Dictionary=rec if rec is Dictionary else {}
	for i in 3:
		var r:=good_sort(cur,who,now)
		expect(bool(r.ok),"sort step %d: %s"%[i,r.message])
		cur=r.state
	return cur

## 編完一片（目前 loom 需已 active）。
func weave_all(rec:Dictionary,who:String,now:float)->Dictionary:
	var cur:Dictionary=rec
	var year:int=int(S.calendar(now).year)
	for r in S.ROWS:
		var mv:=S.pattern_move(year,int(cur.loom.mat),int(cur.loom.row))
		var res:=act(cur,who,"weave","%d:%s"%[int(cur.loom.row),mv],now)
		expect(bool(res.ok),"weave row %d: %s"%[r,res.message])
		cur=res.state
	return cur

func _init()->void:
	# constants / contract
	expect(S.REGION=="yuanli" and S.KEY=="yuanli_weaving_day" and S.ACTION==S.KEY,"keys")
	expect(S.VIEW_KEY=="own_yuanli_weaving_day" and S.PUBLIC_KEY=="yuanli_weaving_day_public","view keys")
	expect(S.REWARD=="yuanli_rush_coaster" and S.TITLE=="苗栗苑裡・灣麗編席日" and S.REWARD_NAME=="苑裡藺草杯墊" and S.CARD_NAME=="編席日卡","names")
	expect(S.SITE_CELLS=={"guide":Vector2i(20,28),"sort":Vector2i(29,24),"stack":Vector2i(36,28),"loom":Vector2i(45,27),"rack":Vector2i(54,28)},"sites")
	for site in S.SITE_CELLS:
		expect(S.BOUNDS.has_point(S.SITE_CELLS[site]) and S.SITE_LABELS.has(site),"site in bounds "+site)
	expect(S.in_bounds(S.STATION) and S.in_bounds(Vector2i(S.ARRIVAL)),"station bounds")
	expect(S.site_of("sort")=="sort" and S.site_of("warp")=="loom" and S.site_of("weave")=="loom" and S.site_of("claim")=="rack" and S.site_of("x")=="","site_of")
	expect(S.in_reach(Vector2(29.5,24.5),"sort") and not S.in_reach(Vector2(29.5+2.9,24.5),"sort") and not S.in_reach(Vector2(NAN,1),"sort"),"reach")
	# calendar
	expect(S.calendar(0.0)=={"year":1,"phase":"upcoming"},"upcoming")
	expect(S.calendar(28.0*DAY)["phase"]=="invite" and S.calendar(29.0*DAY+539.0)["phase"]=="invite","invite")
	expect(S.calendar(29.0*DAY+540.0)["phase"]=="open" and S.calendar(29.0*DAY+1199.0)["phase"]=="open" and S.calendar(29.0*DAY+1200.0)["phase"]=="closed","open window")
	expect(S.calendar(30.0*DAY+539.0)["phase"]=="closed" and S.calendar(30.0*DAY+540.0)["phase"]=="replay" and S.calendar(30.0*DAY+1020.0)["phase"]=="closed","replay window")
	expect(S.calendar(YEAR)=={"year":2,"phase":"upcoming"} and S.calendar(YEAR+MORNING)=={"year":2,"phase":"open"},"year 2")
	expect(S.calendar(-1.0)["year"]==1 and S.calendar("x")["phase"]=="upcoming" and S.calendar(NAN)["phase"]=="upcoming","bad time")
	expect(not bool(S.public_view({},MORNING).show) and bool(S.public_view({},SHOW).show) and not bool(S.public_view({},REPLAY).show),"show flag")
	# bundles
	for year in [1,2,3,4]:
		for no in 12:
			var non_long:=0
			for i in 3:
				var k:=S.bundle_kind(year,no,i)
				expect(S.KINDS.has(k) and S.BINS.has(S.bin_for(k)) and S.bundle_text(k,i)!="","kind valid")
				if k!="long":non_long+=1
			expect(non_long>=1,"stack %d/%d has non-long"%[year,no])
	expect(S.bin_for("long")=="weave" and S.bin_for("short")=="core" and S.bin_for("broken")=="field","bins")
	# patterns / masters / copy
	expect(S.masters(1)==["阿蘭師"] and S.masters(2).size()==2 and S.masters(3)==S.masters(1),"masters")
	var p1:=S.pattern(1,0)
	expect(p1.id=="plain" and p1.rows==["over","under","over","under","over","under"] and S.pattern(1,5).id=="plain","odd pattern")
	expect(S.pattern(2,0).id=="herringbone" and S.pattern(2,0).master=="秀枝姨" and S.pattern(2,0).rows==["over","over","under","under","over","over"],"even mat0")
	expect(S.pattern(2,1).id=="return" and S.pattern(2,1).master=="阿蘭師" and S.pattern(2,1).rows==["over","under","under","over","under","over"],"even mat1")
	expect(S.pattern(2,0).rows!=S.pattern(2,1).rows and S.pattern(2,2).id==S.pattern(2,0).id,"two patterns alternate")
	expect(S.guide_line("open",1)!=S.guide_line("open",2) and S.show_line(1)!=S.show_line(2),"copy differs odd/even")
	for ph in ["upcoming","invite","open","show","replay","closed"]:expect(S.guide_line(ph,1)!="" and S.guide_line(ph,2)!="","guide "+ph)
	# valid on junk
	expect(S.valid({}) and S.valid({},MORNING),"empty valid")
	for junk in [null,1,"x",[],{"year":1},{"year":0},{"a":1}]:expect(not S.valid(junk),"junk invalid")
	var bad:=S.apply({"year":1},A,"sort","0:weave",MORNING)
	expect(not bool(bad.ok) and bad.message==S.BAD_RECORD,"bad record refused")
	expect(not S.valid({"year":3,"day":0,"sorted":0,"stack_no":0,"prepared":0,"loom":{"active":false,"row":0,"mat":0},"finished":0,"who":{},"earned":{},"cards":{},"claimed":{}},MORNING),"future year invalid with now")
	# phases refuse
	for t in [0.0,INVITE,29.0*DAY+1250.0,30.0*DAY+1100.0]:
		var r:=act({},A,"sort","0:weave",t)
		expect(not bool(r.ok) and r.message==S.NOT_OPEN and r.state=={},"closed refuses at %s"%t)
	# bad requests
	expect(not bool(act({},A,"dance","",MORNING).ok) and not bool(act({},"","sort","0:weave",MORNING).ok),"bad verb/actor")
	for arg in ["","0","3:weave","0:nope","a:weave","0:weave:x"]:expect(not bool(act({},A,"sort",arg,MORNING).ok),"bad sort arg "+arg)
	expect(not bool(act({},A,"warp","x",MORNING).ok) and not bool(act({},A,"claim","x",MORNING).ok),"bad warp/claim arg")
	# --- sort right / wrong / duplicate (year 1, stack 0)
	var rec:Dictionary={}
	var kind0:=S.bundle_kind(1,0,0)
	var wrong_bin:=""
	for b in S.BINS:
		if b!=S.bin_for(kind0):wrong_bin=b;break
	var wr:=act(rec,A,"sort","0:"+wrong_bin,MORNING)
	expect(not bool(wr.ok) and wr.state==rec and wr.message!="" and wr.message==S.KIND_HINTS[kind0],"wrong bin forgiving, no change")
	var kinds_seen:={}
	for k in S.KINDS:kinds_seen[S.KIND_HINTS[k]]=true
	expect(kinds_seen.size()==3,"hints differ per kind")
	var s1:=good_sort(rec,A,MORNING)
	expect(bool(s1.ok) and int(s1.state.sorted)==1 and s1.state.who.has(A),"first sort")
	var dup:=act(s1.state,B,"sort","0:"+S.bin_for(kind0),MORNING)
	expect(not bool(dup.ok) and dup.message==S.SORT_DUP and dup.state==s1.state,"duplicate index refused")
	var ahead:=act(s1.state,B,"sort","2:weave",MORNING)
	expect(not bool(ahead.ok) and ahead.state==s1.state,"skipping ahead refused")
	var s2:=good_sort(s1.state,B,MORNING)
	var s3:=good_sort(s2.state,A,MORNING)
	expect(bool(s2.ok) and bool(s3.ok) and int(s3.state.prepared)==1 and int(s3.state.sorted)==0 and int(s3.state.stack_no)==1 and s3.state.who.size()==2,"stack complete (split between two)")
	expect(not s3.state.has("token") and S.valid(s3.state,MORNING),"state valid")
	# next stack differs somewhere in mix is fine; fill prepared to max
	var full:Dictionary=s3.state
	for i in 3:full=prep_stack(full,A,MORNING)
	expect(int(full.prepared)==S.MAX_PREPARED,"prepared maxed")
	var fr:=good_sort(full,A,MORNING)
	expect(not bool(fr.ok) and fr.message==S.PREP_FULL and fr.state==full,"full rack refuses sort")
	# --- warp / weave errors
	var nw:=act({},A,"warp","",MORNING)
	expect(not bool(nw.ok) and nw.message==S.NO_STOCK,"warp without stock")
	var w1:=act(s3.state,B,"warp","",MORNING)
	expect(bool(w1.ok) and w1.state.loom.active and int(w1.state.prepared)==0 and int(w1.state.loom.row)==0 and w1.state.who.has(B),"warp ok")
	var w2:=act(w1.state,A,"warp","",MORNING)
	expect(not bool(w2.ok) and w2.message==S.LOOM_BUSY and w2.state==w1.state,"second warp refused")
	var idle:=act(s3.state,A,"weave","0:over",MORNING)
	expect(not bool(idle.ok) and idle.message==S.LOOM_IDLE,"weave without warp")
	var right0:=S.pattern_move(1,0,0)
	var wrong0:="under" if right0=="over" else "over"
	var wv:=act(w1.state,A,"weave","0:"+wrong0,MORNING)
	expect(not bool(wv.ok) and wv.message==S.WEAVE_HINTS[right0] and wv.state==w1.state,"wrong move forgiving, no change")
	var wa:=act(w1.state,A,"weave","0:"+right0,MORNING)
	expect(bool(wa.ok) and int(wa.state.loom.row)==1,"right move advances")
	var wd:=act(wa.state,B,"weave","0:"+right0,MORNING)
	expect(not bool(wd.ok) and wd.message==S.ROW_DONE and wd.state==wa.state,"duplicate row refused")
	var wh:=act(wa.state,B,"weave","3:over",MORNING)
	expect(not bool(wh.ok) and wh.message==S.ROW_AHEAD,"row ahead refused")
	expect(not bool(act(wa.state,B,"weave","6:over",MORNING).ok) and not bool(act(wa.state,B,"weave","0",MORNING).ok),"bad weave arg")
	# --- finish: alternate actors; A did sort+weave, B did sort+warp. C only watches.
	var cur:Dictionary=wa.state
	for row in range(1,S.ROWS):
		var who:=A if row%2==0 else B
		var res:=act(cur,who,"weave","%d:%s"%[row,S.pattern_move(1,0,row)],MORNING)
		expect(bool(res.ok),"alt weave %d"%row)
		cur=res.state
	expect(not bool(cur.loom.active) and int(cur.finished)==1 and cur.earned.has(A) and cur.earned.has(B) and not cur.earned.has(C),"finish earns participants only")
	var lastmsg:=act(wa.state,A,"weave","1:%s"%S.pattern_move(1,0,1),MORNING)
	expect(bool(lastmsg.ok),"sanity")
	expect(cur.earned[A]==1,"earned year")
	# --- claim
	var cc:=act(cur,C,"claim","",MORNING)
	expect(not bool(cc.ok) and cc.message==S.NO_PART and cc.state==cur,"claim w/o participating")
	var c1:=act(cur,A,"claim","",MORNING)
	expect(bool(c1.ok) and bool(c1.reward) and c1.message==S.GOT_FIRST and c1.state.cards[A]==[1] and c1.state.claimed.has(A) and not c1.state.earned.has(A),"first claim rewards")
	var c2:=act(c1.state,A,"claim","",MORNING)
	expect(not bool(c2.ok) and c2.message==S.CARD_HAVE and c2.state==c1.state,"duplicate claim refused")
	var c3:=act(c1.state,B,"claim","",SHOW+30.0)
	expect(bool(c3.ok) and bool(c3.reward),"claim allowed after 17:00 (relaxed)")
	var c4:=act(cur,B,"claim","",INVITE)
	expect(not bool(c4.ok) and c4.message==S.NOT_OPEN,"claim in wrong phase refused")
	var nf:=good_sort({},C,MORNING)
	var nf2:=act(nf.state,C,"claim","",MORNING)
	expect(not bool(nf2.ok) and nf2.message==S.NOT_DONE,"participated but not finished")
	# single player alone
	var solo:=prep_stack({},A,MORNING)
	solo=act(solo,A,"warp","",MORNING).state
	solo=weave_all(solo,A,MORNING)
	var sc:=act(solo,A,"claim","",MORNING)
	expect(bool(sc.ok) and bool(sc.reward) and sc.state.cards[A]==[1],"single player completes alone")
	expect(S.valid(sc.state,MORNING),"post-claim valid")
	# --- replay day: yesterday's board resets, earned stays
	var prog:=prep_stack({},B,MORNING)
	var fin:=weave_all(act(prog,B,"warp","",MORNING).state,B,MORNING)
	var next_day:=S.state_of(fin,REPLAY)
	expect(next_day.sorted==0 and int(next_day.prepared)==0 and not next_day.loom.active and int(next_day.finished)==0 and next_day.who.is_empty(),"day reset board")
	expect(next_day.earned.has(B),"earned survives day change")
	var rc:=act(fin,B,"claim","",REPLAY)
	expect(bool(rc.ok) and bool(rc.reward),"claim on replay day")
	var rsort:=good_sort(S.state_of(fin,REPLAY),A,REPLAY)
	expect(bool(rsort.ok) and int(rsort.state.day)==30,"replay sorting works on fresh board")
	# --- year reset / next-year claim without reward
	var y1:Dictionary=c1.state
	var y2s:=S.state_of(y1,YEAR+MORNING)
	expect(int(y2s.year)==2 and y2s.cards[A]==[1] and y2s.claimed.has(A) and y2s.earned.is_empty() and int(y2s.prepared)==0,"year reset keeps cards")
	var y2:=YEAR+MORNING
	var stk:=prep_stack(y1,A,y2)
	stk=act(stk,A,"warp","",y2).state
	expect(stk.loom.mat==0,"mat 0 in year 2")
	stk=weave_all(stk,A,y2)
	expect(int(stk.finished)==1,"year 2 mat finished")
	var stk2:=prep_stack(stk,A,y2)
	stk2=act(stk2,A,"warp","",y2).state
	expect(stk2.loom.mat==1 and S.pattern_move(2,1,1)=="under" and S.pattern_move(2,0,1)=="over","second mat uses other master pattern")
	var wrongm:=act(stk2,A,"weave","0:over",y2)
	expect(bool(wrongm.ok),"mat1 row0 over ok")
	var wrongm2:=act(wrongm.state,A,"weave","1:over",y2)
	expect(not bool(wrongm2.ok),"mat1 row1 over is wrong (return pattern)")
	var n1:=act(stk,A,"claim","",y2)
	expect(bool(n1.ok) and not bool(n1.reward) and n1.message==S.GOT_CARD and n1.state.cards[A]==[1,2],"next-year card without second reward")
	var pv2:=S.public_view(stk2,y2)
	expect(pv2.masters.size()==2 and pv2.pattern.id=="return" and pv2.loom.active,"public view shows current mat pattern")
	# --- views
	var pv:=S.public_view(s1.state,MORNING)
	expect(pv.phase=="open" and pv.title==S.TITLE and pv.bundle.has("index") and pv.bundle.choices==S.BINS and pv.bundle.kind_text!="" and pv.participants==1 and pv.prepared==0,"public view")
	expect(not str(pv).contains(A),"public view has no token")
	expect(S.public_view({},0.0).bundle.is_empty() and S.public_view(full,MORNING).bundle.is_empty(),"bundle empty closed/full")
	expect(S.public_view(junk_rec(),MORNING).year==1,"public view survives junk")
	var vw:=S.view(c1.state,A,MORNING)
	expect(vw.participated and not vw.earned and vw.card_this_year and vw.cards==[1] and vw.reward_claimed and vw[S.VIEW_KEY].card_this_year,"own view after claim")
	var vw2:=S.view(cur,B,MORNING)
	expect(vw2.earned and vw2.can_claim and not vw2.card_this_year,"own view earned")
	var vw3:=S.view(cur,C,MORNING)
	expect(not vw3.participated and not vw3.earned,"own view stranger")
	# float-loaded record (JSON round trip)
	var rt:Variant=JSON.parse_string(JSON.stringify(c1.state))
	expect(S.valid(rt,MORNING) and S.apply(rt,B,"sort","0:%s"%S.bin_for(S.bundle_kind(1,int(c1.state.stack_no),0)),MORNING).ok,"JSON round trip usable")
	print("YUANLI_RULES checks=%d failures=%d exit=%d"%[checks,failures,1 if failures>0 else 0])
	quit(1 if failures>0 or checks==0 else 0)

func junk_rec()->Variant:
	return {"year":"x"}
