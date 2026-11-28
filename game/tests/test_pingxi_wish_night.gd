extends SceneTree
## Rule tests for res://scripts/pingxi_wish_night.gd（平溪十分許願夜），只透過公開介面。
const Wish=preload("res://scripts/pingxi_wish_night.gd")
const DAY:=1440.0
const YEAR:=56.0*1440.0
const OPEN_DAY:=6.0*DAY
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
	section_show()
	section_valid()
	section_flow()
	section_failures()
	section_years()
	section_history_and_view()
	section_no_shared_state()
	print("PINGXI_WISH_NIGHT_TESTS checks=%d failures=%d"%[checks,failures])
	quit(int(failures>0 or checks==0))

func section_constants()->void:
	expect(Wish.ACTION=="pingxi_wish_night" and Wish.KEY==Wish.ACTION,"action and key ids")
	expect(Wish.VIEW_KEY=="own_pingxi_wish_night" and Wish.ALBUM_KEY=="own_pingxi_wish_album","view and album keys")
	expect(Wish.LAMP=="pingxi_wish_lamp" and Wish.LAMP_NAME=="十分紙燈","lamp ids")
	expect(Wish.INVITE_DAY==5 and Wish.OPEN_FIRST==6 and Wish.OPEN_LAST==6,"zero-based days")
	expect(Wish.OPEN_MINUTE==960 and Wish.CLOSE_MINUTE==1380 and Wish.SHOW_MINUTE==1140 and Wish.SHOW_DURATION==14,"minutes")
	expect(Wish.REPLAY_FIRST==7 and Wish.REPLAY_LAST==8,"replay days")

func phase(t:float)->String:
	return str(Wish.calendar(t).phase)

func section_calendar()->void:
	expect(phase(0.0)=="upcoming" and phase(at(1,4,1439.0))=="upcoming","before invite day")
	expect(phase(at(1,5,0.0))=="invite" and phase(at(1,5,1439.0))=="invite","invite day all day")
	expect(phase(at(1,6,0.0))=="invite" and phase(at(1,6,959.0))=="invite","open day before 16:00 still invite")
	expect(phase(at(1,6,960.0))=="open" and phase(at(1,6,1379.0))=="open","open 16:00 to 23:00")
	expect(phase(at(1,6,1380.0))=="closed","closed from 23:00")
	expect(phase(at(1,7,0.0))=="replay" and phase(at(1,8,1439.0))=="replay","replay days all day")
	expect(phase(at(1,9,0.0))=="closed" and phase(at(1,55,0.0))=="closed","closed after replay")
	expect(int(Wish.calendar(at(1,6,960.0)).year)==1 and int(Wish.calendar(at(2,6,960.0)).year)==2,"year numbering")
	expect(phase(at(2,6,960.0))=="open" and phase(at(3,7,10.0))=="replay","calendar repeats each year")
	expect(phase(-5.0)=="upcoming" and phase(NAN)=="upcoming" and phase(INF)!="","non-finite time is safe")

func section_show()->void:
	expect(Wish.show_progress(at(1,6,1139.0))==-1.0,"no show before 19:00")
	expect(Wish.show_progress(at(1,6,1140.0))==0.0,"show starts at 0")
	expect(absf(Wish.show_progress(at(1,6,1147.0))-0.5)<0.0001,"midway")
	var late:=Wish.show_progress(at(1,6,1153.99))
	expect(late>0.99 and late<1.0,"progress stays below 1")
	expect(Wish.show_progress(at(1,6,1154.0))==-1.0,"no show after 14 minutes")
	expect(Wish.show_progress(at(1,5,1140.0))==-1.0 and Wish.show_progress(at(1,7,1140.0))==-1.0,"only on open day")
	expect(Wish.show_progress(at(3,6,1145.0))==Wish.show_progress(at(1,6,1145.0)),"same every year")
	expect(Wish.show_progress(at(1,6,1145.0))==Wish.show_progress(at(1,6,1145.0)),"deterministic")
	expect(Wish.show_progress(NAN)==-1.0,"bad time gives -1")
	var last:=-1.0
	var rising:=true
	for step in range(0,14):
		var p:=Wish.show_progress(at(1,6,1140.0+float(step)))
		if p<=last and step>0:rising=false
		last=p
	expect(rising,"progress increases monotonically")

func section_valid()->void:
	var now:=at(1,6,1000.0)
	expect(Wish.valid({},now),"empty record valid")
	expect(Wish.valid({"year":1,"pattern":"plum","cards":[]},now),"chosen record valid")
	expect(Wish.valid({"year":1.0,"pattern":"star","cards":[{"year":1.0,"pattern":"star"}]},now),"integral floats accepted")
	expect(not Wish.valid({"year":1.5,"pattern":"plum","cards":[]},now),"fractional year rejected")
	expect(not Wish.valid({"year":1,"pattern":"moon","cards":[]},now),"unknown pattern rejected")
	expect(not Wish.valid({"year":0,"pattern":"plum","cards":[]},now),"year zero rejected")
	expect(not Wish.valid({"year":2,"pattern":"plum","cards":[]},now),"future year rejected")
	expect(not Wish.valid({"year":1,"pattern":"plum"},now),"missing cards rejected")
	expect(not Wish.valid({"year":1,"pattern":"plum","cards":[],"actor":"a"},now),"extra key rejected")
	expect(not Wish.valid({"year":true,"pattern":"plum","cards":[]},now),"bool year rejected")
	expect(not Wish.valid({"year":1,"pattern":"plum","cards":[{"year":1,"pattern":"star"}]},now),"finished pattern must match card")
	expect(not Wish.valid({"year":3,"pattern":"plum","cards":[{"year":2,"pattern":"star"},{"year":1,"pattern":"plum"}]},at(3,6,1000.0)),"cards must ascend")
	expect(not Wish.valid({"year":2,"pattern":"plum","cards":[{"year":2,"pattern":"plum"},{"year":2,"pattern":"plum"}]},at(2,6,1000.0)),"duplicate year rejected")
	expect(not Wish.valid({"year":1,"pattern":"plum","cards":[{"year":2,"pattern":"plum"}]},at(2,6,1000.0)),"card newer than record rejected")
	expect(not Wish.valid({"year":1,"pattern":"plum","cards":[{"year":1,"pattern":"plum","x":1}]},now),"card extra key rejected")
	expect(not Wish.valid({"year":1,"pattern":"plum","cards":["x"]},now),"bad card rejected")
	expect(not Wish.valid(null,now) and not Wish.valid([],now) and not Wish.valid("x",now),"non-dictionary rejected")
	var many:=[]
	for y in range(1,Wish.MAX_CARDS+2):many.append({"year":y,"pattern":"plum"})
	expect(not Wish.valid({"year":Wish.MAX_CARDS+1,"pattern":"plum","cards":many},at(Wish.MAX_CARDS+1,6,0.0)),"card count bounded")

func section_flow()->void:
	var t:=at(1,6,1000.0)
	var r:Dictionary={}
	var before:=Wish.apply(r,"paint","plum",at(1,6,959.0))
	expect(not before.ok and before.state=={},"cannot paint before open")
	var res:=Wish.apply(r,"paint","plum",t)
	expect(res.ok and not res.reward and res.state.pattern=="plum" and res.state.year==1,"paint chooses pattern")
	expect(r=={},"input never mutated")
	r=res.state
	res=Wish.apply(r,"paint","river",t)
	expect(res.ok and res.state.pattern=="river","motif toggles before release")
	res=Wish.apply(res.state,"paint","star",t)
	expect(res.ok and res.state.pattern=="star","toggle again")
	r=res.state
	var v:=Wish.view(r,t)
	expect(v.can_paint and not v.can_release and v.pattern=="star","before 19:00 cannot release")
	var early:=Wish.apply(r,"release","",at(1,6,1139.0))
	expect(not early.ok and early.state==r and not early.reward,"release blocked before 19:00")
	var relt:=at(1,6,1140.0)
	expect(Wish.view(r,relt).can_release,"release allowed at 19:00")
	var junk:=Wish.apply(r,"release","star",relt)
	expect(not junk.ok and junk.state==r,"release requires blank arg")
	var rel:=Wish.apply(r,"release","",relt)
	expect(rel.ok and rel.reward,"first release rewards")
	expect(rel.state.cards==[{"year":1,"pattern":"star"}],"card recorded")
	var vf:=Wish.view(rel.state,relt)
	expect(vf.finished and not vf.can_paint and not vf.can_release and vf.pattern=="star","finished view")
	var again:=Wish.apply(rel.state,"release","",relt)
	expect(not again.ok and not again.reward and again.state==rel.state,"no second release same year")
	var repaint:=Wish.apply(rel.state,"paint","plum",relt)
	expect(not repaint.ok and repaint.state==rel.state,"no paint after finish")
	expect(not Wish.apply(rel.state,"release","",at(1,7,5.0)).ok,"finished also blocks in replay")
	# replay: choice carried from the open day, release any time
	var rp:=Wish.apply({},"paint","river",at(1,6,1100.0))
	var rv:=Wish.view(rp.state,at(1,7,0.0))
	expect(rv.phase=="replay" and rv.pattern=="river" and rv.can_release and rv.can_paint,"choice carries to same-year replay")
	var rr:=Wish.apply(rp.state,"release","",at(1,7,0.0))
	expect(rr.ok and rr.reward and rr.state.cards[0].pattern=="river","replay release at midnight")
	var fresh:=Wish.apply({},"paint","plum",at(1,8,100.0))
	expect(fresh.ok,"paint during replay")
	expect(not Wish.apply({},"release","",at(1,7,0.0)).ok,"release needs a chosen pattern")
	expect(Wish.apply({},"release","",at(1,7,0.0)).message==Wish.NO_PATTERN,"no pattern message")
	expect(not Wish.apply(fresh.state,"release","",at(1,9,0.0)).ok,"closed after replay")
	expect(not Wish.apply(fresh.state,"release","",at(1,6,1380.0)).ok,"closed after 23:00")

func section_failures()->void:
	var t:=at(1,6,1200.0)
	var good:={"year":1,"pattern":"plum","cards":[]}
	for verb in ["", "Paint", "show", "paint ", "gift"]:
		var res:=Wish.apply(good,verb,"plum",t)
		expect(not res.ok and res.state==good and not res.reward,"bad verb '%s' changes nothing"%verb)
	for arg in ["", "Plum", "moon", "plum "]:
		var res:=Wish.apply(good,"paint",arg,t)
		expect(not res.ok and res.state==good,"bad pattern '%s' changes nothing"%arg)
	var bad:={"year":9,"pattern":"plum","cards":[]}
	var res:=Wish.apply(bad,"paint","star",t)
	expect(not res.ok and res.state==bad and res.message==Wish.BAD_RECORD,"invalid record untouched")
	expect(not Wish.apply({"year":1,"pattern":"x","cards":[]},"release","",t).ok,"invalid pattern record blocks release")
	var closed:=Wish.apply(good,"paint","star",at(1,20,0.0))
	expect(not closed.ok and closed.state==good,"closed phase changes nothing")
	var state_copy:=good.duplicate(true)
	Wish.apply(good,"release","",at(1,6,1200.0))
	expect(good==state_copy,"apply never mutates its input")
	var view_bad:=Wish.view({"year":9,"pattern":"plum","cards":[]},t)
	expect(not view_bad.can_paint and not view_bad.can_release and view_bad.pattern=="" and view_bad.history==[],"invalid record view is inert")
	expect(Wish.history({"year":1,"pattern":"bad","cards":[]})==[],"invalid history is empty")
	expect(Wish.history(null)==[],"null history is empty")

func section_years()->void:
	var raw:Dictionary={}
	var rewards:=0
	for y in range(1,5):
		var t:=at(y,6,1200.0)
		var res:=Wish.apply(raw,"paint",Wish.PATTERNS[(y-1)%3],t)
		expect(res.ok,"year %d paint"%y)
		expect(Wish.view(res.state,t).can_release,"year %d re-entry can release"%y)
		res=Wish.apply(res.state,"release","",t)
		expect(res.ok,"year %d release"%y)
		if res.reward:rewards+=1
		raw=res.state
		expect(Wish.valid(raw,t),"year %d record valid"%y)
	expect(rewards==1,"only first lifetime release rewards")
	expect(raw.cards.size()==4 and raw.year==4,"one card per year")
	var next:=at(5,6,1100.0)
	var v:=Wish.view(raw,next)
	expect(not v.finished and v.pattern=="" and v.can_paint and not v.can_release,"new year starts clean")
	expect(v.history.size()==4,"history persists across years")
	expect(Wish.valid(raw,next),"old record valid in later year")
	expect(not Wish.valid(raw,at(3,6,0.0)),"record from the future is invalid")
	# a lantern painted but never released in year 2 does not leak into year 3
	var painted:=Wish.apply({},"paint","star",at(2,6,1000.0))
	var y3:=Wish.view(painted.state,at(3,6,1000.0))
	expect(y3.pattern=="" and not y3.finished,"stale unreleased choice not carried to next year")
	var y3p:=Wish.apply(painted.state,"paint","plum",at(3,6,1000.0))
	expect(y3p.ok and y3p.state.year==3 and y3p.state.pattern=="plum","next year repaint")
	var late:=Wish.apply(y3p.state,"release","",at(3,7,0.0))
	expect(late.ok and late.reward,"first release ever still rewards after skipped year")

func section_history_and_view()->void:
	var raw:={"year":3,"pattern":"star","cards":[{"year":1.0,"pattern":"plum"},{"year":2,"pattern":"river"},{"year":3,"pattern":"star"}]}
	var h:=Wish.history(raw)
	expect(h.size()==3 and h[0].year==1 and h[1].pattern=="river" and h[2].year==3,"ordered entries")
	for e in h:
		expect(e.keys().size()==3 and e.has("year") and e.has("pattern") and e.has("story"),"history entry fields")
		expect(typeof(e.year)==TYPE_INT,"history year is int")
		expect(e.story is String and not e.story.is_empty(),"story is text")
	expect(h[0].story.contains("阿桂") and h[1].story.contains("老陳") and h[2].story.contains("小潔"),"hosts rotate by year")
	expect(h[0].story.contains("梅花") and h[1].story.contains("溪流") and h[2].story.contains("星星"),"story names motif")
	expect(Wish.history({"year":4,"pattern":"plum","cards":[{"year":1,"pattern":"plum"},{"year":4,"pattern":"plum"}]})[1].story.contains("阿桂"),"host cycle repeats")
	var t:=at(3,6,1200.0)
	var v:=Wish.view(raw,t)
	var keys:=v.keys()
	keys.sort()
	expect(keys==["can_paint","can_release","finished","history","host","pattern","phase","story","year"],"exact view fields")
	expect(v.host=="小潔" and v.year==3 and v.phase=="open" and v.finished,"view values")
	expect(v.history==h,"view history matches")
	expect(Wish.view({},at(1,6,1000.0)).host=="阿桂" and Wish.view({},at(2,6,1000.0)).host=="老陳","view host rotates")
	var invite:=Wish.view({},at(1,5,500.0))
	expect(invite.phase=="invite" and not invite.can_paint and not invite.can_release,"invite day cannot paint")
	expect(Wish.view({},at(1,6,1000.0)).story!=Wish.view({"year":1,"pattern":"plum","cards":[]},at(1,6,1000.0)).story,"story reflects chosen motif")
	var late:=Wish.view({},at(1,9,0.0))
	expect(late.phase=="closed" and not late.can_paint,"closed view")
	var json_round:Variant=JSON.parse_string(JSON.stringify(raw))
	expect(Wish.valid(json_round,t) and Wish.view(json_round,t)==v,"JSON round trip identical")

func section_no_shared_state()->void:
	var t:=at(1,6,1200.0)
	var a:Dictionary={}
	var b:Dictionary={}
	var ra:=Wish.apply(a,"paint","plum",t)
	var rb:=Wish.apply(b,"paint","river",t)
	expect(ra.state.pattern=="plum" and rb.state.pattern=="river","two players choose independently")
	var rel:=Wish.apply(ra.state,"release","",t)
	expect(rel.ok and rel.reward,"alice releases")
	var vb:=Wish.view(rb.state,t)
	expect(not vb.finished and vb.can_release and vb.pattern=="river","bob unaffected by alice")
	var rel_b:=Wish.apply(rb.state,"release","",t)
	expect(rel_b.ok and rel_b.reward,"bob gets his own first reward")
	expect(Wish.show_progress(at(1,6,1145.0))==Wish.show_progress(at(1,6,1145.0)),"show independent of records")
	expect(Wish.calendar(t)==Wish.calendar(t),"calendar is pure")
	var src:=FileAccess.get_file_as_string("res://scripts/pingxi_wish_night.gd")
	expect(not src.contains("static var") and not src.contains("Time.get") and not src.contains("randi") and not src.contains("randf"),"module keeps no global state, clock or randomness")
