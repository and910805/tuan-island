extends SceneTree
## Rule tests for res://scripts/nanliao_kite_day.gd（南寮風箏日），只透過公開介面。
const Kite=preload("res://scripts/nanliao_kite_day.gd")
const DAY:=1440.0
const YEAR:=56.0*1440.0
var checks:=0
var failures:=0

func expect(value:bool,message:String)->void:
	checks+=1
	if not value:
		failures+=1
		push_error("FAIL "+message)

func at(year:int,day:int,minute:float)->float:
	return float(year-1)*YEAR+float(day)*DAY+minute

func _init()->void:
	section_constants()
	section_calendar()
	section_wind()
	section_valid()
	section_flow()
	section_indoor()
	section_retry_and_phases()
	section_idempotent()
	section_replay()
	section_years()
	section_view()
	print("NANLIAO_KITE_DAY_TESTS checks=%d failures=%d"%[checks,failures])
	quit(int(failures>0 or checks==0))

func phase(t:float)->String:
	return str(Kite.calendar(t).phase)

func section_constants()->void:
	expect(Kite.ACTION=="nanliao_kite_day" and Kite.KEY=="nanliao_kite_day","action and key")
	expect(Kite.VIEW_KEY=="own_nanliao_kite_day","view key")
	expect(Kite.INVITE_DAY==14 and Kite.OPEN_DAY==15 and Kite.REPLAY_FIRST==16 and Kite.REPLAY_LAST==17,"zero-based days")
	expect(Kite.OPEN_MINUTE==540 and Kite.CLOSE_MINUTE==1200 and Kite.SHOW_MINUTE==1020,"minutes")
	expect(Kite.PATTERNS==["fish","bird","airship"],"patterns")

func section_calendar()->void:
	expect(phase(0.0)=="upcoming" and phase(at(1,13,1439.0))=="upcoming","before invitation day")
	expect(phase(at(1,14,0.0))=="invite" and phase(at(1,14,1439.0))=="invite","invitation day")
	expect(phase(at(1,15,0.0))=="invite" and phase(at(1,15,539.0))=="invite","open day before 09:00")
	expect(phase(at(1,15,540.0))=="open" and phase(at(1,15,1199.0))=="open","open 09:00 to 20:00")
	expect(phase(at(1,15,1200.0))=="closed" and phase(at(1,15,1439.0))=="closed","closed from 20:00")
	expect(phase(at(1,16,0.0))=="replay" and phase(at(1,17,1439.0))=="replay","replay days all day")
	expect(phase(at(1,18,0.0))=="closed" and phase(at(1,55,1439.0))=="closed","closed after replay")
	expect(phase(at(2,0,0.0))=="upcoming" and int(Kite.calendar(at(2,0,0.0)).year)==2,"year rolls over exactly at day 56")
	expect(int(Kite.calendar(at(1,55,1439.0)).year)==1,"last minute is still year 1")
	expect(Kite.calendar(at(3,15,540.0))=={"phase":"open","year":3},"calendar shape")
	expect(phase(-5.0)=="upcoming" and phase(NAN)=="upcoming","bad time is safe")
	expect(phase(at(1,15,540.9))=="open" and phase(at(1,15,539.9))=="invite","fractional minutes respect boundaries")

func section_wind()->void:
	var base:=at(1,15,540.0) # minute 540 is a multiple of 18
	for c in range(18):
		var expected:="lull" if c<7 else ("steady" if c<=13 else "gust")
		expect(Kite.wind_at(base+float(c),"clear")==expected,"open cycle position %d"%c)
	expect(Kite.wind_at(base+7.0,"clear")=="steady" and Kite.wind_at(base+13.99,"clear")=="steady","steady 7 through 13 inclusive")
	expect(Kite.wind_at(base+6.99,"clear")=="lull" and Kite.wind_at(base+14.0,"clear")=="gust","edges of steady")
	expect(Kite.wind_at(base+18.0+7.0,"clear")=="steady","cycle repeats every 18 minutes")
	for w in ["storm","rain"]:
		for c in range(18):
			expect(Kite.wind_at(base+float(c),w)=="gust","%s is always gust (%d)"%[w,c])
		expect(Kite.wind_at(at(1,16,10.0),w)=="gust","%s gusts in replay"%w)
		expect(Kite.wind_at(at(1,3,10.0),w)=="gust","%s gusts outside event days"%w)
	for w in ["clear","cloudy","snow","fog","","unknown"]:
		expect(Kite.wind_at(base+8.0,w)=="steady","%s uses the deterministic cycle"%w)
		expect(Kite.wind_at(base+8.0,w)==Kite.wind_at(base+8.0,w),"%s repeatable"%w)
	expect(Kite.wind_at(at(9,2,7.0),"clear")==Kite.wind_at(at(1,2,7.0),"clear"),"no hidden year dependence")
	expect(Kite.wind_at(-3.0,"clear")=="lull" and Kite.wind_at(NAN,"clear")=="lull","bad time is safe")

func section_valid()->void:
	var now:=at(2,15,600.0)
	expect(Kite.valid({},now),"empty record")
	expect(Kite.valid({"year":2,"pattern":"fish","history":[]},now),"chosen record")
	expect(Kite.valid({"year":2.0,"pattern":"bird","history":[{"year":1.0,"pattern":"fish","mode":"field"}]},now),"json floats ok")
	expect(Kite.valid({"year":2,"pattern":"bird","history":[{"year":2,"pattern":"bird","mode":"indoor"}]},now),"finished record")
	expect(not Kite.valid({"year":3,"pattern":"fish","history":[]},now),"future year rejected")
	expect(not Kite.valid({"year":2,"pattern":"kite","history":[]},now),"unknown pattern")
	expect(not Kite.valid({"year":2,"pattern":"fish"},now),"missing history")
	expect(not Kite.valid({"year":2,"pattern":"fish","history":[],"extra":1},now),"extra key")
	expect(not Kite.valid({"year":0,"pattern":"fish","history":[]},now),"year zero")
	expect(not Kite.valid({"year":1.5,"pattern":"fish","history":[]},now),"fractional year")
	expect(not Kite.valid({"year":2,"pattern":"fish","history":[{"year":2,"pattern":"bird","mode":"field"}]},now),"finished year pattern mismatch")
	expect(not Kite.valid({"year":2,"pattern":"fish","history":[{"year":1,"pattern":"fish","mode":"field"},{"year":1,"pattern":"bird","mode":"field"}]},now),"two rows same year")
	expect(not Kite.valid({"year":2,"pattern":"fish","history":[{"year":2,"pattern":"fish","mode":"field"},{"year":1,"pattern":"fish","mode":"field"}]},now),"history not increasing")
	expect(not Kite.valid({"year":2,"pattern":"fish","history":[{"year":1,"pattern":"fish","mode":"air"}]},now),"bad mode")
	expect(not Kite.valid({"year":2,"pattern":"fish","history":[{"year":1,"pattern":"fish","mode":"field","reward":true}]},now),"extra row key")
	expect(not Kite.valid("x",now) and not Kite.valid(null,now) and not Kite.valid([],now),"not a dictionary")

func steady_open()->float:
	return at(1,15,540.0+7.0)

func section_flow()->void:
	var t:=steady_open()
	var r:=Kite.apply({},"choose","bird",t,"clear")
	expect(r.ok and r.state=={"year":1,"pattern":"bird","history":[]},"choose from empty")
	expect(not r.has("reward"),"no reward field")
	var changed:=Kite.apply(r.state,"choose","airship",t,"clear")
	expect(changed.ok and changed.state.pattern=="airship","choose can be changed")
	var l:=Kite.apply(changed.state,"launch","",t,"clear")
	expect(l.ok and l.state=={"year":1,"pattern":"airship","history":[{"year":1,"pattern":"airship","mode":"field"}]},"launch in steady wind")
	expect(Kite.valid(l.state,t),"result is a valid record")
	var before:Dictionary=r.state.duplicate(true)
	Kite.apply(r.state,"launch","",t,"clear")
	expect(r.state==before,"apply does not mutate its input")
	expect(not Kite.apply({},"launch","",t,"clear").ok,"launch needs a pattern")
	expect(not Kite.apply({},"choose","kite",t,"clear").ok and not Kite.apply({},"choose","",t,"clear").ok,"bad pattern")
	expect(not Kite.apply(r.state,"launch","x",t,"clear").ok,"launch takes no argument")
	expect(not Kite.apply(r.state,"indoor","x",t,"storm").ok,"indoor takes no argument")
	expect(not Kite.apply(r.state,"fly","",t,"clear").ok,"unknown verb")

func section_indoor()->void:
	var t:=at(1,15,540.0) # lull minute
	var chosen:={"year":1,"pattern":"fish","history":[]}
	for w in ["storm","rain"]:
		var r:=Kite.apply(chosen,"indoor","",t,w)
		expect(r.ok and r.state.history==[{"year":1,"pattern":"fish","mode":"indoor"}],"indoor works in %s"%w)
		expect(Kite.apply(chosen,"launch","",t+7.0,w).ok==false,"%s never allows field launch"%w)
	expect(not Kite.apply(chosen,"indoor","",t+7.0,"clear").ok,"indoor refused in fair weather")
	expect(not Kite.apply({},"indoor","",t,"storm").ok,"indoor needs a chosen pattern")
	expect(not Kite.apply(chosen,"indoor","",at(1,15,100.0),"storm").ok,"indoor refused before opening")
	expect(not Kite.apply(chosen,"indoor","",at(1,15,1200.0),"storm").ok,"indoor refused after closing")
	expect(Kite.apply({"year":1,"pattern":"fish","history":[]},"indoor","",at(1,17,5.0),"rain").ok,"indoor works in replay")

func section_retry_and_phases()->void:
	var chosen:={"year":1,"pattern":"bird","history":[]}
	var base:=at(1,15,540.0)
	for c in [0,3,6,14,17]:
		var r:=Kite.apply(chosen,"launch","",base+float(c),"clear")
		expect(not r.ok and r.state==chosen,"no launch in lull/gust at %d, record untouched"%c)
	expect(Kite.apply(chosen,"launch","",base+25.0,"clear").ok,"retry after failures succeeds with no penalty")
	for t in [at(1,5,0.0),at(1,14,800.0),at(1,15,539.0),at(1,15,1200.0),at(1,18,0.0),at(2,0,0.0)]:
		expect(not Kite.apply({},"choose","fish",t,"clear").ok,"choose refused in %s"%phase(t))
		expect(not Kite.apply(chosen,"launch","",t+7.0,"clear").ok,"launch refused in %s"%phase(t))
	expect(not Kite.apply({"year":9,"pattern":"fish","history":[]},"choose","fish",steady_open(),"clear").ok,"future record refused")
	var bad:={"year":1}
	var r2:=Kite.apply(bad,"choose","fish",steady_open(),"clear")
	expect(not r2.ok and r2.state==bad,"invalid record is returned unchanged")

func section_idempotent()->void:
	var t:=steady_open()
	var done:Dictionary=Kite.apply({"year":1,"pattern":"fish","history":[]},"launch","",t,"clear").state
	for call in [["launch",""],["indoor",""],["choose","bird"]]:
		var r:=Kite.apply(done,call[0],call[1],t+18.0,"storm" if call[0]=="indoor" else "clear")
		expect(not r.ok and r.state==done,"%s after finishing changes nothing"%call[0])
		expect(not r.has("reward"),"no reward on repeat")
	expect(done.history.size()==1,"exactly one record this year")
	var again:=Kite.apply(done,"launch","",t+36.0,"clear")
	expect(again.state==done and Kite.history(done).size()==1,"repeat is idempotent")

func section_replay()->void:
	var base:=at(1,16,0.0)
	var lull:=0
	var steady:=0
	var gust:=0
	for c in range(18):
		match Kite.wind_at(base+float(c),"clear"):
			"lull":lull+=1
			"steady":steady+=1
			"gust":gust+=1
	expect(lull==4 and steady==12 and gust==2,"replay cadence is lighter but keeps all three winds")
	expect(Kite.wind_at(base+3.0,"clear")=="lull" and Kite.wind_at(base+4.0,"clear")=="steady","replay steady begins at 4")
	expect(Kite.wind_at(base+15.0,"clear")=="steady" and Kite.wind_at(base+16.0,"clear")=="gust","replay steady ends at 15")
	var chosen:={"year":1,"pattern":"bird","history":[]}
	expect(not Kite.apply(chosen,"launch","",base+1.0,"clear").ok,"replay still needs steady wind")
	expect(Kite.apply(chosen,"launch","",base+4.0,"clear").ok,"replay launch when steady")
	expect(Kite.apply({},"choose","fish",base,"clear").ok,"choose in replay")
	# A pattern picked on the open day carries to the replay in the same year.
	var picked:Dictionary=Kite.apply({},"choose","airship",steady_open(),"clear").state
	expect(Kite.view(picked,at(1,17,100.0),"clear").pattern=="airship","same-year choice carries into replay")

func section_years()->void:
	var y1:Dictionary=Kite.apply({"year":1,"pattern":"fish","history":[]},"launch","",steady_open(),"clear").state
	var t2:=at(2,15,540.0+7.0)
	expect(Kite.valid(y1,t2),"year-1 record valid in year 2")
	var v2:=Kite.view(y1,t2,"clear")
	expect(v2.pattern=="" and not v2.launched and v2.can_choose and not v2.can_launch,"new year starts fresh, no carried pattern")
	expect(v2.history.size()==1 and v2.history[0].year==1,"history survives rollover")
	var c2:=Kite.apply(y1,"choose","bird",t2,"clear")
	expect(c2.ok and c2.state.history.size()==1 and c2.state.year==2,"choose in year 2 keeps history")
	var l2:=Kite.apply(c2.state,"launch","",t2,"clear")
	expect(l2.ok and l2.state.history.size()==2 and l2.state.history[1].year==2,"one record per year")
	expect(not Kite.apply(l2.state,"launch","",t2,"clear").ok,"second launch same year refused")
	# Skipping years is allowed and rollover works in the replay of the following year.
	var l5:=Kite.apply(l2.state,"choose","fish",at(5,16,4.0),"clear")
	expect(l5.ok and Kite.apply(l5.state,"launch","",at(5,16,4.0),"clear").state.history.size()==3,"later year after a gap")
	expect(not Kite.apply(l2.state,"choose","fish",steady_open(),"clear").ok,"cannot go back to an earlier year")
	expect(Kite.history(l2.state)==l2.state.history,"history accessor")
	expect(Kite.history({"bad":1})==[],"history of bad record is empty")

func section_view()->void:
	var t:=steady_open()
	var v:=Kite.view({},t,"clear")
	var keys:=v.keys()
	keys.sort()
	expect(keys==["can_choose","can_launch","history","indoor","launched","pattern","phase","wind","year"],"view shape")
	expect(v.phase=="open" and v.year==1 and v.wind=="steady" and v.can_choose and not v.can_launch and not v.indoor,"fresh open view")
	var chosen:={"year":1,"pattern":"fish","history":[]}
	var vc:=Kite.view(chosen,t,"clear")
	expect(vc.pattern=="fish" and vc.can_launch and not vc.indoor and not vc.launched,"chosen and steady")
	expect(not Kite.view(chosen,at(1,15,540.0),"clear").can_launch,"lull blocks can_launch")
	var vs:=Kite.view(chosen,t,"storm")
	expect(vs.wind=="gust" and vs.indoor and not vs.can_launch and vs.can_choose,"storm offers indoor only")
	expect(not Kite.view({},t,"rain").indoor,"indoor needs a pattern")
	var done:Dictionary=Kite.apply(chosen,"launch","",t,"clear").state
	var vd:=Kite.view(done,t,"storm")
	expect(vd.launched and not vd.can_choose and not vd.can_launch and not vd.indoor,"finished view offers nothing")
	var closed:=Kite.view(chosen,at(1,15,1200.0),"clear")
	expect(closed.phase=="closed" and not closed.can_choose and not closed.can_launch and not closed.indoor,"closed view offers nothing")
	var vb:=Kite.view({"year":99,"pattern":"fish","history":[]},t,"storm")
	expect(not vb.can_choose and not vb.can_launch and not vb.indoor and vb.history==[],"invalid record gives nothing")
	expect(Kite.view("junk",t,"clear").pattern=="","non-dictionary tolerated")
