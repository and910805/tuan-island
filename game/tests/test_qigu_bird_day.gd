extends SceneTree
const S=preload("res://scripts/qigu_bird_day.gd")
const Wetland=preload("res://scripts/qigu_wetland.gd")
const DAY:=1440.0
const YEAR:=56.0*1440.0
const SHOW:=40.0*DAY+1020.0
const A:="guest-a"
const B:="guest-b"
var checks:=0
var failures:=0

func expect(v:bool,m:String)->void:
	checks+=1
	if not v:
		failures+=1
		push_error("FAIL "+m)

func obs(rec:Variant,id:String,i:int,t:float,rain:=false,year:=0)->Dictionary:
	return S.apply(rec,id,"observe:%d:%d"%[i,S.answer(i,year)],t,rain)

func test_route()->void:
	var start:=Vector2i(Wetland.ARRIVAL.floor())
	for site:String in Wetland.ORDER:
		var path:=Wetland.walk_route(start,site)
		expect(not path.is_empty() and path.front()==start and path.back()==Wetland.SITES[site],"route reaches "+site)
		for i in path.size():
			expect(not Wetland.blocked(path[i]) and Wetland.on_trail(path[i]),"arrival route stays on the trail or boardwalk")
			if i>0:expect(path[i].distance_squared_to(path[i-1])==1,"route only takes cardinal steps")
	var grass_path:=Wetland.walk_route(Vector2i(16,26),"deck")
	expect(not grass_path.is_empty() and grass_path.back()==Wetland.SITES.deck,"players off the trail can still find the viewing deck")
	expect(Wetland.walk_route(Wetland.LAGOON.position,"deck").is_empty(),"the route cannot start in the lagoon")
	expect(Wetland.walk_route(start,"unknown").is_empty(),"invalid stops do not produce a route")
	expect(Wetland.route_target({})=="board","without festival access follow the meeting marker")
	var noon:=40.0*DAY+600.0
	var record:Dictionary={}
	for site in ["scope0","scope1","scope2"]:
		var view:=S.view(record,A,noon,false)
		expect(Wetland.route_target({S.VIEW_KEY:view})==site,"route picks the first unresolved shared observation")
		record=obs(record,A,view.marks.find(false),noon).state
	expect(Wetland.route_target({S.VIEW_KEY:S.view(record,A,noon,false)})=="board","an unclaimed prize leads to the actual explanation board")
	expect(Wetland.route_target({S.VIEW_KEY:S.view(record,B,SHOW,false)})=="deck","an observer can go directly to the flyover")
	expect(Wetland.route_target({S.VIEW_KEY:S.view({},A,SHOW,true)})=="shelter","rain moves the activity to the shelter")
	expect(Wetland.route_target({S.VIEW_KEY:S.view({},A,42.0*DAY+600.0,false)})=="shelter","replay leads to the shelter")

func test_host()->void:
	var feet:=Vector2(Wetland.HOST_CELL)+Vector2(0.5,0.5)
	expect(not Wetland.blocked(Wetland.HOST_CELL) and Wetland.terrain(Wetland.HOST_CELL)=="deck","host is on the walkable boardwalk")
	expect(not Wetland.host_present({S.PUBLIC_KEY:S.shared_view({},SHOW-31.0,false)}),"host arrives before the evening show")
	var waiting:={S.PUBLIC_KEY:S.shared_view({},SHOW-30.0,false)}
	expect(Wetland.host_present(waiting) and not waiting[S.PUBLIC_KEY].watching,"wait state can introduce the show")
	var clear:={S.PUBLIC_KEY:S.shared_view({},SHOW,false)}
	expect(Wetland.points(feet,clear).get(Wetland.HOST_POINT)==feet,"host can be approached for the ceremony")
	expect(not Wetland.points(feet+Vector2(3,0),clear).has(Wetland.HOST_POINT),"the host cannot be approached from out of range")
	expect(not Wetland.host_present({S.PUBLIC_KEY:S.shared_view({},SHOW,true)}),"host does not promise a cancelled rain show")
	expect(not Wetland.host_present({S.PUBLIC_KEY:S.shared_view({},40.0*DAY+1200.0,false)}),"host leaves when the show ends")

func _init()->void:
	test_route()
	test_host()
	expect(S.KEY=="qigu_bird_day" and S.REWARD=="qigu_bird_plaque" and S.VIEW_KEY=="own_qigu_bird_day","contract")
	expect(S.calendar(38.0*DAY+600.0)["phase"]=="upcoming","upcoming")
	expect(S.calendar(39.0*DAY+900.0)["phase"]=="invite","invite")
	expect(S.calendar(40.0*DAY+479.0)["phase"]=="invite","invite before open")
	expect(S.calendar(40.0*DAY+480.0)["phase"]=="open","open 40")
	expect(S.calendar(41.0*DAY+1199.0)["phase"]=="open","open 41")
	expect(S.calendar(41.0*DAY+1200.0)["phase"]=="closed","closed")
	expect(S.calendar(42.0*DAY+480.0)["phase"]=="replay","replay 42")
	expect(S.calendar(44.0*DAY+1199.0)["phase"]=="replay","replay 44")
	expect(S.calendar(45.0*DAY+600.0)["phase"]=="closed","after replay")
	expect(S.shared_view({},SHOW,false)["watching"]==true,"watching")
	expect(S.shared_view({},40.0*DAY+600.0,false)["watching"]==false,"no show yet")
	expect(S.choices(0).size()==3 and S.clues().size()==3,"cues choices")
	# outdoor shared
	var r:=obs({},A,0,40.0*DAY+600.0)
	expect(r.ok and not S.view(r.state,A,SHOW-1.0,false).watching,"Daytime observation can start before the evening show")
	r=obs({},A,0,SHOW)
	expect(r.ok and not r.reward,"observe ok")
	var rec:Dictionary=r.state
	expect(not S.apply(rec,B,"observe:1:%d"%((S.answer(1,0)+1)%3),SHOW,false).ok,"wrong")
	expect(not S.apply(rec,B,"observe:3:0",SHOW,false).ok,"range")
	expect(not S.apply(rec,B,"mark:1:0",SHOW,false).ok,"verb")
	rec=obs(rec,B,1,SHOW).state
	expect(not S.apply(rec,A,"claim",SHOW,false).ok,"need all")
	rec=obs(rec,A,2,SHOW).state
	var v:=S.view(rec,B,SHOW,false)
	expect(v.can_claim and not v.claimed and v.mode=="outdoor" and v.marks==[true,true,true],"can claim")
	r=S.apply(rec,B,"claim",40.0*DAY+1300.0,false)
	expect(r.ok and r.reward,"claim after close")
	rec=r.state
	expect(not S.apply(rec,B,"claim",SHOW,false).ok,"once")
	expect(not S.apply(rec,"guest-c","claim",SHOW,false).ok,"observer")
	expect(not S.shared_view(rec,SHOW,false).has("contributors"),"private")
	# rain indoor personal
	r=obs({},A,0,SHOW,true)
	expect(r.ok and r.state.board==[false,false,false],"rain personal")
	expect(S.view(r.state,A,SHOW,true)["mode"]=="indoor","indoor")
	# replay + rollover keeps claimed
	var y1:=YEAR+42.0*DAY+500.0
	var q:Variant=rec
	for i in 3:q=obs(q,A,i,y1,false,1).state
	expect(S.view(q,A,y1,false).can_claim,"replay claim")
	expect(not S.apply(q,B,"claim",y1,false).ok,"B already claimed")
	expect((q["claimed"] as Dictionary).has(B),"claimed kept")
	expect(not S.valid(q,0.0) and S.valid(q,y1),"future year")
	expect(not S.apply(q,A,"claim",SHOW,false).ok,"future record")
	var j:Variant=JSON.parse_string(JSON.stringify(q))
	expect(S.valid(j),"json")
	var bad:=S.apply(rec,A,"bogus",SHOW,false)
	expect(not bad.ok and bad.state==rec,"safe fail")
	expect(not S.valid({"year":0}),"bad shape")
	print("QIGU_BIRD_DAY_TESTS checks=%d failures=%d"%[checks,failures])
	quit(int(failures>0))
