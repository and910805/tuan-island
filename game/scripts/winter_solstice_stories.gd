extends RefCounted

const Festival = preload("res://scripts/winter_solstice.gd")
const GUESTS := Festival.RESIDENTS

const CHAPTERS := {
	"xiaoli": [
		{"title": "留一盞燈", "line": "小時候我怕端著湯圓走夜路，阿嬤就在窗邊留一盞燈。走到巷口一抬頭，我就知道快到家了。", "aside": "小栗轉頭望向窗邊，把空位留給還在路上的人。"},
		{"title": "多搓兩顆", "line": "去年那鍋一下就見底了。今年我多搓兩顆，等等給收船晚的人。就算來遲了，也還有一口熱的。", "aside": "小栗把兩顆紅圓仔仔細撥到一只小碗裡。"},
	],
	"milu": [
		{"title": "碗裡的月亮", "line": "以前住得遠，我就畫一碗紅白圓仔寄回家。今天我想畫那隻伸過來的手，正好接住你給我的碗。", "aside": "米露用手指在桌面比畫，留下碗和手的位置。"},
		{"title": "怕冷的顏色", "line": "去年我只畫了紅和白。這次要添一點窗外的藍，好讓人一看就想把手伸到熱碗旁邊。", "aside": "米露挪近燈下，翻開畫簿裡去年的那一頁。"},
	],
	"aru": [
		{"title": "磨圓的椅角", "line": "這把椅子原本總勾住我阿公的衣角。後來他一邊等湯圓，一邊把它磨圓。你摸摸，現在還滑滑的。", "aside": "阿榆拉開身旁的椅子，讓你靠近火爐坐。"},
		{"title": "長桌再添一位", "line": "去年的桌子剛好坐滿。今年我接了一小截木板，下次你帶朋友來，也有地方放碗。", "aside": "阿榆敲敲桌腳，低頭確認新接的那一段很穩。"},
	],
}

static func available(snapshot: Dictionary) -> Array[String]:
	var guests: Array[String] = []
	if snapshot.get("region_id", "home") != "home":return guests
	var own: Dictionary = snapshot.get(Festival.VIEW_KEY, {})
	if own.get("calendar", {}).get("phase", "") not in ["open", "replay"]:return guests
	var served: Array = own.get("batch", {}).get("served", [])
	for id: String in GUESTS:
		if id in served:guests.append(id)
	return guests

static func year(snapshot: Dictionary) -> int:
	var own: Dictionary = snapshot.get(Festival.VIEW_KEY, {})
	return int(own.get("calendar", {}).get("year", 1))

static func chapter(id: String, edition: int) -> Dictionary:
	if not CHAPTERS.has(id):return {}
	return CHAPTERS[id][posmod(edition - 1, 2)]
