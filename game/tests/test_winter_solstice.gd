extends SceneTree
## Rule tests for res://scripts/winter_solstice.gd（冬至・暖灶湯圓），只透過公開介面：
## constants, fresh, valid, calendar, apply, view.
const Sol=preload("res://scripts/winter_solstice.gd")
const Weather=preload("res://scripts/weather.gd")
const DAY:=1440.0
const YEAR:=56.0*1440.0
const INVITE:=48.0*DAY+600.0
const OPEN:=49.0*DAY+600.0
const OPEN_END:=52.0*DAY-0.001
const REPLAY:=52.0*DAY+600.0
const IDS:=["cook-alpha-q7k2","cook-beta-m4x9","cook-gamma-z1p8","cook-delta-c6w3","cook-eps-n5v0"]
const A:="cook-alpha-q7k2"
const B:="cook-beta-m4x9"
const C:="cook-gamma-z1p8"
const D:="cook-delta-c6w3"
const E:="cook-eps-n5v0"
const VIEW_KEYS:=["batch","calendar","carried_destinations","carrying","claimed","contributed","earned","joined"]
const BATCH_VIEW_KEYS:=["bowls","minutes","red","served","stage","white"]
var checks:=0
var failures:=0

func expect(value:bool,message:String)->void:
	checks+=1
	if not value:
		failures+=1
		push_error("FAIL "+message)

func _init()->void:
	section_constants()
	section_calendar()
	section_solo()
	section_early_scoop()
	section_coop()
	section_simultaneous()
	section_replay()
	section_reload()
	section_rollover()
	section_retry()
	section_malformed()
	section_privacy()
	section_carry_basic()
	section_carry_compete()
	section_carry_awards()
	section_carry_reload()
	section_carry_replay()
	section_carry_malformed()
	section_carry_privacy()
	print("WINTER_SOLSTICE_TESTS checks=%d failures=%d"%[checks,failures])
	quit(int(failures>0 or checks==0))

# ---------- helpers ----------

func act(rec:Dictionary,id:String,kind:String,t:float,arg:String="")->Dictionary:
	var r:Variant=Sol.apply(rec,id,kind,t,arg)
	var out:Dictionary={}
	if typeof(r)==TYPE_DICTIONARY:
		out=r
	expect(typeof(r)==TYPE_DICTIONARY,"apply returns Dictionary for "+kind)
	expect(typeof(out.get("ok",null))==TYPE_BOOL,"apply has bool ok for "+kind)
	expect(typeof(out.get("reward",null))==TYPE_BOOL,"apply has bool reward for "+kind)
	var m:Variant=out.get("message",null)
	expect(typeof(m)==TYPE_STRING and String(m)!="","apply has message for "+kind)
	return out

func okay(r:Dictionary)->bool:
	return typeof(r.get("ok",null))==TYPE_BOOL and bool(r["ok"])

func flag(d:Dictionary,key:String)->bool:
	var v:Variant=d.get(key,null)
	return typeof(v)==TYPE_BOOL and bool(v)

func num(d:Dictionary,key:String)->int:
	var v:Variant=d.get(key,null)
	if typeof(v)==TYPE_INT or typeof(v)==TYPE_FLOAT:
		return int(v)
	return -999

func txt(d:Dictionary,key:String)->String:
	var v:Variant=d.get(key,null)
	if typeof(v)==TYPE_STRING:
		return String(v)
	return "<missing>"

func arr(d:Dictionary,key:String)->Array:
	var v:Variant=d.get(key,null)
	if typeof(v)==TYPE_ARRAY:
		return v
	return ["<missing>"]

func fails(rec:Dictionary,id:String,kind:String,t:float,arg:String,msg:String)->Dictionary:
	var before:PackedByteArray=var_to_bytes(rec)
	var r:Dictionary=act(rec,id,kind,t,arg)
	expect(not okay(r),msg+" fails")
	expect(not flag(r,"reward"),msg+" gives no reward")
	expect(var_to_bytes(rec)==before,msg+" leaves record unchanged")
	return r

func passes(rec:Dictionary,id:String,kind:String,t:float,arg:String,msg:String)->Dictionary:
	var r:Dictionary=act(rec,id,kind,t,arg)
	expect(okay(r),msg+" ok")
	expect(bool(Sol.valid(rec)),msg+" keeps record valid")
	return r

func vw(rec:Dictionary,id:String,t:float)->Dictionary:
	var v:Variant=Sol.view(rec,id,t)
	if typeof(v)==TYPE_DICTIONARY:
		return v
	expect(false,"view returns Dictionary")
	return {}

func bat(rec:Dictionary,id:String,t:float)->Dictionary:
	var b:Variant=vw(rec,id,t).get("batch",{})
	if typeof(b)==TYPE_DICTIONARY:
		return b
	return {}

func cal(t:float)->Dictionary:
	var c:Variant=Sol.calendar(t)
	if typeof(c)==TYPE_DICTIONARY:
		return c
	return {}

func new_rec()->Dictionary:
	var f:Variant=Sol.fresh()
	if typeof(f)==TYPE_DICTIONARY:
		return f
	return {}

func reload(rec:Dictionary)->Dictionary:
	var p:Variant=JSON.parse_string(JSON.stringify(rec))
	expect(typeof(p)==TYPE_DICTIONARY,"JSON round trip parses")
	if typeof(p)==TYPE_DICTIONARY:
		return p
	return {}

## 單人煮一整鍋到浮起：join、紅白各二、boil；回傳下鍋時間。
func cook_solo(rec:Dictionary,id:String,t:float)->float:
	passes(rec,id,"join",t,"","cook join")
	for color in ["red","red","white","white"]:
		passes(rec,id,"roll",t,color,"cook roll "+color)
	passes(rec,id,"boil",t,"","cook boil")
	return ceilf(t)

func earned_record()->Dictionary:
	var rec:=new_rec()
	var s:=cook_solo(rec,A,OPEN)
	passes(rec,A,"scoop",s+6.0,"","earned_record scoop")
	passes(rec,A,"gift",s+6.0,"xiaoli","earned_record gift")
	return rec

# ---------- sections ----------

func section_constants()->void:
	var cm:Dictionary=(Sol as Script).get_script_constant_map()
	expect(String(cm.get("KEY",""))=="winter_solstice","KEY")
	expect(String(cm.get("VIEW_KEY",""))=="own_winter_solstice","VIEW_KEY")
	expect(String(cm.get("ACTION",""))=="winter_solstice","ACTION")
	expect(String(cm.get("KEEPSAKE",""))=="solstice_pattern_bowl","KEEPSAKE")
	expect(String(cm.get("KEEPSAKE_NAME",""))=="花紋湯碗","KEEPSAKE_NAME")
	expect(cm.get("RESIDENTS",{})=={"xiaoli":"小栗","milu":"米露","aru":"阿榆"},"RESIDENTS")
	expect(cm.get("ACTIONS",[])==["join","roll","boil","scoop","gift","claim","restart","take","put_back","deliver"],"ACTIONS")
	expect(int(cm.get("YEAR_DAYS",0))==Weather.DAYS_PER_SEASON*4,"YEAR_DAYS matches Weather")
	var f:Variant=Sol.fresh()
	expect(typeof(f)==TYPE_DICTIONARY and (f as Dictionary).is_empty(),"fresh empty")
	expect(bool(Sol.valid(new_rec())),"fresh valid")

func section_calendar()->void:
	expect(Weather.season_on_day(42.0)=="winter" and Weather.season_on_day(41.0)=="autumn","winter starts at doy 42")
	expect(Weather.season_on_day(48.0)=="winter" and Weather.season_on_day(55.0)=="winter","festival days are winter")
	var cases:=[
		[0.0,"upcoming",1,0],
		[48.0*DAY-0.001,"upcoming",1,47],
		[48.0*DAY,"invite",1,48],
		[49.0*DAY-0.001,"invite",1,48],
		[49.0*DAY,"open",1,49],
		[51.0*DAY+5.0,"open",1,51],
		[OPEN_END,"open",1,51],
		[52.0*DAY,"replay",1,52],
		[YEAR-0.001,"replay",1,55],
		[YEAR,"upcoming",2,0],
		[YEAR+INVITE,"invite",2,48],
		[YEAR+OPEN,"open",2,49],
		[YEAR+REPLAY,"replay",2,52],
		[-50.0,"upcoming",1,0],
		[NAN,"upcoming",1,0],
		[INF,"upcoming",1,0],
	]
	for cs in cases:
		var c:=cal(cs[0])
		expect(txt(c,"phase")==cs[1],"phase at %s is %s"%[str(cs[0]),cs[1]])
		expect(num(c,"year")==cs[2],"year at %s"%str(cs[0]))
		expect(num(c,"day")==cs[3],"day at %s"%str(cs[0]))
	var rec:=new_rec()
	for kind in ["join","roll","boil","scoop","gift"]:
		var arg:="red" if kind=="roll" else ("milu" if kind=="gift" else "")
		fails(rec,A,kind,10.0*DAY,arg,"upcoming "+kind)
		fails(rec,A,kind,INVITE,arg,"invite "+kind)
	expect(rec.is_empty(),"nothing written before open")
	var v:=vw(rec,A,INVITE)
	expect(txt(v.get("calendar",{}),"phase")=="invite","view calendar invite")
	expect(txt(bat(rec,A,INVITE),"stage")=="idle","idle batch before open")

func section_solo()->void:
	var rec:=new_rec()
	fails(rec,A,"roll",OPEN,"red","roll before join")
	var r:=passes(rec,A,"join",OPEN,"","solo join")
	expect(not flag(r,"rejoined") and not flag(r,"earned_now"),"first join")
	var v:=vw(rec,A,OPEN)
	expect(flag(v,"joined") and not flag(v,"contributed"),"joined but not contributed")
	fails(rec,A,"roll",OPEN,"","roll without colour")
	fails(rec,A,"roll",OPEN,"green","roll unknown colour")
	fails(rec,A,"roll",OPEN,"Red","roll bad case")
	fails(rec,A,"boil",OPEN,"","boil empty pot")
	passes(rec,A,"roll",OPEN,"red","red 1")
	expect(txt(bat(rec,A,OPEN),"stage")=="dough","dough after first roll")
	expect(flag(vw(rec,A,OPEN),"contributed"),"roll counts as contribution")
	passes(rec,A,"roll",OPEN,"red","red 2")
	fails(rec,A,"roll",OPEN,"red","over-roll red")
	fails(rec,A,"boil",OPEN,"","boil without white")
	passes(rec,A,"roll",OPEN,"white","white 1")
	passes(rec,A,"roll",OPEN,"white","white 2")
	fails(rec,A,"roll",OPEN,"white","over-roll white")
	var b:=bat(rec,A,OPEN)
	expect(num(b,"red")==2 and num(b,"white")==2 and txt(b,"stage")=="dough","two of each")
	fails(rec,A,"boil",OPEN,"now","boil with arg")
	r=passes(rec,A,"boil",OPEN,"","boil")
	var rb:Dictionary=r.get("batch",{})
	expect(txt(rb,"stage")=="boiling" and num(rb,"minutes")==6,"boil result shows 6 minutes")
	fails(rec,A,"boil",OPEN+1.0,"","boil twice")
	fails(rec,A,"roll",OPEN+1.0,"red","roll after boil")
	b=bat(rec,A,OPEN+2.5)
	expect(txt(b,"stage")=="boiling" and num(b,"minutes")==4,"minutes count down (ceil)")
	fails(rec,A,"gift",OPEN+6.0,"xiaoli","gift before scoop")
	expect(txt(bat(rec,A,OPEN+6.0),"stage")=="floating","floating after 6 minutes")
	fails(rec,A,"scoop",OPEN+6.0,"x","scoop with arg")
	r=passes(rec,A,"scoop",OPEN+6.0,"","scoop")
	b=bat(rec,A,OPEN+6.0)
	expect(txt(b,"stage")=="serving" and num(b,"bowls")==3,"3 bowls")
	fails(rec,A,"scoop",OPEN+7.0,"","scoop twice")
	fails(rec,A,"restart",OPEN+7.0,"","cannot discard full bowls")
	fails(rec,A,"gift",OPEN+7.0,"","gift without recipient")
	fails(rec,A,"gift",OPEN+7.0,"grandma","gift unknown resident")
	fails(rec,A,"claim",OPEN+7.0,"","claim before gift")
	r=passes(rec,A,"gift",OPEN+7.0,"milu","gift milu")
	expect(flag(r,"earned_now") and txt(r,"message").find("米露")!=-1,"first gift earns")
	expect(not flag(r,"reward"),"gift is not itself the reward")
	fails(rec,A,"gift",OPEN+7.0,"milu","gift milu twice")
	r=passes(rec,A,"gift",OPEN+8.0,"xiaoli","gift xiaoli")
	expect(not flag(r,"earned_now"),"second gift no re-earn")
	passes(rec,A,"gift",OPEN+8.0,"aru","gift aru")
	b=bat(rec,A,OPEN+8.0)
	expect(num(b,"bowls")==0 and b.get("served",[])==["milu","xiaoli","aru"],"all served")
	fails(rec,A,"gift",OPEN+8.0,"aru","gift after empty")
	v=vw(rec,A,OPEN+8.0)
	expect(flag(v,"earned") and not flag(v,"claimed"),"earned in view")
	fails(rec,A,"claim",OPEN+8.0,"x","claim with arg")
	r=passes(rec,A,"claim",OPEN+8.0,"","claim")
	expect(flag(r,"reward") and txt(r,"keepsake")=="solstice_pattern_bowl","claim rewards bowl")
	v=vw(rec,A,OPEN+8.0)
	expect(flag(v,"claimed") and flag(v,"earned"),"claimed in view")
	fails(rec,A,"claim",OPEN+9.0,"","second claim")
	passes(rec,A,"restart",OPEN+9.0,"","start a second pot after all deliveries")
	expect(txt(bat(rec,A,OPEN+9.0),"stage")=="idle" and flag(vw(rec,A,OPEN+9.0),"claimed"),"the empty pot keeps lifetime awards")
	passes(rec,A,"roll",OPEN+9.0,"white","the new pot accepts dough again")

func section_early_scoop()->void:
	var rec:=new_rec()
	passes(rec,A,"join",OPEN,"","join")
	fails(rec,A,"scoop",OPEN,"","scoop idle pot")
	passes(rec,A,"roll",OPEN,"red","roll")
	fails(rec,A,"scoop",OPEN,"","scoop dough")
	passes(rec,A,"roll",OPEN,"red","roll")
	passes(rec,A,"roll",OPEN,"white","roll")
	passes(rec,A,"roll",OPEN,"white","roll")
	# 非整數時間下鍋：進位到下一分鐘，保證煮滿 6 分鐘。
	var t:=OPEN+10.4
	passes(rec,A,"boil",t,"","boil at fractional time")
	var r:=fails(rec,A,"scoop",t+0.1,"","scoop immediately")
	expect(txt(r,"message").find("6")!=-1,"early scoop tells remaining minutes")
	fails(rec,A,"scoop",t+5.9,"","scoop at 5.9 minutes")
	fails(rec,A,"scoop",OPEN+16.999,"","scoop just before 6 full minutes")
	expect(txt(bat(rec,A,OPEN+16.999),"stage")=="boiling","still boiling just before")
	expect(num(bat(rec,A,OPEN+16.999),"minutes")==1,"one minute left shown")
	fails(rec,A,"gift",OPEN+16.0,"aru","gift while boiling")
	expect(not flag(vw(rec,A,OPEN+16.0),"earned"),"no earn from early attempts")
	passes(rec,A,"scoop",OPEN+17.0,"","scoop at exactly 6 full minutes")

func section_coop()->void:
	var rec:=new_rec()
	passes(rec,A,"join",OPEN,"","A join")
	passes(rec,B,"join",OPEN,"","B join")
	passes(rec,C,"join",OPEN,"","C join (observer)")
	fails(rec,D,"roll",OPEN,"red","D roll without join")
	passes(rec,A,"roll",OPEN,"red","A red")
	passes(rec,B,"roll",OPEN,"red","B red")
	fails(rec,A,"roll",OPEN,"red","third red rejected")
	passes(rec,A,"roll",OPEN,"white","A white")
	expect(num(bat(rec,C,OPEN),"red")==2 and num(bat(rec,C,OPEN),"white")==1,"observer sees shared pot")
	expect(num(bat(rec,E,OPEN),"red")==2,"outsider sees shared pot")
	expect(num(bat(rec,"",OPEN),"red")==2,"anonymous sees shared pot")
	passes(rec,A,"roll",OPEN,"white","A white 2")
	passes(rec,B,"boil",OPEN+1.0,"","B boils")
	fails(rec,A,"boil",OPEN+1.0,"","A boil duplicate")
	fails(rec,C,"scoop",OPEN+3.0,"","C early scoop")
	expect(not flag(vw(rec,C,OPEN+3.0),"contributed"),"failed scoop is not contribution")
	passes(rec,A,"scoop",OPEN+7.0,"","A scoops")
	fails(rec,B,"scoop",OPEN+7.0,"","B scoop duplicate")
	var r:=passes(rec,B,"gift",OPEN+8.0,"xiaoli","B gifts xiaoli")
	expect(flag(r,"earned_now"),"gifter earns")
	expect(flag(vw(rec,A,OPEN+8.0),"earned"),"A earned as contributor")
	expect(flag(vw(rec,B,OPEN+8.0),"earned"),"B earned")
	expect(not flag(vw(rec,C,OPEN+8.0),"earned") and not flag(vw(rec,C,OPEN+8.0),"contributed"),"observer C not earned")
	fails(rec,A,"gift",OPEN+8.0,"xiaoli","A cannot re-gift xiaoli")
	# 之後才來的人送下一碗也能得到
	passes(rec,E,"join",OPEN+9.0,"","E join late")
	r=passes(rec,E,"gift",OPEN+9.0,"milu","E gifts milu")
	expect(flag(r,"earned_now"),"late gifter earns")
	expect(flag(vw(rec,E,OPEN+9.0),"contributed"),"E contributed")
	r=passes(rec,A,"gift",OPEN+10.0,"aru","A gifts aru")
	expect(not flag(r,"earned_now"),"A no double earn")
	fails(rec,C,"gift",OPEN+10.0,"aru","C no bowls left")
	expect(not flag(vw(rec,C,OPEN+10.0),"earned"),"C still observer")
	var b:=bat(rec,D,OPEN+10.0)
	expect(b.get("served",[])==["xiaoli","milu","aru"] and num(b,"bowls")==0,"shared served list")
	var earned:Array=rec.get("earned",[])
	expect(earned.size()==3,"three earned contributors")
	passes(rec,B,"claim",OPEN+11.0,"","B claim")
	expect(flag(vw(rec,B,OPEN+11.0),"claimed") and not flag(vw(rec,A,OPEN+11.0),"claimed"),"claim personal")

func section_simultaneous()->void:
	# 伺服器依序處理：兩人同時搓最後一顆白湯圓，只有第一個成功，第二個原封不動。
	var rec:=new_rec()
	for id in [A,B]:
		passes(rec,id,"join",OPEN,"","join")
	passes(rec,A,"roll",OPEN,"red","r")
	passes(rec,A,"roll",OPEN,"red","r")
	passes(rec,A,"roll",OPEN,"white","w")
	passes(rec,A,"roll",OPEN+1.0,"white","A last white")
	fails(rec,B,"roll",OPEN+1.0,"white","B simultaneous last white")
	expect(not flag(vw(rec,B,OPEN+1.0),"contributed"),"B rejected not a contributor")
	passes(rec,A,"boil",OPEN+2.0,"","A boil")
	fails(rec,B,"boil",OPEN+2.0,"","B simultaneous boil")
	passes(rec,B,"scoop",OPEN+8.0,"","B scoop")
	fails(rec,A,"scoop",OPEN+8.0,"","A simultaneous scoop")
	passes(rec,A,"gift",OPEN+9.0,"aru","A gift aru")
	fails(rec,B,"gift",OPEN+9.0,"aru","B simultaneous gift aru")
	expect(flag(vw(rec,B,OPEN+9.0),"earned"),"B earned via scoop")
	var b:=bat(rec,A,OPEN+9.0)
	expect(num(b,"bowls")==2 and (b.get("served",[]) as Array).size()==1,"one bowl spent")

func section_replay()->void:
	var rec:=earned_record()
	passes(rec,B,"join",OPEN,"","B join open")
	fails(rec,B,"roll",OPEN,"red","B cannot roll into a served shared pot")
	passes(rec,A,"claim",OPEN+20.0,"","A claim")
	var shared_before:String=JSON.stringify(rec.get("batch",{}))
	# 補辦：A（已領）與 C（新）各自一鍋
	expect(txt(bat(rec,A,REPLAY),"stage")=="idle","replay starts with own idle pot")
	expect(not flag(vw(rec,A,REPLAY),"contributed"),"replay contributed refers to own pot")
	var s:=cook_solo(rec,C,REPLAY)
	expect(txt(bat(rec,C,REPLAY+1.0),"stage")=="boiling","C pot boiling")
	expect(txt(bat(rec,A,REPLAY+1.0),"stage")=="idle","A does not see C pot")
	expect(txt(bat(rec,E,REPLAY+1.0),"stage")=="idle","outsider sees nothing in replay")
	passes(rec,A,"roll",REPLAY+1.0,"white","A own roll")
	expect(num(bat(rec,A,REPLAY+1.0),"white")==1 and num(bat(rec,C,REPLAY+1.0),"white")==2,"pots independent")
	fails(rec,C,"scoop",s+3.0,"","C early scoop in replay")
	passes(rec,C,"scoop",s+6.0,"","C scoop")
	var r:=passes(rec,C,"gift",s+6.0,"aru","C gift")
	expect(flag(r,"earned_now"),"solo replay earns")
	passes(rec,C,"gift",s+7.0,"milu","C gift 2")
	expect(JSON.stringify(rec.get("batch",{}))==shared_before,"replay never touches shared pot")
	# 已領過的人補辦完成不再得獎
	for color in ["red","red","white"]:
		passes(rec,A,"roll",REPLAY+2.0,color,"A roll")
	passes(rec,A,"boil",REPLAY+2.0,"","A boil")
	passes(rec,A,"scoop",REPLAY+8.0,"","A scoop")
	r=passes(rec,A,"gift",REPLAY+8.0,"xiaoli","A gift")
	expect(not flag(r,"earned_now"),"claimed player does not re-earn")
	fails(rec,A,"claim",REPLAY+8.0,"","A second lifetime claim")
	# B 正場加入，補辦期直接用自己的鍋
	passes(rec,B,"roll",REPLAY+9.0,"red","B replay roll without rejoin")
	expect(num(bat(rec,B,REPLAY+9.0),"red")==1,"B personal pot starts fresh")
	# 正場最後一刻下鍋，補辦期看不到共用鍋
	var rec2:=new_rec()
	cook_solo(rec2,D,OPEN_END-1.0)
	expect(txt(bat(rec2,D,REPLAY),"stage")=="idle","open pot not shown in replay")
	fails(rec2,D,"scoop",REPLAY,"","open pot cannot be scooped from replay")
	expect(txt(bat(rec2,D,OPEN_END),"stage")=="boiling","open pot visible during open")

func section_reload()->void:
	var rec:=new_rec()
	passes(rec,A,"join",OPEN,"","A join")
	passes(rec,B,"join",OPEN,"","B join")
	passes(rec,A,"roll",OPEN,"red","r")
	passes(rec,B,"roll",OPEN,"red","r")
	passes(rec,A,"roll",OPEN,"white","w")
	passes(rec,B,"roll",OPEN,"white","w")
	passes(rec,B,"boil",OPEN+1.0,"","boil")
	var rl:=reload(rec)
	expect(bool(Sol.valid(rl)),"reloaded valid")
	expect(JSON.stringify(rl)==JSON.stringify(rec),"reload stable")
	expect(typeof(rec.get("year"))==TYPE_FLOAT and typeof(rl.get("year"))==TYPE_FLOAT,"year float before and after")
	var sb:Dictionary=rec.get("batch",{})
	for k in ["red","white","start","bowls"]:
		expect(typeof(sb.get(k))==TYPE_FLOAT,"stored %s is float"%k)
	for id in [A,B,C,""]:
		for t in [OPEN+2.0,OPEN+8.0]:
			expect(JSON.stringify(vw(rec,id,t))==JSON.stringify(vw(rl,id,t)),"view equal after reload")
	fails(rl,A,"scoop",OPEN+3.0,"","early scoop after reload")
	passes(rl,A,"scoop",OPEN+7.0,"","scoop after reload")
	var rl2:=reload(rl)
	var r:=passes(rl2,A,"gift",OPEN+8.0,"milu","gift after second reload")
	expect(flag(r,"earned_now") and flag(vw(rl2,B,OPEN+8.0),"earned"),"both earn after reload")
	var rl3:=reload(rl2)
	var nb:Dictionary=rl2.get("batch",{})
	expect(typeof(nb.get("bowls"))==TYPE_FLOAT,"bowls float after mutation")
	expect(JSON.stringify(rl3)==JSON.stringify(rl2),"reload stable after gift")
	passes(rl3,B,"claim",OPEN+9.0,"","claim after reload")
	fails(reload(rl3),B,"claim",OPEN+9.0,"","second claim after reload")
	var empty:Dictionary={}
	expect(bool(Sol.valid(empty)),"empty save valid")
	fails(empty,A,"claim",OPEN,"","claim on empty save")
	var ve:=vw(empty,A,OPEN)
	expect(not flag(ve,"joined") and txt(ve.get("batch",{}),"stage")=="idle","empty save view defaults")

func section_rollover()->void:
	var rec:=earned_record()
	passes(rec,B,"join",OPEN,"","B join")
	passes(rec,C,"join",REPLAY,"","C join replay")
	passes(rec,C,"roll",REPLAY,"white","C replay roll")
	var y2:=YEAR+5.0*DAY
	var va:=vw(rec,A,y2)
	expect(flag(va,"earned") and not flag(va,"claimed"),"unclaimed earned kept into year 2")
	expect(not flag(va,"joined") and not flag(va,"contributed"),"year 1 progress hidden in year 2")
	expect(txt(bat(rec,A,YEAR+OPEN),"stage")=="idle","stale shared pot hidden in year 2")
	expect(txt(bat(rec,C,YEAR+REPLAY),"stage")=="idle","stale personal pot hidden in year 2")
	fails(rec,B,"roll",y2,"red","no actions in year 2 upcoming")
	var r:=passes(rec,A,"claim",y2,"","claim any date (year 2 upcoming)")
	expect(flag(r,"reward"),"year 2 claim rewards")
	expect(num(rec,"year")==1,"claim does not roll year")
	r=passes(rec,B,"join",YEAR+OPEN,"","B join year 2")
	expect(not flag(r,"rejoined"),"year 2 join fresh")
	expect(num(rec,"year")==2,"record rolled")
	var sb:Dictionary=rec.get("batch",{})
	expect(int(sb.get("red",-1))==0 and (sb.get("cooks",[]) as Array).is_empty(),"shared pot reset")
	expect((rec.get("players",{}) as Dictionary).size()==1,"players reset")
	expect(flag(vw(rec,A,YEAR+OPEN),"claimed"),"claimed persists")
	expect(not flag(vw(rec,B,YEAR+OPEN),"earned"),"B partial year 1 not earned")
	var s:=cook_solo(rec,A,YEAR+OPEN)
	passes(rec,A,"scoop",s+6.0,"","A y2 scoop")
	r=passes(rec,A,"gift",s+6.0,"xiaoli","A y2 gift")
	expect(not flag(r,"earned_now"),"no lifetime re-earn")
	fails(rec,A,"claim",s+6.0,"","no second lifetime claim")
	fails(rec,D,"join",OPEN,"","stale clock on newer record")
	# 舊年度紀錄重載後在新年度使用
	var old:=reload(earned_record())
	passes(old,C,"join",2.0*YEAR+OPEN,"","join on old save two years later")
	expect(num(old,"year")==3 and flag(vw(old,A,2.0*YEAR+OPEN),"earned"),"old save rolled keeping earned")

func section_retry()->void:
	var rec:=new_rec()
	passes(rec,A,"join",OPEN,"","join")
	var before:=var_to_bytes(rec)
	var r:=passes(rec,A,"join",OPEN+1.0,"","join retry")
	expect(flag(r,"rejoined") and var_to_bytes(rec)==before,"join retry byte identical")
	fails(rec,A,"join",OPEN,"x","join with arg")
	passes(rec,A,"roll",OPEN,"red","r")
	passes(rec,A,"roll",OPEN,"red","r")
	passes(rec,A,"roll",OPEN,"white","w")
	passes(rec,A,"roll",OPEN,"white","w")
	passes(rec,A,"boil",OPEN,"","boil")
	# 太早撈失敗後，時間到再試一次成功
	fails(rec,A,"scoop",OPEN+2.0,"","scoop too early")
	fails(rec,A,"scoop",OPEN+4.0,"","scoop retry still early")
	passes(rec,A,"scoop",OPEN+6.0,"","scoop retry on time")
	passes(rec,A,"gift",OPEN+6.0,"aru","gift")
	# 網路重送同一個請求：被拒且不變（含重載後）
	fails(rec,A,"gift",OPEN+6.0,"aru","gift resend")
	fails(reload(rec),A,"gift",OPEN+6.0,"aru","gift resend after reload")
	fails(rec,A,"scoop",OPEN+6.0,"","scoop resend")
	fails(rec,A,"boil",OPEN+6.0,"","boil resend")
	fails(rec,A,"dance",OPEN,"","unknown action")
	fails(rec,A,"",OPEN,"","empty action")
	fails(rec,A,"replay",OPEN,"","replay is not an action")
	passes(rec,A,"claim",OPEN+7.0,"","claim")
	fails(rec,A,"claim",OPEN+7.0,"","claim resend")
	var earned:Array=rec.get("earned",[])
	var claimed:Array=rec.get("claimed",[])
	expect(earned.is_empty() and claimed.size()==1,"claim moves earned to claimed once")

func check_bad(r:Dictionary,name:String)->void:
	expect(not bool(Sol.valid(r)),name+" invalid")
	var v:=vw(r,A,OPEN)
	for k in VIEW_KEYS:
		expect(v.has(k),name+" view still has "+k)
	expect(not flag(v,"joined") and not flag(v,"earned") and txt(v.get("batch",{}),"stage")=="idle",name+" view defaults")
	expect(txt(v,"carrying")=="" and arr(v,"carried_destinations")==[],name+" view carry defaults")
	fails(r,A,"join",OPEN,"",name+" join")
	fails(r,B,"roll",OPEN,"red",name+" roll")
	fails(r,A,"claim",OPEN,"",name+" claim")

func section_malformed()->void:
	for raw in [null,[],"x",5,1.5]:
		expect(not bool(Sol.valid(raw)),"non-dictionary %s invalid"%str(raw))
	var base:=earned_record()
	passes(base,B,"join",OPEN,"","B join")
	passes(base,C,"join",REPLAY,"","C join")
	passes(base,C,"roll",REPLAY,"red","C personal roll")
	expect(bool(Sol.valid(base)),"base valid")
	var keys:Array=base.keys()
	keys.sort()
	expect(keys==["batch","claimed","earned","players","year"],"record keys")
	var r:Dictionary
	r=base.duplicate(true); r.erase("batch"); check_bad(r,"missing batch")
	r=base.duplicate(true); r["extra"]=1; check_bad(r,"extra key")
	r=base.duplicate(true); r["year"]=0.0; check_bad(r,"year 0")
	r=base.duplicate(true); r["year"]=1.5; check_bad(r,"fractional year")
	r=base.duplicate(true); r["year"]=NAN; check_bad(r,"NaN year")
	r=base.duplicate(true); r["year"]="1"; check_bad(r,"string year")
	r=base.duplicate(true); r["players"]=[]; check_bad(r,"players array")
	r=base.duplicate(true); r["earned"]=[A,A]; check_bad(r,"duplicate earned")
	r=base.duplicate(true); r["claimed"]=[A]; check_bad(r,"earned and claimed overlap")
	r=base.duplicate(true); r["earned"]=[]; check_bad(r,"served pot cook without earned")
	r=base.duplicate(true); r["claimed"]=[7]; check_bad(r,"non-string claimed")
	r=base.duplicate(true); r["batch"]["red"]=3.0; check_bad(r,"over-rolled red")
	r=base.duplicate(true); r["batch"]["white"]=-1.0; check_bad(r,"negative white")
	r=base.duplicate(true); r["batch"]["bowls"]=4.0; check_bad(r,"too many bowls")
	r=base.duplicate(true); r["batch"]["bowls"]=3.0; check_bad(r,"bowls plus served mismatch")
	r=base.duplicate(true); r["batch"]["served"]=["xiaoli","xiaoli"]; check_bad(r,"duplicate served")
	r=base.duplicate(true); r["batch"]["served"]=[A]; check_bad(r,"player id in served")
	r=base.duplicate(true); r["batch"]["cooks"]=[B,B]; check_bad(r,"duplicate cooks")
	r=base.duplicate(true); r["batch"]["cooks"].append(D); check_bad(r,"cook not a player")
	r=base.duplicate(true); r["batch"]["cooks"]=[]; check_bad(r,"rolled pot without cooks")
	r=base.duplicate(true); r["batch"]["scooped"]=1; check_bad(r,"int scooped")
	r=base.duplicate(true); r["batch"]["start"]=-1.0; check_bad(r,"scooped without boil")
	r=base.duplicate(true); r["batch"]["start"]=1.5; check_bad(r,"fractional start")
	r=base.duplicate(true); r["batch"]["extra"]=0; check_bad(r,"batch extra key")
	r=base.duplicate(true); r["batch"]=Sol.fresh(); check_bad(r,"empty batch dict")
	r=base.duplicate(true); r["players"][B]["joined"]=1; check_bad(r,"int joined")
	r=base.duplicate(true); r["players"][B]["extra"]=true; check_bad(r,"state extra key")
	r=base.duplicate(true); r["players"][C]["joined"]=false; check_bad(r,"personal pot without join")
	r=base.duplicate(true); r["players"][C]["batch"]["cooks"]=[A]; check_bad(r,"personal pot with other cook")
	r=base.duplicate(true); r["players"][" "+C]={"joined":true}; check_bad(r,"padded actor key")
	r=base.duplicate(true); r["players"][B]="ok"; check_bad(r,"state string")

func section_privacy()->void:
	var rec:=new_rec()
	for bad in [""," "+B,B+" ","a\nb","x\u0001",B.repeat(20)]:
		fails(rec,bad,"join",OPEN,"","bad actor join")
		fails(rec,bad,"claim",OPEN,"","bad actor claim")
	var unicode_id:="玩家甲-01"
	passes(rec,unicode_id,"join",OPEN,"","unicode actor ok")
	var results:Array=[]
	for id in IDS:
		results.append(act(rec,id,"join",OPEN,""))
	results.append(act(rec,A,"roll",OPEN,"red"))
	results.append(act(rec,B,"roll",OPEN,"red"))
	results.append(act(rec,C,"roll",OPEN,"white"))
	results.append(act(rec,unicode_id,"roll",OPEN,"white"))
	results.append(act(rec,D,"roll",OPEN,"white"))
	results.append(act(rec,D,"boil",OPEN,""))
	results.append(act(rec,E,"scoop",OPEN+2.0,""))
	results.append(act(rec,E,"scoop",OPEN+6.0,""))
	results.append(act(rec,A,"gift",OPEN+6.0,"xiaoli"))
	results.append(act(rec,B,"gift",OPEN+6.0,"xiaoli"))
	results.append(act(rec,A,"claim",OPEN+6.0,""))
	results.append(act(rec,A,"roll",REPLAY,"red"))
	for res in results:
		var js:=JSON.stringify(res)
		for id in IDS+[unicode_id]:
			expect(js.find(id)==-1,"apply result hides ids")
	expect(flag(vw(rec,unicode_id,OPEN+6.0),"earned"),"unicode contributor earned")
	for t in [INVITE,OPEN+3.0,OPEN+20.0,REPLAY,YEAR+OPEN]:
		for id in IDS+[unicode_id,""]:
			var v:=vw(rec,id,t)
			var ks:Array=v.keys()
			ks.sort()
			expect(ks==VIEW_KEYS,"view has exactly contract keys")
			for k in ["joined","contributed","earned","claimed"]:
				expect(typeof(v.get(k))==TYPE_BOOL,"view %s is bool"%k)
			var c:Dictionary=v.get("calendar",{})
			expect(c.has("year") and c.has("day") and txt(c,"phase") in ["upcoming","invite","open","replay"],"calendar shape")
			var b:Dictionary=v.get("batch",{})
			var bk:Array=b.keys()
			bk.sort()
			expect(bk==BATCH_VIEW_KEYS,"batch view keys")
			expect(txt(b,"stage") in ["idle","dough","boiling","floating","serving"],"batch stage valid")
			for k in ["red","white","minutes","bowls"]:
				expect(typeof(b.get(k))==TYPE_INT,"batch %s is int"%k)
			expect(typeof(b.get("served"))==TYPE_ARRAY,"served is array")
			for s in b.get("served",[]):
				expect(typeof(s)==TYPE_STRING and Sol.RESIDENTS.has(s),"served holds resident ids only")
			expect(typeof(v.get("carrying"))==TYPE_STRING,"carrying is string")
			expect(typeof(v.get("carried_destinations"))==TYPE_ARRAY,"carried_destinations is array")
			var js:=JSON.stringify(v)
			var vs:=var_to_str(v)
			for other in IDS+[unicode_id]:
				expect(js.find(other)==-1 and vs.find(other)==-1,"view hides identities")
	var src:String=FileAccess.get_file_as_string("res://scripts/winter_solstice.gd")
	expect(src!="","source readable")
	for bad in ["http","Users","password","secret",".tw","OS.","Time.","randi","randf","FileAccess","inventory"]:
		expect(src.find(bad)==-1,"source has no '"+bad+"'")
	for id in IDS:
		expect(src.find(id)==-1,"source has no test id")

# ---------- 走動送碗（take / put_back / deliver） ----------

const SERVE:=OPEN+6.0

func carry(rec:Dictionary,id:String,t:float)->String:
	return txt(vw(rec,id,t),"carrying")

func dests(rec:Dictionary,id:String,t:float)->Array:
	return arr(vw(rec,id,t),"carried_destinations")

func stored_batch(rec:Dictionary)->Dictionary:
	var b:Variant=rec.get("batch",{})
	if typeof(b)==TYPE_DICTIONARY:
		return b
	return {}

## 正場：ids 先加入，cook 煮一鍋並在 SERVE 撈起（3 碗）。
func serving_pot(ids:Array,cook:String)->Dictionary:
	var rec:=new_rec()
	for id in ids:
		passes(rec,id,"join",OPEN,"","serving_pot join")
	cook_solo(rec,cook,OPEN)
	passes(rec,cook,"scoop",SERVE,"","serving_pot scoop")
	return rec

func section_carry_basic()->void:
	var rec:=new_rec()
	for id in [A,B,C]:
		passes(rec,id,"join",OPEN,"","join")
	fails(rec,B,"take",OPEN,"xiaoli","take from idle pot")
	cook_solo(rec,A,OPEN)
	fails(rec,B,"take",OPEN+1.0,"xiaoli","take while boiling")
	fails(rec,B,"take",SERVE,"xiaoli","take while floating")
	passes(rec,A,"scoop",SERVE,"","scoop")
	expect(carry(rec,B,SERVE)=="" and dests(rec,B,SERVE)==[],"nothing carried yet")
	fails(rec,B,"take",SERVE,"","take without resident")
	fails(rec,B,"take",SERVE,"grandma","take unknown resident")
	fails(rec,B,"take",SERVE,"Xiaoli","take bad case")
	fails(rec,D,"take",SERVE,"xiaoli","take without join")
	fails(rec,B,"put_back",SERVE,"","put_back with empty hands")
	fails(rec,B,"deliver",SERVE,"xiaoli","deliver without take")
	var r:=passes(rec,B,"take",SERVE,"xiaoli","B takes xiaoli")
	expect(not flag(r,"reward") and not flag(r,"earned_now"),"take earns nothing")
	expect(txt(r,"carrying")=="xiaoli" and arr(r,"carried_destinations")==["xiaoli"],"take result shows carry")
	var rb:Dictionary=r.get("batch",{})
	expect(num(rb,"bowls")==3 and (rb.get("served",[]) as Array).is_empty(),"take keeps the bowl undistributed")
	expect(carry(rec,B,SERVE)=="xiaoli","B view carrying")
	expect(carry(rec,A,SERVE)=="" and dests(rec,A,SERVE)==["xiaoli"],"A sees reservation but carries nothing")
	expect(dests(rec,E,SERVE)==["xiaoli"] and dests(rec,"",SERVE)==["xiaoli"],"outsider and anonymous see reservation")
	expect(carry(rec,"",SERVE)=="" and carry(rec,E,SERVE)=="","non-carriers carry nothing")
	var vb:=vw(rec,B,SERVE)
	expect(not flag(vb,"contributed") and not flag(vb,"earned"),"carrying is not a contribution")
	expect(rec.get("earned",[0])==[],"take credits nobody")
	var sb:=stored_batch(rec)
	expect(sb.get("carriers",{})=={B:"xiaoli"},"stored carriers keyed by player")
	expect(sb.size()==8,"batch gains optional carriers key")
	expect(not (sb.get("cooks",[]) as Array).has(B),"carrier not a cook")
	fails(rec,B,"deliver",SERVE+1.0,"milu","deliver to wrong recipient")
	fails(rec,B,"deliver",SERVE+1.0,"","deliver without resident")
	fails(rec,B,"deliver",SERVE+1.0,"grandma","deliver to unknown resident")
	fails(rec,B,"put_back",SERVE+1.0,"x","put_back with arg")
	r=passes(rec,B,"deliver",SERVE+2.0,"xiaoli","B delivers xiaoli")
	expect(flag(r,"earned_now") and not flag(r,"reward"),"deliverer earns eligibility, not the keepsake")
	expect(txt(r,"carrying")=="" and arr(r,"carried_destinations")==[],"deliver clears carry")
	rb=bat(rec,A,SERVE+2.0)
	expect(num(rb,"bowls")==2 and rb.get("served",[])==["xiaoli"],"deliver consumes one bowl")
	expect(not stored_batch(rec).has("carriers") and stored_batch(rec).size()==7,"empty carriers removed (old shape)")
	expect(flag(vw(rec,B,SERVE+2.0),"contributed"),"deliver is a contribution")
	fails(rec,B,"deliver",SERVE+2.0,"xiaoli","deliver resend")
	fails(rec,C,"take",SERVE+2.0,"xiaoli","take an already served resident")
	# 放回
	passes(rec,C,"take",SERVE+3.0,"milu","C takes milu")
	fails(rec,C,"take",SERVE+3.0,"milu","C take duplicate")
	fails(rec,C,"take",SERVE+3.0,"aru","C already holding another bowl")
	r=passes(rec,C,"put_back",SERVE+4.0,"","C puts back")
	expect(not flag(r,"reward") and num(r.get("batch",{}),"bowls")==2,"put back keeps the bowl")
	expect(carry(rec,C,SERVE+4.0)=="" and dests(rec,A,SERVE+4.0)==[],"put back releases reservation")
	var vc:=vw(rec,C,SERVE+4.0)
	expect(not flag(vc,"contributed") and not flag(vc,"earned"),"take then put_back gives no credit")
	fails(rec,C,"put_back",SERVE+4.0,"","put_back twice")
	# 預訂順序不影響顯示順序
	passes(rec,C,"take",SERVE+5.0,"aru","C takes aru")
	passes(rec,A,"take",SERVE+5.0,"milu","A takes released milu")
	expect(dests(rec,E,SERVE+5.0)==["milu","aru"],"destinations listed in resident order")
	passes(rec,E,"join",SERVE+5.0,"","E join")
	fails(rec,E,"gift",SERVE+5.0,"aru","direct gift to reserved destination")
	fails(rec,E,"gift",SERVE+5.0,"milu","direct gift to other reserved destination")
	fails(rec,E,"take",SERVE+5.0,"aru","take when every bowl is carried")
	fails(rec,A,"restart",SERVE+5.0,"","restart while bowls are carried")
	passes(rec,A,"deliver",SERVE+6.0,"milu","A delivers milu")
	passes(rec,C,"deliver",SERVE+6.0,"aru","C delivers aru")
	rb=bat(rec,E,SERVE+6.0)
	expect(num(rb,"bowls")==0 and rb.get("served",[])==["xiaoli","milu","aru"],"all delivered")
	expect(flag(vw(rec,C,SERVE+6.0),"earned"),"C earned by delivering")
	expect(not flag(vw(rec,E,SERVE+6.0),"earned"),"E failed attempts earn nothing")
	fails(rec,C,"take",SERVE+7.0,"aru","take from empty pot")
	passes(rec,B,"restart",SERVE+7.0,"","restart after all delivered")
	fails(rec,B,"take",SERVE+7.0,"xiaoli","take after restart")
	expect(stored_batch(rec).size()==7,"restarted pot has old shape")

func section_carry_compete()->void:
	var rec:=serving_pot([A,B,C],A)
	passes(rec,A,"take",SERVE,"aru","A takes aru")
	fails(rec,B,"take",SERVE,"aru","B simultaneous take of same destination")
	expect(carry(rec,B,SERVE)=="","B holds nothing after losing race")
	fails(rec,B,"deliver",SERVE,"aru","B cannot deliver A's reservation")
	fails(rec,C,"gift",SERVE,"aru","direct gift cannot steal reservation")
	passes(rec,C,"gift",SERVE,"milu","direct gift to unreserved destination")
	var b:=bat(rec,A,SERVE)
	expect(num(b,"bowls")==2 and b.get("served",[])==["milu"],"gift leaves reserved bowl")
	passes(rec,B,"take",SERVE+1.0,"xiaoli","B takes xiaoli")
	fails(rec,C,"gift",SERVE+1.0,"xiaoli","gift to B's destination")
	fails(rec,C,"take",SERVE+1.0,"xiaoli","C take B's destination")
	fails(rec,A,"deliver",SERVE+1.0,"xiaoli","A cannot deliver B's destination")
	fails(rec,B,"deliver",SERVE+1.0,"milu","deliver to already served resident")
	passes(rec,A,"put_back",SERVE+2.0,"","A puts back aru")
	passes(rec,C,"take",SERVE+2.0,"aru","C grabs released aru")
	fails(rec,A,"deliver",SERVE+2.0,"aru","put back forfeits reservation")
	fails(rec,A,"take",SERVE+2.0,"aru","aru now held by C")
	passes(rec,B,"deliver",SERVE+3.0,"xiaoli","B delivers")
	fails(rec,C,"deliver",SERVE+3.0,"xiaoli","C wrong recipient after B delivered")
	passes(rec,C,"deliver",SERVE+3.0,"aru","C delivers")
	b=bat(rec,A,SERVE+3.0)
	expect(num(b,"bowls")==0 and b.get("served",[])==["milu","xiaoli","aru"],"race ends with three served")
	expect(dests(rec,A,SERVE+3.0)==[],"no reservations left")

func section_carry_awards()->void:
	var rec:=new_rec()
	for id in [A,B,C,D]:
		passes(rec,id,"join",OPEN,"","join")
	for color in ["red","red","white","white"]:
		passes(rec,A,"roll",OPEN,color,"A roll")
	passes(rec,A,"boil",OPEN,"","A boil")
	passes(rec,B,"scoop",SERVE,"","B scoop")
	passes(rec,D,"take",SERVE,"milu","D takes")
	expect(rec.get("earned",[0])==[],"take alone credits nobody")
	var r:=passes(rec,D,"deliver",SERVE+1.0,"milu","D delivers")
	expect(flag(r,"earned_now"),"deliverer earned now")
	for id in [A,B,D]:
		expect(flag(vw(rec,id,SERVE+1.0),"earned"),"cook credited at first delivery")
	expect(not flag(vw(rec,C,SERVE+1.0),"earned"),"observer not credited")
	expect((rec.get("earned",[]) as Array).size()==3,"three earned")
	passes(rec,A,"claim",SERVE+1.0,"","A claim")
	passes(rec,A,"take",SERVE+2.0,"aru","claimed A takes")
	r=passes(rec,A,"deliver",SERVE+2.0,"aru","claimed A delivers")
	expect(not flag(r,"earned_now") and not (rec.get("earned",[]) as Array).has(A),"claimed player not re-earned")
	passes(rec,C,"take",SERVE+3.0,"xiaoli","C takes")
	passes(rec,C,"put_back",SERVE+3.0,"","C puts back")
	expect(not flag(vw(rec,C,SERVE+3.0),"earned"),"take+put_back no credit")
	passes(rec,C,"take",SERVE+4.0,"xiaoli","C takes again")
	r=passes(rec,C,"deliver",SERVE+4.0,"xiaoli","C delivers last bowl")
	expect(flag(r,"earned_now") and flag(vw(rec,C,SERVE+4.0),"earned"),"late deliverer earns")
	r=passes(rec,C,"claim",SERVE+5.0,"","C claim")
	expect(flag(r,"reward"),"claim still the only reward")

func section_carry_reload()->void:
	var rec:=serving_pot([A,B],A)
	passes(rec,B,"take",SERVE,"milu","B takes milu")
	var rl:=reload(rec)
	expect(bool(Sol.valid(rl)),"carrier record valid after reload")
	expect(JSON.stringify(rl)==JSON.stringify(rec),"carrier record reload stable")
	expect(stored_batch(rl).get("carriers",{})=={B:"milu"},"carriers survive reload")
	for id in [A,B,C,""]:
		expect(JSON.stringify(vw(rec,id,SERVE+1.0))==JSON.stringify(vw(rl,id,SERVE+1.0)),"carry view equal after reload")
	fails(rl,A,"take",SERVE+1.0,"milu","reservation survives reload")
	fails(rl,A,"gift",SERVE+1.0,"milu","gift blocked after reload")
	fails(rl,B,"take",SERVE+1.0,"aru","holding survives reload")
	var r:=passes(rl,B,"deliver",SERVE+1.0,"milu","deliver after reload")
	expect(flag(r,"earned_now"),"deliver after reload earns")
	var rl2:=reload(rl)
	expect(JSON.stringify(rl2)==JSON.stringify(rl) and not stored_batch(rl2).has("carriers"),"reload after deliver stable")
	expect(typeof(stored_batch(rl2).get("bowls"))==TYPE_FLOAT,"bowls float after deliver")
	# 舊形狀存檔（沒有 carriers）照常使用，放回後回到舊形狀。
	var old:=reload(earned_record())
	expect(bool(Sol.valid(old)) and stored_batch(old).size()==7,"old save valid without carriers")
	passes(old,B,"join",SERVE,"","B join old save")
	passes(old,B,"take",SERVE,"aru","take on old save")
	passes(old,B,"put_back",SERVE,"","put back on old save")
	expect(stored_batch(old).size()==7 and num(bat(old,B,SERVE),"bowls")==2,"old shape restored and bowls kept")
	var empty_c:=rec.duplicate(true)
	empty_c["batch"]["carriers"]={}
	expect(bool(Sol.valid(empty_c)),"empty carriers dictionary accepted")
	expect(carry(empty_c,B,SERVE)=="" and dests(empty_c,A,SERVE)==[],"empty carriers show nothing")

func section_carry_replay()->void:
	var rec:=serving_pot([A,B],A)
	passes(rec,B,"take",SERVE,"xiaoli","B takes xiaoli")
	var shared_before:=JSON.stringify(rec.get("batch",{}))
	for id in [A,B,C,""]:
		expect(carry(rec,id,REPLAY)=="" and dests(rec,id,REPLAY)==[],"replay hides carry views")
	expect(txt(bat(rec,B,REPLAY),"stage")=="idle","replay hides shared pot")
	fails(rec,B,"deliver",REPLAY,"xiaoli","deliver in replay")
	fails(rec,B,"put_back",REPLAY,"","put back in replay")
	fails(rec,A,"take",REPLAY,"milu","take in replay")
	fails(rec,C,"take",REPLAY,"milu","outsider take in replay")
	# B 在補辦期自己的小灶煮一鍋，直接 gift 給同一位居民。
	for color in ["red","red","white","white"]:
		passes(rec,B,"roll",REPLAY,color,"B replay roll")
	passes(rec,B,"boil",REPLAY,"","B replay boil")
	passes(rec,B,"scoop",REPLAY+6.0,"","B replay scoop")
	fails(rec,B,"take",REPLAY+6.0,"aru","take on personal pot")
	var r:=passes(rec,B,"gift",REPLAY+6.0,"xiaoli","B private gift to reserved-in-open resident")
	expect(flag(r,"earned_now"),"private replay gift earns")
	expect(txt(r,"carrying")=="" and arr(r,"carried_destinations")==[],"replay result hides carry")
	expect(JSON.stringify(rec.get("batch",{}))==shared_before,"replay leaves shared reservation untouched")
	var st:Dictionary=(rec.get("players",{}) as Dictionary).get(B,{})
	expect(not (st.get("batch",{}) as Dictionary).has("carriers"),"personal pot never stores carriers")
	expect(bool(Sol.valid(reload(rec))),"replay record reload valid")
	# 正場最後一刻端起，跨入補辦期後就送不出去。
	var rec2:=serving_pot([D],D)
	passes(rec2,D,"take",OPEN_END,"aru","take at last open moment")
	expect(carry(rec2,D,OPEN_END)=="aru","carry visible at last open moment")
	expect(carry(rec2,D,52.0*DAY)=="" and dests(rec2,D,52.0*DAY)==[],"carry hidden right after crossover")
	fails(rec2,D,"deliver",52.0*DAY,"aru","deliver after crossover")
	fails(rec2,D,"put_back",52.0*DAY,"","put back after crossover")
	# 隔年：預訂隱藏，共用鍋重置。
	for id in [A,B]:
		expect(carry(rec,id,YEAR+OPEN)=="" and dests(rec,id,YEAR+OPEN)==[],"year 2 hides stale carry")
	fails(rec,B,"deliver",YEAR+OPEN,"xiaoli","stale deliver in year 2")
	fails(rec,B,"take",YEAR+OPEN,"aru","year 2 take before join")
	passes(rec,A,"join",YEAR+OPEN,"","A join year 2")
	var sb:=stored_batch(rec)
	expect(num(rec,"year")==2 and sb.size()==7 and int(sb.get("bowls",-1))==0,"year 2 shared pot empty, no carriers")
	expect(dests(rec,A,YEAR+OPEN)==[],"year 2 no reservations")
	fails(rec,A,"take",YEAR+OPEN,"xiaoli","year 2 take from empty pot")

func section_carry_malformed()->void:
	var base:=serving_pot([A,B,C],A)
	passes(base,A,"gift",SERVE,"xiaoli","A gift xiaoli")
	passes(base,B,"take",SERVE,"milu","B takes milu")
	expect(bool(Sol.valid(base)),"carry base valid")
	var r:Dictionary
	r=base.duplicate(true); r["batch"]["carriers"][C]="aru"
	expect(bool(Sol.valid(r)),"two carriers valid")
	r=base.duplicate(true); (r["batch"] as Dictionary).erase("carriers")
	expect(bool(Sol.valid(r)),"no carriers valid")
	r=base.duplicate(true); r["batch"]["carriers"]=[]; check_bad(r,"carriers array")
	r=base.duplicate(true); r["batch"]["carriers"]="x"; check_bad(r,"carriers string")
	r=base.duplicate(true); r["batch"]["carriers"]={B:"grandma"}; check_bad(r,"carrier unknown resident")
	r=base.duplicate(true); r["batch"]["carriers"]={B:"xiaoli"}; check_bad(r,"carrier served resident")
	r=base.duplicate(true); r["batch"]["carriers"]={B:"milu",C:"milu"}; check_bad(r,"duplicate destination")
	r=base.duplicate(true); r["batch"]["carriers"]={D:"milu"}; check_bad(r,"carrier not a player")
	r=base.duplicate(true); r["batch"]["carriers"]={B:5}; check_bad(r,"non-string destination")
	r=base.duplicate(true); r["batch"]["carriers"]={" "+B:"milu"}; check_bad(r,"padded carrier")
	r=base.duplicate(true); r["batch"]["carriers"]={7:"milu"}; check_bad(r,"int carrier key")
	r=base.duplicate(true); r["players"][C]={"joined":false}; r["batch"]["carriers"][C]="aru"; check_bad(r,"carrier not joined")
	r=base.duplicate(true); r["batch"]["extra"]=0; check_bad(r,"carriers plus extra key")
	r=base.duplicate(true)
	r["batch"]={"red":0.0,"white":0.0,"start":-1.0,"scooped":false,"bowls":0.0,"served":[],"cooks":[],"carriers":{B:"milu"}}
	check_bad(r,"carriers before scoop")
	r=base.duplicate(true)
	r["players"][C]={"joined":true,"batch":{"red":0.0,"white":0.0,"start":-1.0,"scooped":false,"bowls":0.0,"served":[],"cooks":[],"carriers":{}}}
	check_bad(r,"personal pot with carriers")

func section_carry_privacy()->void:
	var rec:=serving_pot([A,B,C],A)
	var results:Array=[]
	results.append(act(rec,B,"take",SERVE,"milu"))
	results.append(act(rec,C,"take",SERVE,"milu"))
	results.append(act(rec,C,"deliver",SERVE,"milu"))
	results.append(act(rec,A,"gift",SERVE,"milu"))
	results.append(act(rec,C,"take",SERVE,"aru"))
	results.append(act(rec,C,"put_back",SERVE,""))
	results.append(act(rec,B,"deliver",SERVE,"aru"))
	results.append(act(rec,B,"deliver",SERVE,"milu"))
	results.append(act(rec,A,"take",SERVE,"aru"))
	results.append(act(rec,B,"deliver",REPLAY,"aru"))
	for res in results:
		var js:=JSON.stringify(res)
		for id in IDS:
			expect(js.find(id)==-1,"carry results hide ids")
	for t in [SERVE,SERVE+1.0,REPLAY]:
		for id in IDS+[""]:
			var v:=vw(rec,id,t)
			var ks:Array=v.keys()
			ks.sort()
			expect(ks==VIEW_KEYS,"carry view has contract keys")
			var bk:Array=(v.get("batch",{}) as Dictionary).keys()
			bk.sort()
			expect(bk==BATCH_VIEW_KEYS,"batch view never exposes carriers")
			for d in arr(v,"carried_destinations"):
				expect(typeof(d)==TYPE_STRING and Sol.RESIDENTS.has(d),"destinations are resident ids")
			var c:=txt(v,"carrying")
			expect(c=="" or Sol.RESIDENTS.has(c),"carrying is empty or resident id")
			var js:=JSON.stringify(v)
			var vs:=var_to_str(v)
			for other in IDS:
				expect(js.find(other)==-1 and vs.find(other)==-1,"carry view hides identities")
	expect(carry(rec,A,SERVE)=="aru" and carry(rec,B,SERVE)=="","only own carry shown")
