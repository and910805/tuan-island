extends RefCounted
## 原創縮編「三義・水美木雕街」（苗栗）日常地圖：純資料（無節點、無檔案、無時鐘、無亂數）。
##
## 只和南寮漁港以「山線公車」互通（Transit.SANYI_*）：南寮出發沿用既有苗栗苑裡外出的開放條件
## （野餐後＋茶陶線 tea_open），不看任何節慶是否進行中；回程一律只回南寮。
## 規則模組（三義木紋工坊日，另檔 sanyi_wood_grain_day.gd）未接上前，三個地標只提供短問候與地圖導引。
##
## 版面（80x60 格，可走範圍 BOUNDS）：
##   y 28–30  主街（鋪石，東西貫穿，從西端站牌一路到東端）
##   y 26–27  北側騎樓前庭（鋪石）；y 31–32 南側前庭（鋪石）
##   x 26–27  北側木料小巷（鋪木）通到後坡
##   BUILDINGS 是實心店屋（含木紋工坊 WORKSHOP），PROPS 是實心街道擺設（只放在草地上）。
##   SITES 三個地標本身實心；玩家站在旁邊的鋪面上互動（REACH 內）。

const REGION:="sanyi"
const REGION_NAME:="三義・水美木雕街"
const GRID_SIZE:=Vector2i(80,60)
const BOUNDS:=Rect2i(12,16,50,26)
const STATION:=Vector2i(15,27)
const ARRIVAL:=Vector2(15.5,28.5)
const STATION_ID:="bus"
const STATION_NAME:="木雕街站牌"
const STATION_LABEL:="木雕街站牌・回南寮"
const POINT_PREFIX:="sanyi:"
const REACH:=2.4
const LONLAT:=Vector2(120.88,24.30)   # 三義一帶的簡化標點（旅圖上略往東南挪，避開苑裡標籤與新社點）；不是精確座標

const SITE_ORDER:=["guide","workshop","rack"]
const SITES:={
	"guide":Vector2i(21,27),
	"workshop":Vector2i(33,26),
	"rack":Vector2i(44,27),
}
const SITE_LABELS:={
	"guide":"木雕街導覽牌",
	"workshop":"木紋工坊",
	"rack":"窗牌展示架",
}

const STREET:=Rect2i(12,28,50,3)
const PLAZAS:=[Rect2i(14,26,45,2),Rect2i(18,31,39,2)]
const LANE:=Rect2i(26,17,2,9)
const WORKSHOP:=Rect2i(29,19,9,7)
const BUILDINGS:=[
	Rect2i(18,20,7,6),WORKSHOP,Rect2i(41,20,7,6),Rect2i(51,20,8,6),
	Rect2i(22,33,7,6),Rect2i(33,34,8,5),Rect2i(46,33,7,6),
]
## 實心街道擺設（木雕、盆栽樹、長椅），全部放在草地上，不擋主街與前庭。
const PROPS:={
	Vector2i(16,23):"planter",
	Vector2i(39,22):"carving",
	Vector2i(49,22):"tree",
	Vector2i(30,36):"carving",
	Vector2i(43,36):"bench",
	Vector2i(57,36):"tree",
	Vector2i(14,35):"bench",
}

static func tile(cell:Vector2i)->String:
	if not BOUNDS.has_point(cell):return "out"
	for building:Rect2i in BUILDINGS:
		if building.has_point(cell):return "building"
	if STREET.has_point(cell):return "street"
	for plaza:Rect2i in PLAZAS:
		if plaza.has_point(cell):return "plaza"
	if LANE.has_point(cell):return "lane"
	return "grass"

static func paved(cell:Vector2i)->bool:
	return tile(cell) in ["street","plaza","lane"]

## 可站的地面：範圍內扣掉店屋。擺設與地標另由 blocked() 擋住。
static func land(cell:Vector2i)->bool:
	return tile(cell) not in ["out","building"]

static func blocked(cell:Vector2i)->bool:
	return not land(cell) or SITES.values().has(cell) or PROPS.has(cell)

static func building_of(cell:Vector2i)->int:
	for index in BUILDINGS.size():
		if (BUILDINGS[index] as Rect2i).has_point(cell):return index
	return -1

## 地標旁的站立格（不在地標上、可站、在 REACH 內）：給地圖導引與測試用。
static func approach(site:String)->Vector2i:
	var cell:Vector2i=SITES.get(site,Vector2i(-1,-1))
	for offset:Vector2i in [Vector2i.DOWN,Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP]:
		if not blocked(cell+offset):return cell+offset
	return Vector2i(-1,-1)
