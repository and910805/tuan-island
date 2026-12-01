extends RefCounted
## 節慶請帖：居民在活動前一日寫的一封短信（內容全由 festival_calendar.gd 的 letter()/letters() 提供）。
##
## 入口：
##   open(app, id)       讀某個節慶的請帖（節慶曆詳情的「讀請帖」按鈕、HUD 小信封都走這裡）
##   refresh_hud(app)    有尚未讀過的請帖時，在天氣徽章下方顯示一枚小信封；沒有就收起來
##   layout_hud(app, bounds) / layout(app, bounds)  版面
## 已讀紀錄只存本機（與 festival notice 同一個 cfg，key 為請帖 key），不寫入遊戲資料、不送任何 session 動作。
## 信封不搶焦點（FOCUS_NONE）；鍵盤與手把改由節慶曆走到同一封信。
const Model=preload("res://scripts/festival_calendar.gd")
const Shell=preload("res://scripts/life_ui_shell.gd")
const Pixel=preload("res://scripts/inventory_pixel_theme.gd")
const CanalVenue=preload("res://scripts/lanyang_canal_day_venue.gd")

const LAYOUT:="festival_letter"
const ICON:="FestivalLetterIcon"
const TODAY:="FestivalTodayButton"
const TITLE:="節慶請帖"
const INK:=Color("3d422d")
const MUTED:=Color("7a6f58")
const GO_CALENDAR:="在節慶曆查看"
const ICON_SIZE:=40

static func is_open(app) -> bool:
	return is_instance_valid(app.modal) and app.modal.has_meta("fl_body") and is_instance_valid(app.modal.get_meta("fl_body"))

static func letters(app) -> Array:
	if app.session==null or str(app.session.own_id).is_empty():return []
	return Model.letters(app.session.snapshot,str(app.session.own_id))

static func letter(app,id:String) -> Dictionary:
	if app.session==null:return {}
	return Model.letter(app.session.snapshot,id,str(app.session.own_id))

static func unread(app) -> Array:
	var out:Array=[]
	for one:Dictionary in letters(app):
		if not app.festival_letter_read(str(one.key)):out.append(one)
	return out

# ------------------------------------------------------------------- reader --

static func open(app,id:String) -> void:
	var one:=letter(app,id)
	if one.is_empty():return
	var body:VBoxContainer=app._open_modal(TITLE,false,true)
	app.modal.set_meta("life_modal_layout",LAYOUT)
	app.modal.set_meta("fl_body",body)
	app.modal.set_meta("fl_illustrated",id==CanalVenue.Event.KEY)
	body.add_theme_constant_override("separation",8)
	var card:=PanelContainer.new()
	card.name="FestivalLetterPaper"
	var style:=Pixel.paper_style()
	style.set_content_margin(SIDE_TOP,10)
	style.set_content_margin(SIDE_BOTTOM,10)
	card.add_theme_stylebox_override("panel",style)
	card.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	body.add_child(card)
	var column:=VBoxContainer.new()
	column.add_theme_constant_override("separation",6)
	card.add_child(column)
	var head:=HBoxContainer.new()
	head.add_theme_constant_override("separation",8)
	column.add_child(head)
	head.add_child(Shell.picture(Shell.icon("letter"),36))
	var title:Label=app.label(str(one.title),21)
	title.name="FestivalLetterTitle"
	title.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	title.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	title.add_theme_color_override("font_color",INK)
	title.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	head.add_child(title)
	for pair in [["FestivalLetterDate","日期　%s"%str(one.date)],["FestivalLetterTime","時間　%s"%str(one.time)],["FestivalLetterPlace","地點　%s"%str(one.place)]]:
		var line:Label=app.label(str(pair[1]),15)
		line.name=str(pair[0])
		line.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		line.add_theme_color_override("font_color",MUTED)
		column.add_child(line)
	column.add_child(HSeparator.new())
	var text:Label=app.label(str(one.body),16)
	text.name="FestivalLetterBody"
	text.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	text.add_theme_color_override("font_color",INK)
	text.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	column.add_child(text)
	if id==CanalVenue.Event.KEY:
		var path_row:=HBoxContainer.new()
		path_row.name="CanalDayLetterRoute"
		path_row.add_theme_constant_override("separation",8)
		column.add_child(path_row)
		for index in range(3):
			if index>0:path_row.add_child(app.label("→",15))
			path_row.add_child(Shell.picture(CanalVenue.model_icon(),22))
			path_row.add_child(app.label(CanalVenue.TITLES["gate%d"%index],15))
	var signature:Label=app.label(str(one.host)+" 敬邀",15)
	signature.name="FestivalLetterFrom"
	signature.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	signature.add_theme_color_override("font_color",INK)
	column.add_child(signature)
	var go:Button=app.button(GO_CALENDAR,func():_go_calendar(app,id))
	go.name="FestivalLetterCalendar"
	go.focus_mode=Control.FOCUS_ALL
	go.custom_minimum_size.y=38
	go.size_flags_horizontal=Control.SIZE_SHRINK_BEGIN
	if is_instance_valid(app.modal_feedback):
		var footer:=HBoxContainer.new()
		footer.name="FestivalLetterFooter"
		app.modal_feedback.get_parent().add_child(footer)
		app.modal_feedback.reparent(footer,false)
		app.modal_feedback.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		footer.add_child(go)
	else:
		body.add_child(go)
	app.festival_letter_mark(str(one.key))
	if is_instance_valid(app.modal_feedback):app.modal_feedback.text="Esc 回到島上"
	app._layout_preview.call_deferred()
	_focus_start.call_deferred(app)
	refresh_hud(app)

static func layout(app,bounds:Vector2) -> void:
	var modal:Control=app.modal
	var width:=minf(686,bounds.x-48)
	var height:=minf(552 if modal.get_meta("fl_illustrated",false) else 500,bounds.y-48)
	modal.size=Vector2(width,height)
	modal.position=Vector2(floorf((bounds.x-width)/2),maxf(6.0,floorf((bounds.y-height)/2)))

static func _go_calendar(app,id:String) -> void:
	if not is_open(app):return
	app._festival_calendar_open(id)

static func _focus_start(app) -> void:
	if not is_open(app):return
	var go:=app.modal.find_child("FestivalLetterCalendar",true,false) as Control
	if go!=null:go.grab_focus()

# ---------------------------------------------------------------------- HUD --

## 小信封：只在有未讀請帖時出現，位於天氣徽章下方，不接焦點、不開視窗。
static func refresh_hud(app) -> void:
	if not app.village_art_preview or not is_instance_valid(app.hud) or app.hud.get_node_or_null("LocationBadge")==null:return
	_refresh_today(app)
	var waiting:=unread(app) if app.playing else []
	var icon:=app.hud.get_node_or_null(ICON) as Button
	if waiting.is_empty():
		if icon!=null:
			var was_visible:=icon.visible
			Shell.set_note_visible(app,icon,false)
			if was_visible:app._layout_preview.call_deferred()
		return
	var id:=str((waiting[0] as Dictionary).id)
	if icon==null:
		icon=Shell.icon_button(app,"letter","",
			"",func():open(app,str(app.hud.get_node(ICON).get_meta("letter_id"))),ICON_SIZE)
		icon.name=ICON
		icon.focus_mode=Control.FOCUS_NONE
		icon.size=Vector2(ICON_SIZE,ICON_SIZE)
		icon.hide()
		app.hud.add_child(icon)
		app.preview_controls.append(icon)
	icon.set_meta("letter_id",id)
	var tip:="%s寄來請帖（點一下閱讀；也可在節慶曆讀）"%str((waiting[0] as Dictionary).host)
	if waiting.size()>1:tip+="\n另有 %d 封未讀"%(waiting.size()-1)
	if icon.tooltip_text!=tip:icon.tooltip_text=tip
	var was_hidden:=not icon.visible
	Shell.set_note_visible(app,icon,true)
	if was_hidden:app._layout_preview.call_deferred()

static func _refresh_today(app) -> void:
	var entry: Dictionary = {}
	if app.playing and app.session != null and not str(app.session.own_id).is_empty():
		entry = Model.today(app.session.snapshot,true)
	var chip := app.hud.get_node_or_null(TODAY) as Button
	if chip == null:
		if entry.is_empty():return
		chip = Button.new()
		chip.name = TODAY
		chip.theme_type_variation = "ItemSlot"
		chip.focus_mode = Control.FOCUS_NONE
		chip.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		chip.icon = Shell.icon("calendar")
		chip.add_theme_constant_override("icon_max_width", 24)
		chip.add_theme_constant_override("h_separation", 6)
		chip.custom_minimum_size.y = ICON_SIZE
		chip.pressed.connect(func():app._festival_calendar_open(str(chip.get_meta("event_id"))))
		chip.minimum_size_changed.connect(func():app._layout_preview.call_deferred())
		chip.hide()
		app.hud.add_child(chip)
		app.preview_controls.append(chip)
	var was_visible := chip.visible
	if not entry.is_empty():
		chip.set_meta("event_id", str(entry.id))
		var caption: String = {"open":"節慶開場","replay":"節慶補辦"}.get(entry.phase,"今日節慶")
		if chip.text != caption:chip.text = caption
		var tip := "%s\n%s" % [entry.title, entry.place]
		if entry.phase=="replay":tip+="\n"+str(entry.window)
		if int(entry.count) > 1:tip += "\n另有 %d 場，點開節慶曆查看" % (int(entry.count) - 1)
		if chip.tooltip_text != tip:chip.tooltip_text = tip
	Shell.set_note_visible(app, chip, not entry.is_empty())
	if was_visible != chip.visible:app._layout_preview.call_deferred()

static func layout_hud(app,_bounds:Vector2) -> void:
	var icon:=app.hud.get_node_or_null(ICON) as Control
	var chip:=app.hud.get_node_or_null(TODAY) as Control
	var top:Control=app.preview_top
	var right := top.position.x + top.size.x
	var y := top.position.y + top.size.y + 6.0
	if icon != null:
		icon.size = Vector2(ICON_SIZE, ICON_SIZE)
		icon.position = Vector2(right - ICON_SIZE, y)
		if icon.visible:right -= ICON_SIZE + 6.0
	if chip != null:
		chip.size = chip.get_combined_minimum_size() + Vector2(12.0,0.0)
		chip.position = Vector2(right - chip.size.x, y)
	var shortcuts:=app.hud.get_node_or_null("LifeShortcuts") as Control
	if shortcuts == null:return
	for control: Control in [icon, chip]:
		if control != null and control.visible and shortcuts.get_rect().intersects(control.get_rect()):
			shortcuts.position.y = control.position.y + control.size.y + 6.0
