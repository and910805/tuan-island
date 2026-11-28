extends RefCounted
## 屏東車城・海口聽風夜的操作面板。規則在 haikou_wind_night.gd，這裡只讀兩份快照：
##   "own_haikou_wind_night"（自己的記憶）與 "haikou_wind_night_public"（全島共用的風旗站進度）。
## 動作一律送 "haikou_wind_night"，extra 格式：
##   "read:<site>"　"spot:<site>:<open|lee>"　"material:<site>:<wood|shell|mixed>"　"hang:<site>:<slot>:<short|mid|long>"
##   "sit" / "stand"（送到座位格）
## open(app, site, from_calendar)：site ∈ guide/north/mid/south/medley/"seat:<座位鍵>"。
## 合奏純屬本機：三段樂句依序播放，不送出任何動作；減少動態時畫面直接是最後一格（三站全列出），聲音照常播放。
const Rules = preload("res://scripts/haikou_wind_night.gd")
const ART_PATH := "res://scripts/haikou_wind_art.gd"
const ACTION := Rules.ACTION
const KEY := Rules.VIEW_KEY
const PUBLIC_KEY := Rules.PUBLIC_KEY
const LAYOUT := "haikou_wind_night"
const STATIONS := ["north", "mid", "south"]
const SITE_META := "hw_site"
const SEAT_META := "hw_seat"
const BACK_META := "hw_back"
const CALENDAR_META := "hw_calendar"
const PENDING := "hw_pending"
const PAYLOAD := "hw_payload"
const PRE_META := "hw_pre"
const RESULT_META := "hw_result"
const MEDLEY_META := "hw_medley"     # idle / playing / ended
const STAGE_META := "hw_stage"
const CLOCK := "HaikouMedleyClock"
const PENDING_TIMEOUT := 8.0
const REPLAY_LEAD := 0.4
const FINALE_GAP := 0.3
const MEMORY_CUE_DELAY := 0.3
const DEFAULT_FAIL := "這一步沒有完成，請再試一次。"
const NOTE := "人物、風況與曲名是《糰糰島》原創；只有地區意象取材自屏東落山風藝術季，並非重現真實的活動或作品。"
const INK := Color("5a3a22")
const GOOD := Color("3e664b")
const BAD := Color("9c4b32")
const PHASE_LINES := {
	"upcoming": "海口聽風夜還沒開始，冬 1 日會收到邀請。",
	"invite": "海口聽風夜快到了：冬 2 日 09:00 開放。",
	"open": "海口聽風夜開放中，17:30 起入夜聽風。",
	"replay": "補掛日：三處風旗站都能補掛，入夜的聽合奏照常。",
	"closed": "今年的聽風夜結束了，工坊的記憶還留著。",
}
const SPOT_BUTTONS := {"open": "迎風處　旗下空曠", "lee": "背風處　石堤後面"}
const MATERIAL_BUTTONS := {"wood": "木片　低沉溫暖", "shell": "貝殼　清脆明亮", "mixed": "木貝混搭"}
const LENGTH_BUTTONS := {"short": "短片　高音", "mid": "中片　中音", "long": "長片　低音"}
const SPOT_SHORT := {"open": "迎風處", "lee": "背風處"}
const MATERIAL_SHORT := {"wood": "木片", "shell": "貝殼", "mixed": "木貝混搭"}
const LENGTH_SHORT := {"short": "短", "mid": "中", "long": "長"}
const SITE_NAMES := {"guide": "港邊工坊", "medley": "海堤聽合奏", "seat": "海堤觀景座"}

# ------------------------------------------------------------ pure helpers --

static func title() -> String:
	return Rules.TITLE

static func _dict(v: Variant) -> Dictionary:
	return v if v is Dictionary else {}

static func _arr(page: Dictionary, key: String) -> Array:
	var v: Variant = page.get(key, [])
	return v if v is Array else []

static func public_of(s: Dictionary) -> Dictionary:
	return _dict(s.get(PUBLIC_KEY, {}))

static func own_of(s: Dictionary) -> Dictionary:
	return _dict(s.get(KEY, {}))

static func festival(s: Dictionary) -> bool:
	return str(public_of(s).get("phase", "")) in ["open", "replay"]

static func kind_of(site: String) -> String:
	if site.begins_with("seat"):
		return "seat"
	return site if site in STATIONS or site in ["guide", "medley"] else "guide"

static func seat_key_of(site: String) -> String:
	var key := site.trim_prefix("seat").trim_prefix(":")
	return key if Rules.SEATS.has(key) else str(Rules.SEATS.keys()[0])

static func site_state(s: Dictionary, site: String) -> Dictionary:
	return _dict(_dict(public_of(s).get("sites", {})).get(site, {}))

static func hung_of(state: Dictionary) -> Array:
	var out := []
	for v in _arr(state, "hung"):
		if v is String:
			out.append(v)
		elif (v is int or v is float) and int(v) >= 0 and int(v) < Rules.LENGTHS.size():
			out.append(str(Rules.LENGTHS[int(v)]))
	return out

static func extra_for(verb: String, site: String = "", a: Variant = "", b: Variant = "") -> String:
	match verb:
		"read": return "read:%s" % site
		"spot": return "spot:%s:%s" % [site, str(a)]
		"material": return "material:%s:%s" % [site, str(a)]
		"hang": return "hang:%s:%d:%s" % [site, int(a), str(b)]
		"sit": return "sit"
		"stand": return "stand"
	return ""

static func seated_key(app_or_snapshot: Variant, own_id: String = "") -> String:
	var s: Dictionary = app_or_snapshot if app_or_snapshot is Dictionary else app_or_snapshot.session.snapshot
	var id: String = own_id if own_id != "" else ("" if app_or_snapshot is Dictionary else str(app_or_snapshot.session.own_id))
	var person := _dict(_dict(s.get("players", {})).get(id, {}))
	var key := str(_dict(person.get("master_bench_seat", {})).get("cell", ""))
	return key if Rules.SEATS.has(key) else ""

## 這個操作現在合不合理（只擋明顯不可能的；對錯由規則判斷並給溫和提示）。
static func allowed(s: Dictionary, extra: String, site: String, seated: String = "") -> bool:
	var pub := public_of(s)
	if pub.is_empty() or extra == "":
		return false
	var verb := extra.get_slice(":", 0)
	if verb == "sit":
		return festival(s) and seated == ""
	if verb == "stand":
		return seated != ""
	if extra.get_slice(":", 1) != site or not site in STATIONS:
		return false
	if verb == "read":
		return true
	if not festival(s):
		return false
	var st := site_state(s, site)
	var hung := hung_of(st)
	match verb:
		"spot":
			return bool(st.get("read", false)) and str(st.get("spot", "")) == "" and extra.get_slice(":", 2) in Rules.SPOTS
		"material":
			return str(st.get("spot", "")) != "" and hung.is_empty() and extra.get_slice(":", 2) in Rules.MATERIALS
		"hang":
			return str(st.get("material", "")) != "" and not bool(st.get("done", false)) and hung.size() < Rules.SLOTS and int(extra.get_slice(":", 2)) == hung.size() and extra.get_slice(":", 3) in Rules.LENGTHS
	return false

static func wind_text(s: Dictionary, site: String) -> String:
	var w := _dict(_dict(public_of(s).get("wind", {})).get(site, {}))
	if w.is_empty():
		return ""
	return "%s風・%s" % [str(w.get("dir", "")), str(w.get("strength_name", Rules.STRENGTH_NAMES.get(str(w.get("strength", "")), "")))]

static func wind_summary(s: Dictionary) -> String:
	var parts := PackedStringArray()
	for site in STATIONS:
		var t := wind_text(s, site)
		if t != "":
			parts.append("%s：%s" % [str(Rules.SITE_LABELS[site]).trim_suffix("風旗站"), t])
	return "　".join(parts)

static func step_text(s: Dictionary, site: String) -> String:
	var pub := public_of(s)
	if pub.is_empty():
		return "聽風夜的資訊要到車城海口才看得到。"
	var st := site_state(s, site)
	if not festival(s):
		return "現在可以看看風旗往哪裡吹；掛風鈴要等冬 2 日 09:00–21:00（冬 3 日 09:00–17:00 補掛）。"
	if bool(st.get("done", false)):
		return "這一站掛好了，三片依序響起來。"
	if not bool(st.get("read", false)):
		return "① 先看看這面風旗往哪裡吹。"
	if str(st.get("spot", "")) == "":
		return "② 風旗怎麼吹，決定風鈴要掛在迎風處還是背風處。"
	if str(st.get("material", "")) == "":
		return "③ 選個喜歡的音色，再掛第一片。"
	var slot := hung_of(st).size()
	var notes := Rules.phrase(int(pub.get("year", 1)), site)
	var pitches := {"short": "高音", "mid": "中音", "long": "低音"}
	if slot < notes.size():
		return "第 %d 片找%s。挑一個長度，掛上後聽聽看。" % [slot + 1, pitches[notes[slot]]]
	return "三片都掛好了。"

static func archive_lines(s: Dictionary, own: Dictionary) -> Array:
	var lines := []
	var archive := _dict(public_of(s).get("archive", {}))
	var years := _arr(own, "memories").duplicate()
	years.reverse()
	for y in years:
		var rec := _dict(archive.get(str(int(y)), {}))
		var parts := PackedStringArray()
		for site in STATIONS:
			var st := _dict(_dict(rec.get("sites", {})).get(site, {}))
			if not st.is_empty():
				parts.append("%s%s・%s" % [str(Rules.SITE_LABELS[site]).left(2), str(SPOT_SHORT.get(str(st.get("spot", "")), "")), str(MATERIAL_SHORT.get(str(st.get("material", "")), ""))])
		lines.append("遊戲年 %d　《%s》　%s" % [int(y), str(Rules.THEMES.get(str(rec.get("theme", "")), "")), "　".join(parts)])
	return lines

## 合奏三段：{site, material, done}；沒掛完的站用示範木片。
static func medley_parts(s: Dictionary) -> Array:
	var parts := []
	for site in STATIONS:
		var st := site_state(s, site)
		var done := bool(st.get("done", false))
		var material := str(st.get("material", "")) if done else ""
		if not material in Rules.MATERIALS:
			material = Rules.DEMO_MATERIAL
		parts.append({"site": site, "material": material, "done": done})
	return parts

static func cue_for(event: String, material: String = "") -> String:
	var mat: String = material if material in Rules.MATERIALS else Rules.DEMO_MATERIAL
	match event:
		"wood", "shell", "mixed":
			return str(Rules.MATERIAL_CUES[event])
		"hang":
			return str(Rules.MATERIAL_CUES[mat])
		"station", "medley":
			return str(Rules.PHRASE_CUES[mat])
	return str(Rules.EVENT_CUES.get(event, "action"))

# ---------------------------------------------------------------- structure --

static func is_open(app) -> bool:
	return is_instance_valid(app.modal) and app.modal.has_meta(SITE_META)

static func _site(app) -> String:
	return str(app.modal.get_meta(SITE_META, "guide")) if is_open(app) else "guide"

static func _seat(app) -> String:
	return str(app.modal.get_meta(SEAT_META, "")) if is_open(app) else ""

static func _cell(app) -> Vector2i:
	var site := _site(app)
	if site == "seat":
		return Rules.SEATS[_seat(app)]
	return Rules.SITE_CELLS.get(site, Rules.SITE_CELLS.guide)

static func medley_state(app) -> String:
	return str(app.modal.get_meta(MEDLEY_META, "idle")) if is_open(app) else "idle"

static func medley_stage(app) -> int:
	return int(app.modal.get_meta(STAGE_META, -1)) if is_open(app) else -1

static func open(app, site: String = "guide", from_calendar: bool = false) -> void:
	var raw := site
	site = kind_of(site)
	var back := "guide"
	if is_open(app) and site == "medley":
		back = _back_target(app)
	var body: VBoxContainer = app._open_modal(title(), false, true)
	app.modal.set_meta("life_modal_layout", LAYOUT)
	app.modal.set_meta(SITE_META, site)
	app.modal.set_meta(SEAT_META, seat_key_of(raw) if site == "seat" else "")
	app.modal.set_meta(BACK_META, back)
	app.modal.set_meta(CALENDAR_META, from_calendar)
	app.modal.set_meta(MEDLEY_META, "idle")
	app.modal.set_meta(STAGE_META, -1)
	body.add_theme_constant_override("separation", 6)
	_label(app, body, "HaikouStatus", 18, false)
	_label(app, body, "HaikouResult", 16, false)
	match site:
		"guide":
			_label(app, body, "HaikouTheme", 16, false)
			_label(app, body, "HaikouProgress", 15, true)
			_label(app, body, "HaikouArchive", 14, true)
			if from_calendar:
				_label(app, body, "HaikouTimes", 15, true)
			var links := _flow(body, "HaikouLinks")
			_button(app, links, "HaikouMedley", "聽合奏", _open_medley.bind(app))
			_button(app, links, "HaikouStory", "看籌展短片", _open_story.bind(app, from_calendar))
			_button(app, links, "HaikouSource", "資料來源", _open_source)
			_label(app, body, "HaikouNote", 13, true)
		"seat":
			_label(app, body, "HaikouSeatLine", 16, false)
			var acts := _flow(body, "HaikouSeatActions")
			_button(app, acts, "HaikouSit", "坐下", _send_sit.bind(app))
			_button(app, acts, "HaikouStand", "起身", _send_stand.bind(app))
			_button(app, acts, "HaikouMedley", "聽合奏", _open_medley.bind(app))
		"medley":
			for i in STATIONS.size():
				var row := HBoxContainer.new()
				row.name = "HaikouMedleyRow%d" % i
				row.add_theme_constant_override("separation", 8)
				body.add_child(row)
				var pic := TextureRect.new()
				pic.name = "HaikouMedleyIcon%d" % i
				pic.custom_minimum_size = Vector2(32, 32)
				pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
				pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
				pic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
				row.add_child(pic)
				var text := _label(app, row, "HaikouMedleyText%d" % i, 17, false)
				text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			_label(app, body, "HaikouMedleyLine", 15, true)
			var acts2 := _flow(body, "HaikouMedleyActions")
			_button(app, acts2, "HaikouMedleySkip", "略過", _skip_medley.bind(app))
			_button(app, acts2, "HaikouMedleyReplay", "重播", _replay_medley.bind(app))
			_button(app, acts2, "HaikouMedleyBack", "返回", _back.bind(app))
			var clock := Timer.new()
			clock.name = CLOCK
			clock.one_shot = true
			clock.timeout.connect(_medley_tick.bind(app))
			clock.tree_exiting.connect(_stop_phrase.bind(app))
			app.modal.add_child(clock)
		_:
			var wind_row := HBoxContainer.new()
			wind_row.add_theme_constant_override("separation", 8)
			body.add_child(wind_row)
			var flag := TextureRect.new()
			flag.name = "HaikouFlagIcon"
			flag.custom_minimum_size = Vector2(32, 32)
			flag.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			flag.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			flag.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			wind_row.add_child(flag)
			var wind := _label(app, wind_row, "HaikouWind", 17, false)
			wind.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			wind.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			_label(app, body, "HaikouSteps", 15, true)
			var reads := _flow(body, "HaikouReads")
			_button(app, reads, "HaikouRead", "看風旗", _send_read.bind(app))
			var spots := _flow(body, "HaikouSpots")
			for spot in Rules.SPOTS:
				_button(app, spots, "HaikouSpot_%s" % spot, str(SPOT_BUTTONS[spot]), _send_spot.bind(app, spot))
			var mats := _flow(body, "HaikouMats")
			for material in Rules.MATERIALS:
				_button(app, mats, "HaikouMat_%s" % material, str(MATERIAL_BUTTONS[material]), _send_material.bind(app, material))
			var slots := HBoxContainer.new()
			slots.name = "HaikouSlots"
			slots.add_theme_constant_override("separation", 6)
			body.add_child(slots)
			for i in Rules.SLOTS:
				var tile := TextureRect.new()
				tile.name = "HaikouSlot%d" % i
				tile.custom_minimum_size = Vector2(32, 32)
				tile.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
				tile.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
				tile.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
				slots.add_child(tile)
			var slot_line := _label(app, slots, "HaikouSlotLine", 15, true)
			slot_line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			slot_line.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			var lens := _flow(body, "HaikouLens")
			for length in Rules.LENGTHS:
				_button(app, lens, "HaikouLen_%s" % length, str(LENGTH_BUTTONS[length]), _send_length.bind(app, length))
	_play(app, cue_for("panel"))
	if site == "guide" and not _arr(own_of(app.session.snapshot), "memories").is_empty():
		_play(app, cue_for("memory"), MEMORY_CUE_DELAY)
	refresh(app)
	app._layout_preview.call_deferred()
	_focus.call_deferred(app)
	if site == "medley":
		_medley_begin(app)

static func _back_target(app) -> String:
	var site := _site(app)
	if site == "seat":
		return "seat:%s" % _seat(app)
	return site if site != "medley" else str(app.modal.get_meta(BACK_META, "guide"))

static func _flow(parent: Node, id: String) -> HFlowContainer:
	var f := HFlowContainer.new()
	f.name = id
	f.add_theme_constant_override("h_separation", 8)
	f.add_theme_constant_override("v_separation", 6)
	parent.add_child(f)
	return f

static func _label(app, parent: Node, id: String, size: int, dim: bool) -> Label:
	var l: Label = app.label("", size)
	l.name = id
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if dim:
		l.add_theme_color_override("font_color", INK)
	parent.add_child(l)
	return l

static func _button(app, parent: Node, id: String, caption: String, callback: Callable) -> Button:
	var b: Button = app.button(caption, callback)
	b.name = id
	b.focus_mode = Control.FOCUS_ALL
	b.custom_minimum_size = Vector2(0, 36)
	b.add_theme_font_size_override("font_size", 16)
	b.expand_icon = false
	if id.begins_with("HaikouSpot_"):
		b.icon = icon("spot", id.trim_prefix("HaikouSpot_"))
	elif id.begins_with("HaikouMat_"):
		b.icon = icon("material", id.trim_prefix("HaikouMat_"))
	elif id.begins_with("HaikouLen_"):
		b.icon = icon("length", id.trim_prefix("HaikouLen_"))
	parent.add_child(b)
	return b

static func layout(app, bounds: Vector2) -> void:
	var modal: Control = app.modal
	var width := minf(640.0, bounds.x - 24.0)
	var cap := bounds.y - 16.0
	var height := minf(cap, 440.0)
	modal.size.x = width
	var outer := modal.find_child("ModalScroll", true, false) as Control
	var content := modal.find_child("ModalContent", true, false) as Control
	if outer != null and content != null:
		var chrome: float = modal.get_combined_minimum_size().y - outer.get_combined_minimum_size().y
		height = minf(cap, chrome + content.get_combined_minimum_size().y + 2.0)
	modal.size = Vector2(width, height)
	modal.position = Vector2(floorf((bounds.x - width) / 2.0), floorf((bounds.y - height) / 2.0))

# ------------------------------------------------------------------ sound ---

static func _play(app, cue: String, delay: float = 0.0) -> void:
	if not is_instance_valid(app) or app.sound == null or cue == "":
		return
	if delay > 0.0:
		app.get_tree().create_timer(delay).timeout.connect(_play.bind(app, cue))
		return
	app.sound.play_cue(cue)

static func phrase_id(app, material: String, theme: String = "") -> String:
	var base := cue_for("medley", material)
	if theme in ["a", "b"] and app.sound != null and "sounds" in app.sound and (app.sound.sounds as Dictionary).has("%s_%s" % [base, theme]):
		return "%s_%s" % [base, theme]
	return base

static func _play_part(app, snapshot: Dictionary, site: String, material: String) -> void:
	if not is_instance_valid(app) or app.sound == null:
		return
	var public := public_of(snapshot)
	var pieces := hung_of(site_state(snapshot, site))
	if pieces.size() != Rules.SLOTS:
		pieces = Rules.phrase(int(public.get("year", 1)), site)
	var instrument := material if material in Rules.MATERIALS else Rules.DEMO_MATERIAL
	if app.sound.has_method("play_haikou_phrase"):
		app.sound.play_haikou_phrase(pieces, instrument)
	else:
		_play(app, phrase_id(app, instrument, str(public.get("theme", ""))))

static func _stop_phrase(app) -> void:
	if is_instance_valid(app) and is_instance_valid(app.sound) and app.sound.has_method("stop_haikou_phrase"):
		app.sound.stop_haikou_phrase()

# ------------------------------------------------------------------ actions --

static func _send_read(app) -> void:
	_submit(app, extra_for("read", _site(app)))

static func _send_spot(app, spot: String) -> void:
	_submit(app, extra_for("spot", _site(app), spot))

static func _send_material(app, material: String) -> void:
	if is_open(app):
		app.modal.set_meta("hw_material", material)
	_submit(app, extra_for("material", _site(app), material))

static func _send_length(app, length: String) -> void:
	var hung := hung_of(site_state(app.session.snapshot, _site(app)))
	_submit(app, extra_for("hang", _site(app), hung.size(), length))

static func _send_sit(app) -> void:
	_submit(app, "sit")

static func _send_stand(app) -> void:
	_submit(app, "stand")

static func _open_source() -> void:
	OS.shell_open(Rules.SOURCE_URL)

static func story_available() -> bool:
	return ResourceLoader.exists(Rules.STORY_SCRIPT)

static func _open_story(app, from_calendar: bool) -> void:
	if not story_available():
		return
	var script: Variant = load(Rules.STORY_SCRIPT)
	if script != null:
		script.open(app, open.bind(app, "guide", from_calendar))

static func _submit(app, extra: String) -> void:
	if not is_open(app) or app.modal.has_meta(PENDING):
		return
	if not allowed(app.session.snapshot, extra, _site(app), seated_key(app)):
		refresh(app)
		return
	var sequence: int = app.session.counter + 1
	app.modal.set_meta(PENDING, sequence)
	app.modal.set_meta(PAYLOAD, extra)
	app.modal.set_meta(PRE_META, _pre_state(app.session.snapshot, _site(app)))
	_result(app, "", true)
	if int(app.session.perform(ACTION, _cell(app), extra)) == 0:
		_clear_pending(app, sequence)
	else:
		app.get_tree().create_timer(PENDING_TIMEOUT).timeout.connect(_expire.bind(app, sequence))
	refresh(app)

static func _result(app, text: String, ok: bool) -> void:
	if not is_open(app):
		return
	app.modal.set_meta(RESULT_META, text)
	if is_instance_valid(app.modal_feedback):
		app.modal_feedback.text = text
		app.modal_feedback.add_theme_color_override("font_color", GOOD if ok else BAD)
	var l := _node(app, "HaikouResult") as Label
	if l != null:
		l.text = text
		l.visible = text != ""
		l.add_theme_color_override("font_color", GOOD if ok else BAD)

static func _clear_pending(app, sequence: int) -> void:
	if is_open(app) and int(app.modal.get_meta(PENDING, 0)) == sequence:
		app.modal.remove_meta(PENDING)
		app.modal.remove_meta(PAYLOAD)

static func _expire(app, sequence: int) -> void:
	if not is_instance_valid(app) or not is_open(app) or int(app.modal.get_meta(PENDING, 0)) != sequence:
		return
	_clear_pending(app, sequence)
	_result(app, DEFAULT_FAIL, false)
	refresh(app)

## 伺服器通知只帶 {ok, message}：事件由按下的按鈕、成功與否與送出前的狀態推得。
static func _event_for(payload: String, ok: bool, pre: Dictionary) -> String:
	if not ok:
		return "hint"
	var verb := payload.get_slice(":", 0)
	match verb:
		"read": return "flag"
		"spot": return "spot"
		"material": return payload.get_slice(":", 2)
		"hang":
			if int(pre.get("hung", 0)) + 1 >= Rules.SLOTS:
				return "finale" if int(pre.get("others_done", 0)) >= STATIONS.size() - 1 else "station"
			return "hang"
	return verb

static func _pre_state(s: Dictionary, site: String) -> Dictionary:
	var others := 0
	for other in STATIONS:
		if other != site and bool(site_state(s, other).get("done", false)):
			others += 1
	var st := site_state(s, site)
	return {"hung": hung_of(st).size(), "others_done": others, "material": str(st.get("material", ""))}

static func handle_result(app, sequence: int, action: String, result: Dictionary) -> void:
	if action != ACTION or not is_open(app) or int(app.modal.get_meta(PENDING, 0)) != sequence:
		return
	var payload := str(app.modal.get_meta(PAYLOAD, ""))
	var pre: Dictionary = app.modal.get_meta(PRE_META, {})
	_clear_pending(app, sequence)
	var ok := bool(result.get("ok", false))
	_result(app, str(result.get("message", "" if ok else DEFAULT_FAIL)), ok)
	var event := _event_for(payload, ok, pre)
	var material := str(pre.get("material", ""))
	if payload.get_slice(":", 0) == "material" and ok:
		material = payload.get_slice(":", 2)
	if event != "":
		if event in ["station", "finale"]:
			# 最後一片：先聽材料音，再接該站樂句；全部完成時再加獎勵音。
			_play(app, cue_for("hang", material))
			_play(app, cue_for("station", material), FINALE_GAP)
			if event == "finale":
				_play(app, cue_for("finale"), FINALE_GAP * 2.0)
		else:
			_play(app, cue_for(event, material))
	refresh(app)

static func refresh_open(app) -> void:
	if is_open(app):
		refresh(app)

# ------------------------------------------------------------------- medley --

static func _open_medley(app) -> void:
	if not is_open(app):
		return
	open(app, "medley", _from_calendar(app))

static func _from_calendar(app) -> bool:
	return bool(app.modal.get_meta(CALENDAR_META, false)) if is_open(app) else false

static func _back(app) -> void:
	if not is_open(app):
		return
	var target := str(app.modal.get_meta(BACK_META, "guide"))
	open(app, target, _from_calendar(app))

static func _clock(app) -> Timer:
	return app.modal.find_child(CLOCK, true, false) as Timer if is_open(app) else null

static func _medley_begin(app) -> void:
	if not is_open(app):
		return
	app.modal.set_meta(MEDLEY_META, "playing")
	app.modal.set_meta(STAGE_META, -1)
	_medley_tick(app)

static func _medley_tick(app) -> void:
	if not is_open(app) or _site(app) != "medley" or medley_state(app) != "playing":
		return
	var stage := medley_stage(app) + 1
	var parts := medley_parts(app.session.snapshot)
	if stage >= parts.size():
		app.modal.set_meta(MEDLEY_META, "ended")
		app.modal.set_meta(STAGE_META, parts.size() - 1)
		refresh(app)
		return
	app.modal.set_meta(STAGE_META, stage)
	_play_part(app, app.session.snapshot, str(parts[stage].site), str(parts[stage].material))
	var clock := _clock(app)
	if clock != null:
		clock.start(Rules.MEDLEY_PHRASE_SECONDS)
	refresh(app)

static func _skip_medley(app) -> void:
	if not is_open(app) or medley_state(app) != "playing":
		return
	var clock := _clock(app)
	if clock != null:
		clock.stop()
	_stop_phrase(app)
	app.modal.set_meta(MEDLEY_META, "ended")
	app.modal.set_meta(STAGE_META, Rules.SITES.size() - 1)
	_play(app, cue_for("skip"))
	refresh(app)

static func _replay_medley(app) -> void:
	if not is_open(app) or medley_state(app) != "ended":
		return
	app.modal.set_meta(MEDLEY_META, "playing")
	app.modal.set_meta(STAGE_META, -1)
	_play(app, cue_for("replay"))
	var clock := _clock(app)
	if clock != null:
		clock.start(REPLAY_LEAD)
	refresh(app)

# ------------------------------------------------------------------ updates --

static func _node(app, id: String) -> Control:
	return app.modal.find_child(id, true, false) as Control if is_open(app) else null

static func _text(app, id: String, value: String) -> void:
	var l := _node(app, id) as Label
	if l != null:
		l.text = value
		l.visible = value != ""

static func _vis(app, id: String, visible: bool, disabled: bool = false) -> void:
	var b := _node(app, id) as Control
	if b == null:
		return
	b.visible = visible
	if b is Button:
		(b as Button).disabled = disabled

static func _set_texture(app, id: String, tex: Texture2D) -> void:
	var t := _node(app, id) as TextureRect
	if t != null:
		t.texture = tex

static func refresh(app) -> void:
	if not is_open(app):
		return
	var s: Dictionary = app.session.snapshot
	var pub := public_of(s)
	var own := own_of(s)
	var site := _site(app)
	var pending: bool = app.modal.has_meta(PENDING)
	var phase := str(pub.get("phase", ""))
	var res := _node(app, "HaikouResult") as Label
	if res != null:
		res.text = str(app.modal.get_meta(RESULT_META, ""))
		res.visible = res.text != ""
	var line := str(PHASE_LINES.get(phase, "聽風夜的資訊要到車城海口才看得到。")) if not pub.is_empty() else "聽風夜的資訊要到車城海口才看得到。"
	match site:
		"guide":
			_text(app, "HaikouStatus", line)
			var theme_name := str(pub.get("theme_name", ""))
			_text(app, "HaikouTheme", "今年的曲：《%s》　%s" % [theme_name, wind_summary(s)] if theme_name != "" else "")
			_text(app, "HaikouProgress", "三處風鈴：已掛好 %d／%d 處　%s" % [int(pub.get("done_count", 0)), STATIONS.size(), "合奏完整了" if bool(pub.get("complete", false)) else "掛好才有完整的合奏"] if not pub.is_empty() else "")
			var lines := archive_lines(s, own)
			_text(app, "HaikouArchive", "我的聽風記憶\n%s" % "\n".join(lines) if not lines.is_empty() else "")
			_text(app, "HaikouTimes", "冬 2 日 09:00–21:00（17:30 起入夜聽風）\n冬 3 日 09:00–17:00 可補掛")
			_text(app, "HaikouNote", NOTE)
			_vis(app, "HaikouMedley", true, pending)
			var story := _node(app, "HaikouStory") as Button
			if story != null:
				story.disabled = not story_available()
				story.text = "看籌展短片" if story_available() else "短片準備中"
		"seat":
			var mine := seated_key(app)
			_text(app, "HaikouStatus", "%s　%s" % [SITE_NAMES.seat, line])
			var count := int(pub.get("seated", 0))
			_text(app, "HaikouSeatLine", ("你正坐在海堤上，聽風。" if mine != "" else "海堤邊的長椅，入夜後最適合聽風。") + ("　目前 %d 人坐著。" % count if count > 0 else ""))
			_vis(app, "HaikouSit", mine == "", pending or not allowed(s, "sit", site, mine))
			_vis(app, "HaikouStand", mine != "", pending)
			_vis(app, "HaikouMedley", mine != "", pending)
		"medley":
			var state := medley_state(app)
			var stage := medley_stage(app)
			var reduced := bool(app.view.reduced_motion)
			_text(app, "HaikouStatus", "%s　《%s》" % [SITE_NAMES.medley, str(pub.get("theme_name", ""))])
			var parts := medley_parts(s)
			for i in parts.size():
				var part: Dictionary = parts[i]
				var current := state == "playing" and i == stage and not reduced
				var played := reduced or state == "ended" or (state == "playing" and i < stage)
				_text(app, "HaikouMedleyText%d" % i, "%d　%s　%s　%s" % [i + 1, str(Rules.SITE_LABELS[part.site]), str(MATERIAL_SHORT[part.material]), "♪" if current else ("" if bool(part.done) else "（示範音色）")])
				_set_texture(app, "HaikouMedleyIcon%d" % i, icon("material", str(part.material)))
				var row := _node(app, "HaikouMedleyRow%d" % i)
				if row != null:
					row.modulate = Color(1, 1, 1, 1.0 if (current or played) else 0.45)
			_text(app, "HaikouMedleyLine", "三段樂句依序響起。沒掛完的站用示範木片代替。" if state != "ended" else "合奏結束了。想再聽一次就按重播。")
			_vis(app, "HaikouMedleySkip", state == "playing")
			_vis(app, "HaikouMedleyReplay", state == "ended")
			_vis(app, "HaikouMedleyBack", true)
		_:
			var st := site_state(s, site)
			var hung := hung_of(st)
			var live := festival(s)
			var done := bool(st.get("done", false))
			var read := bool(st.get("read", false))
			var spot := str(st.get("spot", ""))
			var material := str(st.get("material", ""))
			var head := "%s　%s" % [str(Rules.SITE_LABELS.get(site, "")), ("《%s》" % str(pub.get("theme_name", ""))) if not pub.is_empty() else ""]
			if spot != "":
				head += "　位置：%s" % str(SPOT_SHORT.get(spot, ""))
			if material != "":
				head += "　材料：%s" % str(MATERIAL_SHORT.get(material, ""))
			_text(app, "HaikouStatus", head)
			var strength := str(_dict(_dict(pub.get("wind", {})).get(site, {})).get("strength", ""))
			var show_wind := not pub.is_empty() and (read or not live)
			_text(app, "HaikouWind", ("風旗：%s" % wind_text(s, site)) if show_wind and wind_text(s, site) != "" else "風旗還沒看。")
			_set_texture(app, "HaikouFlagIcon", icon("flag", strength) if show_wind else null)
			_text(app, "HaikouSteps", step_text(s, site))
			_vis(app, "HaikouRead", not pub.is_empty() and not done, pending)
			var read_btn := _node(app, "HaikouRead") as Button
			if read_btn != null:
				read_btn.text = "再看一次風旗" if read else "看風旗"
				read_btn.icon = icon("flag", strength)
			var spot_row := live and read and spot == "" and not done
			_vis(app, "HaikouSpots", spot_row)
			for sp in Rules.SPOTS:
				_vis(app, "HaikouSpot_%s" % sp, spot_row, pending)
			var mat_row := live and spot != "" and hung.is_empty() and not done
			_vis(app, "HaikouMats", mat_row)
			for m in Rules.MATERIALS:
				var mb := _node(app, "HaikouMat_%s" % m) as Button
				if mb != null:
					mb.visible = mat_row
					mb.disabled = pending
					mb.button_pressed = false
					mb.modulate = Color(1, 1, 1, 1) if material != m else Color(0.85, 1.0, 0.85, 1)
			var len_row := live and material != "" and not done and hung.size() < Rules.SLOTS
			_vis(app, "HaikouLens", len_row)
			for ln in Rules.LENGTHS:
				_vis(app, "HaikouLen_%s" % ln, len_row, pending)
			_vis(app, "HaikouSlots", live and (material != "" or done))
			for i in Rules.SLOTS:
				var tile := _node(app, "HaikouSlot%d" % i) as TextureRect
				if tile != null:
					tile.texture = icon("length", hung[i]) if i < hung.size() else icon("length", "mid")
					tile.modulate = Color(1, 1, 1, 1) if i < hung.size() else Color(1, 1, 1, 0.3)
			var names := PackedStringArray()
			for h in hung:
				names.append(str(LENGTH_SHORT.get(h, "")))
			_text(app, "HaikouSlotLine", "已掛 %d／%d：%s" % [hung.size(), Rules.SLOTS, "、".join(names) if not names.is_empty() else "還沒有"])
	app._layout_preview.call_deferred()
	_focus(app)

static func _focus(app) -> void:
	if not is_open(app):
		return
	var owner: Control = (app.modal as Control).get_viewport().gui_get_focus_owner()
	if owner != null and app.modal.is_ancestor_of(owner) and owner.is_visible_in_tree() and not (owner is Button and (owner as Button).disabled):
		return
	for b in app.modal.find_children("Haikou*", "Button", true, false):
		var button := b as Button
		if button.is_visible_in_tree() and not button.disabled and button.focus_mode == Control.FOCUS_ALL:
			button.grab_focus()
			return

# ----------------------------------------------------------------- ambient --

## 夜裡靠近掛好的風旗站，隔一陣子輕輕響起該站的樂句；合奏或短片開著時不響。
static func ambient_site(s: Dictionary, position: Vector2) -> String:
	var pub := public_of(s)
	if not bool(pub.get("show", false)):
		return ""
	var best := ""
	var best_d := Rules.AMBIENT_RADIUS * Rules.AMBIENT_RADIUS
	for site in STATIONS:
		if not bool(site_state(s, site).get("done", false)):
			continue
		var d := position.distance_squared_to(Vector2(Rules.SITE_CELLS[site]) + Vector2(0.5, 0.5))
		if d <= best_d:
			best_d = d
			best = site
	return best

static func ambient(app, dt: float) -> void:
	var s: Dictionary = app.session.snapshot
	if str(s.get("region_id", "")) != Rules.REGION:
		app.set_meta("hw_ambient", 0.0)
		return
	if is_instance_valid(app.modal) and (app.modal.has_meta(SITE_META) and _site(app) == "medley" or app.modal.find_child("HaikouWindStory", true, false) != null):
		return
	var t := float(app.get_meta("hw_ambient", 0.0)) + dt
	if t < Rules.AMBIENT_SECONDS:
		app.set_meta("hw_ambient", t)
		return
	var person := _dict(_dict(s.get("players", {})).get(app.session.own_id, {}))
	if person.is_empty():
		return
	var site := ambient_site(s, Vector2(float(person.get("x", INF)), float(person.get("y", INF))))
	if site == "":
		app.set_meta("hw_ambient", Rules.AMBIENT_SECONDS)
		return
	app.set_meta("hw_ambient", 0.0)
	app.set_meta("hw_ambient_last", site)
	_play_part(app, s, site, str(site_state(s, site).get("material", "")))

# ----------------------------------------------------------------- art glue --

static func art() -> Variant:
	return load(ART_PATH) if ResourceLoader.exists(ART_PATH) else null

static func as_texture(v: Variant) -> Texture2D:
	if v is Texture2D:
		return v
	if v is Image:
		return ImageTexture.create_from_image(v)
	return null

static func _swatch(color: Color) -> Texture2D:
	var img := Image.create(24, 24, false, Image.FORMAT_RGBA8)
	img.fill(color)
	return ImageTexture.create_from_image(img)

## kind ∈ spot/material/length/flag。美術檔還沒到位時用純色方塊，永遠回傳可用的貼圖。
static func icon(kind: String, id: String) -> Texture2D:
	var a: Variant = art()
	var method: String = str({"spot": "spot_icon", "material": "material_icon", "length": "length_icon", "flag": "flag_icon"}.get(kind, ""))
	if a != null and method != "" and a.has_method(method):
		var tex := as_texture(a.call(method, id))
		if tex != null:
			return tex
	var colors := {
		"open": Color("d8b25a"), "lee": Color("5f8f9a"),
		"wood": Color("8a5a32"), "shell": Color("f0d6d0"), "mixed": Color("c49a7a"),
		"short": Color("e0c050"), "mid": Color("70a070"), "long": Color("5878a8"),
		"strong": Color("b85a3c"), "gentle": Color("8cbf9f"),
	}
	return _swatch(colors.get(id, Color("777777")))
