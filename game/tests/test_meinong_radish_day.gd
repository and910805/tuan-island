extends SceneTree
## Rule tests for res://scripts/meinong_radish_day.gd（美濃白玉蘿蔔日），只透過公開介面。
const Radish=preload("res://scripts/meinong_radish_day.gd")
const DAY:=1440.0
const YEAR:=56.0*1440.0
const INVITE:=44.0*DAY
const FEST:=45.0*DAY
const OPEN:=FEST+540.0
const SHOW:=FEST+1080.0
const CLOSE:=FEST+1200.0
const REPLAY:=46.0*DAY
const REPLAY_END:=48.0*DAY
const A:="guest-alpha-q7k2"
const B:="guest-beta-m4x9"
const C:="guest-gamma-z1p8"
const SIZES:=["small","medium","large"]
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
	section_layout()
	section_solo()
	section_coop()
	section_refusals()
	section_claim_and_meal()
	section_views_and_privacy()
	section_rollover()
	section_json()
	section_malformed()
	print("MEINONG_RADISH_DAY_TESTS checks=%d failures=%d"%[checks,failures])
	quit(int(failures>0 or checks==0))

# ---------- helpers ----------

func act(rec:Variant,id:String,verb:String,arg:String,t:Variant)->Dictionary:
	var r:Variant=Radish.apply(rec,id,verb,arg,t)
	var out:Dictionary={}
	if typeof(r)==TYPE_DICTIONARY:
		out=r
	expect(typeof(r)==TYPE_DICTIONARY,"apply returns Dictionary for "+verb)
	expect(out.size()==3 and typeof(out.get("ok",null))==TYPE_BOOL,"apply has exactly ok/message/state for "+verb)
	expect(typeof(out.get("message",null))==TYPE_STRING and String(out.get("message",""))!="","apply has message for "+verb)
	expect(typeof(out.get("state",null))==TYPE_DICTIONARY,"apply has state for "+verb)
	return out

func okay(r:Dictionary)->bool:
	return bool(r.get("ok",false))

func st(r:Dictionary)->Dictionary:
	return r.get("state",{})

func passes(rec:Dictionary,id:String,verb:String,arg:String,t:float,msg:String)->Dictionary:
	var before:PackedByteArray=var_to_bytes(rec)
	var r:=act(rec,id,verb,arg,t)
	expect(okay(r),msg+" ok")
	expect(var_to_bytes(rec)==before,msg+" does not mutate input")
	expect(Radish.valid(st(r),t),msg+" keeps state valid")
	return r

func fails(rec:Dictionary,id:String,verb:String,arg:String,t:Variant,msg:String)->Dictionary:
	var before:PackedByteArray=var_to_bytes(rec)
	var r:=act(rec,id,verb,arg,t)
	expect(not okay(r),msg+" fails")
	expect(var_to_bytes(rec)==before,msg+" leaves input unchanged")
	expect(var_to_bytes(st(r))==before,msg+" returns unchanged state")
	return r

func go(rec:Dictionary,id:String,verb:String,arg:String,t:float,msg:String)->Dictionary:
	return st(passes(rec,id,verb,arg,t,msg))

func vw(rec:Variant,id:String,t:Variant)->Dictionary:
	var v:Variant=Radish.view(rec,id,t)
	if typeof(v)==TYPE_DICTIONARY:
		return v
	expect(false,"view returns Dictionary")
	return {}

func mut(rec:Dictionary,key:String,value:Variant)->Dictionary:
	var d:Dictionary=rec.duplicate(true)
	d[key]=value
	return d

func year_of(t:float)->int:
	return int(Radish.calendar(t)["year"])

## 該年 patch(0 甲/1 乙) 中某大小的畦號。
func idx(year:int,patch:int,size:String)->int:
	var lay:=Radish.layout(year)
	for i in 3:
		if lay[patch*3+i]==size:
			return patch*3+i
	return -1

## 單人在甲田拔三顆並分揀（未送出）。
func sorted_record(id:String,t:float,year:int=0)->Dictionary:
	var rec:Dictionary={}
	for s in SIZES:
		rec=go(rec,id,"pull",str(idx(year,0,s)),t,"pull "+s)
	for s in SIZES:
		rec=go(rec,id,"sort",s,t,"sort "+s)
	return rec

func delivered_record(id:String,t:float,dest:String="soup")->Dictionary:
	return go(sorted_record(id,t),id,"deliver",dest,t,"deliver")

# ---------- sections ----------

func section_constants()->void:
	expect(Radish.KEY=="meinong_radish_day" and Radish.ACTION=="meinong_radish_day","key and action")
	expect(Radish.VIEW_KEY=="own_meinong_radish_day","view key")
	expect(Radish.INVITE_DAY==44 and Radish.OPEN_DAY==45,"invite and open days")
	expect(Radish.OPEN_MINUTE==540 and Radish.CLOSE_MINUTE==1200 and Radish.SHOW_MINUTE==1080,"minutes")
	expect(Radish.REPLAY_FIRST==46 and Radish.REPLAY_LAST==47,"replay days")
	expect(Radish.REGION=="meinong" and Radish.GRID_SIZE==Vector2i(80,60),"region and grid")
	expect(Radish.BOUNDS==Rect2i(12,13,51,29),"bounds")
	expect(Radish.STATION==Vector2i(15,28) and Radish.ARRIVAL==Vector2(16.5,28.5),"station and arrival")
	expect(is_equal_approx(Radish.REACH,2.8),"reach")
	expect(Radish.SITES==["guide","patch_a","patch_b","sort","soup","dry"],"site order")
	var cells:=[Vector2i(20,28),Vector2i(29,25),Vector2i(36,25),Vector2i(43,28),Vector2i(49,27),Vector2i(55,28)]
	for i in 6:
		expect(Radish.SITE_CELLS[Radish.SITES[i]]==cells[i],"site cell "+str(Radish.SITES[i]))
		expect(Radish.BOUNDS.has_point(cells[i]),"site inside bounds "+str(i))
	expect(Radish.CROP_CELLS==[Vector2i(28,24),Vector2i(29,24),Vector2i(30,24),Vector2i(35,24),Vector2i(36,24),Vector2i(37,24)],"crop cells")
	for cell in Radish.CROP_CELLS:
		expect(Radish.BOUNDS.has_point(cell),"crop inside bounds")
	expect(Radish.BOUNDS.has_point(Radish.STATION),"station inside bounds")
	expect(Radish.fresh().is_empty() and Radish.valid({},0.0),"empty record is valid")

func section_calendar()->void:
	var cases:=[[0.0,"upcoming"],[43.0*DAY+1300.0,"upcoming"],[INVITE,"invite"],[INVITE+1439.0,"invite"],
		[FEST,"waiting"],[OPEN-1.0,"waiting"],[OPEN,"open"],[SHOW,"open"],[CLOSE-1.0,"open"],[CLOSE,"closed"],
		[REPLAY-1.0,"closed"],[REPLAY,"replay"],[REPLAY+1439.0,"replay"],[47.0*DAY+1439.0,"replay"],[REPLAY_END,"closed"],
		[YEAR-1.0,"closed"],[YEAR+INVITE,"invite"],[YEAR+OPEN,"open"]]
	for c in cases:
		expect(String(Radish.calendar(float(c[0]))["phase"])==String(c[1]),"phase at %s is %s"%[str(c[0]),String(c[1])])
	var cal:=Radish.calendar(OPEN+30.0)
	expect(cal.size()==2 and int(cal["year"])==0 and String(cal["phase"])=="open","calendar shape")
	expect(year_of(YEAR+OPEN)==1,"next year")
	for bad in [-5.0,NAN,INF]:
		expect(String(Radish.calendar(bad)["phase"])=="upcoming","bad time is safe")
	expect(String(Radish.calendar("x")["phase"])=="upcoming" and String(Radish.calendar(null)["phase"])=="upcoming","non-number time is safe")

func section_layout()->void:
	for year in 14:
		var lay:=Radish.layout(year)
		expect(lay.size()==6,"layout size year "+str(year))
		for patch in 2:
			var seen:=[]
			for i in 3:
				seen.append(lay[patch*3+i])
			seen.sort()
			expect(seen==["large","medium","small"],"patch %d has every size in year %d"%[patch,year])
		expect(Radish.layout(year)==lay,"layout is deterministic")
	var differs:=false
	for year in 6:
		if Radish.layout(year)!=Radish.layout(year+1):
			differs=true
	expect(differs,"layout varies by year")

func section_solo()->void:
	var rec:Dictionary={}
	rec=go(rec,A,"pull",str(idx(0,0,"medium")),OPEN,"solo pull medium")
	expect(rec["plots"][idx(0,0,"medium")]=="" and rec["carrying"][A]==["medium"],"pull moves radish to hand")
	rec=go(rec,A,"pull",str(idx(0,0,"small")),OPEN+1.0,"solo pull small")
	rec=go(rec,A,"pull",str(idx(0,0,"large")),OPEN+2.0,"solo pull large")
	expect(rec["carrying"][A].size()==3,"hand holds three sizes")
	fails(rec,A,"deliver","soup",OPEN+3.0,"deliver before sorting")
	rec=go(rec,A,"sort","large",OPEN+3.0,"sort large")
	expect(rec["sorted"]["large"]==1 and rec["carrying"][A].size()==2,"sort removes exactly one owned radish")
	fails(rec,A,"sort","large",OPEN+4.0,"sort large twice")
	rec=go(rec,A,"sort","small",OPEN+4.0,"sort small")
	fails(rec,A,"deliver","soup",OPEN+5.0,"deliver with two sizes")
	rec=go(rec,A,"sort","medium",OPEN+5.0,"sort medium")
	expect(not rec["carrying"].has(A),"empty hand removes entry")
	# 三種齊全：不能再拔、再分揀
	for i in 6:
		if rec["plots"][i]!="":
			fails(rec,B,"pull",str(i),OPEN+6.0,"no more harvest once sorted")
	fails(rec,A,"sort","small",OPEN+6.0,"no more sorting once sorted")
	fails(rec,A,"deliver","tea",OPEN+6.0,"unknown destination")
	fails(rec,A,"deliver","",OPEN+6.0,"missing destination")
	fails(rec,A,"deliver","Soup",OPEN+6.0,"destination is case exact")
	rec=go(rec,A,"deliver","dry",OPEN+7.0,"deliver dry")
	expect(rec["delivered"]=="dry","delivered recorded")
	fails(rec,A,"deliver","soup",OPEN+8.0,"deliver only once")
	fails(rec,B,"deliver","soup",OPEN+8.0,"deliver once for everyone")
	rec=go(rec,A,"claim","",OPEN+9.0,"solo claim")
	expect(rec["claimed"]==[A],"claim recorded")
	fails(rec,A,"claim","",OPEN+10.0,"claim only once")
	# 單人只用甲田，乙田完全沒動
	for i in range(3,6):
		expect(rec["plots"][i]==Radish.layout(0)[i],"patch b untouched in solo run")
	# 補辦日也能完成
	var replay:Dictionary={}
	for s in SIZES:
		replay=go(replay,A,"pull",str(idx(0,1,s)),REPLAY+60.0,"replay pull "+s)
	for s in SIZES:
		replay=go(replay,A,"sort",s,REPLAY+61.0,"replay sort "+s)
	replay=go(replay,A,"deliver","soup",REPLAY+62.0,"replay deliver")
	expect(replay["delivered"]=="soup","replay finishes the same shared run")

func section_coop()->void:
	# 同一人不能手持兩顆同大小；一個人拔不光兩塊田
	var rec:Dictionary={}
	var a_small:=idx(0,0,"small")
	var b_small:=idx(0,1,"small")
	rec=go(rec,A,"pull",str(a_small),OPEN,"A pulls small")
	fails(rec,A,"pull",str(b_small),OPEN,"A cannot hold two smalls")
	# 別人可以拔另一塊田的同大小；先分揀者算數
	rec=go(rec,B,"pull",str(b_small),OPEN+1.0,"B pulls small from patch b")
	rec=go(rec,A,"sort","small",OPEN+2.0,"A sorts small")
	fails(rec,B,"sort","small",OPEN+3.0,"B's duplicate small is not sorted")
	expect(rec["carrying"][B]==["small"],"B keeps the duplicate")
	# 只拔需要的：small 已分揀，不能再拔，但另外兩種仍可
	var c_ok:=idx(0,1,"medium")
	rec=go(rec,C,"pull",str(c_ok),OPEN+4.0,"C pulls medium")
	rec=go(rec,B,"pull",str(idx(0,1,"large")),OPEN+5.0,"B pulls large")
	rec=go(rec,B,"sort","large",OPEN+6.0,"B sorts large")
	rec=go(rec,C,"sort","medium",OPEN+7.0,"C sorts medium")
	rec=go(rec,C,"deliver","dry",OPEN+8.0,"C delivers")
	for who in [A,B,C]:
		rec=go(rec,who,"claim","",OPEN+9.0,"all three contributors claim")
	expect(rec["claimed"].size()==3 and Radish.valid(rec,OPEN),"three claims valid")
	# 只拔需要的（明確）
	var lim:=go(go({},A,"pull",str(a_small),OPEN,"limit setup pull"),A,"sort","small",OPEN,"limit setup sort")
	fails(lim,B,"pull",str(b_small),OPEN,"small no longer needed")
	# 囤貨者無法鎖死：A 把甲田三顆拿走不放下，B 仍能用乙田完成
	var hoard:Dictionary={}
	for s in SIZES:
		hoard=go(hoard,A,"pull",str(idx(0,0,s)),OPEN,"hoarder pulls "+s)
	for s in SIZES:
		hoard=go(hoard,B,"pull",str(idx(0,1,s)),OPEN+1.0,"B pulls "+s)
	for s in SIZES:
		hoard=go(hoard,B,"sort",s,OPEN+2.0,"B sorts "+s)
	hoard=go(hoard,B,"deliver","soup",OPEN+3.0,"B finishes while A hoards")
	expect(hoard["carrying"][A].size()==3,"hoarder keeps leftovers")
	# 所有權：別人不能分揀我手上的
	var own:=go({},A,"pull",str(a_small),OPEN,"ownership pull")
	fails(own,B,"sort","small",OPEN,"B cannot sort A's radish")
	fails(own,B,"sort","large",OPEN,"B has nothing to sort")
	var lent:=go(own,B,"sort_shared","small",OPEN,"B can sort a teammate's radish at the common table")
	expect(lent["sorted"]["small"]==1 and not lent["carrying"].has(A) and B in lent["contributors"],"Shared sort moves one root and credits the helper")
	fails(lent,B,"sort_shared","small",OPEN,"A shared root cannot be sorted twice")
	# 同一畦被拔後不能再拔
	fails(own,B,"pull",str(a_small),OPEN,"plot already pulled")
	fails(own,A,"pull",str(a_small),OPEN,"plot already pulled by me")

func section_refusals()->void:
	var rec:Dictionary={}
	var p:=str(idx(0,0,"small"))
	fails(rec,A,"pull",p,INVITE+600.0,"pull on invite day")
	fails(rec,A,"pull",p,OPEN-1.0,"pull before opening")
	fails(rec,A,"pull",p,CLOSE,"pull after close")
	fails(rec,A,"pull",p,REPLAY_END,"pull after replay")
	fails(rec,A,"pull",p,0.0,"pull long before")
	fails(rec,A,"pull",p,NAN,"pull with NAN time")
	fails(rec,A,"pull",p,"x","pull with non-number time")
	for bad in ["","-1","6","7","10","01"," 1","1 ","a","1.0","+1","0x1","１"]:
		fails(rec,A,"pull",bad,OPEN,"pull arg '%s'"%bad)
	fails(rec,A,"sort","small",OPEN,"sort with empty hands")
	for bad in ["","Small","tiny","0"]:
		fails(rec,A,"sort",bad,OPEN,"sort arg '%s'"%bad)
	fails(rec,A,"deliver","soup",OPEN,"deliver nothing")
	fails(rec,A,"claim","",OPEN,"claim nothing")
	fails(rec,A,"dance","",OPEN,"unknown verb")
	fails(rec,A,"","",OPEN,"empty verb")
	fails(rec,A,"Pull",p,OPEN,"verb is case exact")
	for bad_actor in ["","  ","\n"," padded","padded ","a\u0001b"]:
		fails(rec,bad_actor,"pull",p,OPEN,"bad actor '%s'"%bad_actor.c_escape())
	fails(rec,"x".repeat(129),"pull",p,OPEN,"overlong actor")
	var one:=go(rec,A,"pull",p,OPEN,"one pull")
	fails(one,A,"sort","small",CLOSE,"sort after close")
	fails(one,A,"sort","small",OPEN-1.0,"sort before open")
	fails(one,A,"sort","small",OPEN-1.0,"sort before open (again)")
	fails(one,A,"claim","x",OPEN,"claim with argument")
	fails(one,A,"claim","",OPEN,"claim before delivery")
	var done:=delivered_record(A,OPEN)
	fails(done,A,"claim","x",OPEN,"claim with argument after delivery")
	fails(done,A,"deliver","dry",CLOSE,"deliver after close")
	var sorted:=sorted_record(A,OPEN)
	fails(sorted,A,"deliver","soup",CLOSE,"deliver after close, before delivery")
	fails(sorted,A,"deliver","soup",OPEN-1.0,"deliver before open")
	fails(done,A,"pull","0",OPEN,"no pull after delivery")
	fails(done,A,"sort","small",OPEN,"no sort after delivery")

func section_claim_and_meal()->void:
	var rec:=delivered_record(A,OPEN)
	# 只有實際出力者能領：旁觀者、只在日內看的人都不行
	fails(rec,B,"claim","",OPEN+10.0,"bystander cannot claim")
	expect(not bool(vw(rec,B,OPEN+10.0)["eligible"]),"bystander not eligible")
	expect(bool(vw(rec,A,OPEN+10.0)["eligible"]),"contributor eligible")
	# 失敗的動作不算出力
	fails(rec,B,"pull","0",OPEN+11.0,"B refused pull")
	fails(rec,B,"claim","",OPEN+12.0,"refused action did not make B a contributor")
	# 共食不影響領取
	for t in [OPEN+20.0,SHOW-1.0,SHOW,CLOSE-1.0,CLOSE,CLOSE+500.0,REPLAY+30.0,REPLAY_END+10.0,YEAR-1.0]:
		var v:=vw(rec,A,t)
		expect(bool(v["eligible"]),"claim never gated by meal or phase at %s"%str(t))
	var claimed:=go(rec,A,"claim","",CLOSE+500.0,"claim after closing")
	expect(bool(vw(claimed,A,CLOSE+501.0)["claimed"]) and not bool(vw(claimed,A,CLOSE+501.0)["eligible"]),"claimed view")
	# 出力者含：只拔、只分揀、只送出
	var puller:=go({},B,"pull",str(idx(0,0,"small")),OPEN,"B only pulls")
	puller=go(puller,A,"pull",str(idx(0,0,"medium")),OPEN,"A pulls")
	puller=go(puller,C,"pull",str(idx(0,0,"large")),OPEN,"C pulls")
	for who in [A,B,C]:
		puller=go(puller,who,"sort",{A:"medium",B:"small",C:"large"}[who],OPEN,"sort "+who)
	var d:=go(puller,B,"deliver","soup",OPEN,"deliver by B")
	var d2:=go(sorted_record(A,OPEN),C,"deliver","soup",OPEN,"drive-by deliverer")
	d2=go(d2,C,"claim","",OPEN,"deliverer is a contributor")
	d2=go(d2,A,"claim","",OPEN,"puller claims")
	fails(d2,B,"claim","",OPEN,"non contributor still cannot")
	# 共食只在正日 18:00–20:00 與補辦（需已送出）
	var cases:=[[OPEN,false],[SHOW-1.0,false],[SHOW,true],[CLOSE-1.0,true],[CLOSE,false],[REPLAY,true],[REPLAY_END-1.0,true],[REPLAY_END,false],[INVITE,false]]
	for c in cases:
		expect(bool(vw(rec,B,float(c[0]))["meal"])==bool(c[1]),"meal with delivery at %s is %s"%[str(c[0]),str(c[1])])
	var undelivered:=sorted_record(A,OPEN)
	for c in [SHOW,CLOSE-1.0,REPLAY,REPLAY+500.0]:
		expect(not bool(vw(undelivered,A,c)["meal"]),"no meal without delivery at %s"%str(c))
	expect(not bool(vw({},A,SHOW)["meal"]),"no meal on empty record")
	# 正日晚間送出，立即共食
	var late:=go(sorted_record(A,SHOW+5.0),A,"deliver","dry",SHOW+10.0,"late delivery")
	expect(bool(vw(late,C,SHOW+10.0)["meal"]),"meal starts at delivery after 18:00")
	expect(bool(vw(d,B,OPEN)["delivered"]!="" ),"delivered visible")
	# 補辦日送出後可共食
	var replay:=delivered_record(A,REPLAY+100.0)
	expect(bool(vw(replay,B,REPLAY+101.0)["meal"]),"replay meal after delivery")

func section_views_and_privacy()->void:
	var keys:=["carry","claimed","delivered","eligible","meal","phase","plots","shared","sorted","year"]
	var v:=vw({},A,OPEN)
	var got:=v.keys()
	got.sort()
	expect(got==keys,"view has exactly the documented keys")
	expect(v["plots"]==Radish.layout(0) and v["carry"]==[] and v["delivered"]=="","fresh view")
	expect(v["sorted"]=={"small":0,"medium":0,"large":0},"fresh sorted")
	expect(not bool(v["eligible"]) and not bool(v["claimed"]) and not bool(v["meal"]),"fresh flags")
	expect(String(v["phase"])=="open" and int(v["year"])==0,"view phase and year")
	var small:=idx(0,0,"small")
	var rec:=go(go({},A,"pull",str(small),OPEN,"A pulls"),B,"pull",str(idx(0,1,"large")),OPEN+1.0,"B pulls")
	var va:=vw(rec,A,OPEN+2.0)
	var vb:=vw(rec,B,OPEN+2.0)
	var vc:=vw(rec,C,OPEN+2.0)
	expect(va["carry"]==["small"] and vb["carry"]==["large"] and vc["carry"]==[],"carry is own only")
	expect(va["plots"]==vb["plots"] and vb["plots"]==vc["plots"],"plots are shared")
	expect(va["plots"][small]=="","plot blank after harvest")
	for view in [va,vb,vc]:
		var text:=JSON.stringify(view)
		expect(text.find(A)<0 and text.find(B)<0 and text.find(C)<0,"view holds no identities")
		var k:Array=view.keys()
		k.sort()
		expect(k==keys,"view keys stable")
	expect(not bool(vc["eligible"]) and not bool(va["eligible"]),"not eligible before delivery")
	# 內容型別
	for key in ["plots","carry","shared"]:
		for x in va[key]:
			expect(typeof(x)==TYPE_STRING,"%s holds strings"%key)
	for s in SIZES:
		expect(typeof(va["sorted"][s])==TYPE_INT,"sorted counts are ints")
	# 檢視不改輸入，壞資料也不崩
	var before:=var_to_bytes(rec)
	vw(rec,A,OPEN)
	expect(var_to_bytes(rec)==before,"view does not mutate")
	for bad in [null,"x",[],{"year":0},{"year":0,"plots":[]},12]:
		var bv:=vw(bad,A,OPEN)
		expect(bv["plots"]==Radish.layout(0) and bv["carry"]==[] and not bool(bv["eligible"]),"bad record views as fresh")
	for bad_actor in ["","  ","a\nb"]:
		var bv:=vw(rec,bad_actor,OPEN)
		expect(bv["carry"]==[] and not bool(bv["eligible"]) and not bool(bv["claimed"]),"bad actor sees nothing own")
	# 關閉時段仍可看完成的畫面（唯讀）
	var done:=delivered_record(A,OPEN)
	var closed:=vw(done,C,CLOSE+5.0)
	expect(String(closed["phase"])=="closed" and closed["delivered"]=="soup" and closed["sorted"]["small"]==1,"closed phase still shows result")
	expect(vw(done,A,YEAR+OPEN)["delivered"]=="" and vw(done,A,YEAR+OPEN)["plots"]==Radish.layout(1),"new year views fresh")

func section_rollover()->void:
	var old:=delivered_record(A,OPEN)
	var next:=YEAR+OPEN
	expect(Radish.valid(old,next),"older year stays valid")
	fails(old,A,"claim","",next,"cannot claim last year's run")
	fails(old,A,"claim","",YEAR+CLOSE,"cannot claim last year's run later")
	var fresh:=go(old,B,"pull",str(idx(1,0,"small")),next,"pull in new year")
	expect(int(fresh["year"])==1 and fresh["delivered"]=="" and fresh["claimed"]==[] and fresh["contributors"]==[B],"new year restarts the run")
	expect(fresh["plots"][idx(1,0,"small")]=="" and fresh["sorted"]=={"small":0,"medium":0,"large":0},"new year fresh plots")
	var solo1:=sorted_record(A,next,1)
	solo1=go(solo1,A,"deliver","soup",next,"deliver in year 1")
	solo1=go(solo1,A,"claim","",next,"claim in year 1")
	# 未來年度
	fails(solo1,A,"pull","0",OPEN,"record from the future")
	expect(not Radish.valid(solo1,OPEN),"future record invalid at earlier time")
	expect(Radish.valid(solo1,next),"same year valid")
	# 當年起算前的時間，空紀錄一樣有效
	expect(Radish.valid({},OPEN) and Radish.valid({},NAN),"empty valid anytime")

func section_json()->void:
	var rec:=delivered_record(A,OPEN)
	rec=go(rec,A,"claim","",OPEN,"claim before json")
	var parsed:Variant=JSON.parse_string(JSON.stringify(rec))
	expect(typeof(parsed)==TYPE_DICTIONARY and Radish.valid(parsed,OPEN),"JSON round trip is valid")
	var mid:=go({},B,"pull",str(idx(0,0,"large")),OPEN,"mid pull")
	var mid_parsed:Variant=JSON.parse_string(JSON.stringify(mid))
	expect(Radish.valid(mid_parsed,OPEN),"JSON carry round trip valid")
	var after:=act(mid_parsed,B,"sort","large",OPEN)
	expect(okay(after) and typeof(st(after)["year"])==TYPE_INT and typeof(st(after)["sorted"]["large"])==TYPE_INT,"apply normalizes JSON numbers")
	expect(Radish.valid(st(after),OPEN),"normalized state valid")
	var viewed:=vw(mid_parsed,B,OPEN)
	expect(viewed["carry"]==["large"] and typeof(viewed["year"])==TYPE_INT,"view reads JSON data")
	var again:Variant=JSON.parse_string(JSON.stringify(st(after)))
	expect(Radish.valid(again,OPEN),"state survives another round trip")

func section_malformed()->void:
	var good:=go(go({},A,"pull",str(idx(0,0,"small")),OPEN,"seed pull"),B,"pull",str(idx(0,1,"large")),OPEN,"seed pull b")
	expect(Radish.valid(good,OPEN),"seed record valid")
	for raw in [null,"x",12,[],[1],true]:
		expect(not Radish.valid(raw,OPEN),"non-dictionary invalid")
		var r:=act(raw,A,"pull","0",OPEN)
		expect(not okay(r) and st(r).is_empty(),"non-dictionary apply refuses")
	var dropped:Dictionary=good.duplicate(true)
	dropped.erase("claimed")
	var extra:Dictionary=good.duplicate(true)
	extra["extra"]=1
	var cases:=[
		["extra key",extra],
		["missing key",dropped],
		["year string",mut(good,"year","0")],
		["year negative",mut(good,"year",-1)],
		["year fractional",mut(good,"year",0.5)],
		["year huge",mut(good,"year",1000000)],
		["year nan",mut(good,"year",NAN)],
		["plots short",mut(good,"plots",["","","","",""])],
		["plots long",mut(good,"plots",Radish.layout(0)+["small"])],
		["plots wrong size",mut(good,"plots",["large","large","large","large","large","large"])],
		["plots non string",mut(good,"plots",[1,2,3,4,5,6])],
		["plots dict",mut(good,"plots",{})],
		["sorted missing key",mut(good,"sorted",{"small":0,"medium":0})],
		["sorted extra key",mut(good,"sorted",{"small":0,"medium":0,"large":0,"huge":0})],
		["sorted two",mut(good,"sorted",{"small":2,"medium":0,"large":0})],
		["sorted negative",mut(good,"sorted",{"small":-1,"medium":0,"large":0})],
		["sorted bool",mut(good,"sorted",{"small":true,"medium":0,"large":0})],
		["sorted array",mut(good,"sorted",[0,0,0])],
		["delivered bad",mut(good,"delivered","tea")],
		["delivered number",mut(good,"delivered",1)],
		["delivered unsorted",mut(good,"delivered","soup")],
		["contributors dict",mut(good,"contributors",{})],
		["contributors duplicate",mut(good,"contributors",[A,A,B])],
		["contributors empty id",mut(good,"contributors",[A,"",B])],
		["contributors padded id",mut(good,"contributors",[A," "+B]) ],
		["contributors missing",mut(good,"contributors",[])],
		["claimed not contributor",mut(good,"claimed",[C])],
		["claimed before delivery",mut(good,"claimed",[A])],
		["claimed duplicate",mut(good,"claimed",[A,A])],
		["carrying array",mut(good,"carrying",[])],
		["carrying stranger",mut(good,"carrying",{A:["small"],B:["large"],C:["medium"]})],
		["carrying empty list",mut(good,"carrying",{A:[],B:["large"]})],
		["carrying duplicate size",mut(good,"carrying",{A:["small","small"],B:["large"]})],
		["carrying bad size",mut(good,"carrying",{A:["tiny"],B:["large"]})],
		["carrying not list",mut(good,"carrying",{A:"small",B:["large"]})],
		["carrying too many",mut(good,"carrying",{A:["small","medium","large","small"],B:["large"]})],
		["carrying lost radish",mut(good,"carrying",{A:["small"]})],
		["carrying duplicated radish",mut(good,"carrying",{A:["small","medium"],B:["large"]})],
		["sorted duplicated radish",mut(good,"sorted",{"small":1,"medium":0,"large":0})],
	]
	for c in cases:
		var raw:Dictionary=c[1]
		var label:String=c[0]
		expect(not Radish.valid(raw,OPEN),"invalid: "+label)
		var before:=var_to_bytes(raw)
		for verb in ["pull","sort","deliver","claim"]:
			var r:=act(raw,A,verb,{"pull":"0","sort":"small","deliver":"soup","claim":""}[verb],OPEN)
			expect(not okay(r),"%s refuses %s"%[label,verb])
			expect(var_to_bytes(raw)==before and var_to_bytes(st(r))==before,"%s leaves state unchanged for %s"%[label,verb])
	# 單獨檢查：合法形狀的變體仍被接受
	var float_year:=good.duplicate(true)
	float_year["year"]=0.0
	expect(Radish.valid(float_year,OPEN),"whole float year accepted")
	var unordered:=good.duplicate(true)
	unordered["contributors"]=[B,A]
	expect(Radish.valid(unordered,OPEN),"contributor order is free")
	expect(Radish.valid({},OPEN),"empty accepted")
	# 先拔先分揀完整一輪的守恆
	var full:=delivered_record(A,OPEN)
	var total:=0
	for s in SIZES:
		total+=int(full["sorted"][s])
	for p in full["plots"]:
		if p!="":
			total+=1
	expect(total==6-3+3,"every radish is accounted for after a full run")
