extends SceneTree
const S=preload("res://scripts/pinglin_winter_tea.gd")
const Street=preload("res://scripts/pinglin_tea_street.gd")
const Conversation=preload("res://scripts/pinglin_resident_dialog.gd")
const DAY:=1440.0
const YEAR:=56.0*1440.0
const OPEN:=48.0*DAY+600.0
const SHOW:=48.0*DAY+1020.0
const REPLAY:=49.0*DAY+600.0
const A:="guest-a"
const B:="guest-b"
var checks:=0
var failures:=0

func expect(v:bool,m:String)->void:
	checks+=1
	if not v:
		failures+=1
		push_error("FAIL "+m)

func test_residents()->void:
	var before:=Street.decor({"time":47.0*DAY+960.0})
	var opening:=Street.decor({"time":OPEN})
	var gathering:=Street.decor({"time":SHOW})
	expect(before.size()==1 and before[0].kind=="mat","the mat is set out on the invite afternoon")
	expect(opening.any(func(item:Dictionary):return item.kind=="cups"),"cups are set before evening sharing")
	expect(gathering.size()==1 and gathering[0].kind=="mat" and Street.stage({"time":SHOW})=="gather","residents gather around the decorated court at 17:00")
	expect(Street.decor({"time":REPLAY}).is_empty() and Street.stage({"time":REPLAY})=="regular","replay uses the quiet tea street")
	var anchor_times:=[47.0*DAY+780.0,48.0*DAY+525.0,OPEN,SHOW+10.0,SHOW+210.0,REPLAY]
	for year in 2:
		for at:float in anchor_times:
			var snap:={"region_id":Street.REGION,"time":at+YEAR*year}
			var locals:=Street.residents(snap)
			expect(locals.size()==2,"both tea street locals have a scheduled location")
			expect(locals==Street.residents(snap.duplicate(true)),"two copies of the same game clock produce the same poses")
			for resident:Dictionary in locals:
				var foot:Vector2=resident.at
				expect(foot.is_finite() and not Street.blocked(foot),"scheduled feet are on walkable land")
				expect(Street.resident_points(snap,foot).get(Street.POINT_PREFIX+"resident:"+resident.id)==foot,"the interaction follows the displayed position")
				for cell:Vector2i in Street.SITES.values():
					expect(foot.distance_to(Vector2(cell)+Vector2(0.5,0.5))>=1.0,"leave each fixed tea station accessible")
			expect(Street.resident_points(snap,Vector2(-50,-50)).is_empty(),"distant residents offer no interaction")
	for day:int in [S.INVITE_DAY,S.OPEN_DAY,S.REPLAY_DAY]:
		for minute:int in range(1440):
			var local:=Street.residents({"region_id":Street.REGION,"time":float(day)*DAY+minute})
			expect(local.all(func(resident:Dictionary):return not Street.blocked(resident.at)),"residents stay on walkable ground along their routes")
			for site:Vector2i in [Street.SITES.brew,Street.SITES.share]:
				var center:=Vector2(site)+Vector2(0.5,0.5)
				expect(local.all(func(resident:Dictionary):return center.distance_to(resident.at)>=0.99),"residents leave the tea station center clear throughout the route")
	for year:int in 3:
		expect(Conversation.branch_of(47.0*DAY+780.0+YEAR*year)=="invite","guest invitation conversation on the previous day")
		expect(Conversation.branch_of(48.0*DAY+525.0+YEAR*year)=="before9","preparation conversation before opening")
		expect(Conversation.branch_of(OPEN+YEAR*year)=="open" and Conversation.branch_of(SHOW+YEAR*year)=="show","brewing and sharing have distinct conversations")
		expect(Conversation.branch_of(REPLAY+YEAR*year)=="replay","replay has its own dialogue")
		expect(Conversation.line_for("amei",SHOW+YEAR*year).contains(S.snack(year)),"the spoken tea snack matches that year's event")

func _init()->void:
	test_residents()
	expect(S.KEY=="pinglin_winter_tea" and S.ACTION==S.KEY and S.VIEW_KEY=="own_pinglin_winter_tea" and S.PUBLIC_KEY=="pinglin_winter_tea_public" and S.REWARD=="pinglin_tea_mat" and S.TITLE=="坪林・冬茶席","contract")
	expect(S.calendar(46.0*DAY+600.0)["phase"]=="upcoming","upcoming")
	expect(S.calendar(47.0*DAY+900.0)["phase"]=="invite","invite")
	expect(S.calendar(48.0*DAY+539.0)["phase"]=="invite","invite before open")
	expect(S.calendar(48.0*DAY+540.0)["phase"]=="open","open")
	expect(S.calendar(48.0*DAY+1199.0)["phase"]=="open","open late")
	expect(S.calendar(48.0*DAY+1200.0)["phase"]=="closed","closed")
	expect(S.calendar(49.0*DAY+539.0)["phase"]=="closed","replay early")
	expect(S.calendar(49.0*DAY+540.0)["phase"]=="replay","replay")
	expect(S.calendar(49.0*DAY+1200.0)["phase"]=="closed","replay closed")
	expect(S.calendar(50.0*DAY+600.0)["phase"]=="closed","after")
	expect(S.shared_view({},SHOW)["watching"]==true,"show without guests")
	expect(S.shared_view({},OPEN)["watching"]==false,"before show")
	# recipe rotates and clues
	var combos:={}
	for y in 3:combos["%d:%d"%[S.temp_answer(y),S.steep_answer(y)]]=true
	expect(combos.size()==3,"rotation")
	expect(S.clues(0).size()==3 and S.clues(0)!=S.clues(1) and S.snack(0)!=S.snack(1),"clues rotate")
	# wrong attempts futile and free
	var ty:int=S.temp_answer(0)
	var sy:int=S.steep_answer(0)
	var r:=S.apply({},A,"brew:%d:%d:0"%[(ty+1)%3,sy],OPEN)
	expect(not r.ok and r.state=={} and r.consume=="" and not r.reward,"wrong temp")
	r=S.apply({},A,"brew:%d:%d:1"%[ty,(sy+1)%3],OPEN)
	expect(not r.ok and r.consume=="","wrong steep no consume")
	for bad in ["brew:3:0:0","brew:0:0:2","brew:0:0","brew:a:0:0","brew:01:0:0","brew:0:0:0:0","claim ","x"]:
		expect(not S.apply({},A,bad,OPEN).ok,"bad extra "+bad)
	expect(not S.apply({},A,"brew:%d:%d:0"%[ty,sy],47.0*DAY+700.0).ok,"invite no brew")
	expect(not S.apply({},"",S.brew_extra(0),OPEN).ok,"bad actor")
	# shared brew
	r=S.apply({},A,S.brew_extra(0,0),OPEN)
	expect(r.ok and not r.reward and r.consume=="","free leaf brew")
	var rec:Dictionary=r.state
	expect(not S.apply(rec,A,S.brew_extra(0,1),OPEN).ok,"one shared brew each")
	var v:=S.view(rec,A,OPEN)
	expect(v.own_brew==[ty,sy,0] and not v.can_brew and not v.can_claim,"no claim before 17")
	expect(not S.apply(rec,A,"claim",OPEN).ok,"claim early blocked")
	expect(S.view(rec,B,OPEN).can_brew and S.view(rec,B,OPEN).own_brew==[],"B can brew")
	r=S.apply(rec,B,S.brew_extra(0,1),OPEN+10.0)
	expect(r.ok and r.consume=="mist_tea","harvested tea consumes")
	rec=r.state
	var sv:=S.shared_view(rec,SHOW)
	expect(sv.gallery.size()==2 and sv.gallery_count==2 and sv.own_brew==[] and not sv.can_claim and not sv.has("actors"),"gallery anonymous")
	expect(not JSON.stringify(rec).is_empty() and not JSON.stringify(sv).contains(A),"no identity in public")
	v=S.view(rec,A,SHOW)
	expect(v.can_claim and v.watching and not v.claimed,"claim at 17")
	r=S.apply(rec,A,"claim",48.0*DAY+1300.0)
	expect(r.ok and r.reward and r.consume=="","claim after close same day")
	rec=r.state
	expect(not S.apply(rec,A,"claim",SHOW).ok,"claim once")
	expect(not S.apply(rec,"guest-c","claim",SHOW).ok,"no brew no claim")
	# replay personal, technique with different source
	r=S.apply(rec,A,S.brew_extra(0,1),REPLAY)
	expect(r.ok and r.consume=="mist_tea" and r.state.technique.has(A),"technique different source")
	expect(S.view(r.state,A,REPLAY).technique,"technique view")
	expect(not S.view(r.state,A,REPLAY).can_claim and S.view(r.state,A,REPLAY).claimed,"lifetime claimed")
	var r2:=S.apply(rec,B,S.brew_extra(0,1),REPLAY)
	expect(r2.ok and not r2.state.technique.has(B),"same source no technique")
	expect(S.view(r2.state,B,REPLAY).own_brew==[ty,sy,1] and S.view(r2.state,A,REPLAY).own_brew==[],"personal view")
	r=S.apply({},"guest-d",S.brew_extra(0,0),REPLAY)
	expect(r.ok and S.view(r.state,"guest-d",REPLAY).can_claim,"replay immediate claim")
	r=S.apply(r.state,"guest-d","claim",REPLAY)
	expect(r.ok and r.reward,"replay claim")
	# rollover keeps claimed, new recipe
	var y1:=YEAR+OPEN
	expect(S.temp_answer(1)!=S.temp_answer(0),"recipe differs")
	expect(not S.apply(rec,A,S.brew_extra(0,0),y1).ok,"old recipe fails")
	r=S.apply(rec,A,S.brew_extra(1,0),y1)
	expect(r.ok and (r.state.claimed as Dictionary).has(A) and (r.state.shared as Dictionary).size()==1,"rollover")
	expect(S.view(r.state,A,y1+500.0).claimed,"claimed kept")
	expect(not S.valid(r.state,0.0) and S.valid(r.state,y1),"future year")
	expect(not S.apply(r.state,A,"claim",SHOW).ok,"future record")
	var j:Variant=JSON.parse_string(JSON.stringify(r.state))
	expect(S.valid(j),"json")
	var fail:=S.apply(rec,A,"bogus",SHOW)
	expect(not fail.ok and fail.state==rec,"safe fail")
	expect(not S.valid({"year":0}) and S.valid({}) and not S.valid(5),"shape")
	expect(not S.valid({"year":0,"shared":{"a":[0,0,2]},"personal":{},"claimed":{},"technique":{}}),"bad brew")
	print("PINGLIN_WINTER_TEA_TESTS checks=%d failures=%d"%[checks,failures])
	quit(int(failures>0))
