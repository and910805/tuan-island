extends SceneTree
const S=preload("res://scripts/donggang_shipwright.gd")
const DAY:=1440.0
const YEAR:=56.0*1440.0
const INVITE:=33.0*DAY+600.0
const MORNING:=34.0*DAY+600.0
const SHOW:=34.0*DAY+1080.0
const LATE_NIGHT:=34.0*DAY+1200.0
const REPLAY:=35.0*DAY+600.0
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

func act(rec:Variant,who:String,verb:String,arg:String,now:float)->Dictionary:
	return S.apply(rec,who,verb,arg,now)

func ok(rec:Variant,who:String,verb:String,arg:String,now:float)->Dictionary:
	var r:=act(rec,who,verb,arg,now)
	expect(bool(r.ok),"%s %s %s: %s"%[who,verb,arg,r.message])
	return r

func solo(rec:Variant,who:String,now:float)->Dictionary:
	var r:=ok(rec,who,"paint","blue",now)
	return ok(r.state,who,"flag","fish",now)

func _init()->void:
	# contract
	expect(S.REGION=="donggang" and S.KEY=="donggang_shipwright" and S.ACTION==S.KEY,"keys")
	expect(S.VIEW_KEY=="own_donggang_shipwright" and S.PUBLIC_KEY=="donggang_shipwright_public","view keys")
	expect(S.REWARD=="donggang_model_boat" and S.REWARD_NAME=="東港木造小船" and S.TITLE=="東港・港邊船匠夜","reward title")
	expect(S.GRID_SIZE==Vector2i(80,60) and S.BOUNDS==Rect2i(12,13,48,32) and S.STATION==Vector2i(15,28) and S.ARRIVAL==Vector2(16.5,28.5),"geometry")
	expect(S.SITE_CELLS=={"guide":Vector2i(20,28),"paint":Vector2i(27,27),"flags":Vector2i(36,27),"pier":Vector2i(49,28)} and S.REACH==2.8,"sites")
	for site in S.SITE_CELLS:expect(S.BOUNDS.has_point(S.SITE_CELLS[site]),"site in bounds "+site)
	expect(S.INVITE_DAY==33 and S.OPEN_FIRST==34 and S.OPEN_LAST==34 and S.REPLAY_FIRST==35 and S.REPLAY_LAST==35,"days")
	expect(S.OPEN_MINUTE==540 and S.CLOSE_MINUTE==1260 and S.SHOW_MINUTE==1080 and S.REPLAY_OPEN==540 and S.REPLAY_CLOSE==1020,"minutes")
	expect(S.in_reach(Vector2(27.5,27.5),"paint") and not S.in_reach(Vector2(27.5+2.9,27.5),"paint") and not S.in_reach(Vector2(NAN,1),"paint"),"reach")
	expect(S.site_for("paint")=="paint" and S.site_for("flag")=="flags" and S.site_for("claim")=="pier" and S.site_for("x")=="","site_for")
	# festival years
	expect(S.is_festival_year(1) and S.is_festival_year(4) and S.is_festival_year(7) and not S.is_festival_year(2) and not S.is_festival_year(3) and not S.is_festival_year(0),"festival years")
	expect(S.next_festival_year(1)==4 and S.next_festival_year(2)==4 and S.next_festival_year(4)==7 and S.next_festival_year(0)==1,"next festival")
	# calendar
	expect(S.calendar(0.0)=={"year":1,"phase":"upcoming"},"year 1 upcoming")
	expect(S.calendar(33.0*DAY)["phase"]=="invite" and S.calendar(34.0*DAY+539.0)["phase"]=="invite","invite")
	expect(S.calendar(34.0*DAY+540.0)["phase"]=="open" and S.calendar(34.0*DAY+1259.0)["phase"]=="open" and S.calendar(34.0*DAY+1260.0)["phase"]=="closed","open")
	expect(S.calendar(35.0*DAY+539.0)["phase"]=="closed" and S.calendar(REPLAY)["phase"]=="replay" and S.calendar(35.0*DAY+1020.0)["phase"]=="closed","replay")
	expect(S.calendar(YEAR+MORNING)=={"year":2,"phase":"rest"},"year 2 rest")
	expect(S.calendar(3.0*YEAR+MORNING)=={"year":4,"phase":"open"},"year 4 open")
	expect(S.calendar(-1.0)["year"]==1 and S.calendar("x")["phase"]=="upcoming" and S.calendar(NAN)["phase"]=="upcoming","bad time")
	# validity
	expect(S.valid({}) and S.valid({},0.0) and not S.valid(null) and not S.valid({"year":1}) and not S.valid([]),"valid basics")
	var a1:=solo({},A,MORNING)
	expect(a1.ok and S.valid(a1.state) and S.valid(a1.state,MORNING),"valid state")
	var bad:Dictionary=(a1.state as Dictionary).duplicate(true)
	bad["color"]="purple"
	expect(not S.valid(bad),"bad color")
	bad=(a1.state as Dictionary).duplicate(true)
	bad["year"]=2
	expect(not S.valid(bad),"non-festival year record")
	bad=(a1.state as Dictionary).duplicate(true)
	bad["flag"]=""
	expect(not S.valid(bad),"done needs flag")
	var future:Dictionary=(S.apply({},A,"paint","red",3.0*YEAR+MORNING).state as Dictionary)
	expect(S.valid(future) and not S.valid(future,MORNING),"future year invalid")
	# solo, no other requirement
	expect(a1.state.done and a1.state.color=="blue" and a1.state.flag=="fish" and a1.state.earned.has(A),"solo done")
	expect(a1.state.models.size()==1 and not a1.reward,"model shown, no reward before claim")
	expect(not S.apply({},A,"claim","",MORNING).ok,"claim without part")
	var c1:=ok(a1.state,A,"claim","",MORNING)
	expect(c1.reward==true and c1.state.cards[A]==[1] and not c1.state.earned.has(A) and c1.state.claimed.has(A),"first claim reward")
	expect(not act(c1.state,A,"claim","",MORNING).ok,"no duplicate claim")
	expect(not act(c1.state,A,"paint","red",MORNING).ok,"card holder rejected on done board")
	# arguments and verbs
	expect(not act({},A,"paint","",MORNING).ok and not act({},A,"paint","pink",MORNING).ok,"bad color arg")
	expect(not act({},A,"flag","blue",MORNING).ok and not act({},A,"claim","x",MORNING).ok,"bad flag/claim arg")
	expect(not act({},A,"sail","",MORNING).ok and not act({},"","paint","red",MORNING).ok,"bad verb/actor")
	# phases
	expect(not act({},A,"paint","red",INVITE).ok and not act({},A,"paint","red",0.0).ok,"closed before open")
	expect(not act({},A,"paint","red",YEAR+MORNING).ok,"rest year")
	var late:=act({},A,"paint","red",SHOW)
	expect(not late.ok and late.message==S.LATE,"no building at 18:00")
	var ld:Dictionary=S.public_view({},SHOW)
	expect(ld.watching and ld.phase=="open" and not ld.can_write,"watching at 18:00")
	expect(not S.public_view({},MORNING).watching,"not watching in morning")
	expect(act(a1.state,B,"claim","",LATE_NIGHT).ok==false,"closed at 21:00+")
	expect(ok(a1.state,A,"claim","",SHOW).ok,"claim during show")
	expect(ok(solo({},B,REPLAY).state,B,"claim","",REPLAY).reward,"replay build and claim")
	# group board with repaint
	var g:=ok({},A,"paint","red",MORNING)
	expect(not g.state.done and g.state.color=="red" and g.state.flag=="","paint only not done")
	expect(not act(g.state,A,"paint","red",MORNING).ok,"same color rejected")
	g=ok(g.state,B,"paint","green",MORNING)
	expect(g.state.color=="green" and not g.state.done,"repaint")
	var before:=(g.state as Dictionary).duplicate(true)
	expect(act(g.state,C,"claim","",MORNING).state==before and not act(g.state,A,"claim","",MORNING).ok,"claim before done")
	g=ok(g.state,C,"flag","wave",MORNING)
	expect(g.state.done and g.state.earned.size()==3 and g.state.models==[{"color":"green","flag":"wave"}],"group done")
	expect(not act(g.state,B,"flag","sun",MORNING).ok and g.state.flag=="wave","contributor locked after done")
	# pending claims survive a new group's board
	var d:=ok(g.state,"guest-d","paint","white",MORNING)
	expect(d.state.earned.size()==3 and d.state.color=="white" and d.state.flag=="" and not d.state.done,"new board keeps pending claims")
	expect(d.state.models.size()==1,"platform keeps earlier model")
	d=ok(d.state,"guest-d","flag","lantern",MORNING)
	expect(d.state.done and d.state.earned.size()==4 and d.state.models.size()==2,"second model")
	var c2:=ok(d.state,A,"claim","",MORNING)
	expect(c2.reward and c2.state.earned.size()==3,"old pending claim still works")
	var c3:=ok(c2.state,"guest-d","claim","",MORNING)
	expect(c3.reward,"new player first reward")
	# lifetime reward only once, annual card each festival year
	var y4:=3.0*YEAR+MORNING
	var n:=solo(c1.state,A,y4)
	expect(n.state.year==4 and n.state.cards[A]==[1] and n.state.models.size()==1 and S.valid(n.state,y4),"year roll keeps cards")
	var cn:=ok(n.state,A,"claim","",y4)
	expect(cn.reward==false and cn.state.cards[A]==[1,4],"second year card no reward")
	# views
	var pv:Dictionary=S.public_view(g.state,MORNING)
	expect(pv.phase=="open" and pv.year==1 and pv.color=="green" and pv.flag=="wave" and pv.watching==false,"public fields")
	expect(pv.models.size()==1 and pv.participants==3,"public platform")
	expect(not JSON.stringify(pv).contains(A) and not JSON.stringify(pv).contains(B),"public no tokens")
	var v:Dictionary=S.view(g.state,A,MORNING)
	expect(v.can_claim and not v.can_paint and not v.can_flag and v.cards==0 and v.claimed==false and v[S.VIEW_KEY].earned,"own view pending")
	var vn:Dictionary=S.view(g.state,"newbie",MORNING)
	expect(vn.can_paint and vn.can_flag and vn.fresh_board and vn.color=="" and not vn.can_claim,"fresh board view")
	var vc:Dictionary=S.view(c1.state,A,MORNING)
	expect(vc.cards==1 and vc.claimed and not vc.can_claim and not vc.can_paint,"view after claim")
	var vl:Dictionary=S.view({},A,SHOW)
	expect(vl.watching and not vl.can_paint and not vl.can_flag,"view watching")
	expect(not S.view({},A,YEAR+MORNING).can_paint and S.view({},A,YEAR+MORNING).phase=="rest","view rest")
	var vb:Dictionary=S.view({"bogus":1},A,MORNING)
	expect(vb.phase=="open" and vb.color=="" and S.public_view(null,MORNING).year==1,"views survive bad record")
	# failure keeps record; input not mutated
	var snap:=(c1.state as Dictionary).duplicate(true)
	var f:=act(c1.state,A,"paint","red",MORNING)
	expect(not f.ok and f.state==snap and c1.state==snap,"fail keeps state")
	expect(not act({"year":1},A,"paint","red",MORNING).ok,"bad record rejected")
	var big:=(a1.state as Dictionary).duplicate(true)
	big["year"]=7
	expect(not act(big,A,"paint","red",MORNING).ok,"future record rejected")
	print("DONGGANG_SHIPWRIGHT_TESTS checks=%d failures=%d"%[checks,failures])
	quit(int(failures>0))
