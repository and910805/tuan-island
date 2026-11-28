extends RefCounted
## 原創「望安秋收展」（秋季，秋 5 日）的純規則模組。計畫 s19-next-fairs。內容原創。
## 純函式：不做 IO、不用隨機、不讀系統時鐘。曆法沿用 Weather，備用地點沿用渡口公告板。
##
## 曆法（0 起算的年內日 doy）：秋 1 日 = doy 28，所以 doy 32 = 秋 5 日（28 + 4）。
##   upcoming：年初到秋 4 日之前；invite：秋 4 日（doy 31）全天，以及秋 5 日 08:00 前；
##   open：秋 5 日 08:00–20:00；closed：秋 5 日 20:00 後到補展前；
##   replay：秋 6 日（doy 33，補展）；closed：其餘到年底。
## 動作（verb）：
##   arrange，arg 為逗號分隔的物品 id（2–6 項）：開放或補展期間展示手上的作物與加工品。
##     物品必須在背包中（各至少 1 個，由世界端核對，純規則不讀背包）；不消耗，僅供展示。
##     每人每年只記錄一次結果；展示後不可修改。
## 紀錄（由世界儲存，含身分，只在伺服器）：fresh() 為空字典；非空時必有三個鍵
##   year、players（本年進度，跨年清空）、memories（終身記錄，跨年保留）。
##   players[token]：{year, score, items, official}（score 0-6，items 2-6 件不重複合格 id）。
##   memories[token]：{best, log}（每年的小卡記物品和正場／補展；舊紀錄只有年份與分數）。
##   JSON 重載會把整數變浮點，讀取一律以整數值判斷。
## 任何失敗都在副本上檢查完畢才寫入；失敗時紀錄原封不動。view 不含任何其他玩家的身分。
## 物品所有權由世界端（handler）核對，本模組不觸及背包。

const Weather := preload("res://scripts/weather.gd")
const Huazhai := preload("res://scripts/huazhai_lantern_festival.gd")

const KEY := "wangan_harvest_show"
const AWAY_KEY := "harvest_guest_away"
const ACTION := "wangan_harvest_show"
const VIEW_KEY := "wangan_harvest_show_view"
const CELL := Vector2i(45, 29)
const VERBS := ["arrange"]

const YEAR_DAYS := 56
const INVITE_DAY := 31
const OPEN_FIRST := 32
const OPEN_LAST := 32
const REPLAY_DAYS := 1
const OPEN_MINUTE := 480
const CEREMONY_MINUTE := 1080
const CLOSE_MINUTE := 1200
const DAY_MINUTES := 1440

const PROGRAMS := [
	{"title": "島上第一籃", "icon": "radish",
		"invitation": "帶上這季親手種的東西，蘿蔔也好，做好的果醬也好。我想看看大家的第一籃。",
		"dialogue": "我第一次種的蘿蔔只有拇指大，還是端上了桌。今年換我看看你們的第一籃。"},
	{"title": "風土一桌", "icon": "pumpkin_pie",
		"invitation": "這回想看看各家餐桌的味道。帶一件你常做的點心，或來看看鄰居準備了什麼。",
		"dialogue": "同一顆南瓜，這家煮成湯，那家烤成餅。看看鄰居的桌子，明天的晚餐就有新主意了。"},
]

const MIN_ITEMS := 2
const MAX_ITEMS := 6
const MAX_REQUEST_BYTES := 192

## 展示類別：每個類別含一組合格基礎物品 id（quality_ 前綴由 category_of 自動對應）。
const CATEGORIES := {
	"roots":   ["radish","carrot","sweet_potato","potato"],
	"greens":  ["lettuce","cabbage","cauliflower"],
	"grains":  ["wheat","rice","sweet_corn"],
	"fruits":  ["tomato","pumpkin","cucumber","eggplant","watermelon","strawberry"],
	"cooked":  ["soup","bread","salad","baked_potato","carrot_soup","pumpkin_pie",
				"garden_cookie","strawberry_jam","cucumber_salad","roasted_sweet_potato",
				"seafood_rice","eggplant_rice","watermelon_platter","ginger_tea",
				"star_rice_ball","strawberry_toast","salt_grilled_fish","trout_hotpot",
				"mist_tea_brew","forest_mushroom_soup","rainbow_skewer","corn_chowder",
				"tea_pudding","sugar"],
	"special": ["ginger","cotton","sugar_beet","bluebell","orange_blossom","chime_herb",
				"mist_tea","star_mushroom"],
}
const CATEGORY_NAMES := {
	"roots": "根莖類", "greens": "葉菜類", "grains": "穀物類",
	"fruits": "果實類", "cooked": "烹飪品", "special": "特色類",
}
const QUALITY_PREFIX := "quality_"

## 由得分（0–6）決定的茂叔評語（茂叔：原創農耕耆老，不與其他居民共享形象）。
const COMMENTS := [
	"茂叔點了點頭：「展示台剛開始擺，慢慢來。」",
	"茂叔說：「有個起頭了，秋天的田裡還有不少好東西。」",
	"茂叔微微笑：「挺豐盛！這幾樣搭配得不錯。」",
	"茂叔眼睛一亮：「好多種類！你的農場今年真是大豐收。」",
	"茂叔拍手：「四大類都有，了不起！這個秋天展示台最豐收。」",
	"茂叔讚嘆：「五大類齊了——茂叔種了一輩子田，少見這麼豐盛的展示！」",
	"茂叔驚呼：「六大類全齊了——頭一回見到這麼完整的秋收展，太厲害了！」",
]

const MAX_WHOLE := 1.0e12
const MAX_ACTOR_LEN := 128
const MAX_PLAYERS := 4096
const MAX_LIFETIME := 65536
const MAX_LOG := 256
const RECORD_KEYS := ["year", "players", "memories"]
const STATE_KEYS := ["year", "score", "items", "official"]
const MEMORY_KEYS := ["best", "log"]
const LOG_KEYS := ["year", "score"]
const VIEW_KEYS := ["phase", "year", "can_arrange", "arranged", "score", "items", "best", "log"]
const EXHIBIT_KEY := "wangan_harvest_show_exhibit"
## Max player submissions included in the shared public table projection.
const MAX_EXHIBIT := 8

static func fresh() -> Dictionary:
	return {}

## 傳回 item 所屬的類別 key；quality_ 前綴自動對應到基礎 id。不屬於任何類別時傳回 ""。
static func category_of(item: String) -> String:
	var base: String = item.substr(QUALITY_PREFIX.length()) if item.begins_with(QUALITY_PREFIX) else item
	for cat: String in CATEGORIES:
		if base in CATEGORIES[cat]:
			return cat
	return ""

static func _eligible(item: String) -> bool:
	return category_of(item) != ""

static func calendar(time: float) -> Dictionary:
	var d: float = Weather.day_index(time)
	var year: int = int(floor(d / float(YEAR_DAYS))) + 1
	var doy: int = int(fposmod(d, float(YEAR_DAYS)))
	var minute: float = fposmod(Weather.safe_time(time), float(DAY_MINUTES))
	var phase: String = "upcoming"
	if doy < OPEN_FIRST:
		if doy == INVITE_DAY:
			phase = "invite"
	elif doy <= OPEN_LAST:
		if minute < float(OPEN_MINUTE):
			phase = "invite"
		elif minute < float(CLOSE_MINUTE):
			phase = "open"
		else:
			phase = "closed"
	elif doy <= OPEN_LAST + REPLAY_DAYS:
		phase = "replay"
	else:
		phase = "closed"
	return {"phase": phase, "year": year}

static func program(year: int) -> Dictionary:
	return PROGRAMS[(maxi(year, 1) - 1) % PROGRAMS.size()].duplicate()

static func ceremony_open(time: float) -> bool:
	return calendar(time).phase == "open" and fposmod(Weather.safe_time(time), DAY_MINUTES) >= CEREMONY_MINUTE

static func venue_cell(snapshot: Dictionary) -> Vector2i:
	var tile := "%d,%d" % [CELL.x, CELL.y]
	for layer: String in ["objects", "ground", "crops", "forest"]:
		var cells: Variant = snapshot.get(layer, {})
		if cells is Dictionary and cells.has(tile):
			return Huazhai.BOARD
	return CELL

static func _arrange_ready(phase: String) -> bool:
	return phase == "open" or phase == "replay"

## ─── 驗證 ───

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
	if s == "" or s.length() > MAX_ACTOR_LEN or s != s.strip_edges():
		return false
	for i: int in s.length():
		var c: int = s.unicode_at(i)
		if c < 32 or c == 127:
			return false
	return true

static func _valid_state(v: Variant, year: int) -> bool:
	if not (v is Dictionary):
		return false
	var s: Dictionary = v
	if s.size() != STATE_KEYS.size():
		return false
	for k: String in STATE_KEYS:
		if not s.has(k):
			return false
	if not _whole(s["year"]) or int(s["year"]) != year:
		return false
	if not _whole(s["score"]) or int(s["score"]) < 0 or int(s["score"]) > CATEGORIES.size():
		return false
	return _valid_items(s["items"]) and s["official"] is bool

static func _valid_items(raw: Variant) -> bool:
	if not raw is Array:
		return false
	var items: Array = raw
	if items.size() < MIN_ITEMS or items.size() > MAX_ITEMS:
		return false
	var seen: Array = []
	for it: Variant in items:
		if not (it is String) or not _eligible(it) or it in seen:
			return false
		seen.append(it)
	return true

static func _valid_log_entry(v: Variant) -> bool:
	if not (v is Dictionary):
		return false
	var e: Dictionary = v
	if e.size() not in [LOG_KEYS.size(), LOG_KEYS.size() + 2]:
		return false
	for k: String in LOG_KEYS:
		if not e.has(k):
			return false
	if not _whole(e["year"]) or int(e["year"]) < 1:
		return false
	if not _whole(e["score"]) or int(e["score"]) < 0 or int(e["score"]) > CATEGORIES.size():
		return false
	return e.size() == LOG_KEYS.size() or (_valid_items(e.get("items")) and e.get("official") is bool)

static func _valid_memory(v: Variant) -> bool:
	if not (v is Dictionary):
		return false
	var m: Dictionary = v
	if m.size() != MEMORY_KEYS.size():
		return false
	for k: String in MEMORY_KEYS:
		if not m.has(k):
			return false
	if not _whole(m["best"]) or int(m["best"]) < 0 or int(m["best"]) > CATEGORIES.size():
		return false
	if not (m["log"] is Array):
		return false
	var log: Array = m["log"]
	if log.size() > MAX_LOG:
		return false
	var last_year: int = 0
	for entry: Variant in log:
		if not _valid_log_entry(entry):
			return false
		if int((entry as Dictionary)["year"]) <= last_year:
			return false
		last_year = int((entry as Dictionary)["year"])
	return true

static func valid(raw: Variant) -> bool:
	if not (raw is Dictionary):
		return false
	var d: Dictionary = raw
	if d.is_empty():
		return true
	if d.size() != RECORD_KEYS.size():
		return false
	for k: String in RECORD_KEYS:
		if not d.has(k):
			return false
	if not _whole(d["year"]) or int(d["year"]) < 1:
		return false
	var year: int = int(d["year"])
	if not (d["players"] is Dictionary) or not (d["memories"] is Dictionary):
		return false
	var players: Dictionary = d["players"]
	var memories: Dictionary = d["memories"]
	if players.size() > MAX_PLAYERS or memories.size() > MAX_LIFETIME:
		return false
	for id: Variant in players:
		if not _actor_ok(id) or not _valid_state(players[id], year):
			return false
	for id: Variant in memories:
		if not _actor_ok(id) or not _valid_memory(memories[id]):
			return false
	return true

## ─── 內部 ───

static func _fail(msg: String) -> Dictionary:
	return {"ok": false, "message": msg}

static func _ok(msg: String, extra: Dictionary = {}) -> Dictionary:
	var out: Dictionary = {"ok": true, "message": msg}
	out.merge(extra, true)
	return out

static func _blank_memory() -> Dictionary:
	return {"best": 0, "log": []}

static func _commit(record: Dictionary, work: Dictionary) -> void:
	record.clear()
	record.merge(work, true)

static func _gate(phase: String) -> String:
	if phase == "upcoming":
		return "望安秋收展還沒到，秋 4 日茂叔會來展示台提醒你備展。"
	if phase == "invite":
		return "茂叔說：「明天（秋 5 日）早上八點，把你最好的作物帶到展示台。」"
	if phase == "closed":
		return "今年正式展示已收，秋 6 日還有一天補展機會。"
	return ""

static func _prepare(record: Dictionary, year: int) -> Dictionary:
	if record.is_empty():
		return {"work": {"year": year, "players": {}, "memories": {}}}
	if int(record["year"]) > year:
		return {"error": "秋收展紀錄的年份比現在還新，無法使用。"}
	var work: Dictionary = record.duplicate(true)
	if int(work["year"]) < year:
		# 舊版只存最後一屆的實物，先複製這屆的可辨認資料再清展桌。
		for actor: String in work.players:
			var memory: Dictionary = work.memories.get(actor, {})
			var log: Array = memory.get("log", [])
			if not log.is_empty():
				log[-1] = _card(log[-1], work.players[actor])
		work["year"] = year
		work["players"] = {}
	return {"work": work}

static func _score_items(items: Array) -> Dictionary:
	var covered: Dictionary = {}
	for it: Variant in items:
		var cat: String = category_of(str(it))
		if cat != "":
			covered[cat] = true
	var score: int = covered.size()
	var cats_hit: Array = []
	for cat: String in CATEGORIES:
		if covered.has(cat):
			cats_hit.append(CATEGORY_NAMES[cat])
	return {"score": score, "categories": cats_hit}

static func _arrange(work: Dictionary, actor: String, year: int, arg: String, is_replay: bool) -> Dictionary:
	var players: Dictionary = work["players"]
	if players.has(actor):
		return _fail("今年已經展示過了，明年再來。")
	var raw_parts: PackedStringArray = arg.split(",")
	if raw_parts.size() < MIN_ITEMS or raw_parts.size() > MAX_ITEMS:
		return _fail("展示台需要 %d–%d 件物品（逗號分隔物品 id）。" % [MIN_ITEMS, MAX_ITEMS])
	var items: Array = []
	var seen_ids: Dictionary = {}
	for raw_id: String in raw_parts:
		var id: String = raw_id.strip_edges()
		if id.is_empty():
			return _fail("物品 id 不能為空白。")
		if not _eligible(id):
			return _fail("「%s」不在秋收展的合格物品清單中。" % id)
		if seen_ids.has(id):
			return _fail("同一件物品不能重複放入展示台：%s。" % id)
		seen_ids[id] = true
		items.append(id)
	var result: Dictionary = _score_items(items)
	var score: int = int(result["score"])
	var comment: String = COMMENTS[mini(score, COMMENTS.size() - 1)]
	var cats_text: String = "、".join(result["categories"]) if not (result["categories"] as Array).is_empty() else "（未覆蓋任何類別）"
	var msg: String = "你在展示台排好 %d 件物品，覆蓋類別：%s。%s" % [items.size(), cats_text, comment]
	var state_entry: Dictionary = {"year": year, "score": score, "items": items, "official": not is_replay}
	players[actor] = state_entry
	var memories: Dictionary = work["memories"]
	var mem: Dictionary = memories[actor] if memories.has(actor) else _blank_memory()
	if score > int(mem["best"]):
		mem["best"] = score
	var log_arr: Array = mem["log"]
	if log_arr.size() >= MAX_LOG:
		return _fail("秋收展紀錄已滿，無法再記錄。")
	log_arr.append(state_entry.duplicate(true))
	memories[actor] = mem
	return _ok(msg, {"score": score, "items": items.duplicate()})

static func apply(record: Dictionary, actor: String, verb: String, time: float, arg: String = "") -> Dictionary:
	if not valid(record):
		return _fail("秋收展紀錄損壞，暫時無法使用。")
	if not _actor_ok(actor):
		return _fail("身分不正確。")
	if not (verb in VERBS):
		return _fail("沒有這個動作。")
	var cal: Dictionary = calendar(time)
	var phase: String = cal["phase"]
	var year: int = int(cal["year"])
	var p: Dictionary = _prepare(record, year)
	if p.has("error"):
		return _fail(str(p["error"]))
	var work: Dictionary = p["work"]
	if not _arrange_ready(phase):
		return _fail(_gate(phase))
	var res: Dictionary = _arrange(work, actor, year, arg, phase == "replay")
	if not bool(res["ok"]):
		return res
	if not valid(work):
		return _fail("秋收展台滿了，請稍後再來。")
	_commit(record, work)
	return res

## ─── 檢視（只含本人資料，不含其他玩家身分） ───

static func _card(entry: Dictionary, latest: Dictionary) -> Dictionary:
	var card := {"year": int(entry.year), "score": int(entry.score)}
	var goods := entry
	if not entry.has("items") and int(latest.get("year", 0)) == card.year and int(latest.get("score", -1)) == card.score:
		goods = latest
	if goods.has("items"):
		card.items = (goods.items as Array).duplicate()
		card.official = goods.official
	return card

static func view(record: Dictionary, actor: String, time: float) -> Dictionary:
	var cal: Dictionary = calendar(time)
	var phase: String = cal["phase"]
	var year: int = int(cal["year"])
	var out: Dictionary = {"phase": phase, "year": year, "can_arrange": _arrange_ready(phase),
		"arranged": false, "score": 0, "items": [], "best": 0, "log": []}
	if not valid(record) or record.is_empty() or not _actor_ok(actor):
		return out
	var players_dict: Dictionary = record["players"]
	if int(record["year"]) == year and players_dict.has(actor):
		var st: Dictionary = players_dict[actor]
		out["arranged"] = true
		out["score"] = int(st["score"])
		out["items"] = (st["items"] as Array).duplicate()
		out["can_arrange"] = false
	var memories_dict: Dictionary = record["memories"]
	if memories_dict.has(actor):
		var m: Dictionary = memories_dict[actor]
		out["best"] = int(m["best"])
		var latest: Dictionary = players_dict.get(actor, {})
		var normalized_log: Array = []
		for entry: Dictionary in m.log:
			normalized_log.append(_card(entry, latest))
		out["log"] = normalized_log
	return out

## Public table exhibit projection (token-free, item IDs only).
## Only populated during the official "open" phase; entries are absent during
## replay, closed, invite and upcoming so the table is blank outside open hours.
## entries: bounded array (≤ MAX_EXHIBIT) of item arrays, stable-sorted.
static func exhibit(record: Dictionary, time: float, profiles: Dictionary = {}) -> Dictionary:
	var cal: Dictionary = calendar(time)
	var phase: String = cal["phase"]
	if phase != "open":
		return {"phase": phase, "entries": [], "authors": []}
	if not valid(record) or record.is_empty() or int(record["year"]) != int(cal["year"]):
		return {"phase": phase, "entries": [], "authors": []}
	var players: Dictionary = record["players"]
	var raw: Array = []
	for token: Variant in players:
		var st: Dictionary = players[token]
		if bool(st["official"]) and int(st["year"]) == int(cal["year"]):
			var profile: Dictionary = profiles.get(token, {})
			var name := str(profile.get("name", "")).strip_edges()
			var author := name.left(12) if _actor_ok(name) and name != token else "島民"
			raw.append({"items": (st.items as Array).duplicate(), "author": author})
	raw.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var left := str(a.items)
		var right := str(b.items)
		return left < right or (left == right and str(a.author) < str(b.author)))
	var entries: Array = []
	var authors: Array = []
	for row: Dictionary in raw.slice(0, MAX_EXHIBIT):
		entries.append(row.items)
		authors.append(row.author)
	return {"phase": phase, "entries": entries, "authors": authors}

static func exhibit_index(time: float, count: int) -> int:
	return posmod(floori(Weather.safe_time(time) / 15.0), count) if count > 0 else 0
