extends RefCounted
## 第 19 章「大稻埕・年貨夜市」四個攤位的事件頁。規則在 dadaocheng_new_year.gd／World，
## 這裡只讀快照裡的 view（World.DADAOCHENG_NEW_YEAR.VIEW_KEY），並對攤位格送
## "dadaocheng_new_year" 動作，extra 只有這幾種：
##   select:<recipe>　stock:<item>　donate:<item>　pack　deliver　claim
## 攤位（open 的 site）：board 選年貨、stock 備品攤、pack 打包桌、deliver 送貨與領謝禮。
## 每一頁只能送自己攤位的動作；沒開張／鎖住／太遠／正在等回覆時一律不送，也不會連點兩次。
## 試吃（NewYearTaste）只在本機翻一張暖暖的小卡，不送任何動作，也不影響進度。
##
## 節點名（QA 固定）：
##   NewYearHeader／NewYearArt／NewYearTitle／NewYearProgress／NewYearProgressText／NewYearAdvice／NewYearSprite
##   NewYearStatus
##   選年貨：NewYearSelects、NewYearSelect_<id>（按鈕，整張卡）、NewYearSelectEmpty
##   備品攤：NewYearStockList、NewYearStockRow_<id>、NewYearIcon_<id>、NewYearStockName_<id>、
##           NewYearStockNote_<id>、NewYearStock_<id>（領備品，免費）、NewYearDonate_<id>（捐自己的，自願）、
##           NewYearTaste（試吃預覽）、NewYearTasteNote／NewYearTasteArt／NewYearTasteIcon／NewYearTasteText
##   打包桌：NewYearPack　　送貨：NewYearDeliver、NewYearClaim、NewYearReward
##
const World = preload("res://scripts/world.gd")
const Rules = preload("res://scripts/dadaocheng_new_year.gd")
const Items = preload("res://scripts/inventory_item_art.gd")
const Pixel = preload("res://scripts/inventory_pixel_theme.gd")

const LAYOUT := "dadaocheng_new_year"
const ACTION := World.DADAOCHENG_NEW_YEAR.ACTION
const VIEW_KEY := World.DADAOCHENG_NEW_YEAR.VIEW_KEY
const TITLE := "大稻埕・年貨夜市"
const STALL := preload("res://assets/life-art/dadaocheng/new-year-stall.png")
const BASKET := preload("res://assets/life-art/dadaocheng/new-year-basket.png")

const INK := Color("3d422d")
const MUTED := Color("7a6f58")
const WARN := Color("9c4b32")
const GOOD := Color("3e664b")
const PENDING := "new_year_pending"
const PAYLOAD := "new_year_payload"
const PENDING_TIMEOUT := 8.0

const STATIONS := {
	"board": "年貨選單板",
	"stock": "備品攤",
	"pack": "打包桌",
	"deliver": "送貨與謝禮",
}
const VERB_STATION := {"select": "board", "stock": "stock", "donate": "stock", "pack": "pack", "deliver": "deliver", "claim": "deliver"}
const GUIDE := {
	"board": "三種年貨挑一種，今年就照它來備。",
	"stock": "攤位備品全部免費領；自己帶來的年貨，想捐再捐。",
	"pack": "用紅繩把兩份年貨包在同一個籃子裡。",
	"deliver": "把年貨交給攤主轉送，幫忙的人都可以領開春種子。",
}
const CLOSED := "年貨夜市還沒開張，行事曆上看看日子再來。"
const NOT_READY := "夜市的資料還沒送到，請稍等一下。"
const LOCKED := "這一步還不能做。"
const FAR := "再靠近這個攤位一點。"
const WAITING := "處理中，請稍等…"
const WRONG_STALL := "這一步要到對應的攤位才能做。"
const FALLBACK := "這一步沒有完成，請再試一次。"

# ---------------------------------------------------------------- view 轉接 --
# 所有對 view 欄位的讀取都集中在這一節，規則檔欄位名不同時只改這裡。

static func view(s: Dictionary) -> Dictionary:
	var v: Variant = s.get(VIEW_KEY, {})
	return v if v is Dictionary else {}

static func recipe_rows() -> Array:
	var rows: Array = []
	for id: String in Rules.RECIPE_ORDER:
		var recipe:Dictionary=Rules.RECIPES[id]
		rows.append({"id":id,"name":recipe.name,"items":recipe.items,"note":Rules.TASTE[id]})
	return rows

static func stock_rows(v:Dictionary,inventory:Dictionary) -> Array:
	var rows:Array=[]
	var recipe:Dictionary=Rules.RECIPES.get(v.get("recipe",""),{})
	for id:String in recipe.get("items",[]):
		var have:bool=id in v.get("ingredients",[])
		var enabled:bool=v.get("can_stock",false) and not have
		rows.append({"id":id,"name":Rules.ITEM_NAMES[id],"have":int(have),"need":1,
			"own":int(inventory.get(id,0)),"can_stock":enabled,"can_donate":enabled})
	return rows

static func chosen_recipe(v: Dictionary) -> String:
	return str(v.get("recipe", ""))

static func item_list(raw: Variant) -> Array:
	var out: Array = []
	if raw is Dictionary:
		for id: Variant in raw:
			out.append({"id": str(id), "count": int(raw[id])})
	elif raw is Array:
		for entry: Variant in raw:
			if entry is Dictionary:
				out.append({"id": str((entry as Dictionary).get("id", "")), "count": int((entry as Dictionary).get("count", 1))})
			else:
				out.append({"id": str(entry), "count": 1})
	return out

static func item_name(id: String, row: Dictionary = {}) -> String:
	var given := str(row.get("name", ""))
	return given if not given.is_empty() else str(Rules.ITEM_NAMES.get(id,World.NAMES.get(id,id)))

static func recipe_icon_id(row: Dictionary) -> String:
	var icon := str(row.get("icon", row.get("result", "")))
	if not icon.is_empty():
		return icon
	var items := item_list(row.get("items", []))
	return str((items[0] as Dictionary).id) if not items.is_empty() else World.NEW_YEAR_SEED

## [done, total]
static func progress_of(v: Dictionary) -> Array:
	var count:int=v.get("ingredients",[]).size()
	return [count,count+int(v.get("missing",[]).size())]

static func advice_of(v: Dictionary) -> String:
	if v.get("can_claim",false):return "送禮完成。到送禮攤領開春種子。"
	if v.get("can_deliver",false):return "年貨籃包好了，這籃送給%s。" % str(World.Village.NPCS.get(v.get("recipient",""),{}).get("name","島民"))
	if v.get("can_pack",false):return "兩樣年貨已備齊，到包籃桌。"
	if v.get("can_stock",false):return "這一籃送給%s，到南北貨行備貨。" % str(World.Village.NPCS.get(v.get("recipient",""),{}).get("name","島民"))
	if v.get("claimed",false):return "你今年已領到開春種子。"
	return ""

# ------------------------------------------------------------- 規則（只讀） --

static func station_of(app) -> String:
	return str(app.modal.get_meta("new_year_station", "board")) if is_open(app) else ""

static func _cell(station: String) -> Vector2i:
	var cells: Variant = World.DADAOCHENG_NEW_YEAR.SITE_CELLS
	if cells is Dictionary and (cells as Dictionary).has(station):
		var c: Variant = (cells as Dictionary)[station]
		if c is Vector2i:
			return c
	return Vector2i(-9999, -9999)

static func _near(s: Dictionary, viewer: String, station: String) -> bool:
	var cell := _cell(station)
	var player: Variant = s.get("players", {}).get(viewer, {})
	if cell.x <= -9999 or not player is Dictionary or (player as Dictionary).is_empty():
		return false
	var at := Vector2(float(player.get("x", INF)), float(player.get("y", INF)))
	return at.is_finite() and at.distance_to(Vector2(cell) + Vector2(0.5, 0.5)) <= World.DADAOCHENG_STREET.REACH

## 這一頁（攤位）現在能不能動手：回 "" 代表可以，否則是要給玩家看的原因。
static func page_block(s: Dictionary, viewer: String, page: String) -> String:
	if str(s.get("region_id", "home")) != World.DADAOCHENG_STREET.REGION:
		return CLOSED
	var v := view(s)
	if v.is_empty():
		return NOT_READY
	if not World.dadaocheng_new_year_live(s) and not (page=="deliver" and v.get("can_claim",false)):return CLOSED
	if not _near(s, viewer, page):
		return FAR
	return ""

## 單一動作的檢查（不含「正在等回覆」）：只認這一頁的攤位、view 裡真的有的 id、view 的 can_* 旗標。
static func action_block(s: Dictionary, viewer: String, page: String, verb: String, arg: String = "") -> String:
	if str(VERB_STATION.get(verb, "")) != page:
		return WRONG_STALL
	var base := page_block(s, viewer, page)
	if not base.is_empty():
		return base
	var v := view(s)
	match verb:
		"select":
			for row: Dictionary in recipe_rows():
				if str(row.id) == arg:
					return "" if bool(v.get("can_select", false)) and bool(row.get("ok", true)) else LOCKED
			return LOCKED
		"stock", "donate":
			var inventory:Dictionary=s.get("players",{}).get(viewer,{}).get("inventory",{})
			for row: Dictionary in stock_rows(v,inventory):
				if str(row.id) != arg:
					continue
				if verb == "stock":
					return "" if bool(row.get("can_stock", v.get("can_stock", false))) else LOCKED
				if int(row.get("own", 0)) < 1:
					return "背包裡沒有這一樣，不捐也沒關係。"
				return "" if bool(row.get("can_donate", false)) else LOCKED
			return LOCKED
		"pack":
			return "" if bool(v.get("can_pack", false)) else LOCKED
		"deliver":
			return "" if bool(v.get("can_deliver", false)) else LOCKED
		"claim":
			return "" if bool(v.get("can_claim", false)) else LOCKED
	return LOCKED

# ---------------------------------------------------------------- structure --

static func is_open(app) -> bool:
	return is_instance_valid(app.modal) and app.modal.get_meta("life_modal_layout", "") == LAYOUT

static func picture(texture: Texture2D, width: int, height: int = -1) -> TextureRect:
	var result := TextureRect.new()
	result.texture = texture
	result.custom_minimum_size = Vector2(width, width if height < 0 else height)
	result.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	result.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	result.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	result.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return result

static func _label(app, parent: Node, id: String, size: int, color: Color = INK, wrap: bool = true) -> Label:
	var l: Label = app.label("", size)
	l.name = id
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if wrap else TextServer.AUTOWRAP_OFF
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.add_theme_color_override("font_color", color)
	parent.add_child(l)
	return l

static func _paper(parent: Node, id: String) -> VBoxContainer:
	var card := PanelContainer.new()
	card.name = id
	card.add_theme_stylebox_override("panel", Pixel.paper_style())
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(card)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 3)
	card.add_child(col)
	return col

static func _button(app, parent: Node, id: String, caption: String, callback: Callable) -> Button:
	var b: Button = app.button(caption, callback)
	b.name = id
	b.focus_mode = Control.FOCUS_ALL
	b.custom_minimum_size = Vector2(0, 34)
	b.add_theme_font_size_override("font_size", 15)
	parent.add_child(b)
	return b

static func open(app, site: String) -> void:
	if not STATIONS.has(site):
		site = "board"
	var body: VBoxContainer = app._open_modal(TITLE, false, true)
	app.modal.set_meta("life_modal_layout", LAYOUT)
	app.modal.set_meta("new_year_station", site)
	body.add_theme_constant_override("separation", 6)
	_build_header(app, body, site)
	_label(app, body, "NewYearStatus", 15)
	match site:
		"board":
			var row := HBoxContainer.new()
			row.name = "NewYearSelects"
			row.add_theme_constant_override("separation", 8)
			body.add_child(row)
			var empty := _label(app, body, "NewYearSelectEmpty", 15, MUTED)
			empty.text = "三種年貨的清單還在準備，等一下再來看看。"
		"stock":
			var list := VBoxContainer.new()
			list.name = "NewYearStockList"
			list.add_theme_constant_override("separation", 4)
			body.add_child(list)
			_button(app, body, "NewYearTaste", "試吃一口（免費）", _taste.bind(app)).tooltip_text = "只是嚐一口、看一張小卡，不會改變進度。"
			_build_taste_note(app, body)
		"pack":
			var card := _paper(body, "NewYearPackCard")
			_label(app, card, "NewYearPackText", 15, INK).text = "把備好的年貨放進籃子。"
			_button(app, card, "NewYearPack", "裝籃綁紅繩", _send.bind(app, "pack", ""))
		"deliver":
			var card := _paper(body, "NewYearDeliverCard")
			_button(app, card, "NewYearDeliver", "把年貨送出去", _send.bind(app, "deliver", ""))
			var reward := HBoxContainer.new()
			reward.name = "NewYearReward"
			reward.add_theme_constant_override("separation", 8)
			card.add_child(reward)
			reward.add_child(picture(Items.icon(World.NEW_YEAR_SEED), 30))
			var rt := _label(app, reward, "NewYearRewardText", 15, MUTED)
			rt.text = "謝禮：%s ×%d" % [str(World.NAMES.get(World.NEW_YEAR_SEED, "草莓種子")), int(World.NEW_YEAR_SEED_COUNT)]
			_button(app, card, "NewYearClaim", "領取謝禮", _send.bind(app, "claim", ""))
	_button(app,body,"NewYearMap","看夜市地圖",app._dadaocheng_market_map.bind(site)).size_flags_horizontal=Control.SIZE_SHRINK_BEGIN
	refresh(app)
	app._layout_preview.call_deferred()
	_focus.call_deferred(app)

static func _build_header(app, body: VBoxContainer, site: String) -> void:
	var card := PanelContainer.new()
	card.name = "NewYearHeader"
	card.add_theme_stylebox_override("panel", Pixel.paper_style())
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(card)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	card.add_child(row)
	var art := picture(STALL if site in ["board","stock"] else BASKET, 64, 52)
	art.name = "NewYearArt"
	row.add_child(art)
	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.add_theme_constant_override("separation", 2)
	row.add_child(words)
	_label(app, words, "NewYearTitle", 17, INK, false).text = "年貨夜市・" + str(STATIONS[site])
	var bar_row := HBoxContainer.new()
	bar_row.add_theme_constant_override("separation", 8)
	words.add_child(bar_row)
	var bar := ProgressBar.new()
	bar.name = "NewYearProgress"
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(150, 14)
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar_row.add_child(bar)
	_label(app, bar_row, "NewYearProgressText", 14, INK, false).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_label(app, words, "NewYearAdvice", 14, MUTED)
	var sprite := picture(null, 36)
	sprite.name = "NewYearSprite"
	sprite.pivot_offset = Vector2(18, 18)
	sprite.visible = false
	row.add_child(sprite)

static func _build_taste_note(app, body: VBoxContainer) -> void:
	var card := PanelContainer.new()
	card.name = "NewYearTasteNote"
	card.add_theme_stylebox_override("panel", Pixel.paper_style())
	card.visible = false
	body.add_child(card)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	card.add_child(row)
	var art := picture(BASKET, 56, 44)
	art.name = "NewYearTasteArt"
	row.add_child(art)
	var icon := picture(null, 32)
	icon.name = "NewYearTasteIcon"
	row.add_child(icon)
	var text := _label(app, row, "NewYearTasteText", 14, INK)

## main._layout_preview：置中、高度隨內容，1024×640＠125% 放得下。
static func layout(app, bounds: Vector2) -> void:
	var modal: Control = app.modal
	var width := minf(680.0, bounds.x - 24.0)
	var cap := bounds.y - 16.0
	var height := minf(cap, 480.0)
	modal.size.x = width
	var outer := modal.find_child("ModalScroll", true, false) as Control
	var content := modal.find_child("ModalContent", true, false) as Control
	if outer != null and content != null:
		var chrome: float = modal.get_combined_minimum_size().y - outer.get_combined_minimum_size().y
		height = minf(cap, chrome + content.get_combined_minimum_size().y + 2.0)
	modal.size = Vector2(width, height)
	modal.position = Vector2(floorf((bounds.x - width) / 2.0), floorf((bounds.y - height) / 2.0))

# ------------------------------------------------------------------ actions --

## 本機試吃預覽：輪流看備品攤的每一樣，不送動作、不動進度。
static func _taste(app) -> void:
	if not is_open(app):
		return
	var index := (int(app.modal.get_meta("new_year_taste", -1)) + 1) % Rules.RECIPE_ORDER.size()
	app.modal.set_meta("new_year_taste", index)
	var note := _node(app, "NewYearTasteNote")
	var icon := _node(app, "NewYearTasteIcon") as TextureRect
	var text := _node(app, "NewYearTasteText") as Label
	if note == null or icon == null or text == null:
		return
	var recipe_id:String=Rules.RECIPE_ORDER[index]
	var recipe:Dictionary=Rules.RECIPES[recipe_id]
	var id:String=recipe.items[0]
	icon.texture = Items.icon(id)
	text.text = str(Rules.TASTE[recipe_id])
	note.visible = true
	_pop(app, id)
	var taste := _node(app, "NewYearTaste") as Button
	if taste != null:
		taste.text = "再試一口（免費）"
	_layout_later(app)

static func _layout_later(app) -> void:
	app._layout_preview.call_deferred()

## 一頁一次只送一個請求；結果回來（或逾時）前所有按鈕都鎖住。
static func _send(app, verb: String, arg: String) -> void:
	if not is_open(app):
		return
	var s: Dictionary = app.session.snapshot
	var page := station_of(app)
	var reason := WAITING if app.modal.has_meta(PENDING) else action_block(s, app.session.own_id, page, verb, arg)
	if not reason.is_empty():
		if is_instance_valid(app.modal_feedback) and reason != WAITING:
			app.modal_feedback.text = reason
		refresh(app)
		return
	var extra := verb if arg.is_empty() else verb + ":" + arg
	var sequence: int = app.session.counter + 1
	app.modal.set_meta(PENDING, sequence)
	app.modal.set_meta(PAYLOAD, extra)
	if is_instance_valid(app.modal_feedback):
		app.modal_feedback.text = ""
	if int(app.session.perform(ACTION, _cell(page), extra)) == 0:
		_clear_pending(app, sequence)  # session 正在關閉：什麼都沒送出
	else:
		app.get_tree().create_timer(PENDING_TIMEOUT).timeout.connect(_expire.bind(app, sequence))
	refresh(app)

static func _clear_pending(app, sequence: int) -> void:
	if is_open(app) and int(app.modal.get_meta(PENDING, 0)) == sequence:
		app.modal.remove_meta(PENDING)
		app.modal.remove_meta(PAYLOAD)

## 斷線時主程式不會回覆，逾時就放開這一頁，不讓它卡死。
static func _expire(app, sequence: int) -> void:
	if not is_instance_valid(app) or not is_open(app) or int(app.modal.get_meta(PENDING, 0)) != sequence:
		return
	_clear_pending(app, sequence)
	if is_instance_valid(app.modal_feedback):
		app.modal_feedback.text = FALLBACK
	refresh(app)

static func handle_result(app, sequence: int, action: String, result: Dictionary) -> void:
	if action != ACTION or not is_open(app) or int(app.modal.get_meta(PENDING, 0)) != sequence:
		return
	var payload := str(app.modal.get_meta(PAYLOAD, ""))
	_clear_pending(app, sequence)
	var ok := bool(result.get("ok", false))
	if is_instance_valid(app.modal_feedback):
		app.modal_feedback.text = str(result.get("message", "" if ok else FALLBACK))
	if ok:
		var verb := payload.get_slice(":", 0)
		var arg := payload.substr(verb.length() + 1) if payload.contains(":") else ""
		if app.sound:
			if verb == "claim":
				app.sound.play_cue("reward")
			else:
				app.sound.defer_action("basket")
		_pop(app, _feedback_icon(app, verb, arg))
	refresh(app)

static func refresh_open(app) -> void:
	if is_open(app):
		refresh(app)

# ------------------------------------------------------------------ updates --

static func _node(app, id: String) -> Control:
	return app.modal.find_child(id, true, false) as Control if is_open(app) else null

static func _feedback_icon(app, verb: String, arg: String) -> String:
	if verb == "stock" or verb == "donate":
		return arg
	if verb == "claim":
		return World.NEW_YEAR_SEED
	if verb in ["pack","deliver"]:return "new_year_basket"
	var v := view(app.session.snapshot)
	var wanted := arg if verb == "select" else chosen_recipe(v)
	for row: Dictionary in recipe_rows():
		if str(row.id) == wanted:
			return recipe_icon_id(row)
	return World.NEW_YEAR_SEED

## 小圖示彈一下（縮減動態時直接顯示，不動畫）。
static func _pop(app, id: String) -> void:
	var sprite := _node(app, "NewYearSprite") as TextureRect
	if sprite == null:
		return
	sprite.texture = BASKET if id=="new_year_basket" else Items.icon(id)
	sprite.visible = true
	sprite.tooltip_text = "年貨籃" if id=="new_year_basket" else item_name(id)
	if bool(app.view.reduced_motion):
		sprite.scale = Vector2.ONE
		sprite.modulate = Color.WHITE
		return
	sprite.scale = Vector2(0.4, 0.4)
	sprite.modulate = Color(1, 1, 1, 0)
	var tween := sprite.create_tween()
	tween.set_parallel(true)
	tween.tween_property(sprite, "scale", Vector2.ONE, 0.28).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(sprite, "modulate:a", 1.0, 0.18)

static func _signature(rows: Array) -> String:
	var ids := PackedStringArray()
	for row: Dictionary in rows:
		ids.append(str(row.id))
	return ",".join(ids)

static func _gate_button(b: Button, why: String, pending: bool, tip: String) -> void:
	b.disabled = pending or not why.is_empty()
	b.tooltip_text = why if not why.is_empty() else tip

static func refresh(app) -> void:
	if not is_open(app):
		return
	var s: Dictionary = app.session.snapshot
	var viewer: String = app.session.own_id
	var v := view(s)
	var page := station_of(app)
	var pending: bool = app.modal.has_meta(PENDING)
	# 頭卡：進度與建議。
	var prog := progress_of(v)
	var bar := _node(app, "NewYearProgress") as ProgressBar
	if bar != null:
		bar.max_value = maxi(int(prog[1]), 1)
		bar.value = clampi(int(prog[0]), 0, maxi(int(prog[1]), 1))
	var prog_text := _node(app, "NewYearProgressText") as Label
	if prog_text != null:
		prog_text.text = "已備 %d／%d" % [int(prog[0]), int(prog[1])] if int(prog[1]) > 0 else "還沒開始備年貨"
	var advice := advice_of(v)
	var advice_label := _node(app, "NewYearAdvice") as Label
	if advice_label != null:
		advice_label.text = advice
		advice_label.visible = not advice.is_empty()
	# 狀態行：先講擋住的原因，沒擋就講這一攤該做什麼。
	var block := page_block(s, viewer, page)
	var status := _node(app, "NewYearStatus") as Label
	if status != null:
		if pending:
			status.text = WAITING
			status.add_theme_color_override("font_color", MUTED)
		elif not block.is_empty():
			status.text = block
			status.add_theme_color_override("font_color", WARN)
		else:
			status.text = str(GUIDE[page])
			status.add_theme_color_override("font_color", GOOD)
	match page:
		"board":
			_sync_recipes(app, s, viewer, v, pending)
		"stock":
			_sync_stock(app, s, viewer, v, pending)
		"pack":
			var pack := _node(app, "NewYearPack") as Button
			if pack != null:
				_gate_button(pack, action_block(s, viewer, page, "pack"), pending, "把備好的年貨裝進禮盒")
		"deliver":
			var deliver := _node(app, "NewYearDeliver") as Button
			if deliver != null:
				_gate_button(deliver, action_block(s, viewer, page, "deliver"), pending, "把禮盒送到客人手上")
			var claim := _node(app, "NewYearClaim") as Button
			if claim != null:
				_gate_button(claim, action_block(s, viewer, page, "claim"), pending, "領一份謝禮")
	_focus(app)

static func _sync_recipes(app, s: Dictionary, viewer: String, v: Dictionary, pending: bool) -> void:
	var host := _node(app, "NewYearSelects")
	if host == null:
		return
	var rows := recipe_rows()
	var sig := _signature(rows)
	if str(app.modal.get_meta("new_year_recipes", "")) != sig:
		app.modal.set_meta("new_year_recipes", sig)
		for c in host.get_children():
			host.remove_child(c)
			c.queue_free()
		for row: Dictionary in rows:
			var id := str(row.id)
			var b: Button = app.button("", _send.bind(app, "select", id))
			b.name = "NewYearSelect_" + id
			b.focus_mode = Control.FOCUS_ALL
			b.toggle_mode = true
			b.icon = Items.icon(recipe_icon_id(row))
			b.expand_icon = false
			b.add_theme_constant_override("icon_max_width", 32)
			b.add_theme_font_size_override("font_size", 15)
			b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			b.custom_minimum_size = Vector2(190, 74)
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			host.add_child(b)
	var empty := _node(app, "NewYearSelectEmpty")
	if empty != null:
		empty.visible = rows.is_empty()
	var chosen := chosen_recipe(v)
	for row: Dictionary in rows:
		var id := str(row.id)
		var b := _node(app, "NewYearSelect_" + id) as Button
		if b == null:
			continue
		var needs := PackedStringArray()
		for entry: Dictionary in item_list(row.get("items", [])):
			needs.append("%s×%d" % [item_name(str(entry.id)), int(entry.count)])
		b.text = "%s%s\n%s" % ["✓ " if id == chosen else "", item_name(id, row), "　".join(needs)]
		b.set_pressed_no_signal(id == chosen)
		_gate_button(b, action_block(s, viewer, "board", "select", id), pending, str(row.get("note", "選這一種來備")))

static func _sync_stock(app, s: Dictionary, viewer: String, v: Dictionary, pending: bool) -> void:
	var host := _node(app, "NewYearStockList")
	if host == null:
		return
	var inventory:Dictionary=s.get("players",{}).get(viewer,{}).get("inventory",{})
	var rows := stock_rows(v,inventory)
	var sig := _signature(rows)
	if str(app.modal.get_meta("new_year_stock", "")) != sig:
		app.modal.set_meta("new_year_stock", sig)
		for c in host.get_children():
			host.remove_child(c)
			c.queue_free()
		for row: Dictionary in rows:
			var id := str(row.id)
			var holder := PanelContainer.new()
			holder.name = "NewYearStockRow_" + id
			holder.add_theme_stylebox_override("panel", Pixel.paper_style())
			host.add_child(holder)
			var line := HBoxContainer.new()
			line.add_theme_constant_override("separation", 8)
			holder.add_child(line)
			var icon := picture(Items.icon(id), 32)
			icon.name = "NewYearIcon_" + id
			icon.pivot_offset = Vector2(16, 16)
			line.add_child(icon)
			var words := VBoxContainer.new()
			words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			words.add_theme_constant_override("separation", 0)
			line.add_child(words)
			_label(app, words, "NewYearStockName_" + id, 15, INK, false)
			_label(app, words, "NewYearStockNote_" + id, 13, MUTED, false)
			var take := _button(app, line, "NewYearStock_" + id, "領備品（免費）", _send.bind(app, "stock", id))
			take.custom_minimum_size.x = 112
			var give := _button(app, line, "NewYearDonate_" + id, "捐出自己的", _send.bind(app, "donate", id))
			give.custom_minimum_size.x = 104
	var taste := _node(app, "NewYearTaste") as Button
	if taste != null:
		taste.disabled = not page_block(s,viewer,"stock").is_empty()
	for row: Dictionary in rows:
		var id := str(row.id)
		var need := int(row.get("need", 0))
		var have := int(row.get("have", 0))
		var own := int(row.get("own", 0))
		var name_label := _node(app, "NewYearStockName_" + id) as Label
		if name_label != null:
			name_label.text = "%s　%s" % [item_name(id, row), ("✓ 夠了" if have >= need else "%d／%d" % [have, need]) if need > 0 else ("已備 %d" % have)]
		var note_label := _node(app, "NewYearStockNote_" + id) as Label
		if note_label != null:
			note_label.text = "攤位備品免費領・自己的也可以捐（背包 %d）" % own
		var take := _node(app, "NewYearStock_" + id) as Button
		if take != null:
			_gate_button(take, action_block(s, viewer, "stock", "stock", id), pending, "領一份攤位備品，不用花鈴幣")
		var give := _node(app, "NewYearDonate_" + id) as Button
		if give != null:
			_gate_button(give, action_block(s, viewer, "stock", "donate", id), pending, "把自己背包裡的一份捐出來（自願）")

static func _focus(app) -> void:
	if not is_open(app):
		return
	var owner: Control = (app.modal as Control).get_viewport().gui_get_focus_owner()
	if owner != null and app.modal.is_ancestor_of(owner) and owner.is_visible_in_tree() and not (owner is Button and (owner as Button).disabled):
		return
	for b in app.modal.find_children("NewYear*", "Button", true, false):
		var button := b as Button
		if button.is_visible_in_tree() and not button.disabled and button.focus_mode == Control.FOCUS_ALL:
			button.grab_focus()
			return
