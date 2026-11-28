extends SceneTree
const S=preload("res://scripts/xingang_tile_day.gd")
const Pottery=preload("res://scripts/xingang_pottery.gd")
const DAY:=1440.0
const YEAR:=56.0*1440.0
const MORNING:=2.0*DAY+600.0
const SHOW:=2.0*DAY+1020.0
const LATE_NIGHT:=2.0*DAY+1300.0
const REPLAY:=3.0*DAY+600.0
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

func _init()->void:
	var host_center:=Vector2(Pottery.HOST_CELL)+Vector2(0.5,0.5)
	expect(not Pottery.blocked(Pottery.HOST_CELL) and Pottery.HOST_CELL!=Pottery.SITES.kiln,"The host leaves the main kiln interaction tile walkable")
	expect(not Pottery.host_present({S.PUBLIC_KEY:S.shared_view({},SHOW-31.0)}),"The host has not arrived before the setup window")
	var waiting:={S.PUBLIC_KEY:S.shared_view({},SHOW-30.0)}
	expect(Pottery.host_present(waiting) and not waiting[S.PUBLIC_KEY].watching,"The host is available before opening")
	var opening:={S.PUBLIC_KEY:S.shared_view({},SHOW)}
	expect(Pottery.points(host_center,opening).get(Pottery.HOST_POINT)==host_center and opening[S.PUBLIC_KEY].gallery.is_empty(),"A visitor can reach the host before anyone submits a tile")
	expect(not Pottery.points(host_center+Vector2(3,0),opening).has(Pottery.HOST_POINT),"The host interaction has a limited reach")
	expect(not Pottery.host_present({S.PUBLIC_KEY:S.shared_view({},REPLAY)}),"Replay keeps the regular workshop layout")
	# contract
	expect(S.KEY=="xingang_tile_day" and S.ACTION=="xingang_tile_day","key action")
	expect(S.VIEW_KEY=="own_xingang_tile_day" and S.PUBLIC_KEY=="xingang_tile_day_public","view keys")
	expect(S.REWARD=="xingang_ceramic_plaque" and S.TITLE=="新港・陶彩日","reward title")
	expect(S.INVITE_DAY==1 and S.OPEN_FIRST==2 and S.OPEN_LAST==2 and S.REPLAY_FIRST==3 and S.REPLAY_LAST==3,"days")
	expect(S.OPEN_MINUTE==540 and S.CLOSE_MINUTE==1200 and S.SHOW_MINUTE==1020,"minutes")
	# calendar
	expect(S.calendar(DAY)["phase"]=="invite" and S.calendar(2.0*DAY-1.0)["phase"]=="invite","invite day")
	expect(S.calendar(2.0*DAY+539.0)["phase"]=="invite","before open")
	expect(S.calendar(2.0*DAY+540.0)["phase"]=="open","open")
	expect(S.calendar(2.0*DAY+1199.0)["phase"]=="open","open end")
	expect(S.calendar(2.0*DAY+1200.0)["phase"]=="closed","closed")
	expect(S.calendar(3.0*DAY+539.0)["phase"]=="closed","replay not yet")
	expect(S.calendar(3.0*DAY+540.0)["phase"]=="replay","replay")
	expect(S.calendar(3.0*DAY+1200.0)["phase"]=="closed","replay end")
	expect(S.calendar(4.0*DAY+600.0)["phase"]=="closed" and S.calendar(30.0*DAY)["phase"]=="closed","after")
	expect(S.calendar(YEAR+2.0*DAY+600.0)["phase"]=="open" and int(S.calendar(YEAR+2.0*DAY+600.0)["year"])==1,"year 1")
	expect(S.calendar(YEAR-1.0)["phase"]=="closed" and S.calendar(YEAR)["phase"]=="upcoming","year boundary")
	expect(S.calendar(-5.0)["phase"]=="upcoming" and S.calendar("x")["phase"]=="upcoming" and S.calendar(NAN)["phase"]=="upcoming","bad time")
	# validity
	expect(S.valid({}) and S.valid(S.fresh()),"legacy empty")
	expect(not S.valid(null) and not S.valid([]) and not S.valid("x"),"types")
	expect(not S.valid({"year":0}),"partial")
	var good:={"year":0,"tiles":{},"replay":{},"claimed":{}}
	expect(S.valid(good),"good")
	var x:=good.duplicate(true);x["extra"]=1
	expect(not S.valid(x),"extra key")
	x=good.duplicate(true);x["year"]=-1
	expect(not S.valid(x),"neg year")
	x=good.duplicate(true);x["year"]=1.5
	expect(not S.valid(x),"frac year")
	x=good.duplicate(true);x["year"]=100001
	expect(not S.valid(x),"huge year")
	x=good.duplicate(true);x["tiles"]={A:[0,3]}
	expect(not S.valid(x),"tile range")
	x=good.duplicate(true);x["tiles"]={A:[0]}
	expect(not S.valid(x),"tile size")
	x=good.duplicate(true);x["tiles"]={A:[0,"1"]}
	expect(not S.valid(x),"tile type")
	x=good.duplicate(true);x["replay"]={"":[0,0]}
	expect(not S.valid(x),"empty actor")
	x=good.duplicate(true);x["replay"]={" a":[0,0]}
	expect(not S.valid(x),"padded actor")
	x=good.duplicate(true);x["claimed"]={A:false}
	expect(not S.valid(x),"claimed false")
	x=good.duplicate(true);x["claimed"]={"a".repeat(129):true}
	expect(not S.valid(x),"long actor")
	x=good.duplicate(true);x["tiles"]={A:[1.0,2.0]}
	expect(S.valid(x),"float whole ok")
	var big:={}
	for i in 4097:big["p%d"%i]=[0,0]
	x=good.duplicate(true);x["tiles"]=big
	expect(not S.valid(x),"too many")
	expect(S.valid(good,0.0) and not S.valid({"year":1,"tiles":{},"replay":{},"claimed":{}},0.0),"future year")
	# submit shared
	var r:=S.apply({},A,"tile:1:2",MORNING)
	expect(r.ok and not r.reward,"submit")
	var rec:Dictionary=r.state
	expect(S.valid(rec) and rec["tiles"][A]==[1,2] and rec["replay"].is_empty(),"stored")
	expect(not S.apply(rec,A,"tile:0:0",MORNING).ok,"once")
	expect(S.apply(rec,A,"tile:0:0",MORNING).state==rec,"fail keeps state")
	expect(not S.apply({},A,"tile:0:0",2.0*DAY+539.0).ok,"too early")
	expect(not S.apply({},A,"tile:0:0",0.0).ok,"invite day")
	expect(not S.apply({},A,"tile:0:0",SHOW).ok,"after show")
	expect(not S.apply({},A,"tile:0:0",LATE_NIGHT).ok,"closed")
	expect(S.apply({},A,"tile:0:0",SHOW-1.0).ok,"just before show")
	for bad in ["tile:3:0","tile:0:3","tile:-1:0","tile:a:0","tile:01:0","tile:0","tile:0:0:0","tile::","claim ","Claim","","tile:0:0 ","bogus"]:
		expect(not S.apply({},A,bad,MORNING).ok,"bad extra "+bad)
	expect(not S.apply({},"",  "tile:0:0",MORNING).ok and not S.apply({},"x\ny","tile:0:0",MORNING).ok,"bad actor")
	expect(not S.apply({"year":0},A,"tile:0:0",MORNING).ok,"bad record")
	expect(not S.apply({"year":1,"tiles":{},"replay":{},"claimed":{}},A,"tile:0:0",MORNING).ok,"future record")
	# claim rules
	expect(not S.apply(rec,A,"claim",MORNING).ok,"claim before show")
	expect(not S.apply(rec,A,"claim",SHOW-1.0).ok,"claim before 17")
	expect(not S.apply(rec,B,"claim",SHOW).ok,"spectator claim")
	expect(not S.apply({},B,"claim",SHOW).ok,"empty claim")
	r=S.apply(rec,A,"claim",SHOW)
	expect(r.ok and r.reward and r.state["claimed"].has(A),"claim")
	expect(not S.apply(r.state,A,"claim",SHOW).ok,"claim once")
	expect(S.apply(rec,A,"claim",LATE_NIGHT).ok,"claim after close same day")
	expect(not S.apply(rec,A,"claim",4.0*DAY+600.0).ok,"claim closed later")
	var claimed:Dictionary=r.state
	# replay
	var rp:=S.apply(rec,B,"tile:2:0",REPLAY)
	expect(rp.ok and rp.state["replay"][B]==[2,0] and rp.state["tiles"]==rec["tiles"],"replay private, mosaic unchanged")
	expect(not S.apply(rp.state,B,"tile:1:1",REPLAY).ok,"replay once")
	expect(S.apply(rp.state,A,"tile:0:1",REPLAY).ok,"replay for contributor too")
	expect(S.view(rp.state,B,REPLAY).can_claim,"replay eligible")
	var rc:=S.apply(rp.state,B,"claim",REPLAY)
	expect(rc.ok and rc.reward,"replay claim")
	expect(not S.apply(rp.state,C,"claim",REPLAY).ok,"no replay no claim")
	expect(S.apply(rec,A,"claim",REPLAY).ok,"contributor claims on replay day")
	expect(not S.apply(rp.state,B,"claim",4.0*DAY+600.0).ok,"replay claim after window")
	expect(not S.apply(rp.state,B,"claim",3.0*DAY+1300.0).ok,"replay claim after close")
	# claimed once per lifetime across years, shared reset
	var y1:=YEAR+MORNING
	var nx:=S.apply(claimed,A,"tile:0:0",y1)
	expect(nx.ok and nx.state["year"]==1 and nx.state["tiles"].size()==1 and nx.state["claimed"].has(A),"rollover keeps claimed")
	expect(not S.apply(nx.state,A,"claim",YEAR+SHOW).ok,"lifetime once")
	expect(S.apply(nx.state,A,"tile:0:0",y1).ok==false,"resubmit year1")
	var nb:=S.apply(rec,B,"tile:0:0",y1)
	expect(nb.ok and nb.state["tiles"].size()==1 and nb.state["tiles"].has(B) and nb.state["replay"].is_empty(),"old year cleared")
	expect(S.apply(nb.state,B,"claim",YEAR+SHOW).ok,"year1 claim")
	expect(not S.apply(claimed,A,"tile:0:0",MORNING).ok and S.apply(claimed,A,"tile:0:0",MORNING).state==claimed,"already submitted state")
	# views
	var v:=S.view({},A,DAY)
	expect(v.phase=="invite" and v.year==0 and not v.watching and not v.can_submit and not v.can_claim and not v.claimed,"invite view")
	expect(v.own_tile==[] and v.gallery==[],"invite empty")
	v=S.view({},A,MORNING)
	expect(v.phase=="open" and v.can_submit and not v.watching,"open view")
	v=S.view(rec,A,MORNING)
	expect(not v.can_submit and v.own_tile==[1,2] and v.gallery==[],"hidden gallery before show")
	expect(not v.can_claim,"no claim before show")
	v=S.view(rec,A,SHOW)
	expect(v.watching and v.can_claim and not v.claimed and v.gallery==[[1,2]],"show view")
	v=S.view(rec,B,SHOW)
	expect(v.watching and not v.can_claim and not v.can_submit and v.own_tile==[] and v.gallery==[[1,2]],"spectator view")
	v=S.view(claimed,A,SHOW)
	expect(v.claimed and not v.can_claim,"claimed view")
	expect(not S.view(rec,A,"x" if false else -1.0).can_claim,"invalid time view")
	v=S.view(rp.state,B,REPLAY)
	expect(v.phase=="replay" and not v.can_submit and v.own_tile==[2,0] and v.gallery==[[1,2]] and not v.watching,"replay view")
	v=S.view(rec,C,REPLAY)
	expect(v.can_submit and v.own_tile==[] and not v.can_claim,"replay fresh")
	v=S.view(rec,A,REPLAY)
	expect(v.can_submit and v.own_tile==[1,2] and v.can_claim,"contributor replay view")
	v=S.view(rec,A,y1)
	expect(v.own_tile==[] and v.gallery==[] and v.can_submit,"next year view")
	v=S.view(rec,A,4.0*DAY+600.0)
	expect(v.phase=="closed" and v.gallery==[[1,2]] and not v.can_submit and not v.can_claim,"after view")
	expect(S.view(rec,"",SHOW).own_tile==[] and not S.view(rec,"",SHOW).can_claim,"invalid actor view")
	expect(S.view({"year":9},A,SHOW).gallery==[],"corrupt record view")
	# gallery projection: no identity, sorted by content
	var g:Dictionary=S.apply(S.apply(S.apply({},"zed","tile:2:2",MORNING).state,"amy","tile:0:1",MORNING).state,"bob","tile:0:0",MORNING).state
	var sv:=S.shared_view(g,SHOW)
	expect(sv.gallery==[[0,0],[0,1],[2,2]],"sorted gallery")
	var txt:=JSON.stringify(sv)
	expect(txt.find("zed")<0 and txt.find("amy")<0 and txt.find("bob")<0,"no identity")
	expect(sv.own_tile==[] and not sv.can_submit and not sv.can_claim and not sv.claimed and sv.watching,"shared flags")
	expect(S.shared_view(g,MORNING).gallery==[],"shared hidden")
	expect(not sv.has("tiles") and not sv.has("claimed_by"),"no raw")
	# focus and palettes
	expect(sv.palettes.size()==3 and sv.patterns.size()==3,"palettes patterns")
	var seen:={}
	for y in 6:
		var f:Dictionary=S.focus(y)
		expect(f.glaze>=0 and f.glaze<3 and f.pattern>=0 and f.pattern<3,"focus range")
		seen[str(f.glaze)+str(f.pattern)]=true
	expect(seen.size()>1,"focus varies")
	expect(S.view({},A,YEAR*2.0+MORNING).focus==S.focus(2) and S.focus(0)!=S.focus(1),"view focus by year")
	# json roundtrip
	var j:Variant=JSON.parse_string(JSON.stringify(rp.state))
	expect(S.valid(j) and S.view(j,B,REPLAY).own_tile==[2,0],"json")
	var jr:=S.apply(j,B,"claim",REPLAY)
	expect(jr.ok and S.valid(jr.state),"json apply")
	# input not mutated
	var snap:=rec.duplicate(true)
	S.apply(rec,B,"tile:0:0",MORNING);S.apply(rec,A,"claim",SHOW)
	expect(rec==snap,"input untouched")
	print("XINGANG_TILE_DAY_TESTS checks=%d failures=%d"%[checks,failures])
	quit(int(failures>0))
