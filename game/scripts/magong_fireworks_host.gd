extends RefCounted
## 澎湖・港灣花火夜的主持人台詞（純資料；原創虛構人物與台詞，不主張任何真實事實）。
## 奇數年：老船長教新來的人認港口進出的兩盞燈與海堤燈串。偶數年：小栗拿出各地旅行蒐集的花火明信片。
const Rules = preload("res://scripts/magong_fireworks.gd")
const PHASES := ["upcoming", "invite", "prep", "show", "interval", "closed"]

const CAPTAIN := {
	"upcoming": [
		"港邊的燈串還收在木箱裡，夏天快到了，我先一條一條理順。",
		"新來的，先記一件事：船要進港，看兩盞燈。紅的在左，綠的在右，這是我們這一帶老船長的口訣。",
	],
	"invite": [
		"明天傍晚開始掛燈，今晚先把三座燈架擦亮。",
		"夜裡認港口，先找進港的兩盞燈，再找海堤上的燈串。兩樣都找到了，就不會迷路。",
	],
	"prep": [
		"來得正好！三座燈架等你挑顏色：暖金、珊瑚紅、海藍，各掛各的。",
		"十九點一到，燈色就定下來了。想好了再掛，掛了也可以改，只是要趕在開演前。",
	],
	"show": [
		"開演了。別急著看天上，先看海面：花火有兩份，一份在天上，一份在水裡。",
		"看見堤上那排燈串了嗎？它們的顏色，就是今晚花火的顏色。",
	],
	"interval": [
		"今晚散場啦，燈架收起來了。明天傍晚還有一場，顏色重新來過。",
		"回家前再看一次進港的兩盞燈，紅在左，綠在右，記住了嗎？",
	],
	"closed": [
		"花火夜結束了，燈串收進木箱。明年夏天，我們再掛。",
		"你的手帳還留著今年的顏色，翻翻看，它不會跑掉。",
	],
}

const XIAOLI := {
	"upcoming": [
		"我把這幾年旅行收來的花火明信片帶來了，夏天一到就掛在看板旁邊。",
		"每到一個地方，我都會挑一張夜景明信片，回來再慢慢對照島上的光。",
	],
	"invite": [
		"明天傍晚開始掛燈！我先把明信片按顏色排好：暖金一疊、珊瑚紅一疊、海藍一疊。",
		"這張是在高處看到的，那張是在水邊看到的。你說，今晚的港邊會像哪一張？",
	],
	"prep": [
		"快來挑燈色！我想看看三座燈架亮起來，會不會跟我的明信片一樣好看。",
		"十九點就鎖定囉。我手上這張暖金色的，最適合配海藍。",
	],
	"show": [
		"開始了開始了！我把明信片舉起來比一比，天上的跟紙上的，一模一樣的亮。",
		"低頭看海面，倒影晃啊晃的，這一張我可沒辦法寄出去。",
	],
	"interval": [
		"今晚收工。我把今天的顏色記在明信片背面，明天再換一種。",
		"想看看我的收藏嗎？每一張背面都寫著當時的風是什麼味道。",
	],
	"closed": [
		"今年的花火夜結束了，這一季的明信片我寄給明年的自己。",
		"你的手帳也會記著今年的顏色，等明年夏天，我們對照看看。",
	],
}

static func id_for(year: int) -> String:
	return Rules.host_for(year)

static func lines(year: int, phase: String) -> Array[String]:
	var table: Dictionary = CAPTAIN if id_for(year) == "captain" else XIAOLI
	var key := phase if phase in PHASES else "upcoming"
	var out: Array[String] = []
	for line in table[key]:
		out.append(str(line))
	return out

## public = 公開視圖；缺 host 時依年份推得。
static func visit(public: Dictionary) -> Dictionary:
	var year := maxi(1, int(public.get("year", 1)))
	var host: Variant = public.get("host", {})
	var id := str((host as Dictionary).get("id", "")) if host is Dictionary else ""
	if not Rules.HOST_NAMES.has(id):
		id = id_for(year)
	var name := str((host as Dictionary).get("name", "")) if host is Dictionary else ""
	if name == "":
		name = str(Rules.HOST_NAMES[id])
	var table_year := year
	# 台詞表跟主持人 id 走（公開視圖指定的人優先於年份推算）。
	if id_for(year) != id:
		table_year = year + 1
	return {"id": id, "name": name, "cell": Rules.HOST_CELL, "lines": lines(table_year, str(public.get("phase", "upcoming")))}
