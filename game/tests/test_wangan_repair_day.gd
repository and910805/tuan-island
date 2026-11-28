extends SceneTree
## 純規則測試：res://scripts/wangan_repair_day.gd（風停後的修繕小日）+ weather.gd 的港邊強風疊加旗標。
## 只走公開介面；沒有預先寫入的世界狀態（全部以 stamp() 時間與 apply() 回傳的 state 推進）。
const R=preload("res://scripts/wangan_repair_day.gd")
const W=preload("res://scripts/weather.gd")
const A:="repair-alpha-q7k2"
const B:="repair-beta-m4x9"
const C:="repair-gamma-z1p8"
var checks:=0
var failures:=0
var rec:Dictionary={}
var carry:Dictionary={}

func expect(value:bool,message:String)->void:
	checks+=1
	if not value:
		failures+=1
		push_error("FAIL "+message)

func _init()->void:
	section_weather()
	section_calendar()
	section_works()
	section_carry()
	section_snack()
	section_late()
	section_colors_and_years()
	section_views()
	section_valid()
	section_sites()
	print("WANGAN_REPAIR_DAY_TESTS checks=%d failures=%d"%[checks,failures])
	quit(int(failures>0 or checks==0))

func T(y:int,doy:int,m:int)->float:
	return float(R.stamp(y,doy,m))

## 執行一個動作；成功時推進 rec/carry，失敗時驗證 rec 不變。
func do(actor:String,verb:String,arg:String,t:float,want:bool,note:String)->Dictionary:
	var before:=JSON.stringify(rec)
	var result:Dictionary=R.apply(rec,carry,actor,verb,arg,t)
	expect(result.get("ok")==want,"%s (ok=%s msg=%s)"%[note,str(result.get("ok")),str(result.get("message"))])
	expect(str(result.get("message",""))!="" and result.get("state") is Dictionary and result.get("carry") is Dictionary,"%s: result shape"%note)
	if bool(result.ok):
		rec=result.state
		carry=result.carry
	else:
		expect(JSON.stringify(result.state)==before,"%s: failure state is a copy of raw"%note)
		carry=result.carry
		expect(JSON.stringify(rec)==before,"%s: record untouched on failure"%note)
	return result

# ---------- weather ----------
func section_weather()->void:
	expect(W.HARBOR_GUST_DOYS==[21,22] and W.harbor_gust_doy(1)==21 and W.harbor_gust_doy(2)==22 and W.harbor_gust_doy(3)==21 and W.harbor_gust_doy(4)==22,"Gust doy 21 odd / 22 even years")
	var d1:=W.at(T(1,21,720),"home")
	expect(d1.get("gust")==true and d1.get("gust_label")=="港邊強風" and d1.id=="sunny" and d1.raining==false and d1.label=="晴天","Year 1 doy 21 is a sunny gust day in home")
	expect(W.harbor_gust(T(1,21,0)) and W.harbor_gust(T(1,21,1439)) and not W.harbor_gust(T(1,20,1439)) and not W.harbor_gust(T(1,22,0)),"Gust covers the whole day 21 and nothing around it")
	var d2:=W.at(T(2,22,720),"home")
	expect(d2.get("gust")==true and d2.id=="cloudy" and d2.raining==false,"Year 2 doy 22 gust keeps the cloudy id")
	expect(not W.at(T(2,21,720),"home").has("gust") and not W.harbor_gust(T(2,21,720)),"Year 2 doy 21 is not gust")
	expect(not W.at(T(1,22,720),"home").has("gust"),"Year 1 doy 22 is not gust")
	var plain:=W.at(T(1,20,720),"home")
	expect(plain.keys().size()==4 and not plain.has("gust") and not plain.has("gust_label"),"Non gust days keep exactly the four original keys")
	for region in ["bamboo_grove","lukang","jiaoxi","mine_1","xinpu","magong"]:
		expect(not W.at(T(1,21,720),region).has("gust") and not W.harbor_gust(T(1,21,720),region),"No gust outside home: "+region)
	expect(W.at(T(1,25,720),"home").id=="windy" and not W.at(T(1,25,720),"home").has("gust") and not W.harbor_gust(T(1,25,720)),"The doy 25 breeze is not a gust")
	var same:=true
	for year in [1,2,3]:
		for doy in range(0,56):
			var t:=T(year,doy,720)
			var w:=W.at(t,"home")
			var base_id:String=W.outdoor_id(W.day_index(t))
			if w.has("gust")!=(doy==W.harbor_gust_doy(year)):same=false
			if not w.has("gust") and w.keys().size()!=4:same=false
			if w.id!=("windy" if ((year-1)*56+doy>=14 and doy%7==4) else base_id):same=false
			if w.raining!=(w.id=="rainy") or W.rains(W.day_index(t),"home")!=(base_id=="rainy"):same=false
	expect(same,"Across 3 years gust appears exactly on the gust doy; id/raining/rains() are untouched")
	expect(not W.harbor_gust(-5.0) and not W.harbor_gust(NAN),"Negative / NaN times clamp to day 1 (no gust, no crash)")

# ---------- calendar ----------
func phase(t:float)->String:
	return R.calendar(t).phase

func section_calendar()->void:
	expect(R.KEY=="wangan_repair_day" and R.ACTION==R.KEY and R.REGION=="home" and R.PUBLIC_KEY=="wangan_repair_day_public" and R.VIEW_KEY=="own_wangan_repair_day","Contract constants")
	expect(R.stamp(1,24,540)==35100 and R.stamp(2,21,720)==111600 and R.stamp(1,21,720)==30960,"stamp() fixtures")
	var y1:=R.year_dates(1)
	var y2:=R.year_dates(2)
	expect(y1.wind_doy==21 and y1.open_doy==24 and y1.wind_day==21 and y1.open_day==24,"Year 1 dates: gust 21, open 24")
	expect(y2.wind_doy==22 and y2.open_doy==24 and y2.wind_day==56+22 and y2.open_day==56+24,"Year 2 dates: gust 22, open 24")
	expect(not R.safe_day(21) and not R.safe_day(22) and not R.safe_day(23) and R.safe_day(24) and not R.safe_day(25) and not R.safe_day(26),"Scan: gust, cloudy, rainy, breeze and rain are not safe; doy 24 is")
	expect(R.safe_day(56+23)==false and R.safe_day(56+24)==true and R.safe_day(56+22)==false,"Year 2 scan: cloudy gust day is not safe")
	expect(R.first_safe_doy(1,20)==24 and R.first_safe_doy(1,21)==24 and R.first_safe_doy(1,24)==28 and R.first_safe_doy(1,28)==31,"first_safe_doy skips cloudy/rainy/breeze (synthetic later start)")
	expect(R.first_safe_doy(1,-1)==0,"first_safe_doy from before the year")
	expect(R.doy_label(24)=="夏 11 日" and R.calendar(T(1,24,600)).open_label=="夏 11 日","Open label is 夏 11 日")
	var fixtures:=[
		[29520.0,"upcoming",false],[30240.0,"gust",true],[30960.0,"gust",true],[32400.0,"waiting",false],[33840.0,"waiting",false],
		[35099.0,"waiting",false],[35100.0,"open",false],[35399.0,"open",false],[35400.0,"open",false],
		[35639.0,"open",false],[35640.0,"closing",false],[35669.0,"closing",false],[35670.0,"closed",false],
		[36720.0,"closed",false],[111600.0,"upcoming",false],[113040.0,"gust",true],[115740.0,"open",false],[116040.0,"open",false],
	]
	for row in fixtures:
		var c:=R.calendar(row[0])
		expect(c.phase==row[1] and c.gust==row[2],"Fixture %d -> %s gust=%s (got %s)"%[int(row[0]),row[1],str(row[2]),c.phase])
	expect(R.calendar(30240.0).announced and not R.calendar(29520.0).announced and R.calendar(36720.0).announced,"announced from the gust day on")
	var cal:=R.calendar(35100.0)
	expect(cal.year==1 and cal.doy==24 and cal.minute==540 and cal.open_minute==540 and cal.close_minute==1080 and cal.snack_minute==840 and cal.snack_close_minute==1110 and cal.wind_doy==21 and cal.open_doy==24,"calendar() fields")
	# 邊界
	expect(phase(T(1,24,539))=="waiting" and phase(T(1,24,540))=="open","539/540 boundary")
	expect(phase(T(1,24,1079))=="open" and phase(T(1,24,1080))=="closing","1079/1080 boundary")
	expect(phase(T(1,24,1109))=="closing" and phase(T(1,24,1110))=="closed","1109/1110 boundary")
	expect(phase(T(1,20,1439))=="upcoming" and phase(T(1,21,0))=="gust","doy 20 -> 21")
	expect(phase(T(1,21,1439))=="gust" and phase(T(1,22,0))=="waiting","doy 21 -> 22")
	expect(phase(T(1,23,1439))=="waiting" and phase(T(1,24,0))=="waiting","doy 23 -> 24 stays waiting until 09:00")
	expect(phase(T(1,24,1439))=="closed" and phase(T(1,25,0))=="closed","doy 24 -> 25")
	expect(phase(T(1,55,1439))=="closed" and phase(T(2,0,0))=="upcoming" and R.calendar(T(2,0,0)).year==2,"year roll 55 -> 56")
	expect(phase(T(1,0,0))=="upcoming" and not R.calendar(T(1,0,0)).announced,"Year start is upcoming")
	expect(R.calendar(-5.0).year==1 and R.calendar(NAN).year==1,"Bad times clamp to year 1")

# ---------- works ----------
func section_works()->void:
	rec=R.fresh()
	carry={}
	expect(R.valid(rec) and rec.is_empty(),"fresh() is a valid empty record")
	var gust:=do(A,"sign","",T(1,21,720),false,"Sign on the gust day refused")
	expect(gust.message==R.TEXT.gust,"Gust message")
	var up:=do(A,"sign","",T(1,20,720),false,"Sign before the gust refused")
	expect(up.message==R.TEXT.upcoming,"Upcoming message")
	var wait:=do(A,"vane","",T(1,23,720),false,"Vane while waiting refused")
	expect(wait.message==R.TEXT.waiting%11 and wait.message.contains("11"),"Waiting message names day 11")
	do(A,"sign","",T(1,24,539),false,"Sign at 08:59 refused")
	do(A,"watch","",T(1,24,539),false,"Watch at 08:59 refused")
	do(A,"snack","",T(1,24,539),false,"Snack at 08:59 refused")
	do(A,"sign","",T(1,25,600),false,"Sign after the open day refused")
	do(A,"sign","",T(1,24,1100),false,"Sign while closing refused")
	do(A,"wave","",T(1,24,600),false,"Unknown verb refused")
	do("","sign","",T(1,24,600),false,"Empty actor refused")
	var s:=do(A,"sign","",T(1,24,540),true,"Sign at 09:00")
	expect(s.event=="sign" and s.year==1 and rec.years["1"].sign==true and rec.log[A]["1"].sign==true and rec.years["1"].helpers==1,"Sign recorded, helper counted")
	var again:=do(B,"sign","",T(1,24,541),false,"Duplicate sign refused for anyone")
	expect(again.message==R.TEXT.sign_done,"sign_done message")
	var v:=do(A,"vane","",T(1,24,550),true,"Vane")
	expect(v.event=="vane" and rec.years["1"].vane==true and rec.years["1"].spins==1 and rec.years["1"].helpers==1,"Vane first turn: helpers unchanged for the same person")
	do(B,"vane","",T(1,24,551),true,"Vane again by B")
	expect(rec.years["1"].spins==2 and rec.years["1"].helpers==2 and rec.log[B]["1"].vane==true,"Spins increment, helper B counted once")
	do(B,"vane","",T(1,24,552),true,"Vane third")
	expect(rec.years["1"].spins==3 and rec.years["1"].helpers==2,"Helpers do not double count")
	expect(R.valid(rec) and rec.keys().size()==2 and rec.has("years") and rec.has("log"),"Record only holds years + log (no inventory/coin keys)")
	expect(not JSON.stringify(rec).contains("coin") and not JSON.stringify(rec).contains("inventory") and not JSON.stringify(rec).contains("item"),"No reward-like keys in the record")
	# 蓋住 VANE_SPIN_CAP
	var capped:Dictionary={"years":{"1":{"sign":false,"ropes":[false,false,false],"vane":true,"spins":R.VANE_SPIN_CAP,"done_minute":-1,"snack":0,"helpers":1}},"log":{A:{"1":{"sign":false,"ropes":0,"vane":true,"snack":false,"watch":false}}}}
	var r:=R.apply(capped,{},A,"vane","",T(1,24,600))
	expect(r.ok and r.state.years["1"].spins==R.VANE_SPIN_CAP,"Spins are capped")
	# 原 raw 不被修改
	var raw:Dictionary={}
	var copy:=JSON.stringify(raw)
	R.apply(raw,{},A,"sign","",T(1,24,600))
	expect(JSON.stringify(raw)==copy,"apply never mutates raw")

# ---------- carry ----------
func section_carry()->void:
	rec=R.fresh()
	carry={}
	var t:=T(1,24,600)
	var take:=do(A,"rope_take","0",t,true,"A takes coil 0")
	expect(take.event=="rope_take" and carry.has(A) and carry[A].rope==0 and carry[A].year==1 and rec.is_empty(),"Carry set, record unchanged")
	do(B,"rope_take","0",t,false,"B cannot take the carried coil")
	expect(do(B,"rope_take","0",t,false,"again").message==R.TEXT.rope_gone,"rope_gone message")
	do(A,"rope_take","1",t,false,"A cannot take a second coil")
	expect(do(A,"rope_take","1",t,false,"carrying msg").message==R.TEXT.carrying,"carrying message")
	do(B,"rope_set","",t,false,"B has nothing to set")
	expect(do(B,"rope_set","",t,false,"no_rope msg").message==R.TEXT.no_rope,"no_rope message")
	for bad in ["3","-1","x","","01","1.0"," 1"]:
		do(B,"rope_take",bad,t,false,"Bad rope arg '%s'"%bad)
	expect(not carry.has(B),"B still carries nothing")
	var view:=R.public_view(rec,carry,t,{})
	expect(view.ropes==["carried","ground","ground"],"Public ropes: carried/ground/ground")
	# 釋放
	var released:=R.release(carry,A)
	expect(released.is_empty() and carry.has(A),"release() returns a copy without the actor")
	do(A,"rope_drop","",t,true,"A drops")
	expect(carry.is_empty() and rec.is_empty(),"Drop clears the carry, record unchanged")
	var none:=do(A,"rope_drop","",t,true,"Drop with nothing is ok")
	expect(none.event=="rope_drop" and none.message==R.MSG.rope_drop_none,"Empty drop message")
	do(B,"rope_take","0",t,true,"B can take the released coil")
	do(A,"rope_take","1",t,true,"A takes coil 1")
	do(A,"rope_set","",t,true,"A sets coil 1")
	expect(rec.years["1"].ropes==[false,true,false] and rec.log[A]["1"].ropes==1 and not carry.has(A) and rec.years["1"].helpers==1,"Coil 1 stowed, carry released, helper counted")
	do(B,"rope_take","1",t,false,"Stowed coil cannot be taken")
	do(B,"rope_set","",t,true,"B sets coil 0")
	do(A,"rope_take","2",t,true,"A takes coil 2")
	do(A,"rope_set","",t,true,"A sets coil 2")
	expect(rec.years["1"].ropes==[true,true,true] and rec.years["1"].helpers==2 and rec.log[B]["1"].ropes==1 and rec.log[A]["1"].ropes==2,"Ropes 3/3 split across two actors, 2 helpers")
	do(A,"rope_take","0",t,false,"Everything is stowed")
	# 過期
	carry={}
	rec=R.fresh()
	R.apply(rec,carry,A,"rope_take","0",t)
	var live:=R.apply(rec,{},A,"rope_take","0",t)
	expect(live.carry.has(A) and R.expire(live.carry,T(1,24,1079)).has(A),"Carry survives to 17:59")
	expect(R.expire(live.carry,T(1,24,1080)).is_empty(),"Carry expires at 18:00 (phase leaves open)")
	expect(R.expire(live.carry,T(1,25,600)).is_empty() and R.expire(live.carry,T(2,24,600)).is_empty(),"Carry expires next day / next year")
	var stale:=R.apply(rec,live.carry,B,"rope_take","0",T(1,24,1080))
	expect(not stale.ok and stale.carry.is_empty(),"apply expires stale carry first")
	var sneaky:=R.apply(rec,{A:{"rope":0,"year":2}},B,"rope_take","0",t)
	expect(sneaky.ok,"Carry from another year is ignored (coil is free)")
	var drop_closed:=R.apply(rec,live.carry,A,"rope_drop","",T(1,24,1100))
	expect(drop_closed.ok and drop_closed.carry.is_empty(),"rope_drop works in any phase")
	var late_set:=R.apply(rec,live.carry,A,"rope_set","",T(1,24,1085))
	expect(not late_set.ok and late_set.state=={},"rope_set after 18:00 refused")
	var pub:=JSON.stringify(R.public_view(rec,live.carry,t,{}))
	expect(not pub.contains(A) and not pub.contains("repair-"),"public_view contains no actor strings")

# ---------- snack ----------
func complete_all(t:float)->void:
	do(A,"sign","",t,true,"complete: sign")
	for i in range(3):
		do(B if i%2==0 else A,"rope_take",str(i),t,true,"complete: take %d"%i)
		do(B if i%2==0 else A,"rope_set","",t,true,"complete: set %d"%i)
	do(A,"vane","",t,true,"complete: vane")

func section_snack()->void:
	rec=R.fresh()
	carry={}
	var early:=T(1,24,780)
	var s0:=do(A,"snack","",early,false,"Snack with nothing done")
	expect(s0.message==R.TEXT.snack_wait%3,"snack_wait shows 3 remaining")
	do(A,"sign","",early,true,"sign")
	expect(do(A,"snack","",early,false,"still short").message==R.TEXT.snack_wait%2,"snack_wait shows 2 remaining after the sign")
	do(A,"vane","",early,true,"vane")
	expect(do(A,"snack","",early,false,"still short 2").message==R.TEXT.snack_wait%1,"snack_wait shows 1 remaining")
	for i in range(3):
		do(B,"rope_take",str(i),early,true,"take")
		do(B,"rope_set","",early,true,"set")
	expect(rec.years["1"].done_minute==780,"done_minute recorded when the third work completes")
	var snack_early:=do(A,"snack","",T(1,24,839),false,"Snack at 13:59 refused")
	expect(snack_early.message==R.TEXT.snack_early,"snack_early message")
	var ok:=do(A,"snack","",T(1,24,840),true,"Snack at 14:00")
	expect(ok.event=="snack" and rec.years["1"].snack==1 and rec.log[A]["1"].snack==true and ok.message!="","First snack recorded")
	var rep:=do(A,"snack","",T(1,24,900),true,"Repeat snack is ok")
	expect(rep.event=="snack_again" and rep.message==R.TEXT.snack_done and rec.years["1"].snack==1,"Repeat does not double count")
	do(B,"snack","",T(1,24,900),true,"B snack")
	expect(rec.years["1"].snack==2,"Second person counts")
	do(C,"snack","",T(1,24,1090),true,"Snack in the closing window")
	expect(rec.years["1"].snack==3 and rec.years["1"].helpers==2,"Snack-only person is not a helper")
	do(C,"snack","",T(1,24,1110),false,"Snack at 18:30 refused")
	do(C,"watch","",T(1,24,1109),true,"Watch in closing")
	do(C,"watch","",T(1,24,1110),false,"Watch at 18:30 refused")
	var p:=R.public_view(rec,carry,T(1,24,900),{})
	expect(p.complete and p.snack and p.snack_count==3 and p.helpers==2 and p.pennants and p.sign.done and p.vane.done and p.ropes==["stowed","stowed","stowed"],"Public view of a completed day")
	expect(not R.public_view(rec,carry,T(1,24,839),{}).snack and R.public_view(rec,carry,T(1,24,1100),{}).snack and R.public_view(rec,carry,T(1,24,1100),{}).pennants and not R.public_view(rec,carry,T(1,24,1110),{}).pennants,"snack/pennants flags track the clock")

func section_late()->void:
	rec=R.fresh()
	carry={}
	var late:=T(1,24,1070)
	do(A,"sign","",late,true,"late sign")
	do(A,"vane","",late,true,"late vane")
	do(B,"rope_take","0",late,true,"late take 0")
	do(B,"rope_set","",late,true,"late set 0")
	do(B,"rope_take","1",late,true,"late take 1")
	do(B,"rope_set","",late,true,"late set 1")
	do(B,"rope_take","2",T(1,24,1070),true,"late take 2")
	do(B,"rope_set","",T(1,24,1070),true,"late set 2")
	expect(rec.years["1"].done_minute==1070,"Late completion at 17:50 recorded")
	do(A,"sign","",T(1,24,1090),false,"No new work at 18:10")
	do(A,"snack","",T(1,24,1090),true,"Snack at 18:10 after a 17:50 finish")
	do(B,"snack","",T(1,24,1109),true,"Snack at 18:29")
	do(A,"watch","",T(1,24,1090),true,"Watch at 18:10")
	do(A,"snack","",T(1,24,1110),false,"Snack at 18:30 refused")
	do(A,"vane","",T(1,24,1080),false,"Vane at 18:00 refused")

# ---------- colours, years, history ----------
func section_colors_and_years()->void:
	expect(R.current_color({},1)=="faded" and R.current_color(R.fresh(),5)=="faded" and R.current_color(null,1)=="faded","No repair ever -> faded")
	expect(R.year_color(1)=="sea_blue" and R.year_color(2)=="coral" and R.year_color(3)=="kelp" and R.year_color(4)=="sun_gold" and R.year_color(5)=="sea_blue","Year colours cycle")
	rec=R.fresh()
	carry={}
	expect(R.public_view(rec,carry,T(1,24,600),{}).sign.color=="faded","Before any repair: faded")
	do(A,"sign","",T(1,24,600),true,"year 1 sign")
	expect(R.current_color(rec,1)=="sea_blue" and R.public_view(rec,carry,T(1,25,600),{}).sign.color=="sea_blue","Year 1 colour sea_blue after repair")
	var pre:=R.public_view(rec,carry,T(2,10,600),{})
	expect(pre.sign.color=="sea_blue" and not pre.sign.done and not pre.sign.tilted and pre.year==2,"Year 2 before repair: the old colour persists, sign upright outside the event")
	var gust_view:=R.public_view(rec,carry,T(2,22,600),{})
	expect(gust_view.sign.tilted and gust_view.sign.color=="sea_blue" and gust_view.phase=="gust" and gust_view.ropes==["ground","ground","ground"],"Year 2 gust day: tilted, old colour, scattered coils")
	expect(R.public_view(rec,carry,T(2,10,600),{}).ropes==["none","none","none"],"No coils before the gust")
	# year 2: reset + new colour + history
	var t2:=T(2,24,600)
	expect(R.public_view(rec,carry,t2,{}).sign.done==false and R.public_view(rec,carry,t2,{}).ropes==["ground","ground","ground"],"Year 2 starts with a fresh shared state")
	do(B,"sign","",t2,true,"year 2 sign by someone else")
	expect(R.current_color(rec,2)=="coral" and R.current_color(rec,1)=="sea_blue" and R.public_view(rec,carry,t2,{}).sign.color=="coral","Year 2 repair turns the sign coral, year 1 stays sea blue")
	var hist:Array=R.public_view(rec,carry,t2,{}).history
	expect(hist.size()==1 and hist[0].year==1 and hist[0].color=="sea_blue" and hist[0].snack_count==0 and hist[0].helpers==1 and hist[0].complete==false,"History lists year 1 (newest first, past years only)")
	do(A,"watch","",t2,true,"A watches in year 2")
	expect(rec.log[A].has("1") and rec.log[A].has("2") and rec.years.has("2") and rec.years["1"].sign==true,"Both years retained")
	# 歷史排序與上限
	var big:Dictionary={"years":{}}
	for y in range(1,20):big.years[str(y)]={"sign":y%2==0,"ropes":[false,false,false],"vane":false,"spins":0,"done_minute":-1,"snack":0,"helpers":1}
	var h:Array=R.public_view(big,{},T(25,24,600),{}).history
	expect(h.size()==R.MAX_HISTORY_ROWS and h[0].year==19 and h[1].year==18 and h[0].color==R.current_color(big,19),"History is newest-first and bounded")
	# 年份上限修剪
	var many:Dictionary={"years":{}}
	for y in range(1,R.MAX_YEARS+1):many.years[str(y)]={"sign":false,"ropes":[false,false,false],"vane":false,"spins":0,"done_minute":-1,"snack":0,"helpers":0}
	expect(R.valid(many),"MAX_YEARS entries are valid")
	var overflow:=R.apply(many,{},A,"sign","",T(R.MAX_YEARS+5,24,600))
	expect(overflow.ok and overflow.state.years.size()<=R.MAX_YEARS and not overflow.state.years.has("1"),"Adding past MAX_YEARS drops the oldest year")

# ---------- views ----------
func section_views()->void:
	rec=R.fresh()
	carry={}
	var t:=T(1,24,600)
	var idle:=R.view(rec,carry,A,t)
	expect(idle.year==1 and idle.phase=="open" and idle.carrying==-1 and idle.this_year.is_empty() and idle.journal.is_empty() and idle.unlocked==false,"Fresh view: locked journal")
	expect(idle.can.sign and idle.can.rope_take and not idle.can.rope_set and idle.can.vane and not idle.can.snack and idle.can.watch,"Fresh can{}")
	do(A,"rope_take","2",t,true,"A carries")
	var carrier:=R.view(rec,carry,A,t)
	expect(carrier.carrying==2 and carrier.can.rope_set and not carrier.can.rope_take,"Carrier view")
	expect(R.view(rec,carry,B,t).carrying==-1 and not R.view(rec,carry,A,T(1,24,1090)).can.rope_set,"Other actor / later phase do not see the carry")
	do(A,"rope_set","",t,true,"A sets")
	expect(R.view(rec,carry,A,t).unlocked and R.view(rec,carry,A,t).journal.size()==1,"A rope unlocks the journal")
	expect(not R.view(rec,carry,B,t).unlocked,"Other player's journal stays locked")
	var watcher:=do(C,"watch","",t,true,"C only watches")
	var cv:=R.view(rec,carry,C,t)
	expect(cv.unlocked and cv.journal.size()==1 and cv.journal[0].watch==true and cv.journal[0].sign==false and cv.journal[0].ropes==0 and cv.journal[0].snack==false and cv.this_year.watch==true,"Watching unlocks a page without any work")
	expect(watcher.event=="watch" and rec.years.is_empty()==false and rec.years["1"].helpers==1,"Watching creates no helper")
	complete_rest(t)
	var snack_view:=R.view(rec,carry,B,T(1,24,900))
	expect(snack_view.can.snack and not snack_view.can.sign and snack_view.can.vane and not snack_view.can.rope_take,"can.snack after completion at 15:00; sign done, coils gone")
	do("snacker","snack","",T(1,24,900),true,"snack-only person")
	var sv:=R.view(rec,carry,"snacker",T(1,24,900))
	expect(sv.unlocked and sv.journal[0].snack==true and sv.journal[0].complete==true and sv.journal[0].color=="sea_blue" and sv.journal[0].year==1,"Snack-only unlocks the journal with colour and complete")
	var jt:=JSON.stringify(R.view(rec,carry,A,t))
	expect(not jt.contains(B) and not jt.contains(C) and not jt.contains("snacker"),"Own view has no other actor strings")
	# 多年手帳：新到舊
	do(A,"sign","",T(2,24,600),true,"year 2 sign by A")
	var mv:=R.view(rec,carry,A,T(2,30,0))
	expect(mv.journal.size()==2 and mv.journal[0].year==2 and mv.journal[1].year==1 and mv.journal[0].color=="coral" and mv.journal[1].color=="sea_blue" and mv.this_year.sign==true,"Journal newest first across years")
	expect(R.cue("sign")=="wangan_sign_tap" and R.cue("rope_set")=="wangan_rope_set" and R.cue("vane")=="wangan_vane" and R.cue("snack")=="wangan_snack" and R.cue("watch")=="" and R.cue("rope_take")=="" and R.cue("")=="","cue() maps events")

func complete_rest(t:float)->void:
	do(A,"sign","",t,true,"rest: sign")
	do(A,"vane","",t,true,"rest: vane")
	for i in [0,1]:
		do(B,"rope_take",str(i),t,true,"rest: take")
		do(B,"rope_set","",t,true,"rest: set")

# ---------- valid ----------
func entry(extra:Dictionary={})->Dictionary:
	var e:Dictionary={"sign":true,"ropes":[true,false,true],"vane":true,"spins":3,"done_minute":-1,"snack":1,"helpers":2}
	e.merge(extra,true)
	return e

func logrow(extra:Dictionary={})->Dictionary:
	var e:Dictionary={"sign":true,"ropes":2,"vane":false,"snack":true,"watch":false}
	e.merge(extra,true)
	return e

func section_valid()->void:
	var good:Dictionary={"years":{"1":entry()},"log":{A:{"1":logrow()}}}
	expect(R.valid({}) and R.valid(good) and R.valid({"years":{}}) and R.valid({"log":{}}),"Valid shapes")
	var roundtrip:Variant=JSON.parse_string(JSON.stringify(good))
	expect(R.valid(roundtrip) and roundtrip.years["1"].spins is float,"Floats from a JSON round trip are accepted")
	var applied:=R.apply(roundtrip,{},A,"vane","",T(1,24,600))
	expect(applied.ok and applied.state.years["1"].spins is int and applied.state.years["1"].spins==4 and applied.state.log[A]["1"].ropes is int,"apply normalizes floats back to ints")
	var junk:Array=[null,5,"x",[],true,{"x":1},{"years":[]},{"log":[]},{"years":{"1":5}},{"years":{"0":entry()}},{"years":{"-1":entry()}},{"years":{"01":entry()}},{"years":{"a":entry()}},{"years":{"100001":entry()}},
		{"years":{"1":entry({"ropes":[true,false]})}},{"years":{"1":entry({"ropes":[1,0,1]})}},{"years":{"1":entry({"sign":1})}},{"years":{"1":entry({"spins":-1})}},{"years":{"1":entry({"spins":R.VANE_SPIN_CAP+1})}},
		{"years":{"1":entry({"spins":1.5})}},{"years":{"1":entry({"done_minute":1440})}},{"years":{"1":entry({"done_minute":-2})}},{"years":{"1":entry({"snack":-1})}},{"years":{"1":entry({"helpers":R.MAX_ACTORS+1})}},
		{"years":{"1":entry({"extra":1})}},{"years":{"1":{"sign":true}}},{"log":{"":{"1":logrow()}}},{"log":{A:5}},{"log":{A:{"1":logrow({"ropes":4})}}},{"log":{A:{"1":logrow({"watch":"yes"})}}},
		{"log":{A:{"1":logrow({"snack":1})}}},{"log":{A:{"x":logrow()}}},{"log":{A:{"1":{"sign":true}}}},{"unknown":{}},{"years":{},"extra":1},{"years":{"1":entry({"spins":NAN})}},{"years":{"1":entry({"spins":INF})}}]
	var all_bad:=true
	for item in junk:
		if R.valid(item):
			all_bad=false
			push_error("junk accepted: "+JSON.stringify(item))
	expect(all_bad,"Junk records are invalid")
	var wide:Dictionary={"years":{}}
	for y in range(1,R.MAX_YEARS+2):wide.years[str(y)]=entry()
	expect(not R.valid(wide),"More than MAX_YEARS years invalid")
	var names:Dictionary={"log":{}}
	for i in range(R.MAX_ACTORS+1):names.log["a%d"%i]={}
	expect(not R.valid(names),"More than MAX_ACTORS actors invalid")
	expect(not R.valid({"log":{"x".repeat(R.MAX_ACTOR_LEN+1):{}}}) and R.valid({"log":{"x".repeat(R.MAX_ACTOR_LEN):{}}}),"Actor key length bound")
	var bad:=R.apply({"years":5},{},A,"sign","",T(1,24,600))
	expect(not bad.ok and bad.state=={"years":5},"apply on an invalid record fails and returns a copy")
	expect(not R.apply(rec,{},"x".repeat(R.MAX_ACTOR_LEN+1),"sign","",T(1,24,600)).ok,"Oversize actor refused")
	# 滿人數
	var full:Dictionary={"log":{}}
	for i in range(R.MAX_ACTORS):full.log["p%d"%i]={}
	expect(R.valid(full) and not R.apply(full,{},"newcomer","sign","",T(1,24,600)).ok and R.apply(full,{},"p1","sign","",T(1,24,600)).ok,"Full ledger refuses newcomers only")
	var pub:=JSON.stringify(R.public_view({"years":5},{},T(1,24,600),{}))
	expect(pub.contains("\"phase\""),"public_view tolerates a bad record")

# ---------- sites ----------
func section_sites()->void:
	var empty:=R.sites({})
	for site in R.SITE_IDS:
		expect(empty[site]==R.SITE_CANDIDATES[site][0],"Free state: %s uses its primary candidate"%site)
	var all_cells:Array=[]
	for site in R.SITE_IDS:all_cells.append(empty[site])
	var seen:={}
	for cell in all_cells:seen[cell]=true
	expect(seen.size()==R.SITE_IDS.size(),"Six distinct primary cells")
	for layer in ["objects","crops","forest","roofs","ground"]:
		var snap:={layer:{"36,41":{"x":1}}}
		expect(R.sites(snap).sign==Vector2i(37,41) and R.sites(snap).vane==Vector2i(40,43),"Occupied candidate in %s -> next candidate (others unchanged)"%layer)
	var all_occupied:Dictionary={"objects":{}}
	for site in R.SITE_IDS:
		for cell in R.SITE_CANDIDATES[site]:all_occupied.objects["%d,%d"%[cell.x,cell.y]]={}
	var fb:=R.sites(all_occupied)
	for site in R.SITE_IDS:expect(fb[site]==R.SITE_FALLBACK[site],"All occupied -> fallback for %s"%site)
	var guard:=func(cell:Vector2i)->bool:return cell==Vector2i(36,45)
	expect(R.sites({},guard).shed==Vector2i(35,45),"An unrelated blocked cell changes nothing")
	var shed_guard:=func(cell:Vector2i)->bool:return cell==Vector2i(35,45)
	expect(R.sites({},shed_guard).shed==Vector2i(36,45) and R.sites({},shed_guard).sign==Vector2i(36,41),"A blocked primary moves only that site")
	var arrays:Dictionary=R.public_view({},{},T(1,24,600),R.sites({})).sites
	expect(arrays.sign==[36,41] and arrays.shed==[35,45] and arrays.size()==6,"public_view carries resolved cells as arrays")
	var untouched:={"objects":{"36,41":{"type":"chest"}}}
	var snapshot:=JSON.stringify(untouched)
	R.sites(untouched)
	expect(JSON.stringify(untouched)==snapshot,"sites() never edits the snapshot")
