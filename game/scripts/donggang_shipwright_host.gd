extends RefCounted
## 東港・港邊船匠夜的民用木造小船工坊主持人「阿榮」：純確定性場地邏輯（無節點、無狀態、無亂數、無存檔、無網路）。
## 只讀公開快照 region_id 與 time（世界秒；1 秒 = 1 遊戲分鐘）；不讀玩家，所以每位玩家看到同一個阿榮。
## 與導覽故事裡的見習學徒「阿海」是不同的虛構角色。內容皆為原創的地方小說，不主張任何歷史事實。
##
## 行走：只走第 LANE_Y 列的固定步道（x 從導覽到碼頭，皆為陸地、無障礙），一次一格、每格 STEP_MINUTES 分鐘，
## 在相鄰兩格之間插值，不穿過水面或障礙，也不瞬移。步道在各站點正南 1 格，不與任何站點格重疊。
## 日程（每日分鐘）：
##   invite（秋 6 日全天、秋 7 日 09:00 前）：在導覽站旁備料。
##   open 09:00 起：走向上漆站示範 → 12:00 走向掛旗站 → 17:30 走向碼頭 → 18:00–21:00 在碼頭。
##   replay（秋 8 日 09:00–17:00）：導覽站旁開場、10:00 走向上漆站、15:00 回導覽站。
## 非活動年、非東港、非上述階段一律回傳 {}。

const Ship := preload("res://scripts/donggang_shipwright.gd")
const Weather := preload("res://scripts/weather.gd")

const POINT := "donggang_host"
const NAME := "阿榮"
const REACH := 2.6
const LANE_Y := 29
const STEP_MINUTES := 1.0

const GUIDE_X := 20
const PAINT_X := 27
const FLAGS_X := 36
const PIER_X := 49

const OPEN_WALK := 540.0
const FLAG_WALK := 720.0
const PIER_WALK := 1050.0
const REPLAY_PAINT := 600.0
const REPLAY_BACK := 900.0

## 行程：[出發分鐘, 目標步道 x]；從導覽 x 出發，每格 STEP_MINUTES 分鐘走完，之後原地等到下一段（段與段不重疊）。
const OPEN_PATH := [[OPEN_WALK, PAINT_X], [FLAG_WALK, FLAGS_X], [PIER_WALK, PIER_X]]
const REPLAY_PATH := [[REPLAY_PAINT, PAINT_X], [REPLAY_BACK, GUIDE_X]]

## 每類兩句：第 1 年（era 0）與第 4 年（era 1）不同；第 7 年再輪回。
const LINES := {
	"invite": [
		"我把刨子和漆罐擺好了。等秋七日早上九點開工，先看看小船的樣子吧。",
		"今年的小船板已經磨平了。秋七日早上九點起，可以來上漆、掛旗。",
	],
	"paint": [
		"漆要薄薄刷兩遍，小船才亮。挑你喜歡的顏色吧。",
		"顏色不用急著定，刷一刷、看一看，再決定也不遲。",
	],
	"flag": [
		"漆乾了就能掛旗。旗一升起來，小船就有名字的樣子了。",
		"旗桿掛穩一點，風吹過才不會歪。選一面你喜歡的。",
	],
	"pier": [
		"傍晚了，小船都靠到碼頭邊。動過手的人，到這裡領你的船匠夜卡。",
		"燈亮了，大家來看看展示台吧。想領卡就來碼頭，我在這裡等你。",
	],
	"replay": [
		"今天補做，沒人催。上漆、掛旗，慢慢把小船完成。",
		"補做的日子最安靜，我陪你走一趟：先上漆，再掛旗。",
	],
	"replay_guide": [
		"補做從導覽站開始：先看看小船，再到上漆站動手。",
		"歡迎補做。導覽站這邊先看一圈，順著步道往東就是上漆站。",
	],
}


static func _era(year: int) -> int:
	return posmod(int(floor(float(year - 1) / float(Ship.FESTIVAL_CYCLE))), 2)


static func _pick(key: String, era: int) -> String:
	var list: Array = LINES[key]
	return String(list[posmod(era, list.size())])


## 步道上的連續位置：回傳 {from:int, cell:int, progress:float}；一次只走相鄰兩格。
static func _lane(legs: Array, minute: float) -> Dictionary:
	var x := GUIDE_X
	for leg in legs:
		var depart: float = leg[0]
		var target: int = leg[1]
		if minute < depart:
			break
		var n := absi(target - x)
		var elapsed := (minute - depart) / STEP_MINUTES
		if elapsed < float(n):
			var d := 1 if target > x else -1
			var step := int(floor(elapsed))
			var from_x := x + d * step
			return {"from": from_x, "cell": from_x + d, "progress": elapsed - float(step)}
		x = target
	return {"from": x, "cell": x, "progress": 0.0}


static func _nearest_site(x: float) -> String:
	var best := "guide"
	var best_d := INF
	for pair in [["guide", GUIDE_X], ["paint", PAINT_X], ["flags", FLAGS_X], ["pier", PIER_X]]:
		var d := absf(x - float(pair[1]))
		if d < best_d:
			best_d = d
			best = pair[0]
	return best


## 阿榮現在的狀態；不在東港、或不在 invite/open/replay 階段回傳 {}。
static func visit(snapshot: Dictionary) -> Dictionary:
	if snapshot.get("region_id", "") != Ship.REGION:
		return {}
	var t: float = Weather.safe_time(snapshot.get("time", 0.0))
	var cal: Dictionary = Ship.calendar(t)
	var phase: String = cal["phase"]
	if phase != "invite" and phase != "open" and phase != "replay":
		return {}
	var year: int = int(cal["year"])
	var era := _era(year)
	var minute := fmod(t, float(Ship.DAY_MINUTES))
	var path: Array = OPEN_PATH
	var key := "invite"
	var caption := "備料・導覽站"
	if phase == "invite":
		path = []
	elif phase == "replay":
		path = REPLAY_PATH
	var lane := _lane(path, minute)
	var fx: int = lane["from"]
	var cx: int = lane["cell"]
	var progress: float = lane["progress"]
	var here := float(fx) + (float(cx - fx)) * progress
	var site := _nearest_site(here)
	if phase == "open":
		if minute >= float(Ship.SHOW_MINUTE):
			key = "pier"
			caption = "展示與領卡・碼頭"
		elif minute >= PIER_WALK:
			key = "pier"
			caption = "走向碼頭"
		elif minute >= FLAG_WALK:
			key = "flag"
			caption = "掛旗示範"
		else:
			key = "paint"
			caption = "上漆示範"
	elif phase == "replay":
		key = "replay" if minute >= REPLAY_PAINT and minute < REPLAY_BACK else "replay_guide"
		caption = "補做陪伴"
	return {
		"name": NAME,
		"cell": Vector2i(cx, LANE_Y),
		"from": Vector2i(fx, LANE_Y),
		"progress": progress,
		"era": era,
		"line": _pick(key, era),
		"caption": caption,
		"site": site,
		"walking": cx != fx,
	}


## 阿榮目前的連續位置（格座標中心）。
static func position_of(v: Dictionary) -> Vector2:
	var a := Vector2(v["from"] as Vector2i) + Vector2(0.5, 0.5)
	var b := Vector2(v["cell"] as Vector2i) + Vector2(0.5, 0.5)
	return a.lerp(b, float(v["progress"]))


## 互動點：玩家在阿榮 REACH 格內才回傳 {POINT: 阿榮位置}；與各站互動點並存，不取代。
static func points(snapshot: Dictionary, pos: Vector2) -> Dictionary:
	if not is_finite(pos.x) or not is_finite(pos.y):
		return {}
	var v := visit(snapshot)
	if v.is_empty():
		return {}
	var at := position_of(v)
	var distance:=pos.distance_to(at)
	if distance<=REACH or is_equal_approx(distance,REACH):
		return {POINT: at}
	return {}
