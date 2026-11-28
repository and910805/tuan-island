extends RefCounted
## 臺南・七股濕地：七鳥節賞鳥小旅行的固定、可走小區（80x60 標準格）。純地形與文字資料：沒有節點、狀態、亂數或美術。
## Cells are Vector2i; every query also accepts a Vector2 world position (floored to a cell).
## 版面與人物為遊戲原創縮編；由北門出發的路線只是遊戲世界裡的路線，不是真實班次。
##
## 版面（x 向右、y 向下），BOUNDS x12..58 / y13..40：
##  - 西側站牌（15,27），一條乾燥主步道 y27 由站牌一路走到東邊潟湖岸；
##  - 北、南各有一大片泥灘（候鳥棲地，公共保育、封閉，不可進入），中間有水窪；
##    泥灘四周圍著蘆葦帶，蘆葦不可穿越，人只能站在蘆葦外緣的步道盡頭用望遠鏡看；
##  - 三處賞鳥點：北側支線（scope0）、南側支線（scope1）、東側支線（scope2）；
##  - 護鳥解說板在站牌旁，有屋頂的重播站（shelter）在主步道南側；
##  - 木棧平台在潟湖岸邊，面向西落的夕陽與歸巢鳥群，棧板全在乾地上，沒有走到水面上；
##  - 防風林零星種在草地，每處都有繞行的空隙，整區沒有死角。
## 整區是公共保留：不可施工。這個模組沒有存檔狀態。

const REGION := "qigu"
const NAME := "臺南・七股濕地"
const SIZE := Vector2i(80, 60)
const BOUNDS := Rect2i(12, 13, 47, 28)
const STATION := Vector2i(15, 27)
const ARRIVAL := Vector2(16.5, 27.5)
const POINT_PREFIX := "qigu:"
const REACH := 2.8
const BirdDay := preload("res://scripts/qigu_bird_day.gd")
const HOST_NAME := "阿澤"
const HOST_CELL := Vector2i(46,28)
const HOST_POINT := POINT_PREFIX+"host"
const HOST_LOOK := {"skin":1,"hair":2,"shirt":1,"pants":1}
## 臺灣總圖上的簡化標點（約 120.10E, 23.09N，臺南市七股區一帶）。不是精確座標。
const LONLAT := Vector2(120.10, 23.09)

## 水：東邊潟湖，以及泥灘中的兩處水窪。
const LAGOON := Rect2i(50, 13, 9, 28)
const POOL_N := Rect2i(34, 18, 8, 3)
const POOL_S := Rect2i(34, 34, 8, 3)
const WATERS := [LAGOON, POOL_N, POOL_S]

## 泥灘（候鳥棲地）：公共封閉，不是乾地，不可走。
const FLAT_N := Rect2i(26, 15, 22, 7)
const FLAT_S := Rect2i(26, 33, 22, 6)
const MUDFLATS := [FLAT_N, FLAT_S]

## 蘆葦帶：圍住兩片泥灘，是可見地景但不可穿越（列入 blocked）。
const REEDS := [
	Rect2i(25, 14, 24, 1), Rect2i(25, 22, 24, 1), Rect2i(25, 15, 1, 7), Rect2i(48, 15, 1, 7),
	Rect2i(25, 32, 24, 1), Rect2i(25, 39, 24, 1), Rect2i(25, 33, 1, 6), Rect2i(48, 33, 1, 6),
]

## 步道：主步道，以及北、南、東三條通往賞鳥點的短支線。
const TRAILS := [
	Rect2i(16, 27, 34, 1),
	Rect2i(30, 23, 1, 4),
	Rect2i(38, 28, 1, 4),
	Rect2i(47, 24, 1, 3),
]

## 木棧：潟湖西岸的夕陽平台（在乾地上，與水相鄰）。
const DECK := Rect2i(44, 28, 6, 3)

## 建物底座（不可走）：解說板、有屋頂的重播站。
const BOARD_BASE := Rect2i(18, 26, 2, 1)
const SHELTER_BASE := Rect2i(23, 28, 4, 2)
const PROPS := [BOARD_BASE, SHELTER_BASE]

## 防風林（不可走，只落在草地上）。
const WINDBREAK := [
	Vector2i(13, 20), Vector2i(13, 24), Vector2i(13, 31), Vector2i(13, 35), Vector2i(14, 38),
	Vector2i(16, 17), Vector2i(20, 16), Vector2i(22, 18), Vector2i(18, 38), Vector2i(20, 36),
	Vector2i(22, 34),
]

## 互動點：依閱讀順序。
const ORDER := ["board", "scope0", "scope1", "scope2", "shelter", "deck"]
const SITES := {
	"board": Vector2i(19, 27),
	"scope0": Vector2i(30, 23),
	"scope1": Vector2i(38, 31),
	"scope2": Vector2i(47, 24),
	"shelter": Vector2i(24, 27),
	"deck": Vector2i(47, 29),
}
## 互動點編號（與 points() 回傳的鍵相同）。
const MAP := {
	"board": "qigu:board",
	"scope0": "qigu:scope0",
	"scope1": "qigu:scope1",
	"scope2": "qigu:scope2",
	"shelter": "qigu:shelter",
	"deck": "qigu:deck",
}
const LABELS := {
	"board": "護鳥解說板",
	"scope0": "北灘賞鳥點",
	"scope1": "南灘賞鳥點",
	"scope2": "潟湖賞鳥點",
	"shelter": "重播小屋",
	"deck": "夕陽木棧",
}

## 每個 ORDER 鍵一筆（同索引）。
const CASE := [
	{
		"title": "護鳥解說板",
		"text": "解說板上寫著：泥灘是候鳥的餐桌與旅店，只能在步道上遠遠地看。這條路線是從北門出發的遊戲路線，不是真的班次。",
	},
	{
		"title": "北灘賞鳥點",
		"text": "步道在蘆葦前停下。望遠鏡裡，水窪邊有一排長腿的鳥低頭找食，退潮的泥灘亮晶晶的。請安靜，牠們很容易受驚。",
	},
	{
		"title": "南灘賞鳥點",
		"text": "南邊的泥灘比較寬，彎嘴的鳥在泥裡慢慢探著。蘆葦帶擋住了腳步，也替牠們擋住了人影。",
	},
	{
		"title": "潟湖賞鳥點",
		"text": "東邊潟湖的風帶著鹹味，遠處的鳥群貼著水面飛。把望遠鏡放低一點，可以看見牠們翅膀下的白羽。",
	},
	{
		"title": "重播小屋",
		"text": "有屋頂的小屋裡，牆上的小螢幕輪流重播今天看到的鳥。錯過的、飛得太快的，都能在這裡再看一次。",
	},
	{
		"title": "夕陽木棧",
		"text": "木棧貼著潟湖岸，太陽慢慢沉下去，天空染成橘紅。鳥群一批批飛回棲地，今天的七鳥節就在這一刻安靜下來。",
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

## 地形："outside" / "water" / "mudflat" / "path" / "deck" / "reeds" / "grass"。
## 解說板底座算 "grass"，重播小屋底座算 "deck"。
static func terrain(p) -> String:
	var c := cell(p)
	if not BOUNDS.has_point(c):
		return "outside"
	if _in_any(c, WATERS):
		return "water"
	if _in_any(c, MUDFLATS):
		return "mudflat"
	if SHELTER_BASE.has_point(c):
		return "deck"
	if _in_any(c, TRAILS):
		return "path"
	if DECK.has_point(c):
		return "deck"
	if _in_any(c, REEDS):
		return "reeds"
	return "grass"

## 乾地（尚未扣除建物、蘆葦、樹與站牌）；不含泥灘與水。
static func land(p) -> bool:
	var t := terrain(p)
	return t != "outside" and t != "water" and t != "mudflat"

static func water(p) -> bool:
	return terrain(p) == "water"

static func blocked(p) -> bool:
	var c := cell(p)
	return not land(c) or c == STATION or c in WINDBREAK or _in_any(c, PROPS) or _in_any(c, REEDS)

## 岸邊：緊鄰水面（上下左右）的乾地。
static func bank(p) -> bool:
	var c := cell(p)
	if not land(c):
		return false
	for d in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
		if water(c + d):
			return true
	return false

## 整區都是公共風景與保育棲地，不可施工。
static func protected(_p) -> bool:
	return true

## 互動點：{POINT_PREFIX+key: 格子中心}，只回傳 REACH 內的點。站牌不在這裡處理。
static func points(position: Vector2,snapshot:Dictionary={}) -> Dictionary:
	var out := {}
	for key in ORDER:
		var center := Vector2(SITES[key]) + Vector2(0.5, 0.5)
		if position.distance_squared_to(center) <= REACH * REACH:
			out[POINT_PREFIX + key] = center
	var host := Vector2(HOST_CELL)+Vector2(0.5,0.5)
	if host_present(snapshot) and position.distance_squared_to(host) <= 4.0:
		out[HOST_POINT]=host
	return out

static func host_present(snapshot:Dictionary) -> bool:
	var event:Dictionary=snapshot.get(BirdDay.PUBLIC_KEY,{})
	return event.get("phase")=="open" and event.get("mode")=="outdoor" and int(event.get("minute",0))>=BirdDay.SHOW_MINUTE-30

## Next actionable stop. A separate map control always lets visitors choose the dusk deck.
static func route_target(snapshot: Dictionary) -> String:
	var v: Dictionary = snapshot.get(BirdDay.VIEW_KEY, {})
	if v.get("mode") == "indoor" and (v.get("phase") in ["open","replay"] or v.get("can_claim",false)):
		return "shelter"
	if v.get("can_claim",false):
		return "board"
	if v.get("can_observe",false):
		var marks: Array = v.get("marks", [])
		var next := marks.find(false)
		if next >= 0:
			return "scope%d" % next
	if v.get("watching",false) or (v.get("mode") == "outdoor" and v.get("phase") == "open"):
		return "deck"
	return "board"

## From the signed trail, prefer following connected paths and the boardwalk.
static func walk_route(start: Vector2i, site: String) -> Array[Vector2i]:
	if not SITES.has(site) or blocked(start):
		return []
	var target: Vector2i = SITES[site]
	if on_trail(start):
		var walking := _walk_route(start,target,true)
		if not walking.is_empty():
			return walking
	return _walk_route(start,target,false)

static func on_trail(at: Vector2i) -> bool:
	return terrain(at) in ["path","deck"]

static func _walk_route(start: Vector2i, target: Vector2i, trail_only: bool) -> Array[Vector2i]:
	var path: Array[Vector2i] = []
	var goals: Array[Vector2i] = []
	if not blocked(target):
		goals.append(target)
	else:
		for d: Vector2i in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
			if not blocked(target + d):
				goals.append(target + d)
	if goals.is_empty():
		return path
	var came := {start: start}
	var queue: Array[Vector2i] = [start]
	var head := 0
	var found := Vector2i(-1, -1)
	while head < queue.size():
		var at: Vector2i = queue[head]
		head += 1
		if at in goals:
			found = at
			break
		for d: Vector2i in [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP]:
			var next := at + d
			if came.has(next) or not BOUNDS.has_point(next) or blocked(next):
				continue
			if trail_only and not on_trail(next):
				continue
			came[next] = at
			queue.append(next)
	if found == Vector2i(-1, -1):
		return path
	var step := found
	while step != start:
		path.push_front(step)
		step = came[step]
	path.push_front(start)
	return path
