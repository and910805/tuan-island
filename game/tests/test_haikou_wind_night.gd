extends SceneTree
## 屏東車城・海口聽風夜純規則測試（不依賴 world/transit；時間以 now 傳入）。
const S=preload("res://scripts/haikou_wind_night.gd")
const DAY:=1440.0
const YEAR:=56.0*1440.0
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

func t(year:int,day:int,minute:float)->float:
	return float(year-1)*YEAR+float(day)*DAY+minute

func act(rec:Variant,who:String,verb:String,site:String,arg:String,now:float)->Dictionary:
	return S.apply(rec,who,verb,site,arg,now)

## 一站做到完成；回傳最後的 state。
func build_site(rec:Variant,who:String,site:String,material:String,now:float,year:int)->Dictionary:
	var cur:Variant=rec
	var r:=act(cur,who,"read",site,"",now);expect(r.ok and r.event=="flag","read %s"%site);cur=r.state
	r=act(cur,who,"spot",site,S.correct_spot(year,site),now);expect(r.ok and r.event=="spot","spot %s"%site);cur=r.state
	r=act(cur,who,"material",site,material,now);expect(r.ok and r.event==material,"material %s"%site);cur=r.state
	var ph:=S.phrase(year,site)
	for i in S.SLOTS:
		r=act(cur,who,"hang",site,"%d:%s"%[i,ph[i]],now);expect(r.ok,"hang %s %d: %s"%[site,i,r.message]);cur=r.state
	return r

func has_token(v:Variant,tokens:Array)->bool:
	var text:=JSON.stringify(v)
	for tk in tokens:
		if text.contains(String(tk)):return true
	return false

func run()->void:
	var UP:=t(1,41,600);var INV1:=t(1,42,600);var INV2:=t(1,43,539)
	var OPEN:=t(1,43,540);var DAYT:=t(1,43,600);var SHOW:=t(1,43,1050);var CLOSE:=t(1,43,1260)
	var REP:=t(1,44,540);var REP_END:=t(1,44,1020)
	# ---- contract / phases ----
	expect(S.ACTION=="haikou_wind_night" and S.KEY==S.ACTION and S.REGION=="haikou" and S.VIEW_KEY=="own_haikou_wind_night" and S.PUBLIC_KEY=="haikou_wind_night_public","contract ids")
	expect(S.calendar(UP).phase=="upcoming" and S.calendar(INV1).phase=="invite" and S.calendar(INV2).phase=="invite","upcoming/invite")
	expect(S.calendar(OPEN).phase=="open" and S.calendar(t(1,43,1259)).phase=="open" and S.calendar(CLOSE).phase=="closed","open 09:00 inclusive .. 21:00 exclusive")
	expect(S.calendar(t(1,44,539)).phase=="closed" and S.calendar(REP).phase=="replay" and S.calendar(t(1,44,1019)).phase=="replay" and S.calendar(REP_END).phase=="closed","replay 09:00..17:00 on 冬3")
	expect(S.calendar(t(1,45,600)).phase=="closed" and S.calendar(t(2,41,0)).phase=="upcoming" and S.calendar(t(2,43,600)).year==2,"after replay closed; year rolls")
	expect(S.calendar(-5.0).phase=="upcoming" and S.calendar("x").year==1 and S.calendar(NAN).year==1,"calendar tolerates junk time")
	expect(not S.seat_open(INV2) and S.seat_open(OPEN) and S.seat_open(REP) and not S.seat_open(CLOSE),"seat_open == festival")
	var pv0:=S.public_view({},DAYT);var pv1:=S.public_view({},SHOW);var pv2:=S.public_view({},REP);var pv3:=S.public_view({},INV1)
	expect(pv0.festival and not pv0.show and pv1.show and pv2.show and pv2.festival and not pv3.festival and not pv3.show,"show only >=17:30 on open day, all replay")
	# ---- wind / theme ----
	expect(S.theme(1)=="a" and S.theme(2)=="b" and S.theme(3)=="a" and S.theme_name(1)!=S.theme_name(2),"theme alternates")
	expect(S.wind(1,"north").strength=="strong" and S.wind(2,"north").strength=="gentle" and S.wind(1,"north").dir=="東北" and S.wind(2,"mid").dir=="東","odd/even wind differ")
	expect(S.wind(1,"zzz").is_empty() and S.phrase(1,"zzz").is_empty() and S.correct_spot(1,"zzz")=="","unknown site empty")
	expect(S.correct_spot(1,"north")=="lee" and S.correct_spot(1,"mid")=="open" and S.correct_spot(2,"north")=="open" and S.correct_spot(2,"mid")=="lee","correct spot follows strength")
	expect(S.phrase(1,"north")!=S.phrase(2,"north") and S.phrase(1,"mid")==S.THEME_PHRASES.a.mid,"phrases per theme")
	# ---- read: daily vs festival ----
	var rd:=act({},A,"read","north","",INV1)
	expect(rd.ok and rd.event=="flag" and rd.state.is_empty() and rd.message.contains("東北") and rd.message.contains("強陣風"),"daily read describes wind, no record")
	var rd2:=act({},A,"read","north","",t(2,10,600))
	expect(rd2.ok and rd2.message.contains("東方向") and rd2.message.contains("和緩海風") and rd2.state.is_empty(),"daily read year 2 wind")
	var rf:=act({},A,"read","north","",DAYT)
	expect(rf.ok and rf.state.sites.north.read and rf.state.sites.north.who.has(A) and not rf.state.sites.mid.read and rf.state.year==1,"festival read sets read+who")
	# ---- not festival refusals ----
	var rec_off:Dictionary=rf.state
	for ph in [INV1,CLOSE,UP,t(1,45,0)]:
		var r:=act(rec_off,A,"spot","north","lee",ph)
		expect(not r.ok and r.message==S.NOT_OPEN and r.state==rec_off and r.event=="","not festival refuses spot")
	# ---- spot ----
	var nr:=act({},A,"spot","north","lee",DAYT)
	expect(not nr.ok and nr.message==S.NEED_READ and nr.state.is_empty(),"spot needs read")
	var w1:=act(rec_off,A,"spot","north","open",DAYT)
	expect(not w1.ok and w1.event=="hint" and w1.message.contains("風太強") and w1.state==rec_off,"strong+open hint, unchanged")
	var rg:=act({},A,"read","mid","",DAYT)
	var w2:=act(rg.state,A,"spot","mid","lee",DAYT)
	expect(not w2.ok and w2.event=="hint" and w2.message.contains("風很輕") and w2.state==rg.state,"gentle+lee hint")
	var sp:=act(rec_off,B,"spot","north","lee",DAYT)
	expect(sp.ok and sp.event=="spot" and sp.state.sites.north.spot=="lee" and not sp.state.sites.north.who.has(B),"right spot sets")
	var sd:=act(sp.state,A,"spot","north","lee",DAYT)
	expect(not sd.ok and sd.message==S.SPOT_DUP and sd.state==sp.state,"spot dup")
	var sd2:=act(sp.state,A,"spot","north","open",DAYT)
	expect(not sd2.ok and sd2.message==S.SPOT_DUP,"spot dup even with other answer")
	expect(not act(rec_off,A,"spot","north","sky",DAYT).ok and not act(rec_off,A,"spot","north","",DAYT).ok,"bad spot arg")
	# ---- material ----
	var m0:=act(rec_off,A,"material","north","wood",DAYT)
	expect(not m0.ok and m0.message==S.NEED_SPOT,"material needs spot")
	var m1:=act(sp.state,A,"material","north","wood",DAYT)
	expect(m1.ok and m1.event=="wood" and m1.state.sites.north.material=="wood","material wood")
	var m2:=act(m1.state,A,"material","north","shell",DAYT)
	expect(m2.ok and m2.event=="shell" and m2.state.sites.north.material=="shell","material switchable before hang")
	var m3:=act(m2.state,A,"material","north","mixed",DAYT)
	expect(m3.ok and m3.event=="mixed","mixed ok")
	expect(not act(m3.state,A,"material","north","glass",DAYT).ok,"bad material")
	# ---- hang ----
	var ph:=S.phrase(1,"north")  # long, mid, short
	var h0:=act(sp.state,A,"hang","north","0:%s"%ph[0],DAYT)
	expect(not h0.ok and h0.message==S.NEED_MATERIAL,"hang needs material")
	var base:Dictionary=m1.state
	var hx:=act(base,A,"hang","north","1:%s"%ph[1],DAYT)
	expect(not hx.ok and hx.message==S.HANG_AHEAD and hx.state==base,"out-of-order slot refused")
	var low:=act(base,A,"hang","north","0:long" if ph[0]!="long" else "0:short",DAYT)
	expect(not low.ok and low.event=="hint" and low.state==base,"wrong length hint")
	# pitch text direction: needed long, gave short => too high, change longer
	expect(low.message.contains("太高了") and low.message.contains("長"),"hint: too high -> longer (%s)"%low.message)
	var hl:=act(base,A,"hang","north","0:short",DAYT)
	expect(hl.message.contains("太高了"),"short for long is too high")
	var hh:=act(m1.state,A,"hang","north","0:long",DAYT)
	expect(hh.ok and hh.event=="hang" and hh.state.sites.north.hung==["long"] and hh.state.sites.north.who.has(A),"right first piece")
	var hd:=act(hh.state,B,"hang","north","0:long",DAYT)
	expect(not hd.ok and hd.message==S.HANG_DUP and hd.state==hh.state,"duplicate slot refused")
	var lock:=act(hh.state,A,"material","north","shell",DAYT)
	expect(not lock.ok and lock.message==S.MATERIAL_LOCKED and lock.state==hh.state,"material locked after hang")
	var h1:=act(hh.state,B,"hang","north","1:mid",DAYT)
	expect(h1.ok and h1.state.sites.north.who.has(B),"second helper hangs")
	var low2:=act(h1.state,A,"hang","north","2:long",DAYT)
	expect(not low2.ok and low2.event=="hint" and low2.message.contains("太低了") and low2.message.contains("短"),"too low -> shorter (%s)"%low2.message)
	var mid_wrong:=act(hh.state,A,"hang","north","1:short",DAYT)
	expect(mid_wrong.message.contains("太高了") and mid_wrong.message.contains("中間"),"mid-specific text")
	var h2:=act(h1.state,A,"hang","north","2:short",DAYT)
	expect(h2.ok and h2.event=="station" and h2.state.sites.north.done and not h2.completed,"station done event")
	expect(not act(h2.state,A,"hang","north","2:short",DAYT).ok and not act(h2.state,A,"hang","north","3:short",DAYT).ok,"nothing past 3")
	expect(not act(base,A,"hang","north","0",DAYT).ok and not act(base,A,"hang","north","0:tiny",DAYT).ok and not act(base,A,"hang","north","x:long",DAYT).ok,"bad hang args")
	# ---- unknown verb / site / actor / record ----
	for bad in [["dance","north"],["read","guide"],["read","moon"],["","north"]]:
		var r:=act(base,A,bad[0],bad[1],"",DAYT)
		expect(not r.ok and r.state==base and r.event=="","unknown verb/site %s fails unchanged"%str(bad))
	expect(not act(base,"",  "read","north","",DAYT).ok and not act(base," x","read","north","",DAYT).ok and not act(base,"a\nb","read","north","",DAYT).ok,"bad actor")
	expect(not act({"year":"x"},A,"read","north","",DAYT).ok and not act("junk",A,"read","north","",DAYT).ok and not act(null,A,"read","north","",DAYT).ok,"junk record refused")
	# ---- finale ----
	var cur:Dictionary={}
	var last:Dictionary={}
	last=build_site({},A,"north","wood",DAYT,1);cur=last.state
	last=build_site(cur,B,"mid","shell",DAYT,1);cur=last.state
	expect(not last.completed and last.event=="station" and cur.memories.is_empty() and cur.archive.is_empty(),"two stations: no finale yet")
	last=build_site(cur,C,"south","mixed",DAYT,1);cur=last.state
	expect(last.completed and last.event=="finale" and last.message.contains("入夜到海堤聽合奏"),"third station finale")
	expect(cur.memories.size()==3 and cur.memories[A]==[1] and cur.memories[B]==[1] and cur.memories[C]==[1],"every contributor gets year 1 memory")
	expect(cur.archive.has("1") and cur.archive["1"].theme=="a" and cur.archive["1"].sites.north.material=="wood" and cur.archive["1"].sites.mid.material=="shell" and cur.archive["1"].sites.south.spot=="lee","archive for year 1")
	expect(S.valid(cur,DAYT) and S.valid(cur),"finished record valid")
	# ---- no day reset 冬2 -> 冬3 ----
	var half:Dictionary=build_site({},A,"north","wood",DAYT,1).state
	var replay_view:=S.public_view(half,REP)
	expect(replay_view.sites.north.done and replay_view.done_count==1,"冬2 build persists into 冬3 replay")
	var rp:=build_site(half,B,"mid","shell",REP,1)
	expect(rp.ok and rp.state.sites.north.done and rp.state.sites.mid.done,"build continues on replay day")
	# ---- year reset keeps memories/archive ----
	var y2:=t(2,43,600)
	var yv:=S.public_view(cur,y2)
	expect(yv.year==2 and yv.done_count==0 and not yv.complete and yv.archive.has("1") and yv.theme=="b","year 2 view: sites reset, archive kept")
	expect(S.view(cur,A,y2).memories==[1] and not S.view(cur,A,y2).this_year and S.view(cur,A,DAYT).this_year,"view memories / this_year")
	var r2:=act(cur,A,"read","north","",y2)
	expect(r2.ok and r2.state.year==2 and r2.state.sites.north.read and not r2.state.sites.mid.read and r2.state.memories[A]==[1] and r2.state.archive.has("1"),"year change resets sites only")
	var cur2:Dictionary=r2.state
	for s in S.SITES:cur2=build_site(cur2,A,s,"wood",y2,2).state
	expect(cur2.memories[A]==[1,2] and cur2.archive.has("2") and cur2.archive["2"].theme=="b" and cur2.memories.has(B) and cur2.memories[B]==[1],"year 2 finale appends memory, archive both years")
	# future record refused
	expect(not S.valid(cur2,DAYT) and act(cur2,A,"read","north","",DAYT).ok==false,"future-year record invalid at earlier time")
	expect(S.public_view(cur2,DAYT).year==1 and S.public_view(cur2,DAYT).done_count==0,"future record never leaks into view")
	# ---- valid() junk ----
	expect(S.valid({}) and S.valid({},DAYT) and not S.valid(null) and not S.valid([]) and not S.valid("x") and not S.valid({"year":1}) and not S.valid({"year":0,"sites":{},"memories":{},"archive":{}}),"valid basics")
	var j:Dictionary=cur.duplicate(true)
	j.sites.north.hung=["long"]
	expect(not S.valid(j),"done flag must match hung count")
	j=cur.duplicate(true);j.sites.north.spot="sky";expect(not S.valid(j),"bad spot enum")
	j=cur.duplicate(true);j.sites.north.material="";expect(not S.valid(j),"hung requires material")
	j=cur.duplicate(true);j.memories[A]=[2,1];expect(not S.valid(j),"memories must ascend")
	j=cur.duplicate(true);j.memories[A]=[];expect(not S.valid(j),"empty memory list invalid")
	j=cur.duplicate(true);j.archive["x"]=j.archive["1"];expect(not S.valid(j),"archive key must be a year")
	j=cur.duplicate(true);j.archive["1"].theme="z";expect(not S.valid(j),"archive theme enum")
	j=cur.duplicate(true);j.extra=1;expect(not S.valid(j),"extra key invalid")
	j=cur.duplicate(true);j.sites.erase("south");expect(not S.valid(j),"missing site invalid")
	j=cur.duplicate(true);j.year=1.5;expect(not S.valid(j),"fractional year invalid")
	j=cur.duplicate(true);j.sites.north.who["bad id "]=true;expect(not S.valid(j),"bad actor id in who")
	j=cur.duplicate(true);j.sites.north.who[A]=false;expect(not S.valid(j),"who value must be true")
	# ---- JSON round trip (floats) ----
	var rt:Variant=JSON.parse_string(JSON.stringify(cur))
	expect(S.valid(rt,DAYT) and S.state_of(rt,DAYT)==S.state_of(cur,DAYT) and JSON.stringify(S.state_of(rt,DAYT))==JSON.stringify(S.state_of(cur,DAYT)),"JSON round trip equal")
	var rt_half:Variant=JSON.parse_string(JSON.stringify(half))
	expect(act(rt_half,B,"read","mid","",DAYT).ok and S.state_of(rt_half,y2).sites.north.done==false,"loaded record usable")
	expect(S.state_of(j,DAYT).is_empty() and S.state_of(cur2,DAYT).is_empty(),"state_of invalid -> {}")
	# ---- public view / privacy ----
	var pv:=S.public_view(cur,DAYT)
	expect(pv.complete and pv.done_count==3 and pv.phrases.size()==3 and pv.phrases.north==S.phrase(1,"north") and pv.sites.north.helpers==1 and pv.sites.north.material=="wood","public view complete")
	expect(not has_token(pv,[A,B,C]) and not has_token(S.view(cur,A,DAYT),[B,C]),"no tokens in public view (only own view may mention nothing)")
	expect(pv.wind.north.strength=="strong" and pv.wind.north.strength_name=="強陣風" and pv.wind.north.dir=="東北" and not pv.wind.north.has("spot_name_correct") and not JSON.stringify(pv.wind).contains("lee"),"wind public without answer")
	var pv_half:=S.public_view(half,DAYT)
	expect(pv_half.phrases.size()==1 and pv_half.phrases.has("north") and not pv_half.complete and pv_half.sound_phase=="haikou_fest_day","phrases only for done sites")
	expect(S.public_view("junk",DAYT).year==1 and S.public_view({"year":"x"},DAYT).done_count==0,"public view survives junk")
	var vw:=S.view(half,A,DAYT)
	expect(vw.contributed and vw[S.VIEW_KEY].contributed and vw.phase=="open" and vw.memories==[] and not S.view(half,C,DAYT).contributed and not S.view(half,"",DAYT).contributed,"own view contributed")
	# ---- geometry ----
	expect(S.in_bounds(Vector2i(30,30)) and not S.in_bounds(Vector2i(5,5)) and S.in_reach(Vector2(34.5,30.5),"mid") and not S.in_reach(Vector2(40.5,30.5),"mid") and not S.in_reach(Vector2(NAN,1),"mid") and not S.in_reach(Vector2(34.5,30.5),"zzz"),"in_bounds / in_reach")
	expect(S.is_seat("24,26") and S.is_seat("24,34") and not S.is_seat("25,26") and not S.is_seat(""),"is_seat")
	# ---- cue / sound ----
	expect(S.cue("flag")=="haikou_flag" and S.cue("spot")=="haikou_flag" and S.cue("arrive")=="haikou_flag" and S.cue("hint")=="notice" and S.cue("finale")=="reward","cue basics")
	expect(S.cue("sit")=="haikou_seat" and S.cue("stand")=="haikou_seat" and S.cue("skip")=="action" and S.cue("panel")=="action" and S.cue("replay")=="journal_page" and S.cue("memory")=="journal_page","cue seat/ui")
	expect(S.cue("wood")=="haikou_wood" and S.cue("shell")=="haikou_shell" and S.cue("mixed")=="haikou_mixed","cue materials")
	expect(S.cue("hang","shell")=="haikou_shell" and S.cue("hang","mixed")=="haikou_mixed" and S.cue("hang")=="haikou_wood" and S.cue("hang","glass")=="haikou_wood","cue hang by material, demo default")
	expect(S.cue("station","shell")=="haikou_phrase_shell" and S.cue("medley","mixed")=="haikou_phrase_mixed" and S.cue("station")=="haikou_phrase_wood","phrase cues")
	expect(S.phrase_cue("wood")=="haikou_phrase_wood" and S.phrase_cue("")=="haikou_phrase_wood" and S.phrase_cue("zzz")=="haikou_phrase_wood" and S.phrase_cue("mixed")=="haikou_phrase_mixed","phrase_cue")
	expect(S.cue("nonsense")=="action","unknown event falls back")
	for e in S.CUE_EVENTS:expect(S.cue(e,"wood")!="","cue for %s"%e)
	expect(S.sound_phase("open",600,false)=="haikou_fest_day" and S.sound_phase("open",1050,false)=="haikou_fest_night" and S.sound_phase("replay",600,false)=="haikou_fest_night","sound_phase festival")
	expect(S.sound_phase("closed",600,false)=="haikou_daily" and S.sound_phase("invite",600,false)=="haikou_daily" and S.sound_phase("closed",600,true)=="haikou_medley" and S.sound_phase("open",1100,true)=="haikou_medley","sound_phase daily / medley")
	for sp_id in ["haikou_daily","haikou_fest_day","haikou_fest_night","haikou_medley"]:expect(S.SOUND_PHASES.has(sp_id),"known sound phase %s"%sp_id)
	expect(S.track_for("open")=="haikou_wind_night" and S.track_for("replay")=="haikou_wind_night" and S.track_for("closed")=="haikou" and S.track_for("invite")=="haikou" and S.track_for("upcoming")=="haikou","track_for")
	expect(S.public_view({},DAYT).sound_phase=="haikou_fest_day" and S.public_view({},SHOW).sound_phase=="haikou_fest_night" and S.public_view({},INV1).sound_phase=="haikou_daily","public sound_phase base")
	print("HAIKOU_RULES checks=%d failures=%d exit=%d"%[checks,failures,1 if failures>0 or checks==0 else 0])
	quit(1 if failures>0 or checks==0 else 0)

func _initialize()->void:
	run.call_deferred()
