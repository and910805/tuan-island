extends RefCounted
## 原創「風停後的修繕小日」（第 19 章，望安家園，天氣觸發）純規則模組。內容原創，無真實地點或史實宣稱。
## 純函式：不做 IO、不用隨機、不讀系統時鐘、不載入 World／Session；曆法只用 Weather（每季 14 天，一年 56 天，
## 夏 1 日 = 年內日 doy 14）。時間單位為遊戲內分鐘（1 天 = 1440）。
##
## 盛夏港邊強風（Weather 的 harbor gust 疊加旗標；不是每七天一次的「微風」）後，掃描之後第一個真正的晴天
## （Weather.at(...).id == "sunny" 且沒有強風旗標）開「修繕小日」。三項社區工作（扶招牌、搬繩具回棚、試轉風向標）
## 每個遊戲年共享完成；14:00 起若三項都完成，在棚下吃點心。個人手帳每年一頁，參與或旁觀都能解鎖；不發物品、鈴幣。
##
## 本檔上半部（常數）由協調者撰寫，請勿改名或重排。Worker A 在「規則」分隔線以下附加函式（見 contract.md）。

const Weather := preload("res://scripts/weather.gd")

# ---------- 識別 ----------
const REGION := "home"
const KEY := "wangan_repair_day"
const ACTION := "wangan_repair_day"
const PUBLIC_KEY := "wangan_repair_day_public"
const VIEW_KEY := "own_wangan_repair_day"
const TITLE := "風停後的修繕小日"
const REGION_NAME := "望安・渡口南巷"
const POINT_PREFIX := "wangan_repair:"
const TRACK := "wangan_repair_day"

# ---------- 曆法（0 起算 doy；YEAR_DAYS 與 Weather 一致） ----------
const YEAR_DAYS := 56
const DAY_MINUTES := 1440
## 強風日由 Weather.harbor_gust_doy(year) 決定（奇數年夏 8 日 doy 21、偶數年夏 9 日 doy 22）。
## 開張日 = 強風日之後第一個「安全晴天」，以 Weather.at 逐日掃描，最多 MAX_SCAN_DAYS 天；找不到則該年不開。
const MAX_SCAN_DAYS := 7
const OPEN_MINUTE := 540         # 09:00 工作開始
const SNACK_MINUTE := 840        # 14:00 起（三項都完成時）棚下點心
const CLOSE_MINUTE := 1080       # 18:00 修繕工作截止
const SNACK_CLOSE_MINUTE := 1110 # 18:30 點心與收棚尾聲結束（晚完成也有點心時間）
const PHASES := ["upcoming", "gust", "waiting", "open", "closing", "closed"]

# ---------- 動作 ----------
const VERBS := ["sign", "rope_take", "rope_set", "rope_drop", "vane", "snack", "watch"]
const WORKS := ["sign", "rope", "vane"]
const ROPE_COUNT := 3
const REACH := 2.5
const VANE_SPIN_CAP := 999
const MAX_YEARS := 64
const MAX_ACTORS := 4096
const MAX_HISTORY_ROWS := 12

# ---------- 場地（家園共用公共點；不阻擋行走，不刪除任何玩家擺設） ----------
## 依序取第一個「objects/crops/forest/roofs/ground 都沒有東西、且 World 不視為 blocked」的格子；
## 全被占用時退到 FALLBACK（廣場受保護格，玩家無法在上面建造）。
const SITE_IDS := ["sign", "vane", "shed", "rope0", "rope1", "rope2"]
const SITE_CANDIDATES := {
	"sign": [Vector2i(36, 41), Vector2i(37, 41), Vector2i(35, 41)],
	"vane": [Vector2i(40, 43), Vector2i(41, 43), Vector2i(40, 44)],
	"shed": [Vector2i(35, 45), Vector2i(36, 45), Vector2i(35, 46)],
	"rope0": [Vector2i(33, 39), Vector2i(34, 39), Vector2i(33, 40)],
	"rope1": [Vector2i(39, 47), Vector2i(40, 47), Vector2i(39, 46)],
	"rope2": [Vector2i(42, 41), Vector2i(43, 41), Vector2i(42, 40)],
}
const SITE_FALLBACK := {
	"sign": Vector2i(42, 28), "vane": Vector2i(38, 28), "shed": Vector2i(41, 31),
	"rope0": Vector2i(43, 30), "rope1": Vector2i(38, 31), "rope2": Vector2i(44, 29),
}
const SITE_LABELS := {
	"sign": "雜貨店招牌", "vane": "手搖風向標", "shed": "繩具棚",
	"rope0": "散落的繩具", "rope1": "散落的繩具", "rope2": "散落的繩具",
}
const NONE := Vector2i(-1, -1)

# ---------- 招牌年度配色（未修前沿用最近一次修好那年的顏色） ----------
const COLOR_FADED := "faded"
const YEAR_COLORS := ["sea_blue", "coral", "kelp", "sun_gold"]
const COLOR_NAMES := {"faded": "褪色原木", "sea_blue": "海藍", "coral": "珊瑚紅", "kelp": "海藻綠", "sun_gold": "暖金"}
const COLOR_VALUES := {
	"faded": Color("a98f6f"), "sea_blue": Color("3f7fb8"), "coral": Color("e07a5f"),
	"kelp": Color("5f9e6e"), "sun_gold": Color("e9b949"),
}
const PENNANT_COLOR := Color("4a78c2")

# ---------- 音效與配樂（Codex 提供資源；缺檔時 play_cue 可回傳 false，不得替換成其他音效） ----------
const CUES := {
	"sign": "wangan_sign_tap", "rope_set": "wangan_rope_set", "vane": "wangan_vane", "snack": "wangan_snack",
}

# ---------- 文字 ----------
const TEXT := {
	"gust": "港邊正在吹強風，店家先收攤避風。風停後的第一個晴天，大家會掛藍布旗一起修繕。",
	"waiting": "風停了，大家在等安全的晴天。夏 %d 日 09:00 掛出藍布旗開工。",
	"upcoming": "盛夏若起強風，風停後的第一個晴天，渡口南巷會一起修繕。",
	"open": "藍布旗掛起來了：扶正招牌、把散落的繩具搬回棚、試轉風向標。一個人可以做完，也可以分工。",
	"closing": "修繕時間結束了。棚下還有一點點心時間，18:30 收棚。",
	"closed": "今年的修繕小日結束了。手帳裡可以重看居民收攤、等風停、再開店的小故事。",
	"no_picnic": "完成渡口野餐後，就能參加望安的修繕小日。",
	"far": "走近一點再動手。",
	"not_open": "現在不是修繕時間。",
	"sign_done": "招牌已經扶正了，換上今年的顏色。",
	"carrying": "你手上已經有一捆繩具，先搬回棚，或按「放下繩具」。",
	"rope_gone": "這捆繩具已經有人拿走或收好了。",
	"no_rope": "手上沒有繩具。",
	"snack_wait": "還差 %d 項修繕；三項都完成後，14:00 起在棚下吃點心。",
	"snack_early": "點心 14:00 才開始，先去幫忙或在棚下坐坐。",
	"snack_done": "今年已經在棚下吃過點心了，坐著聽大家聊天也好。",
}
const STORY_CAPTIONS := [
	"起風前，店家把招牌綁緊、繩具收進棚，提早收攤。",
	"強風吹了一整天，大家關好門窗，在屋裡等風過去。",
	"風停了，海面慢慢平下來，第一個晴天出了太陽。",
	"藍布旗掛起來，招牌扶正、風向標又轉了，店重新開張。",
]
const SNACK_LINES := [
	["米露：「綠豆湯放涼了剛好，修了一上午，先喝一碗。」", "阿潮：「繩具一捆捆收好，下次起風就不用追著跑。」", "風向標慢慢轉，指著海那邊，今天的風很溫柔。"],
	["小栗：「我帶了烤地瓜，分著吃，招牌的新顏色真好看。」", "阿潮：「颱風季還長，棚裡的繩子我們一起記數。」", "藍布旗在晴天裡飄，像是在說：店開了。"],
]
const CODA := "藍布旗收進棚裡了。招牌留著今年的顏色，明年盛夏起風時再見。"

# ---------- 規則 ----------
## 以下為 Worker A 的純規則函式。紀錄（world.state[KEY]）只存年度共享進度與每人手帳；搬運中的繩具（carry）
## 只存在伺服器記憶體，不存檔、不公開 token。不發物品、不給鈴幣、不改作物／房屋。

const MAX_YEAR := 100000
const MAX_ACTOR_LEN := 128
const SEASON_DAYS := 14

const BAD_RECORD := "修繕手帳的紀錄有問題，請重新載入。"
const BAD_REQUEST := "請重新選擇要做的事。"
const BAD_ACTOR := "請重新加入世界再參加修繕小日。"
const FULL := "修繕手帳已經滿了，暫時不能再記新朋友。"
const MSG := {
	"sign": "你把歪掉的招牌扶正，換上今年的顏色。",
	"rope_take": "你抱起一捆繩具，搬去繩具棚吧。",
	"rope_set": "繩具整齊地收進棚裡了。",
	"rope_drop": "你把繩具放回地上。",
	"rope_drop_none": "你手上沒有繩具。",
	"vane": "你搖了搖風向標，它慢慢轉了起來。",
	"watch": "你在棚下坐著，看大家一起修。",
}

## 內部：把可能被 JSON 載回成 float 的整數驗證為範圍內整數。
static func _is_int(value: Variant, low: int, high: int) -> bool:
	if value is int:return int(value) >= low and int(value) <= high
	if value is float:
		var number: float = value
		return is_finite(number) and number == floorf(number) and number >= float(low) and number <= float(high)
	return false

static func stamp(year: int, doy: int, minute: int) -> int:
	return ((year - 1) * YEAR_DAYS + doy) * DAY_MINUTES + minute

static func year_color(year: int) -> String:
	return YEAR_COLORS[posmod(year - 1, YEAR_COLORS.size())]

static func fresh() -> Dictionary:
	return {}

# ----- 曆法 -----
static func safe_day(abs_day: int) -> bool:
	if abs_day < 0:return false
	var weather: Dictionary = Weather.at(float(abs_day) * float(DAY_MINUTES) + 720.0, REGION)
	return str(weather.id) == "sunny" and not weather.get("gust", false)

## 從 after_doy 之後（不含）逐日掃描，最多 MAX_SCAN_DAYS 天；回傳年內 doy，找不到為 -1。
static func first_safe_doy(year: int, after_doy: int) -> int:
	for step in range(1, MAX_SCAN_DAYS + 1):
		var doy: int = after_doy + step
		if safe_day((year - 1) * YEAR_DAYS + doy):return doy
	return -1

static func year_dates(year: int) -> Dictionary:
	var wind_doy: int = Weather.harbor_gust_doy(year)
	var open_doy: int = first_safe_doy(year, wind_doy)
	var base: int = (year - 1) * YEAR_DAYS
	return {
		"wind_doy": wind_doy, "open_doy": open_doy,
		"wind_day": base + wind_doy, "open_day": base + open_doy if open_doy >= 0 else -1,
	}

static func doy_label(doy: int) -> String:
	if doy < 0:return ""
	var season: String = Weather.SEASONS[(doy / SEASON_DAYS) % Weather.SEASONS.size()]
	return "%s %d 日" % [Weather.SEASON_LABELS[season], doy % SEASON_DAYS + 1]

static func _open_day_number(doy: int) -> int:
	return doy % SEASON_DAYS + 1 if doy >= 0 else 0

static func calendar(now: float) -> Dictionary:
	var time: float = Weather.safe_time(now)
	var day: int = int(Weather.day_index(time))
	var year: int = day / YEAR_DAYS + 1
	var doy: int = day % YEAR_DAYS
	var minute: int = int(fposmod(time, float(DAY_MINUTES)))
	var dates: Dictionary = year_dates(year)
	var wind_doy: int = dates.wind_doy
	var open_doy: int = dates.open_doy
	var phase := "upcoming"
	if doy == wind_doy:phase = "gust"
	elif doy < wind_doy:phase = "upcoming"
	elif open_doy < 0:phase = "upcoming"
	elif doy < open_doy:phase = "waiting"
	elif doy == open_doy:
		if minute < OPEN_MINUTE:phase = "waiting"
		elif minute < CLOSE_MINUTE:phase = "open"
		elif minute < SNACK_CLOSE_MINUTE:phase = "closing"
		else:phase = "closed"
	else:phase = "closed"
	return {
		"year": year, "doy": doy, "minute": minute, "phase": phase,
		"gust": doy == wind_doy, "announced": doy >= wind_doy,
		"wind_doy": wind_doy, "open_doy": open_doy,
		"wind_day": dates.wind_day, "open_day": dates.open_day,
		"open_minute": OPEN_MINUTE, "close_minute": CLOSE_MINUTE,
		"snack_minute": SNACK_MINUTE, "snack_close_minute": SNACK_CLOSE_MINUTE,
		"open_label": doy_label(open_doy),
	}

# ----- 紀錄 -----
static func _blank_year() -> Dictionary:
	return {"sign": false, "ropes": [false, false, false], "vane": false, "spins": 0, "done_minute": -1, "snack": 0, "helpers": 0}

static func _blank_log() -> Dictionary:
	return {"sign": false, "ropes": 0, "vane": false, "snack": false, "watch": false}

static func _year_entry_valid(entry: Variant) -> bool:
	if not entry is Dictionary or (entry as Dictionary).size() != 7:return false
	var row: Dictionary = entry
	for field: String in ["sign", "ropes", "vane", "spins", "done_minute", "snack", "helpers"]:
		if not row.has(field):return false
	if not row.sign is bool or not row.vane is bool:return false
	if not row.ropes is Array or (row.ropes as Array).size() != ROPE_COUNT:return false
	for rope: Variant in row.ropes:
		if not rope is bool:return false
	return _is_int(row.spins, 0, VANE_SPIN_CAP) and _is_int(row.done_minute, -1, DAY_MINUTES - 1) \
		and _is_int(row.snack, 0, MAX_ACTORS) and _is_int(row.helpers, 0, MAX_ACTORS)

static func _log_entry_valid(entry: Variant) -> bool:
	if not entry is Dictionary or (entry as Dictionary).size() != 5:return false
	var row: Dictionary = entry
	for field: String in ["sign", "ropes", "vane", "snack", "watch"]:
		if not row.has(field):return false
	return row.sign is bool and row.vane is bool and row.snack is bool and row.watch is bool and _is_int(row.ropes, 0, ROPE_COUNT)

static func _year_key_valid(key: Variant) -> bool:
	if not key is String:return false
	var text: String = key
	return text.is_valid_int() and str(int(text)) == text and int(text) >= 1 and int(text) <= MAX_YEAR

static func valid(raw: Variant) -> bool:
	if not raw is Dictionary:return false
	var record: Dictionary = raw
	for key: Variant in record.keys():
		if not (key is String and (key == "years" or key == "log")):return false
	if record.has("years"):
		if not record.years is Dictionary or (record.years as Dictionary).size() > MAX_YEARS:return false
		for year_key: Variant in (record.years as Dictionary).keys():
			if not _year_key_valid(year_key) or not _year_entry_valid(record.years[year_key]):return false
	if record.has("log"):
		if not record.log is Dictionary or (record.log as Dictionary).size() > MAX_ACTORS:return false
		for actor: Variant in (record.log as Dictionary).keys():
			if not actor is String or String(actor).is_empty() or String(actor).length() > MAX_ACTOR_LEN:return false
			var years: Variant = record.log[actor]
			if not years is Dictionary or (years as Dictionary).size() > MAX_YEARS:return false
			for year_key: Variant in (years as Dictionary).keys():
				if not _year_key_valid(year_key) or not _log_entry_valid(years[year_key]):return false
	return true

## 以下讀取函式只接受已 valid() 的紀錄（或 _normalize 過的副本）。
static func _year_entry(raw: Dictionary, year: int) -> Dictionary:
	var years: Variant = raw.get("years", {})
	if years is Dictionary and (years as Dictionary).has(str(year)):
		var row: Dictionary = (years as Dictionary)[str(year)]
		var ropes: Array = []
		for rope: Variant in row.ropes:ropes.append(bool(rope))
		return {"sign": bool(row.sign), "ropes": ropes, "vane": bool(row.vane), "spins": int(row.spins),
			"done_minute": int(row.done_minute), "snack": int(row.snack), "helpers": int(row.helpers)}
	return _blank_year()

static func _log_entry(raw: Dictionary, actor: String, year: int) -> Dictionary:
	var ledger: Variant = raw.get("log", {})
	if ledger is Dictionary and (ledger as Dictionary).has(actor):
		var years: Dictionary = (ledger as Dictionary)[actor]
		if years.has(str(year)):
			var row: Dictionary = years[str(year)]
			return {"sign": bool(row.sign), "ropes": int(row.ropes), "vane": bool(row.vane), "snack": bool(row.snack), "watch": bool(row.watch)}
	return _blank_log()

static func _complete(entry: Dictionary) -> bool:
	if not entry.sign or not entry.vane:return false
	for rope: Variant in entry.ropes:
		if not rope:return false
	return true

## 三項工作（招牌、全部繩具、風向標）還差幾項。
static func _remaining(entry: Dictionary) -> int:
	var left: int = 0
	if not entry.sign:left += 1
	if not entry.vane:left += 1
	for rope: Variant in entry.ropes:
		if not rope:
			left += 1
			break
	return left

static func _has_any_flag(row: Dictionary) -> bool:
	return bool(row.sign) or int(row.ropes) > 0 or bool(row.vane) or bool(row.snack) or bool(row.watch)

## 深拷貝並把所有整數正規化為 int（JSON 重載後可能是 float）。raw 無效時回傳 {}。
static func _normalize(raw: Variant) -> Dictionary:
	var result: Dictionary = {}
	if not raw is Dictionary or not valid(raw):return result
	var record: Dictionary = raw
	if record.has("years"):
		var years: Dictionary = {}
		for year_key: String in record.years:
			years[year_key] = _year_entry(record, int(year_key))
		result["years"] = years
	if record.has("log"):
		var ledger: Dictionary = {}
		for actor: String in record.log:
			var rows: Dictionary = {}
			for year_key: String in record.log[actor]:
				rows[year_key] = _log_entry(record, actor, int(year_key))
			ledger[actor] = rows
		result["log"] = ledger
	return result

static func current_color(raw: Variant, year: int) -> String:
	if not raw is Dictionary:return COLOR_FADED
	var years: Variant = (raw as Dictionary).get("years", {})
	if not years is Dictionary:return COLOR_FADED
	var best: int = -1
	for year_key: Variant in (years as Dictionary).keys():
		if not year_key is String or not String(year_key).is_valid_int():continue
		var number: int = int(String(year_key))
		var row: Variant = (years as Dictionary)[year_key]
		if number <= year and number > best and row is Dictionary and row.get("sign", false) == true:best = number
	return year_color(best) if best >= 1 else COLOR_FADED

static func cue(event: String) -> String:
	return str(CUES.get(event, ""))

# ----- 搬運（執行期，不存檔） -----
static func expire(carry: Dictionary, now: float) -> Dictionary:
	var cal: Dictionary = calendar(now)
	var result: Dictionary = {}
	if cal.phase != "open":return result
	for actor: Variant in carry.keys():
		var held: Variant = carry[actor]
		if actor is String and held is Dictionary and _is_int(held.get("year", -1), 1, MAX_YEAR) and int(held.year) == int(cal.year) and _is_int(held.get("rope", -1), 0, ROPE_COUNT - 1):
			result[actor] = {"rope": int(held.rope), "year": int(held.year)}
	return result

static func release(carry: Dictionary, actor: String) -> Dictionary:
	var result: Dictionary = carry.duplicate(true)
	result.erase(actor)
	return result

static func _carried_by(carry: Dictionary, rope: int) -> String:
	for actor: Variant in carry.keys():
		if int((carry[actor] as Dictionary).get("rope", -1)) == rope:return String(actor)
	return ""

# ----- apply -----
static func _fail(raw: Variant, carry: Dictionary, year: int, message: String) -> Dictionary:
	var kept: Dictionary = (raw as Dictionary).duplicate(true) if raw is Dictionary else {}
	return {"ok": false, "message": message, "state": kept, "carry": carry.duplicate(true), "event": "", "year": year}

static func _same(raw: Variant, carry: Dictionary, year: int, message: String, event: String) -> Dictionary:
	var kept: Dictionary = (raw as Dictionary).duplicate(true) if raw is Dictionary else {}
	return {"ok": true, "message": message, "state": kept, "carry": carry, "event": event, "year": year}

static func _closed_message(cal: Dictionary) -> String:
	match str(cal.phase):
		"gust":return TEXT.gust
		"waiting":return TEXT.waiting % _open_day_number(int(cal.open_doy))
		"upcoming":return TEXT.upcoming
	return TEXT.not_open

static func apply(raw: Variant, carry: Dictionary, actor: String, verb: String, arg: String, now: float) -> Dictionary:
	var cal: Dictionary = calendar(now)
	var year: int = cal.year
	var live: Dictionary = expire(carry, now)
	if not valid(raw):return _fail(raw, live, year, BAD_RECORD)
	if actor.is_empty() or actor.length() > MAX_ACTOR_LEN:return _fail(raw, live, year, BAD_ACTOR)
	if not VERBS.has(verb):return _fail(raw, live, year, BAD_REQUEST)
	if year > MAX_YEAR:return _fail(raw, live, year, BAD_RECORD)
	var state: Dictionary = _normalize(raw)
	var phase: String = cal.phase
	var minute: int = cal.minute
	var entry: Dictionary = _year_entry(state, year)
	var log_row: Dictionary = _log_entry(state, actor, year)
	var ledger: Dictionary = state.get("log", {})
	var had_work: bool = bool(log_row.sign) or int(log_row.ropes) > 0 or bool(log_row.vane)
	var works: bool = phase == "open"
	var shed: bool = phase == "open" or phase == "closing"
	var event := ""
	var message := ""
	if verb == "rope_drop":
		var had: bool = live.has(actor)
		live.erase(actor)
		return _same(raw, live, year, MSG.rope_drop if had else MSG.rope_drop_none, "rope_drop")
	if verb != "rope_take" and not ledger.has(actor) and ledger.size() >= MAX_ACTORS:return _fail(raw, live, year, FULL)
	if verb == "watch":
		if not shed:return _fail(raw, live, year, _closed_message(cal))
		log_row["watch"] = true
		event = "watch"
		message = MSG.watch
	elif verb == "snack":
		if not shed:return _fail(raw, live, year, _closed_message(cal))
		if not _complete(entry):return _fail(raw, live, year, TEXT.snack_wait % _remaining(entry))
		if minute < SNACK_MINUTE:return _fail(raw, live, year, TEXT.snack_early)
		if log_row.snack:return _same(raw, live, year, TEXT.snack_done, "snack_again")
		log_row["snack"] = true
		entry["snack"] = mini(int(entry.snack) + 1, MAX_ACTORS)
		event = "snack"
		message = SNACK_LINES[posmod(year - 1, SNACK_LINES.size())][0]
	else:
		if not works:return _fail(raw, live, year, _closed_message(cal))
		if verb == "sign":
			if entry.sign:return _fail(raw, live, year, TEXT.sign_done)
			entry["sign"] = true
			log_row["sign"] = true
			event = "sign"
			message = MSG.sign
		elif verb == "rope_take":
			if not arg.is_valid_int() or str(int(arg)) != arg or int(arg) < 0 or int(arg) >= ROPE_COUNT:return _fail(raw, live, year, BAD_REQUEST)
			var index: int = int(arg)
			if live.has(actor):return _fail(raw, live, year, TEXT.carrying)
			if entry.ropes[index] or _carried_by(live, index) != "":return _fail(raw, live, year, TEXT.rope_gone)
			live[actor] = {"rope": index, "year": year}
			return _same(raw, live, year, MSG.rope_take, "rope_take")
		elif verb == "rope_set":
			if not live.has(actor):return _fail(raw, live, year, TEXT.no_rope)
			var set_index: int = int((live[actor] as Dictionary).rope)
			if entry.ropes[set_index]:
				live.erase(actor)
				return _fail(raw, live, year, TEXT.rope_gone)
			entry.ropes[set_index] = true
			log_row["ropes"] = mini(int(log_row.ropes) + 1, ROPE_COUNT)
			live.erase(actor)
			event = "rope_set"
			message = MSG.rope_set
		elif verb == "vane":
			entry["vane"] = true
			entry["spins"] = mini(int(entry.spins) + 1, VANE_SPIN_CAP)
			log_row["vane"] = true
			event = "vane"
			message = MSG.vane
		else:
			return _fail(raw, live, year, BAD_REQUEST)
	var contributed: bool = bool(log_row.sign) or int(log_row.ropes) > 0 or bool(log_row.vane)
	if contributed and not had_work:entry["helpers"] = mini(int(entry.helpers) + 1, MAX_ACTORS)
	if _complete(entry) and int(entry.done_minute) < 0:entry["done_minute"] = minute
	var years: Dictionary = state.get("years", {})
	if verb != "watch" or years.has(str(year)):years[str(year)] = entry
	_trim(years)
	state["years"] = years
	var rows: Dictionary = ledger.get(actor, {})
	rows[str(year)] = log_row
	_trim(rows)
	ledger[actor] = rows
	state["log"] = ledger
	return {"ok": true, "message": message, "state": state, "carry": live, "event": event, "year": year}

static func _trim(rows: Dictionary) -> void:
	while rows.size() > MAX_YEARS:
		var oldest: int = 1 << 60
		for key: Variant in rows.keys():oldest = mini(oldest, int(String(key)))
		rows.erase(str(oldest))

# ----- 場地 -----
## 每個點依序取第一個沒被擺設／作物／森林／屋頂／地面物占用、且 blocked 不擋的格子；否則用 SITE_FALLBACK。
static func sites(src: Dictionary, blocked: Callable = Callable()) -> Dictionary:
	var result: Dictionary = {}
	for site: String in SITE_IDS:
		var chosen: Vector2i = SITE_FALLBACK[site]
		for cell: Vector2i in SITE_CANDIDATES[site]:
			var tile: String = "%d,%d" % [cell.x, cell.y]
			var occupied := false
			for layer: String in ["objects", "crops", "forest", "roofs", "ground"]:
				var rows: Variant = src.get(layer, {})
				if rows is Dictionary and (rows as Dictionary).has(tile):
					occupied = true
					break
			if occupied or (blocked.is_valid() and bool(blocked.call(cell))):continue
			chosen = cell
			break
		result[site] = chosen
	return result

# ----- 視圖 -----
static func _site_array(cells: Dictionary) -> Dictionary:
	var result: Dictionary = {}
	for site: Variant in cells.keys():
		var cell: Vector2i = cells[site]
		result[str(site)] = [cell.x, cell.y]
	return result

static func public_view(raw: Variant, carry: Dictionary, now: float, site_cells: Dictionary) -> Dictionary:
	var cal: Dictionary = calendar(now)
	var year: int = cal.year
	var phase: String = cal.phase
	var state: Dictionary = _normalize(raw)
	var live: Dictionary = expire(carry, now)
	var entry: Dictionary = _year_entry(state, year)
	var active: bool = phase in ["gust", "waiting", "open", "closing"]
	var ropes: Array = []
	for index in range(ROPE_COUNT):
		if not active:ropes.append("none")
		elif entry.ropes[index]:ropes.append("stowed")
		elif _carried_by(live, index) != "":ropes.append("carried")
		else:ropes.append("ground")
	var complete: bool = _complete(entry)
	var years: Dictionary = state.get("years", {})
	var past: Array = []
	for key: String in years.keys():
		if int(key) < year:past.append(int(key))
	past.sort()
	past.reverse()
	var history: Array = []
	for number: int in past:
		if history.size() >= MAX_HISTORY_ROWS:break
		var row: Dictionary = _year_entry(state, number)
		history.append({"year": number, "color": current_color(state, number), "snack_count": int(row.snack), "helpers": int(row.helpers), "complete": _complete(row)})
	return {
		"year": year, "phase": phase, "minute": cal.minute, "gust": cal.gust, "announced": cal.announced,
		"open_label": cal.open_label, "wind_doy": cal.wind_doy, "open_doy": cal.open_doy,
		"wind_day": cal.wind_day, "open_day": cal.open_day,
		"open_minute": OPEN_MINUTE, "close_minute": CLOSE_MINUTE,
		"snack_minute": SNACK_MINUTE, "snack_close_minute": SNACK_CLOSE_MINUTE,
		"sites": _site_array(site_cells),
		"sign": {"done": entry.sign, "tilted": active and not entry.sign, "color": current_color(state, year)},
		"ropes": ropes,
		"vane": {"done": entry.vane, "spins": int(entry.spins)},
		"complete": complete,
		"snack": complete and (phase == "open" or phase == "closing") and int(cal.minute) >= SNACK_MINUTE,
		"snack_count": int(entry.snack), "helpers": int(entry.helpers),
		"pennants": phase == "open" or phase == "closing",
		"history": history,
	}

static func view(raw: Variant, carry: Dictionary, actor: String, now: float) -> Dictionary:
	var cal: Dictionary = calendar(now)
	var year: int = cal.year
	var phase: String = cal.phase
	var state: Dictionary = _normalize(raw)
	var live: Dictionary = expire(carry, now)
	var entry: Dictionary = _year_entry(state, year)
	var carrying: int = int((live[actor] as Dictionary).rope) if live.has(actor) else -1
	var logs: Dictionary = (state.get("log", {}) as Dictionary).get(actor, {})
	var numbers: Array = []
	for key: String in logs.keys():numbers.append(int(key))
	numbers.sort()
	numbers.reverse()
	var journal: Array = []
	for number: int in numbers:
		var row: Dictionary = _log_entry(state, actor, number)
		if not _has_any_flag(row):continue
		journal.append({"year": number, "sign": row.sign, "ropes": row.ropes, "vane": row.vane, "snack": row.snack,
			"watch": row.watch, "color": current_color(state, number), "complete": _complete(_year_entry(state, number))})
	var mine: Dictionary = _log_entry(state, actor, year)
	var open_now: bool = phase == "open"
	var shed: bool = open_now or phase == "closing"
	var free_coil := false
	for index in range(ROPE_COUNT):
		if not entry.ropes[index] and _carried_by(live, index) == "":free_coil = true
	return {
		"year": year, "phase": phase, "carrying": carrying,
		"this_year": mine if _has_any_flag(mine) else {},
		"journal": journal, "unlocked": not journal.is_empty(),
		"can": {
			"sign": open_now and not entry.sign,
			"rope_take": open_now and carrying < 0 and free_coil,
			"rope_set": open_now and carrying >= 0,
			"vane": open_now,
			"snack": shed and _complete(entry) and int(cal.minute) >= SNACK_MINUTE,
			"watch": shed,
		},
	}
