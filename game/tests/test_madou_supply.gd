extends SceneTree
## 臺南・麻豆柚園年度共用出貨 (scripts/madou_supply.gd) 純規則測試。
## 全部走真實的 calendar / view / apply / valid，沒有直接寫入以外的捷徑；
## 唯一手寫的是「被竄改的存檔字典」(tamper 類測試)。不碰世界、不連網。
const MS=preload("res://scripts/madou_supply.gd")

const DAY:=1440
const YEAR:=56*1440

var checks:=0
var failures:=0


func expect(value:bool,message:String) -> bool:
	checks+=1
	if not value:
		failures+=1
		push_error("FAIL "+message)
	return value


## 第 year 年（1 起算）第 day 天（0 起算）hour:minute 的遊戲分鐘。
func t(year:int,day:int,hour:int=0,minute:int=0) -> int:
	return ((year-1)*56+day)*DAY+hour*60+minute


func phase(now) -> String:
	return String(MS.calendar(now)["phase"])


## 成功跑完一個動作；失敗時回報並回傳原狀態。
func step(state:Dictionary,verb:String,arg:String,now:int) -> Dictionary:
	var r:Dictionary=MS.apply(state,verb,arg,now)
	expect(bool(r["ok"]),"%s %s ok at %d: %s"%[verb,arg,now,String(r["message"])])
	return r["state"]


func fill(year:int,day:int=33) -> Dictionary:
	var s:Dictionary={}
	var good:Array[int]=MS.ripe(year)
	for i in good:
		s=step(s,"pick",str(i),t(year,day,8))
	return s


func test_constants() -> void:
	expect(MS.KEY=="madou_supply" and MS.ACTION=="madou_supply","key/action")
	expect(MS.VIEW_KEY=="own_madou_supply","view key")
	expect(MS.OPEN_FIRST==32 and MS.OPEN_LAST==37 and MS.TRAVEL_MINUTES==90,"window constants")


func test_calendar() -> void:
	expect(phase(t(1,0))=="upcoming" and int(MS.calendar(t(1,0))["year"])==1,"year 1 day 0 upcoming")
	expect(phase(t(1,31,23,59))=="upcoming","day 31 23:59 upcoming")
	expect(phase(t(1,32))=="open","day 32 00:00 open")
	expect(phase(t(1,37,23,59))=="open","day 37 23:59 open")
	expect(phase(t(1,38))=="closed","day 38 00:00 closed")
	expect(phase(t(1,55,23,59))=="closed" and int(MS.calendar(t(1,55,23,59))["year"])==1,"last minute of year 1 still year 1")
	expect(int(MS.calendar(YEAR-1)["year"])==1 and int(MS.calendar(YEAR)["year"])==2,"year rolls exactly at 56 days")
	expect(phase(YEAR)=="upcoming","new year starts upcoming")
	expect(phase(t(2,32))=="open" and int(MS.calendar(t(2,32))["year"])==2,"year 2 opens again")
	expect(phase(t(3,37,12))=="open" and int(MS.calendar(t(3,37,12))["year"])==3,"year 3 open")
	# 與前一季 / 下一季同樣的「日」不是開放日：只有年內 32..37。
	expect(phase(t(1,32-14))=="upcoming" and phase(t(1,38+14))=="closed","other seasons not open")
	expect(int(MS.calendar(-5)["year"])==1 and phase(-5)=="upcoming","negative time clamps")
	expect(int(MS.calendar(float(t(1,32))+0.5)["year"])==1 and phase(float(t(1,32))+0.5)=="open","float time")
	expect(Array(MS.calendar(0).keys())==["year","phase"],"calendar fields")


func test_ripe() -> void:
	var seen:Dictionary={}
	for year in range(1,9):
		var r:Array[int]=MS.ripe(year)
		expect(r.size()==3,"three ripe")
		for row in range(3):
			expect(r[row]/2==row and r[row]>=0 and r[row]<=5,"one ripe per pair y%d row%d"%[year,row])
			seen["%d:%d"%[row,r[row]]]=true
		expect(r==MS.ripe(year),"deterministic")
	expect(seen.size()==6,"both candidates are the ripe one in some year")
	expect(MS.ripe(1)!=MS.ripe(2),"ripe varies by year")


func test_view_fresh() -> void:
	var v:Dictionary=MS.view({},t(1,32))
	var keys:Array=v.keys()
	keys.sort()
	var want:Array=MS.VIEW_KEYS.duplicate()
	want.sort()
	expect(keys==want,"view fields exact: %s"%str(keys))
	expect(int(v["year"])==1 and v["phase"]=="open","view year/phase")
	expect(v["ripe"]==MS.ripe(1),"view ripe")
	expect((v["picked"] as Array).is_empty(),"nothing picked")
	expect(not v["packed"] and not v["dispatched"] and not v["arrived"] and int(v["remaining"])==0,"fresh flags")
	for bad in [null,5,"x",[],{"year":"a"},{"junk":1}]:
		var bv:Dictionary=MS.view(bad,t(1,32))
		expect(bv["picked"].is_empty() and not bv["packed"],"bad raw views as fresh")


func test_full_flow() -> void:
	var s:Dictionary=fill(1)
	var v:Dictionary=MS.view(s,t(1,33,9))
	expect(v["picked"]==MS.ripe(1) and not v["packed"],"three picked")
	expect(MS.valid(s,t(1,33,9)),"state valid after picks")
	s=step(s,"pack","",t(1,34,10))
	expect(MS.view(s,t(1,34,10))["packed"] and not MS.view(s,t(1,34,10))["dispatched"],"packed")
	var sent:int=t(1,35,6,30)
	s=step(s,"dispatch","",sent)
	expect(Array(s.keys()).all(func(k): return k in MS.STATE_KEYS),"state keys only known")
	var v0:Dictionary=MS.view(s,sent)
	expect(v0["dispatched"] and not v0["arrived"] and int(v0["remaining"])==90,"just sent 90 remaining")
	var v1:Dictionary=MS.view(s,sent+89)
	expect(not v1["arrived"] and int(v1["remaining"])==1,"89 min: 1 remaining")
	var v2:Dictionary=MS.view(s,sent+90)
	expect(v2["arrived"] and int(v2["remaining"])==0,"90 min: arrived")
	expect(MS.view(s,sent+100000)["arrived"] if int(MS.calendar(sent+100000)["year"])==1 else true,"later same year still arrived")
	expect(MS.valid(s,sent+90),"valid after arrival")


func test_arrival_crosses_close() -> void:
	var s:Dictionary=fill(1,37)
	s=step(s,"pack","",t(1,37,23,0))
	s=step(s,"dispatch","",t(1,37,23,30))
	expect(MS.view(s,t(1,37,23,59))["remaining"]==61 and not MS.view(s,t(1,37,23,59))["arrived"],"in transit at midnight")
	var after:Dictionary=MS.view(s,t(1,38,1,0))
	expect(after["phase"]=="closed" and after["arrived"] and after["dispatched"],"arrives after window closed")
	expect(MS.valid(s,t(1,38,1,0)),"still valid after close")


func test_branch_order_and_wrong() -> void:
	var good:Array[int]=MS.ripe(1)
	var bad:int=(good[1]^1)
	var s:Dictionary={}
	var before:Dictionary=s.duplicate(true)
	var r:Dictionary=MS.apply(s,"pick",str(bad),t(1,33))
	expect(not r["ok"] and String(r["message"])!="" and r["state"]==before,"wrong fruit refused, no mutation")
	expect("黃綠" in String(r["message"]) and "沉手" in String(r["message"]),"wrong fruit gives clue")
	s=step(s,"pick",str(good[2]),t(1,33))
	s=step(s,"pick",str(good[0]),t(1,33))
	expect(MS.view(s,t(1,33))["picked"]==[good[2],good[0]],"any row order, picked in order")
	var snap:Dictionary=s.duplicate(true)
	r=MS.apply(s,"pick",str(bad),t(1,33))
	expect(not r["ok"] and r["state"]==snap,"wrong still refused with picks")
	s=step(s,"pick",str(good[1]),t(1,33))
	expect(MS.view(s,t(1,33))["picked"].size()==3,"all three")


func test_refusals() -> void:
	var good:Array[int]=MS.ripe(1)
	var open:int=t(1,34,12)
	var s:Dictionary={}
	for arg in ["6","-1","","a","1.0"," 1","01","10","１"]:
		var r:Dictionary=MS.apply(s,"pick",arg,open)
		expect(not r["ok"] and r["state"]=={},"bad arg '%s' refused"%arg)
	expect(not MS.apply(s,"harvest","0",open)["ok"],"unknown verb")
	expect(not MS.apply(s,"pack","",open)["ok"],"pack before picks")
	expect(not MS.apply(s,"dispatch","",open)["ok"],"dispatch before pack")
	s=step(s,"pick",str(good[0]),open)
	var snap:Dictionary=s.duplicate(true)
	var again:Dictionary=MS.apply(s,"pick",str(good[0]),open)
	expect(not again["ok"] and again["state"]==snap,"already picked refused")
	var other:Dictionary=MS.apply(s,"pick",str(good[0]^1),open)
	expect(not other["ok"] and other["state"]==snap and "已經" in String(other["message"]),"picked slot rejects other fruit as already picked")
	expect(not MS.apply(s,"pack","",open)["ok"] and MS.apply(s,"pack","",open)["state"]==snap,"pack with 1/3 refused")
	s=fill(1,34)
	s=step(s,"pack","",open)
	snap=s.duplicate(true)
	expect(not MS.apply(s,"pack","",open)["ok"] and MS.apply(s,"pack","",open)["state"]==snap,"pack once")
	expect(not MS.apply(s,"pick",str(good[0]),open)["ok"],"no picks after pack")
	s=step(s,"dispatch","",open+5)
	snap=s.duplicate(true)
	var d2:Dictionary=MS.apply(s,"dispatch","",open+6)
	expect(not d2["ok"] and d2["state"]==snap,"dispatch once")
	expect(not MS.apply(s,"pack","",open+6)["ok"],"no repack after dispatch")


func test_window_refusals() -> void:
	var good:Array[int]=MS.ripe(1)
	for now in [t(1,0),t(1,31,23,59),t(1,38),t(1,50),YEAR-1]:
		var r:Dictionary=MS.apply({},"pick",str(good[0]),now)
		expect(not r["ok"] and r["state"]=={},"pick refused outside window at %d"%now)
	# 已裝箱但窗外不能送出；窗內才行。
	var s:Dictionary=fill(1,36)
	s=step(s,"pack","",t(1,37,23,59))
	var late:Dictionary=MS.apply(s,"dispatch","",t(1,38))
	expect(not late["ok"] and late["state"]==s,"cannot dispatch after close")
	var early:Dictionary=MS.apply({},"pick",str(good[0]),t(1,31,23,59))
	expect(not early["ok"],"cannot pick before open")
	expect(not MS.apply({},"pick",str(MS.ripe(2)[0]),t(2,10))["ok"],"year 2 upcoming refused")


func test_false_year_rollover() -> void:
	var s:Dictionary=fill(1)
	s=step(s,"pack","",t(1,34))
	s=step(s,"dispatch","",t(1,35))
	# 第 2 年第 0 天：相同的「年內日」不是同一年，舊紀錄不延續。
	var v:Dictionary=MS.view(s,YEAR)
	expect(int(v["year"])==2 and v["picked"].is_empty() and not v["packed"] and not v["dispatched"] and not v["arrived"],"year 1 record not carried to year 2")
	var v2:Dictionary=MS.view(s,t(2,33))
	expect(v2["phase"]=="open" and v2["picked"].is_empty() and not v2["dispatched"],"year 2 open day starts fresh")
	expect(MS.valid(s,t(2,33)),"stale year state still valid (ignored)")
	# 在第 2 年動作：從頭開始並寫成第 2 年。
	var r:Dictionary=MS.apply(s,"pick",str(MS.ripe(2)[0]),t(2,33))
	expect(r["ok"] and int(r["state"]["year"])==2 and r["state"]["picked"]==[MS.ripe(2)[0]],"stale state restarts in year 2")
	expect(not MS.apply(s,"pack","",t(2,33))["ok"],"cannot reuse year 1 picks to pack in year 2")
	expect(not MS.apply(s,"dispatch","",t(2,33))["ok"],"cannot reuse year 1 pack to dispatch in year 2")
	# 第 1 年的狀態在第 1 年的同一天不被誤認為過期。
	expect(MS.view(s,t(1,36))["dispatched"],"same year keeps record")
	# 剛過 56 天邊界前一分鐘仍是第 1 年。
	expect(int(MS.view(s,YEAR-1)["year"])==1 and MS.view(s,YEAR-1)["arrived"],"last minute year 1 keeps record")
	# 未來年份、跨年的時間戳都是假的。
	var future:Dictionary={"year":2,"picked":[]}
	expect(not MS.valid(future,t(1,33)),"future year invalid")
	var forged:Dictionary={"year":2,"picked":MS.ripe(2),"packed":t(1,33)}
	expect(not MS.valid(forged,t(2,33)),"stamp from year 1 under year 2 invalid")
	var wrapped:Dictionary={"year":2,"picked":MS.ripe(2),"packed":t(2,33)+0}
	expect(MS.valid(wrapped,t(2,33)),"proper year 2 stamp valid")


func test_valid_tamper() -> void:
	var now:int=t(1,36)
	var good:Array[int]=MS.ripe(1)
	expect(MS.valid({},now),"empty valid")
	expect(MS.valid({"year":1},now),"year only valid")
	expect(MS.valid({"year":1.0,"picked":[float(good[0])]},now),"JSON-style floats valid")
	expect(not MS.valid(null,now) and not MS.valid("x",now) and not MS.valid([],now),"non dictionary invalid")
	expect(not MS.valid({"picked":[]},now),"missing year")
	expect(not MS.valid({"year":0},now) and not MS.valid({"year":-1},now),"year < 1")
	expect(not MS.valid({"year":"1"},now) and not MS.valid({"year":1.5},now) and not MS.valid({"year":true},now),"year type")
	expect(not MS.valid({"year":1,"owner":"x"},now),"unknown key (no identities)")
	expect(not MS.valid({"year":1,"picked":[good[0]^1]},now),"wrong fruit in state")
	expect(not MS.valid({"year":1,"picked":[good[0],good[0]]},now),"duplicate slot")
	expect(not MS.valid({"year":1,"picked":[7]},now),"index out of range")
	expect(not MS.valid({"year":1,"picked":[good[0],good[1],good[2],good[0]]},now),"too many picks")
	expect(not MS.valid({"year":1,"picked":"abc"},now),"picked type")
	expect(not MS.valid({"year":1,"picked":[good[0]],"packed":t(1,33)},now),"packed without 3 picks")
	expect(not MS.valid({"year":1,"picked":good,"dispatched":t(1,33)},now),"dispatched without packed")
	expect(not MS.valid({"year":1,"picked":good,"packed":t(1,35),"dispatched":t(1,34)},now),"dispatched before packed")
	expect(not MS.valid({"year":1,"picked":good,"packed":now+1},now),"future stamp")
	expect(not MS.valid({"year":1,"picked":good,"packed":t(1,30)},now),"stamp before window")
	expect(not MS.valid({"year":1,"picked":good,"packed":t(1,38)},t(1,40)),"stamp after window")
	expect(not MS.valid({"year":1,"picked":good,"packed":"x"},now),"stamp type")
	var r:Dictionary=MS.apply({"year":1,"picked":[good[0]^1]},"pick",str(good[1]),now)
	expect(not r["ok"] and r["state"]=={"year":1,"picked":[good[0]^1]},"tampered state refused and unchanged")


func test_conservation() -> void:
	var good:Array[int]=MS.ripe(1)
	var s:Dictionary={}
	var now:int=t(1,32,1)
	for i in range(3):
		var before:Dictionary=s.duplicate(true)
		var r:Dictionary=MS.apply(s,"pick",str(good[i]),now)
		expect(s==before,"apply never mutates input (pick %d)"%i)
		expect(r["ok"] and (r["state"]["picked"] as Array).size()==i+1,"one more pick each time")
		expect(r["state"]["picked"].slice(0,i)==before.get("picked",[]),"earlier picks conserved")
		s=r["state"]
	var before2:Dictionary=s.duplicate(true)
	var p:Dictionary=MS.apply(s,"pack","",now+10)
	expect(s==before2 and p["state"]["picked"]==s["picked"] and int(p["state"]["packed"])==now+10,"pack keeps picks, stamps time")
	var d:Dictionary=MS.apply(p["state"],"dispatch","",now+20)
	expect(d["state"]["picked"]==s["picked"] and int(d["state"]["packed"])==now+10 and int(d["state"]["dispatched"])==now+20,"dispatch keeps earlier fields")
	for k in d["state"].keys():
		expect(k in MS.STATE_KEYS,"state field %s allowed"%k)
	var v:Dictionary=MS.view(d["state"],now+20)
	for k in v.keys():
		expect(k in MS.VIEW_KEYS,"view field %s allowed"%k)
	expect(not v.has("owner") and not v.has("token") and not v.has("players"),"no actor ids in view")
	# 失敗：結果的 state 與輸入相等，且是複本。
	var f:Dictionary=MS.apply(d["state"],"dispatch","",now+30)
	expect(not f["ok"] and f["state"]==d["state"],"failure leaves state equal")


func _init() -> void:
	test_constants()
	test_calendar()
	test_ripe()
	test_view_fresh()
	test_full_flow()
	test_arrival_crosses_close()
	test_branch_order_and_wrong()
	test_refusals()
	test_window_refusals()
	test_false_year_rollover()
	test_valid_tamper()
	test_conservation()
	print("madou_supply checks=%d failures=%d"%[checks,failures])
	quit(1 if failures>0 else 0)
