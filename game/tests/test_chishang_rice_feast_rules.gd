extends SceneTree
const S=preload("res://scripts/chishang_rice_feast.gd")
const DAY:=1440.0
const YEAR:=56.0*1440.0
const OPEN:=40.0*DAY+600.0
const SHOW:=40.0*DAY+1050.0
const MAKEUP:=41.0*DAY+600.0
const A:="a"
const B:="b"
var checks:=0
var failures:=0

func expect(v:bool,m:String)->void:
	checks+=1
	if not v:
		failures+=1
		push_error("FAIL "+m)

func step(rec:Dictionary,t:String,time:float,verb:String,arg:String="")->Dictionary:
	return S.apply(rec,t,time,verb,arg)

func near(a:Vector2,b:Vector2,eps:=1e-6)->bool:
	return a.distance_to(b)<=eps

func center(c:Vector2i)->Vector2:
	return Vector2(c)+Vector2(0.5,0.5)

func safe_cell(c:Vector2i)->bool:
	if S.VALLEY.blocked(c) or not S.VALLEY.land(c):return false
	if S.VALLEY.IRRIGATION.has_point(c) and S.VALLEY.tile(c)!="bridge":return false
	for r:Rect2i in S.HOST_ROUTE_DECOR:
		if r.has_point(c):return false
	return true

func host_route_checks()->void:
	var st:=S.host_stations()
	expect(st.size()==3 and st[0]==Vector2i(36,25) and st[1]==Vector2i(46,31) and st[2]==Vector2i(52,30),"stations unchanged")
	var sched:=[S.host_schedule(0),S.host_schedule(1)]
	for y in 2:
		var legs:Array=sched[y]
		expect(legs.size()==2,"two legs y%d"%y)
		for i in legs.size():
			var cells:Array=legs[i].cells
			var ok:bool=cells[0]==st[i] and cells[-1]==st[i+1]
			var crosses:=false
			for k in cells.size():
				ok=ok and safe_cell(cells[k]) and (k==0 or (cells[k]-cells[k-1]).length_squared()==1)
				crosses=crosses or S.VALLEY.IRRIGATION.has_point(cells[k])
			expect(ok,"leg %d y%d orthogonal and collision-free"%[i,y])
			expect(crosses==(i==0),"only thresh->kitchen crosses canal, on a bridge y%d"%y)
			expect(is_equal_approx(float(legs[i].arrive)-float(legs[i].depart),float(cells.size()-1)*S.STEP_MINUTES),"leg %d y%d duration=steps*1.5"%[i,y])
			expect(legs[i].depart>float(S.OPEN_MINUTE) and legs[i].arrive==[840,S.SHOW_MINUTE][i],"leg %d y%d window"%[i,y])
		expect(legs[1].depart>float(legs[0].arrive),"legs do not overlap y%d"%y)
	for i in 2:
		var a:Array=sched[0][i].cells
		var b:Array=sched[1][i].cells
		var shared:=0
		for c in a:shared+=int(b.has(c))
		expect(shared*2<mini(a.size(),b.size()),"leg %d routes visibly distinct (shared=%d)"%[i,shared])
	expect(sched[0]==S.host_schedule(2) and sched[1]==S.host_schedule(3),"routes alternate with host")
	# Sampled poses for both years on the event day and the makeup day.
	for base in [40.0*DAY,40.0*DAY+YEAR,41.0*DAY,41.0*DAY+YEAR]:
		var close:=float(S.CLOSE_MINUTE) if fmod(base,YEAR)==40.0*DAY else float(S.MAKEUP_CLOSE_MINUTE)
		var y:=int(base/YEAR)
		expect(S.host_pose(base+539.9).is_empty() and S.host_pose(base+close).is_empty() and S.host_cell(base+close)==Vector2i(-1,-1),"closed empty %.0f"%base)
		expect(S.host_pose(base+539.9,true).is_empty(),"closed empty reduced")
		var prev:Dictionary={}
		var ok:=true
		var orth:=true
		var red_ok:=true
		var m:=540.0
		while m<close:
			var p:=S.host_pose(base+m)
			var pos:Vector2=p.position
			var f:Vector2i=p.facing
			orth=orth and f.length_squared()==1 and (is_equal_approx(fposmod(pos.x,1.0),0.5) or is_equal_approx(fposmod(pos.y,1.0),0.5))
			ok=ok and safe_cell(S.host_cell(base+m)) and Vector2i(pos.floor())==S.host_cell(base+m)
			if not prev.is_empty():ok=ok and (prev.position as Vector2).distance_to(pos)<=0.25/S.STEP_MINUTES+1e-5
			var r:=S.host_pose(base+m,true)
			red_ok=red_ok and not r.walking and st.has(Vector2i((r.position as Vector2).floor())) and near(r.position,center(Vector2i((r.position as Vector2).floor())))
			if not p.walking:red_ok=red_ok and r==p
			prev=p
			m+=0.25
		expect(ok,"continuous collision-free path %.0f"%base)
		expect(orth,"orthogonal facing and lane %.0f"%base)
		expect(red_ok,"reduced only ever holds a station %.0f"%base)
		expect(S.host_cell(base+600.0)==st[0] and S.host_cell(base+840.0)==st[1] and S.host_cell(base+1050.0)==st[2],"landmarks by 14:00/17:30 %.0f"%base)
		for i in 2:
			var leg:Dictionary=S.host_schedule(y)[i]
			var cells:Array=leg.cells
			var dep:=float(base)+float(leg.depart)
			var arr:=float(base)+float(leg.arrive)
			var before:=S.host_pose(dep-0.5)
			expect(not before.walking and near(before.position,center(st[i])),"stationary before leg %d"%i)
			expect(near(S.host_pose(dep).position,center(st[i])) and near(S.host_pose(dep+1e-4).position,center(st[i]),1e-3),"continuous at depart %d"%i)
			var mid:=S.host_pose(dep+0.75)
			expect(mid.walking and mid.facing==cells[1]-cells[0] and near(mid.position,(center(cells[0])+center(cells[1]))*0.5),"walking half a cell %d"%i)
			expect(near(S.host_pose(arr-1e-4).position,center(st[i+1]),1e-3),"continuous at arrive %d"%i)
			var at:=S.host_pose(arr)
			expect(not at.walking and near(at.position,center(st[i+1])) and at.facing==cells[-1]-cells[-2],"arrival pose %d"%i)
			var red_mid:=S.host_pose(arr-0.01,true)
			expect(not red_mid.walking and near(red_mid.position,center(st[i])),"reduced holds previous station %d"%i)
			expect(S.host_pose(arr,true)==at,"reduced exact arrival %d"%i)
	expect(S.host_pose(OPEN)==S.host_pose(OPEN) and S.host_pose(OPEN).facing==S.HOST_IDLE_FACING,"deterministic idle")
	expect(S.host_pose("x").is_empty() and S.host_pose(NAN).is_empty(),"bad time closed")

func _init()->void:
	expect(S.calendar(39.0*DAY)["phase"]=="invite" and S.calendar(40.0*DAY+539.0)["phase"]=="waiting","invite/waiting")
	expect(S.calendar(OPEN)["phase"]=="open" and S.calendar(40.0*DAY+1260.0)["phase"]=="closed","open/close")
	expect(S.calendar(MAKEUP)["phase"]=="makeup" and S.calendar(41.0*DAY+1080.0)["phase"]=="closed","makeup")
	expect(S.calendar(OPEN)["host"]!=S.calendar(OPEN+YEAR)["host"] and S.calendar(OPEN)["host"]==S.calendar(OPEN+2.0*YEAR)["host"],"alternating hosts")
	var rec:=S.fresh()
	expect(not step(rec,A,OPEN,"cook","free").ok and not step(rec,A,39.0*DAY,"thresh").ok,"order and phase")
	var r:=step(rec,A,OPEN,"thresh")
	expect(r.ok and not step(r.record,A,OPEN,"thresh").ok and rec==S.fresh(),"one thresh, input untouched")
	var names:={}
	for arg in S.COOK_ARGS:
		var t:=step(S.fresh(),A,OPEN,"thresh")
		var c:=step(t.record,A,OPEN,"cook",arg)
		expect(c.ok and c.consume==("" if arg=="free" else arg),"cook "+arg)
		names[S.view(c.record,A,OPEN)["dish_name"]]=true
	expect(names.size()==3,"distinct dish names")
	rec=r.record
	expect(not step(rec,A,OPEN,"cook","tea").ok and not step(rec,A,OPEN,"cook").ok,"bad cook arg")
	var cook:=step(rec,A,OPEN,"cook","egg")
	expect(cook.ok and not step(cook.record,A,OPEN,"cook","free").ok,"one cook")
	rec=cook.record
	expect(not step(rec,A,OPEN,"watch").ok and not step(rec,A,OPEN,"claim").ok,"no show yet / not qualified")
	var w:=step(rec,A,SHOW,"watch")
	expect(w.ok and not step(w.record,A,SHOW,"watch").ok and S.view(w.record,A,SHOW)["clips"]==2,"watch")
	var cl:=step(w.record,A,SHOW,"claim")
	expect(cl.ok and cl.give=={"item":S.REWARD,"count":1},"claim gives")
	expect(not step(cl.record,A,SHOW+YEAR,"claim").ok,"lifetime once")
	var vis:=step(cl.record,B,SHOW,"watch")
	expect(vis.ok and not step(vis.record,B,SHOW,"claim").ok and S.view(vis.record,B,SHOW)["clips"]==1,"visitor watch only")
	expect(not S.view(vis.record,B,SHOW).has("cards") and S.view(vis.record,B,SHOW)["dish"]=="","own view private")
	var j:Variant=JSON.parse_string(JSON.stringify(cl.record))
	expect(S.valid(j) and step(j,B,SHOW,"watch").ok,"json round trip")
	var y2:=step(cl.record,A,OPEN+YEAR,"thresh")
	expect(y2.ok and S.view(y2.record,A,OPEN+YEAR)["claimed"] and not S.view(y2.record,A,OPEN+YEAR)["attended"],"annual card rolls, claim kept")
	expect(S.valid(y2.record) and S.view(y2.record,A,OPEN+YEAR).history[0].year==0,"Previous year is kept in the personal journal")
	expect(S.view(y2.record,B,OPEN+YEAR).history.is_empty(),"Earlier entries stay private")
	var later:=step(w.record,A,OPEN+YEAR,"thresh")
	expect(later.ok and step(later.record,A,OPEN+YEAR,"claim").ok,"Starting another year does not erase an unclaimed basket")
	expect(not step(cl.record,A,OPEN-YEAR,"thresh").ok,"future record")
	expect(step(S.fresh(),A,MAKEUP,"thresh").ok and not step(S.fresh(),A,41.0*DAY+1100.0,"thresh").ok,"makeup window")
	expect(not S.valid({}) and not S.valid({"cards":{"":{}},"claimed":{}}) and not step({"x":1},A,OPEN,"thresh").ok,"shape")
	host_route_checks()
	print("CHISHANG_RICE_FEAST_RULES_TESTS checks=%d failures=%d"%[checks,failures])
	quit(int(failures>0))
