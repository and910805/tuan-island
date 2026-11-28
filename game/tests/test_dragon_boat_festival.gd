extends SceneTree
## Regression suite for res://scripts/dragon_boat_festival.gd, tested only through its
## public contract: constants, fresh, valid, calendar, cue, beat_info, apply, view, feedback_text.
const Fest=preload("res://scripts/dragon_boat_festival.gd")
const DAY:=1440.0
const YEAR:=56.0*1440.0
const OPEN:=17.0*1440.0+600.0
const IDS:=["stable-alpha-7f3q","stable-beta-9k2m","stable-gamma-1x8z","stable-delta-4c6w","stable-epsilon-2n5v","stable-zeta-8h1t","stable-eta-3p9r","stable-theta-6d4y","stable-iota-5b7u"]
const A:="stable-alpha-7f3q"
const B:="stable-beta-9k2m"
const C:="stable-gamma-1x8z"
const D:="stable-delta-4c6w"
const Z:="stable-iota-5b7u"
var checks:=0
var failures:=0

func expect(value:bool,message:String)->void:
	checks+=1
	if not value:
		failures+=1
		push_error("FAIL "+message)

func finish()->void:
	print("DRAGON_BOAT_FESTIVAL_TESTS checks=%d failures=%d"%[checks,failures])
	quit(int(failures>0 or checks==0))

func act(rec:Dictionary,id:String,action:String,time:float,arg:String="")->Dictionary:
	var r:Variant=Fest.apply(rec,id,action,time,arg)
	var out:Dictionary={}
	if typeof(r)==TYPE_DICTIONARY:
		out=r
	expect(typeof(r)==TYPE_DICTIONARY,"apply returns Dictionary for "+action)
	expect(typeof(out.get("ok",null))==TYPE_BOOL,"apply result has bool ok for "+action)
	var m:Variant=out.get("message",null)
	expect(typeof(m)==TYPE_STRING and String(m)!="","apply result has non-empty message for "+action)
	return out

func okay(r:Dictionary)->bool:
	return typeof(r.get("ok",null))==TYPE_BOOL and bool(r.get("ok"))

func flag(r:Dictionary,key:String)->bool:
	var v:Variant=r.get(key,null)
	return typeof(v)==TYPE_BOOL and bool(v)

func num(d:Dictionary,key:String)->float:
	var v:Variant=d.get(key,null)
	if typeof(v)==TYPE_INT or typeof(v)==TYPE_FLOAT:
		return float(v)
	return -999.0

func txt(d:Dictionary,key:String)->String:
	var v:Variant=d.get(key,null)
	if typeof(v)==TYPE_STRING or typeof(v)==TYPE_STRING_NAME:
		return String(v)
	return "<missing>"

func sub(d:Dictionary,key:String)->Dictionary:
	var v:Variant=d.get(key,null)
	if typeof(v)==TYPE_DICTIONARY:
		return v
	return {}

func fails(rec:Dictionary,id:String,action:String,time:float,arg:String,msg:String)->void:
	var before:PackedByteArray=var_to_bytes(rec)
	var r:Dictionary=act(rec,id,action,time,arg)
	expect(not okay(r),msg+" fails")
	expect(var_to_bytes(rec)==before,msg+" leaves record unchanged")

func J(rec:Dictionary,id:String,t:float,arg:String="")->Dictionary:
	return act(rec,id,"join",t,arg)

func st(rec:Dictionary,id:String,t:float,side:String)->Dictionary:
	return act(rec,id,"stroke",t,side)

func bt(s:float,k:int)->float:
	return s+3.0+float(k)

func side_for(k:int)->String:
	return "left" if ((k>>2)%2)==0 else "right"

func vw(rec:Dictionary,id:String,t:float)->Dictionary:
	var v:Variant=Fest.view(rec,id,t)
	if typeof(v)==TYPE_DICTIONARY:
		return v
	expect(false,"view returns Dictionary")
	return {}

func rc(rec:Dictionary,id:String,t:float)->Dictionary:
	return sub(vw(rec,id,t),"race")

func me(rec:Dictionary,id:String,t:float)->Dictionary:
	return sub(vw(rec,id,t),"me")

func cal(t:float)->Dictionary:
	var c:Variant=Fest.calendar(t)
	if typeof(c)==TYPE_DICTIONARY:
		return c
	return {}

func bi(s:float,t:float)->Dictionary:
	var c:Variant=Fest.beat_info(s,t)
	if typeof(c)==TYPE_DICTIONARY:
		return c
	return {}

func new_rec()->Dictionary:
	var f:Variant=Fest.fresh()
	if typeof(f)==TYPE_DICTIONARY:
		return f
	return {}

## Plays every beat in [from,to] on the correct side at exact beat time. Returns count of ok strokes.
func play(rec:Dictionary,id:String,s:float,from:int,to:int)->int:
	var n:=0
	for k in range(from,to+1):
		if okay(st(rec,id,bt(s,k),side_for(k))):
			n+=1
	return n

func _init()->void:
	section_calendar()
	section_phases()
	section_timing()
	section_wrong_side()
	section_double_tap()
	section_solo()
	section_division()
	section_late_join_cap()
	section_reconnect()
	section_tour()
	section_invalid()
	section_json()
	section_privacy()
	finish()

func section_calendar()->void:
	var fest_script:Script=Fest
	var cm:Dictionary=fest_script.get_script_constant_map()
	expect(String(cm.get("KEY",""))=="dragon_boat_festival","KEY constant")
	expect(String(cm.get("VIEW_KEY",""))=="own_dragon_boat_festival","VIEW_KEY constant")
	expect(String(cm.get("KEEPSAKE",""))=="dragon_boat_model","KEEPSAKE constant")
	expect(int(cm.get("LEAD_BEATS",-1))==3,"LEAD_BEATS 3")
	expect(int(cm.get("MAX_CREW",-1))==8,"MAX_CREW 8")
	expect(int(cm.get("MIN_HITS",-1))==3,"MIN_HITS 3")
	expect(int(cm.get("TOTAL_BEATS",-1))==16,"TOTAL_BEATS 16")
	var course:Variant=cm.get("COURSE",null)
	expect(typeof(course)==TYPE_ARRAY and (course as Array).size()==4,"COURSE has 4 segments")
	if typeof(course)==TYPE_ARRAY and (course as Array).size()==4:
		var sides:=["left","right","left","right"]
		var turns:=["","右轉","左轉","右轉"]
		for i in range(4):
			var seg:Variant=(course as Array)[i]
			var sd:Dictionary={}
			if typeof(seg)==TYPE_DICTIONARY:
				sd=seg
			expect(txt(sd,"side")==sides[i],"course side %d"%i)
			expect(txt(sd,"turn")==turns[i],"course turn %d"%i)
			expect(int(num(sd,"beats"))==4,"course beats %d"%i)
			for key in ["id","name","heading"]:
				expect(sd.has(key),"course segment has "+key)
	var f:Variant=Fest.fresh()
	expect(typeof(f)==TYPE_DICTIONARY and (f as Dictionary).is_empty(),"fresh is empty dictionary")
	expect(bool(Fest.valid(new_rec())),"fresh record valid")
	var t0:=17.0*DAY-0.001
	var c:Dictionary=cal(t0)
	expect(txt(c,"phase")=="upcoming" and not flag(c,"can_start") and not flag(c,"board"),"last instant of doy16 upcoming")
	expect(int(num(c,"day"))==16 and int(num(c,"year"))==1,"doy16 year1")
	var rec:=new_rec()
	fails(rec,A,"join",t0,"","join before summer 4")
	fails(rec,A,"tour_start",t0,"","tour_start before summer 4")
	c=cal(17.0*DAY)
	expect(txt(c,"phase")=="open" and flag(c,"can_start") and not flag(c,"board"),"doy17 0:00 open")
	expect(int(num(c,"day"))==17,"day is 17")
	c=cal(20.0*DAY-0.001)
	expect(txt(c,"phase")=="open" and flag(c,"can_start"),"doy19 end open")
	c=cal(20.0*DAY)
	expect(txt(c,"phase")=="replay" and flag(c,"can_start") and flag(c,"board"),"doy20 replay with board")
	c=cal(30.0*DAY)
	expect(txt(c,"phase")=="replay" and flag(c,"board"),"later replay")
	c=cal(0.0)
	expect(txt(c,"phase")=="upcoming" and int(num(c,"year"))==1,"time 0 upcoming")
	c=cal(YEAR+17.0*DAY-0.001)
	expect(txt(c,"phase")=="upcoming" and int(num(c,"year"))==2,"year2 doy16 upcoming")
	c=cal(YEAR+17.0*DAY)
	expect(txt(c,"phase")=="open" and int(num(c,"year"))==2,"year2 doy17 open")
	expect(not okay(act(new_rec(),A,"join",YEAR+17.0*DAY-0.001)),"year2 join before open rejected")

func section_phases()->void:
	var s:=OPEN
	var rec:=new_rec()
	expect(okay(J(rec,A,s)),"phase race starts")
	var info:Dictionary=bi(s,s)
	expect(txt(info,"phase")=="ready" and int(num(info,"beat"))==-1,"ready at start")
	expect(num(info,"countdown")>=1.0 and num(info,"countdown")<=3.5,"countdown at start")
	expect(txt(info,"side")=="left","ready side left")
	var v:Dictionary=rc(rec,A,s)
	expect(txt(v,"phase")=="ready","view ready phase")
	expect(absf(num(v,"countdown")-3.0)<0.01,"view countdown 3 at start")
	expect(not flag(me(rec,A,s),"submitted_this_beat"),"nothing submitted yet")
	info=bi(s,bt(s,0))
	expect(txt(info,"phase")=="stroke" and int(num(info,"beat"))==0 and txt(info,"side")=="left","beat 0 stroke left")
	expect(absf(num(info,"offset"))<0.001,"beat 0 offset zero")
	info=bi(s,bt(s,3))
	expect(txt(info,"phase")=="stroke" and txt(info,"side")=="left","beat 3 stroke left")
	info=bi(s,bt(s,4))
	expect(txt(info,"phase")=="switch" and txt(info,"side")=="right" and int(num(info,"beat"))==4,"beat 4 switch right")
	info=bi(s,bt(s,5))
	expect(txt(info,"phase")=="stroke" and txt(info,"side")=="right","beat 5 stroke right")
	info=bi(s,bt(s,8))
	expect(txt(info,"phase")=="switch" and txt(info,"side")=="left","beat 8 switch left")
	info=bi(s,bt(s,12))
	expect(txt(info,"phase")=="switch" and txt(info,"side")=="right","beat 12 switch right")
	info=bi(s,bt(s,15))
	expect(txt(info,"phase")=="stroke" and txt(info,"side")=="right" and int(num(info,"beat"))==15,"beat 15 stroke right")
	info=bi(s,s+18.4)
	expect(int(num(info,"beat"))==15,"still beat 15 at +18.4")
	info=bi(s,s+18.5)
	expect(txt(info,"phase")=="done","done at +18.5")
	info=bi(s,s+500.0)
	expect(txt(info,"phase")=="done","done long after")
	expect(txt(rc(rec,A,s+30.0),"phase")=="done" and not flag(rc(rec,A,s+30.0),"active"),"view done and inactive")
	var q:Dictionary=Fest.cue(4)
	expect(txt(q,"kind")=="switch" and txt(q,"side")=="right" and txt(q,"turn")=="右轉","cue 4")
	q=Fest.cue(8)
	expect(txt(q,"kind")=="switch" and txt(q,"side")=="left" and txt(q,"turn")=="左轉","cue 8")
	q=Fest.cue(12)
	expect(txt(q,"kind")=="switch" and txt(q,"side")=="right","cue 12")
	q=Fest.cue(0)
	expect(txt(q,"kind")=="stroke" and txt(q,"side")=="left" and txt(q,"turn")=="","cue 0")
	expect(txt(Fest.cue(7),"kind")=="stroke" and txt(Fest.cue(7),"side")=="right","cue 7")
	expect(int(num(Fest.cue(7),"beat"))==7,"cue beat field")
	expect((Fest.cue(16) as Dictionary).is_empty() and (Fest.cue(-1) as Dictionary).is_empty(),"cue out of range empty")
	# drum/other joins do not shift timing
	var c2:=new_rec()
	J(c2,A,s)
	var start:float=num(sub(c2,"race"),"start")
	expect(absf(start-s)<0.0001,"race start equals join time")
	J(c2,B,s+1.0)
	expect(absf(num(sub(c2,"race"),"start")-s)<0.0001,"later join keeps start")

func section_timing()->void:
	var s:=OPEN
	var cases:=[
		[0.0,"strong","on_beat",2.0],
		[0.125,"strong","on_beat",2.0],
		[-0.125,"strong","on_beat",2.0],
		[0.14,"strong","on_beat",2.0],
		[0.16,"weak","late",1.0],
		[0.3,"weak","late",1.0],
		[-0.16,"weak","early",1.0],
		[-0.3,"weak","early",1.0],
		[0.1875,"weak","late",1.0],
		[-0.1875,"weak","early",1.0],
		[0.4,"weak","late",1.0],
	]
	for cs in cases:
		var rec:=new_rec()
		J(rec,A,s)
		var off:float=cs[0]
		var r:Dictionary=st(rec,A,bt(s,0)+off,"left")
		var label:String="offset %s"%str(off)
		expect(okay(r),label+" ok")
		expect(txt(r,"grade")==cs[1],label+" grade")
		expect(txt(r,"timing")==cs[2],label+" timing")
		expect(num(r,"power_added")==cs[3],label+" power_added")
		expect(int(num(r,"beat"))==0,label+" beat 0")
		expect(txt(r,"cue_side")=="left",label+" cue_side")
		expect(num(rc(rec,A,bt(s,0)+off),"power")==cs[3],label+" view power")
		expect(int(num(me(rec,A,bt(s,0)+off),"hits"))==1,label+" one hit")

func section_wrong_side()->void:
	var s:=OPEN
	var rec:=new_rec()
	J(rec,A,s)
	var r:Dictionary=st(rec,A,bt(s,0),"right")
	expect(okay(r),"wrong side stroke accepted")
	expect(txt(r,"grade")=="wrong_side","wrong side grade")
	expect(num(r,"power_added")==0.0,"wrong side adds no power")
	var m:Dictionary=me(rec,A,bt(s,0))
	expect(txt(m,"message")!="" and txt(m,"message")!="<missing>","wrong side message non-empty")
	expect(int(num(m,"hits"))==0,"wrong side no hit")
	expect(flag(m,"submitted_this_beat"),"wrong side counts as submission")
	expect(num(rc(rec,A,bt(s,0)),"power")==0.0,"race power unchanged")
	# wrong side on a right segment
	var rec2:=new_rec()
	J(rec2,A,s)
	r=st(rec2,A,bt(s,4),"left")
	expect(okay(r) and txt(r,"grade")=="wrong_side","left on right segment wrong")
	r=st(rec2,A,bt(s,5),"right")
	expect(okay(r) and txt(r,"grade")=="strong","right on right segment strong")

func section_double_tap()->void:
	var s:=OPEN
	var rec:=new_rec()
	J(rec,A,s)
	fails(rec,A,"stroke",s+1.0,"left","stroke during ready")
	expect(okay(st(rec,A,bt(s,0),"left")),"first tap accepted")
	fails(rec,A,"stroke",bt(s,0)+0.1,"left","second tap same beat")
	fails(rec,A,"stroke",bt(s,0)+0.1,"right","second tap other side same beat")
	expect(okay(st(rec,A,bt(s,1),"left")),"next beat accepted")
	fails(rec,B,"stroke",bt(s,2),"left","non-member stroke")
	fails(rec,A,"stroke",bt(s,2),"up","bad stroke arg")
	fails(rec,A,"stroke",bt(s,2),"","empty stroke arg")
	fails(rec,A,"stroke",s+30.0,"left","stroke after done")
	fails(rec,A,"stroke",s+18.5,"left","stroke exactly at done")
	expect(int(num(me(rec,A,bt(s,1)),"hits"))==2,"two hits recorded")

func section_solo()->void:
	var s:=OPEN
	var rec:=new_rec()
	expect(okay(J(rec,A,s)),"solo join")
	expect(play(rec,A,s,0,15)==16,"solo all 16 strokes ok")
	var done:=s+30.0
	var v:Dictionary=vw(rec,A,done)
	var race:Dictionary=sub(v,"race")
	expect(txt(race,"phase")=="done" and not flag(race,"active"),"solo race done")
	expect(num(race,"power")==32.0,"solo power 32")
	expect(txt(race,"grade")=="soar","solo grade soar")
	var m:Dictionary=sub(v,"me")
	expect(flag(m,"qualified") and not flag(m,"claimed") and flag(m,"can_claim"),"solo qualified, can claim")
	expect(int(num(m,"hits"))==16,"solo 16 hits")
	fails(rec,Z,"claim",done,"","non-member claim")
	var r:Dictionary=act(rec,A,"claim",done)
	expect(okay(r) and flag(r,"reward"),"claim gives reward")
	expect(txt(r,"keepsake")=="dragon_boat_model","claim keepsake")
	m=me(rec,A,done)
	expect(flag(m,"claimed") and not flag(m,"can_claim"),"claimed in view")
	fails(rec,A,"claim",done+1.0,"","second claim")
	# year 2 and dedupe forever
	var y2:=YEAR+OPEN
	r=J(rec,A,y2)
	expect(okay(r) and flag(r,"started"),"year 2 race starts")
	expect(play(rec,A,y2,0,15)==16,"year 2 solo strokes")
	expect(flag(me(rec,A,y2+30.0),"claimed"),"claimed survives rollover")
	fails(rec,A,"claim",y2+30.0,"","year 2 claim rejected forever")
	expect(flag(me(rec,A,y2+30.0),"claimed"),"claimed still true")
	# another identity can still claim in same record
	expect(okay(J(rec,B,y2+31.0)),"B starts a new race in year 2")
	expect(play(rec,B,y2+31.0,0,15)==16,"B plays")
	r=act(rec,B,"claim",y2+31.0+30.0)
	expect(okay(r) and flag(r,"reward"),"B claims its own keepsake")
	# not qualified claim
	var rec2:=new_rec()
	J(rec2,A,s)
	fails(rec2,A,"claim",done,"","claim without hits")
	var rec3:=new_rec()
	J(rec3,A,s)
	play(rec3,A,s,0,1)
	fails(rec3,A,"claim",done,"","claim with only 2 hits")
	fails(rec3,A,"claim",bt(s,5),"","claim during race")

func section_division()->void:
	var s:=OPEN
	var rec:=new_rec()
	expect(okay(J(rec,A,s)) and okay(J(rec,B,s,"paddle")),"two paddlers join")
	var okc:=0
	for k in range(16):
		if okay(st(rec,A,bt(s,k),"left")):
			okc+=1
		if okay(st(rec,B,bt(s,k),"right")):
			okc+=1
	expect(okc==32,"all division strokes accepted")
	var done:=s+30.0
	var ma:Dictionary=me(rec,A,done)
	var mb:Dictionary=me(rec,B,done)
	expect(int(num(ma,"hits"))==8 and int(num(mb,"hits"))==8,"each scores 8 hits")
	expect(flag(ma,"qualified") and flag(mb,"qualified"),"both qualify")
	expect(num(rc(rec,A,done),"power")==32.0,"division power sums to 32")
	# drummer
	var r2:=new_rec()
	expect(okay(J(r2,A,s)),"A paddles")
	var jr:Dictionary=J(r2,C,s,"drum")
	expect(okay(jr),"drummer joins")
	fails(r2,D,"join",s,"drum","second drummer rejected")
	expect(okay(J(r2,D,s,"paddle")),"paddle join after drummer ok")
	var v:Dictionary=rc(r2,A,s)
	expect(flag(v,"has_drummer"),"has_drummer")
	expect(int(num(v,"crew_count"))==3 and int(num(v,"seats_left"))==5,"crew count 3, seats 5")
	expect(txt(me(r2,C,s),"role")=="drum","drummer role")
	fails(r2,C,"drum",s+1.0,"","drum during ready")
	var d0:=bt(s,0)
	var r:Dictionary=act(r2,C,"drum",d0,"")
	expect(okay(r) and txt(r,"grade")=="strong","drum strong")
	expect(num(r,"power_added")==1.0,"drum strong adds 1")
	expect(num(rc(r2,A,d0),"power")==1.0,"power 1 after drum")
	expect(int(num(me(r2,C,d0),"hits"))==1,"drum hit counted")
	fails(r2,C,"drum",d0+0.05,"","drum twice same beat")
	fails(r2,C,"stroke",d0,"left","drummer cannot stroke")
	fails(r2,A,"drum",d0,"","non-drummer cannot drum")
	r=act(r2,C,"drum",bt(s,1)+0.3,"")
	expect(okay(r) and txt(r,"grade")=="weak" and num(r,"power_added")==0.0,"weak drum adds 0")
	expect(int(num(me(r2,C,bt(s,1)),"hits"))==2,"weak drum still hit")
	expect(okay(st(r2,A,d0,"left")),"paddler stroke alongside drummer")
	expect(num(rc(r2,A,d0),"power")==3.0,"power 3 after drum + stroke")
	var before:=bi(s,bt(s,5))
	act(r2,C,"drum",bt(s,2),"")
	expect(bi(s,bt(s,5))==before,"drum does not move beat timing")
	expect(absf(num(sub(r2,"race"),"start")-s)<0.0001,"start unchanged by drum")

func section_late_join_cap()->void:
	var s:=OPEN
	var rec:=new_rec()
	J(rec,A,s)
	play(rec,A,s,0,9)
	var r:Dictionary=J(rec,B,bt(s,10))
	expect(okay(r) and not flag(r,"started"),"late join does not start new race")
	expect(play(rec,B,s,11,15)==5,"late joiner strokes 5 beats")
	var done:=s+30.0
	expect(flag(me(rec,B,done),"qualified"),"late joiner qualifies")
	expect(flag(me(rec,A,done),"qualified"),"early player qualifies")
	# new race after done preserves qualification
	r=J(rec,C,done)
	expect(okay(r) and flag(r,"started"),"join after done starts new race")
	expect(flag(me(rec,B,done),"qualified"),"B qualification preserved")
	expect(flag(me(rec,A,done),"qualified"),"A qualification preserved")
	var v:Dictionary=rc(rec,C,done)
	expect(flag(v,"active") and int(num(v,"crew_count"))==1,"new race active with one crew")
	expect(not flag(me(rec,B,done),"in_race"),"B no longer in new race")
	# crew cap
	var cap:=new_rec()
	for i in range(8):
		expect(okay(J(cap,IDS[i],s+float(i)*0.01)),"crew join %d"%i)
	fails(cap,IDS[8],"join",s+1.0,"","9th joiner rejected")
	fails(cap,IDS[8],"join",s+1.0,"paddle","9th paddle joiner rejected")
	var cv:Dictionary=rc(cap,A,s+1.0)
	expect(int(num(cv,"crew_count"))==8 and int(num(cv,"seats_left"))==0,"full crew view")
	expect(not flag(me(cap,IDS[8],s+1.0),"can_join"),"can_join false when full")
	var before:=var_to_bytes(cap)
	r=J(cap,IDS[3],s+2.0)
	expect(okay(r) and flag(r,"rejoined"),"member rejoin when full ok")
	expect(var_to_bytes(cap)==before,"rejoin when full unchanged")
	# can_join for non-member in open race
	var open_rec:=new_rec()
	expect(flag(me(open_rec,A,s),"can_join"),"fresh record open phase can_join")
	expect(not flag(me(open_rec,A,17.0*DAY-1.0),"can_join"),"can_join false before open")

func section_reconnect()->void:
	var s:=OPEN
	var rec:=new_rec()
	J(rec,A,s)
	var t:=bt(s,0)
	var r:Dictionary=st(rec,A,t,"left")
	expect(okay(r),"reconnect stroke ok")
	var before:=var_to_bytes(rec)
	var rj:Dictionary=J(rec,A,t+0.2)
	expect(okay(rj) and flag(rj,"rejoined"),"rejoin ok and flagged")
	expect(var_to_bytes(rec)==before,"rejoin byte identical")
	var rj2:Dictionary=J(rec,A,t+0.2,"paddle")
	expect(okay(rj2) and flag(rj2,"rejoined"),"rejoin with paddle arg")
	expect(var_to_bytes(rec)==before,"rejoin paddle byte identical")
	var m:Dictionary=me(rec,A,t+0.2)
	expect(txt(m,"message")!="" and txt(m,"message")!="<missing>","reconnect message non-empty")
	var last:Variant=m.get("last",null)
	expect(typeof(last)==TYPE_DICTIONARY,"me.last is a dictionary")
	if typeof(last)==TYPE_DICTIONARY:
		var ft:Variant=Fest.feedback_text(last)
		expect(typeof(ft)==TYPE_STRING and String(ft)!="","feedback_text non-empty")
		expect(String(ft)==txt(m,"message"),"message equals feedback_text(last)")
	expect(flag(m,"submitted_this_beat"),"submitted at same beat after reconnect")
	expect(flag(m,"in_race"),"in_race after reconnect")
	expect(txt(m,"role")=="paddle","role paddle")
	m=me(rec,A,bt(s,1))
	expect(not flag(m,"submitted_this_beat"),"submitted flag clears next beat")
	fails(rec,A,"stroke",t+0.2,"left","still no double tap after reconnect")

func section_tour()->void:
	var s:=OPEN
	var rec:=new_rec()
	J(rec,A,s)
	expect(okay(st(rec,A,bt(s,0),"left")),"A stroke before tour")
	var r:Dictionary=act(rec,B,"tour_start",s+5.0)
	expect(okay(r),"B tour_start")
	var v:Dictionary=vw(rec,B,s+5.0)
	var rv:Dictionary=sub(v,"race")
	var mv:Dictionary=sub(v,"me")
	expect(int(num(rv,"crew_count"))==1 and int(num(rv,"seats_left"))==7,"tour does not touch crew")
	expect(num(rv,"power")==2.0,"tour does not touch power")
	expect(flag(mv,"touring") and int(num(mv,"tour_step"))==0 and txt(mv,"tour_side")=="left","touring state")
	expect(not flag(mv,"in_race") and not flag(mv,"can_join") and not flag(mv,"can_tour"),"touring player flags")
	fails(rec,B,"stroke",bt(s,1),"left","touring B cannot race stroke")
	fails(rec,B,"join",s+5.0,"","touring B cannot join")
	fails(rec,B,"tour_start",s+5.0,"","B cannot tour twice")
	fails(rec,A,"tour_start",s+5.0,"","crew member cannot tour")
	fails(rec,B,"tour_stroke",s+5.0,"right","tour wrong first side")
	fails(rec,B,"tour_stroke",s+5.0,"","tour empty side")
	fails(rec,Z,"tour_stroke",s+5.0,"left","tour_stroke without tour")
	r=act(rec,B,"tour_stroke",s+50000.0,"left")
	expect(okay(r) and int(num(r,"step"))==1,"tour step 1 after huge gap")
	expect(int(num(me(rec,B,s+50000.0),"tour_step"))==1 and txt(me(rec,B,s+50000.0),"tour_side")=="right","tour side flips")
	fails(rec,B,"tour_stroke",s+50001.0,"left","tour repeated side rejected")
	# independent tour for C
	expect(okay(act(rec,C,"tour_start",s+6.0)),"C tour_start")
	r=act(rec,C,"tour_stroke",s+6.0,"left")
	expect(okay(r) and int(num(r,"step"))==1,"C tour step 1")
	expect(int(num(me(rec,B,s+6.0),"tour_step"))==1,"B tour unaffected by C")
	# B completes the rest
	var finished:=false
	for i in range(2,17):
		var side:="left" if (i%2)==1 else "right"
		r=act(rec,B,"tour_stroke",s+50000.0+float(i),side)
		expect(okay(r),"B tour stroke %d"%i)
		if i<16:
			expect(int(num(r,"step"))==i and not flag(r,"finished"),"B step %d"%i)
		else:
			finished=flag(r,"finished")
	expect(finished,"16th stroke finishes tour")
	expect(not flag(me(rec,B,s+7.0),"touring"),"tour removed after finish")
	fails(rec,B,"tour_stroke",s+50020.0,"left","tour_stroke after finish")
	expect(flag(me(rec,C,s+7.0),"touring") and int(num(me(rec,C,s+7.0),"tour_step"))==1,"C still touring")
	var rv2:Dictionary=rc(rec,A,s+7.0)
	expect(int(num(rv2,"crew_count"))==1 and num(rv2,"power")==2.0,"race untouched by tours")
	expect(okay(act(rec,C,"tour_end",s+7.0)),"C tour_end")
	expect(not flag(me(rec,C,s+7.0),"touring"),"C no longer touring")
	fails(rec,C,"tour_end",s+7.0,"","tour_end without tour")
	expect(okay(J(rec,C,s+7.0)),"C can join after tour_end")
	expect(okay(J(rec,B,s+8.0)),"B can join after finished tour")
	var done:=s+30.0
	expect(not flag(me(rec,B,done),"qualified"),"tour gives no qualification")
	fails(rec,B,"claim",done,"","tour only cannot claim")
	expect(int(num(rc(rec,A,s+8.0),"crew_count"))==3,"crew 3 after C and B join")
	# tour_start during done race
	var rec2:=new_rec()
	J(rec2,A,s)
	expect(okay(act(rec2,B,"tour_start",s+30.0)),"tour allowed once race done")

func make_base()->Dictionary:
	var rec:=new_rec()
	J(rec,A,OPEN)
	play(rec,A,OPEN,0,2)
	return rec

func check_invalid(r:Dictionary,name:String)->void:
	expect(not bool(Fest.valid(r)),name+" invalid")
	var v:Variant=Fest.view(r,A,OPEN+5.0)
	expect(typeof(v)==TYPE_DICTIONARY,name+" view still returns dictionary")
	if typeof(v)==TYPE_DICTIONARY:
		expect(not flag(v,"valid"),name+" view valid false")
	fails(r,A,"join",OPEN+5.0,"",name+" join")
	fails(r,A,"stroke",OPEN+5.0,"left",name+" stroke")
	fails(r,A,"claim",OPEN+40.0,"",name+" claim")

func section_invalid()->void:
	var s:=OPEN
	var base:=make_base()
	expect(bool(Fest.valid(base)),"base record valid")
	var keys:Array=base.keys()
	keys.sort()
	var want:=["claimed","qualified","race","races","tours","year"]
	expect(keys==want,"record has exactly the documented keys")
	var r:=base.duplicate(true)
	r.erase("tours")
	check_invalid(r,"missing key")
	r=base.duplicate(true)
	r["extra_key"]=1
	check_invalid(r,"extra key")
	r=base.duplicate(true)
	r["year"]="one"
	check_invalid(r,"year string")
	r=base.duplicate(true)
	r["race"]=[]
	check_invalid(r,"race array")
	r=base.duplicate(true)
	r["races"]="x"
	check_invalid(r,"races string")
	r=base.duplicate(true)
	r["tours"]=5
	check_invalid(r,"tours int")
	r=base.duplicate(true)
	r["qualified"]=5
	check_invalid(r,"qualified int")
	r=base.duplicate(true)
	r["claimed"]=5
	check_invalid(r,"claimed int")
	if typeof(base.get("claimed"))==TYPE_ARRAY:
		r=base.duplicate(true)
		r["claimed"]=[A,A]
		check_invalid(r,"duplicate claimed")
		r=base.duplicate(true)
		r["claimed"]=[A]
		r["qualified"]=[A]
		check_invalid(r,"qualified and claimed overlap")
	r=base.duplicate(true)
	var race:Dictionary=r["race"]
	race["start"]=NAN
	check_invalid(r,"NaN start")
	r=base.duplicate(true)
	race=r["race"]
	race["start"]="soon"
	check_invalid(r,"string start")
	r=base.duplicate(true)
	race=r["race"]
	var crew:Dictionary=race["crew"]
	var mine:Dictionary=crew[A]
	if typeof(mine.get("beats"))==TYPE_ARRAY:
		mine["beats"]=[2,1,0]
		check_invalid(r,"beats not ascending")
		r=base.duplicate(true)
		race=r["race"]
		crew=race["crew"]
		mine=crew[A]
		mine["beats"]=[0,0,1]
		check_invalid(r,"beats duplicated")
	r=base.duplicate(true)
	race=r["race"]
	crew=race["crew"]
	mine=crew[A]
	mine["role"]="captain"
	check_invalid(r,"unknown role")
	r=base.duplicate(true)
	race=r["race"]
	crew=race["crew"]
	mine=crew[A]
	mine["hits"]=-1
	check_invalid(r,"negative hits")
	# oversized crew, two drummers
	var big:=new_rec()
	for i in range(8):
		J(big,IDS[i],s)
	expect(bool(Fest.valid(big)),"full crew record valid")
	r=big.duplicate(true)
	race=r["race"]
	crew=race["crew"]
	crew[IDS[8]]=(crew[IDS[0]] as Dictionary).duplicate(true)
	check_invalid(r,"crew over 8")
	var dr:=new_rec()
	J(dr,A,s,"drum")
	J(dr,B,s)
	expect(bool(Fest.valid(dr)),"drummer record valid")
	r=dr.duplicate(true)
	race=r["race"]
	crew=race["crew"]
	(crew[B] as Dictionary)["role"]="drum"
	check_invalid(r,"two drum roles")
	# bad identities, actions, args (valid record, unchanged)
	fails(base,"","join",s+5.0,"","empty identity join")
	fails(base,"","stroke",s+5.0,"left","empty identity stroke")
	fails(base,"","tour_start",s+5.0,"","empty identity tour")
	fails(base,"","claim",s+5.0,"","empty identity claim")
	fails(base," x","join",s+5.0,"","leading space identity")
	fails(base,"x ","join",s+5.0,"","trailing space identity")
	fails(base,B+" ","join",s+5.0,"","identity with trailing space")
	fails(base,B,"dance",s+5.0,"","unknown action")
	fails(base,B,"",s+5.0,"","empty action")
	fails(base,B,"join",s+5.0,"banana","bad join arg")
	fails(base,B,"join",s+5.0,"Paddle ","bad join arg spaces")
	fails(base,A,"stroke",s+5.0,"forward","bad stroke arg")
	fails(base,B,"claim",s+5.0,"","claim by outsider")
	expect(not okay(act(new_rec(),A,"join",OPEN,"drummer")),"fresh bad join arg")

func section_json()->void:
	var s:=OPEN
	var rec:=new_rec()
	J(rec,A,s)
	J(rec,B,s,"drum")
	play(rec,A,s,0,5)
	act(rec,B,"drum",bt(s,5),"")
	var parsed:Variant=JSON.parse_string(JSON.stringify(rec))
	expect(typeof(parsed)==TYPE_DICTIONARY,"JSON round trip parses")
	if typeof(parsed)!=TYPE_DICTIONARY:
		return
	var rl:Dictionary=parsed
	expect(bool(Fest.valid(rl)),"reloaded record valid")
	var t:=bt(s,5)+0.2
	var v1:Dictionary=vw(rec,A,t)
	var v2:Dictionary=vw(rl,A,t)
	expect(flag(v2,"valid"),"reloaded view valid")
	expect(num(sub(v1,"race"),"power")==num(sub(v2,"race"),"power"),"power equal after reload")
	expect(int(num(sub(v1,"race"),"crew_count"))==int(num(sub(v2,"race"),"crew_count")),"crew_count equal after reload")
	expect(int(num(sub(v1,"me"),"hits"))==int(num(sub(v2,"me"),"hits")),"hits equal after reload")
	expect(int(num(sub(v2,"me"),"hits"))==6,"reloaded hits 6")
	expect(flag(sub(v2,"me"),"submitted_this_beat"),"submitted flag survives reload")
	expect(txt(sub(v1,"me"),"message")==txt(sub(v2,"me"),"message"),"message survives reload")
	expect(txt(sub(v2,"race"),"phase")==txt(sub(v1,"race"),"phase"),"phase equal after reload")
	fails(rl,A,"stroke",bt(s,5)+0.1,"right","no double tap after reload")
	var rj:Dictionary=J(rl,A,t)
	expect(okay(rj) and flag(rj,"rejoined"),"rejoin after reload")
	expect(okay(st(rl,A,bt(s,6),"right")),"continue stroking after reload")
	expect(okay(act(rl,B,"drum",bt(s,6),"")),"drummer continues after reload")
	expect(play(rl,A,s,7,15)==9,"finish race after reload")
	var done:=s+30.0
	expect(flag(me(rl,A,done),"qualified"),"qualified after reload")
	var r:Dictionary=act(rl,A,"claim",done)
	expect(okay(r) and flag(r,"reward"),"claim after reload works")
	fails(rl,A,"claim",done,"","second claim after reload")
	# reload of a record with claim, then tour
	var again:Variant=JSON.parse_string(JSON.stringify(rl))
	if typeof(again)==TYPE_DICTIONARY:
		var rl2:Dictionary=again
		expect(bool(Fest.valid(rl2)),"claimed record reloads valid")
		expect(flag(me(rl2,A,done),"claimed"),"claimed survives reload")
		fails(rl2,A,"claim",done,"","claim still rejected after reload")
		expect(okay(act(rl2,C,"tour_start",done)),"tour on reloaded record")
		var tour_json:Variant=JSON.parse_string(JSON.stringify(rl2))
		if typeof(tour_json)==TYPE_DICTIONARY:
			var rl3:Dictionary=tour_json
			expect(bool(Fest.valid(rl3)),"tour record reloads valid")
			expect(okay(act(rl3,C,"tour_stroke",done+999.0,"left")),"tour continues after reload")
			expect(int(num(me(rl3,C,done),"tour_step"))==1,"tour step after reload")
	else:
		expect(false,"second JSON round trip parses")

func section_privacy()->void:
	var s:=OPEN
	var rec:=new_rec()
	for i in range(4):
		J(rec,IDS[i],s,"drum" if i==2 else "")
	play(rec,IDS[0],s,0,6)
	act(rec,IDS[2],"drum",bt(s,0),"")
	act(rec,IDS[4],"tour_start",s+5.0)
	var times:=[s,bt(s,3),s+30.0,YEAR+OPEN]
	for t in times:
		for id in IDS:
			var v:Dictionary=vw(rec,id,t)
			var js:String=JSON.stringify(v)
			var vs:String=var_to_str(v)
			for other in IDS:
				expect(js.find(other)==-1,"view json hides identity")
				expect(vs.find(other)==-1,"view str hides identity")
			expect(v.has("calendar") and v.has("valid") and v.has("course") and v.has("total_beats"),"view top-level keys")
			expect(int(num(v,"total_beats"))==16,"view total_beats 16")
			expect(v.has("race") and v.has("me"),"view has race and me")
			var rv:Dictionary=sub(v,"race")
			for key in ["active","phase","beat","countdown","side","segment","crew_count","seats_left","has_drummer","power","grade","grade_label"]:
				expect(rv.has(key),"race view has "+key)
			var mv:Dictionary=sub(v,"me")
			for key in ["in_race","role","hits","submitted_this_beat","last","message","touring","tour_step","tour_side","qualified","claimed","can_join","can_tour","can_claim"]:
				expect(mv.has(key),"me view has "+key)
	# record itself uses ids only as keys of crew/tour maps; apply results must not echo them
	var r:Dictionary=act(rec,IDS[5],"join",s+10.0)
	expect(JSON.stringify(r).find(IDS[5])==-1,"apply result hides identity")
	var rs:Dictionary=act(rec,IDS[0],"stroke",bt(s,7),"right")
	expect(JSON.stringify(rs).find(IDS[0])==-1,"stroke result hides identity")
	# source scan
	var path:="res://scripts/dragon_boat_festival.gd"
	var src:String=FileAccess.get_file_as_string(path)
	expect(src!="","script source readable")
	for bad in ["@","http","Users","password","token","secret",".tw"]:
		expect(src.find(bad)==-1,"source contains no '"+bad+"'")
	for id in IDS:
		expect(src.find(id)==-1,"source does not contain test id")
