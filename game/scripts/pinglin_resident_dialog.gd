extends RefCounted
## 坪林冬日茶席的兩位居民對話：阿霧（茶席主人）與阿梅（隔壁鄰居）。
## 唯讀：只看 app.session.snapshot.time 與 World.PINGLIN_WINTER_TEA.calendar()，不送任何動作、不改進度。
##
## 分支（branch）：
##   regular 平日（茶席尚遠或已收攤）　invite 前一天邀請　before9 當天 09:00 前
##   open 開桌中　show 17:00 起分茶　replay 隔天補辦
## 三年輪替，跟著當屆茶葉和茶點換話題。
## 頭像取場景裡同一個人物圖集的正面像。
## 地圖標示當下能去的茶桌；前一天先標茶街木牌。
const Event = preload("res://scripts/pinglin_winter_tea.gd")
const Venue = preload("res://scripts/pinglin_tea_street.gd")
const Weather = preload("res://scripts/weather.gd")
const Pixel = preload("res://scripts/inventory_pixel_theme.gd")
const TeaResidents = preload("res://scripts/tea_resident_art.gd")
const StationArt = preload("res://scripts/station_life_art.gd")

const LAYOUT := "pinglin_resident"
const ID_META := "pr_id"
const BRANCH_META := "pr_branch"
const IDS := ["awu", "amei"]
const INK := Color("3b2f28")
const GOOD := Color("3e664b")
const PORTRAIT_PX := 96

const PEOPLE := {
	"awu": {"name": "阿霧", "role": "茶席主人"},
	"amei": {"name": "阿梅", "role": "茶街鄰居"},
}

## 每個分支一句行動提示：去哪裡、免不免費。
const ACTIONS := {
	"regular": "茶席在冬 7 日 09:00–20:00，到時去茶街的泡茶桌，用茶屋茶葉免費。",
	"invite": "明天 09:00 到茶街的泡茶桌，用茶屋茶葉泡茶免費。",
	"before9": "09:00 一到就去茶街的泡茶桌，用茶屋茶葉免費。",
	"open": "現在去茶街的泡茶桌泡一杯，用茶屋茶葉免費。",
	"show": "去分茶處看茶桌，旁觀免費；泡茶桌也還開著。",
	"replay": "今天補辦，到茶行前的泡茶桌用免費茶葉泡茶。",
}

## 阿梅的 %s 會換成當年茶點。
const LINES := {
	"awu": {
		"regular": [
			"冬天的茶山很安靜，我在整理茶盤。嫩葉靜置一夜，香氣才慢慢浮起來。",
			"冬天的茶山很安靜，我在整理茶盤。茶葉揉了又揉，才捲得又鬆又香。",
			"茶罐才一開，焙茶的香氣就出來了。阿梅說她在隔壁也聞得見。",
		],
		"invite": [
			"明天就開茶席了！嫩葉我攤在竹篩上吹過風，萎凋得剛剛好。",
			"明天就開茶席了！今年的茶乾捲得鬆，我先把茶罐都擦乾淨。",
			"明天試泡焙過的茶。今天我先把壺洗了，免得早上忙中出錯。",
		],
		"before9": [
			"還沒到九點，茶爐才剛燒熱。嫩葉怕燙，水要先放涼一點。",
			"還沒到九點，茶爐才剛燒熱。茶乾捲得鬆，等會兒用溫熱的水慢慢沖。",
			"今年這款要讓焙香出來，我會用接近沸騰的水。你等壺裡的水再滾一會兒。",
		],
		"open": [
			"你來啦！今年的茶乾多是嫩葉，水別太燙，茶才不會苦。",
			"你來啦！今年的茶乾捲得鬆，溫熱的水一沖就開，茶湯清亮就倒出來。",
			"你來啦！焙過的茶適合用接近沸騰的水，聞得到那股烤過的香氣。",
		],
		"show": [
			"這時候的茶桌最熱鬧，大家端著茶，熱氣一圈一圈往上飄。",
			"這時候的茶桌最熱鬧，聞聞香氣，就知道哪一杯泡得剛剛好。",
			"我最喜歡這時候。窗燈亮著，剛出壺的焙茶聞起來像烤過的米。",
		],
		"replay": [
			"昨天錯過也沒關係，今天補辦。嫩葉的香氣等得起，慢慢來。",
			"昨天錯過也沒關係，今天補辦。茶乾捲得鬆，不用急，一步一步沖。",
			"今天再試一杯焙茶吧。一樣用接近沸騰的水，聞聞看香氣有沒有出來。",
		],
	},
	"amei": {
		"regular": [
			"我住茶街隔壁，每天聞著茶香起床。冬天的茶，喝起來特別暖。",
			"我住茶街隔壁，晚上常聽阿霧翻茶乾。冬天的茶，喝起來特別暖。",
			"我住茶街隔壁。茶屋焙茶那天，我會把點心帶出來一起吃。",
		],
		"invite": [
			"阿霧明天開茶席，我備好了%s。茶葉萎凋過的花香，配它剛好。",
			"阿霧明天開茶席，我備好了%s。茶乾揉得鬆，配它有淡淡的穀物香。",
			"明天是焙茶，我多留了一盤%s。早點來，凳子還沒坐滿。",
		],
		"before9": [
			"九點才開桌，我先把%s擺好。茶香還在爐子裡睡覺呢。",
			"九點才開桌，我先把%s擺好。茶要等水溫剛好，才肯醒來。",
			"我先切幾塊%s，等等配上有焙火香的茶，應該很合。",
		],
		"open": [
			"茶桌開了！%s放在旁邊，泡茶前先聞聞花香吧。",
			"茶桌開了！%s放在旁邊，泡茶前先聞聞穀物的香氣吧。",
			"我在茶院放了%s，那杯焙過的茶也留了一口給你。",
		],
		"show": [
			"分茶了！%s剛切好，大家圍著茶桌，不用急。",
			"分茶了！%s剛端出來，慢慢喝，茶涼了也有甜味。",
			"來，先拿一塊%s。這桌正在分焙茶，聞起來特別香。",
		],
		"replay": [
			"補辦的茶桌人少，%s還有，慢慢泡一杯。",
			"補辦的茶桌人少，%s還有，你想泡多久都行。",
			"昨天留了一盤%s，現在茶桌旁還有空位，慢慢喝就好。",
		],
	},
}

# ------------------------------------------------------------ pure helpers --

static func time_of(snapshot: Dictionary) -> float:
	return Weather.safe_time(snapshot.get("time", 0.0))

## 當下分支，只看時間。
static func branch_of(time: Variant) -> String:
	var cal: Dictionary = Event.calendar(time)
	var phase := str(cal.get("phase", "upcoming"))
	var minute := int(cal.get("minute", 0))
	match phase:
		"invite":
			var day := int(Weather.day_index(time)) % Event.YEAR_DAYS
			return "invite" if day == Event.INVITE_DAY else "before9"
		"open":
			return "show" if minute >= Event.SHOW_MINUTE else "open"
		"replay":
			return "replay"
	return "regular"

static func variant_of(time: Variant) -> int:
	return posmod(int(Event.calendar(time).get("year", 0)), Event.SNACKS.size())

static func is_resident(id: String) -> bool:
	return id in IDS

static func line_for(id: String, time: Variant) -> String:
	if not is_resident(id):
		return ""
	var branch := branch_of(time)
	var year := int(Event.calendar(time).get("year", 0))
	var text: String = LINES[id][branch][variant_of(time)]
	return text % Event.snack(year) if text.contains("%s") else text

static func action_for(time: Variant) -> String:
	return str(ACTIONS[branch_of(time)])

## 地圖按鈕文字；平日沒有茶席，回傳空字串（不顯示）。
static func map_caption(branch: String) -> String:
	match branch:
		"show":return "查看分茶處"
		"open","replay":return "查看泡茶桌"
		"invite","before9":return "查看茶席"
	return ""

static func portrait_of(app,id: String) -> Texture2D:
	if app.view.character_art:
		var portrait:=AtlasTexture.new()
		portrait.atlas=app.view.character_art.customizable_atlas(Venue.RESIDENT_LOOKS[id])
		portrait.region=Rect2(8,4,32,32)
		portrait.filter_clip=true
		return portrait
	return TeaResidents.portrait("host") if id == "awu" else StationArt.portrait("jiufen")

# ---------------------------------------------------------------- structure --

static func is_open(app) -> bool:
	return is_instance_valid(app.modal) and app.modal.get_meta("life_modal_layout", "") == LAYOUT

static func open(app, id: String) -> void:
	if not is_resident(id):
		return
	var snapshot: Dictionary = app.session.snapshot
	var time := time_of(snapshot)
	var branch := branch_of(time)
	var person: Dictionary = PEOPLE[id]
	var body: VBoxContainer = app._open_modal("%s・%s" % [person.name, person.role], false, true)
	app.modal.set_meta("life_modal_layout", LAYOUT)
	app.modal.set_meta(ID_META, id)
	app.modal.set_meta(BRANCH_META, branch)
	body.add_theme_constant_override("separation", 8)

	var row := HBoxContainer.new()
	row.name = "ResidentRow"
	row.add_theme_constant_override("separation", 14)
	body.add_child(row)
	var texture := portrait_of(app,id)
	if texture != null:
		var pic := TextureRect.new()
		pic.name = "ResidentPortrait"
		pic.texture = texture
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		pic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		pic.custom_minimum_size = Vector2(PORTRAIT_PX, PORTRAIT_PX)
		pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pic.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		pic.tooltip_text = "%s的頭像" % person.name
		row.add_child(pic)

	var card := PanelContainer.new()
	card.name = "ResidentCard"
	card.add_theme_stylebox_override("panel", Pixel.paper_style())
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(card)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	card.add_child(col)
	var line := _label(app, col, "ResidentLine", 18, INK, true)
	line.text = line_for(id, time)
	line.custom_minimum_size.x = 320

	var tip := _label(app, col, "ResidentTip", 16, GOOD, true)
	tip.text = action_for(time)

	var actions := HBoxContainer.new()
	actions.name = "ResidentActions"
	actions.alignment = BoxContainer.ALIGNMENT_END
	actions.add_theme_constant_override("separation", 8)
	body.add_child(actions)
	var caption := map_caption(branch)
	if not caption.is_empty():
		var route: Button = app.button(caption, _open_map.bind(app, branch))
		route.name = "ResidentMapButton"
		route.focus_mode = Control.FOCUS_ALL
		route.tooltip_text = "在茶街地圖上標出地點"
		actions.add_child(route)
	app._layout_preview.call_deferred()
	_focus_start.call_deferred(app)

static func _open_map(app, branch:String) -> void:
	app._calendar_open_route(Event.KEY, Venue.REGION)
	if not is_instance_valid(app.map_view) or branch in ["invite","before9"]:
		return
	app.map_view.highlight_festival(Venue.SITES.share if branch == "show" else Venue.SITES.brew)

static func _label(app, parent: Node, id: String, size: int, color: Color, wrap: bool) -> Label:
	var l: Label = app.label("", size)
	l.name = id
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if wrap else TextServer.AUTOWRAP_OFF
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l

static func _focus_start(app) -> void:
	if not is_open(app):
		return
	var route := app.modal.find_child("ResidentMapButton", true, false) as Button
	if route != null:
		route.grab_focus()
