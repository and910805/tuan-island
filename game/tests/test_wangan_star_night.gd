extends SceneTree
const S=preload("res://scripts/wangan_star_night.gd")
const DAY:=1440.0
const YEAR:=56.0*1440.0
const SHOW:=20.0*DAY+1140.0
const A:="guest-a"
const B:="guest-b"
var checks:=0
var failures:=0

func expect(v:bool,m:String)->void:
	checks+=1
	if not v:
		failures+=1
		push_error("FAIL "+m)

func mark(rec:Variant,id:String,i:int,t:float,rain:=false,year:=0)->Dictionary:
	return S.apply(rec,id,"mark:%d:%d"%[i,S.answer(i,year)],t,rain)

func _init()->void:
	expect(S.calendar(19.0*DAY)["phase"]=="invite","invite")
	expect(S.calendar(20.0*DAY+600.0)["phase"]=="invite","invite day")
	expect(S.calendar(20.0*DAY+1080.0)["phase"]=="open","open")
	expect(S.calendar(21.0*DAY+480.0)["phase"]=="replay","replay")
	expect(S.calendar(21.0*DAY+1200.0)["phase"]=="closed","replay end")
	expect(S.shared_view({},SHOW,false)["watching"]==true,"watching")
	# outdoor shared
	var r:=S.apply({},A,"mark:0:%d"%S.answer(0,0),20.0*DAY+1100.0,false)
	expect(not r.ok,"before show")
	r=mark({},A,0,SHOW)
	expect(r.ok,"mark ok")
	var rec:Dictionary=r.state
	expect(not S.apply(rec,B,"mark:1:%d"%((S.answer(1,0)+1)%3),SHOW,false).ok,"wrong")
	rec=mark(rec,B,1,SHOW).state
	expect(not S.apply(rec,A,"claim",SHOW,false).ok,"need all")
	rec=mark(rec,A,2,SHOW).state
	var v:=S.view(rec,B,SHOW,false)
	expect(v.can_claim and not v.claimed,"can claim")
	r=S.apply(rec,B,"claim",SHOW+250.0,false)
	expect(r.ok and r.reward,"claim reward")
	rec=r.state
	expect(not S.apply(rec,B,"claim",SHOW,false).ok,"once")
	expect(not S.apply(rec,"guest-c","claim",SHOW,false).ok,"observer")
	expect(not S.shared_view(rec,SHOW,false).has("contributors"),"private")
	# rain indoor personal
	r=mark({},A,0,SHOW,true)
	expect(r.ok and r.state.board==[false,false,false],"rain personal")
	expect(S.view(r.state,A,SHOW,true)["indoor"],"indoor")
	# replay + rollover keeps claimed
	var y1:=YEAR+21.0*DAY+500.0
	var q:Variant=rec
	for i in 3:q=mark(q,A,i,y1,false,1).state
	expect(S.view(q,A,y1,false).can_claim,"replay claim")
	expect(not S.apply(q,B,"claim",y1,false).ok,"B already claimed")
	expect((q["claimed"] as Dictionary).has(B),"claimed kept")
	var j:Variant=JSON.parse_string(JSON.stringify(q))
	expect(S.valid(j),"json")
	var bad:=S.apply(rec,A,"bogus",SHOW,false)
	expect(not bad.ok and bad.state==rec,"safe fail")
	print("WANGAN_STAR_NIGHT_TESTS checks=%d failures=%d"%[checks,failures])
	quit(int(failures>0))
