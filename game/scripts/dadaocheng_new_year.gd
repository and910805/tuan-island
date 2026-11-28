extends RefCounted
## Chapter 19 #s19-dadaocheng 大稻埕年貨籃：純主機規則（無節點、無檔案、無亂數、無時鐘）。
## 只看世界時間（Weather 曆法），不 preload World。World / Session / UI 之後再接；
## 本檔只提供下面的常數與靜態函式。失敗時 record 完全不變（先在副本上做完，成功才寫回）。
##
## ── 年與日 ─────────────────────────────────────────────────────────────
##   一年 = Weather.DAYS_PER_SEASON * Weather.SEASONS.size() = 56 天；year = 世界日 / 56，
##   day-of-year（0 起算）= 世界日 % 56，winter 第 1 天 = 42。時間內分鐘 = time % 1440。
##   INVITE_DAY=51（冬10）：只邀請，還不能開籃。
##   OPEN_FIRST..OPEN_LAST = 52..54（冬11–13）：每天 OPEN_MINUTE(1020)..CLOSE_MINUTE(1320) 開放。
##   REPLAY_DAY=55（冬14）：補辦，整天都能做。
##   calendar(time) -> {"phase","year"}，phase：
##     "idle" 平日 / "invite" 邀請日 / "waiting" 開放日但不在營業時間 / "open" 營業中 / "replay" 補辦日。
##   只有 "open"、"replay" 能 select / stock / donate / pack / deliver；claim 不受時段限制。
##
## ── 一年一個共用籃子（簡單版）──────────────────────────────────────────────
##   開放日與補辦日共用同一個年度籃子；同時只有一個進行中的籃子，不能被別人取代。
##   任何玩家（含後來才加入、不是原成員的人）都可以接手：
##     * 還沒有籃子 → 任何人可 select。
##     * 籃子進行中 → select 一律拒絕（不替換）。
##     * 籃子已送出 → 還沒領到「earned」的人可以 select 開新籃子（重置籃子本身，
##       earned / claimed 保留），已經是貢獻者的人不能再開。
##   每年每人最多一份獎勵：貢獻者（select / stock / donate / pack / deliver 任一動作成功）
##   在籃子送出時進入 earned；claim 一次，之後拒絕。籃子重置不會讓人領兩次。
##   跨年：新的一年第一次成功 select 會換成新年度紀錄；舊年度沒領的請在那之前 claim。
##
## ── 站點（格子；UI/World 負責距離與站位，apply 本身不看位置）────────────────
##   board 選籃子（select）、stock 免費取食材 / 捐自己的食材（stock、donate）、
##   pack 裝籃（pack）、deliver 送出與領獎（deliver、claim）。
##
## ── 食材 ─────────────────────────────────────────────────────────────
##   三種既有物品 wheat / strawberry_jam / tea_deep；每個食譜共 2 份（兩種不同食材）。
##   stock:item  攤位免費提供，不扣背包。donate:item 扣自己的背包，成功時回傳 consume=item。
##   同一食材只收一份；已經有了就拒絕（donate 不會扣東西）。
##
## ── 紀錄 record（存檔用，Dictionary；fresh() 給初始值，valid() 檢查）─────────
##   {"year":int(-1=尚未開過),"recipe":String("" 或 RECIPES 鍵),"selector":String,
##    "ingredients":Array[String]（已放入籃子的食材 id）,"packed":bool,"delivered":bool,
##    "contributors":{token:true}（目前這個籃子的貢獻者）,
##    "earned":{token:true}（今年已有資格領獎，只增不減）,"claimed":{token:true}（已領）}
##
## ── apply(record, actor, verb, time, arg="") -> Dictionary ────────────────
##   {"ok":bool,"message":String} 另加：donate 成功 "consume":item；claim 成功 "reward":true
##   （獎勵內容由 World 決定並發給 actor；本檔只保證每人每年最多一次 reward=true）。
##   verb / arg：select / recipe id；stock / item id；donate / item id；pack、deliver、claim / 空。
##
## ── view(record, actor, time) -> Dictionary（給 UI；VIEW_KEY 就放這份）─────
##   "phase" String        calendar phase
##   "year" int            目前年度
##   "status" String       "empty" 沒籃子 / "gathering" 備料中 / "packed" 已裝好 / "delivered" 已送出
##   "ongoing" bool        有籃子且還沒送出
##   "can_select" bool     此刻 actor 可以 select（開放時段，且沒有進行中的籃子，也不是已完成的貢獻者）
##   "can_stock" bool      可以 stock / donate（開放時段、備料中、還有缺的食材）
##   "can_pack" bool / "can_deliver" bool
##   "recipe" String       目前食譜 id，沒有時 ""
##   "recipe_name" String
##   "ingredients" Array   已放入的食材 id
##   "missing" Array       還缺的食材 id
##   "packed" bool / "delivered" bool
##   "recipient" String    收禮居民 id（xiaoli / milu / aru），選了食譜才有，否則 ""（公開）
##   "contributor" bool    actor 是目前籃子的貢獻者
##   "can_claim" bool / "claimed" bool（actor 本人）
##   選單用 RECIPES / RECIPE_ORDER：RECIPES[id]={"name","items":Array,"recipient"}；
##   TASTE[id] 是免費的口味提示（可選讀，不影響規則）。ITEM_NAMES[item] 是物品名。
##
## ── greeting(record, actor, time, resident) -> String ────────────────────
##   春 1–3 天（day-of-year 0..2），去年的籃子已送出，且 resident 是去年的收禮居民 → 回謝語
##   （公開一句；actor 本人有份時多一句）。其他情況回 ""。

const WEATHER=preload("res://scripts/weather.gd")

const KEY:="dadaocheng_new_year"
const ACTION:="dadaocheng_new_year"
const VIEW_KEY:="dadaocheng_new_year_view"
const INVITE_DAY:=51
const OPEN_FIRST:=52
const OPEN_LAST:=54
const REPLAY_DAY:=55
const OPEN_MINUTE:=1020
const CLOSE_MINUTE:=1320
const SITE_CELLS:={"board":Vector2i(30,26),"stock":Vector2i(31,23),"pack":Vector2i(34,27),"deliver":Vector2i(37,23)}
const VERBS:=["select","stock","donate","pack","deliver","claim"]
const MAX_YEAR:=100000

const ITEM_NAMES:={"wheat":"小麥","strawberry_jam":"草莓果醬","tea_deep":"深焙茶"}
const RECIPE_ORDER:=["jam_bread","tea_bread","tea_jam"]
const RECIPES:={
	"jam_bread":{"name":"果醬麵包籃","items":["wheat","strawberry_jam"],"recipient":"xiaoli"},
	"tea_bread":{"name":"茶香麵包籃","items":["wheat","tea_deep"],"recipient":"milu"},
	"tea_jam":{"name":"茶與果醬籃","items":["strawberry_jam","tea_deep"],"recipient":"aru"},
}
const TASTE:={
	"jam_bread":"酸甜的果醬配上鬆軟的麥香，小孩子最愛。",
	"tea_bread":"深焙茶的炭香壓住麥子的甜，適合配熱茶慢慢吃。",
	"tea_jam":"果醬的酸甜加一撮深焙茶，是大人的年節點心。",
}
const THANKS:={
	"xiaoli":"你們送的果醬籃我收到了。今天我打開一罐，正好配烤麵包。",
	"milu":"去年那籃茶和小麥，讓我想起以前在船上煮熱茶的日子。謝謝你們。",
	"aru":"那籃茶和果醬，我特地留到第一天開工才打開。謝謝你們。",
}
const THANKS_OWN:="（那一籃裡也有你的一份心意。）"

const RECORD_KEYS:=["claimed","contributors","delivered","delivered_to","earned","ingredients","packed","recipe","selector","year"]

const BAD_VERB:="請重新操作年貨籃。"
const BAD_ACTOR:="請重新加入世界再處理年貨籃。"
const BAD_RECORD:="年貨籃的紀錄有問題，請重新載入。"
const NOT_OPEN:="年貨市集只在冬 11–13 天傍晚 17:00–22:00 與冬 14 補辦日開放。"
const NEED_RECIPE:="請先到告示板選一種年貨籃。"
const BAD_RECIPE:="請從三種年貨籃裡選一種。"
const ONGOING:="已經有一籃正在準備，大家一起完成它吧。"
const DONE_ALREADY:="你已經幫忙送過年貨籃了，把機會留給還沒幫忙的人。"
const BASKET_SENT:="這一籃已經送出了。還沒幫過忙的人可以到告示板開新的一籃。"
const BAD_ITEM:="這個籃子不需要這樣東西。"
const HAVE_ITEM:="籃子裡已經有%s了。"
const NOT_PACKABLE:="還缺%s，湊齊兩樣才能裝籃。"
const ALREADY_PACKED:="籃子已經裝好了，送出去吧。"
const NOT_PACKED:="籃子還沒裝好。"
const BAD_ARG:="這個動作不需要多餘的選項。"
const NOT_DELIVERED:="年貨籃還沒送出，送出後有份的人才能領。"
const NOT_EARNED:="你還沒有幫這份年貨籃出力。"
const CLAIMED:="你今年已經領過了。"
const FUTURE:="年貨籃的年度比現在還新，請重新載入。"

# ------------------------------------------------------------------ calendar --

static func _clock(time:Variant) -> Dictionary:
	var t:=WEATHER.safe_time(time)
	var day:=int(WEATHER.day_index(t))
	var year_days:=WEATHER.DAYS_PER_SEASON*WEATHER.SEASONS.size()
	return {"year":floori(float(day)/float(year_days)),"day":day%year_days,"minute":int(fmod(t,WEATHER.DAY_SECONDS))}

static func _phase(day:int,minute:int) -> String:
	if day==INVITE_DAY:return "invite"
	if day>=OPEN_FIRST and day<=OPEN_LAST:
		return "open" if minute>=OPEN_MINUTE and minute<CLOSE_MINUTE else "waiting"
	if day==REPLAY_DAY:return "replay"
	return "idle"

static func calendar(time:Variant) -> Dictionary:
	var c:=_clock(time)
	return {"phase":_phase(int(c.day),int(c.minute)),"year":int(c.year)}

static func _active(phase:String) -> bool:
	return phase=="open" or phase=="replay"

# ------------------------------------------------------------------ record --

static func fresh() -> Dictionary:
	return {"year":-1,"recipe":"","selector":"","ingredients":[],"packed":false,"delivered":false,
		"contributors":{},"earned":{},"claimed":{},"delivered_to":{}}

static func _whole(v:Variant,lo:float,hi:float) -> bool:
	return (v is int or v is float) and is_finite(float(v)) and float(v)>=lo and float(v)<=hi and floorf(float(v))==float(v)

static func _tokens(raw:Variant) -> bool:
	if not raw is Dictionary:return false
	for k in raw:
		if not k is String or (k as String).is_empty() or raw[k]!=true:return false
	return true

## Exact-shape check. JSON floats are accepted for year and normalised to int on success.
static func valid(raw:Variant) -> bool:
	if not raw is Dictionary or raw.size()!=RECORD_KEYS.size():return false
	for k:String in RECORD_KEYS:
		if not raw.has(k):return false
	if not _whole(raw["year"],-1,MAX_YEAR):return false
	if not raw["recipe"] is String or not raw["selector"] is String:return false
	if not raw["packed"] is bool or not raw["delivered"] is bool or not raw["ingredients"] is Array:return false
	if not _tokens(raw["contributors"]) or not _tokens(raw["earned"]) or not _tokens(raw["claimed"]):return false
	if not raw["delivered_to"] is Dictionary:return false
	for resident in raw["delivered_to"]:
		var contributors:Variant=raw["delivered_to"][resident]
		if not THANKS.has(resident) or not _tokens(contributors) or contributors.is_empty():return false
		for token in contributors:
			if not raw["earned"].has(token):return false
	for t in raw["claimed"]:
		if not raw["earned"].has(t):return false
	var recipe:String=raw["recipe"]
	if recipe.is_empty():
		if not (raw["selector"]=="" and raw["ingredients"].is_empty() and not raw["packed"] and not raw["delivered"]):return false
		if not (raw["contributors"].is_empty() and raw["earned"].is_empty() and raw["delivered_to"].is_empty()):return false
		return true
	if int(raw["year"])<0 or not RECIPES.has(recipe):return false
	if (raw["selector"] as String).is_empty() or not raw["contributors"].has(raw["selector"]):return false
	var items:Array=RECIPES[recipe]["items"]
	var seen:={}
	for item in raw["ingredients"]:
		if not item is String or item not in items or seen.has(item):return false
		seen[item]=true
	if raw["packed"] and seen.size()!=items.size():return false
	if raw["delivered"]:
		if not raw["packed"]:return false
		var helped:Dictionary=raw["delivered_to"].get(_recipient(raw),{})
		for t in raw["contributors"]:
			if not helped.has(t):return false
	return true

# ------------------------------------------------------------------ helpers --

static func _fail(message:String) -> Dictionary:
	return {"ok":false,"message":message}

static func _missing(work:Dictionary) -> Array:
	var out:=[]
	var recipe:String=work["recipe"]
	if not RECIPES.has(recipe):return out
	for item in RECIPES[recipe]["items"]:
		if item not in work["ingredients"]:out.append(item)
	return out

static func _item_name(item:String) -> String:
	return str(ITEM_NAMES.get(item,item))

static func _recipient(work:Dictionary) -> String:
	var recipe:String=work["recipe"]
	return str(RECIPES[recipe]["recipient"]) if RECIPES.has(recipe) else ""

static func _commit(record:Dictionary,work:Dictionary) -> void:
	record.clear()
	record.merge(work,true)

# ------------------------------------------------------------------ action --

static func apply(record:Dictionary,actor:String,verb:String,time:float,arg:String="") -> Dictionary:
	if verb not in VERBS:return _fail(BAD_VERB)
	if actor.is_empty():return _fail(BAD_ACTOR)
	var work:=record.duplicate(true)
	if not valid(work):return _fail(BAD_RECORD)
	work["year"]=int(work["year"])
	var c:=_clock(time)
	var cy:=int(c.year)
	var phase:=_phase(int(c.day),int(c.minute))
	if int(work["year"])>cy:return _fail(FUTURE)
	if verb=="claim":
		if not arg.is_empty():return _fail(BAD_ARG)
		var res:=_claim(work,actor)
		if res.ok:_commit(record,work)
		return res
	if not _active(phase):return _fail(NOT_OPEN)
	if int(work["year"])<cy:
		work=fresh()
		work["year"]=cy
	var result:Dictionary
	match verb:
		"select":result=_select(work,actor,arg)
		"stock":result=_add(work,actor,arg,false)
		"donate":result=_add(work,actor,arg,true)
		"pack":result=_pack(work,actor,arg)
		_:result=_deliver(work,actor,arg)
	if result.ok:_commit(record,work)
	return result

static func _select(work:Dictionary,actor:String,recipe:String) -> Dictionary:
	if not RECIPES.has(recipe):return _fail(BAD_RECIPE)
	if work["recipe"]!="":
		if not work["delivered"]:return _fail(ONGOING)
		if work["earned"].has(actor):return _fail(DONE_ALREADY)
	work["recipe"]=recipe
	work["selector"]=actor
	work["ingredients"]=[]
	work["packed"]=false
	work["delivered"]=false
	work["contributors"]={actor:true}
	return {"ok":true,"message":"選了「%s」，大家一起備料吧。"%str(RECIPES[recipe]["name"])}

## Common precondition of every post-select step.
static func _basket_problem(work:Dictionary) -> String:
	if work["recipe"]=="":return NEED_RECIPE
	if work["delivered"]:return BASKET_SENT
	return ""

static func _add(work:Dictionary,actor:String,item:String,own:bool) -> Dictionary:
	var block:=_basket_problem(work)
	if not block.is_empty():return _fail(block)
	if work["packed"]:return _fail(ALREADY_PACKED)
	if item not in RECIPES[work["recipe"]]["items"]:return _fail(BAD_ITEM)
	if item in work["ingredients"]:return _fail(HAVE_ITEM%_item_name(item))
	work["ingredients"].append(item)
	work["contributors"][actor]=true
	if own:
		return {"ok":true,"message":"捐出一份%s。"%_item_name(item),"consume":item}
	return {"ok":true,"message":"從攤位免費取來一份%s。"%_item_name(item)}

static func _pack(work:Dictionary,actor:String,arg:String) -> Dictionary:
	if not arg.is_empty():return _fail(BAD_ARG)
	var block:=_basket_problem(work)
	if not block.is_empty():return _fail(block)
	if work["packed"]:return _fail(ALREADY_PACKED)
	var missing:=_missing(work)
	if not missing.is_empty():
		var names:=PackedStringArray()
		for item in missing:names.append(_item_name(item))
		var joined:="、".join(names)
		return _fail(NOT_PACKABLE%joined)
	work["packed"]=true
	work["contributors"][actor]=true
	return {"ok":true,"message":"年貨籃裝好了，送到收禮的人手上吧。"}

static func _deliver(work:Dictionary,actor:String,arg:String) -> Dictionary:
	if not arg.is_empty():return _fail(BAD_ARG)
	var block:=_basket_problem(work)
	if not block.is_empty():return _fail(block)
	if not work["packed"]:return _fail(NOT_PACKED)
	work["contributors"][actor]=true
	work["delivered"]=true
	var recipient:=_recipient(work)
	var thanked:Dictionary=work["delivered_to"].get(recipient,{})
	thanked.merge(work["contributors"],true)
	work["delivered_to"][recipient]=thanked
	for token in work["contributors"]:work["earned"][token]=true
	return {"ok":true,"message":"年貨籃送出了！有幫忙的人都可以回來領一份心意。"}

static func _claim(work:Dictionary,actor:String) -> Dictionary:
	if not work["earned"].has(actor):
		return _fail(NOT_EARNED if work["delivered"] or not work["earned"].is_empty() else NOT_DELIVERED)
	if work["claimed"].has(actor):return _fail(CLAIMED)
	work["claimed"][actor]=true
	return {"ok":true,"message":"收下年貨籃的心意。","reward":true}

# ------------------------------------------------------------------ views --

static func view(record:Dictionary,actor:String,time:float) -> Dictionary:
	var c:=_clock(time)
	var cy:=int(c.year)
	var phase:=_phase(int(c.day),int(c.minute))
	var work:=record.duplicate(true)
	if not valid(work) or int(work["year"])>cy:work=fresh()
	if _active(phase) and int(work["year"])<cy:
		work=fresh()
		work["year"]=cy
	var active:=_active(phase) and not actor.is_empty()
	var recipe:String=work["recipe"]
	var missing:=_missing(work)
	var has_recipe:=recipe!=""
	var ongoing:bool=has_recipe and not work["delivered"]
	var earned:bool=work["earned"].has(actor)
	var status:="empty"
	if work["delivered"]:status="delivered"
	elif work["packed"]:status="packed"
	elif has_recipe:status="gathering"
	return {
		"phase":phase,"year":cy,"status":status,"ongoing":ongoing,
		"can_select":active and not ongoing and not earned,
		"can_stock":active and ongoing and not work["packed"] and not missing.is_empty(),
		"can_pack":active and ongoing and not work["packed"] and missing.is_empty(),
		"can_deliver":active and ongoing and work["packed"],
		"recipe":recipe,
		"recipe_name":str(RECIPES[recipe]["name"]) if has_recipe else "",
		"ingredients":work["ingredients"].duplicate(),"missing":missing,
		"packed":work["packed"],"delivered":work["delivered"],
		"recipient":_recipient(work),
		"contributor":work["contributors"].has(actor),
		"can_claim":earned and not work["claimed"].has(actor),
		"claimed":work["claimed"].has(actor),
	}

## Previous-year thank-you, Spring days 1–3 only (day-of-year 0..2).
static func greeting(record:Dictionary,actor:String,time:float,resident:String) -> String:
	var c:=_clock(time)
	if int(c.day)>2 or int(c.year)<1:return ""
	var work:=record.duplicate(true)
	if not valid(work) or int(work["year"])!=int(c.year)-1 or not work["delivered_to"].has(resident):return ""
	var line:String=THANKS[resident]
	if not actor.is_empty() and work["delivered_to"][resident].has(actor):line+=THANKS_OWN
	return line
