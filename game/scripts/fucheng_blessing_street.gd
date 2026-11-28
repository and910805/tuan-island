extends RefCounted
## 原創縮編「臺南・五條港小街」日常地圖：純資料（無節點、無檔案、無時鐘、無亂數）。
##
## 只和麻豆柚園以「府城公車」互通（Transit.FUCHENG_*）：麻豆出發沿用麻豆本身的外出條件
## （野餐後＋鹽田來信 salt_open，逐人判斷），不看任何節慶是否進行中；回程一律只回麻豆。
## 平日四個地標提供短問候和地圖導引。七夕使用相同的地標，主持人另循石板巷赴會。
##
## 版面（80x60 格，可走範圍 BOUNDS）：
##   y 28–30  石板巷（東西貫穿，從西端站牌一路到東端）
##   y 26–27  北側紅磚騎樓前庭；y 31–32 南側紅磚前庭
##   x 30–31  北側紅磚窄巷（通到後巷）
##   y 38–39  南緣舊港道（石砌水道，不可走；只畫不釣魚）
##   BUILDINGS 是實心紅磚店屋，PROPS 是實心街道擺設（只放在草地上）。
##   SITES 四個地標本身實心；玩家站在旁邊的鋪面上互動（REACH 內）。

const REGION:="fucheng"
const REGION_NAME:="臺南・五條港小街"
const GRID_SIZE:=Vector2i(80,60)
const BOUNDS:=Rect2i(12,17,44,23)
const STATION:=Vector2i(15,27)
const ARRIVAL:=Vector2(15.5,28.5)
const STATION_ID:="bus"
const STATION_NAME:="五條港站牌"
const STATION_LABEL:="五條港站牌・回麻豆"
const POINT_PREFIX:="fucheng:"
const REACH:=2.4
## 以五條港的水仙宮一帶取近似座標，遊戲街區另行縮編。
const LONLAT:=Vector2(120.198,22.997)

const SITE_ORDER:=["guide","paper","tea","stage"]
const SITES:={
	"guide":Vector2i(22,27),
	"paper":Vector2i(27,27),
	"tea":Vector2i(36,27),
	"stage":Vector2i(44,31),
}
const SITE_LABELS:={
	"guide":"小街導覽牌",
	"paper":"紙藝攤",
	"tea":"街角茶攤",
	"stage":"巷口小舞台",
}

const LANE:=Rect2i(12,28,42,3)
const FORECOURTS:=[Rect2i(14,26,38,2),Rect2i(17,31,36,2)]
const ALLEY:=Rect2i(30,18,2,8)
const CANAL:=Rect2i(12,38,44,2)
const BUILDINGS:=[
	Rect2i(16,20,6,6),Rect2i(23,20,6,6),Rect2i(33,20,7,6),Rect2i(42,20,8,6),
	Rect2i(20,34,6,4),Rect2i(35,34,6,4),Rect2i(46,34,6,4),
]
## 實心街道擺設（花台、路燈、樹、長椅），全部放在草地上，不擋石板巷與前庭。
const PROPS:={
	Vector2i(14,23):"planter",
	Vector2i(29,23):"lamp",
	Vector2i(40,23):"lamp",
	Vector2i(52,23):"tree",
	Vector2i(17,35):"bench",
	Vector2i(29,35):"planter",
	Vector2i(31,36):"bench",
	Vector2i(43,35):"lamp",
	Vector2i(54,35):"tree",
}

## 地面種類："out" / "building" / "canal" / "lane"（石板）/ "brick"（紅磚前庭）/ "alley"（紅磚窄巷）/ "grass"。
static func tile(cell:Vector2i)->String:
	if not BOUNDS.has_point(cell):return "out"
	for building:Rect2i in BUILDINGS:
		if building.has_point(cell):return "building"
	if CANAL.has_point(cell):return "canal"
	if LANE.has_point(cell):return "lane"
	for court:Rect2i in FORECOURTS:
		if court.has_point(cell):return "brick"
	if ALLEY.has_point(cell):return "alley"
	return "grass"

static func paved(cell:Vector2i)->bool:
	return tile(cell) in ["lane","brick","alley"]

## 可站的地面：範圍內扣掉店屋與舊港道。擺設與地標另由 blocked() 擋住。
static func land(cell:Vector2i)->bool:
	return tile(cell) not in ["out","building","canal"]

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

## 互動點：{POINT_PREFIX+site: 格子中心}，只回傳 REACH 內的地標（名牌與 E 的對象一致）。站牌不在這裡處理。
static func points(position:Vector2)->Dictionary:
	var out:={}
	for site:String in SITE_ORDER:
		var center:=Vector2(SITES[site])+Vector2(0.5,0.5)
		if position.distance_to(center)<=REACH:out[POINT_PREFIX+site]=center
	return out
