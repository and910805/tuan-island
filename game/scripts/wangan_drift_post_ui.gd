extends RefCounted
## 望安「風鈴漂流郵局」事件頁。規則與進度在 World／session（wangan_drift_post.gd），這裡只讀快照
## "own_wangan_drift_post"：{phase, year, watching, can_send, can_claim, claimed, sent,
##   mail:[{year,message,stamp}], desk:[x,y], mailbox:[x,y], nearby:[{id,name}]}
## 並對 desk／mailbox 的格子送 "wangan_drift_post" 動作：
##   "send:<phrase>:<stamp>:<target>"  在寄信桌寄出（target＝附近已核准好友的 id，或 "house"＝家門口信箱）
##   "claim"                          在信箱領取原創郵戳
## open(app, site)：site 為 "desk"（寫信、蓋章、寄出、看信船出港）或 "mailbox"（讀漂來的信、領郵戳）。
## 沒有自由輸入：信的內容只能從 Drift.PHRASES 選一句，再從 Drift.STAMPS 選一枚橡皮章。
## 草稿（句子／郵戳／收件人）只放在這個視窗的 metadata，不送出就不留下。
## 信船出港動畫（約 6 秒）只在寄信成功後、或按「再看一次」時本機播放；可略過；縮減動態時只畫靜態「已出港」畫面。
const Drift = preload("res://scripts/wangan_drift_post.gd")
const Art = preload("res://scripts/wangan_drift_post_art.gd")
const Venue=preload("res://scripts/wangan_drift_post_venue.gd")

const LAYOUT := "wangan_drift_post"
const ACTION := "wangan_drift_post"
const KEY := "own_wangan_drift_post"
const TITLE := "望安風鈴漂流郵局"
const SCENE := "DriftPostScene"
const SITES := ["desk", "mailbox"]
const SITE_META := "dp_site"
const MAILBOX_CELL := "dp_mailbox_cell"
const PENDING := "dp_pending"
const PAYLOAD := "dp_payload"
const HOUSE_TARGET := Drift.RESIDENT  # "resident": the on-duty resident's house mailbox
const HOUSE_NAME := "居民家信箱"
const PENDING_TIMEOUT := 8.0
const DEFAULT_FAIL := "這一步沒有完成，請再試一次。"
const DURATION := 6.0
const PHRASE_LABELS:={"calm":"祝平安","bell":"想念你","tide":"約再見"}
const STAMP_LABELS:={"shell":"貝殼","wave":"浪花"}
const INK := Color("303e32")
const GOOD := Color("3e664b")
const WARN := Color("9c4b32")

# ------------------------------------------------------------ pure helpers --

static func state(s: Dictionary) -> Dictionary:
	var v: Variant = s.get(KEY, {})
	return v if v is Dictionary else {}

static func norm_site(site: String) -> String:
	return site if site in SITES else "desk"

static func _safe_id(id: String) -> bool:
	return not id.is_empty() and not id.contains(":")

static func _entry_text(entry: Variant, id: String) -> String:
	if entry is Dictionary:
		for k in ["text", "name", "label", "title"]:
			if entry.has(k):
				return str(entry[k])
		return id
	return str(entry) if entry != null else id

static func phrase_ids() -> Array:
	var out: Array = []
	for k in Drift.PHRASES.keys():
		if _safe_id(str(k)):
			out.append(str(k))
	return out

static func stamp_ids() -> Array:
	var out: Array = []
	for k in Drift.STAMPS.keys():
		if _safe_id(str(k)):
			out.append(str(k))
	return out

static func phrase_text(id: String) -> String:
	return _entry_text(Drift.PHRASES.get(id), id)

static func stamp_name(id: String) -> String:
	return _entry_text(Drift.STAMPS.get(id), id)

static func host_name(s: Dictionary) -> String:
	var page := state(s)
	return str(page.get("host", Drift.host_of(int(page.get("year", 1)))))

## Approved friends standing at the desk (as wired by root; the target id is whatever root put in
## nearby[].id) plus the house mailbox = the on-duty resident ("resident"), which also works solo.
static func targets(s: Dictionary) -> Array:
	var out: Array = []
	var rows: Variant = state(s).get("nearby", [])
	if rows is Array:
		for row in rows:
			var id := str(row.get("id", "")) if row is Dictionary else ""
			if not id.is_empty() and id != HOUSE_TARGET and id.length() <= Drift.MAX_ACTOR_LEN:
				out.append({"id": id, "name": str(row.get("name", id))})
	out.append({"id": HOUSE_TARGET, "name": "%s（%s）" % [HOUSE_NAME, host_name(s)]})
	return out

static func target_name(s: Dictionary, id: String) -> String:
	for t: Dictionary in targets(s):
		if t.id == id:
			return str(t.name)
	return ""

static func mail_rows(s: Dictionary) -> Array:
	var rows: Variant = state(s).get("mail", [])
	return rows if rows is Array else []

## Snapshot cell for the site; the mailbox falls back to the desk cell when root wires no separate mailbox.
static func cell_for(s: Dictionary, site: String) -> Vector2i:
	var page := state(s)
	for key in [norm_site(site), "desk"]:
		var a: Variant = page.get(key)
		if a is Array and a.size() >= 2:
			return Vector2i(int(a[0]), int(a[1]))
	return Vector2i.ZERO

static func send_extra(phrase: String, stamp: String, target: String) -> String:
	return "send:%s:%s:%s" % [phrase, stamp, target]

static func mail_text(row: Dictionary) -> String:
	var message := str(row.get("message", ""))
	return phrase_text(message) if Drift.PHRASES.has(message) else message

static func mail_label(row: Dictionary) -> String:
	return str(row.get("label", ""))

static func mail_year(row: Dictionary) -> int:
	return int(row.get("year", 1))

# ---------------------------------------------------------------- structure --

static func is_open(app) -> bool:
	return is_instance_valid(app.modal) and app.modal.has_meta(SITE_META)

static func _site(app) -> String:
	return str(app.modal.get_meta(SITE_META, "desk")) if is_open(app) else "desk"

static func open(app, site: String = "desk", mailbox_cell:=Vector2i(-1,-1)) -> void:
	site = norm_site(site)
	var body: VBoxContainer = app._open_modal(TITLE, false, true)
	app.modal.set_meta("life_modal_layout", LAYOUT)
	app.modal.set_meta(SITE_META, site)
	app.modal.set_meta(MAILBOX_CELL,mailbox_cell)
	body.add_theme_constant_override("separation", 6)
	var scene := Scene.new()
	scene.name = SCENE
	scene.site = site
	scene.reduced_motion = bool(app.view.reduced_motion)
	scene.harbor = Art.harbor()
	scene.finished.connect(refresh_open.bind(app))
	body.add_child(scene)
	# Title for the page body (separate from the controls label below).
	var heading: Label = app.heading_label("寄信桌" if site == "desk" else "漂流信箱", 18)
	heading.name = "DriftPostTitle"
	heading.add_theme_color_override("font_color", INK)
	body.add_child(heading)
	var status: Label = app.label("", 17)
	status.name = "DriftPostStatus"
	status.add_theme_color_override("font_color", INK)
	body.add_child(status)
	var paper := Paper.new()
	paper.name = "DriftPostPaper"
	var message: Label = app.label("", 17)
	message.name = "DriftPostMessage"
	message.add_theme_color_override("font_color", INK)
	paper.add_child(message)
	message.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	message.offset_left = 14.0
	message.offset_top = 10.0
	message.offset_right = -70.0
	message.offset_bottom = -8.0
	body.add_child(paper)
	var controls: Label = app.label("", 15)
	controls.name = "DriftPostControlsLabel"
	controls.add_theme_color_override("font_color", INK)
	body.add_child(controls)
	_row(body, "DriftPostPhrases")
	_row(body, "DriftPostStamps")
	_row(body, "DriftPostTargets")
	_row(body, "DriftPostMailRows")
	var acts := _row(body, "DriftPostActions")
	_button(app, acts, "DriftPostSend", "寄出這封信", _send.bind(app))
	_button(app, acts, "DriftPostClaim", "領取原創郵戳", _claim.bind(app))
	_button(app, acts, "DriftPostInbox", "查看信箱", open.bind(app,"mailbox"))
	_button(app,acts,"DriftPostRoute","在地圖上找郵局",app._calendar_open_route.bind(Drift.KEY,Drift.REGION))
	_button(app, acts, "DriftPostBoatReplay", "再看一次信船", _replay.bind(app))
	_button(app, acts, "DriftPostBoatSkip", "略過動畫", _skip.bind(app))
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

static func _button(app, parent: Node, id: String, caption: String, callback: Callable) -> Button:
	var b: Button = app.button(caption, callback)
	b.name = id
	b.focus_mode = Control.FOCUS_ALL
	b.custom_minimum_size = Vector2(0, 36)
	b.add_theme_font_size_override("font_size", 16)
	parent.add_child(b)
	return b

static func _choice(app, parent: Node, id: String, tip: String, callback: Callable) -> Button:
	var b := _button(app, parent, id, "", callback)
	b.custom_minimum_size = Vector2(96, 36)
	b.tooltip_text = tip
	return b

## main._layout_preview: centred, as tall as its content; fits 1024×640 and 1280×800 (the page scrolls when taller).
static func layout(app, bounds: Vector2) -> void:
	var modal: Control = app.modal
	var width := minf(700.0, bounds.x - 24.0)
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

## Choice buttons depend on the id lists; rebuild only when those change.
static func _build_choices(app, s: Dictionary) -> void:
	var phrases := phrase_ids()
	var stamps := stamp_ids()
	var tgt := targets(s)
	var ids: Array = []
	for t: Dictionary in tgt:
		ids.append(str(t.id) + "=" + str(t.name))
	var mails := mail_rows(s)
	var signature := "%s|%s|%s|%d" % [",".join(PackedStringArray(phrases)), ",".join(PackedStringArray(stamps)), ",".join(PackedStringArray(ids)), mails.size()]
	if str(app.modal.get_meta("dp_ids", "")) == signature:
		return
	app.modal.set_meta("dp_ids", signature)
	for row_id in ["DriftPostPhrases", "DriftPostStamps", "DriftPostTargets", "DriftPostMailRows"]:
		var row := _node(app, row_id)
		for c in row.get_children():
			row.remove_child(c)
			c.queue_free()
	var phrase_row := _node(app, "DriftPostPhrases")
	for id: String in phrases:
		_choice(app, phrase_row, "DriftPostPhrase_" + id, "選這句話", _choose.bind(app, "phrase", id))
	var stamp_row := _node(app, "DriftPostStamps")
	for id: String in stamps:
		var b := _choice(app, stamp_row, "DriftPostStamp_" + id, "蓋上%s郵戳" % stamp_name(id), _choose.bind(app, "stamp", id))
		b.custom_minimum_size = Vector2(110, 36)
		b.icon = Art.stamp(id)
		b.add_theme_constant_override("icon_max_width", 24)
	var target_row := _node(app, "DriftPostTargets")
	for i in tgt.size():  # indexed names: friend ids are arbitrary strings, not safe node names
		var tid := str(tgt[i].id)
		var b := _choice(app, target_row, "DriftPostTarget_%d" % i, "寄給%s" % str(tgt[i].name), _choose.bind(app, "target", tid))
		b.custom_minimum_size = Vector2(110, 36)
	var mail_row := _node(app, "DriftPostMailRows")
	for i in mails.size():
		var b := _choice(app, mail_row, "DriftPostMail_%d" % i, "讀這封信（只能閱讀）", _read.bind(app, i))
		b.custom_minimum_size = Vector2(110, 36)

# ------------------------------------------------------------------ actions --

static func _choose(app, kind: String, id: String) -> void:
	if not is_open(app) or app.modal.has_meta(PENDING):
		return
	var meta := "dp_" + kind
	app.modal.set_meta(meta, "" if str(app.modal.get_meta(meta, "")) == id else id)
	refresh(app)

static func _read(app, index: int) -> void:
	if not is_open(app):
		return
	app.modal.set_meta("dp_read", index)
	refresh(app)

static func _draft(app) -> Dictionary:
	return {
		"phrase": str(app.modal.get_meta("dp_phrase", "")),
		"stamp": str(app.modal.get_meta("dp_stamp", "")),
		"target": str(app.modal.get_meta("dp_target", "")),
	}

static func _action_cell(app,site:String) -> Vector2i:
	var private_box:Vector2i=app.modal.get_meta(MAILBOX_CELL,Vector2i(-1,-1))
	return private_box if site=="mailbox" and private_box.x>=0 else cell_for(app.session.snapshot,site)

static func _in_reach(app,site:String) -> bool:
	var s:Dictionary=app.session.snapshot
	var person:Dictionary=s.get("players",{}).get(app.session.own_id,{})
	var pos:=Vector2(float(person.get("x",INF)),float(person.get("y",INF)))
	return Venue.near(pos,_action_cell(app,site))

static func _dispatch(app, extra: String, site: String) -> void:
	if not _in_reach(app,site):return
	var sequence: int = app.session.counter + 1
	app.modal.set_meta(PENDING, sequence)
	app.modal.set_meta(PAYLOAD, extra)
	if is_instance_valid(app.modal_feedback):
		app.modal_feedback.text = ""
	if int(app.session.perform(ACTION, _action_cell(app,site), extra)) == 0:
		_clear_pending(app, sequence)  # session shutting down: nothing was sent
	else:
		app.get_tree().create_timer(PENDING_TIMEOUT).timeout.connect(_expire.bind(app, sequence))
	refresh(app)

static func _send(app) -> void:
	if not is_open(app) or app.modal.has_meta(PENDING) or _site(app) != "desk":
		return
	var s: Dictionary = app.session.snapshot
	var d := _draft(app)
	if not bool(state(s).get("can_send", false)) or d.phrase.is_empty() or d.stamp.is_empty() or d.target.is_empty():
		refresh(app)
		return
	if not Drift.PHRASES.has(d.phrase) or not Drift.STAMPS.has(d.stamp) or target_name(s, d.target).is_empty():
		refresh(app)
		return
	_dispatch(app, send_extra(d.phrase, d.stamp, d.target), "desk")

static func _claim(app) -> void:
	if not is_open(app) or app.modal.has_meta(PENDING) or _site(app) != "mailbox":
		return
	var page := state(app.session.snapshot)
	if not bool(page.get("can_claim", false)) or bool(page.get("claimed", false)):
		refresh(app)
		return
	_dispatch(app, "claim", "mailbox")

static func _clear_pending(app, sequence: int) -> void:
	if is_open(app) and int(app.modal.get_meta(PENDING, 0)) == sequence:
		app.modal.remove_meta(PENDING)
		app.modal.remove_meta(PAYLOAD)

## Lost link: release the page instead of leaving it stuck.
static func _expire(app, sequence: int) -> void:
	if not is_instance_valid(app) or not is_open(app) or int(app.modal.get_meta(PENDING, 0)) != sequence:
		return
	_clear_pending(app, sequence)
	if is_instance_valid(app.modal_feedback):
		app.modal_feedback.text = DEFAULT_FAIL
	refresh(app)

static func handle_result(app, sequence: int, action: String, result: Dictionary) -> void:
	if action != ACTION or not is_open(app) or int(app.modal.get_meta(PENDING, 0)) != sequence:
		return
	var payload := str(app.modal.get_meta(PAYLOAD, ""))
	_clear_pending(app, sequence)
	var ok := bool(result.get("ok", false))
	if is_instance_valid(app.modal_feedback):
		app.modal_feedback.text = str(result.get("message", "" if ok else DEFAULT_FAIL))
	if ok:
		if payload.begins_with("send:"):
			app.modal.set_meta("dp_target", "")
			app.modal.set_meta("dp_phrase", "")
			if app.sound:
				app.sound.play_cue("shell_chime")
		elif payload == "claim" and app.sound:
			app.sound.play_cue("reward")
	refresh(app)

static func _scene(app) -> Scene:
	return _node(app, SCENE) as Scene

static func _play(app) -> void:
	var scene := _scene(app)
	if scene != null:
		scene.reduced_motion = bool(app.view.reduced_motion)
		scene.start()

static func _replay(app) -> void:  # Local only: never sends a request.
	if is_open(app) and _site(app) == "desk" and not app.modal.has_meta(PENDING) and state(app.session.snapshot).get("watching",false) and _in_reach(app,"desk"):
		if app.sound:
			app.sound.play_cue("shell_chime")
		_play(app)
		refresh(app)

static func _skip(app) -> void:
	var scene := _scene(app) if is_open(app) else null
	if scene != null:
		scene.stop()  # emits finished → refresh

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

static func status_text(s: Dictionary, site: String, d: Dictionary, pending: bool) -> String:
	var page := state(s)
	if pending:
		return "正在把信交給郵局……" if site == "desk" else "正在蓋章……"
	if site == "mailbox":
		if bool(page.get("claimed", false)):
			return "「%s」已收進郵票冊。" % Drift.REWARD_NAME
		if bool(page.get("can_claim", false)):
			return "信箱裡有信了。可以領一枚「%s」，一人一枚。" % Drift.REWARD_NAME
		if bool(page.get("pending", false)):
			return "明天早上八點可收回信或回執。"
		return "信箱裡還沒有信。朋友的信和回信會在隔天早上八點後漂來。"
	if not bool(page.get("can_send", false)):
		if bool(page.get("watching", false)):
			return "寄信窗口關了。可以看傍晚的郵船出港。"
		if bool(page.get("sent", false)):
			return "郵局已收信。傍晚六點來看郵船，明早八點開信箱。"
		return "現在還不能寄信。夏 12 日早上九點到傍晚六點開窗。"
	if d.phrase.is_empty() or d.stamp.is_empty() or d.target.is_empty():
		return "選一句話、蓋一枚郵戳，再選收件人。"
	return "信寫好了，可以寄出。"

static func refresh(app) -> void:
	if not is_open(app):
		return
	var s: Dictionary = app.session.snapshot
	var page := state(s)
	var site := _site(app)
	var desk := site == "desk"
	_build_choices(app, s)
	var pending: bool = app.modal.has_meta(PENDING)
	var scene := _scene(app)
	var playing := scene != null and scene.playing
	var phrases := phrase_ids()
	var stamps := stamp_ids()
	var tgt := targets(s)
	var mails := mail_rows(s)
	var d := _draft(app)
	# Drop draft choices that are no longer valid.
	if not phrases.has(d.phrase):
		d.phrase = ""
		app.modal.set_meta("dp_phrase", "")
	if not stamps.has(d.stamp):
		d.stamp = ""
		app.modal.set_meta("dp_stamp", "")
	if target_name(s, d.target).is_empty():
		d.target = ""
		app.modal.set_meta("dp_target", "")
	var read := clampi(int(app.modal.get_meta("dp_read", 0)), 0, maxi(mails.size() - 1, 0))
	var can_send := bool(page.get("can_send", false))
	var can_claim := bool(page.get("can_claim", false)) and not bool(page.get("claimed", false))
	var near:=_in_reach(app,site)
	var composing := desk and can_send and near and not playing

	var line := status_text(s, site, d, pending)
	var status := _node(app, "DriftPostStatus") as Label
	if not near and (can_send or can_claim or page.get("watching",false)):line="走到郵局旁，就能在現場操作。"
	var heading:=_node(app,"DriftPostTitle") as Label
	if desk:heading.text="棚下寄信桌" if page.get("covered",false) else "寄信桌"
	status.text = line
	status.add_theme_color_override("font_color", GOOD if (bool(page.get("claimed", false)) or (desk and playing)) else INK)
	var controls := _node(app, "DriftPostControlsLabel") as Label
	if desk:
		controls.text = "① 問候　② 郵戳　③ 收件人"
		if tgt.size() == 1:
			controls.text += "　附近沒有島友，也可寄給值班居民。"
	else:
		controls.text = "選一封來信閱讀"
	controls.visible = composing or (not desk and mails.size()>1)

	# Paper: the draft at the desk, the opened letter at the mailbox.
	var paper := _node(app, "DriftPostPaper") as Paper
	var message := _node(app, "DriftPostMessage") as Label
	var paper_text := ""
	var paper_stamp := ""
	var paper_label := ""
	if desk:
		paper_stamp = d.stamp
		paper_text = phrase_text(d.phrase) if not d.phrase.is_empty() else "（請在下面選一句話）"
		if not d.target.is_empty():
			paper_text += "\n　→ %s" % target_name(s, d.target)
		paper_label = "信紙：" + paper_text.replace("\n", " ") + ("，郵戳" + stamp_name(d.stamp) if not d.stamp.is_empty() else "")
	elif not mails.is_empty():
		var row: Dictionary = mails[read] if mails[read] is Dictionary else {}
		paper_text = "第 %d 年　%s\n%s" % [mail_year(row), mail_label(row), mail_text(row)]
		paper_stamp = str(row.get("stamp", ""))
		paper_label = "漂來的信：" + paper_text.replace("\n", " ")
	message.text = paper_text
	paper.custom_minimum_size.y=96.0 if desk else 134.0
	var texture:Texture2D=Art.stamp(paper_stamp) if not paper_stamp.is_empty() else null
	if paper.stamp_texture!=texture:
		paper.stamp_texture=texture
		paper.queue_redraw()
	paper.visible = composing or (not desk and not mails.is_empty())
	paper.set("accessibility_description", paper_label)
	paper.tooltip_text = paper_label

	for row_id in ["DriftPostPhrases", "DriftPostStamps", "DriftPostTargets"]:
		_show(app, row_id, composing, false)
	_show(app, "DriftPostMailRows", not desk and mails.size() > 1, false)
	for id: String in phrases:
		var b := _node(app, "DriftPostPhrase_" + id) as Button
		if b != null:
			b.text = ("✓ " if id == d.phrase else "") + str(PHRASE_LABELS[id])
			b.tooltip_text=phrase_text(id)
			b.disabled = pending
	for id: String in stamps:
		var b := _node(app, "DriftPostStamp_" + id) as Button
		if b != null:
			b.text = ("✓ " if id == d.stamp else "") + str(STAMP_LABELS[id])
			b.disabled = pending
	for i in tgt.size():
		var b := _node(app, "DriftPostTarget_%d" % i) as Button
		if b != null:
			var target_label:=host_name(s) if tgt[i].id==HOUSE_TARGET else str(tgt[i].name)
			b.text = ("✓ " if str(tgt[i].id) == d.target else "") + target_label
			b.disabled = pending
	for i in mails.size():
		var b := _node(app, "DriftPostMail_%d" % i) as Button
		if b != null:
			var row: Dictionary = mails[i] if mails[i] is Dictionary else {}
			b.text = ("✓ " if i == read else "") + "第 %d 年・%s" % [mail_year(row), mail_label(row).get_slice("：",0)]

	var complete:bool = not d.phrase.is_empty() and not d.stamp.is_empty() and not d.target.is_empty()
	_show(app, "DriftPostSend", composing, pending or not complete)
	_show(app, "DriftPostClaim", not desk and (can_claim or bool(page.get("claimed", false))), pending or not can_claim or not near)
	(_node(app, "DriftPostClaim") as Button).text = ("領取" + Drift.REWARD_NAME) if not bool(page.get("claimed", false)) else "郵票已領取"
	_show(app,"DriftPostInbox",desk and not mails.is_empty() and not playing,pending)
	_show(app,"DriftPostRoute",not near and (can_send or can_claim or page.get("watching",false)),false)
	_show(app, "DriftPostBoatReplay", desk and bool(page.get("watching", false)) and near and not playing and not pending, false)
	(_node(app,"DriftPostBoatReplay") as Button).text="再看一次" if scene.departed else "看郵船出港"
	_show(app, "DriftPostBoatSkip", desk and playing, false)
	var acts := _node(app, "DriftPostActions")
	acts.visible = false
	for c in acts.get_children():
		acts.visible = acts.visible or (c as Control).visible

	if scene != null:
		scene.visible=(desk and not can_send) or (not desk and mails.is_empty())
		scene.reduced_motion = bool(app.view.reduced_motion)
		var boat_line := "信船正在出港" if playing else ("信船已出港" if scene.departed else "信船停在棧橋邊")
		scene.present({"flag": can_claim, "label": ("寄信桌，" if desk else "漂流信箱，") + (boat_line if desk else ("有新信" if not mails.is_empty() else "沒有信"))})
	app._layout_preview.call_deferred()
	_focus(app)

static func _focus(app) -> void:
	if not is_open(app):
		return
	var owner: Control = (app.modal as Control).get_viewport().gui_get_focus_owner()
	if owner != null and app.modal.is_ancestor_of(owner) and owner.is_visible_in_tree() and not (owner is Button and (owner as Button).disabled):
		return
	for b in app.modal.find_children("DriftPost*", "Button", true, false):
		var button := b as Button
		if button.is_visible_in_tree() and not button.disabled and button.focus_mode == Control.FOCUS_ALL:
			button.grab_focus()
			return

# -------------------------------------------------------------------- paper --

## 信紙：米色紙張＋淡橫線，右上角蓋一枚橡皮章（稍微歪一點，角度分段）。文字是子節點 DriftPostMessage。
class Paper extends Control:
	const SHEET := Color("f6ecd2")
	const EDGE := Color("c7b88c")
	const RULE := Color("e3d6b0")

	var stamp_texture: Texture2D = null

	func _init() -> void:
		custom_minimum_size = Vector2(0, 96)
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		size_flags_horizontal = Control.SIZE_EXPAND_FILL

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		draw_rect(Rect2(r.position + Vector2(3, 3), r.size - Vector2(3, 3)), Color(0, 0, 0, 0.12))
		draw_rect(Rect2(r.position, r.size - Vector2(3, 3)), SHEET)
		draw_rect(Rect2(r.position, r.size - Vector2(3, 3)), EDGE, false, 2.0)
		var y := 34.0
		while y < size.y - 12.0:
			draw_rect(Rect2(10, y, size.x - 86.0, 1), RULE)
			y += 22.0
		if stamp_texture != null:
			var box := Vector2(52, 52)
			var center := Vector2(size.x - 40.0, 36.0).round()
			draw_set_transform(center, -0.14, Vector2.ONE)
			draw_texture_rect(stamp_texture, Rect2(-box * 0.5, box), false)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

# -------------------------------------------------------------------- scene --

## 棧橋小景：藍調時刻的海港。傍晚可選看信船出港（約 DURATION 秒，可略過）。
## 信箱＝棧橋上的信箱，有可領取的東西時旗子豎起。純繪製。縮減動態：不播放，直接畫「已出港」靜態畫面。
class Scene extends Control:
	signal finished
	const CROP_Y := 52.0  # rows of the 320x144 harbor art that are shown (sea + dock)
	const CROP_H := 62.0
	const HEIGHT := 124.0  # = CROP_H * 2: integer pixel scale
	const WOOD_DARK := Color("5e3b25")
	const FLAG := Color("c9503a")

	var site := "desk"
	var reduced_motion := false
	var playing := false
	var departed := false
	var harbor: Texture2D = null
	var flag_up := false
	var _t := 0.0

	func _init() -> void:
		custom_minimum_size = Vector2(0, HEIGHT)
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		set_process(false)

	func present(state: Dictionary) -> void:
		flag_up = bool(state.get("flag", false))
		set("accessibility_description", str(state.get("label", "")))
		tooltip_text = str(state.get("label", ""))
		queue_redraw()

	func start() -> void:
		departed = true
		if reduced_motion:
			playing = false
			set_process(false)
			queue_redraw()
			return
		_t = 0.0
		playing = true
		set_process(true)
		queue_redraw()

	func stop() -> void:
		var was := playing
		playing = false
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

	func _progress() -> float:
		if playing:
			return clampf(_t / DURATION, 0.0, 1.0)
		return 1.0 if departed else 0.0

	func _draw() -> void:
		var w := size.x
		draw_rect(Rect2(Vector2.ZERO, size), Color("1b2a4a"))
		# 港口圖是 320×144 的整張夜景：裁出海面與棧橋那一條，用整數 2 倍放大、置中。
		var scale_value := HEIGHT / CROP_H
		if harbor != null:
			var src_w := minf(320.0, floorf(w / scale_value))
			var src := Rect2((320.0 - src_w) * 0.5, CROP_Y, src_w, CROP_H)
			draw_texture_rect_region(harbor, Rect2(floorf((w - src_w * scale_value) * 0.5), 0, src_w * scale_value, HEIGHT), src)
		if site == "mailbox":
			_mailbox(Vector2(floorf(w * 0.5), HEIGHT - 6.0))
			return
		var p := _progress()
		var eased := p * p * (3.0 - 2.0 * p)
		var dock := Vector2(w * 0.24, HEIGHT - 40.0)
		var far := Vector2(w * 0.86, HEIGHT - 58.0)
		var at := dock.lerp(far, eased)
		var bob := snappedf(sin(_t * 3.0) * 2.0, 1.0) if playing else 0.0
		_boat((at + Vector2(0, bob)).round(), lerpf(1.0, 0.65, eased))

	func _boat(at: Vector2, scale_value: float) -> void:
		var extent:=(Vector2(112,56)*scale_value).round()
		draw_texture_rect(Art.boat(),Rect2(at-Vector2(extent.x*0.5,extent.y),extent),false)

	func _mailbox(base: Vector2) -> void:
		draw_rect(Rect2(base.x - 2, base.y - 30, 4, 30), WOOD_DARK)
		draw_rect(Rect2(base.x - 16, base.y - 50, 32, 22), Color("c9503a").darkened(0.1))
		draw_rect(Rect2(base.x - 16, base.y - 50, 32, 4), Color("e06a52"))
		draw_rect(Rect2(base.x - 10, base.y - 38, 20, 3), Color("3a2a22"))
		var flag_y := base.y - 66.0 if flag_up else base.y - 46.0
		draw_rect(Rect2(base.x + 16, flag_y, 3, 20), WOOD_DARK)
		draw_rect(Rect2(base.x + 19, flag_y, 10, 7), FLAG)
