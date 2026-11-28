extends SceneTree
## 府城七夕走位（小棠／阿澄）純規則測試：不依賴 world；時間與快照由測試傳入。
const P=preload("res://scripts/fucheng_qixi_procession.gd")
const R=preload("res://scripts/fucheng_qixi_day.gd")
const Street=preload("res://scripts/fucheng_blessing_street.gd")
const DAY:=1440.0
var checks:=0
var failures:=0

func expect(v:bool,m:String)->void:
	checks+=1
	if not v:
		failures+=1
		push_error("FAIL "+m)

func at(day:int,minute:float,year:int=1)->float:
	return float((year-1)*56+day)*DAY+minute

func snap(t:Variant,region:String="fucheng",view:Variant={"pick":""})->Dictionary:
	var s:={"region_id":region,"time":t}
	if view!=null:s[R.VIEW_KEY]=view
	return s

func cell_of(e:Dictionary)->Vector2i:
	return Vector2i(floori(e.position.x),floori(e.position.y))

func _init()->void:
	_routes()
	_shape_and_roles()
	_phases()
	_boundaries()
	_walk_safety()
	_separation()
	_reduced()
	_empty_cases()
	_determinism()
	print("FUCHENG_QIXI_PROCESSION checks=%d failures=%d exit=%d"%[checks,failures,1 if failures>0 or checks==0 else 0])
	quit(1 if failures>0 or checks==0 else 0)

func _routes()->void:
	expect(P.routes_safe(),"routes safe")
	for id in P.ORDER:
		expect(P.route_safe(id),"route safe "+id)
		var cells:Array=P.route_cells(id)
		expect(cells.size()==int(P.route_length(id))+1,"cell count matches length "+id)
		for c in cells:expect(not Street.blocked(c) and Street.paved(c),"paved, unblocked %s %s"%[id,c])
		var way:Array=P.route(id)
		for i in range(1,way.size()):expect(way[i].x==way[i-1].x or way[i].y==way[i-1].y,"axis aligned corner "+id)
		# first step stands under the stall; last step is beside the stage
		var stall:Vector2i=Street.SITES[P.ACTORS[id].stall_site]
		expect(way[0]==stall+Vector2i.LEFT and Street.land(stall),"starts beside stall "+id)
		var stage:Vector2i=Street.SITES.stage
		expect(absi(way[way.size()-1].x-stage.x)==1 and way[way.size()-1].y==stage.y,"ends at stage side "+id)
		# timing is strictly inside the open window, before the show and after
		var spec:Dictionary=P.ACTORS[id]
		var L:float=P.route_length(id)/P.SPEED
		expect(float(spec.out)+L<=float(R.SCENE_MINUTE) and float(spec.out)>=float(R.OPEN_MINUTE),"arrives before 17:30 "+id)
		expect(float(spec.back)>=float(R.SCENE_END) and float(spec.back)+L<float(R.CLOSE_MINUTE),"returns after 18:30 before closing "+id)
	expect(P.ACTORS.xiaotang.stall_site=="paper" and P.ACTORS.acheng.stall_site=="tea","stalls")
	expect(P.ACTORS.xiaotang.out!=P.ACTORS.acheng.out and P.ACTORS.xiaotang.back!=P.ACTORS.acheng.back,"independent schedules")
	var bad:=P.route("nobody")
	expect(bad.is_empty() and not P.route_safe("nobody"),"unknown route")

func _shape_and_roles()->void:
	var c:=P.cast(snap(at(27,1000.0)))
	expect(c.keys()==["xiaotang","acheng"],"keys")
	for id in c:
		var e:Dictionary=c[id]
		expect(e.keys().size()==5 and e.position is Vector2 and e.direction is Vector2i and e.walking is bool and e.name is String and e.role is String,"entry types "+id)
		expect(is_equal_approx(e.position.x-floorf(e.position.x),0.5) and is_equal_approx(e.position.y-floorf(e.position.y),0.5),"centered at stall "+id)
	expect(c.xiaotang.name==R.PROTAGONISTS[0].name and c.acheng.name==R.PROTAGONISTS[1].name,"names")
	# year parity: odd year Xiaotang leads, even year Acheng
	for y in [1,3,5]:
		var o:=P.cast(snap(at(27,1000.0,y)))
		expect(o.xiaotang.role==P.ROLE_PROTAGONIST and o.acheng.role==P.ROLE_FRIEND,"odd year roles %d"%y)
	for y in [2,4,6]:
		var e:=P.cast(snap(at(27,1000.0,y)))
		expect(e.acheng.role==P.ROLE_PROTAGONIST and e.xiaotang.role==P.ROLE_FRIEND,"even year roles %d"%y)
	expect(P.cast(snap(at(27,1000.0,1))).xiaotang.position==P.cast(snap(at(27,1000.0,2))).xiaotang.position,"positions do not depend on year")

func _phases()->void:
	var xs:=Vector2(26.5,27.5)
	var as_:=Vector2(35.5,27.5)
	for m in [900.0,960.0,1024.0]:
		var c:=P.cast(snap(at(27,m)))
		expect(c.xiaotang.position==xs and c.acheng.position==as_ and not c.xiaotang.walking and not c.acheng.walking,"at stalls %s"%m)
		expect(c.xiaotang.direction==Vector2i.DOWN,"faces visitors %s"%m)
	# stage sides during the show
	var s:=P.cast(snap(at(27,1080.0)))
	expect(s.xiaotang.position==Vector2(43.5,31.5) and s.acheng.position==Vector2(45.5,31.5),"stage sides during show")
	expect(not s.xiaotang.walking and not s.acheng.walking and s.xiaotang.direction==Vector2i(1,0) and s.acheng.direction==Vector2i(-1,0),"face the stage")
	expect(not Street.blocked(cell_of(s.xiaotang)) and not Street.blocked(cell_of(s.acheng)),"stage sides open")
	# after the show they go back
	var late:=P.cast(snap(at(27,1200.0)))
	expect(late.xiaotang.position==xs and late.acheng.position==as_ and not late.xiaotang.walking,"back at stalls")
	# catch-up: static by the stalls
	for m in [600.0,800.0,1019.0]:
		var cu:=P.cast(snap(at(28,m)))
		expect(cu.xiaotang.position==xs and cu.acheng.position==as_ and not cu.xiaotang.walking and not cu.acheng.walking,"catch-up static %s"%m)
		expect(P.cast(snap(at(28,m)),true)==cu,"catch-up identical when reduced %s"%m)
	# mid-walk phases
	var mid:=P.cast(snap(at(27,1035.0)))
	expect(mid.xiaotang.walking and mid.xiaotang.position!=xs,"xiaotang walking out")
	expect(mid.acheng.walking,"acheng walking out")
	var one:=P.cast(snap(at(27,1030.0)))
	expect(one.xiaotang.walking and not one.acheng.walking and one.acheng.position==as_,"independent departure")

func _boundaries()->void:
	var xs:=Vector2(26.5,27.5)
	var xt:Dictionary=P.ACTORS.xiaotang
	var at_out:=P.cast(snap(at(27,float(xt.out))))
	expect(at_out.xiaotang.position==xs and at_out.xiaotang.walking and at_out.xiaotang.direction==Vector2i(0,1),"departure instant begins walking")
	var before:=P.cast(snap(at(27,float(xt.out)-0.01)))
	expect(not before.xiaotang.walking and before.xiaotang.position==xs,"just before departure still")
	var L:float=P.route_length("xiaotang")/P.SPEED
	var arrive:=P.cast(snap(at(27,float(xt.out)+L)))
	expect(arrive.xiaotang.position==Vector2(43.5,31.5) and not arrive.xiaotang.walking,"arrival instant static")
	var near:=P.cast(snap(at(27,float(xt.out)+L-0.01)))
	expect(near.xiaotang.walking,"just before arrival walking")
	var back:=P.cast(snap(at(27,float(xt.back))))
	expect(back.xiaotang.position==Vector2(43.5,31.5) and back.xiaotang.walking and back.xiaotang.direction==Vector2i(0,-1),"departs at back minute")
	expect(not P.cast(snap(at(27,float(xt.back)-0.01))).xiaotang.walking,"still watching before departure")
	var home:=P.cast(snap(at(27,float(xt.back)+L)))
	expect(home.xiaotang.position==xs and not home.xiaotang.walking,"home at return end")
	expect(float(xt.back)>=float(R.SCENE_END),"never leaves before 18:30")
	# 17:30 and 18:29 are both at the sides
	expect(P.cast(snap(at(27,1050.0))).xiaotang.position==Vector2(43.5,31.5) and P.cast(snap(at(27,1050.0))).acheng.position==Vector2(45.5,31.5),"17:30 in place")
	expect(P.cast(snap(at(27,1109.0))).acheng.position==Vector2(45.5,31.5),"18:29 in place")
	# phase edges
	expect(P.cast(snap(at(27,899.0))).is_empty() and not P.cast(snap(at(27,900.0))).is_empty(),"opens 15:00")
	expect(not P.cast(snap(at(27,1289.0))).is_empty() and P.cast(snap(at(27,1290.0))).is_empty(),"closes 21:30")
	expect(P.cast(snap(at(28,599.0))).is_empty() and not P.cast(snap(at(28,600.0))).is_empty(),"catch-up opens")
	expect(not P.cast(snap(at(28,1019.0))).is_empty() and P.cast(snap(at(28,1020.0))).is_empty(),"catch-up closes")
	for d in [26,29]:expect(P.cast(snap(at(d,1000.0))).is_empty(),"day %d empty"%d)

func _walk_safety()->void:
	for y in [1,2]:
		var t:=at(27,900.0,y)
		while t<at(27,1290.0,y):
			var c:=P.cast(snap(t))
			for id in c:
				var cell:=cell_of(c[id])
				expect(Street.paved(cell) and not Street.blocked(cell),"sampled safe %s %s"%[id,t])
				expect(Street.SITES.values().find(cell)==-1,"not on a landmark %s"%id)
				# no diagonal motion: exactly one coordinate is at a tile center during walking
				var p:Vector2=c[id].position
				var on_x:=is_equal_approx(p.x-floorf(p.x),0.5)
				var on_y:=is_equal_approx(p.y-floorf(p.y),0.5)
				expect(on_x or on_y,"axis-aligned motion %s %s"%[id,t])
			t+=0.25

func _separation()->void:
	var t:=at(27,900.0)
	var nearest:=99.0
	while t<at(27,1290.0):
		var c:=P.cast(snap(t))
		var d:float=c.xiaotang.position.distance_to(c.acheng.position)
		nearest=minf(nearest,d)
		expect(cell_of(c.xiaotang)!=cell_of(c.acheng),"never share a cell %s"%t)
		t+=0.25
	expect(nearest>=1.0,"actors stay at least a tile apart (%s)"%nearest)
	var a:=P.route_cells("xiaotang")
	var b:=P.route_cells("acheng")
	for cell in a:expect(not b.has(cell),"routes do not overlap %s"%cell)

func _reduced()->void:
	var t:=900.0+27.0*DAY
	var prev:Dictionary={}
	var moves:=0
	while t<at(27,1290.0):
		var c:=P.cast(snap(t),true)
		for id in c:
			expect(not c[id].walking,"reduced never walking %s"%t)
			var p:Vector2=c[id].position
			expect(is_equal_approx(p.x-floorf(p.x),0.5) and is_equal_approx(p.y-floorf(p.y),0.5),"reduced stays on tile center")
		if not prev.is_empty() and prev!=c:moves+=1
		prev=c
		t+=0.25
	expect(moves==4,"reduced: exactly four waypoint jumps (%d)"%moves)
	var show:=P.cast(snap(at(27,1070.0)),true)
	expect(show.xiaotang.position==Vector2(43.5,31.5) and show.acheng.position==Vector2(45.5,31.5),"reduced shows stage pose")
	expect(P.cast(snap(at(27,1000.0)),true).xiaotang.position==Vector2(26.5,27.5),"reduced stall pose")
	expect(P.cast(snap(at(27,1070.0)),false)==show,"settled stage pose equals the walking one")
	var s0:=P.cast(snap(at(27,1070.0)))
	expect(P.cast(snap(at(27,1070.0)),true)==s0,"default is not reduced, settled poses agree")

func _empty_cases()->void:
	expect(P.cast({}).is_empty(),"empty snapshot")
	for region in ["home","madou","","fucheng "," Fucheng"]:
		expect(P.cast(snap(at(27,1000.0),region)).is_empty(),"wrong region '%s'"%region)
	expect(P.cast(snap(at(27,1000.0),"fucheng",null)).is_empty(),"no view")
	expect(P.cast(snap(at(27,1000.0),"fucheng",{})).is_empty(),"empty view")
	expect(P.cast(snap(at(27,1000.0),"fucheng","x")).is_empty(),"non-dictionary view")
	expect(P.cast({"region_id":"fucheng","time":at(27,1000.0)}).is_empty(),"missing view key")
	expect(P.cast({"region_id":"fucheng",R.VIEW_KEY:{"a":1}}).is_empty(),"missing time falls to day 0")
	for bad in ["x",null,NAN,-5.0,INF]:expect(P.cast(snap(bad)).is_empty(),"bad time %s"%str(bad))
	# only region_id, time and the own view are read: other keys change nothing
	var base:=snap(at(27,1000.0))
	var noisy:=base.duplicate(true)
	noisy["player"]={"x":1}
	noisy["fucheng_qixi_day"]={"cards":{"a":1}}
	noisy[R.PUBLIC_KEY]={"x":1}
	expect(P.cast(noisy)==P.cast(base),"unrelated keys ignored")
	# a different own-view content (picked, watched) does not move anyone
	var other:=snap(at(27,1000.0),"fucheng",{"pick":"tea","watched":true})
	expect(P.cast(other)==P.cast(base),"own view content does not matter")

func _determinism()->void:
	var s:=snap(at(27,1040.0,3))
	var first:=P.cast(s)
	var snapshot:=s.duplicate(true)
	for i in 5:expect(P.cast(s)==first,"repeatable %d"%i)
	expect(s==snapshot,"read only: snapshot not mutated")
	expect(P.cast(snap(at(27,1040.0,3)))==first,"same inputs, equal output for another peer")
	var f:=snap(at(27,1040.0,3)+0.0)
	expect(P.cast(f)==first,"float/int time identical")
	var i:=snap(int(at(27,1040.0,3)))
	expect(P.cast(i)==first,"int time identical")
	expect(P.cast(snap(at(27,1040.5)))!=P.cast(snap(at(27,1040.0))),"time moves the actors")
