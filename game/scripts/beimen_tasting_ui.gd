extends RefCounted
## 夏「北門鹹甜交換桌」玩家頁。規則與進度都在伺服器；這裡只讀本人快照 "beimen_tasting_view"，
## 並用 session.perform("beimen_tasting", 站點格子, 動詞[:參數]) 送動作（extra 為單一字串）：
##   "choose:<flavor>:<salt>"  flavor = cracker | rice_ball，salt = own | stall
##   "shape"   "wrap"   "exchange"
## 三個站點共用一頁，只顯示該站能做的事：
##   flag      站牌旗：只有本地方向提示，不送任何動作。
##   craft     工寮試吃桌：choose → shape → wrap（落鹽、翻面、包紙）。
##   exchange  堤邊交換長桌：exchange、可選的 17:30 桌燈短演出（純本機）、歷年小卡。
## 結構只建一次；refresh() 只改文字與可見性。揭示動畫只在動作成功後本機播放，可略過；
## 縮減動態時直接顯示靜態結果畫面。快照缺欄位時全部有安全預設，不會報錯。
##
## ── 快照 view 欄位（全部選填）────────────────────────────────────────────
##   phase "invite"|"open"|"replay"|"upcoming"|"closed"　year (從 1 起)
##   step "choose"|"shape"|"wrap"|"exchange"|"done"　flavor "cracker"|"rice_ball"
##   salt_source "own"|"stall"　own_salt 自有海鹽數
##   選用：can_perform / performance (bool，桌燈演出可看)、history (Array of {year, flavor, salt_source})
##
const World = preload("res://scripts/world.gd")
const Pixel = preload("res://scripts/inventory_pixel_theme.gd")
const SaltArt = preload("res://scripts/salt_art.gd")
const HostArt = preload("res://scripts/beimen_tasting_art.gd")

const LAYOUT := "beimen_tasting"
const ACTION := "beimen_tasting"
const VIEW_KEY := "beimen_tasting_view"
const TITLE := "北門鹹甜交換桌"
const SITES := ["flag", "craft", "exchange"]
const PHASES := ["invite", "open", "replay", "upcoming", "closed"]
const STEPS := ["choose", "shape", "wrap", "exchange", "done"]
const FLAVORS := ["cracker", "rice_ball"]
const SALTS := ["own", "stall"]
const FLAVOR_NAMES := {"cracker": "鹽糖米餅", "rice_ball": "鹽花米糰"}
const SALT_NAMES := {"own": "自己曬的鹽", "stall": "現場的鹽"}
const RICE_BALL_PATH := "res://assets/ui-inventory/star-rice-ball.png"

const SITE_META := "beimen_site"
const PENDING := "beimen_pending"
const PENDING_AT := "beimen_pending_at"
const PAYLOAD := "beimen_payload"
const SIG := "beimen_sig"
const PENDING_TIMEOUT_MS := 6000
const DURATION := 2.0
const INK := Color("303e32")
const WARN := Color("9c4b32")
const GOOD := Color("3e664b")
const MUTED := Color("7a6f58")
const DEFAULT_FAIL := "這一步沒有完成，請再試一次。"

static var _swatches: Dictionary = {}

# ------------------------------------------------------------ pure helpers --

static func view(s: Dictionary) -> Dictionary:
	var v: Variant = s.get(VIEW_KEY, {})
	return v if v is Dictionary else {}

static func norm_site(site: String) -> String:
	return site if site in SITES else "flag"

static func phase_of(s: Dictionary) -> String:
	var v := str(view(s).get("phase", "upcoming"))
	return v if v in PHASES else "upcoming"

static func active(s: Dictionary) -> bool:
	return phase_of(s) in ["open", "replay"]

static func year_of(s: Dictionary) -> int:
	return maxi(1, int(view(s).get("year", 1)))

static func step_of(s: Dictionary) -> String:
	var v := str(view(s).get("step", "choose"))
	return v if v in STEPS else "choose"

static func flavor_of(s: Dictionary) -> String:
	var v := str(view(s).get("flavor", ""))
	return v if v in FLAVORS else ""

static func salt_of(s: Dictionary) -> String:
	var v := str(view(s).get("salt_source", ""))
	return v if v in SALTS else ""

static func own_salt(s: Dictionary) -> int:
	var v: Variant = view(s).get("own_salt", 0)
	return maxi(0, int(v)) if v is int or v is float else 0

static func flavor_name(id: String) -> String:
	return str(FLAVOR_NAMES.get(id, "點心"))

static func salt_name(id: String) -> String:
	return str(SALT_NAMES.get(id, "鹽"))

## 桌燈演出：優先看伺服器旗標；沒有旗標時，只在已完成交換後才開放。
static func can_perform(s: Dictionary) -> bool:
	var v := view(s)
	for key in ["can_perform", "performance"]:
		if v.has(key):
			var f: Variant = v[key]
			return f is bool and f
	return active(s) and step_of(s) == "done"

## 歷年小卡：[{year, flavor, salt_source}]，缺欄位的略過；本年已完成但沒有紀錄時補一筆。
static func history(s: Dictionary) -> Array:
	var out: Array = []
	var raw: Variant = view(s).get("history", [])
	if raw is Array:
		for e in raw:
			if e is Dictionary and str(e.get("flavor", "")) in FLAVORS:
				out.append({"year": maxi(1, int(e.get("year", 1))), "flavor": str(e.flavor),
					"salt_source": str(e.get("salt_source", ""))})
	if out.is_empty() and step_of(s) == "done" and flavor_of(s) != "":
		out.append({"year": year_of(s), "flavor": flavor_of(s), "salt_source": salt_of(s)})
	return out

static func history_text(s: Dictionary) -> String:
	var lines: Array[String] = []
	var rows := history(s)
	for i in range(maxi(0, rows.size() - 4), rows.size()):
		var e: Dictionary = rows[i]
		var salt := str(e.salt_source)
		lines.append("第 %d 年・%s%s" % [int(e.year), flavor_name(str(e.flavor)), "・" + salt_name(salt) if salt in SALTS else ""])
	return "\n".join(lines)

static func request(verb: String, arg: String = "") -> String:
	return verb if arg.is_empty() else "%s:%s" % [verb, arg]

static func choose_extra(flavor: String, salt: String) -> String:
	return request("choose", "%s:%s" % [flavor, salt])

## 站點格子；找不到回 Vector2i(-1,-1)。
static func cell_for(site: String, snapshot: Dictionary) -> Vector2i:
	return World.BEIMEN_TASTING_VENUE.sites(float(snapshot.get("time", 0.0))).get(norm_site(site), Vector2i(-1, -1))

## 該站現在能不能送這一步（伺服器仍會再驗證）。
static func allowed(s: Dictionary, extra: String, site: String) -> bool:
	site = norm_site(site)
	if not active(s):
		return false
	var step := step_of(s)
	var parts := extra.split(":")
	match parts[0]:
		"choose":
			if site != "craft" or step != "choose" or parts.size() != 3:
				return false
			if not (parts[1] in FLAVORS and parts[2] in SALTS):
				return false
			return parts[2] != "own" or own_salt(s) >= 1
		"shape":
			return site == "craft" and step == "shape" and parts.size() == 1
		"wrap":
			return site == "craft" and step == "wrap" and parts.size() == 1
		"exchange":
			return site == "exchange" and step == "exchange" and parts.size() == 1
	return false

## main 用：有 view 才開活動頁，否則維持原本的說明。
static func wants_page(s: Dictionary, site: String) -> bool:
	return site in SITES and not view(s).is_empty()

## 一行提示：[文字, Color]。
static func status_text(s: Dictionary, site: String) -> Array:
	site = norm_site(site)
	if view(s).is_empty():
		return ["北門的鹹甜交換桌還沒有消息。", MUTED]
	match phase_of(s):
		"invite":
			return ["阿曬說明天在北門開市，到時候來逛。", INK]
		"upcoming":
			return ["鹹甜交換桌還沒到。", MUTED]
		"closed":
			return ["今天的交換桌收攤了。", MUTED]
	var step := step_of(s)
	var dish := flavor_name(flavor_of(s))
	if site == "flag":
		return ["市集開了。照下面的路標走就好。", INK] if step != "done" else ["今天的點心都換好了，慢慢逛。", GOOD]
	if site == "craft":
		match step:
			"choose":
				return ["挑一款口味，再選鹽從哪裡來。", INK]
			"shape":
				return ["%s備好了。按「整形」。" % dish, INK]
			"wrap":
				return ["整形好了。按「包紙」。", INK]
			"exchange":
				return ["點心包好了。拿去交換長桌。", GOOD]
		return ["這一份已經換好了。", GOOD]
	match step:
		"exchange":
			return ["把包好的%s放上長桌，換一份回來。" % dish, INK]
		"done":
			return ["交換好了，小卡收進手帳。", GOOD]
	return ["先到工寮試吃桌做一份點心。", MUTED]

static func words_line(s: Dictionary) -> String:
	if not active(s):
		return ""
	var story: Dictionary = view(s).get("story", {})
	return str(story.get("text", ""))

static func open_host(game) -> void:
	var snapshot: Dictionary = game.session.snapshot
	var host: Dictionary = snapshot.get(World.BEIMEN_TASTING_HOST.ID, {})
	if host.is_empty() or not view(snapshot).get("available", false):
		return
	var story: Dictionary = view(snapshot).get("story", {})
	var name_text := str(host.name)
	var body: VBoxContainer = game._open_modal(name_text + "・北門交換桌", false, true)
	game.modal.set_meta("life_modal_layout", LAYOUT)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	body.add_child(row)
	var portrait := TextureRect.new()
	portrait.name = "BeimenHostPortrait"
	portrait.texture = SaltArt.portrait_texture() if name_text == "阿曬" else HostArt.portrait()
	portrait.custom_minimum_size = Vector2(82, 96)
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	portrait.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	row.add_child(portrait)
	var copy := VBoxContainer.new()
	copy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(copy)
	_note(game, copy, "BeimenHostStory", str(story.get("text", "")))
	_note(game, copy, "BeimenHostOyster", "夏 10、11 日去東石看看吧。阿珠會在蚵棚教大家串蚵殼，就在這站搭沿海公車。")
	var calendar := _local_button(game, body, "BeimenHostOysterCalendar", "翻到東石蚵棚日", game._festival_calendar_open.bind(World.DONGSHI_OYSTER.KEY))
	calendar.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	game._layout_preview.call_deferred()
	calendar.grab_focus.call_deferred()

static func open_album(game, back: Callable) -> void:
	var body: VBoxContainer = game._open_modal("北門試吃小卡", false, true)
	game.modal.set_meta("life_modal_layout", LAYOUT)
	var cards: Array = game.session.snapshot.get(World.BEIMEN_TASTING_VENUE.ALBUM_KEY, [])
	for index in range(cards.size() - 1, -1, -1):
		var card: Dictionary = cards[index]
		var paper := PanelContainer.new()
		paper.add_theme_stylebox_override("panel", Pixel.paper_style())
		body.add_child(paper)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		paper.add_child(row)
		var icon := TextureRect.new()
		icon.texture = _swatch(str(card.flavor))
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.custom_minimum_size = Vector2(48, 48)
		row.add_child(icon)
		var text: Label = game.label("第 %d 年　%s\n%s%s" % [int(card.year), flavor_name(str(card.flavor)),
			salt_name(str(card.salt_source)), "・補玩" if card.get("replay", false) else ""], 17)
		text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(text)
	body.add_child(game.button("返回手帳", back))
	game._layout_preview.call_deferred()

static func _swatch(id: String) -> Texture2D:
	if _swatches.has(id):
		return _swatches[id]
	var tex: Texture2D = null
	if id == "rice_ball" and ResourceLoader.exists(RICE_BALL_PATH):
		tex = load(RICE_BALL_PATH) as Texture2D
	if tex == null:
		var image := Image.create(20, 20, false, Image.FORMAT_RGBA8)
		var tone := Color("d9b36b") if id == "cracker" else Color("f4efe0")
		var dark := tone.darkened(0.3)
		for y in 20:
			for x in 20:
				var d := Vector2(x - 9.5, y - 9.5).length()
				if d <= 8.5:
					image.set_pixel(x, y, dark if d > 7.0 or (id == "cracker" and (x * 3 + y * 5) % 11 == 0) else tone)
		tex = ImageTexture.create_from_image(image)
	_swatches[id] = tex
	return tex

# ---------------------------------------------------------------- structure --

static func is_open(game) -> bool:
	return is_instance_valid(game.modal) and game.modal.has_meta(SITE_META)

static func _site(game) -> String:
	return str(game.modal.get_meta(SITE_META, "flag")) if is_open(game) else "flag"

static func _name(node: Control, text: String) -> void:
	node.tooltip_text = text
	if "accessibility_name" in node:
		node.set("accessibility_name", text)

static func open(game, site: String = "flag") -> void:
	site = norm_site(site)
	var body: VBoxContainer = game._open_modal(TITLE, false, true)
	game.modal.set_meta("life_modal_layout", LAYOUT)
	game.modal.set_meta(SITE_META, site)
	game.modal.set_meta(SIG, 0)
	body.add_theme_constant_override("separation", 8)
	var scene := Scene.new()
	scene.name = "BeimenTastingScene"
	scene.reduced_motion = bool(game.view.reduced_motion)
	scene.finished.connect(refresh_open.bind(game))
	body.add_child(scene)
	var status: Label = game.label("", 20)
	status.name = "BeimenTastingStatus"
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(status)
	var words: Label = game.label("", 17)
	words.name = "BeimenTastingWords"
	words.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	words.add_theme_color_override("font_color", INK)
	body.add_child(words)
	_build_flag(game, body)
	_build_craft(game, body)
	_build_exchange(game, body)
	refresh(game)
	game._layout_preview.call_deferred()
	_focus.call_deferred(game)

static func _row(parent: Node, id: String) -> HFlowContainer:
	var row := HFlowContainer.new()
	row.name = id
	row.add_theme_constant_override("h_separation", 8)
	row.add_theme_constant_override("v_separation", 6)
	parent.add_child(row)
	return row

static func _box(parent: Node, id: String) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.name = id
	box.add_theme_constant_override("separation", 6)
	parent.add_child(box)
	return box

static func _note(game, parent: Node, id: String, text: String) -> Label:
	var l: Label = game.label(text, 17)
	l.name = id
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_color_override("font_color", INK)
	parent.add_child(l)
	return l

static func _button(game, parent: Node, id: String, caption: String, extra: String) -> Button:
	var b: Button = game.button(caption, _send.bind(game, extra))
	b.name = id
	b.focus_mode = Control.FOCUS_ALL
	b.custom_minimum_size = Vector2(0, 40)
	b.add_theme_font_size_override("font_size", 17)
	parent.add_child(b)
	return b

static func _local_button(game, parent: Node, id: String, caption: String, callback: Callable) -> Button:
	var b: Button = game.button(caption, callback)
	b.name = id
	b.focus_mode = Control.FOCUS_ALL
	b.custom_minimum_size = Vector2(0, 40)
	b.add_theme_font_size_override("font_size", 17)
	parent.add_child(b)
	return b

static func _build_flag(game, body: VBoxContainer) -> void:
	var box := _box(body, "BeimenTastingFlag")
	var paper := PanelContainer.new()
	paper.add_theme_stylebox_override("panel", Pixel.paper_style())
	box.add_child(paper)
	var lines := VBoxContainer.new()
	lines.add_theme_constant_override("separation", 4)
	paper.add_child(lines)
	_note(game, lines, "BeimenTastingWayCraft", "① 工寮旁：聞香試吃桌，做一份點心。")
	_note(game, lines, "BeimenTastingWayExchange", "② 堤邊：交換長桌，換另一種口味。")
	_note(game, lines, "BeimenTastingWayRain", "下雨或補玩時，交換長桌在工寮旁。")
	_note(game, lines, "BeimenTastingWayLamp", "傍晚 17:30 起，長桌會亮燈。")
	var next: Label = _note(game, box, "BeimenTastingNext", "")
	next.add_theme_color_override("font_color", GOOD)

static func _build_craft(game, body: VBoxContainer) -> void:
	var box := _box(body, "BeimenTastingCraft")
	var choices := _row(box, "BeimenTastingChoices")
	for flavor in FLAVORS:
		for salt in SALTS:
			var b := _button(game, choices, "BeimenTastingChoice_%s_%s" % [flavor, salt], "", choose_extra(flavor, salt))
			b.icon = _swatch(flavor)
			b.expand_icon = true
			b.add_theme_constant_override("icon_max_width", 28)
			b.custom_minimum_size = Vector2(250, 44)
	var salt_note: Label = _note(game, box, "BeimenTastingSaltNote", "")
	salt_note.add_theme_font_size_override("font_size", 15)
	salt_note.add_theme_color_override("font_color", MUTED)
	var acts := _row(box, "BeimenTastingCraftActions")
	_button(game, acts, "BeimenTastingShape", "整形", "shape")
	_button(game, acts, "BeimenTastingWrap", "包紙", "wrap")

static func _build_exchange(game, body: VBoxContainer) -> void:
	var box := _box(body, "BeimenTastingExchange")
	var acts := _row(box, "BeimenTastingExchangeActions")
	_button(game, acts, "BeimenTastingTrade", "放上長桌交換", "exchange")
	_local_button(game, acts, "BeimenTastingLamp", "看阿曬點桌燈", _lamp.bind(game))
	_local_button(game, acts, "BeimenTastingSkip", "略過動畫", _skip.bind(game))
	var card := PanelContainer.new()
	card.name = "BeimenTastingCard"
	card.add_theme_stylebox_override("panel", Pixel.paper_style())
	var card_text: Label = game.label("", 17)
	card_text.name = "BeimenTastingHistory"
	card_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	card_text.add_theme_color_override("font_color", INK)
	card.add_child(card_text)
	box.add_child(card)

## main._layout_preview：置中、高度跟著內容；1024×640 大字也塞得進。
static func layout(game, bounds: Vector2) -> void:
	var modal: Control = game.modal
	var width := minf(660.0, bounds.x - 24.0)
	var cap := bounds.y - 16.0
	var height := minf(cap, 520.0)
	modal.size.x = width
	var outer := modal.find_child("ModalScroll", true, false) as Control
	var content := modal.find_child("ModalContent", true, false) as Control
	if outer != null and content != null:
		var chrome: float = modal.get_combined_minimum_size().y - outer.get_combined_minimum_size().y
		height = minf(cap, chrome + content.get_combined_minimum_size().y + 2.0)
	modal.size = Vector2(width, height)
	modal.position = Vector2(floorf((bounds.x - width) / 2.0), floorf((bounds.y - height) / 2.0))

# ------------------------------------------------------------------ actions --

static func _clear_pending(game) -> void:
	game.modal.remove_meta(PENDING)
	game.modal.remove_meta(PENDING_AT)
	game.modal.remove_meta(PAYLOAD)

static func _pending(game) -> bool:
	if not game.modal.has_meta(PENDING):
		return false
	# 結果一直沒回來（斷線或被丟掉）就放行，避免整頁卡住。
	if Time.get_ticks_msec() - int(game.modal.get_meta(PENDING_AT, 0)) > PENDING_TIMEOUT_MS:
		_clear_pending(game)
		return false
	return true

static func _feedback(game, text: String) -> void:
	if is_instance_valid(game.modal_feedback):
		game.modal_feedback.text = text

static func _send(game, extra: String) -> void:
	if not is_open(game) or _pending(game):
		return
	var s: Dictionary = game.session.snapshot
	var site := _site(game)
	if not allowed(s, extra, site):
		refresh(game)
		return
	var cell := cell_for(site, s)
	if cell == Vector2i(-1, -1):
		_feedback(game, "這張桌子還找不到位置。")
		return
	# 先記下序號再送：本機主機的結果可能同一幀就回來。
	var sequence: int = game.session.counter + 1
	game.modal.set_meta(PENDING, sequence)
	game.modal.set_meta(PENDING_AT, Time.get_ticks_msec())
	game.modal.set_meta(PAYLOAD, extra)
	_feedback(game, "")
	if int(game.session.perform(ACTION, cell, extra)) == 0:
		if is_open(game) and int(game.modal.get_meta(PENDING, 0)) == sequence:
			_clear_pending(game)  # 連線正在關閉：沒有送出任何東西
	refresh(game)

static func handle_result(game, sequence: int, action: String, result: Dictionary) -> void:
	if action != ACTION or not is_open(game) or int(game.modal.get_meta(PENDING, 0)) != sequence:
		return
	var payload := str(game.modal.get_meta(PAYLOAD, ""))
	_clear_pending(game)
	var ok := bool(result.get("ok", false))
	var message := str(result.get("message", ""))
	if not ok and message.is_empty():
		message = DEFAULT_FAIL
	_feedback(game, message)
	if ok:
		var verb := payload.get_slice(":", 0)
		if game.sound:
			game.sound.play_cue("reward" if verb == "exchange" else ("build_set" if verb == "wrap" else "shell_chime"))
		_play(game, verb, payload)
	refresh(game)
	_focus(game)

static func refresh_open(game) -> void:
	if is_open(game):
		refresh(game)

static func _scene(game) -> Scene:
	return _node(game, "BeimenTastingScene") as Scene

static func _play(game, verb: String, payload: String = "") -> void:
	var scene := _scene(game)
	if scene == null:
		return
	scene.reduced_motion = bool(game.view.reduced_motion)
	var parts := payload.split(":")
	if verb == "choose" and parts.size() == 3:
		scene.flavor = parts[1]
		scene.salt = parts[2]
	scene.start(verb)

static func _lamp(game) -> void:  # 本機演出，不送任何請求。
	if not is_open(game) or _pending(game) or _site(game) != "exchange" or not can_perform(game.session.snapshot):
		return
	if game.sound:
		game.sound.play_cue("shell_chime")
	_play(game, "lamp")
	refresh(game)

static func _skip(game) -> void:
	var scene := _scene(game) if is_open(game) else null
	if scene != null:
		scene.stop()  # 播放中才會 emit finished → refresh

# ------------------------------------------------------------------ updates --

static func _node(game, id: String) -> Control:
	return game.modal.find_child(id, true, false) as Control if is_open(game) else null

static func _set_text(node: Control, text: String) -> void:
	if node != null and node.get("text") != text:
		node.set("text", text)

static func _set_visible(node: Control, shown: bool) -> void:
	if node != null and node.visible != shown:
		node.visible = shown

static func _set_enabled(node: Control, enabled: bool) -> void:
	if node is Button and (node as Button).disabled == enabled:
		(node as Button).disabled = not enabled

static func refresh(game) -> void:
	if not is_open(game):
		return
	var s: Dictionary = game.session.snapshot
	var site := _site(game)
	var step := step_of(s)
	var on := active(s)
	var busy := _pending(game)
	var scene := _scene(game)
	var playing := scene != null and scene.playing
	var line := status_text(s, site)
	var status := _node(game, "BeimenTastingStatus") as Label
	_set_text(status, str(line[0]))
	if status != null:
		status.add_theme_color_override("font_color", line[1])
	var words := words_line(s)
	_set_text(_node(game, "BeimenTastingWords"), words)
	_set_visible(_node(game, "BeimenTastingWords"), words != "")

	# 站牌：只有方向。
	_set_visible(_node(game, "BeimenTastingFlag"), site == "flag")
	var next := ""
	if site == "flag" and on:
		var outside := cell_for("exchange", s) == World.BEIMEN_TASTING_VENUE.OPEN_SITES.exchange
		next = "下一站：工寮試吃桌。" if step in ["choose", "shape", "wrap"] else (("下一站：堤邊交換長桌。" if outside else "下一站：工寮旁的交換長桌。") if step == "exchange" else "")
	_set_text(_node(game, "BeimenTastingNext"), next)
	_set_visible(_node(game, "BeimenTastingNext"), next != "")

	# 工寮：選口味與鹽，整形，包紙。
	_set_visible(_node(game, "BeimenTastingCraft"), site == "craft")
	var choosing := on and step == "choose" and not playing
	_set_visible(_node(game, "BeimenTastingChoices"), choosing)
	for flavor in FLAVORS:
		for salt in SALTS:
			var b := _node(game, "BeimenTastingChoice_%s_%s" % [flavor, salt]) as Button
			if b == null:
				continue
			var extra := choose_extra(flavor, salt)
			var caption := "%s・%s" % [flavor_name(flavor), salt_name(salt)]
			if salt == "own":
				caption += "（剩 %d）" % own_salt(s)
			_set_text(b, caption)
			_name(b, "做%s，用%s" % [flavor_name(flavor), salt_name(salt)])
			_set_enabled(b, allowed(s, extra, site) and not busy)
	var salt_note := ""
	if choosing:
		salt_note = "自己的海鹽夠就能用；沒有也能領現場的鹽。" if own_salt(s) < 1 else "你有 %d 份自己曬的鹽，也可以領現場的鹽。" % own_salt(s)
	_set_text(_node(game, "BeimenTastingSaltNote"), salt_note)
	_set_visible(_node(game, "BeimenTastingSaltNote"), salt_note != "")
	for pair in [["BeimenTastingShape", "shape"], ["BeimenTastingWrap", "wrap"]]:
		var act := _node(game, str(pair[0]))
		var can := allowed(s, str(pair[1]), site)
		_set_visible(act, can and not playing)
		_set_enabled(act, can and not busy)
	_set_visible_if_any(game, "BeimenTastingCraftActions")

	# 長桌：交換、桌燈、小卡。
	_set_visible(_node(game, "BeimenTastingExchange"), site == "exchange")
	var trade := allowed(s, "exchange", site)
	_set_visible(_node(game, "BeimenTastingTrade"), trade and not playing)
	_set_enabled(_node(game, "BeimenTastingTrade"), trade and not busy)
	var lamp := site == "exchange" and can_perform(s)
	_set_visible(_node(game, "BeimenTastingLamp"), lamp and not playing)
	_set_enabled(_node(game, "BeimenTastingLamp"), lamp and not busy)
	var story: Dictionary = view(s).get("story", {})
	_set_text(_node(game, "BeimenTastingLamp"), "再看一次桌燈" if scene != null and scene.lit else "看%s點桌燈" % story.get("host", "居民"))
	_set_visible(_node(game, "BeimenTastingSkip"), playing)
	_set_visible_if_any(game, "BeimenTastingExchangeActions")
	var note := history_text(s)
	_set_text(_node(game, "BeimenTastingHistory"), note)
	_set_visible(_node(game, "BeimenTastingCard"), note != "")

	if scene != null:
		scene.reduced_motion = bool(game.view.reduced_motion)
		var fl := flavor_of(s)
		if fl != "":
			scene.flavor = fl
		var sa := salt_of(s)
		if sa != "":
			scene.salt = sa
		scene.present({"level": STEPS.find(step), "label": str(line[0]), "show_lamp": site == "exchange"})
	var signature := hash([site, line, view(s), busy, playing, note])
	if signature != int(game.modal.get_meta(SIG, 0)):
		game.modal.set_meta(SIG, signature)
		game._layout_preview.call_deferred()
	_focus(game)

static func _set_visible_if_any(game, id: String) -> void:
	var row := _node(game, id)
	if row == null:
		return
	var any := false
	for c in row.get_children():
		any = any or (c as Control).visible
	_set_visible(row, any)

# -------------------------------------------------------------------- focus --

static func _usable(control: Control) -> bool:
	return control != null and control.is_visible_in_tree() and control.focus_mode == Control.FOCUS_ALL \
		and not (control is BaseButton and (control as BaseButton).disabled)

static func _next_control(game) -> Control:
	var order: Array = ["BeimenTastingShape", "BeimenTastingWrap", "BeimenTastingTrade"]
	for flavor in FLAVORS:
		for salt in ["stall", "own"]:
			order.append("BeimenTastingChoice_%s_%s" % [flavor, salt])
	order.append_array(["BeimenTastingLamp", "BeimenTastingSkip"])
	for id in order:
		var control := _node(game, str(id))
		if _usable(control):
			return control
	return null

static func _focus(game) -> void:
	if not is_open(game):
		return
	var owner: Control = (game.modal as Control).get_viewport().gui_get_focus_owner()
	if owner != null and game.modal.is_ancestor_of(owner) and _usable(owner):
		return
	var next := _next_control(game)
	if next != null:
		next.grab_focus()

# -------------------------------------------------------------------- scene --

## 小桌畫面。level 0..4 = choose / shape / wrap / exchange / done 的靜態畫面。
## start(verb) 在成功後播一小段（choose 落鹽、shape 翻面、wrap 包紙、exchange 換盤、lamp 桌燈），
## stop() 或播完回到靜態並 emit finished。縮減動態：start() 不動畫，只畫結果。
class Scene extends Control:
	signal finished
	const HEIGHT := 132.0
	const LANDSCAPE := preload("res://assets/life-art/festival-scenes/beimen-mirror-night.webp")
	const TABLE := preload("res://assets/ui-life/rounded-wood-table-wide.png")
	const CAKES := preload("res://assets/life-art/festival-scenes/moon-supper-cakes.png")
	const LANTERN := preload("res://scripts/warm_lantern_night_art.gd")
	const PAPER := Color("f6efdc")
	const STRING := Color("c9704f")

	var reduced_motion := false
	var playing := false
	var lit := false
	var level := 0
	var flavor := "cracker"
	var salt := "stall"
	var show_lamp := false
	var _anim := ""
	var _t := 0.0
	var _view_level := 0
	var _local_level := -1

	func _init() -> void:
		custom_minimum_size = Vector2(0, HEIGHT)
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		set_process(false)

	func present(state: Dictionary) -> void:
		# 快照可能比本機揭示慢一拍：只在快照追上或倒退（換年重來）時放掉本機等級。
		var seen := clampi(int(state.get("level", 0)), 0, 4)
		if seen < _view_level or seen >= _local_level:
			_local_level = -1
		_view_level = seen
		level = maxi(seen, _local_level)
		show_lamp = bool(state.get("show_lamp", false))
		set("accessibility_description", str(state.get("label", "")))
		tooltip_text = str(state.get("label", ""))
		queue_redraw()

	func start(verb: String) -> void:
		_anim = verb
		_t = 0.0
		if verb == "lamp":
			lit = true
		else:
			level = clampi(["choose", "shape", "wrap", "exchange"].find(verb) + 1, 0, 4)
			_local_level = level
		if reduced_motion:
			playing = false
			set_process(false)
			queue_redraw()
			return
		playing = true
		set_process(true)
		queue_redraw()

	func stop() -> void:
		var was := playing
		playing = false
		_anim = ""
		set_process(false)
		queue_redraw()
		if was:
			finished.emit()

	func _process(delta: float) -> void:
		_t += delta
		if _t >= DURATION:
			stop()
			return
		queue_redraw()

	func _p() -> float:
		return clampf(_t / DURATION, 0.0, 1.0) if playing else 1.0

	func _draw() -> void:
		var w := size.x
		draw_texture_rect_region(LANDSCAPE, Rect2(0, 0, w, HEIGHT), Rect2(0, 22, 720, 155))
		var center := floorf(w * 0.5)
		var table_width := minf(w * 0.7, 248.0)
		draw_texture_rect(TABLE, Rect2(center - table_width * 0.5, 86, table_width, 48), false)
		var left := Vector2(center - table_width * 0.24, 95)
		var right := Vector2(center + table_width * 0.24, 95)
		if show_lamp:
			_lamp(Vector2(center, 94))
		_stage(left, right)

	func _lamp(base: Vector2) -> void:
		if lit:
			var pulse := 0.5 + 0.5 * sin(_t * 6.0) if playing else 0.7
			draw_texture_rect(LANTERN.pool("harvest"), Rect2(base - Vector2(76, 84), Vector2(152, 115)), false, Color(1.0, 0.83, 0.51, 0.5 + pulse * 0.4))
		draw_texture_rect(LANTERN.LAMP, Rect2(base - Vector2(18, 50), Vector2(36, 50)), false, Color.WHITE if lit else Color(0.8, 0.78, 0.67))

	func _stage(left: Vector2, right: Vector2) -> void:
		var p := _p()
		if level == 0:
			_texture(ItemArtProxy.rice(), left, 2.0)
			_salt_pile(right)
			return
		if level >= 4:
			var swap := _anim == "exchange" and playing
			var a := left.lerp(right, p) if swap else left
			var b := right.lerp(left, p) if swap else right
			_item(a, flavor, true, 1.0)
			_item(b, "rice_ball" if flavor == "cracker" else "cracker", true, 1.0)
			return
		var sx := 1.0
		if _anim == "shape" and playing:
			sx = snappedf(absf(cos(p * TAU)), 0.25)
		_item(left, flavor, level >= 3, maxf(sx, 0.25), level == 1)
		if _anim == "wrap" and playing:
			var cover := Rect2(left.x - 18, left.y - 30, 36.0 * p, 30)
			draw_rect(cover, PAPER)
		if _anim == "choose" and playing:
			for i in 7:
				var q := clampf(p * 1.4 - float(i) * 0.08, 0.0, 1.0)
				if q > 0.0 and q < 1.0:
					draw_rect(Rect2(left.x - 10 + (i * 7) % 20, left.y - 80 + q * 56.0, 3, 3), Color.WHITE)

	func _salt_pile(at: Vector2) -> void:
		var tex := ItemArtProxy.salt()
		if tex != null:
			_texture(tex, at, 2.0)
			return
		for i in 6:
			draw_rect(Rect2(at.x - 12 + i * 4, at.y - 6 - (i % 3) * 3, 4, 4), Color.WHITE)

	func _texture(tex: Texture2D, at: Vector2, factor: float) -> void:
		if tex == null:
			draw_circle(at - Vector2(0, 14), 12.0, Color("f4efe0"))
			return
		var sz := tex.get_size() * factor
		sz = sz.min(Vector2(52, 52)) if sz.x > 52 or sz.y > 52 else sz
		draw_texture_rect(tex, Rect2((at - Vector2(sz.x * 0.5, sz.y)).round(), sz), false)

	func _item(at: Vector2, kind: String, wrapped: bool, sx: float, salted: bool = false) -> void:
		var half := 20.0 * sx
		if kind == "rice_ball":
			var tex := ItemArtProxy.rice_ball()
			if tex != null:
				var sz := Vector2(44.0 * sx, 44.0)
				draw_texture_rect(tex, Rect2((at - Vector2(sz.x * 0.5, sz.y)).round(), sz), false)
			else:
				draw_circle(at - Vector2(0, 18), 18.0, Color("f4efe0"))
				draw_rect(Rect2(at.x - 8, at.y - 14, 16, 12), Color("2f3b32"))
		else:
			draw_texture_rect(CAKES, Rect2(at.x - half, at.y - 40, half * 2.0, 40), false)
		if salted:
			for i in 6:
				draw_rect(Rect2(at.x - 12 + i * 4, at.y - 28 - (i % 3) * 3, 3, 3), Color.WHITE)
		if wrapped:
			draw_rect(Rect2(at.x - half - 2, at.y - 34, half * 2.0 + 4, 32), PAPER)
			draw_rect(Rect2(at.x - half - 2, at.y - 20, half * 2.0 + 4, 3), STRING)
			draw_rect(Rect2(at.x - 3, at.y - 24, 6, 10), STRING)


## 素材取得集中在這裡，缺素材時回 null，由 Scene 用像素圖形補上。
class ItemArtProxy:
	static func rice() -> Texture2D:
		return preload("res://scripts/inventory_item_art.gd").icon("rice")

	static func salt() -> Texture2D:
		return preload("res://scripts/inventory_item_art.gd").icon("sea_salt")

	static func rice_ball() -> Texture2D:
		return load("res://assets/ui-inventory/star-rice-ball.png") as Texture2D if ResourceLoader.exists("res://assets/ui-inventory/star-rice-ball.png") else null
