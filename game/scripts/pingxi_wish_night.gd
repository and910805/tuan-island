extends RefCounted
## 平溪天燈・十分許願夜：純規則模組（不讀檔、不看現實時鐘、不用亂數、不碰其他系統）。
##
## 曆法（年內日，0 起算；一年 56 日；世界時間 1 秒 = 1 遊戲分鐘）：
##   INVITE_DAY=5 收請帖；OPEN_FIRST=OPEN_LAST=6 正場 16:00–23:00；
##   REPLAY_FIRST=7..REPLAY_LAST=8 補放（全天）。其餘日期 upcoming／closed。
##   公開放燈秀：正場日 19:00 起自動進行 14 遊戲分鐘，與任何玩家、紀錄無關。
##
## 個人存檔（只有本人；沒有 actor／token）：
##   {} 或 {"year":int>=1, "pattern":"plum"|"river"|"star",
##          "cards":[{"year":int,"pattern":String}, ...]}
##   year／pattern＝最近一次選的圖樣與其年份。cards＝每年放燈後的紀念卡，年份嚴格遞增、每年一張。
##   cards 最後一張的年份等於 year 時代表該年已放燈（finished），此時 pattern 必須與該卡相同。
##   整數可以是 JSON 讀回的整數浮點。年份不可晚於 now 所在年份。
##
## 動作（apply）：
##   "paint"   arg＝圖樣：正場或補放期、本年尚未放燈時可選或改選。
##   "release" arg＝""：已選圖樣、本年尚未放燈；正場須 19:00 後，補放期隨時。
##             加入年度紀念卡；整個存檔第一次放燈才 reward=true（發給「十分紙燈」）。
##   失敗（存檔不合法、動詞不對、時段不對）state 與傳入的存檔內容相同，reward=false。
##   跨年可以重新進場；同年正場選好的圖樣會帶到補放期。

const Weather=preload("res://scripts/weather.gd")

const ACTION:="pingxi_wish_night"
const KEY:="pingxi_wish_night"
const VIEW_KEY:="own_pingxi_wish_night"
const ALBUM_KEY:="own_pingxi_wish_album"
const LAMP:="pingxi_wish_lamp"
const LAMP_NAME:="十分紙燈"

const YEAR_DAYS:=56
const DAY_MINUTES:=1440
const INVITE_DAY:=5
const OPEN_FIRST:=6
const OPEN_LAST:=6
const OPEN_MINUTE:=960
const CLOSE_MINUTE:=1380
const SHOW_MINUTE:=1140
const SHOW_DURATION:=14
const REPLAY_FIRST:=7
const REPLAY_LAST:=8
const MAX_YEAR:=1000000
const MAX_CARDS:=200

const PATTERNS:=["plum","river","star"]
const PATTERN_NAMES:={"plum":"梅花","river":"溪流","star":"星星"}
const HOSTS:=["阿桂","老陳","小潔"]
const WISHES:=["「願一路都有燈，也有人等你回來。」","「願你忙完了，還記得留一點時間看河。」","「願你今年走到一個以前只在圖上見過的地方。」"]
const VERBS:=["paint","release"]
const RECORD_KEYS:=["cards","pattern","year"]

const BAD_RECORD:="許願夜的紀錄無法讀取，請重新操作。"
const BAD_VERB:="沒有這個動作。"
const BAD_PATTERN:="請從梅花、溪流、星星中選一個圖樣。"
const BAD_ARG:="放燈不需要額外內容。"
const NOT_OPEN:="十分許願夜還沒開放，或今年已經結束了。"
const FINISHED:="今年的天燈已經放上夜空了。"
const NO_PATTERN:="先替天燈畫上圖樣。"
const TOO_EARLY:="天燈要等 19:00 後才能放。"

static func _whole(value:Variant) -> bool:
	if not (value is int or value is float):return false
	var number:=float(value)
	return is_finite(number) and floorf(number)==number

static func _year_of(now:float) -> int:
	return int(floorf(Weather.day_index(now)/float(YEAR_DAYS)))+1

static func _minute(now:float) -> float:
	return fposmod(Weather.safe_time(now),float(DAY_MINUTES))

static func _doy(now:float) -> int:
	return int(fposmod(Weather.day_index(now),float(YEAR_DAYS)))

static func calendar(now:float) -> Dictionary:
	var day:=_doy(now)
	var minute:=_minute(now)
	var phase:="upcoming"
	if day<INVITE_DAY:
		phase="upcoming"
	elif day<OPEN_FIRST:
		phase="invite"
	elif day<=OPEN_LAST:
		if minute<float(OPEN_MINUTE):phase="invite"
		elif minute<float(CLOSE_MINUTE):phase="open"
		else:phase="closed"
	elif day>=REPLAY_FIRST and day<=REPLAY_LAST:
		phase="replay"
	else:
		phase="closed"
	return {"phase":phase,"year":_year_of(now)}

## 公開放燈秀進度：正場日 19:00 起 14 遊戲分鐘，回傳 [0,1)；其餘時間 -1.0。
static func show_progress(now:float) -> float:
	var day:=_doy(now)
	if day<OPEN_FIRST or day>OPEN_LAST:return -1.0
	var elapsed:=_minute(now)-float(SHOW_MINUTE)
	if elapsed<0.0 or elapsed>=float(SHOW_DURATION):return -1.0
	return elapsed/float(SHOW_DURATION)

static func host_of(year:int) -> String:
	return HOSTS[posmod(year-1,HOSTS.size())]

static func story_of(year:int,pattern:String) -> String:
	var host:=host_of(year)
	var motif:String=PATTERN_NAMES.get(pattern,"")
	if motif.is_empty():
		return "第 %d 年，%s在十分的鐵道旁備好了紙燈和墨筆，等你畫上今年的圖樣。"%[year,host]
	return "%s陪你放了畫著%s的紙燈。%s"%[host,motif,WISHES[posmod(year-1,WISHES.size())]]

## 結構檢查；通過回傳正規化副本（整數化），否則回傳 null。max_year<0 表示不檢查未來年份。
static func _clean(raw:Variant,max_year:int) -> Variant:
	if not raw is Dictionary:return null
	var d:Dictionary=raw
	if d.is_empty():return {}
	if d.size()!=RECORD_KEYS.size():return null
	for key in RECORD_KEYS:
		if not d.has(key):return null
	if not _whole(d.year) or float(d.year)<1.0 or float(d.year)>float(MAX_YEAR):return null
	var year:=int(d.year)
	if max_year>=0 and year>max_year:return null
	if not d.pattern is String or d.pattern not in PATTERNS:return null
	if not d.cards is Array or d.cards.size()>MAX_CARDS:return null
	var cards:Array=[]
	var last:=0
	for card in d.cards:
		if not card is Dictionary or card.size()!=2 or not card.has("year") or not card.has("pattern"):return null
		if not _whole(card.year) or float(card.year)<1.0 or float(card.year)>float(MAX_YEAR):return null
		var card_year:=int(card.year)
		if card_year<=last or card_year>year:return null
		if not card.pattern is String or card.pattern not in PATTERNS:return null
		last=card_year
		cards.append({"year":card_year,"pattern":String(card.pattern)})
	if last==year and cards[cards.size()-1].pattern!=d.pattern:return null
	return {"year":year,"pattern":String(d.pattern),"cards":cards}

static func valid(raw:Variant,now:float) -> bool:
	return _clean(raw,_year_of(now))!=null

static func history(raw:Variant) -> Array:
	var rec:Variant=_clean(raw,-1)
	var out:Array=[]
	if rec==null or rec.is_empty():return out
	for card:Dictionary in rec.cards:
		out.append({"year":int(card.year),"pattern":str(card.pattern),"story":story_of(int(card.year),str(card.pattern))})
	return out

## 本年狀態：{pattern, finished}。pattern 空字串＝本年尚未選。
static func _status(rec:Dictionary,year:int) -> Dictionary:
	if rec.is_empty():return {"pattern":"","finished":false}
	for card:Dictionary in rec.cards:
		if int(card.year)==year:return {"pattern":str(card.pattern),"finished":true}
	if int(rec.year)==year:return {"pattern":str(rec.pattern),"finished":false}
	return {"pattern":"","finished":false}

static func _release_time_ok(phase:String,now:float) -> bool:
	if phase=="replay":return true
	return phase=="open" and _minute(now)>=float(SHOW_MINUTE)

static func view(raw:Variant,now:float) -> Dictionary:
	var cal:=calendar(now)
	var year:int=cal.year
	var cleaned:Variant=_clean(raw,year)
	var good:bool=cleaned!=null
	var rec:Dictionary=cleaned if good else {}
	var st:=_status(rec,year)
	var phase:String=cal.phase
	var live:bool=good and phase in ["open","replay"]
	var pattern:String=st.pattern
	var done:bool=st.finished
	return {"phase":phase,"year":year,"pattern":pattern,
		"can_paint":live and not done,
		"can_release":live and not done and not pattern.is_empty() and _release_time_ok(phase,now),
		"finished":done,"history":history(rec),"host":host_of(year),"story":story_of(year,pattern)}

static func _result(ok:bool,message:String,state:Dictionary,reward:bool) -> Dictionary:
	return {"ok":ok,"message":message,"state":state,"reward":reward}

static func apply(raw:Dictionary,verb:String,arg:String,now:float) -> Dictionary:
	var kept:Dictionary=raw.duplicate(true)
	var cal:=calendar(now)
	var year:int=cal.year
	var cleaned:Variant=_clean(raw,year)
	if cleaned==null:return _result(false,BAD_RECORD,kept,false)
	if verb not in VERBS:return _result(false,BAD_VERB,kept,false)
	var rec:Dictionary=cleaned
	var phase:String=cal.phase
	if phase not in ["open","replay"]:return _result(false,NOT_OPEN,kept,false)
	var st:=_status(rec,year)
	if st.finished:return _result(false,FINISHED,kept,false)
	var cards:Array=rec.cards if not rec.is_empty() else []
	if verb=="paint":
		if arg not in PATTERNS:return _result(false,BAD_PATTERN,kept,false)
		var painted:={"year":year,"pattern":arg,"cards":cards.duplicate(true)}
		return _result(true,"天燈畫上了「%s」。放燈前還可以改。"%PATTERN_NAMES[arg],painted,false)
	if not arg.is_empty():return _result(false,BAD_ARG,kept,false)
	if str(st.pattern).is_empty():return _result(false,NO_PATTERN,kept,false)
	if not _release_time_ok(phase,now):return _result(false,TOO_EARLY,kept,false)
	if cards.size()>=MAX_CARDS:return _result(false,"小卡已收滿，還可以在廣場看燈。",kept,false)
	var first:=cards.is_empty()
	var out_cards:Array=cards.duplicate(true)
	out_cards.append({"year":year,"pattern":str(st.pattern)})
	var released:={"year":year,"pattern":str(st.pattern),"cards":out_cards}
	var message:="天燈升空了，今年的紀念卡收進相簿。"
	if first:message="天燈升空了！第一盞許願天燈讓你收下「%s」。"%LAMP_NAME
	return _result(true,message,released,first)
