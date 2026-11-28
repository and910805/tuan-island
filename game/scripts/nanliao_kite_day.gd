extends RefCounted
## 南寮風箏日：純規則模組（不讀檔、不看現實時鐘、不用亂數、不碰 World／素材／其他系統）。
##
## 曆法（年內日，0 起算；一年 56 日；世界時間 1 秒 = 1 遊戲分鐘；不使用 UTC／現實時間）：
##   INVITE_DAY=14 收邀請；OPEN_DAY=15（夏 2）正場 09:00–20:00（分鐘 [540,1200)）；
##   REPLAY_FIRST=16..REPLAY_LAST=17 補放（全天）。其餘日期 upcoming／closed。
##   SHOW_MINUTE=1020（17:00）只是公開風箏秀的時間常數；本模組尚未實作秀與擺放，
##   也不以它限制放飛。
##
## calendar(now) -> {phase:"upcoming"|"invite"|"open"|"replay"|"closed", year:int>=1}
##   正場日 00:00–08:59 為 invite，09:00–19:59 為 open，20:00 起 closed。
##
## 風（wind_at(now,weather) -> "lull"|"steady"|"gust"，完全決定性）：
##   weather 為 "storm" 或 "rain" 時，戶外一律 "gust"。
##   其餘天氣（含未知字串）循環 18 遊戲分鐘，c = floor(now) mod 18：
##     正場／其他時段：c 0–6 lull、7–13 steady、14–17 gust。
##     補放（較輕鬆）：c 0–3 lull、4–15 steady、16–17 gust。仍保留 lull／gust，風的機制不變。
##
## 個人存檔（只有本人；沒有 actor／token）：
##   {} 或 {"year":int>=1, "pattern":"fish"|"bird"|"airship",
##          "history":[{"year":int,"pattern":String,"mode":"field"|"indoor"}, ...]}
##   year／pattern＝最近一次選的圖樣與其年份。history＝每年完成後一筆，年份嚴格遞增、每年一筆。
##   history 最後一筆年份等於 year 時代表該年已完成（launched），pattern 必須與該筆相同。
##   整數可以是 JSON 讀回的整數浮點。年份不可晚於 now 所在年份。
##   不含任何獎勵欄位；紀念品之後另以不同的增量機制處理。
##
## 動作（apply(raw,verb,arg,now,weather)）：
##   "choose" arg＝圖樣：open 或 replay、本年尚未完成時可選或改選。
##   "launch" arg＝""：在放飛場（位置由呼叫端確認）、已選圖樣、本年未完成、風為 steady。
##   "indoor" arg＝""：在工藝桌（位置由呼叫端確認）、天氣為 storm／rain、已選圖樣、本年未完成；
##            畫上自己的圖樣並完成本年。
##   失敗（存檔不合法、動詞不對、時段不對、風不對）不扣任何東西：state 與傳入存檔內容相同，可無限重試。
##   完成後本年再做任何 choose／launch／indoor 都失敗且 state 不變（冪等）。
##   回傳 {ok:bool, message:String, state:Dictionary}；沒有 reward 欄位。

const Weather=preload("res://scripts/weather.gd")

const ACTION:="nanliao_kite_day"
const KEY:="nanliao_kite_day"
const VIEW_KEY:="own_nanliao_kite_day"

const YEAR_DAYS:=56
const DAY_MINUTES:=1440
const INVITE_DAY:=14
const OPEN_DAY:=15
const OPEN_MINUTE:=540
const CLOSE_MINUTE:=1200
const SHOW_MINUTE:=1020
const REPLAY_FIRST:=16
const REPLAY_LAST:=17
const WIND_CYCLE:=18
const STEADY_FIRST:=7
const STEADY_LAST:=13
const REPLAY_STEADY_FIRST:=4
const REPLAY_STEADY_LAST:=15
const MAX_YEAR:=1000000
const MAX_HISTORY:=200

const PATTERNS:=["fish","bird","airship"]
const PATTERN_NAMES:={"fish":"魚","bird":"鳥","airship":"飛船"}
const STRONG_WEATHER:=["storm","rain"]
const VERBS:=["choose","launch","indoor"]
const MODES:=["field","indoor"]
const RECORD_KEYS:=["history","pattern","year"]

const BAD_RECORD:="風箏日的紀錄無法讀取，請重新操作。"
const BAD_VERB:="沒有這個動作。"
const BAD_PATTERN:="請從魚、鳥、飛船中選一個風箏圖樣。"
const BAD_ARG:="這個動作不需要額外內容。"
const NOT_OPEN:="南寮風箏日還沒開放，或今年已經結束了。"
const FINISHED:="今年的風箏已經完成了。"
const NO_PATTERN:="先選一個風箏圖樣。"
const NOT_STEADY:="風還不穩，等風穩了再放。"
const NOT_STORMY:="外面天氣不錯，到放飛場去放吧。"
const FULL:="紀錄已收滿。"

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
	var phase:="closed"
	if day<INVITE_DAY:
		phase="upcoming"
	elif day==INVITE_DAY:
		phase="invite"
	elif day==OPEN_DAY:
		if minute<float(OPEN_MINUTE):phase="invite"
		elif minute<float(CLOSE_MINUTE):phase="open"
	elif day>=REPLAY_FIRST and day<=REPLAY_LAST:
		phase="replay"
	return {"phase":phase,"year":_year_of(now)}

static func _strong(weather:Variant) -> bool:
	return weather is String and weather in STRONG_WEATHER

static func wind_at(now:float,weather:String) -> String:
	if _strong(weather):return "gust"
	var c:=int(fposmod(floorf(Weather.safe_time(now)),float(WIND_CYCLE)))
	var first:=STEADY_FIRST
	var last:=STEADY_LAST
	if str(calendar(now).phase)=="replay":
		first=REPLAY_STEADY_FIRST
		last=REPLAY_STEADY_LAST
	if c<first:return "lull"
	if c<=last:return "steady"
	return "gust"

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
	if not d.history is Array or d.history.size()>MAX_HISTORY:return null
	var rows:Array=[]
	var last:=0
	for row in d.history:
		if not row is Dictionary or row.size()!=3:return null
		if not row.has("year") or not row.has("pattern") or not row.has("mode"):return null
		if not _whole(row.year) or float(row.year)<1.0 or float(row.year)>float(MAX_YEAR):return null
		var row_year:=int(row.year)
		if row_year<=last or row_year>year:return null
		if not row.pattern is String or row.pattern not in PATTERNS:return null
		if not row.mode is String or row.mode not in MODES:return null
		last=row_year
		rows.append({"year":row_year,"pattern":String(row.pattern),"mode":String(row.mode)})
	if last==year and rows[rows.size()-1].pattern!=d.pattern:return null
	return {"year":year,"pattern":String(d.pattern),"history":rows}

static func valid(raw:Variant,now:float) -> bool:
	return _clean(raw,_year_of(now))!=null

static func history(raw:Variant) -> Array:
	var rec:Variant=_clean(raw,-1)
	if rec==null or rec.is_empty():return []
	return rec.history.duplicate(true)

## 本年狀態：{pattern, launched}。pattern 空字串＝本年尚未選。
static func _status(rec:Dictionary,year:int) -> Dictionary:
	if rec.is_empty():return {"pattern":"","launched":false}
	for row:Dictionary in rec.history:
		if int(row.year)==year:return {"pattern":str(row.pattern),"launched":true}
	if int(rec.year)==year:return {"pattern":str(rec.pattern),"launched":false}
	return {"pattern":"","launched":false}

static func _live(phase:String) -> bool:
	return phase=="open" or phase=="replay"

static func view(raw:Variant,now:float,weather:String) -> Dictionary:
	var cal:=calendar(now)
	var year:int=cal.year
	var cleaned:Variant=_clean(raw,year)
	var good:bool=cleaned!=null
	var rec:Dictionary=cleaned if good else {}
	var st:=_status(rec,year)
	var wind:=wind_at(now,weather)
	var open:bool=good and _live(str(cal.phase)) and not st.launched
	var chosen:bool=not str(st.pattern).is_empty()
	return {"phase":cal.phase,"year":year,"pattern":st.pattern,"wind":wind,
		"indoor":open and chosen and _strong(weather),
		"launched":st.launched,
		"can_choose":open,
		"can_launch":open and chosen and wind=="steady",
		"history":history(rec)}

static func _result(ok:bool,message:String,state:Dictionary) -> Dictionary:
	return {"ok":ok,"message":message,"state":state}

static func apply(raw:Dictionary,verb:String,arg:String,now:float,weather:String) -> Dictionary:
	var kept:Dictionary=raw.duplicate(true)
	var cal:=calendar(now)
	var year:int=cal.year
	var cleaned:Variant=_clean(raw,year)
	if cleaned==null:return _result(false,BAD_RECORD,kept)
	if verb not in VERBS:return _result(false,BAD_VERB,kept)
	var rec:Dictionary=cleaned
	if not _live(str(cal.phase)):return _result(false,NOT_OPEN,kept)
	var st:=_status(rec,year)
	if st.launched:return _result(false,FINISHED,kept)
	var rows:Array=rec.history if not rec.is_empty() else []
	if verb=="choose":
		if arg not in PATTERNS:return _result(false,BAD_PATTERN,kept)
		var chosen:={"year":year,"pattern":arg,"history":rows.duplicate(true)}
		return _result(true,"風箏選了「%s」。放飛前還可以改。"%PATTERN_NAMES[arg],chosen)
	if not arg.is_empty():return _result(false,BAD_ARG,kept)
	if str(st.pattern).is_empty():return _result(false,NO_PATTERN,kept)
	var mode:="field"
	if verb=="launch":
		if wind_at(now,weather)!="steady":return _result(false,NOT_STEADY,kept)
	else:
		if not _strong(weather):return _result(false,NOT_STORMY,kept)
		mode="indoor"
	if rows.size()>=MAX_HISTORY:return _result(false,FULL,kept)
	var out_rows:Array=rows.duplicate(true)
	out_rows.append({"year":year,"pattern":str(st.pattern),"mode":mode})
	var done:={"year":year,"pattern":str(st.pattern),"history":out_rows}
	var name:String=PATTERN_NAMES[st.pattern]
	var message:="「%s」風箏乘著穩定的風飛上海邊的天空。"%name
	if mode=="indoor":message="外面風雨大，你在工藝桌前畫好了「%s」風箏，今年的風箏日完成了。"%name
	return _result(true,message,done)
