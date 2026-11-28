extends RefCounted
## 第 19 章「中秋柚香月宴」事件頁（規則與進度在 World／session，這裡只讀快照 own_moon_supper、
## 送 "moon_supper" 動作）。入口：渡口共餐桌與公告板節慶日曆連結。
## 一頁、很少字：事件畫面（月亮、桌燈、長桌、居民）→ 一行提示 → 一行居民話 → 目前能按的按鈕。
## 結構只建一次，refresh() 依快照改可見性與文字；縮減動態時月亮與桌燈直接顯示最終狀態。
const World = preload("res://scripts/world.gd")
const OrchardArt = preload("res://scripts/madou_orchard_art.gd")
const Art = preload("res://scripts/moon_supper_art.gd")
const Portraits = preload("res://scripts/life_ui_theme.gd")
const Community = preload("res://scripts/community.gd")

const LAYOUT := "moon_supper"
const ACTION := "moon_supper"
const KEY := "own_moon_supper"
const GUESTS := {"xiaoli": "小栗", "milu": "米露", "aru": "阿榆"}
const TITLE := "中秋柚香月宴"
const SCENE := "MoonSupperScene"
const PICKS := {"green": "青綠的", "yellow": "黃綠的", "gold": "金黃的"}
const PICK_COLORS := {"green": Color("6fa04a"), "yellow": Color("d8d46a"), "gold": Color("f2b640")}
const HINT := "麻豆柚農：「黃綠色、拿起來沉甸甸的最好。」"
const INK := Color("303e32")
const WARN := Color("9c4b32")
const GOOD := Color("3e664b")
## 每位客人兩句（單年／雙年不同；第二年換席間台詞）。
const LINES := {
	"xiaoli": [
		"小栗　「以前渡口的月亮都在船上看。今年換你請我吃，味道真不一樣。」",
		"小栗　「去年的柚子我記得比較酸，今年這盤剛剛好。」",
	],
	"milu": [
		"米露　「皮可以曬乾泡茶，肉直接吃。你連剝法都挑得好。」",
		"米露　「我把今年的盤子也畫進本子裡了。」",
	],
	"aru": [
		"阿榆　「月亮升得慢，才有時間把船繩綁好，再坐下來吃。」",
		"阿榆　「這一盤我不拆，先看一會兒。」",
	],
}
const HOST_LINES := [
	"小栗　「桌燈一盞盞亮，月亮也快上來了。」",
	"小栗　「今年的位子換到靠海這邊。」",
]

## 世界站點（家園地圖格）。points(s) 回傳目前該出現的世界互動點 id。
const Venue := preload("res://scripts/moon_supper_venue.gd")
const SITES := Venue.SITES
const POINT_PREFIX := Venue.PREFIX
const FLAVORS := {"sesame": "芝麻月餅", "bean": "豆沙月餅"}
const STATION_REACH := 3.2
const VenueArt = preload("res://scripts/moon_supper_venue_art.gd")

static var _swatches: Dictionary = {}

static func supply(s: Dictionary)->Dictionary:
	return s.get(World.MADOU_DELIVERY_KEY,{})

static func oven(s: Dictionary) -> Dictionary:
	var o: Variant = state(s).get("oven", {})
	return o if o is Dictionary else {}

static func _near_site(s: Dictionary, viewer: String, site: String) -> bool:
	var player: Dictionary = s.get("players", {}).get(viewer, {})
	return not player.is_empty() and s.get("region_id", "home") == "home" and Vector2(player.x, player.y).distance_to(Vector2(SITES[site]) + Vector2(0.5, 0.5)) <= STATION_REACH

# ------------------------------------------------------------ pure helpers --

static func state(s: Dictionary) -> Dictionary:
	var m: Variant = s.get(KEY, {})
	return m if m is Dictionary else {}

static func phase(s: Dictionary) -> String:
	var calendar: Variant = state(s).get("calendar", {})
	return str(calendar.get("phase", "")) if calendar is Dictionary else ""

static func year(s: Dictionary) -> int:
	var calendar: Variant = state(s).get("calendar", {})
	return int(calendar.get("year", 1)) if calendar is Dictionary else 1

static func _swatch(kind: String) -> Texture2D:
	if _swatches.has(kind):
		return _swatches[kind]
	var image := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	var base: Color = PICK_COLORS.get(kind, Color.WHITE)
	for y in 16:
		for x in 16:
			var d := Vector2(x - 7.5, y - 8.0).length()
			if d <= 7.0:
				image.set_pixel(x, y, base.darkened(0.2) if d > 5.5 else base)
	image.set_pixel(7, 0, Color("4f7a35"))
	image.set_pixel(8, 0, Color("4f7a35"))
	var texture := ImageTexture.create_from_image(image)
	_swatches[kind] = texture
	return texture

static func _line(s: Dictionary, guest: String) -> String:
	var pool: Array = LINES.get(guest, [])
	if pool.is_empty():
		return ""
	return str(pool[(year(s) + 1) % 2 if pool.size() > 1 else 0])

# ---------------------------------------------------------------- structure --

static func is_open(app) -> bool:
	return is_instance_valid(app.modal) and app.modal.get_meta("life_modal_layout", "") == LAYOUT

static func add_table_link(app, col: VBoxContainer) -> void:
	if phase(app.session.snapshot) not in ["invite", "open", "replay"]:return
	var entry: Button = app.button("中秋柚香月宴", open.bind(app))
	entry.name = "MoonSupperTableLink"
	col.add_child(entry)

static func _nearby(s: Dictionary, viewer: String) -> bool:
	var table := Community.table_cell(s)
	var player: Dictionary = s.get("players", {}).get(viewer, {})
	return s.get("picnic", false) and s.get("region_id", "home") == "home" and table != Community.NO_CELL and not player.is_empty() and Vector2(player.x, player.y).distance_to(Vector2(table) + Vector2(0.5, 0.5)) <= 3.2

static func _open_route(app) -> void:
	app._map_menu(open.bind(app), "返回柚香月宴")
	app.map_view.select_home_route(ACTION)

static func _route_to(app, target: String, back: Callable, caption: String) -> void:
	app._map_menu(back, caption)
	app.map_view.select_home_route(target)

static func _station(app) -> String:
	return str(app.modal.get_meta("moon_station", "")) if is_open(app) else ""

static func open(app) -> void:
	var body: VBoxContainer = app._open_modal(TITLE, false, true)
	app.modal.set_meta("life_modal_layout", LAYOUT)
	body.add_theme_constant_override("separation", 8)
	var scene: Control = Art.new()
	scene.name = SCENE
	scene.set("reduced_motion", bool(app.view.reduced_motion))
	body.add_child(scene)
	var status: Label = app.label("", 20)
	status.name = "MoonSupperStatus"
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.add_theme_color_override("font_color", INK)
	body.add_child(status)
	var words: Label = app.label("", 17)
	words.name = "MoonSupperWords"
	words.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	words.add_theme_color_override("font_color", INK)
	body.add_child(words)
	var picks := _row(body, "MoonSupperPicks")
	for kind: String in PICKS:
		var b := _button(app, picks, "MoonSupperPick_" + kind, "拿起" + PICKS[kind], "pick:" + kind)
		b.icon = _swatch(kind)
		b.add_theme_constant_override("icon_max_width", 20)
	var acts := _row(body, "MoonSupperActions")
	_button(app, acts, "MoonSupperJoin", "加入月宴", "join")
	_button(app, acts, "MoonSupperOrchard", "用麻豆到貨文旦", "orchard").icon=OrchardArt.icon("ripe")
	_button(app, acts, "MoonSupperPlate", "放上果盤", "plate")
	var route: Button = app.button("在地圖找長桌", _open_route.bind(app))
	route.name = "MoonSupperRoute"
	acts.add_child(route)
	var stall_route: Button = app.button("找柚農", _route_to.bind(app, POINT_PREFIX + "stall", open.bind(app), "返回柚香月宴"))
	stall_route.name = "MoonSupperRouteStall"
	acts.add_child(stall_route)
	var oven_route: Button = app.button("找烤爐", _route_to.bind(app, POINT_PREFIX + "oven", open.bind(app), "返回柚香月宴"))
	oven_route.name = "MoonSupperRouteOven"
	acts.add_child(oven_route)
	var cakes := _row(body, "MoonSupperCakes")
	var served_label: Label = app.label("", 17)
	served_label.name = "MoonSupperServed"
	served_label.add_theme_color_override("font_color", INK)
	cakes.add_child(served_label)
	_button(app, cakes, "MoonSupperServe", "端上月餅", "serve_cakes")
	for f: String in FLAVORS:  # 補辦（私人長桌）沒有站點時，直接在桌邊烤
		_button(app, cakes, "MoonSupperBake_" + f, "烤" + FLAVORS[f], "bake:" + f)
	var gifts := _row(body, "MoonSupperGifts")
	for id: String in GUESTS:
		var g := _button(app, gifts, "MoonSupperGift_" + id, "送給" + GUESTS[id], "gift:" + id)
		g.icon = Portraits.icon(id)
		g.add_theme_constant_override("icon_max_width", 28)
	var end := _row(body, "MoonSupperEnd")
	_button(app, end, "MoonSupperView", "看月亮升起", "view")
	_button(app, end, "MoonSupperFinish", "收尾離席", "finish")
	_button(app, end, "MoonSupperSkip", "略過", "finish")
	_button(app, end, "MoonSupperClaim", "領文旦果盤", "claim")
	refresh(app)
	app._layout_preview.call_deferred()
	_focus.call_deferred(app)

static func _row(parent: Node, id: String) -> HFlowContainer:
	var row := HFlowContainer.new()
	row.name = id
	row.add_theme_constant_override("h_separation", 8)
	row.add_theme_constant_override("v_separation", 6)
	parent.add_child(row)
	return row

static func _button(app, parent: Node, id: String, caption: String, extra: String) -> Button:
	var b: Button = app.button(caption, _send.bind(app, extra, id))
	b.name = id
	b.focus_mode = Control.FOCUS_ALL
	b.add_theme_font_size_override("font_size", 17)
	parent.add_child(b)
	return b

## main._layout_preview: centred, as tall as its content, fits 1024×640 at 125%.
static func layout(app, bounds: Vector2) -> void:
	var modal: Control = app.modal
	var width := minf(720.0, bounds.x - 24.0)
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

static func _send(app, extra: String, _id: String) -> void:
	if not is_open(app) or app.modal.has_meta("moon_pending"):
		return
	app.modal.set_meta("moon_pending", app.session.counter + 1)
	app.modal.set_meta("moon_payload", extra)
	if is_instance_valid(app.modal_feedback):
		app.modal_feedback.text = ""
	var station := _station(app)
	var cell: Vector2i = SITES[station] if SITES.has(station) else Community.table_cell(app.session.snapshot)
	app.session.perform(ACTION, cell, extra)
	refresh(app)

static func handle_result(app, sequence: int, action: String, result: Dictionary) -> void:
	if action != ACTION or not is_open(app) or int(app.modal.get_meta("moon_pending", 0)) != sequence:
		return
	var payload: String = str(app.modal.get_meta("moon_payload", ""))
	app.modal.remove_meta("moon_pending")
	app.modal.remove_meta("moon_payload")
	var ok: bool = bool(result.get("ok", false))
	if is_instance_valid(app.modal_feedback):
		app.modal_feedback.text = str(result.get("message", "" if ok else "這一步沒有完成，請再試一次。"))
	if ok and app.sound:
		if payload == "claim":
			app.sound.play_cue("reward")
		elif payload == "view":
			app.sound.play_cue("warm_lantern")
		elif payload.begins_with("bake:"):
			app.sound.defer_action("stove_start")
		elif payload == "orchard":
			app.sound.play_cue("basket")
		elif payload == "serve_cakes" and not result.get("already", false):
			app.sound.defer_action("meal_serve")
	if ok and payload == "view":
		var scene: Node = app.modal.find_child(SCENE, true, false)
		if scene != null and not bool(app.view.reduced_motion):
			scene.set("moon", 0.12)  # 重看時也從海面升起
	refresh(app)

static func refresh_open(app) -> void:
	if is_open(app):
		refresh(app)

# ------------------------------------------------------------------ updates --

static func _node(app, id: String) -> Control:
	return app.modal.find_child(id, true, false) as Control if is_open(app) else null

static func _show(app, id: String, shown: bool, locked: bool) -> void:
	var node := _node(app, id)
	if node == null:
		return
	node.visible = shown
	if node is Button:
		(node as Button).disabled = locked

static func refresh(app) -> void:
	if not is_open(app):
		return
	if _station(app) != "":
		_refresh_station(app)
		return
	var s: Dictionary = app.session.snapshot
	var m := state(s)
	var ph := phase(s)
	var active := ph in ["open", "replay"]
	var nearby := _nearby(s, app.session.own_id)
	var joined := bool(m.get("joined", false))
	var picked := bool(m.get("picked", false))
	var plated := bool(m.get("plated", false))
	var guest := str(m.get("guest", ""))
	var viewing := bool(m.get("viewing", false))
	var finished := bool(m.get("finished", false))
	var earned := bool(m.get("earned", false))
	var claimed := bool(m.get("claimed", false))
	# 公共席間才顯示盤數；個人邀請與補辦永遠是自己的桌子。
	var plates := int(m.get("table_count", 0)) if ph == "open" else 0
	var pending: bool = app.modal.has_meta("moon_pending")
	var ready_to_claim := earned and not claimed

	var status := ""
	var color := INK
	var words := ""
	if ph == "invite":
		status = "小栗的請帖・明天到渡口一起賞月。"
	elif not active:
		status = "秋 7 日收到小栗的請帖，秋 8–10 日到渡口赴宴。"
	elif not nearby:
		status = "到望安渡口的共餐桌赴宴。"
	elif viewing:
		status = "月亮升起來了。"
		words = _line(s, guest) if not guest.is_empty() else str(HOST_LINES[(year(s) + 1) % 2])
	elif finished and not guest.is_empty():
		status = "月宴結束了，果盤帶回去吧。" if ready_to_claim else "月宴結束了，謝謝你。"
		color = GOOD
		words = _line(s, guest)
	elif not joined:
		status = "補辦月宴，只有你的桌子。" if ph == "replay" else "渡口長桌亮燈了。"
	elif not picked:
		status = "挑一顆文旦。"
		words = HINT
	elif not plated:
		status = "放上果盤。"
	elif guest.is_empty():
		status = "果盤送給誰？"
	else:
		status = "月亮快升起來了。"
		words = _line(s, guest)
	if ph == "open" and plates > 0 and active and not finished:
		status += "　桌上 %d 盤" % plates
	var status_label := _node(app, "MoonSupperStatus") as Label
	if status_label != null:
		status_label.text = status
		status_label.add_theme_color_override("font_color", color)
	var words_label := _node(app, "MoonSupperWords") as Label
	if words_label != null:
		words_label.text = words
		words_label.visible = not words.is_empty()

	var can_prepare := active and nearby and not viewing
	var stall_open := ph == "open" and Venue.site_open(s,"stall")
	var oven_open := ph == "open" and Venue.site_open(s,"oven")
	if can_prepare and not stall_open and not picked and not supply(s).is_empty():
		if supply(s).get("arrived",false):
			words_label.text="麻豆合作柚箱已到，可直接取果備盤。"
		else:
			words_label.text="麻豆柚箱約 %d 個遊戲分鐘後送達。" % int(supply(s).get("remaining",1))
		words_label.visible=true
	var picking := can_prepare and joined and not picked and not stall_open
	_show(app, "MoonSupperPicks", picking, false)
	for kind: String in PICKS:
		_show(app, "MoonSupperPick_" + kind, true, pending)
	_show(app, "MoonSupperJoin", can_prepare and not joined and not stall_open, pending)
	_show(app, "MoonSupperOrchard",can_prepare and not stall_open and not picked and supply(s).get("arrived",false),pending)
	var route_stall := can_prepare and stall_open and (not joined or not picked)
	var route_oven := can_prepare and oven_open and picked and str(oven(s).get("stage", "idle")) != "ready"
	_show(app, "MoonSupperRouteStall", route_stall, false)
	_show(app, "MoonSupperRouteOven", route_oven, false)
	var ov := oven(s)
	var stage := str(ov.get("stage", "idle"))
	var served := int(ov.get("served", 0))
	var can_serve := active and nearby and joined and not viewing and stage == "ready"
	var table_bake := can_prepare and not oven_open and ov.has("stage") and stage == "idle" and joined
	_show(app, "MoonSupperServe", can_serve, pending)
	for f: String in FLAVORS:
		_show(app, "MoonSupperBake_" + f, table_bake, pending)
	var served_label := _node(app, "MoonSupperServed") as Label
	if served_label != null:
		served_label.visible = active and nearby and ov.has("stage") and (served > 0 or stage != "idle")
		served_label.text = "已端上 %d 份月餅" % served + ("・烤好了" if stage == "ready" else "")
	var cakes_row := _node(app, "MoonSupperCakes")
	if cakes_row != null:
		cakes_row.visible = served_label.visible or can_serve or table_bake
	_show(app, "MoonSupperPlate", can_prepare and picked and not plated, pending)
	_show(app, "MoonSupperRoute", (not nearby or ph == "invite") and s.get("picnic", false) and Community.table_cell(s) != Community.NO_CELL, false)
	var gifting := can_prepare and plated and guest.is_empty()
	_show(app, "MoonSupperGifts", gifting, false)
	for id: String in GUESTS:
		_show(app, "MoonSupperGift_" + id, true, pending)
	_show(app, "MoonSupperView", can_prepare and (guest != "" or not joined), pending)
	_show(app, "MoonSupperFinish", active and nearby and viewing, pending)
	_show(app, "MoonSupperSkip", can_prepare and not finished and (guest != "" or not joined), pending)
	_show(app, "MoonSupperClaim", nearby and ready_to_claim, pending)
	var plate_row := _node(app, "MoonSupperActions")
	if plate_row != null:
		plate_row.visible = false
		for id in ["MoonSupperJoin", "MoonSupperOrchard", "MoonSupperPlate", "MoonSupperRoute", "MoonSupperRouteStall", "MoonSupperRouteOven"]:
			plate_row.visible = plate_row.visible or _node(app, id).visible
	var end_row := _node(app, "MoonSupperEnd")
	if end_row != null:
		end_row.visible = false
		for id in ["MoonSupperView", "MoonSupperFinish", "MoonSupperSkip", "MoonSupperClaim"]:
			end_row.visible = end_row.visible or _node(app, id).visible
	if finished and claimed and is_instance_valid(app.modal_feedback) and app.modal_feedback.text.is_empty():
		app.modal_feedback.text = "文旦果盤已放進背包，可以擺在家裡。"

	var lamps := 0
	if active:
		lamps = 1 + int(joined) + int(plated)
	if viewing or finished:
		lamps = Art.LAMPS
	var scene := _node(app, SCENE)
	if scene != null:
		scene.call("present", {
			"joined": joined, "picked": "yellow" if picked else "", "plated": plated, "guest": guest,
			"plates": plates, "lamps": lamps,
			"moon": 1.0 if viewing or finished else 0.22,
		})
	_focus(app)

# ------------------------------------------------------------ world stations --

static func open_stall(app) -> void:
	_open_station(app, "stall", "麻豆文旦攤")

static func open_oven(app) -> void:
	_open_station(app, "oven", "月餅烤爐")

static func _open_station(app, site: String, title: String) -> void:
	var body: VBoxContainer = app._open_modal(title, false, true)
	app.modal.set_meta("life_modal_layout", LAYOUT)
	app.modal.set_meta("moon_station", site)
	body.add_theme_constant_override("separation", 8)
	var scene: Control = VenueArt.new()
	scene.name = "MoonSupperVenueScene"
	scene.set("kind", site)
	scene.set("reduced_motion", bool(app.view.reduced_motion))
	body.add_child(scene)
	for id in ["MoonSupperStatus", "MoonSupperWords"]:
		var l: Label = app.label("", 20 if id == "MoonSupperStatus" else 17)
		l.name = id
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.add_theme_color_override("font_color", INK)
		body.add_child(l)
	if site == "stall":
		var picks := _row(body, "MoonSupperPicks")
		for kind: String in PICKS:
			var b := _button(app, picks, "MoonSupperPick_" + kind, "拿起" + PICKS[kind], "pick:" + kind)
			b.icon = _swatch(kind)
			b.add_theme_constant_override("icon_max_width", 20)
		var acts := _row(body, "MoonSupperActions")
		_button(app, acts, "MoonSupperJoin", "加入月宴", "join")
		_button(app, acts, "MoonSupperOrchard", "用麻豆到貨文旦", "orchard").icon=OrchardArt.icon("ripe")
	else:
		var bakes := _row(body, "MoonSupperBakes")
		for f: String in FLAVORS:
			_button(app, bakes, "MoonSupperBake_" + f, "烤" + FLAVORS[f], "bake:" + f)
	var go := _row(body, "MoonSupperGo")
	var table: Button = app.button("在地圖找長桌", _route_to.bind(app, ACTION, (open_stall if site == "stall" else open_oven).bind(app), "返回" + title))
	table.name = "MoonSupperRoute"
	go.add_child(table)
	if site == "stall":
		var oven_btn: Button = app.button("找烤爐", _route_to.bind(app, POINT_PREFIX + "oven", open_stall.bind(app), "返回柚農攤"))
		oven_btn.name = "MoonSupperRouteOven"
		go.add_child(oven_btn)
	else:
		var stall_btn: Button = app.button("找柚農", _route_to.bind(app, POINT_PREFIX + "stall", open_oven.bind(app), "返回烤爐"))
		stall_btn.name = "MoonSupperRouteStall"
		go.add_child(stall_btn)
	refresh(app)
	app._layout_preview.call_deferred()
	_focus.call_deferred(app)

static func _refresh_station(app) -> void:
	var site := _station(app)
	var s: Dictionary = app.session.snapshot
	var m := state(s)
	var ov := oven(s)
	var stage := str(ov.get("stage", "idle"))
	var flavor := str(ov.get("flavor", ""))
	var minutes := int(ov.get("minutes", 0))
	var served := int(ov.get("served", 0))
	var open_now: bool = phase(s) in ["open", "invite"] and s.get("region_id", "home") == "home"
	var live := phase(s) == "open" and Venue.site_open(s,site) and not bool(m.get("viewing", false))
	var near := _near_site(s, app.session.own_id, site)
	var pending: bool = app.modal.has_meta("moon_pending")
	var joined := bool(m.get("joined", false))
	var picked := bool(m.get("picked", false))
	var status := ""
	var words := ""
	var color := INK
	if not open_now:
		status = "月宴的時候再來。"
	elif not Venue.site_open(s,site):
		status = "這裡的活動移到長桌了。"
	elif not live:
		status = "月宴還沒開始，秋 8–10 日再來。" if phase(s) == "invite" else "賞月結束後可繼續備餐。"
	elif not near:
		status = "再走近一點。"
	elif site == "stall":
		if not joined:
			status = "先加入月宴，再來挑文旦。"
		elif not picked:
			status = "挑一顆文旦。"
			words = HINT
		else:
			status = "文旦挑好了。去烤爐烤餅，或回長桌放果盤。"
			color = GOOD
	else:
		if stage == "baking":
			status = "烤爐熱著・還要約 %d 分鐘。" % maxi(minutes, 1)
			words = "烤的是" + str(FLAVORS.get(flavor, "柚香餅")) + "。時間到了再回來。"
		elif stage == "ready":
			status = "烤好了！"
			words = "把%s帶回長桌，按「端上月餅」。" % str(FLAVORS.get(flavor, "月餅"))
			color = GOOD
		elif not joined:
			status = "先到文旦攤加入月宴，再來烤月餅。" if Venue.site_open(s,"stall") else "先到長桌加入月宴。"
		else:
			status = "選一種口味，直接烤，不用材料。"
		if served > 0:
			status += "　已端上 %d 份" % served
	if site=="stall" and open_now and not picked and not supply(s).is_empty():
		if supply(s).get("arrived",false):
			words="麻豆合作柚箱到了。可取用果園挑好的文旦，也能自己挑。"
		else:
			words="麻豆柚箱在路上，約 %d 個遊戲分鐘到貨。可先用攤上備料。" % int(supply(s).get("remaining",1))
	var status_label := _node(app, "MoonSupperStatus") as Label
	status_label.text = status
	status_label.add_theme_color_override("font_color", color)
	var words_label := _node(app, "MoonSupperWords") as Label
	words_label.text = words
	words_label.visible = not words.is_empty()
	var can := live and near
	if site == "stall":
		_show(app, "MoonSupperJoin", can and not joined, pending)
		_show(app, "MoonSupperPicks", can and joined and not picked, false)
		for kind: String in PICKS:
			_show(app, "MoonSupperPick_" + kind, true, pending)
		var acts := _node(app, "MoonSupperActions")
		var arrived:bool=can and not picked and supply(s).get("arrived",false)
		_show(app,"MoonSupperOrchard",arrived,pending)
		acts.visible = _node(app, "MoonSupperJoin").visible or arrived
		_show(app, "MoonSupperRouteOven", live and picked and Venue.site_open(s,"oven"), false)
		_show(app, "MoonSupperRoute", live and (picked or not near), false)
	else:
		var idle := can and joined and stage == "idle"
		_show(app, "MoonSupperBakes", idle, false)
		for f: String in FLAVORS:
			_show(app, "MoonSupperBake_" + f, true, pending)
		_show(app, "MoonSupperRouteStall", live and not picked and Venue.site_open(s,"stall"), false)
		_show(app, "MoonSupperRoute", live and (stage == "ready" or (not joined and not Venue.site_open(s,"stall"))), false)
	var go := _node(app, "MoonSupperGo")
	go.visible = false
	for c in go.get_children():
		go.visible = go.visible or (c as Control).visible
	var scene := _node(app, "MoonSupperVenueScene")
	if scene != null:
		scene.call("present", {"kind": site, "stage": stage, "flavor": flavor, "joined": joined, "picked": picked, "served": served})
	_focus(app)

static func _focus(app) -> void:
	if not is_open(app):
		return
	var owner: Control = (app.modal as Control).get_viewport().gui_get_focus_owner()
	if owner != null and app.modal.is_ancestor_of(owner) and owner.is_visible_in_tree() and not (owner is Button and (owner as Button).disabled):
		return
	for b in app.modal.find_children("MoonSupper*", "Button", true, false):
		var button := b as Button
		if button.is_visible_in_tree() and not button.disabled and button.focus_mode == Control.FOCUS_ALL:
			button.grab_focus()
			return
