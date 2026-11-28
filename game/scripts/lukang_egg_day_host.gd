extends RefCounted
## 彰化鹿港・午時立蛋的主持人台詞與試飲故事（純資料；原創虛構人物與台詞，不主張任何真實事實）。
## 奇數年：秀枝姨，老街立蛋桌的主人，講她家擺桌的習慣。偶數年：阿哲，合院的年輕志工，向鄰居學來的做法。
## 「午時立蛋」只當作民俗遊戲，不談科學或靈驗。
const Rules = preload("res://scripts/lukang_egg_day.gd")
const PHASES := ["upcoming", "invite", "open", "interval", "makeup", "closed"]

const XIUZHI := {
	"upcoming": [
		"老街的紅磚要等天氣暖了才好走，我先把兩張立蛋桌擦乾淨，等夏天。",
		"我們家的規矩：桌腳先墊平，蛋要放在手心焐一焐再立，急不得。",
	],
	"invite": [
		"明天上午十點擺桌！我已經把竹籃裡的蛋一顆一顆挑過了。",
		"鑼聲到十二點才響，不過桌子十點就能玩。早點來，人少，你可以慢慢試。",
	],
	"open": [
		"桌子擺出來了，西桌和東桌各有一籃蛋，挑你順手的那一邊。",
		"立不起來也沒關係，我們家小孩小時候也是推了又推。慢一點，蛋會告訴你它要往哪邊。",
	],
	"interval": [
		"今天的桌子收起來了，蛋籃也蓋上布了。明天上午還有補章的時間。",
		"回家前再看一眼老街的紅磚，傍晚的顏色最好看。",
	],
	"makeup": [
		"今天是補章日，桌子照樣擺出來。昨天沒趕上的人，慢慢來就好。",
		"麵茶也還有，想喝一口的人到試飲攤那邊坐一下。",
	],
	"closed": [
		"今年的立蛋桌收起來了，你的手帳裡還留著今年的章。",
		"明年夏天，我們再把桌子擺出來。",
	],
}

const AZHE := {
	"upcoming": [
		"我是去年才進合院幫忙的，這些做法都是跟鄰居學的，還沒學完。",
		"老街夏天會擺立蛋桌，我先去看看桌子要不要修。",
	],
	"invite": [
		"明天十點開桌！我負責跑腿，桌邊要什麼，跟我說一聲。",
		"鄰居阿姨教我：立蛋前先深呼吸，手不要抖。我自己是一抖就倒。",
	],
	"open": [
		"來試試看吧！西桌、東桌都行，標準挑戰有計時，慢慢來那邊沒有時間壓力。",
		"我剛學的時候每次都差一格，後來發現是蛋跟桌面對不齊，不是蛋的問題。",
	],
	"interval": [
		"今天收工了，桌子搬進合院。明天上午還有補章。",
		"我把今天立好的蛋數記在小本子上，明天再對一次。",
	],
	"makeup": [
		"補章日！昨天沒來的人今天都有機會，桌子跟昨天一樣。",
		"累了就去試飲攤坐一下，那邊有麵茶，還有一個老故事。",
	],
	"closed": [
		"今年的桌子收好了，我把這一年學到的寫在本子最後一頁。",
		"你的手帳也會記著今年的章。明年夏天，我們再一起試。",
	],
}

const STORY_ODD := [
	"（以下是遊戲裡虛構的老街故事）",
	"秀枝姨說，她外婆那一代，午時一到就端一杯清水放在窗邊，當作這一天的小儀式。",
	"後來街上擺桌子，大家順便喝一口麵茶，喝完再回去排隊立蛋。",
	"立蛋是民俗遊戲，立不立得起來都沒有對錯，也不是科學保證。",
]

const STORY_EVEN := [
	"（以下是遊戲裡虛構的合院故事）",
	"阿哲說，他剛來的第一年，鄰居先遞給他一杯麵茶：「先坐，喝完再說。」",
	"後來他才知道，坐一下讓手靜下來，比急著立蛋更重要。",
	"立蛋是民俗遊戲，只是好玩的老習慣，沒有任何科學或靈驗的說法。",
]

static func id_for(year: int) -> String:
	return Rules.host_for(year)

static func lines(year: int, phase: String) -> Array[String]:
	var table: Dictionary = XIUZHI if id_for(year) == "xiuzhi" else AZHE
	var key := phase if phase in PHASES else "upcoming"
	var out: Array[String] = []
	for line in table[key]:
		out.append(str(line))
	return out

## 兩年一輪的試飲攤故事（2–4 行；末行說明民俗不是科學）。
static func taste_story(year: int) -> Array[String]:
	var src: Array = STORY_ODD if id_for(year) == "xiuzhi" else STORY_EVEN
	var out: Array[String] = []
	for line in src:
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
	if id_for(year) != id:
		table_year = year + 1
	return {"id": id, "name": name, "cell": Rules.HOST_CELL, "lines": lines(table_year, str(public.get("phase", "upcoming")))}
