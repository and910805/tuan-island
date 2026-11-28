extends RefCounted
## 北門鹹甜交換桌：純主機規則（無節點、無檔案、無亂數、無時鐘；時間與自有海鹽數由 World 傳入）。
##
## ── 日期（零基準年內日 doy，一年 56 天）─────────────────────────────────────
##   INVITE_DAY=20 邀請（整天）；OPEN_FIRST..OPEN_LAST=21 的 10:00..19:00 開市；
##   REPLAY_FIRST..REPLAY_LAST=22..27 補玩（整天）。
##   calendar(time) -> {"phase","year","day","minute"}；year 為一基準（第 1 年 = 1）。
##   phase：upcoming（開市前，含開市日 10:00 以前）/ invite / open / replay / closed。
##   只有 open、replay 能 choose / shape / wrap / exchange。
##
## ── 私人紀錄 raw（World 存在 state[KEY]，內含各角色，view 只回傳該 actor 的資料）──
##   {"actors":{name:{"year":int,"step":"choose|shape|wrap|exchange|done","flavor":String,
##     "salt_source":"own"|"stall"|"","rewarded":[year,...],"history":[{year,flavor,salt_source,replay}]}}}
##   * 本屆進度（year/step/flavor/salt_source）跨年自動歸零為 choose；rewarded 與 history 只增不減。
##   * choose 參數 "cracker:own" / "cracker:stall" / "rice_ball:own" / "rice_ball:stall"。
##     選 own 需要 own_salt>=1，成功時 use_salt=1（每屆只在 choose 成功那一次扣）。
##   * exchange 成功：reward=true（每角色每屆一次），並寫入 history。
##
## ── apply(raw, actor, verb, time, arg, own_salt) -> {"ok","message","state","use_salt","reward"} ──
##   不修改傳入的 raw；成功時 state 是新的完整紀錄（由 World 提交），失敗時 state 為原紀錄的複本、
##   use_salt=0、reward=false。World 負責座標、距離與解鎖授權，並提交背包與狀態。

const WEATHER := preload("res://scripts/weather.gd")

const KEY := "beimen_tasting"
const ACTION := "beimen_tasting"
const VIEW_KEY := "beimen_tasting_view"
const REGION := "beimen"

const INVITE_DAY := 20
const OPEN_FIRST := 21
const OPEN_LAST := 21
const REPLAY_FIRST := 22
const REPLAY_LAST := 27
const OPEN_MINUTE := 600
const CLOSE_MINUTE := 1140
const YEAR_DAYS := 56

const MAX_YEAR := 100000
const VERBS := ["choose", "shape", "wrap", "exchange"]
const STEPS := ["choose", "shape", "wrap", "exchange", "done"]
const SOURCES := ["own", "stall"]
const FLAVORS := {
	"cracker": {"name": "鹽糖米餅", "text": "薄米餅撒上一點鹽，再抹一層糖。先鹹後甜。"},
	"rice_ball": {"name": "鹽花米糰", "text": "軟米糰沾鹽花，裡面包著一點糖。先甜後鹹。"},
}
const SOURCE_LABELS := {"own": "自己曬的海鹽", "stall": "現場材料"}
## 每年換一位攤主與一段鹽工小故事（第 1 年用第 1 筆，之後輪替）。
const STORIES := [
	{"host": "阿曬", "title": "曬鹽人的午後", "text": "阿曬說，翻鹽要趁太陽正好，鹽粒才會一顆顆亮起來。"},
	{"host": "海蘭", "title": "鹽堤上的風", "text": "海蘭說，風大的日子鹽結得快，收鹽的人也走得快。"},
]

const BAD_VERB := "請重新操作鹹甜交換桌。"
const BAD_ACTOR := "請重新加入世界再參加鹹甜交換桌。"
const BAD_RECORD := "鹹甜交換桌的紀錄有問題，請重新載入。"
const NOT_OPEN := "鹹甜交換桌夏 7 日寄邀請，夏 8 日 10:00–19:00 開市，夏 9–14 日補玩。"
const BAD_FLAVOR := "請從鹽糖米餅或鹽花米糰裡選一種，並決定用自己的鹽或現場材料。"
const NO_SALT := "背包裡沒有海鹽，改用現場材料吧。"
const ALREADY_DONE := "這一屆的鹹甜交換已經完成了，明年再來。"
const BAD_ARG := "這個動作不需要多餘的選項。"
const WRONG_STEP := "這一步還不能做，先看目前的步驟。"

# ------------------------------------------------------------------ calendar --

static func _clock(time: Variant) -> Dictionary:
	var t := WEATHER.safe_time(time)
	var day := int(WEATHER.day_index(t))
	return {"year": floori(float(day) / float(YEAR_DAYS)) + 1, "day": day % YEAR_DAYS, "minute": int(fmod(t, WEATHER.DAY_SECONDS))}

static func _phase(day: int, minute: int) -> String:
	if day < OPEN_FIRST:
		return "invite" if day == INVITE_DAY else "upcoming"
	if day <= OPEN_LAST:
		if minute < OPEN_MINUTE:
			return "upcoming"
		return "open" if minute < CLOSE_MINUTE else "closed"
	if day >= REPLAY_FIRST and day <= REPLAY_LAST:
		return "replay"
	return "closed"

static func calendar(now: float) -> Dictionary:
	var c := _clock(now)
	return {"phase": _phase(int(c.day), int(c.minute)), "year": int(c.year), "day": int(c.day), "minute": int(c.minute)}

static func _active(phase: String) -> bool:
	return phase == "open" or phase == "replay"

static func story(year: int) -> Dictionary:
	return (STORIES[posmod(year - 1, STORIES.size())] as Dictionary).duplicate(true)

static func flavors() -> Array:
	var out: Array = []
	for id in FLAVORS:
		out.append({"id": id, "name": FLAVORS[id]["name"], "text": FLAVORS[id]["text"]})
	return out

# ------------------------------------------------------------------ records --

static func _whole(v: Variant, lo: int, hi: int) -> bool:
	return (v is int or v is float) and is_finite(float(v)) and floorf(float(v)) == float(v) and float(v) >= lo and float(v) <= hi

static func _valid_entry(e: Variant) -> bool:
	if not e is Dictionary:
		return false
	for k in ["year", "flavor", "salt_source", "replay"]:
		if not e.has(k):
			return false
	return _whole(e["year"], 1, MAX_YEAR) and e["flavor"] is String and FLAVORS.has(e["flavor"]) \
		and e["salt_source"] is String and e["salt_source"] in SOURCES and e["replay"] is bool

static func _valid_actor(r: Variant) -> bool:
	if not r is Dictionary:
		return false
	for k in ["year", "step", "flavor", "salt_source", "rewarded", "history"]:
		if not r.has(k):
			return false
	if not _whole(r["year"], 0, MAX_YEAR) or not r["step"] is String or r["step"] not in STEPS:
		return false
	if not r["flavor"] is String or not r["salt_source"] is String:
		return false
	if r["step"] != "choose":
		if not FLAVORS.has(r["flavor"]) or r["salt_source"] not in SOURCES:
			return false
	if not r["rewarded"] is Array or not r["history"] is Array:
		return false
	var seen := {}
	for y in r["rewarded"]:
		if not _whole(y, 1, MAX_YEAR) or seen.has(int(y)):
			return false
		seen[int(y)] = true
	for e in r["history"]:
		if not _valid_entry(e):
			return false
	return true

## 整份紀錄的形狀檢查（空字典視為全新）。
static func valid(raw: Variant) -> bool:
	if not raw is Dictionary:
		return false
	if raw.is_empty():
		return true
	if not raw.has("actors") or not raw["actors"] is Dictionary:
		return false
	for who in raw["actors"]:
		if not who is String or (who as String).is_empty() or not _valid_actor(raw["actors"][who]):
			return false
	return true

static func _blank_actor() -> Dictionary:
	return {"year": 0, "step": "choose", "flavor": "", "salt_source": "", "rewarded": [], "history": []}

## 取得該角色的紀錄複本；沒有或不合格時回傳空白紀錄。
static func _actor_record(raw: Dictionary, actor: String) -> Dictionary:
	var actors: Variant = raw.get("actors")
	var entry: Variant = actors.get(actor) if actors is Dictionary else null
	if _valid_actor(entry):
		var r: Dictionary = (entry as Dictionary).duplicate(true)
		r["year"] = int(r["year"])
		return r
	return _blank_actor()

## 本屆有效的步驟：跨年一律回到 choose。
static func _step_for(r: Dictionary, year: int) -> String:
	return str(r["step"]) if int(r["year"]) == year else "choose"

static func _rewarded(r: Dictionary, year: int) -> bool:
	for y in r["rewarded"]:
		if int(y) == year:
			return true
	return false

static func _fail(message: String, raw: Dictionary) -> Dictionary:
	return {"ok": false, "message": message, "state": raw.duplicate(true), "use_salt": 0, "reward": false}

## 該角色的歷年小卡（複本，舊到新）；紀錄不合格時為空。
static func history(raw: Dictionary, actor: String) -> Array:
	var out: Array = []
	if actor.is_empty():
		return out
	for e in _actor_record(raw, actor)["history"]:
		out.append({"year": int(e.year), "flavor": e.flavor, "salt_source": e.salt_source, "replay": e.replay})
	return out

# ------------------------------------------------------------------ view --

static func view(raw: Dictionary, actor: String, now: float, own_salt: int) -> Dictionary:
	var c := _clock(now)
	var year := int(c.year)
	var phase := _phase(int(c.day), int(c.minute))
	var r := _actor_record(raw, actor) if not actor.is_empty() else _blank_actor()
	var step := _step_for(r, year)
	var current := int(r["year"]) == year
	var done := step == "done"
	return {
		"phase": phase, "year": year, "step": step,
		"flavor": str(r["flavor"]) if current and step != "choose" else "",
		"salt_source": str(r["salt_source"]) if current and step != "choose" else "",
		"own_salt": maxi(0, own_salt),
		"can_act": _active(phase) and not actor.is_empty() and not done,
		"can_choose_own": own_salt >= 1,
		"rewarded": _rewarded(r, year),
		"flavors": flavors(), "story": story(year),
		"history": history(raw, actor),
	}

# ------------------------------------------------------------------ action --

static func apply(raw: Dictionary, actor: String, verb: String, now: float, arg: String, own_salt: int) -> Dictionary:
	if verb not in VERBS:
		return _fail(BAD_VERB, raw)
	if actor.is_empty():
		return _fail(BAD_ACTOR, raw)
	if not valid(raw):
		return _fail(BAD_RECORD, raw)
	var c := _clock(now)
	var year := int(c.year)
	var phase := _phase(int(c.day), int(c.minute))
	if not _active(phase):
		return _fail(NOT_OPEN, raw)
	var r := _actor_record(raw, actor)
	var step := _step_for(r, year)
	if step == "done":
		return _fail(ALREADY_DONE, raw)
	if step != verb:
		return _fail(WRONG_STEP, raw)
	var message := ""
	var use_salt := 0
	var reward := false
	match verb:
		"choose":
			var parts := arg.split(":")
			if parts.size() != 2 or not FLAVORS.has(parts[0]) or parts[1] not in SOURCES:
				return _fail(BAD_FLAVOR, raw)
			if parts[1] == "own":
				if own_salt < 1:
					return _fail(NO_SALT, raw)
				use_salt = 1
			r["flavor"] = parts[0]
			r["salt_source"] = parts[1]
			r["step"] = "shape"
			message = "選了%s，用%s。" % [FLAVORS[parts[0]]["name"], SOURCE_LABELS[parts[1]]]
		"shape":
			if not arg.is_empty():
				return _fail(BAD_ARG, raw)
			r["step"] = "wrap"
			message = "把%s整成方方正正的一份。" % FLAVORS[r["flavor"]]["name"]
		"wrap":
			if not arg.is_empty():
				return _fail(BAD_ARG, raw)
			r["step"] = "exchange"
			message = "用紙包好，綁上繩子，可以拿去長桌交換了。"
		_:
			if not arg.is_empty():
				return _fail(BAD_ARG, raw)
			r["step"] = "done"
			if not _rewarded(r, year):
				(r["rewarded"] as Array).append(year)
				reward = true
			(r["history"] as Array).append({"year": year, "flavor": r["flavor"],
				"salt_source": r["salt_source"], "replay": phase == "replay"})
			message = "和居民換了口味，帶回一份試吃包。" if reward else "換了一次口味。"
	r["year"] = year
	var state: Dictionary = raw.duplicate(true)
	if not state.has("actors"):
		state["actors"] = {}
	state["actors"][actor] = r
	return {"ok": true, "message": message, "state": state, "use_salt": use_salt, "reward": reward}
