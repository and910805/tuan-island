extends SceneTree
## Rule tests for res://scripts/wangan_drift_post.gd（望安・風鈴漂流郵局），只透過公開介面。
const Post=preload("res://scripts/wangan_drift_post.gd")
const DAY:=1440.0
const YEAR:=56.0*1440.0
const FEST:=25.0*DAY
const OPEN:=FEST+540.0
const NOON:=FEST+720.0
const LAST_SEND:=FEST+1079.0
const SHOW:=FEST+1080.0
const LAST_SHOW:=FEST+1319.0
const CLOSE:=FEST+1320.0
const MAIL:=26.0*DAY+480.0
const A:="drift-alpha-q7k2"
const B:="drift-beta-m4x9"
const C:="drift-gamma-z1p8"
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
	section_repeat()
	section_invalid_args()
	section_friend_offline()
	section_claim()
	section_json()
	section_rollover()
	section_malformed()
	section_source()
	print("WANGAN_DRIFT_POST_TESTS checks=%d failures=%d"%[checks,failures])
	quit(int(failures>0 or checks==0))

# ---------- helpers ----------

func act(rec:Variant,id:String,verb:String,t:float,arg:String="")->Dictionary:
	var r:Variant=Post.apply(rec,id,verb,t,arg)
	var out:Dictionary={}
	if typeof(r)==TYPE_DICTIONARY:
		out=r
	expect(typeof(r)==TYPE_DICTIONARY,"apply returns Dictionary for "+verb)
	expect(typeof(out.get("ok",null))==TYPE_BOOL,"apply has bool ok")
	expect(typeof(out.get("message",null))==TYPE_STRING and String(out.get("message",""))!="","apply has message")
	expect(out.has("state") and typeof(out.get("state",null))==TYPE_DICTIONARY,"apply has state dictionary")
	expect(typeof(out.get("reward",null))==TYPE_STRING,"apply has string reward")
	return out

func okay(r:Dictionary)->bool:
	return typeof(r.get("ok",null))==TYPE_BOOL and bool(r["ok"])

## 成功：回傳新的 state（原紀錄不被修改）。
func passes(rec:Variant,id:String,verb:String,t:float,arg:String,msg:String)->Dictionary:
	var before:PackedByteArray=var_to_bytes(rec)
	var r:=act(rec,id,verb,t,arg)
	expect(okay(r),msg+" ok")
	expect(var_to_bytes(rec)==before,msg+" does not mutate input")
	expect(Post.valid(r.get("state",null),t),msg+" state valid")
	return r

func fails(rec:Variant,id:String,verb:String,t:float,arg:String,msg:String)->Dictionary:
	var before:PackedByteArray=var_to_bytes(rec)
	var r:=act(rec,id,verb,t,arg)
	expect(not okay(r),msg+" fails")
	expect(String(r.get("reward",""))=="",msg+" gives no reward")
	expect(var_to_bytes(rec)==before,msg+" leaves input unchanged")
	if typeof(rec)==TYPE_DICTIONARY:
		expect(var_to_bytes(r.get("state",null))==before,msg+" state equals input")
	return r

func vw(rec:Variant,id:String,t:float)->Dictionary:
	var v:Variant=Post.view(rec,id,t)
	if typeof(v)==TYPE_DICTIONARY:
		return v
	expect(false,"view returns Dictionary")
	return {}

func flag(d:Dictionary,key:String)->bool:
	var v:Variant=d.get(key,null)
	return typeof(v)==TYPE_BOOL and bool(v)

func txt(d:Dictionary,key:String)->String:
	var v:Variant=d.get(key,null)
	if typeof(v)==TYPE_STRING:
		return String(v)
	return "<missing>"

func mail(rec:Variant,id:String,t:float)->Array:
	var m:Variant=vw(rec,id,t).get("mail",null)
	expect(typeof(m)==TYPE_ARRAY,"mail is array")
	return m if typeof(m)==TYPE_ARRAY else []

func phase_at(t:float)->String:
	return String(Post.calendar(t).get("phase",""))

func roundtrip(rec:Dictionary)->Dictionary:
	var parsed:Variant=JSON.parse_string(JSON.stringify(rec))
	expect(typeof(parsed)==TYPE_DICTIONARY,"JSON parses back to Dictionary")
	return parsed if typeof(parsed)==TYPE_DICTIONARY else {}

# ---------- sections ----------

func section_constants()->void:
	expect(Post.REGION=="home","region")
	expect(Post.KEY=="wangan_drift_post" and Post.ACTION=="wangan_drift_post","key/action")
	expect(Post.VIEW_KEY=="own_wangan_drift_post","view key")
	expect(Post.TITLE!="","title")
	expect(Post.REWARD=="wangan_harbor_stamp" and Post.REWARD_NAME=="風鈴港口郵票","reward")
	expect(Post.INVITE_DAY==24 and Post.OPEN_FIRST==25 and Post.OPEN_LAST==25,"days")
	expect(Post.OPEN_MINUTE==540 and Post.DEPART_MINUTE==1080 and Post.CLOSE_MINUTE==1320,"minutes")
	expect(Post.MAIL_DAY==26 and Post.MAIL_MINUTE==480,"mail time")
	expect(Post.PHRASES.size()==3 and Post.STAMPS.has("shell") and Post.STAMPS.has("wave") and Post.STAMPS.size()==2,"presets")
	expect(Post.HOSTS.size()>=3,"several hosts")
	var seen:Dictionary={}
	for y in range(1,9):
		var h:String=Post.host_of(y)
		expect(h!="" and not h.contains("_") and not h.contains("wangan"),"host is a plain name")
		seen[h]=true
	expect(seen.size()>=3,"hosts rotate across years")
	expect(Post.host_of(1)==Post.host_of(1+Post.HOSTS.size()),"hosts cycle")
	expect(Post.host_of(0)==Post.host_of(1) and Post.host_of(-5)==Post.host_of(1),"host_of clamps low years")
	expect(Post.valid(Post.fresh()) and Post.fresh().is_empty(),"fresh is valid and empty")

func section_calendar()->void:
	expect(phase_at(0.0)=="upcoming","year start upcoming")
	expect(phase_at(23.0*DAY+1439.0)=="upcoming","doy 23 upcoming")
	expect(phase_at(24.0*DAY)=="invite" and phase_at(24.0*DAY+1439.0)=="invite","invite day")
	expect(phase_at(FEST)=="invite" and phase_at(FEST+539.0)=="invite","festival morning still invite")
	expect(phase_at(OPEN)=="open" and phase_at(LAST_SEND)=="open" and phase_at(LAST_SHOW)=="open","open window")
	expect(phase_at(CLOSE)=="closed" and phase_at(26.0*DAY)=="closed" and phase_at(YEAR-1.0)=="closed","closed after")
	expect(int(Post.calendar(0.0).year)==1 and int(Post.calendar(YEAR).year)==2 and phase_at(YEAR)=="upcoming","year numbering")
	expect(phase_at(YEAR+OPEN)=="open","year 2 opens again")
	expect(phase_at(-5.0)=="upcoming" and phase_at(NAN)=="upcoming" and phase_at(INF)!="" ,"odd time safe")
	var pv:Dictionary=Post.public_view(NOON)
	expect(txt(pv,"phase")=="open" and not flag(pv,"watching"),"public noon not watching")
	expect(not flag(Post.public_view(LAST_SEND),"watching"),"17:59 not watching")
	expect(flag(Post.public_view(SHOW),"watching") and flag(Post.public_view(LAST_SHOW),"watching"),"18-22 watching")
	expect(not flag(Post.public_view(CLOSE),"watching"),"22:00 not watching")
	expect(not flag(Post.public_view(FEST+100.0),"watching"),"morning not watching")
	expect(not Post.public_view(NOON).has("mail"),"public view has no mailbox")
	expect(Post.delivery_time(1)==MAIL and Post.delivery_time(2)==YEAR+MAIL,"delivery time")

func section_solo()->void:
	var rec:=Post.fresh()
	fails(rec,A,"send",0.0,"calm:shell:resident","send before event")
	fails(rec,A,"send",24.0*DAY+600.0,"calm:shell:resident","send on invite day")
	fails(rec,A,"send",FEST+539.0,"calm:shell:resident","send before 09:00")
	fails(rec,A,"send",SHOW,"calm:shell:resident","send after departure")
	fails(rec,A,"send",CLOSE,"calm:shell:resident","send after close")
	var v:=vw(rec,A,NOON)
	expect(flag(v,"can_send") and not flag(v,"sent") and not flag(v,"can_claim") and not flag(v,"claimed"),"fresh open view")
	expect(txt(v,"phase")=="open" and int(v.get("year",0))==1,"view phase/year")
	for k in ["phase","year","watching","can_send","can_claim","claimed","sent","mail"]:
		expect(v.has(k),"view has "+k)
	expect(not flag(vw(rec,A,SHOW),"can_send"),"cannot send during show")
	expect(not flag(vw(rec,A,FEST+10.0),"can_send"),"cannot send before open")
	var r:=passes(rec,A,"send",LAST_SEND,"bell:wave:resident","solo send at 17:59")
	var s:Dictionary=r["state"]
	expect(String(r.get("reward",""))=="","send gives no reward")
	v=vw(s,A,LAST_SEND)
	expect(flag(v,"sent") and not flag(v,"can_send") and not flag(v,"can_claim"),"sent pending view")
	expect(mail(s,A,LAST_SEND).is_empty(),"no reply at send time")
	expect(mail(s,A,MAIL-1.0).is_empty(),"no reply before 08:00 next day")
	expect(not flag(vw(s,A,MAIL-1.0),"can_claim"),"cannot claim pending")
	fails(s,A,"claim",MAIL-1.0,"","claim before reply")
	var rows:=mail(s,A,MAIL)
	expect(rows.size()==1,"reply appears at 08:00 next day")
	if rows.size()==1:
		var row:Dictionary=rows[0]
		expect(int(row.get("year",0))==1,"row year")
		expect(txt(row,"stamp")=="wave","row stamp is preset id")
		expect(txt(row,"message")!="" and txt(row,"message")!="<missing>","row has friendly text")
		expect(txt(row,"label").contains(Post.host_of(1)),"row names the resident host")
		expect(not row.has("sender") and not row.has("target"),"row has no raw keys")
	expect(flag(vw(s,A,MAIL),"can_claim"),"can claim after reply")
	# 信箱日後任何日期都能開。
	expect(mail(s,A,40.0*DAY).size()==1,"mailbox opens later same year")
	# 他人看不到。
	expect(mail(s,B,MAIL).is_empty() and not flag(vw(s,B,MAIL),"can_claim"),"other player sees nothing")
	expect(not flag(vw(s,B,NOON),"sent"),"other player not sent")
	# 單人回信在同年其他時間也可領郵票。
	var c:=passes(s,A,"claim",50.0*DAY,"","solo claim late")
	expect(String(c.get("reward",""))==Post.REWARD,"claim reward id")
	expect(flag(vw(c["state"],A,50.0*DAY),"claimed") and not flag(vw(c["state"],A,50.0*DAY),"can_claim"),"claimed view")

func section_repeat()->void:
	var s1:Dictionary=passes(Post.fresh(),A,"send",OPEN,"calm:shell:resident","first send")["state"]
	fails(s1,A,"send",NOON,"calm:shell:resident","same repeat")
	fails(s1,A,"send",NOON,"bell:wave:resident","different repeat to resident")
	fails(s1,A,"send",LAST_SEND,"tide:wave:"+B,"repeat to friend")
	expect(not flag(vw(s1,A,NOON),"can_send"),"view blocks repeat")
	var s2:Dictionary=passes(s1,B,"send",NOON,"tide:wave:"+A,"other player may send")["state"]
	expect(Post.valid(s2),"two senders valid")
	# 同一人，失敗的嘗試不吃掉機會。
	var f:=fails(Post.fresh(),C,"send",NOON,"calm:oops:resident","bad stamp first")
	passes(f["state"],C,"send",NOON,"calm:shell:resident","still can send after failed try")

func section_invalid_args()->void:
	var rec:Dictionary=Post.fresh()
	var bad:Array=["","calm","calm:shell","calm:shell:","calm::resident",":shell:resident","::",
		"nope:shell:resident","calm:nope:resident","CALM:shell:resident","hello world:shell:resident","calm:shell:resident\nhi",
		"calm:shell: "+B,"calm:shell:"+B+" ","calm:shell:\t","calm:shell:"+"x".repeat(200),"calm:shell:"+B+"\u0007",
		"我愛你:shell:resident","calm:shell:resident "," calm:shell:resident"]
	for a in bad:
		fails(rec,A,"send",NOON,String(a),"invalid arg '%s'"%String(a).c_escape())
	fails(rec,A,"send",NOON,"calm:shell:"+A,"cannot mail yourself")
	fails(rec,A,"send",NOON,"free text:shell:resident","free text is not a preset phrase")
	fails(rec,"resident","send",NOON,"calm:shell:"+B,"reserved actor")
	fails(rec,"","send",NOON,"calm:shell:resident","empty actor")
	fails(rec," "+A,"send",NOON,"calm:shell:resident","padded actor")
	fails(rec,A,"dance",NOON,"","unknown verb")
	fails(rec,A,"claim",NOON,"x","claim with arg")
	fails(rec,A,"claim",NOON,"","claim with nothing received")
	# 自由文字不得成為信的內容：訊息與列都只含預設文字。
	var s:Dictionary=passes(rec,A,"send",NOON,"calm:shell:"+B,"valid friend send")["state"]
	expect(not JSON.stringify(s).contains("free"),"no free text stored")
	var posts:Array=s["posts"]
	expect(posts.size()==1 and String(posts[0]["phrase"])=="calm","only preset phrase stored")
	# 損壞的紀錄不可被 apply。
	fails({"posts":"x","claims":{}},A,"send",NOON,"calm:shell:resident","corrupt record")
	fails("not a dict",A,"send",NOON,"calm:shell:resident","non-dict record")
	fails(null,A,"send",NOON,"calm:shell:resident","null record")

func section_friend_offline()->void:
	var r:=passes(Post.fresh(),A,"send",NOON,"tide:shell:"+B,"send to friend")
	var s:Dictionary=r["state"]
	expect(String(r.get("message",""))!="" and not String(r["message"]).contains(B) and not String(r["message"]).contains(A),"send message hides tokens")
	# 寄件人隔天收回執。
	var sv:=vw(s,A,NOON)
	expect(flag(sv,"sent") and flag(sv,"pending") and mail(s,A,MAIL-1.0).is_empty(),"Sender waits for the receipt until mail hour")
	expect(not flag(sv,"can_claim"),"Sender cannot claim before delivery")
	var srows:=mail(s,A,MAIL)
	expect(srows.size()==1 and flag(vw(s,A,MAIL),"can_claim"),"Sender can claim after the receipt arrives")
	if srows.size()==1:
		expect(txt(srows[0],"stamp")=="shell" and int(srows[0].get("year",0))==1,"receipt stamp/year")
	# 朋友沒上線、信還沒到。
	expect(mail(s,B,NOON).is_empty() and mail(s,B,MAIL-1.0).is_empty(),"friend sees nothing before mail hour")
	expect(not flag(vw(s,B,MAIL-1.0),"can_claim"),"friend cannot claim before mail")
	fails(s,B,"claim",MAIL-1.0,"","friend claim before mail")
	# 之後任何日期登入都看得到。
	for t in [MAIL,MAIL+DAY,YEAR-1.0]:
		var rows:=mail(s,B,t)
		expect(rows.size()==1,"friend incoming at %d"%int(t))
		if rows.size()==1:
			var row:Dictionary=rows[0]
			expect(int(row.get("year",0))==1 and txt(row,"stamp")=="shell","incoming year/stamp")
			expect(txt(row,"message")==String(Post.PHRASES["tide"]),"incoming is the preset phrase")
			expect(txt(row,"label")!="<missing>","incoming has label")
	# 離線後的下一年仍保存。
	expect(mail(s,B,YEAR+10.0*DAY).size()==1,"incoming persists into next year")
	# 不外洩代號：所有 view 的序列化文字都不含任何玩家代號。
	for t in [NOON,MAIL,YEAR+10.0*DAY]:
		for who in [A,B,C]:
			var dump:String=JSON.stringify(vw(s,who,t))
			expect(not dump.contains(A) and not dump.contains(B) and not dump.contains(C),"view leaks no token")
			expect(not dump.contains("sender") and not dump.contains("target") and not dump.contains("posts"),"view leaks no raw key")
	expect(JSON.stringify(Post.public_view(NOON)).find("drift-")==-1,"public view leaks no token")
	# 第三者什麼都看不到。
	expect(mail(s,C,MAIL).is_empty(),"bystander sees nothing")
	# 朋友收信後領郵票，寄件人也領自己的一枚，互不影響。
	var cb:=passes(s,B,"claim",MAIL+5.0,"","friend claims")
	expect(String(cb["reward"])==Post.REWARD,"friend reward")
	var ca:=passes(cb["state"],A,"claim",MAIL+5.0,"","sender claims with receipt")
	expect(String(ca["reward"])==Post.REWARD,"sender reward")
	# 朋友回寄也行：互寄各算一封。
	var s2:Dictionary=passes(s,B,"send",NOON+10.0,"bell:wave:"+A,"friend replies")["state"]
	expect(mail(s2,A,MAIL).size()==2,"sender gets receipt plus incoming after mail hour")
	expect(mail(s2,A,NOON+20.0).is_empty(),"Incoming and receipt are both hidden before mail hour")

func section_claim()->void:
	var s:Dictionary=passes(Post.fresh(),A,"send",NOON,"calm:wave:"+B,"setup")["state"]
	var c1:=passes(s,B,"claim",MAIL,"","first claim")
	expect(String(c1["reward"])==Post.REWARD,"reward on first claim")
	expect(Post.REWARD_NAME!="" and String(c1["message"]).contains(Post.REWARD_NAME),"claim message names stamp")
	var st:Dictionary=c1["state"]
	fails(st,B,"claim",MAIL+1.0,"","repeat claim")
	fails(st,B,"claim",YEAR*3.0,"","repeat claim much later")
	expect(flag(vw(st,B,MAIL),"claimed") and not flag(vw(st,B,MAIL),"can_claim"),"claimed flags")
	expect(not flag(vw(s,B,MAIL),"claimed") and flag(vw(s,B,MAIL),"can_claim"),"original unchanged")
	# 結構上，郵票不是背包物品：紀錄裡沒有 items/inventory。
	var d:String=JSON.stringify(st)
	expect(not d.contains("inventory") and not d.contains("count") and not d.contains("item"),"no inventory format")
	# 沒有信的人不能領。
	fails(st,C,"claim",MAIL,"","no mail no claim")
	# 無效 claim 不改狀態、可再次成功。
	fails(s,B,"claim",MAIL,"junk","claim with arg")
	passes(s,B,"claim",MAIL,"","claim ok afterwards")

func section_json()->void:
	var s:Dictionary=Post.fresh()
	s=passes(s,A,"send",NOON,"calm:shell:resident","A sends")["state"]
	s=passes(s,B,"send",NOON+1.0,"bell:wave:"+C,"B sends")["state"]
	s=passes(s,C,"claim",MAIL,"","C claims")["state"]
	var back:=roundtrip(s)
	expect(Post.valid(back),"reloaded valid")
	expect(Post.valid(back,MAIL),"reloaded valid with now")
	expect(JSON.stringify(vw(back,A,MAIL))==JSON.stringify(vw(s,A,MAIL)),"A view same after reload")
	expect(JSON.stringify(vw(back,C,MAIL))==JSON.stringify(vw(s,C,MAIL)),"C view same after reload")
	expect(flag(vw(back,C,MAIL),"claimed"),"claim survives reload")
	expect(int(vw(back,A,MAIL).get("year",0))==1 and typeof(vw(back,A,MAIL)["year"])==TYPE_INT,"view year is int after reload")
	for row in mail(back,A,MAIL):
		expect(typeof(row["year"])==TYPE_INT,"row year int after reload")
	fails(back,A,"send",NOON+5.0,"calm:shell:resident","repeat after reload")
	fails(back,C,"claim",MAIL+3.0,"","repeat claim after reload")
	var more:=passes(back,A,"claim",MAIL,"","claim after reload")
	var again:=roundtrip(more["state"])
	expect(Post.valid(again) and flag(vw(again,A,MAIL),"claimed"),"second reload keeps claim")
	# 重載後的下一年可再寄。
	var y2:=passes(again,A,"send",YEAR+NOON,"tide:wave:resident","next year after reload")
	expect(Post.valid(roundtrip(y2["state"])),"year-2 state survives reload")
	# 空紀錄 JSON。
	expect(Post.valid(roundtrip(Post.fresh())),"empty record survives reload")

func section_rollover()->void:
	var s:Dictionary=passes(Post.fresh(),A,"send",NOON,"calm:shell:resident","year 1 send")["state"]
	s=passes(s,B,"send",NOON,"bell:wave:"+A,"year 1 B to A")["state"]
	# 年 2 又可寄；年 1 的信保留。
	var t2:=YEAR+NOON
	expect(flag(vw(s,A,t2-NOON+10.0*DAY),"sent")==false,"sent flag resets in new year")
	expect(not flag(vw(s,A,YEAR-1.0),"can_send"),"closed at end of year 1")
	var v2:=vw(s,A,t2)
	expect(int(v2.get("year",0))==2 and flag(v2,"can_send") and not flag(v2,"sent"),"year 2 fresh send state")
	expect(mail(s,A,t2).size()==2,"year 1 mail kept in year 2")
	var s2:Dictionary=passes(s,A,"send",t2,"tide:wave:"+C,"year 2 send")["state"]
	var rows:=mail(s2,A,YEAR+MAIL)
	expect(rows.size()==3,"prior years plus new receipt")
	if rows.size()==3:
		expect(int(rows[0]["year"])==2,"newest year first")
		expect(int(rows[1]["year"])==1 and int(rows[2]["year"])==1,"older rows kept")
	expect(String(Post.host_of(2))!=String(Post.host_of(1)),"host rotates")
	fails(s2,A,"send",t2+5.0,"calm:shell:resident","year 2 repeat")
	expect(mail(s2,C,YEAR+MAIL).size()==1,"year 2 friend mail arrives")
	# 終身郵票：年 1 領過，年 2 再領失敗。
	var c:Dictionary=passes(s,A,"claim",YEAR-5.0,"","claim in year 1")["state"]
	var s3:Dictionary=passes(c,A,"send",t2,"calm:wave:resident","year 2 send after claim")["state"]
	fails(s3,A,"claim",YEAR+MAIL,"","lifetime claim once")
	expect(flag(vw(s3,A,YEAR+MAIL),"claimed") and not flag(vw(s3,A,YEAR+MAIL),"can_claim"),"claimed persists across years")
	# 舊紀錄不得比現在更新。
	var future:Dictionary=passes(Post.fresh(),A,"send",YEAR*2.0+NOON,"calm:shell:resident","year 3 send")["state"]
	fails(future,B,"send",NOON,"calm:shell:resident","record newer than now")
	expect(not Post.valid(future,NOON) and Post.valid(future,YEAR*2.0+NOON),"valid(now) rejects future years")
	expect(mail(future,A,NOON).is_empty() and not flag(vw(future,A,NOON),"can_send"),"view of future record is inert")
	# 跨年保留信件及終身郵票。
	var rec:Dictionary=Post.fresh()
	var claimed:Dictionary=passes(rec,A,"send",NOON,"calm:shell:resident","bound year 1")
	rec=passes(claimed["state"],A,"claim",MAIL,"","bound claim")["state"]
	var last_year:=11
	for y in range(2,last_year+1):
		rec=passes(rec,A,"send",float(y-1)*YEAR+NOON,"bell:wave:resident","bound year %d"%y)["state"]
	var now:=float(last_year-1)*YEAR+MAIL
	var years:Dictionary={}
	for row in mail(rec,A,now):
		years[int(row["year"])]=true
	expect(years.size()==last_year and years.has(last_year),"The new letter joins the old mail")
	expect(years.has(1) and years.has(2),"The oldest years are still readable")
	expect((rec["posts"] as Array).size()==last_year,"Earlier mail stays in the save")
	expect(flag(vw(rec,A,now),"claimed"),"The lifetime claim stays used across years")
	fails(rec,A,"claim",now,"","The later claim is still rejected")

func section_malformed()->void:
	var good:Dictionary=passes(Post.fresh(),A,"send",NOON,"calm:shell:"+B,"good")["state"]
	expect(Post.valid(good) and Post.valid(good,NOON),"good valid")
	expect(not Post.valid(null) and not Post.valid("x") and not Post.valid([]),"non-dict invalid")
	expect(not Post.valid({"posts":[]}) and not Post.valid({"claims":{}}),"missing key invalid")
	expect(not Post.valid({"posts":[],"claims":{},"extra":1}),"extra key invalid")
	expect(Post.valid({"posts":[],"claims":{}}),"empty full shape valid")
	var base:Dictionary={"year":1,"sender":A,"target":B,"phrase":"calm","stamp":"shell"}
	var cases:Array=[]
	for k in base:
		var m:Dictionary=base.duplicate()
		m.erase(k)
		cases.append(m)
	var extra:Dictionary=base.duplicate()
	extra["text"]="hi"
	cases.append(extra)
	for edit in [["year",0],["year",-1],["year",1.5],["year","1"],["year",NAN],["year",INF],["year",1e15],
			["sender",""],["sender","resident"],["sender",5],["sender",A+"\n"],["sender"," "+A],
			["target",A],["target",""],["target",3],["target",B+" "],
			["phrase","free text"],["phrase",""],["phrase",1],["stamp","star"],["stamp",null]]:
		var m:Dictionary=base.duplicate()
		m[edit[0]]=edit[1]
		cases.append(m)
	for c in cases:
		expect(not Post.valid({"posts":[c],"claims":{}}),"malformed post rejected %s"%str(c))
		fails({"posts":[c],"claims":{}},C,"send",NOON,"calm:shell:resident","apply rejects malformed post")
	var dup:Dictionary=base.duplicate()
	dup["target"]="resident"
	expect(not Post.valid({"posts":[base,dup],"claims":{}}),"duplicate sender-year rejected")
	var later:Dictionary=base.duplicate()
	later["year"]=2
	later["sender"]=B
	later["target"]=A
	var earlier:Dictionary=base.duplicate()
	expect(not Post.valid({"posts":[later,earlier],"claims":{}}),"unsorted years rejected")
	expect(Post.valid({"posts":[earlier,later],"claims":{}}),"sorted years valid")
	var spread:Dictionary=base.duplicate()
	spread["year"]=10
	spread["sender"]=C
	expect(Post.valid({"posts":[base,spread],"claims":{}}),"The mailbox allows gaps between visits")
	expect(not Post.valid({"posts":{},"claims":{}}) and not Post.valid({"posts":[],"claims":[]}),"wrong container types")
	expect(not Post.valid({"posts":[],"claims":{"":1}}),"empty claim id")
	expect(not Post.valid({"posts":[],"claims":{"resident":1}}),"reserved claim id")
	expect(not Post.valid({"posts":[],"claims":{A:0}}) and not Post.valid({"posts":[],"claims":{A:"x"}}) and not Post.valid({"posts":[],"claims":{A:true}}),"bad claim year")
	expect(Post.valid({"posts":[],"claims":{A:1.0}}),"float claim year from JSON ok")
	expect(not Post.valid({"posts":[],"claims":{A:5}},NOON),"claim from future rejected with now")
	# 容量界線。
	var many:Array=[]
	for i in Post.MAX_POSTS+1:
		var p:Dictionary=base.duplicate()
		p["sender"]="p%d"%i
		many.append(p)
	expect(not Post.valid({"posts":many,"claims":{}}),"too many posts rejected")
	many.pop_back()
	expect(Post.valid({"posts":many,"claims":{}}),"post cap exactly valid")
	var full:Dictionary={"posts":many,"claims":{}}
	fails(full,C,"send",NOON,"calm:shell:resident","full mailbox rejects send")
	var nc:Dictionary={}
	for i in Post.MAX_CLAIMS+1:
		nc["c%d"%i]=1
	expect(not Post.valid({"posts":[],"claims":nc}),"too many claims rejected")
	# view 對壞紀錄不當機也不洩漏。
	var bv:=vw({"posts":"x","claims":{}},A,NOON)
	expect(not flag(bv,"can_send") and not flag(bv,"can_claim") and mail({"posts":"x","claims":{}},A,NOON).is_empty(),"view of corrupt record is inert")
	expect(not flag(vw(Post.fresh(),"",NOON),"can_send"),"view with bad actor is inert")

func section_source()->void:
	var f:=FileAccess.open("res://scripts/wangan_drift_post.gd",FileAccess.READ)
	expect(f!=null,"source readable")
	if f==null:
		return
	var src:=f.get_as_text()
	f.close()
	var needle:="preload(\"res://scripts/"
	var at:=0
	var bad:=false
	while true:
		at=src.find(needle,at)
		if at<0:
			break
		var rest:=src.substr(at+needle.length(),32)
		if not rest.begins_with("weather.gd"):
			bad=true
		at+=needle.length()
	expect(not bad,"only Weather is preloaded")
	expect(not src.contains("world.gd") or src.contains("不載入 World"),"does not load World")
	expect(not src.contains("randi") and not src.contains("randf") and not src.contains("Time.get"),"no randomness or clock")
