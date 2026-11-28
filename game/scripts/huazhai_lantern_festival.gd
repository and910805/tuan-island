extends RefCounted
## 計畫第 19 章「元宵・花宅燈路」的純規則模組。靈感來自望安花宅聚落的老屋巷弄
## 與澎湖米龜的民俗氛圍，內容與謎題皆為原創。純函式：不做 IO、不用隨機、
## 不讀系統時鐘，也不依賴其他腳本（僅用 Weather 的曆法）。
##
## 曆法：一年 56 天（四季各 14 天），春 9 日為籌備日、春 10 日為元宵日、
## 春 11 日起為補辦日（可重玩）。元宵日 18:00（含）至 23:00（不含）開放；
## 23:00 之後算「已結束」，但尚不能開始，直到春 11 日。
##
## 紀錄（由世界儲存）：fresh() 為空字典，舊存檔與未參與的世界不存任何東西。
## 首次加入成功後有五個鍵：year（屆別年）、members（本屆成員）、
## lit（本屆已點亮的燈，1..3，遞增排序）、claimed（已領首次參加獎勵者，跨屆保留）、
## done（本屆已完成收尾＝終曲者，done ⊆ members）。新一年加入時重置 members、lit、done，保留 claimed。
## 相容：第二批存檔只有前四個鍵（沒有 done）仍然有效、不必重建；此時本屆收尾以
## 「members ∩ claimed」推定（第一年完全準確；第二年以後，舊領獎者重新加入但還沒收尾的會被
## 當成已收尾——只影響會場/音樂/攤位顯示，仍可點燈與重播終曲）。下一次成功寫入就補上 done。
## 「已收尾」只看本屆 done，不拿一生的 claimed 頂替。
##
## apply 動作：join 加入、light 回答謎題點燈、finale 終曲（收尾；首次可領一次獎勵）。
## 任何失敗都先檢查完畢才寫入，失敗時紀錄原封不動。
## view 不含任何身分字串，也不含謎題答案。

const Weather := preload("res://scripts/weather.gd")

const YEAR_DAYS := Weather.DAYS_PER_SEASON * 4
const OPEN_START := 1080.0
const OPEN_END := 1380.0
const PREP_DAY := 8
const FEST_DAY := 9
const REPLAY_DAY := 10
const MAX_YEAR := 1.0e12
const ACTIONS := ["join", "light", "finale"]

## 世界整合契約（world.gd / session.gd 使用；本模組的規則函式不讀這些常數）。
## 動作 ACTION，extra："join" / "finale"（at＝BOARD）、"light:<stop>:<1-based answer>"（at＝STATION_CELLS[stop]）。
## 共用紀錄存在 state[KEY]（含身分，只在伺服器）；本人摘要以 data[VIEW_KEY]＝view() 送出。
## 終曲首次領獎時得到一份 KEEPSAKE（可擺放的裝飾）。
const ACTION := "huazhai_festival"
const KEY := "huazhai_festival"
const VIEW_KEY := "own_huazhai_festival"
const BOARD := Vector2i(40, 29)
const REACH := 3.2
const STATION_CELLS := {1: Vector2i(34, 27), 2: Vector2i(44, 35), 3: Vector2i(49, 32)}
const KEEPSAKE := "huazhai_keepsake_lantern"
const KEEPSAKE_NAME := "花宅小燈"

## 手作燈攤（世界整合契約）：extra "buy:<goods id>"（at＝STALL_CELL，REACH 內），只在
## venue_phase(...) == "open" 時營業（正場公開；補辦/散場後只對自己已加入且本屆還沒收尾的人）。
## 每件扣 STALL_OFFERS[id] 鈴幣、發一個同 id 的背包物品；餘額與背包上限都先檢查，原子完成。
## 商品是一般家園裝飾（不是活動獨占獎品、也不是成長道具）；KEEPSAKE 不賣，仍只作首次終曲獎勵。
## paper_tea_lamp 的建造配方本來是材料；用攤位買的燈擺放時消耗該燈，物件帶 STALL_FIELD=true，
## 拆除只退回那盞燈（不退材料）。flower_pot 的建造配方本來就是一個 flower_pot。
const STALL_CELL := Vector2i(39, 34)
const STALL_FIELD := "huazhai_stall"
const STALL_OFFERS := {"paper_tea_lamp": 180, "flower_pot": 45}
## 季節輪替（依屆別年，由 stall_offers(time) 決定）：奇數年賣花宅梅燈，偶數年賣花宅浪燈。
## 兩款都是永久、不擋路的口袋物品／家園裝飾（建造配方＝同 id 一個，同 KEEPSAKE），不是 STALL_FIELD 成品。
const PLUM_LANTERN := "huazhai_plum_lantern"
const PLUM_LANTERN_NAME := "花宅梅燈"
const WAVE_LANTERN := "huazhai_wave_lantern"
const WAVE_LANTERN_NAME := "花宅浪燈"
const SEASONAL_LANTERN_PRICE := 150
const ALL_STALL_OFFERS := {"paper_tea_lamp": STALL_OFFERS.paper_tea_lamp, "flower_pot": STALL_OFFERS.flower_pot,
	PLUM_LANTERN: SEASONAL_LANTERN_PRICE, WAVE_LANTERN: SEASONAL_LANTERN_PRICE}

static func stall_lantern(year: int) -> String:
	return PLUM_LANTERN if posmod(year, 2) == 1 else WAVE_LANTERN

## 此刻攤位實際販售的清單（基本兩項＋本屆輪替的一款）。非有限時間只回基本兩項。回傳新字典。
static func stall_offers(time: float) -> Dictionary:
	var out: Dictionary = STALL_OFFERS.duplicate()
	if is_nan(time) or is_inf(time):
		return out
	out[stall_lantern(int(calendar(time)["year"]))] = SEASONAL_LANTERN_PRICE
	return out

const STOPS := {
	1: {"title": "巷口石牆", "question": "花宅老屋用海邊撿來的什麼砌牆擋風？", "choices": ["咕咾石", "竹片", "鐵皮"], "answer": 1},
	2: {"title": "老井邊", "question": "元宵夜裡提在手上、照亮巷子的是什麼？", "choices": ["漁網", "燈籠", "雨傘"], "answer": 2},
	3: {"title": "廟埕前", "question": "元宵節大家一起吃、象徵團圓的是什麼？", "choices": ["粽子", "月餅", "湯圓"], "answer": 3},
}

static func fresh() -> Dictionary:
	return {}

static func calendar(time: float) -> Dictionary:
	var d: float = Weather.day_index(time)
	var t: float = Weather.safe_time(time)
	var sec: float = clampf(t - d * Weather.DAY_SECONDS, 0.0, Weather.DAY_SECONDS - 0.001)
	var year: int = int(floor(d / float(YEAR_DAYS))) + 1
	var doy: int = int(fposmod(d, float(YEAR_DAYS)))
	var phase: String = "upcoming"
	if doy < PREP_DAY:
		phase = "upcoming"
	elif doy == PREP_DAY or (doy == FEST_DAY and sec < OPEN_START):
		phase = "preparation"
	elif doy == FEST_DAY and sec < OPEN_END:
		phase = "open"
	else:
		phase = "after"
	var replay: bool = doy >= REPLAY_DAY
	return {"year": year, "phase": phase, "can_start": phase == "open" or replay, "replay": replay}

static func _whole(v: Variant) -> bool:
	if v is int:
		return true
	if v is float:
		var f: float = v
		return not is_nan(f) and not is_inf(f) and f == floorf(f) and absf(f) <= MAX_YEAR
	return false

static func _ids_ok(v: Variant, need_one: bool) -> bool:
	if not (v is Array):
		return false
	var arr: Array = v
	if need_one and arr.is_empty():
		return false
	var seen: Dictionary = {}
	for e: Variant in arr:
		if not (e is String):
			return false
		var s: String = e
		if s == "" or seen.has(s):
			return false
		seen[s] = true
	return true

static func _lit_ok(v: Variant) -> bool:
	if not (v is Array):
		return false
	var arr: Array = v
	var prev: int = 0
	for e: Variant in arr:
		if not _whole(e):
			return false
		var n: int = int(e)
		if n <= prev or n > 3:
			return false
		prev = n
	return true

static func valid(raw: Variant) -> bool:
	if not (raw is Dictionary):
		return false
	var rec: Dictionary = raw
	if rec.is_empty():
		return true
	var legacy: bool = rec.size() == 4
	if not legacy and not (rec.size() == 5 and rec.has("done")) and not (rec.size() == 6 and rec.has("done") and rec.has("finale_at")):
		return false
	for k: String in ["year", "members", "lit", "claimed"]:
		if not rec.has(k):
			return false
	var y: Variant = rec["year"]
	if not _whole(y) or int(y) < 1:
		return false
	if not (_ids_ok(rec["members"], true) and _lit_ok(rec["lit"]) and _ids_ok(rec["claimed"], false)):
		return false
	if legacy:
		return true
	if not _ids_ok(rec["done"], false):
		return false
	for who: Variant in rec["done"]:
		if not (who in (rec["members"] as Array)):
			return false
	if rec.has("finale_at"):
		if rec.done.is_empty() or not _stamp_ok(rec.finale_at):return false
		var start:=calendar(float(rec.finale_at))
		if start.phase!="open" or int(start.year)!=int(y):return false
	return true

## 本屆已收尾的人。舊四鍵紀錄以 members ∩ claimed 推定（見檔頭）。回傳新陣列。
static func _done(record: Dictionary) -> Array:
	if record.is_empty():
		return []
	if record.has("done"):
		return (record["done"] as Array).duplicate()
	var out: Array = []
	for who: Variant in record["members"]:
		if who in (record["claimed"] as Array):
			out.append(who)
	return out

## 成功寫入時補上 done（舊四鍵紀錄升級為五鍵）。
static func _materialize(record: Dictionary) -> void:
	if not record.is_empty() and not record.has("done"):
		record["done"] = _done(record)

## 會場狀態（音樂、會場美術、World 攤位權限共用）："" / "preparation" / "open"。
## snapshot 只需要：region_id（預設 "home"）、picnic、time（可省略，改用 view 的 calendar）、
## VIEW_KEY＝本人的 view()。春 9 日與春 10 日 18:00 前為 preparation（公開）；正場 18:00–23:00
## 為 open（公開）；其他時間只有「本人已加入本屆、而且本屆還沒收尾」才是 open（個人補辦會場），
## 已收尾的人回到 ""（仍可個別重播終曲，但不替他維持會場）。去年的成員資格不算。
static func venue_phase(snapshot: Dictionary) -> String:
	if str(snapshot.get("region_id", "home")) != "home" or snapshot.get("picnic", false) != true:
		return ""
	var raw_own: Variant = snapshot.get(VIEW_KEY, {})
	var own: Dictionary = raw_own if raw_own is Dictionary else {}
	var cal: Dictionary = {}
	var t: Variant = snapshot.get("time", null)
	if t is int or t is float:
		cal = calendar(float(t))
	elif own.get("calendar", null) is Dictionary:
		cal = own["calendar"]
	var phase: String = str(cal.get("phase", ""))
	if phase == "preparation" or phase == "open":
		return phase
	var year: Variant = own.get("year", 0)
	if own.get("joined", false) == true and own.get("finished", false) != true and _whole(year) and int(year) >= 1 and int(year) == int(cal.get("year", -1)):
		return "open"
	return ""

static func _stamp_ok(v: Variant) -> bool:
	if not (v is int or v is float):
		return false
	var f: float = float(v)
	return not is_nan(f) and not is_inf(f) and f >= 0.0 and f <= MAX_YEAR

## 可選的 finale_at（遊戲分鐘）：本屆「正場公開時段內」第一次終曲的權威時間，只在新鮮的
## 首次公開終曲寫入；舊四/五鍵存檔沒有它，也不會捏造過去的起點。新一屆加入時清除。
## 23:00 之後，只有 finale_at 落在本屆正場公開時段、且距今 [0, FINALE_LINGER) 分鐘內才維持公開終曲。
const FINALE_LINGER := 8.0

static func public_finale(record: Dictionary, time: float) -> bool:
	if not valid(record) or is_nan(time) or is_inf(time):
		return false
	var date:=calendar(time)
	if int(record.get("year",0))!=int(date.year) or _done(record).is_empty():
		return false
	if not record.has("finale_at"):
		return date.phase=="open"
	var elapsed:float=time-float(record.finale_at)
	return elapsed>=0.0 and (date.phase=="open" or elapsed<FINALE_LINGER)

static func _lit_sorted(record: Dictionary) -> Array[int]:
	var out: Array[int] = []
	if record.is_empty():
		return out
	for e: Variant in record["lit"]:
		out.append(int(e))
	out.sort()
	return out

static func view(record: Dictionary, identity: String, time: float) -> Dictionary:
	var cal: Dictionary = calendar(time)
	var ok: bool = valid(record)
	var year: int = 0
	var guests: int = 0
	var joined: bool = false
	var claimed: bool = false
	var finished: bool = false
	var lit: Array[int] = []
	if ok and not record.is_empty():
		year = int(record["year"])
		guests = (record["members"] as Array).size()
		lit = _lit_sorted(record)
		if identity != "":
			joined = identity in (record["members"] as Array)
			claimed = identity in (record["claimed"] as Array)
			finished = identity in _done(record)
	var can_join: bool = ok and identity != "" and bool(cal["can_start"]) and not (joined and year == int(cal["year"]))
	var riddles: Array = []
	for stop: int in [1, 2, 3]:
		var s: Dictionary = STOPS[stop]
		riddles.append({
			"stop": stop,
			"title": String(s["title"]),
			"question": String(s["question"]),
			"choices": (s["choices"] as Array).duplicate(),
			"lit": stop in lit,
		})
	return {
		"calendar": cal,
		"year": year,
		"current_edition": year > 0 and year == int(cal["year"]),
		"lit": lit,
		"guests": guests,
		"joined": joined,
		"claimed": claimed,
		"finished": finished,
		"can_join": can_join,
		"riddles": riddles,
	}

static func _fail(message: String) -> Dictionary:
	return {"ok": false, "message": message}

static func apply(record: Dictionary, identity: String, action: String, time: float, stop: int = -1, answer: int = -1) -> Dictionary:
	if not valid(record):
		return _fail("燈路紀錄有誤，請稍後再試。")
	if identity == "" or identity.strip_edges() == "" or identity != identity.strip_edges():
		return _fail("需要有效的身分才能參加。")
	if not (action in ACTIONS):
		return _fail("不認得這個動作。")
	match action:
		"join":
			return _join(record, identity, time, stop, answer)
		"light":
			return _light(record, identity, stop, answer)
		_:
			return _finale(record, identity, time, stop, answer)

static func _join(record: Dictionary, identity: String, time: float, stop: int, answer: int) -> Dictionary:
	if stop != -1 or answer != -1:
		return _fail("加入時不需要其他選項。")
	var cal: Dictionary = calendar(time)
	if not bool(cal["can_start"]):
		if cal.phase=="after":return _fail("今晚的燈路已散場。春 11 日起可到公告板補辦。")
		return _fail("燈路還沒開始，晚上再來吧。")
	var cal_year: int = int(cal["year"])
	if record.is_empty() or int(record["year"]) < cal_year:
		var old_claimed: Array = []
		if not record.is_empty():
			old_claimed = (record["claimed"] as Array).duplicate()
		record["year"] = cal_year
		record["members"] = [identity]
		record["lit"] = []
		record["claimed"] = old_claimed
		record["done"] = []
		record.erase("finale_at")
		return {"ok": true, "message": "你提著燈走進花宅巷子。"}
	if int(record["year"]) > cal_year:
		return _fail("這份燈路紀錄來自更晚的年份。")
	var members: Array = record["members"]
	if identity in members:
		return _fail("你已經在燈路上了。")
	_materialize(record)
	members.append(identity)
	return {"ok": true, "message": "你加入了今年的燈路。"}

static func _is_member(record: Dictionary, identity: String) -> bool:
	return not record.is_empty() and identity in (record["members"] as Array)

static func _light(record: Dictionary, identity: String, stop: int, answer: int) -> Dictionary:
	if not _is_member(record, identity):
		return _fail("先加入燈路才能點燈。")
	if stop < 1 or stop > 3 or answer < 1 or answer > 3:
		return _fail("請選擇一盞燈和一個答案。")
	if stop in _lit_sorted(record):
		return _fail("這盞燈已經亮著了。")
	if answer != int(STOPS[stop]["answer"]):
		return _fail("再想想看，答案就藏在巷子的景色裡。")
	var lit: Array[int] = _lit_sorted(record)
	lit.append(stop)
	lit.sort()
	var out: Array = []
	for n: int in lit:
		out.append(n)
	_materialize(record)
	record["lit"] = out
	return {"ok": true, "message": "答對了，燈亮起來了。"}

static func _finale(record: Dictionary, identity: String, time: float, stop: int, answer: int) -> Dictionary:
	if stop != -1 or answer != -1:
		return _fail("終曲不需要其他選項。")
	if not _is_member(record, identity):
		return _fail("先加入燈路才能參加終曲。")
	# 收尾以本屆 done 為準；一生一次的 claimed 只決定有沒有首獎。
	if identity in _done(record):
		return {"ok": true, "message": "終曲再次響起，花宅的夜很安靜。", "reward": false}
	# 只有本屆第一個、發生在正場公開時段的終曲才寫入起點；補辦/舊獎勵/重播都不會重啟。
	var first_public:=false
	if _done(record).is_empty() and _stamp_ok(time):
		var date:=calendar(time)
		first_public=date.phase=="open" and int(date.year)==int(record.year)
	_materialize(record)
	(record["done"] as Array).append(identity)
	if first_public:
		record["finale_at"] = time
	var claimed: Array = record["claimed"]
	if identity in claimed:
		return {"ok": true, "message": "終曲響起，今年的燈路也圓滿收尾了。", "reward": false}
	claimed.append(identity)
	return {"ok": true, "message": "終曲響起，你領到了第一次參加的心意。", "reward": true}
