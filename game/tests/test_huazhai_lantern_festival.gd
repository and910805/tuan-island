extends SceneTree
## Regression suite for res://scripts/huazhai_lantern_festival.gd, tested only through its
## public contract: calendar, fresh, valid, view, apply, STOPS.
const Fest=preload("res://scripts/huazhai_lantern_festival.gd")
const DAY:=1440.0
const OPEN1:=9.0*1440.0+1080.0
const CLOSE1:=9.0*1440.0+1380.0
const SPRING11:=10.0*1440.0
const YEAR:=56.0*1440.0
const A:="stable-alpha-7f3q"
const B:="stable-beta-9k2m"
const G:="stable-gamma-1x8z"
var checks:=0
var failures:=0

func expect(value:bool,message:String)->void:
	checks+=1
	if not value:
		failures+=1
		push_error("FAIL "+message)

func finish()->void:
	print("HUAZHAI_LANTERN_FESTIVAL_TESTS checks=%d failures=%d"%[checks,failures])
	quit(int(failures>0 or checks==0))

## Runs apply, checks result shape, returns the result.
func act(rec:Dictionary,id:String,action:String,time:float,stop:int=-1,answer:int=-1)->Dictionary:
	var r:Variant=Fest.apply(rec,id,action,time,stop,answer)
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

## Expects failure and a byte-identical record.
func fails(rec:Dictionary,id:String,action:String,time:float,stop:int,answer:int,msg:String)->void:
	var before:PackedByteArray=var_to_bytes(rec)
	var r:Dictionary=act(rec,id,action,time,stop,answer)
	expect(not okay(r),msg+" fails")
	expect(var_to_bytes(rec)==before,msg+" leaves record unchanged")

func ok_join(rec:Dictionary,id:String,time:float,msg:String)->void:
	expect(okay(act(rec,id,"join",time)),msg)

func lit_ok(rec:Dictionary,id:String,stop:int,time:float,msg:String)->void:
	expect(okay(act(rec,id,"light",time,stop,stop)),msg)

func cal(t:float)->Dictionary:
	var c:Variant=Fest.calendar(t)
	if typeof(c)==TYPE_DICTIONARY:
		return c
	return {}

func phase(t:float)->String:
	return String(cal(t).get("phase",""))

func can_start(t:float)->bool:
	return bool(cal(t).get("can_start",false))

func _init()->void:
	section_old_save()
	section_calendar()
	section_years()
	section_duplicate_late()
	section_replay_alone()
	section_riddles()
	section_privacy()
	section_illegal()
	section_json()
	section_done_per_year()
	section_legacy_record()
	section_venue_phase()
	section_stall_contract()
	section_finale_linger()
	finish()

# 14. Public finale lingers 8 game minutes after 23:00 only from a fresh first public finale.
func section_finale_linger()->void:
	var t0:float=CLOSE1-1.0 # 22:59
	var rec:Dictionary={}
	ok_join(rec,A,OPEN1,"linger join")
	expect(not Fest.public_finale(rec,t0),"not public before any finale")
	expect(okay(act(rec,A,"finale",t0)) and Fest.valid(rec),"fresh first public finale at 22:59")
	expect(rec.size()==6 and float(rec.get("finale_at",-1.0))==t0,"durable finale_at stored")
	expect(Fest.public_finale(rec,t0) and Fest.public_finale(rec,CLOSE1-0.001),"public before 23:00")
	expect(Fest.public_finale(rec,CLOSE1),"still public at 23:00")
	expect(Fest.public_finale(rec,t0+8.0-0.001),"public just before exact 8")
	expect(not Fest.public_finale(rec,t0+8.0),"stops at exact 8 from start")
	expect(not Fest.public_finale(rec,t0+9.0),"stays stopped")
	expect(not Fest.public_finale(rec,t0-0.5),"The event cannot light before its recorded start")
	expect(not Fest.public_finale(rec,SPRING11),"replay day is not public")
	expect(not Fest.public_finale(rec,YEAR+OPEN1),"next year does not match")
	# Survives JSON; replays and later finishers never restart or move the stamp.
	var p:Variant=JSON.parse_string(JSON.stringify(rec))
	expect(p is Dictionary and Fest.valid(p) and Fest.public_finale(p,CLOSE1+5.0) and not Fest.public_finale(p,CLOSE1+7.5+0.5),"stamp survives JSON")
	var snap:Dictionary=rec.duplicate(true)
	expect(okay(act(rec,A,"finale",CLOSE1+3.0)) and rec==snap,"replay finale does not restart")
	ok_join(rec,B,OPEN1+2.0,"B joins")
	expect(okay(act(rec,B,"finale",CLOSE1-0.5)),"later public finisher")
	expect(float(rec.get("finale_at",-1.0))==t0 and not Fest.public_finale(rec,t0+8.0),"later finisher keeps first start")
	# Legacy four/five-key saves: no fictitious start.
	var l4:Dictionary={"year":1,"members":[A],"lit":[],"claimed":[A]}
	expect(Fest.public_finale(l4,OPEN1+5.0) and not Fest.public_finale(l4,CLOSE1) and not Fest.public_finale(l4,CLOSE1+1.0),"legacy four-key: no linger")
	var l5:Dictionary={"year":1,"members":[A],"lit":[],"claimed":[A],"done":[A]}
	expect(Fest.public_finale(l5,OPEN1+5.0) and not Fest.public_finale(l5,CLOSE1),"legacy five-key: no linger")
	expect(okay(act(l5,A,"finale",CLOSE1+1.0)) and not l5.has("finale_at"),"legacy replay writes no stamp")
	var l4b:Dictionary={"year":1,"members":[A,B],"lit":[],"claimed":[A]}
	expect(okay(act(l4b,B,"finale",t0)) and not l4b.has("finale_at") and not Fest.public_finale(l4b,CLOSE1),"legacy already-finished edition gets no stamp")
	# Old reward / replay-day first finale: no stamp and no linger.
	var rp:Dictionary={}
	ok_join(rp,A,SPRING11,"replay join")
	expect(okay(act(rp,A,"finale",SPRING11+1.0)) and not rp.has("finale_at"),"replay first finale writes no stamp")
	var ev:Dictionary={}
	ok_join(ev,A,OPEN1,"evening join")
	expect(okay(act(ev,A,"finale",CLOSE1+2.0)) and not ev.has("finale_at") and not Fest.public_finale(ev,CLOSE1+3.0),"after-23 finale never lights")
	# New edition clears the field.
	var ed:Dictionary=rec.duplicate(true)
	ok_join(ed,G,YEAR+OPEN1,"new edition join")
	expect(not ed.has("finale_at") and ed.size()==5 and Fest.valid(ed),"new edition clears finale_at")
	expect(not Fest.public_finale(ed,YEAR+CLOSE1),"new edition not public")
	# Invalid stamps are rejected and cannot light the field.
	var base:Dictionary={"year":1,"members":[A],"lit":[],"claimed":[A],"done":[A]}
	for bad:Variant in [NAN,INF,-INF,-1.0,"x",null,[],MAX_STAMP()]:
		var b:Dictionary=base.duplicate(true)
		b["finale_at"]=bad
		expect(not Fest.valid(b) and not Fest.public_finale(b,CLOSE1),"invalid stamp rejected: %s"%str(bad))
	var outside:Dictionary=base.duplicate(true)
	outside["finale_at"]=OPEN1-1.0
	expect(not Fest.valid(outside) and not Fest.public_finale(outside,CLOSE1),"stamp before 18:00 is invalid")
	outside["finale_at"]=CLOSE1+1.0
	expect(not Fest.valid(outside) and not Fest.public_finale(outside,CLOSE1+2.0),"stamp after 23:00 is invalid")
	outside["finale_at"]=SPRING11+1.0
	expect(not Fest.valid(outside) and not Fest.public_finale(outside,SPRING11+2.0),"replay-day stamp is invalid")
	var wrong_year:Dictionary=base.duplicate(true)
	wrong_year["finale_at"]=YEAR+CLOSE1-1.0
	expect(not Fest.valid(wrong_year) and not Fest.public_finale(wrong_year,YEAR+CLOSE1),"stamp from another year is invalid")
	var no_done:Dictionary={"year":1,"members":[A],"lit":[],"claimed":[],"done":[],"finale_at":t0}
	expect(not Fest.valid(no_done) and not Fest.public_finale(no_done,CLOSE1),"stamp without a finisher is invalid")
	expect(not Fest.valid({"year":1,"members":[A],"lit":[],"claimed":[A],"finale_at":t0}),"stamp without done invalid")
	expect(not Fest.public_finale(rec,NAN) and not Fest.public_finale(rec,INF),"non-finite time not public")
	# Stamped record keeps normal behavior elsewhere.
	fails(rec,G,"join",CLOSE1+1.0,-1,-1,"room does not reopen after 23:00")
	lit_ok(rec,B,2,CLOSE1+1.0,"member light after 23:00 still works")
	expect(Fest.valid(rec) and rec.has("finale_at"),"stamp kept after light")

func MAX_STAMP()->float:
	return 2.0e12

# 10. This year's finish (done) is separate from the lifetime keepsake claim.
func section_done_per_year()->void:
	var rec:Dictionary={}
	ok_join(rec,A,OPEN1,"A joins y1")
	expect(rec.size()==5 and (rec.get("done",[1]) as Array).is_empty(),"new record has five keys and nobody done")
	expect(not bool(Fest.view(rec,A,OPEN1).get("finished",true)),"joined but not finished")
	var r:Dictionary=act(rec,A,"finale",OPEN1+1.0)
	expect(okay(r) and bool(r.get("reward",false)),"y1 finale rewards")
	expect((rec.get("done",[]) as Array)==[A] and (rec.get("claimed",[]) as Array)==[A],"y1 finale marks done and claimed")
	expect(bool(Fest.view(rec,A,OPEN1+2.0).get("finished",false)),"view finished after finale")
	var snap:Dictionary=rec.duplicate(true)
	expect(okay(act(rec,A,"finale",SPRING11)) and rec==snap,"replaying a finished finale changes nothing")
	# Year 2: claimant rejoins; lifetime claim does not count as this year's finish.
	ok_join(rec,A,YEAR+SPRING11,"A rejoins in y2 replay")
	expect(int(rec.get("year",0))==2 and (rec.get("done",[1]) as Array).is_empty() and (rec.get("claimed",[]) as Array)==[A],"y2 reset clears done, keeps claimed")
	var v2:Dictionary=Fest.view(rec,A,YEAR+SPRING11+1.0)
	expect(bool(v2.get("claimed",false)) and not bool(v2.get("finished",true)),"y2 view: claimed lifetime, not finished this year")
	var r2:Dictionary=act(rec,A,"finale",YEAR+SPRING11+2.0)
	expect(okay(r2) and not bool(r2.get("reward",true)),"y2 finale gives no second keepsake")
	expect((rec.get("done",[]) as Array)==[A],"y2 finale marks this year's finish")
	expect(bool(Fest.view(rec,A,YEAR+SPRING11+3.0).get("finished",false)),"y2 finished after finale")
	expect(Fest.valid(rec),"y2 record valid")
	# done must be a subset of members, unique, non-empty strings.
	expect(not Fest.valid({"year":1,"members":[A],"lit":[],"claimed":[],"done":[B]}),"done outside members invalid")
	expect(not Fest.valid({"year":1,"members":[A],"lit":[],"claimed":[],"done":[A,A]}),"dup done invalid")
	expect(not Fest.valid({"year":1,"members":[A],"lit":[],"claimed":[],"done":"x"}),"done non-array invalid")
	expect(not Fest.valid({"year":1,"members":[A],"lit":[],"done":[]}),"done without claimed invalid")
	expect(Fest.valid({"year":1,"members":[A],"lit":[],"claimed":[],"done":[A]}),"done member valid")
	var parsed:Variant=JSON.parse_string(JSON.stringify(rec))
	expect(parsed is Dictionary and Fest.valid(parsed),"five-key record survives JSON")

# 11. Old four-key (batch 2) records stay valid and are upgraded on the next write.
func section_legacy_record()->void:
	var old:Dictionary={"year":1,"members":[A,B],"lit":[1],"claimed":[A]}
	expect(Fest.valid(old),"legacy four-key record valid")
	expect(bool(Fest.view(old,A,SPRING11).get("finished",false)),"legacy: year-1 claimant member counts as finished")
	expect(not bool(Fest.view(old,B,SPRING11).get("finished",true)),"legacy: unclaimed member not finished")
	var before:PackedByteArray=var_to_bytes(old)
	expect(okay(act(old,A,"finale",SPRING11)) and var_to_bytes(old)==before,"legacy replay finale of a finished member writes nothing")
	fails(old,G,"light",SPRING11,2,2,"legacy non-member light")
	expect(var_to_bytes(old)==before,"legacy record untouched by refusal")
	lit_ok(old,B,2,SPRING11,"legacy light upgrades")
	expect(old.size()==5 and (old.get("done",[]) as Array)==[A] and (old.get("lit",[]) as Array)==[1,2],"legacy upgraded with derived done")
	var r:Dictionary=act(old,B,"finale",SPRING11+1.0)
	expect(okay(r) and bool(r.get("reward",false)) and (old.get("done",[]) as Array)==[A,B],"upgraded record finishes B with first reward")
	var old2:Dictionary={"year":1,"members":[A],"lit":[],"claimed":[]}
	ok_join(old2,B,SPRING11,"legacy same-year join")
	expect(old2.size()==5 and (old2.get("done",[1]) as Array).is_empty(),"legacy join upgrades with empty done")
	var old3:Dictionary={"year":1,"members":[A],"lit":[3],"claimed":[A]}
	ok_join(old3,B,YEAR+OPEN1,"legacy y2 join resets")
	expect(old3.size()==5 and (old3.get("done",[1]) as Array).is_empty() and (old3.get("claimed",[]) as Array)==[A],"legacy year reset")

func venue(t:Variant,own:Dictionary,picnic:bool=true,region:String="home")->String:
	var snap:Dictionary={"region_id":region,"picnic":picnic,Fest.VIEW_KEY:own}
	if t!=null:snap["time"]=t
	return Fest.venue_phase(snap)

# 12. venue_phase: public prep/open; afterwards only own joined, unfinished, this year.
func section_venue_phase()->void:
	var rec:Dictionary={}
	expect(venue(8.0*DAY+10.0,Fest.view(rec,A,8.0*DAY+10.0))=="preparation","prep day public")
	expect(venue(OPEN1-1.0,Fest.view(rec,A,OPEN1-1.0))=="preparation","festival day afternoon preparation")
	expect(venue(OPEN1,Fest.view(rec,A,OPEN1))=="open","open night public for strangers")
	expect(venue(OPEN1,Fest.view(rec,A,OPEN1),false)=="","no venue before the picnic")
	expect(venue(OPEN1,Fest.view(rec,A,OPEN1),true,"lanyang")=="","no venue outside home")
	expect(venue(7.0*DAY,Fest.view(rec,A,7.0*DAY))=="","upcoming no venue")
	expect(venue(CLOSE1,Fest.view(rec,A,CLOSE1))=="","after 23:00 not public")
	expect(venue(SPRING11,Fest.view(rec,A,SPRING11))=="","replay not public")
	ok_join(rec,A,OPEN1,"A joins for venue")
	expect(venue(CLOSE1+10.0,Fest.view(rec,A,CLOSE1+10.0))=="open","joined unfinished keeps venue after 23:00")
	expect(venue(SPRING11,Fest.view(rec,A,SPRING11))=="open","joined unfinished replay venue")
	expect(venue(SPRING11,Fest.view(rec,B,SPRING11))=="","other player has no replay venue")
	expect(okay(act(rec,A,"finale",SPRING11)),"A finishes")
	expect(venue(SPRING11+1.0,Fest.view(rec,A,SPRING11+1.0))=="","finished player loses the replay venue")
	expect(venue(OPEN1+5.0,Fest.view(rec,A,OPEN1+5.0))=="open","the public night stays open after finishing")
	expect(venue(YEAR+2.0*DAY,Fest.view(rec,B,YEAR+2.0*DAY))=="","year 2 upcoming no venue")
	ok_join(rec,B,OPEN1+6.0,"B joins y1")
	expect(venue(YEAR+2.0*DAY,Fest.view(rec,B,YEAR+2.0*DAY))=="","last year's unfinished membership has no venue")
	# Year 2: past claimant rejoins in replay; lifetime claim does not hide the venue.
	ok_join(rec,A,YEAR+SPRING11,"A y2 replay join")
	expect(venue(YEAR+SPRING11+1.0,Fest.view(rec,A,YEAR+SPRING11+1.0))=="open","y2 claimant replay venue open until this year's finale")
	expect(okay(act(rec,A,"finale",YEAR+SPRING11+2.0)),"A y2 finale")
	expect(venue(YEAR+SPRING11+3.0,Fest.view(rec,A,YEAR+SPRING11+3.0))=="","y2 finished closes")
	# No time key: falls back to the view's calendar.
	expect(venue(null,Fest.view({},A,OPEN1))=="open","calendar fallback without time")
	expect(Fest.venue_phase({})=="","empty snapshot has no venue")
	expect(Fest.venue_phase({"picnic":true,"time":SPRING11,Fest.VIEW_KEY:"bad"})=="","bad view ignored")
	expect(Fest.venue_phase({"picnic":true,"time":SPRING11,Fest.VIEW_KEY:{"joined":true,"year":1.5,"finished":false}})=="","non-whole year ignored")

# 13. Stall contract constants.
func section_stall_contract()->void:
	expect(Fest.STALL_CELL==Vector2i(39,34),"stall cell")
	expect(Fest.STALL_OFFERS is Dictionary and Fest.STALL_OFFERS.size()>=2,"at least two offers")
	for id:Variant in Fest.STALL_OFFERS:
		expect(id is String and id!=Fest.KEEPSAKE,"offer id is a string and not the keepsake: %s"%str(id))
		var price:Variant=Fest.STALL_OFFERS[id]
		expect(price is int and int(price)>0,"offer price positive int: %s"%str(id))
	expect(not Fest.STALL_OFFERS.has(Fest.KEEPSAKE),"keepsake is not for sale")

# 1. Old empty save
func section_old_save()->void:
	expect(Fest.fresh()=={},"fresh is empty dictionary")
	expect(Fest.valid({}),"empty record valid")
	expect(Fest.valid(Fest.fresh()),"fresh valid")
	var rec:Dictionary=Fest.fresh()
	var v0:Dictionary=Fest.view(rec,A,0.0)
	expect(int(v0.get("year",-1))==0,"empty view year 0")
	expect(int(v0.get("guests",-1))==0,"empty view guests 0")
	expect((v0.get("lit",null) as Array).size()==0 if typeof(v0.get("lit",null))==TYPE_ARRAY else false,"empty view lit empty")
	expect(not bool(v0.get("can_join",true)),"empty view cannot join at time 0")
	expect(not bool(v0.get("joined",true)),"empty view not joined")
	var v1:Dictionary=Fest.view(rec,A,OPEN1)
	expect(bool(v1.get("can_join",false)),"empty view can join at open")
	expect(not bool(Fest.view(rec,"",OPEN1).get("can_join",true)),"empty identity cannot join in view")
	fails(rec,A,"light",OPEN1,1,1,"light on empty")
	fails(rec,A,"finale",OPEN1,-1,-1,"finale on empty")
	expect(rec=={},"empty record still empty")

# 2. Calendar boundaries
func section_calendar()->void:
	expect(phase(OPEN1-0.001)=="preparation","before 18:00 preparation")
	expect(not can_start(OPEN1-0.001),"no start before 18:00")
	expect(phase(OPEN1)=="open","18:00 open")
	expect(can_start(OPEN1),"start at 18:00")
	expect(phase(CLOSE1-0.001)=="open","just before 23:00 open")
	expect(phase(CLOSE1)=="after","23:00 after")
	expect(not can_start(CLOSE1),"no start at 23:00")
	expect(not bool(cal(CLOSE1).get("replay",true)),"no replay at 23:00 spring 10")
	expect(phase(SPRING11)=="after","spring 11 after")
	expect(bool(cal(SPRING11).get("replay",false)),"spring 11 replay")
	expect(can_start(SPRING11),"spring 11 can start")
	expect(phase(8.0*DAY)=="preparation","spring 9 preparation")
	expect(phase(9.0*DAY)=="preparation","spring 10 morning preparation")
	expect(phase(7.0*DAY)=="upcoming","spring 8 upcoming")
	expect(phase(0.0)=="upcoming","time zero upcoming")
	expect(not can_start(7.0*DAY),"upcoming cannot start")
	var last:Dictionary=cal(YEAR-0.01)
	expect(String(last.get("phase",""))=="after","last second year 1 after")
	expect(bool(last.get("replay",false)),"last second year 1 replay")
	expect(int(last.get("year",0))==1,"last second is year 1")
	var y2:Dictionary=cal(YEAR)
	expect(int(y2.get("year",0))==2,"year 2 begins")
	expect(String(y2.get("phase",""))=="upcoming","year 2 upcoming")
	expect(not bool(y2.get("replay",true)),"year 2 start no replay")
	for t in [-5.0,NAN,INF,-INF]:
		var c:Dictionary=cal(t)
		expect(int(c.get("year",0))==1 and String(c.get("phase",""))=="upcoming","bad time clamps to year 1 upcoming")
		expect(c.size()==4,"calendar has exactly four keys")
	var rec:Dictionary={}
	fails(rec,A,"join",OPEN1-0.001,-1,-1,"join before open")
	fails(rec,A,"join",CLOSE1,-1,-1,"join at close")
	ok_join(rec,A,OPEN1,"join at open")
	expect(rec.get("year",0)==1,"edition year 1")

# 3. Years
func section_years()->void:
	var rec:Dictionary={}
	ok_join(rec,A,OPEN1,"y1 join A")
	ok_join(rec,B,OPEN1+10.0,"y1 join B")
	lit_ok(rec,A,2,OPEN1+20.0,"y1 light 2")
	expect(okay(act(rec,A,"finale",OPEN1+30.0)),"y1 finale A")
	var y2open:float=YEAR+OPEN1
	ok_join(rec,B,y2open,"y2 join resets")
	expect(int(rec.get("year",0))==2,"record now year 2")
	expect((rec.get("members",[]) as Array)==[B],"members reset to joiner")
	expect((rec.get("lit",[1]) as Array).size()==0,"lit reset")
	expect((rec.get("claimed",[]) as Array)==[A],"claimed preserved")
	expect(Fest.valid(rec),"year 2 record valid")
	# Year 2 replay window creates an edition from an old record.
	var old:Dictionary={}
	ok_join(old,A,OPEN1,"old y1")
	ok_join(old,A,YEAR+10.0*DAY,"y2 replay creates edition")
	expect(int(old.get("year",0))==2,"replay edition year 2")
	var fresh:Dictionary={}
	ok_join(fresh,A,YEAR+10.0*DAY,"y2 replay on empty")
	expect(int(fresh.get("year",0))==2,"empty record year 2 edition")
	# Record from future year cannot join in earlier year.
	fails(rec,A,"join",OPEN1,-1,-1,"join with record year above calendar")
	fails(rec,A,"join",SPRING11,-1,-1,"join replay with record year above calendar")

# 4. Duplicate / late
func section_duplicate_late()->void:
	var rec:Dictionary={}
	ok_join(rec,A,OPEN1,"A joins")
	fails(rec,A,"join",OPEN1+5.0,-1,-1,"same identity rejoin")
	fails(rec,B,"join",CLOSE1,-1,-1,"late arrival at close")
	ok_join(rec,B,SPRING11,"late arrival at spring 11")
	expect(int(rec.get("year",0))==1,"late join stays year 1")
	expect((rec.get("members",[]) as Array)==[A,B],"late join appends")
	fails(rec,B,"join",SPRING11+1.0,-1,-1,"late duplicate")
	# Joined player acts after close, later days, and in year 2 upcoming.
	lit_ok(rec,A,1,CLOSE1+100.0,"light after close")
	lit_ok(rec,B,2,SPRING11+DAY,"light later day")
	expect(okay(act(rec,A,"finale",YEAR+1.0)),"finale in year 2 upcoming")
	lit_ok(rec,A,3,YEAR+2.0,"light in year 2 upcoming")
	expect((rec.get("lit",[]) as Array)==[1,2,3],"all three lit")
	var v:Dictionary=Fest.view(rec,A,YEAR+2.0)
	expect(bool(v.get("joined",false)),"A still joined in view")
	expect(not bool(v.get("can_join",true)),"cannot join upcoming year 2")

# 5. Replay alone
func section_replay_alone()->void:
	var rec:Dictionary={}
	ok_join(rec,A,SPRING11,"solo replay join")
	var r:Dictionary=act(rec,A,"finale",SPRING11+1.0)
	expect(okay(r) and bool(r.get("reward",false)),"solo finale rewards")
	var snap:Dictionary=rec.duplicate(true)
	var r2:Dictionary=act(rec,A,"finale",SPRING11+2.0)
	expect(okay(r2) and not bool(r2.get("reward",true)),"second finale no reward")
	expect(rec==snap,"second finale leaves record unchanged")
	expect((rec.get("claimed",[]) as Array)==[A],"claimed has A once")
	# Past claimant in year 2 gets no reward again.
	ok_join(rec,A,YEAR+10.0*DAY,"claimant joins year 2")
	var r3:Dictionary=act(rec,A,"finale",YEAR+10.0*DAY+1.0)
	expect(okay(r3) and not bool(r3.get("reward",true)),"year 2 finale no reward for claimant")

# 6. Riddles
func section_riddles()->void:
	expect(int(Fest.STOPS[1].get("answer",0))==1,"STOPS answer 1")
	expect(int(Fest.STOPS[2].get("answer",0))==2,"STOPS answer 2")
	expect(int(Fest.STOPS[3].get("answer",0))==3,"STOPS answer 3")
	var rec:Dictionary={}
	ok_join(rec,A,OPEN1,"A join")
	ok_join(rec,B,OPEN1,"B join")
	fails(rec,A,"light",OPEN1,1,2,"wrong answer")
	expect((rec.get("lit",[1]) as Array).size()==0,"wrong answer stores nothing")
	lit_ok(rec,A,1,OPEN1,"retry correct")
	fails(rec,A,"light",OPEN1,1,1,"same player same stop")
	fails(rec,B,"light",OPEN1,1,1,"other member same stop")
	fails(rec,G,"light",OPEN1,2,2,"non-member light")
	lit_ok(rec,B,3,OPEN1,"light 3 before 2")
	expect((rec.get("lit",[]) as Array)==[1,3],"lit sorted partial")
	lit_ok(rec,A,2,OPEN1,"light 2 last")
	expect((rec.get("lit",[]) as Array)==[1,2,3],"lit sorted [1,2,3]")
	var rec2:Dictionary={}
	ok_join(rec2,A,OPEN1,"A join rec2")
	lit_ok(rec2,A,3,OPEN1,"order 3")
	lit_ok(rec2,A,1,OPEN1,"order 1")
	lit_ok(rec2,A,2,OPEN1,"order 2")
	expect((rec2.get("lit",[]) as Array)==[1,2,3],"out of order lit sorted")
	expect(Fest.valid(rec2),"record valid after riddles")

# 7. Privacy
func section_privacy()->void:
	var rec:Dictionary={}
	ok_join(rec,A,OPEN1,"A join")
	ok_join(rec,B,OPEN1,"B join")
	lit_ok(rec,A,1,OPEN1,"A light")
	expect(okay(act(rec,B,"finale",OPEN1)),"B claims")
	var v:Dictionary=Fest.view(rec,G,OPEN1+1.0)
	expect(int(v.get("guests",-1))==2,"guests 2")
	expect(not bool(v.get("joined",true)),"gamma not joined")
	expect(not bool(v.get("claimed",true)),"gamma not claimed")
	expect(bool(v.get("can_join",false)),"gamma can join")
	var s:String=var_to_str(v)
	expect(s.find(A)==-1,"view hides alpha")
	expect(s.find(B)==-1,"view hides beta")
	expect(s.find("answer")==-1,"view has no answer")
	var va:Dictionary=Fest.view(rec,A,OPEN1+1.0)
	expect(var_to_str(va).find(B)==-1,"alpha view hides beta")
	expect(bool(va.get("joined",false)),"alpha joined")
	expect(not bool(va.get("claimed",true)),"alpha not claimed")
	expect(bool(Fest.view(rec,B,OPEN1+1.0).get("claimed",false)),"beta claimed")
	var rid:Variant=v.get("riddles",null)
	expect(typeof(rid)==TYPE_ARRAY and (rid as Array).size()==3,"three riddles")
	if typeof(rid)==TYPE_ARRAY and (rid as Array).size()==3:
		var first:Variant=(rid as Array)[0]
		if typeof(first)==TYPE_DICTIONARY:
			var fd:Dictionary=first
			expect(not fd.has("answer"),"riddle has no answer")
			expect(typeof(fd.get("choices",null))==TYPE_ARRAY,"riddle choices array")
			if typeof(fd.get("choices",null))==TYPE_ARRAY:
				var before:String=var_to_str(Fest.STOPS)
				(fd.get("choices") as Array).append("hack")
				fd["title"]="hacked"
				expect(var_to_str(Fest.STOPS)==before,"mutating view does not change STOPS")
				var v2:Dictionary=Fest.view(rec,G,OPEN1+1.0)
				expect(var_to_str(v2).find("hack")==-1,"second view unaffected")
		else:
			expect(false,"riddle entry is dictionary")
	# Lit stop reflected in riddles for alpha
	var found:=false
	for e in (Fest.view(rec,A,OPEN1).get("riddles",[]) as Array):
		if typeof(e)==TYPE_DICTIONARY and int((e as Dictionary).get("stop",0))==1:
			found=bool((e as Dictionary).get("lit",false))
	expect(found,"riddle 1 marked lit")

# 8. Illegal params
func section_illegal()->void:
	var rec:Dictionary={}
	ok_join(rec,A,OPEN1,"A join")
	fails(rec,A,"dance",OPEN1,-1,-1,"unknown action")
	fails(rec,"","join",OPEN1,-1,-1,"empty identity join")
	fails(rec,"","light",OPEN1,1,1,"empty identity light")
	fails(rec,"","finale",OPEN1,-1,-1,"empty identity finale")
	fails(rec," x","join",OPEN1,-1,-1,"padded identity join")
	fails(rec," x","finale",OPEN1,-1,-1,"padded identity finale")
	fails(rec,A+" ","light",OPEN1,1,1,"trailing space identity")
	for st in [0,4,-1]:
		fails(rec,A,"light",OPEN1,st,1,"light stop %d"%st)
	for an in [0,4,-1]:
		fails(rec,A,"light",OPEN1,1,an,"light answer %d"%an)
	fails(rec,B,"join",OPEN1,1,-1,"join with stop")
	fails(rec,B,"join",OPEN1,-1,1,"join with answer")
	fails(rec,A,"finale",OPEN1,1,-1,"finale with stop")
	fails(rec,A,"finale",OPEN1,-1,1,"finale with answer")
	# Invalid record shapes passed to apply
	var extra:Dictionary=rec.duplicate(true)
	extra["extra"]=1
	fails(extra,A,"light",OPEN1,1,1,"extra key record")
	var dup:Dictionary=rec.duplicate(true)
	dup["members"]=[A,A]
	fails(dup,A,"finale",OPEN1,-1,-1,"duplicate member record")
	var missing:Dictionary=rec.duplicate(true)
	missing.erase("claimed")
	fails(missing,B,"join",OPEN1,-1,-1,"missing key record")
	# valid() shapes
	var good:Dictionary={"year":1,"members":[A],"lit":[1,2],"claimed":[A]}
	expect(Fest.valid(good),"good record valid")
	expect(Fest.valid({"year":1.0,"members":[A],"lit":[2.0],"claimed":[]}),"JSON floats valid")
	expect(not Fest.valid(null),"null invalid")
	expect(not Fest.valid([]),"array invalid")
	expect(not Fest.valid("x"),"string invalid")
	expect(not Fest.valid({"year":0,"members":[A],"lit":[],"claimed":[]}),"year 0 invalid")
	expect(not Fest.valid({"year":1.5,"members":[A],"lit":[],"claimed":[]}),"year 1.5 invalid")
	expect(not Fest.valid({"year":"1","members":[A],"lit":[],"claimed":[]}),"year string invalid")
	expect(not Fest.valid({"year":1,"members":[A,A],"lit":[],"claimed":[]}),"dup members invalid")
	expect(not Fest.valid({"year":1,"members":[""],"lit":[],"claimed":[]}),"empty member invalid")
	expect(not Fest.valid({"year":1,"members":[A],"lit":[],"claimed":[""]}),"empty claimed invalid")
	expect(not Fest.valid({"year":1,"members":[A],"lit":[],"claimed":[A,A]}),"dup claimed invalid")
	expect(not Fest.valid({"year":1,"members":[A],"lit":[0],"claimed":[]}),"lit 0 invalid")
	expect(not Fest.valid({"year":1,"members":[A],"lit":[4],"claimed":[]}),"lit 4 invalid")
	expect(not Fest.valid({"year":1,"members":[A],"lit":[1,1],"claimed":[]}),"dup lit invalid")
	expect(not Fest.valid({"year":1,"members":[A],"lit":[2,1],"claimed":[]}),"unsorted lit invalid")
	expect(not Fest.valid({"year":1,"members":[A],"lit":[]}),"missing claimed invalid")
	expect(not Fest.valid({"year":1,"members":[A],"lit":[],"claimed":[],"x":1}),"extra key invalid")
	var probe:Dictionary={"year":1.0,"members":[A],"lit":[2.0],"claimed":[]}
	var pb:PackedByteArray=var_to_bytes(probe)
	Fest.valid(probe)
	expect(var_to_bytes(probe)==pb,"valid does not mutate")

# 9. JSON round trip
func section_json()->void:
	var rec:Dictionary={}
	ok_join(rec,A,OPEN1,"A join")
	ok_join(rec,B,OPEN1,"B join")
	lit_ok(rec,A,1,OPEN1,"light 1")
	expect(okay(act(rec,A,"finale",OPEN1)),"A claims")
	var parsed:Variant=JSON.parse_string(JSON.stringify(rec))
	expect(typeof(parsed)==TYPE_DICTIONARY,"json parses to dictionary")
	if typeof(parsed)!=TYPE_DICTIONARY:
		return
	var p:Dictionary=parsed
	expect(Fest.valid(p),"parsed record valid")
	lit_ok(p,B,2,OPEN1+100.0,"light on parsed record")
	expect(Fest.valid(p),"parsed record valid after light")
	var lit:Array=p.get("lit",[])
	expect(lit.size()==2 and int(lit[0])==1 and int(lit[1])==2,"parsed lit updated")
	fails(p,B,"light",OPEN1,2,2,"parsed duplicate light")
	var r:Dictionary=act(p,A,"finale",OPEN1)
	expect(okay(r) and not bool(r.get("reward",true)),"parsed finale no second reward")
	ok_join(p,G,SPRING11,"parsed late join")
	expect((p.get("members",[]) as Array).size()==3,"parsed members grew")
