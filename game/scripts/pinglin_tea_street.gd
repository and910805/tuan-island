extends RefCounted
## 新北・坪林茶街：由貓空搭山路公車抵達的固定、可走小區（80x60 標準格）。純地形與文字資料：沒有節點、狀態、亂數或美術。
## Cells are Vector2i; every query also accepts a Vector2 world position (floored to a cell).
## 版面與人物為遊戲原創縮編；貓空↔坪林的山路公車只是遊戲世界裡的路線，不是真實班次。
##
## 版面（x 向右、y 向下），BOUNDS x12..58 / y13..40：
##  - 西側站牌（15,27），一條乾燥主街 y27 由站牌一路走到東邊河岸；
##  - 茶街解說板在站牌旁；
##  - 老茶行（茶舖）在街北，前面是石板茶院，院裡有泡茶長桌（brew）與分享長凳（share）；
##  - 茶行後方是三排茶欉梯田（可見地景，不可穿越，田間每排之間有繞行空隙）；
##  - 東邊是溪流，緊鄰溪的是礫石河岸，河岸盡頭可坐在茶席旁回想（memory）；
##  - 村樹零星種在草地，每處都有繞行的空隙，整區沒有死角。
## 整區是公共保留：不可施工。這個模組沒有存檔狀態。

const REGION := "pinglin"
const NAME := "新北・坪林茶街"
const SIZE := Vector2i(80, 60)
const BOUNDS := Rect2i(12, 13, 47, 28)
const STATION := Vector2i(15, 27)
const ARRIVAL := Vector2(16.5, 27.5)
const POINT_PREFIX := "pinglin:"
const REACH := 2.8
## 臺灣總圖上的簡化標點（約 121.71E, 24.94N，新北市坪林區一帶）。不是精確座標。
const LONLAT := Vector2(121.71, 24.94)
## 背包／世界繪製用的茶席物品名（圖由 pinglin_tea_street_art.gd 的 icon() 提供）。
const MAT_ITEM := "pinglin_tea_mat"

## 水：東側溪流。
const STREAM := Rect2i(50, 13, 9, 28)
const WATERS := [STREAM]

## 礫石河岸（乾地）：緊鄰溪流。
const SHORE := Rect2i(47, 13, 3, 28)

## 石板茶院：老茶行前的公共院落。
const COURTYARD := Rect2i(27, 25, 10, 5)

## 步道：主街。
const TRAILS := [
	Rect2i(16, 27, 33, 1),
]

## 建物底座（不可走）：解說板、老茶行、長凳。
const BOARD_BASE := Rect2i(18, 26, 2, 1)
const SHOP_BASE := Rect2i(29, 22, 4, 2)
const BENCH_BASE := Rect2i(34, 28, 2, 1)
const PROPS := [BOARD_BASE, SHOP_BASE, BENCH_BASE]

## 茶欉梯田（不可走的可見地景，草地上）：每排之間留一格空隙。
const TEA_ROWS := [
	Rect2i(24, 15, 14, 1), Rect2i(24, 17, 14, 1), Rect2i(24, 19, 14, 1),
]

## 村樹（不可走，只落在草地上）。
const TREES := [
	Vector2i(13, 20), Vector2i(13, 24), Vector2i(13, 31), Vector2i(13, 35), Vector2i(14, 38),
	Vector2i(16, 17), Vector2i(20, 16), Vector2i(22, 18), Vector2i(18, 38), Vector2i(20, 36),
	Vector2i(22, 34), Vector2i(41, 18), Vector2i(43, 22), Vector2i(33, 33), Vector2i(36, 36),
	Vector2i(28, 37), Vector2i(44, 34), Vector2i(44, 30), Vector2i(42, 38), Vector2i(45, 16),
]

## 互動點：依閱讀順序。
const ORDER := ["board", "brew", "share", "memory"]
const SITES := {
	"board": Vector2i(19, 27),
	"brew": Vector2i(31, 25),
	"share": Vector2i(34, 27),
	"memory": Vector2i(48, 27),
}
## 互動點編號（與 points() 回傳的鍵相同）。
const MAP := {
	"board": "pinglin:board",
	"brew": "pinglin:brew",
	"share": "pinglin:share",
	"memory": "pinglin:memory",
}
const LABELS := {
	"board": "茶街解說板",
	"brew": "老茶行泡茶桌",
	"share": "茶院分享長凳",
	"memory": "河岸茶席",
}

## 每個 ORDER 鍵一筆（同索引）。
const CASE := [
	{
		"title": "茶街解說板",
		"text": "解說板上寫著：坪林一帶山多雨多，自古種茶、製茶。這條茶街、茶行與師傅都是遊戲原創的縮編。從貓空過來的山路公車是遊戲裡的路線，不是真的班次。",
	},
	{
		"title": "老茶行泡茶桌",
		"text": "老茶行的長桌上擺著蓋碗和小杯。店裡的人說，水要慢慢注，茶要等一等，香氣才會從碗蓋邊上飄出來。",
	},
	{
		"title": "茶院分享長凳",
		"text": "石板院裡的長凳坐得下好幾個人。旅人把茶壺傳來傳去，誰也不趕時間，山霧在茶欉上慢慢移動。",
	},
	{
		"title": "河岸茶席",
		"text": "溪邊的礫石灘上鋪著一張竹編茶席，水聲很輕。這裡是公共河岸，茶席只是展示，不能在岸邊施工或採挖。",
	},
]

static func cell(p) -> Vector2i:
	if p is Vector2i:
		return p
	return Vector2i(floori(p.x), floori(p.y))

static func _in_any(c: Vector2i, rects: Array) -> bool:
	for r: Rect2i in rects:
		if r.has_point(c):
			return true
	return false

## 地形："outside" / "water" / "courtyard" / "path" / "shore" / "grass"。老茶行底座算 "courtyard"。
static func terrain(p) -> String:
	var c := cell(p)
	if not BOUNDS.has_point(c):
		return "outside"
	if _in_any(c, WATERS):
		return "water"
	if SHOP_BASE.has_point(c) or COURTYARD.has_point(c):
		return "courtyard"
	if _in_any(c, TRAILS):
		return "path"
	if SHORE.has_point(c):
		return "shore"
	return "grass"

## 乾地（尚未扣除建物、茶欉、樹與站牌）；不含水。
static func land(p) -> bool:
	var t := terrain(p)
	return t != "outside" and t != "water"

static func water(p) -> bool:
	return terrain(p) == "water"

static func blocked(p) -> bool:
	var c := cell(p)
	return not land(c) or c == STATION or c in TREES or _in_any(c, PROPS) or _in_any(c, TEA_ROWS)

## 岸邊：緊鄰水面（上下左右）的乾地。
static func bank(p) -> bool:
	var c := cell(p)
	if not land(c):
		return false
	for d in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
		if water(c + d):
			return true
	return false

## 整區都是公共風景，不可施工。
static func protected(_p) -> bool:
	return true

## ---------------------------------------------------------------- 居民（冬茶席）--
## 阿霧（主持）與阿梅（居民）的位置完全是「伺服器遊戲時間」的純函式：沒有存檔、沒有節點、沒有亂數，
## 所有訪客在同一個遊戲時刻看到同一幅畫面。日子取自 pinglin_winter_tea.gd（冬 6／7／8 日）。
##
## 時間表（分鐘 = 一天內的遊戲分鐘 0–1440；TRANSFER 分鐘用來走過去，不瞬移）：
##  - 平時、補辦日（replay，個人安靜）、收場後：站在茶行附近 REGULAR，pose "idle"。
##  - 邀請日 DOY47 13:00–18:00：沿 PREP_ROUTES 繞行並停下佈置（pose "prepare"／"walk"），18:00 前回到 REGULAR。
##  - 開場日 DOY48 06:00–12:00：再次沿路線備茶；12:00 起走到街口 GREET_AT。
##  - 開場日 12:00–16:40：站在 GREET_AT 迎客（pose "greet"）。
##  - 16:40–17:00 走向分享場，17:00–20:00 站在 GATHER_AT（pose "gather"），面向分享長凳。
##  - 20:00–20:20 走回 REGULAR，之後恢復平時。
## face：0 下、1 左、2 右、3 上（與角色圖列順序相同）。
const Weather := preload("res://scripts/weather.gd")
const WinterTea := preload("res://scripts/pinglin_winter_tea.gd")

const RESIDENT_IDS := ["awu", "amei"]
const RESIDENT_PREFIX := POINT_PREFIX + "resident:"
const RESIDENT_NAMES := {"awu": "阿霧", "amei": "阿梅"}
const RESIDENT_LOOKS := {
	"awu": {"skin": 1, "hair": 1, "shirt": 2, "pants": 0},
	"amei": {"skin": 0, "hair": 2, "shirt": 1, "pants": 2},
}
## 互動點只在訪客 2 格內出現；居民站位離泡茶桌／分享長凳中心至少 1 格，不搶站點。
const RESIDENT_REACH := 2.0
const TRANSFER := 20.0
const PACE := 2.0   ## 遊戲分鐘 / 格
const DWELL := 8.0  ## 每個停靠點停留的遊戲分鐘

const INVITE_PREP_START := 780.0
const INVITE_PREP_END := 1080.0
const OPEN_PREP_START := 360.0
const GREET_START := 720.0
const GATHER_START := float(WinterTea.SHOW_MINUTE)
const GATHER_END := float(WinterTea.CLOSE_MINUTE)

const REGULAR := {"awu": Vector2(30.5, 24.5), "amei": Vector2(28.5, 27.5)}
const REGULAR_FACE := {"awu": 0, "amei": 2}
const GREET_AT := {"awu": Vector2(27.5, 26.5), "amei": Vector2(27.5, 28.5)}
const GATHER_AT := {"awu": Vector2(33.5, 26.5), "amei": Vector2(35.5, 26.5)}
## 閉合路線；第一點即 REGULAR。每條路線的點都在可走、無建物的格子，且離 brew/share 中心 >= 1 格。
const PREP_ROUTES := {
	"awu": [Vector2(30.5, 24.5), Vector2(27.5, 24.5), Vector2(27.5, 26.5), Vector2(33.5, 26.5), Vector2(33.5, 24.5)],
	"amei": [Vector2(28.5, 27.5), Vector2(30.5, 28.5), Vector2(32.5, 28.5), Vector2(32.5, 27.5)],
}
## 小裝飾：竹編茶席鋪在分享場北側（兩人中間），杯組在開場日 17:00 前先擺在分享長凳。
const DECOR_MAT := Vector2i(34, 26)
const DECOR_MAT_FROM := 930.0 ## 邀請日這個時刻之後開始鋪（保留到開場日收場）

static func _clock(snapshot: Dictionary) -> Dictionary:
	var t: float = Weather.safe_time(snapshot.get("time", 0.0))
	return {"day": int(Weather.day_index(t)) % WinterTea.YEAR_DAYS, "minute": fmod(t, Weather.DAY_SECONDS)}

static func _face_to(d: Vector2) -> int:
	if d.length_squared() < 0.0001:
		return 0
	if absf(d.x) >= absf(d.y):
		return 2 if d.x > 0.0 else 1
	return 0 if d.y > 0.0 else 3

static func _step(at: Vector2, pose: String, face: int, stage: String) -> Dictionary:
	return {"at": at, "pose": pose, "face": face, "stage": stage}

static func _walk(from: Vector2, to: Vector2, progress: float, stage: String) -> Dictionary:
	return _step(from.lerp(to, clampf(progress, 0.0, 1.0)), "walk", _face_to(to - from), stage)

## Use the aisle along the north side of the sharing court, clear of both interaction centers.
static func _transfer(from: Vector2, to: Vector2, progress: float, stage: String) -> Dictionary:
	var cross_x := 30.5 if from.y < 26.5 and absf(from.x - 31.5) < 1.0 else from.x
	var route: Array[Vector2] = [from, Vector2(cross_x, from.y), Vector2(cross_x, 26.5), Vector2(to.x, 26.5), to]
	var total := 0.0
	for i in range(1,route.size()):
		total += route[i-1].distance_to(route[i])
	var remaining := clampf(progress,0.0,1.0) * total
	for i in range(1,route.size()):
		var distance := route[i-1].distance_to(route[i])
		if distance > 0.0 and remaining < distance:
			return _walk(route[i-1], route[i], remaining / distance, stage)
		remaining -= distance
	return _step(to, "idle", 0, stage)

## 閉合路線上第 t 分鐘（停靠 DWELL，走路 PACE 分鐘/格）。
static func _loop(id: String, t: float) -> Dictionary:
	var stops: Array = PREP_ROUTES[id]
	var count: int = stops.size()
	var cycle := 0.0
	for i in count:
		cycle += DWELL + (stops[i] as Vector2).distance_to(stops[(i + 1) % count]) * PACE
	var c := fposmod(t, cycle)
	for i in count:
		var a: Vector2 = stops[i]
		var b: Vector2 = stops[(i + 1) % count]
		var leg := a.distance_to(b) * PACE
		if c < DWELL:
			return _step(a, "prepare", _face_to(b - a), "prepare")
		c -= DWELL
		if c < leg:
			return _walk(a, b, c / leg, "prepare")
		c -= leg
	return _step(stops[0], "prepare", 0, "prepare")

## 備茶：繞路線，最後 TRANSFER 分鐘從當下位置走向 target。
static func _prep(id: String, elapsed: float, window: float, target: Vector2) -> Dictionary:
	var run := window - TRANSFER
	if elapsed < run:
		return _loop(id, elapsed)
	var from: Vector2 = _loop(id, run).at
	return _transfer(from, target, (elapsed - run) / TRANSFER, "prepare")

static func _gather_face(id: String) -> int:
	return _face_to(Vector2(SITES.share) + Vector2(0.5, 0.5) - (GATHER_AT[id] as Vector2))

static func _plan(id: String, day: int, m: float) -> Dictionary:
	var home: Vector2 = REGULAR[id]
	var regular := _step(home, "idle", int(REGULAR_FACE[id]), "regular")
	if day == WinterTea.INVITE_DAY:
		if m >= INVITE_PREP_START and m < INVITE_PREP_END:
			return _prep(id, m - INVITE_PREP_START, INVITE_PREP_END - INVITE_PREP_START, home)
	elif day == WinterTea.OPEN_DAY:
		var greet: Vector2 = GREET_AT[id]
		var gather: Vector2 = GATHER_AT[id]
		if m >= OPEN_PREP_START and m < GREET_START:
			return _prep(id, m - OPEN_PREP_START, GREET_START - OPEN_PREP_START, greet)
		if m >= GREET_START and m < GATHER_START - TRANSFER:
			return _step(greet, "greet", 1, "greet")
		if m >= GATHER_START - TRANSFER and m < GATHER_START:
			return _transfer(greet, gather, (m - (GATHER_START - TRANSFER)) / TRANSFER, "greet")
		if m >= GATHER_START and m < GATHER_END:
			return _step(gather, "gather", _gather_face(id), "gather")
		if m >= GATHER_END and m < GATHER_END + TRANSFER:
			return _transfer(gather, home, (m - GATHER_END) / TRANSFER, "regular")
	return regular

## 目前活動階段："regular"｜"prepare"｜"greet"｜"gather"（以阿霧為準；兩人同階段）。補辦日永遠是 "regular"。
static func stage(snapshot: Dictionary) -> String:
	var c := _clock(snapshot)
	return str(_plan("awu", int(c.day), float(c.minute)).stage)

## 兩位居民（阿霧、阿梅，順序固定）：[{id, at(格座標，腳下中心), pose, face}]。
static func residents(snapshot: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var c := _clock(snapshot)
	for id: String in RESIDENT_IDS:
		var plan := _plan(id, int(c.day), float(c.minute))
		out.append({"id": id, "at": plan.at, "pose": plan.pose, "face": plan.face})
	return out

## 訪客 position 周圍 RESIDENT_REACH 內的居民互動點：{"pinglin:resident:<id>": 中心}，供 interaction_focus 與 main 合併。
static func resident_points(snapshot: Dictionary, position: Vector2) -> Dictionary:
	var out := {}
	if not position.is_finite():
		return out
	for resident: Dictionary in residents(snapshot):
		var center: Vector2 = resident.at
		if position.distance_squared_to(center) <= RESIDENT_REACH * RESIDENT_REACH:
			out[RESIDENT_PREFIX + str(resident.id)] = center
	return out

## 場地小裝飾：[{kind:"mat"|"cups", cell:Vector2i}]。茶席墊：邀請日 DECOR_MAT_FROM 起到開場日收場；
## 杯組：開場日 09:00–17:00（17:00 起由既有茶席秀的杯組接手）。補辦日與平時沒有。
static func decor(snapshot: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var c := _clock(snapshot)
	var day: int = int(c.day)
	var m: float = float(c.minute)
	if (day == WinterTea.INVITE_DAY and m >= DECOR_MAT_FROM) or (day == WinterTea.OPEN_DAY and m < GATHER_END + TRANSFER):
		out.append({"kind": "mat", "cell": DECOR_MAT})
	if day == WinterTea.OPEN_DAY and m >= float(WinterTea.OPEN_MINUTE) and m < GATHER_START:
		out.append({"kind": "cups", "cell": SITES.share})
	return out

## 互動點：{POINT_PREFIX+key: 格子中心}，只回傳 REACH 內的點。站牌不在這裡處理。
static func points(position: Vector2) -> Dictionary:
	var out := {}
	for key in ORDER:
		var center := Vector2(SITES[key]) + Vector2(0.5, 0.5)
		if position.distance_squared_to(center) <= REACH * REACH:
			out[POINT_PREFIX + key] = center
	return out
