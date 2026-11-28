extends RefCounted
## 原創「望安・風鈴漂流郵局」（第 19 章，夏季，單人／雙人皆可）的純規則模組。內容原創。
## 純函式：不做 IO、不用隨機、不讀系統時鐘、不載入 World；只用 Weather 的曆法
## （每季 14 天，一年 56 天；夏 1 日 = 年內日 doy 14）。時間單位為遊戲內分鐘（1 天 = 1440）。
##
## 曆法（0 起算 doy）：
##   upcoming：年初到夏 10 日；invite：INVITE_DAY（夏 11 日 = doy 24）全天，以及節日當天 09:00 前；
##   open：節日（夏 12 日 = doy 25）09:00–22:00；之後 closed 到年底。
##   寄信只在 09:00–18:00（DEPART_MINUTE 前）；18:00–22:00 為「看漂流燈」（watching）。
##   MAIL_DAY（夏 13 日 = doy 26）08:00 起信才送到；信箱之後任何日期都能打開。
##
## 動作（verb）：
##   send，arg 為 "phrase:stamp:target"（只能是預設 id，無自由文字）：
##     target 是 "resident"（本年值班居民，單人也能玩）或「世界已解析並驗證過的私有遠端玩家代號」
##     （split 只切前兩個冒號，第三段整段當代號）。本模組只檢查代號形狀、不等於寄件人、不等於 "resident"；
##     「朋友確實在同一活動現場附近」與「代號確實是已解析的遠端玩家」由世界（伺服器）獨立驗證後才能呼叫。
##     每位玩家每個遊戲年只能寄一封。
##   claim（arg 必須為空）：收件人或寄件人，曾收到信或拿到寄件回執，即可領終身一枚 REWARD。
##     只記在紀錄裡（claims），不使用背包物品格式；重複領取失敗。
##
## 紀錄（private raw，只在伺服器；含身分，絕不出現在 view）：fresh() 為 {}（合法）；非空時恰有兩個鍵
##   {"posts": Array, "claims": Dictionary}
##   posts：依年份非遞減排序，每筆恰有 {"year":int>=1, "sender":token, "target":"resident" 或 token,
##          "phrase":PHRASES 鍵, "stamp":STAMPS 鍵}；同一 (sender, year) 唯一；target != sender；
##          最多 MAX_POSTS 筆，依寄件年份排序。
##   claims：{token: 領取年份 int>=1}，終身保留，最多 MAX_CLAIMS 人。
##   JSON 重載會把整數變浮點，讀取一律以整數值判斷；apply 寫出時一律正規化為 int。
##
## apply(raw, actor, verb, now, arg) 回傳 {ok, message, state, reward}：
##   不就地修改 raw；成功時 state 是新的完整紀錄（呼叫端以它取代原紀錄），失敗時 state 是原紀錄的副本
##   （raw 非字典時為 {}），呼叫端不應存回。reward 只有 claim 成功時為 REWARD（字串 id），其餘為 ""。
##
## 規劃決定（planner decisions）：
##   - 寄給居民：隔天 MAIL_DAY 08:00 起，寄件人信箱出現居民（host_of(年)）的預設回信；未到前沒有列。
##   - 寄給朋友：寄件人「立刻」拿到寄件回執（可領郵票）；朋友的來信 MAIL_DAY 08:00 後才出現，
##     收件人不必在線、不必在同一天，之後任何日期上線都看得到；回執與來信都不含任何代號。
##   - 信的內容只有：年份、預設短句、郵票 id、固定友善標籤。
##   - 郵票是終身一枚（claims）；跨年保留已寄信件與領取紀錄。
##   - 玩家代號 "resident" 為保留字，不能當寄件人。

const Weather := preload("res://scripts/weather.gd")

const REGION := "home"
const KEY := "wangan_drift_post"
const ACTION := "wangan_drift_post"
const VIEW_KEY := "own_wangan_drift_post"
const TITLE := "望安・風鈴漂流郵局"
const REWARD := "wangan_harbor_stamp"
const REWARD_NAME := "風鈴港口郵票"
const VERBS := ["send", "claim"]
const RESIDENT := "resident"

const YEAR_DAYS := 56
const DAY_MINUTES := 1440
const INVITE_DAY := 24
const OPEN_FIRST := 25
const OPEN_LAST := 25
const OPEN_MINUTE := 540
const DEPART_MINUTE := 1080
const CLOSE_MINUTE := 1320
const MAIL_DAY := 26
const MAIL_MINUTE := 480

## 預設短句（id → 文字）。
const PHRASES := {
	"calm": "今晚海面很平，願你一路平安。",
	"bell": "風鈴一響，我就想起你。",
	"tide": "等潮水回來，我們再見。",
}
const STAMPS := {"shell": "貝殼郵戳", "wave": "海浪郵戳"}
## 居民回信（依寄出的短句）。
const REPLIES := {
	"calm": "收到你的瓶中信，港口的燈替你亮著。",
	"bell": "你的風鈴聲漂到了碼頭，我掛在窗邊聽。",
	"tide": "潮水退了又漲，我替你把郵票蓋好了。",
}
## 每年輪值的居民（逐年往後輪）。
const HOSTS := ["阿潮伯", "郵務士小汐", "雜貨店阿桂", "燈塔管理員阿燦"]
const HOST_STORIES := [
	"以前跟貨船去過海外，回來最先認出的，是渡口那盞黃燈。",
	"在外地當學徒時，家裡寄來的信總有一點海鹽味。我每封都留著。",
	"我從外港帶回一本空簿子，想把旅途中忘了寄的問候慢慢補上。",
	"在外地的碼頭等船時，常想起望安的風。現在輪我把燈留到最後。",
]

const LABEL_RETURN := "的回信"
const LABEL_RECEIPT := "寄出回執：漂流信已交給朋友"
const LABEL_INCOMING := "朋友寄來的漂流信"

const MAX_WHOLE := 1.0e12
const MAX_ACTOR_LEN := 128
const MAX_POSTS := 4096
const MAX_CLAIMS := 4096
const MAX_ROWS := 24
const RECORD_KEYS := ["posts", "claims"]
const POST_KEYS := ["year", "sender", "target", "phrase", "stamp"]
const VIEW_KEYS := ["phase", "year", "watching", "can_send", "can_claim", "claimed", "sent", "pending", "mail", "host", "title", "phrases", "stamps"]

static func fresh() -> Dictionary:
	return {}

## 本年值班居民的名字（不含任何原始鍵）。
static func host_of(year: int) -> String:
	return String(HOSTS[(maxi(year, 1) - 1) % HOSTS.size()])

static func story_of(year:int) -> String:
	return HOST_STORIES[(maxi(year,1)-1)%HOST_STORIES.size()]

static func _minute(now: float) -> float:
	return fposmod(Weather.safe_time(now), float(DAY_MINUTES))

static func calendar(now: float) -> Dictionary:
	var d: float = Weather.day_index(now)
	var year: int = int(floor(d / float(YEAR_DAYS))) + 1
	var doy: int = int(fposmod(d, float(YEAR_DAYS)))
	var minute: float = _minute(now)
	var phase: String = "upcoming"
	if doy < OPEN_FIRST:
		if doy == INVITE_DAY:
			phase = "invite"
	elif doy == OPEN_FIRST and minute < float(OPEN_MINUTE):
		phase = "invite"
	elif doy <= OPEN_LAST:
		phase = "closed" if (doy == OPEN_LAST and minute >= float(CLOSE_MINUTE)) else "open"
	else:
		phase = "closed"
	return {"phase": phase, "year": year}

## 傍晚 18:00–22:00 看漂流燈。
static func watching(now: float) -> bool:
	var m: float = _minute(now)
	return String(calendar(now)["phase"]) == "open" and m >= float(DEPART_MINUTE) and m < float(CLOSE_MINUTE)

static func _send_window(now: float) -> bool:
	return String(calendar(now)["phase"]) == "open" and _minute(now) < float(DEPART_MINUTE)

## 該年信件送到的絕對時間（MAIL_DAY 的 MAIL_MINUTE）。
static func delivery_time(year: int) -> float:
	return float((maxi(year, 1) - 1) * YEAR_DAYS + MAIL_DAY) * float(DAY_MINUTES) + float(MAIL_MINUTE)

static func _delivered(year: int, now: float) -> bool:
	return Weather.safe_time(now) >= delivery_time(year)

static func public_view(now: float) -> Dictionary:
	var cal: Dictionary = calendar(now)
	return {"phase": String(cal["phase"]), "year": int(cal["year"]), "watching": watching(now),
		"host": host_of(int(cal["year"])), "title": TITLE}

# ---------- 驗證 ----------

static func _whole(v: Variant) -> bool:
	if v is int:
		return absf(float(v)) <= MAX_WHOLE
	if v is float:
		var f: float = v
		return is_finite(f) and f == floorf(f) and absf(f) <= MAX_WHOLE
	return false

static func _actor_ok(v: Variant) -> bool:
	if not (v is String):
		return false
	var s: String = v
	if s == "" or s == RESIDENT or s.length() > MAX_ACTOR_LEN or s != s.strip_edges():
		return false
	for i in s.length():
		var c: int = s.unicode_at(i)
		if c < 32 or c == 127:
			return false
	return true

static func _valid_post(v: Variant) -> bool:
	if not (v is Dictionary):
		return false
	var p: Dictionary = v
	if p.size() != POST_KEYS.size():
		return false
	for k in POST_KEYS:
		if not p.has(k):
			return false
	if not _whole(p["year"]) or int(p["year"]) < 1:
		return false
	if not _actor_ok(p["sender"]):
		return false
	var t: Variant = p["target"]
	if not (t is String) or not (String(t) == RESIDENT or _actor_ok(t)) or String(t) == String(p["sender"]):
		return false
	if not (p["phrase"] is String) or not PHRASES.has(String(p["phrase"])):
		return false
	if not (p["stamp"] is String) or not STAMPS.has(String(p["stamp"])):
		return false
	return true

## now 省略時只檢查結構；給定時也拒絕比現在還新的年份。
static func valid(raw: Variant, now: Variant = null) -> bool:
	if not (raw is Dictionary):
		return false
	var d: Dictionary = raw
	if d.is_empty():
		return true
	if d.size() != RECORD_KEYS.size():
		return false
	for k in RECORD_KEYS:
		if not d.has(k):
			return false
	if not (d["posts"] is Array) or not (d["claims"] is Dictionary):
		return false
	var posts: Array = d["posts"]
	var claims: Dictionary = d["claims"]
	if posts.size() > MAX_POSTS or claims.size() > MAX_CLAIMS:
		return false
	var cur: int = -1
	if now != null:
		if not (now is float or now is int):
			return false
		cur = int(calendar(float(now))["year"])
	var seen: Dictionary = {}
	var last: int = 0
	for p in posts:
		if not _valid_post(p):
			return false
		var y: int = int((p as Dictionary)["year"])
		if y < last or (cur >= 0 and y > cur):
			return false
		last = y
		var key: String = "%d|%s" % [y, String((p as Dictionary)["sender"])]
		if seen.has(key):
			return false
		seen[key] = true
	for id in claims:
		if not _actor_ok(id) or not _whole(claims[id]) or int(claims[id]) < 1:
			return false
		if cur >= 0 and int(claims[id]) > cur:
			return false
	return true

# ---------- 內部 ----------

static func _fail(msg: String, state: Variant) -> Dictionary:
	var keep: Dictionary = {}
	if state is Dictionary:
		keep = (state as Dictionary).duplicate(true)
	return {"ok": false, "message": msg, "state": keep, "reward": ""}

static func _gate(phase: String, now: float) -> String:
	if phase == "upcoming":
		return "漂流郵局還沒開，夏 11 日傍晚居民會來提醒。"
	if phase == "invite":
		return "漂流郵局明天（夏 12 日）早上九點開張。"
	if phase == "open" and _minute(now) >= float(DEPART_MINUTE):
		return "寄信窗口傍晚六點已經關了，來看漂流燈吧。"
	return "郵局已經收攤了，明年夏 12 日再來。"

## 正規化的完整工作副本（年份一律 int）。
static func _work(raw: Dictionary) -> Dictionary:
	var posts: Array = []
	var claims: Dictionary = {}
	if not raw.is_empty():
		for p in (raw["posts"] as Array):
			var pd: Dictionary = p
			posts.append({"year": int(pd["year"]), "sender": String(pd["sender"]), "target": String(pd["target"]),
				"phrase": String(pd["phrase"]), "stamp": String(pd["stamp"])})
		for id in (raw["claims"] as Dictionary):
			claims[String(id)] = int(raw["claims"][id])
	return {"posts": posts, "claims": claims}

static func _row(year: int, message: String, stamp: String, label: String) -> Dictionary:
	return {"year": year, "message": message, "stamp": stamp, "label": label}

## 本人信箱的列（新年份在前）；只含年份、預設句、郵票 id、固定標籤，不含任何代號。
static func _rows(work: Dictionary, actor: String, now: float) -> Array:
	var out: Array = []
	var posts: Array = work["posts"]
	for i in range(posts.size() - 1, -1, -1):
		var p: Dictionary = posts[i]
		var year: int = int(p["year"])
		var phrase: String = String(p["phrase"])
		var stamp: String = String(p["stamp"])
		var delivered: bool = _delivered(year, now)
		if String(p["sender"]) == actor:
			if String(p["target"]) == RESIDENT:
				if delivered:
					out.append(_row(year, String(REPLIES[phrase])+"\n"+story_of(year), stamp, host_of(year) + LABEL_RETURN))
			elif delivered:
				out.append(_row(year, String(PHRASES[phrase]), stamp, LABEL_RECEIPT))
		elif String(p["target"]) == actor and delivered:
			out.append(_row(year, String(PHRASES[phrase]), stamp, LABEL_INCOMING))
		if out.size() >= MAX_ROWS:
			break
	return out

static func _sent_in(work: Dictionary, actor: String, year: int) -> Dictionary:
	for p in (work["posts"] as Array):
		if String((p as Dictionary)["sender"]) == actor and int((p as Dictionary)["year"]) == year:
			return p
	return {}

static func _send(work: Dictionary, actor: String, year: int, arg: String) -> Dictionary:
	var parts: PackedStringArray = arg.split(":", true, 2)
	if parts.size() != 3 or parts[0] == "" or parts[1] == "" or parts[2] == "":
		return {"error": "請選一句話、一款郵票和收信人，例如 calm:shell:resident。"}
	var phrase: String = parts[0]
	var stamp: String = parts[1]
	var target: String = parts[2]
	if not PHRASES.has(phrase):
		return {"error": "沒有這句預設短句。"}
	if not STAMPS.has(stamp):
		return {"error": "沒有這款郵票。"}
	if target != RESIDENT:
		if not _actor_ok(target):
			return {"error": "收信人不正確。"}
		if target == actor:
			return {"error": "不能把漂流信寄給自己。"}
	if not _sent_in(work, actor, year).is_empty():
		return {"error": "今年已經寄過漂流信了，明年夏天再來。"}
	var posts: Array = work["posts"]
	if posts.size()>=MAX_POSTS:return {"error":"這座島的郵局紀錄已滿。"}
	posts.append({"year": year, "sender": actor, "target": target, "phrase": phrase, "stamp": stamp})
	if target == RESIDENT:
		return {"message": "漂流信交給%s了，明天早上八點到信箱看回信。" % host_of(year)}
	return {"message": "郵局收下這封信了。明早八點朋友會收到信，你也能到信箱收回執。"}

static func apply(raw: Variant, actor: String, verb: String, now: float, arg: String = "") -> Dictionary:
	if not valid(raw):
		return _fail("漂流郵局紀錄損壞，暫時無法使用。", raw)
	var rec: Dictionary = raw
	if not _actor_ok(actor):
		return _fail("身分不正確。", rec)
	if not (verb in VERBS):
		return _fail("沒有這個動作。", rec)
	var cal: Dictionary = calendar(now)
	var year: int = int(cal["year"])
	if not valid(rec, now):
		return _fail("漂流郵局紀錄的年份比現在還新，無法使用。", rec)
	var work: Dictionary = _work(rec)
	var msg: String = ""
	var reward: String = ""
	if verb == "send":
		if not _send_window(now):
			return _fail(_gate(String(cal["phase"]), now), rec)
		var r: Dictionary = _send(work, actor, year, arg)
		if r.has("error"):
			return _fail(String(r["error"]), rec)
		msg = String(r["message"])
	else:
		if arg != "":
			return _fail("領郵票不需要參數。", rec)
		var claims: Dictionary = work["claims"]
		if claims.has(actor):
			return _fail("風鈴港口郵票已經領過了，一人只有一枚。", rec)
		if _rows(work, actor, now).is_empty():
			return _fail("信箱還是空的：寄出漂流信、或收到信之後才能領郵票。", rec)
		if claims.size() >= MAX_CLAIMS:
			return _fail("郵票櫃已經滿了，請稍後再來。", rec)
		claims[actor] = year
		msg = "領到一枚「%s」，收進郵票冊了。" % REWARD_NAME
		reward = REWARD
	if not valid(work, now):
		return _fail("漂流郵局已經滿了，請稍後再來。", rec)
	return {"ok": true, "message": msg, "state": work, "reward": reward}

# ---------- 檢視（只含本人資料，不含任何代號） ----------

static func view(raw: Variant, actor: String, now: float) -> Dictionary:
	var out: Dictionary = public_view(now)
	out["can_send"] = false
	out["can_claim"] = false
	out["claimed"] = false
	out["sent"] = false
	out["pending"] = false
	out["mail"] = []
	out["phrases"] = PHRASES.keys()
	out["stamps"] = STAMPS.keys()
	if not valid(raw, now) or not _actor_ok(actor):
		return out
	var rec: Dictionary = raw
	var year: int = int(out["year"])
	var work:Dictionary=rec if not rec.is_empty() else {"posts":[],"claims":{}}
	var mine: Dictionary = _sent_in(work, actor, year)
	var rows: Array = _rows(work, actor, now)
	var claimed: bool = (work["claims"] as Dictionary).has(actor)
	out["sent"] = not mine.is_empty()
	out["can_send"] = mine.is_empty() and _send_window(now)
	out["pending"] = not mine.is_empty() and not _delivered(year, now)
	out["claimed"] = claimed
	out["can_claim"] = not claimed and not rows.is_empty()
	out["mail"] = rows
	return out
