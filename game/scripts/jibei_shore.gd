extends RefCounted
## 第 19 章・退潮祭：澎湖・吉貝的縮編海岸（遊戲原創、地景縮時，不是實際地形或港口設施）。
## 純地形資料：不讀檔、不看時鐘、不用亂數。小石滬日的規則在 jibei_weir_day.gd。
##
## 版面（80×60 區域內，其餘全是海）：
##   PIER  西側木棧橋 x5..8, y25（接到港口站牌）
##   DRY   乾岸聚落 x9..22, y19..30（港口站牌、公告板、岸邊石滬模型）
##   SAND  退潮沙灘 x23..42, y24..30（三處石滬觀察點，y=27 整列可走）
## 只有站牌、公告板與模型台擋路；觀察點本身可以站上去，不放任意障礙物。
## 整區保留給公共活動：不可施工、沒有採集資源。

const REGION:="jibei"
const NAME:="澎湖・吉貝退潮海岸"
const HARBOR:=Vector2i(12,25)
const ARRIVAL:=Vector2(13.5,25.5)
const BOARD:=Vector2i(17,24)
const MODEL:=Vector2i(19,21)
const STOPS:=[Vector2i(23,27),Vector2i(31,27),Vector2i(39,27)]
const STOP_LABELS:=["北灘石滬","中灘石滬","東灘石滬"]
const PIER:=Rect2i(5,25,4,1)
const DRY:=Rect2i(9,19,14,12)
const SAND:=Rect2i(23,24,20,7)
## 觀察列：港口到最東石滬的整列 y=27 保證可走。
const FIELD_ROW:=27
const BOUNDS:=Rect2i(5,19,38,12)
## 實景參考點（北澎湖吉貝嶼一帶，約 119.60E, 23.74N）；只用於臺灣總圖標點。
const LONLAT:=Vector2(119.60,23.74)
const PROPS:=[HARBOR,BOARD,MODEL]

static func pier(p:Vector2i)->bool:
	return PIER.has_point(p)

static func dry(p:Vector2i)->bool:
	if not DRY.has_point(p):return false
	match p.y:
		19:return p.x>=12 and p.x<=20
		20:return p.x>=10
		29:return p.x>=10
		30:return p.x>=12 and p.x<=21
	return true

static func sand(p:Vector2i)->bool:
	if not SAND.has_point(p):return false
	var tips:=[38,41,42,42,41,40,38]
	return p.x<=tips[p.y-SAND.position.y]

static func land(p:Vector2i)->bool:
	return pier(p) or dry(p) or sand(p)

static func water(p:Vector2i)->bool:
	return not land(p)

## 不能走入：海面與三個固定設施（站牌、公告板、模型台）。
static func blocked(p:Vector2i)->bool:
	return not land(p) or p in PROPS

## 觀察點編號（0..2），不是觀察點回傳 -1。
static func stop_index(p:Vector2i)->int:
	return STOPS.find(p)

## 公共保留：整區不可施工。
static func protected(_p:Vector2i)->bool:
	return true
