extends RefCounted
## 第 20 章起手日常「渡口跑腿」（零鈴幣也能恢復的每日小工作）。
##
## 不需要任何解鎖、不收費、不耗物品：家園公告板接下（accept）→ 走到渡口邊的記號查看
## （inspect）→ 回公告板領 24 鈴幣（claim）。每個角色每個世界日只領一次；沒做完的跑腿
## 跨日仍然保留，領錢那天才算當天的額度。
##
## 純規則：不讀檔、不看現實時鐘、不用亂數；失敗時 player 完全不變（World.act 另有回復）。
##
## 存檔 player.port_errand（可省略＝今天可接）：{"day":int,"step":1..3}（兩鍵固定）
##   step 1 已接下、2 已查看（day＝接下那天，僅供參考）、3 已領錢（day＝領錢那天）。
## 本人摘要只經 Session 的 own_port_errand 送出，不進完整公開玩家資料。

const Weather=preload("res://scripts/weather.gd")
const Shipping=preload("res://scripts/shipping.gd")

const KEY:="port_errand"
const VIEW_KEY:="own_port_errand"
const ACTION:="port_errand"
const BOARD:=Vector2i(40,29)
const SITE:=Vector2i(53,30)
const POINT:="port_errand_site"
const PAY:=24
const REACH:=2.4
const BOARD_REACH:=3.2
const RECORD_KEYS:=["day","step"]

const WRONG_REGION:="渡口跑腿在家園，請回到家園再接。"
const BAD_RECORD:="渡口跑腿的紀錄無法讀取，請重新操作。"
const BAD_EXTRA:="請重新操作渡口跑腿。"
const WRONG_BOARD:="請到渡口公告板接委託或領工錢。"
const WRONG_SITE:="請到棧橋巡查點查看繫船索。"
const TOO_FAR:="再靠近一點。"
const BAD_POSITION:="位置無法確認，請重新操作。"
const ALREADY_ACCEPTED:="已有一份委託，去棧橋巡查點看看。"
const ALREADY_PAID:="今天的渡口跑腿已經領過了，明天再來。"
const NOT_ACCEPTED:="先到公告板接下渡口跑腿。"
const NOT_INSPECTED:="先去棧橋巡查點，再回公告板領工錢。"
const ALREADY_INSPECTED:="繫船索已經確認了，回公告板領工錢吧。"
const COIN_CAP:="鈴幣已達上限，先花掉一些再來。"

static func _whole(value:Variant) -> int:
	if value is int:return value
	if value is float and is_finite(value) and floorf(value)==value and absf(value)<=9007199254740992.0:return int(value)
	return -1

## JSON 讀回的整數也可以是同值的浮點整數。null＝省略。
static func valid(raw:Variant) -> bool:
	if raw==null:return true
	if not raw is Dictionary or raw.size()!=RECORD_KEYS.size():return false
	for field in RECORD_KEYS:
		if not raw.has(field):return false
	var day:=_whole(raw.day)
	var step:=_whole(raw.step)
	return day>=0 and day<=int(Weather.MAX_DAY_INDEX) and step>=1 and step<=3

static func today(time:Variant) -> int:
	return int(Weather.day_index(time))

## 本人用摘要：step 0 可接／1 已接下／2 已查看／3 今天已領。day＝目前世界日。
static func view(raw:Variant,time:float) -> Dictionary:
	var day:=today(time)
	var step:=0
	if raw is Dictionary and valid(raw):
		var kept:=_whole(raw.step)
		if kept!=3 or _whole(raw.day)>=day:step=kept
	return {"step":step,"day":day}

static func apply(player:Dictionary,at:Vector2i,extra:String,home:bool,time:float) -> Dictionary:
	if not home:return _fail(WRONG_REGION)
	if extra!="accept" and extra!="inspect" and extra!="claim":return _fail(BAD_EXTRA)
	var raw:Variant=player.get(KEY)
	if player.has(KEY) and not valid(raw):return _fail(BAD_RECORD)
	var inspect:=extra=="inspect"
	var target:Vector2i=SITE if inspect else BOARD
	if at!=target:return _fail(WRONG_SITE if inspect else WRONG_BOARD)
	var px:Variant=player.get("x")
	var py:Variant=player.get("y")
	if not (px is int or px is float) or not (py is int or py is float):return _fail(BAD_POSITION)
	if not is_finite(float(px)) or not is_finite(float(py)):return _fail(BAD_POSITION)
	if Vector2(float(px),float(py)).distance_to(Vector2(target)+Vector2(0.5,0.5))>(REACH if inspect else BOARD_REACH):return _fail(TOO_FAR)
	var day:=today(time)
	var step:int=int(view(raw,time).step)
	if extra=="accept":
		if step==3:return _fail(ALREADY_PAID)
		if step!=0:return _fail(ALREADY_ACCEPTED)
		player[KEY]={"day":day,"step":1}
		return {"ok":true,"message":"接下委託了。去棧橋巡查點看看。"}
	if inspect:
		if step==0:return _fail(NOT_ACCEPTED)
		if step==3:return _fail(ALREADY_PAID)
		if step==2:return _fail(ALREADY_INSPECTED)
		player[KEY]={"day":_whole(raw.day),"step":2}
		return {"ok":true,"message":"繫船索確認好了。回公告板領工錢吧。"}
	if step==0:return _fail(NOT_ACCEPTED)
	if step==3:return _fail(ALREADY_PAID)
	if step==1:return _fail(NOT_INSPECTED)
	var coins:=_whole(player.get("coins",0))
	if coins<0 or coins>Shipping.MAX_COINS-PAY:return _fail(COIN_CAP)
	player.coins=coins+PAY
	player[KEY]={"day":day,"step":3}
	return {"ok":true,"message":"渡口跑腿完成，領到 %d 鈴幣。"%PAY}

static func _fail(message:String) -> Dictionary:
	return {"ok":false,"message":message}
