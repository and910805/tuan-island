extends RefCounted
## 第 19 章・嘉義東石漁港（第一階段）：固定、可走的縮編漁港。純地形與文字資料：沒有節點、狀態、亂數或美術。
## Cells are Vector2i; every query also accepts a Vector2 world position (floored to a cell).
##
## 版面（x 向右、y 向下）：
##   西側 x<20 是海水，只有 PIER 棧橋（x15..21, y23..25）伸進水裡，站牌在棧橋東端（21,24）。
##   岸區 DRY x20..43, y15..32，扣除潮水、工作棚和港務小屋底座；
##   南面是進出走道。站牌兩側可繞過，主巷不被棚屋截斷。
##   三個互動點：觀景船（棧橋上）、工作棚（巷道上）、蚵架（棚右側）。
## 整區是公共保留：不可施工、沒有採集資源。第一階段沒有任何存檔狀態：存檔只有一層空的 regions["dongshi"]。

const REGION := "dongshi"
const NAME := "嘉義・東石漁港"
const BOUNDS := Rect2i(12, 14, 33, 21)
const DRY := Rect2i(20, 15, 24, 18)
const PIER := Rect2i(15, 23, 7, 3)
const STATION := Vector2i(21, 24)
const ARRIVAL := Vector2(22.5, 24.5)
const POINT_PREFIX := "dongshi:"
const REACH := 2.6

## 臺灣總圖上的簡化標點（約 120.14E, 23.45N，嘉義縣東石鄉一帶）。這不是精確座標：
## 漁港地景是遊戲縮編，沒有重現實際碼頭、船席或設施位置。旅圖與區域圖都標示為簡化的遊戲地圖。
const LONLAT := Vector2(120.135835, 23.448828)

## 歷史說明的參考頁（農業部農糧署「蚵仔」相關頁）。只是選用連結，遊戲流程不依賴它。
const CITATION := "https://fae.moa.gov.tw/map/food_item.php?local_id=178&type=AS02"
const CITATION_LABEL := "延伸閱讀（外部網頁）"

const LANE := Rect2i(20, 23, 24, 3)        # 主東西巷 y23..25（繪製用；整列可走）
const SHELTER := Rect2i(28, 18, 6, 4)
const HUT := Rect2i(23, 16, 3, 2)
const DISPLAY_RACK := Rect2i(34, 21, 3, 1)
const SOLID_PROPS := [STATION,Vector2i(27,22),Vector2i(33,22),Vector2i(19,23),
	Vector2i(15,23),Vector2i(15,25),Vector2i(19,25),Vector2i(30,29),Vector2i(24,28)]
const AISLE := Rect2i(28, 22, 6, 1)        # 市集棚南面走道（y22，緊貼底座下緣）

const SITES := {
	"boat": Vector2i(17, 24),
	"shed": Vector2i(30, 23),
	"racks": Vector2i(35, 22),
}
## 閱讀順序（階段步驟）：觀景船 → 蚵架（搭棚與串蚵的由來）→ 工作棚。
const ORDER := ["boat", "racks", "shed"]
const LABELS := {
	"boat": "觀景船",
	"shed": "工作棚",
	"racks": "竹製蚵架",
}

const CASE := {
	"boat": {
		"label": "觀景船",
		"title": "棧橋邊的船",
		"text": "漁船靠棧橋歇著，帆繩一晃，船頭就輕輕碰一下水。從這裡看出去，可以數數海面上有幾座蚵架。",
		"next": "沿棧橋往東，去看岸上的竹製蚵架。",
	},
	"racks": {
		"label": "竹製蚵架",
		"title": "搭棚與串蚵",
		"text": "蚵農把舊蚵殼鑽孔、穿繩，再把蚵串掛到孟宗竹搭成的棚架上。蚵苗就有地方附著了。",
		"next": "隔壁工作棚有剛洗好的空殼。",
	},
	"shed": {
		"label": "工作棚",
		"title": "工作棚",
		"text": "棚裡曬著一籃空殼，繩線和竹條分別靠牆放好。就算午後下雨，屋簷底下也有地方坐著穿蚵串。",
		"next": "想回北門時，可沿港邊小路回漁港站牌。",
	},
}

static func cell(p) -> Vector2i:
	if p is Vector2i:
		return p
	return Vector2i(floori(p.x), floori(p.y))

static func pier(p) -> bool:
	return PIER.has_point(cell(p))

static func shoal_depth(y:int) -> int:
	if y>=22 and y<=26:return 0
	return maxi(0,floori(1.2+1.3*sin(float(y)*0.62+0.8)))

static func tide_line(x:int) -> int:
	return 31+roundi(0.9*sin(float(x)*0.31+2.0))

## Bare ground before fixed solid structures are subtracted.
static func land(p) -> bool:
	var c := cell(p)
	return PIER.has_point(c) or (DRY.has_point(c) and c.x>=DRY.position.x+shoal_depth(c.y) and c.y<tide_line(c.x))

static func water(p) -> bool:
	var c := cell(p)
	return not land(c) and (c.x<DRY.position.x or c.y>=tide_line(c.x) or DRY.has_point(c))

static func blocked(p) -> bool:
	var c := cell(p)
	return not land(c) or SHELTER.has_point(c) or HUT.has_point(c) or DISPLAY_RACK.has_point(c) or c in SOLID_PROPS

## 整個漁港都是公共區域：不可施工。
static func protected(_p) -> bool:
	return true

## 市集棚底座正南的走道（繪製用）。
static func terrace(p) -> bool:
	return AISLE.has_point(cell(p))

## 站在位置附近可互動的點：{POINT_PREFIX+site: 格子中心}。
static func points(position: Vector2) -> Dictionary:
	var out := {}
	for key in SITES:
		var center := Vector2(SITES[key]) + Vector2(0.5, 0.5)
		if position.distance_squared_to(center) <= REACH * REACH:
			out[POINT_PREFIX + key] = center
	return out

## 文字內容的深拷貝；不存在的站點回傳空字典。
static func copy(site: String) -> Dictionary:
	return CASE[site].duplicate(true) if CASE.has(site) else {}
