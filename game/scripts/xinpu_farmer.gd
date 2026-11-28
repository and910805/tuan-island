extends RefCounted
## 新埔・柿餅曬秋日的曬場農人：純確定性場地邏輯（無節點、無狀態、無亂數、無存檔、無網路）。
## 只讀公開快照：region_id 與 time（世界秒；1 秒 = 1 遊戲分鐘）。位置與台詞完全由世界分鐘、年份與天氣推出。
## 農人名字沿用 Day.farmer(year)（第 1 年阿慧、第 2 年阿明），與曆法規則不會不一致。
##
## 站位：各互動台（導覽牌、削皮台、曬架、避雨棚、分享桌）正南方 3 格；
## 與任何互動台中心至少 3 格，玩家站在農人旁邊不會同時落在其他台的 REACH 內（各台 x 間距 ≥ 8）。
## 日程（world minute，平滑直線行走，不瞬移）：
##   晴天：導覽牌 → 480–540 走向削皮台 → 660–720 走向曬架 → 1050–1080 走向分享桌（18:00 試吃）。
##   雨天：導覽牌 → 480–540 走向避雨棚 → 一直待在棚邊 → 1050–1080 走向分享桌。
##   午後陣雨（雨從白天中途開始）：從當時的位置在 RAIN_WALK 分鐘內走到避雨棚，不瞬移。

const Day := preload("res://scripts/xinpu_persimmon_day.gd")
const Weather := preload("res://scripts/weather.gd")

const POINT := "xinpu:farmer"
const NEAR := 2.6
const RAIN_WALK := 15.0
const SOUTH := Vector2i(0,3)

const GUIDE_SPOT := Day.SITE_CELLS.guide + SOUTH
const PREP_SPOT := Day.SITE_CELLS.prep + SOUTH
const RACK_SPOT := Day.SITE_CELLS.racks + SOUTH
const SHELTER_SPOT := Day.SITE_CELLS.shelter + SOUTH
const TABLE_SPOT := Day.SITE_CELLS.table + SOUTH

const WALK_START := 480.0
const TASTE_WALK := 1050.0
const PREP_LEAVE := 660.0
const RACK_ARRIVE := 720.0

const SUNNY_PATH := [
	[WALK_START, GUIDE_SPOT], [540.0, PREP_SPOT], [PREP_LEAVE, PREP_SPOT], [RACK_ARRIVE, RACK_SPOT],
	[TASTE_WALK, RACK_SPOT], [Day.SHOW_MINUTE * 1.0, TABLE_SPOT],
]
const RAIN_PATH := [
	[WALK_START, GUIDE_SPOT], [540.0, SHELTER_SPOT], [TASTE_WALK, SHELTER_SPOT], [Day.SHOW_MINUTE * 1.0, TABLE_SPOT],
]

## 每類兩句，依年份輪替（第 1 年第一句、第 2 年第二句…）。
const LINES := {
	"before": [
		"明天秋 11 日一早就開曬，我先把竹盤和曬架擦一擦。你也來幫忙削柿子吧。",
		"柿子還在等風。開曬那天記得先看公告牌上的風向，別把曬架掛錯邊。",
	],
	"prep": [
		"先挑果形端正的削皮，削得薄一點，柿子才曬得漂亮。",
		"皮要削得均勻，不然曬出來一邊軟一邊硬。慢慢來，不急。",
	],
	"rack": [
		"今天天氣好，風向對了就把竹盤掛上曬架，柿子會慢慢收糖。",
		"看，風從那邊吹來，順著風掛，柿子乾得又勻又甜。",
	],
	"shelter": [
		"下雨啦，曬架是濕的，快把柿子搬進避雨棚，別讓雨淋壞了。",
		"雨水不饒人，柿子先進棚裡，等天晴再說。來，這邊有位子。",
	],
	"tasting": [
		"昨天翻過的柿餅放涼了。來，拿一塊嚐嚐。",
		"我留了一盤曬好的長柿。來，嚐一塊，再到分享桌坐坐。",
	],
	"replay_sunny": [
		"今天補做，天氣好，一個人也慢慢來：削好、掛上曬架，就能完成。",
		"補做的日子沒人催，晴天就掛上曬架，看風向就不會錯。",
	],
	"replay_rain": [
		"今天補做又碰上雨，沒關係，柿子搬進避雨棚就行了。",
		"補做日下雨，曬架用不上，削好的柿子直接送進棚裡吧。",
	],
}


static func _clock(snapshot: Dictionary) -> Dictionary:
	var t: float = Weather.safe_time(snapshot.get("time", 0.0))
	var day_start: float = Weather.day_index(t) * float(Day.DAY_MINUTES)
	return {"time": t, "start": day_start, "minute": t - day_start}


static func _spot(c: Vector2i) -> Vector2:
	return Vector2(c) + Vector2(0.5, 0.5)


static func _along(path: Array, minute: float) -> Vector2:
	if minute <= float(path[0][0]):
		return _spot(path[0][1])
	for i in range(1, path.size()):
		var t1: float = path[i][0]
		if minute <= t1:
			var t0: float = path[i - 1][0]
			var a := _spot(path[i - 1][1])
			var b := _spot(path[i][1])
			return a.lerp(b, (minute - t0) / maxf(t1 - t0, 0.001))
	return _spot(path[path.size() - 1][1])


## 整天晴回 -1，日雨回 0，節慶陣雨則沿用天氣系統的起點。
static func _rain_onset(day_start: float) -> float:
	if Weather.rains(Weather.day_index(day_start),Day.REGION):
		return 0.0
	var onset:=float(Weather.XINPU_SHOWER_MINUTE)
	return onset if Weather.xinpu_shower(day_start+onset) else -1.0


static func _place(minute: float, onset: float) -> Vector2:
	if onset < 0.0 or minute < onset:
		return _along(SUNNY_PATH, minute)
	var wet := _along(RAIN_PATH, minute)
	if minute >= onset + RAIN_WALK:
		return wet
	return _along(SUNNY_PATH, onset).lerp(wet, (minute - onset) / RAIN_WALK)


static func _facing(from: Vector2, to: Vector2) -> String:
	var d := to - from
	if d.length() < 0.001:
		return "down"
	if absf(d.x) >= absf(d.y):
		return "right" if d.x > 0.0 else "left"
	return "down" if d.y > 0.0 else "up"


static func _pick(key: String, year: int) -> String:
	var list: Array = LINES[key]
	return String(list[posmod(year - 1, list.size())])


## 農人今天的狀態；不在新埔、或不在 invite/open/replay 階段回傳 {}。
static func visit(snapshot: Dictionary) -> Dictionary:
	if snapshot.get("region_id", "home") != Day.REGION:
		return {}
	var clock := _clock(snapshot)
	var cal: Dictionary = Day.calendar(clock["time"])
	var phase: String = cal["phase"]
	if phase != "invite" and phase != "open" and phase != "replay":
		return {}
	var year: int = int(cal["year"])
	var minute: float = clock["minute"]
	var day: int = int(Weather.day_index(clock["time"])) % Day.YEAR_DAYS
	var onset := _rain_onset(clock["start"])
	var rainy := onset >= 0.0 and minute >= onset
	var pos: Vector2
	var next: Vector2
	if day == Day.INVITE_DAY:
		pos = _spot(GUIDE_SPOT)
		next = pos
	else:
		pos = _place(minute, onset)
		next = _place(minute + 1.0, onset)
	var moving := pos.distance_to(next) > 0.001
	var role := "invite"
	var line_key := "before"
	if phase == "replay":
		role = "replay"
		line_key = "replay_rain" if rainy else "replay_sunny"
	elif phase == "open":
		if minute >= float(Day.SHOW_MINUTE):
			role = "tasting"
			line_key = "tasting"
		elif rainy:
			role = "shelter"
			line_key = "shelter"
		elif minute < RACK_ARRIVE - 30.0:
			role = "prep"
			line_key = "prep"
		else:
			role = "rack"
			line_key = "rack"
	var line := _pick(line_key, year)
	if phase=="invite" and day==Day.OPEN_FIRST:
		line="今天九點開曬。想先看看從前的曬場嗎？"
	if role == "tasting":
		line += Day.tasting_line(year)
	return {
		"cell": Vector2i(floori(pos.x), floori(pos.y)),
		"position": pos,
		"name": Day.farmer(year),
		"year": year,
		"role": role,
		"walking": moving,
		"facing": _facing(pos, next),
		"line": line,
	}


## 互動點：玩家在農人 NEAR 格內才回傳 {POINT: 農人位置}。
static func points(snapshot: Dictionary, position: Vector2) -> Dictionary:
	if not is_finite(position.x) or not is_finite(position.y):
		return {}
	var v := visit(snapshot)
	if v.is_empty():
		return {}
	var at: Vector2 = v["position"]
	if position.distance_to(at) <= NEAR:
		return {POINT: at}
	return {}
