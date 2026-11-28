extends RefCounted
## 島民手冊「地方記憶・年代與地點」索引頁（規劃書第 40 章）。資料與解鎖規則在 history_index.gd。
##
## 版面：沿用 history_ui 的地方記憶視窗（life_modal_layout=history_memory，860×580、內容在 ModalScroll
## 捲動）；字級一律走 app.label／app.button，125% 文字只會讓內容變長、由捲動容納，不靠固定高度。
## 不設 history_body／history_mode meta：主程式每次快照都會呼叫 HistoryUI.refresh，有 history_body
## 就會被當成原頁重畫；索引頁用自己的 history_index_* meta，快照更新時不被動到。
## 按 Esc 與「關閉」照舊關掉整個視窗（與其他地方記憶頁相同）；頁內的「返回」回到呼叫端。
## 與 history_ui 不互相 preload（history_ui 掛索引按鈕）：開原頁時執行期 load。

const Index=preload("res://scripts/history_index.gd")
const Pixel=preload("res://scripts/inventory_pixel_theme.gd")
const HISTORY_UI_PATH:="res://scripts/history_ui.gd"
const DATE_COLOR:=Color("7a4a00") # 同 history_ui.DATE_COLOR
const LINK_COLOR:=Color("315840")
const MUTED:=Color("5d4a33")

static func open(app,place:String="",view_mode:String=Index.VIEW_YEAR,return_to:Callable=Callable()) -> void:
	var body:VBoxContainer=app._open_modal("地方記憶・年代與地點",false,true)
	app.modal.theme=Pixel.make(app.hud.theme)
	app.modal.add_theme_stylebox_override("panel",Pixel.frame_style())
	app.modal.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
	app.modal.set_meta("life_modal_layout","history_memory")
	app.modal.set_meta("history_index_body",body)
	app.modal.set_meta("history_index_place",place if Index.PLACES.has(place) else "")
	app.modal.set_meta("history_index_view",view_mode if view_mode==Index.VIEW_PLACE else Index.VIEW_YEAR)
	if return_to.is_valid():app.modal.set_meta("history_index_return",return_to)
	build(app)
	if is_instance_valid(app.modal_feedback):app.modal_feedback.text="Esc 回到島上・記憶可隨時再看"
	app._layout_preview.call_deferred()

static func is_open(app) -> bool:
	return is_instance_valid(app.modal) and app.modal.has_meta("history_index_body")

static func _text(app,parent:Node,line:String,extent:int,color:=Color(0,0,0,0)) -> Label:
	var label:Label=app.label(line,extent)
	label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	if color.a>0:label.add_theme_color_override("font_color",color)
	parent.add_child(label)
	return label

## 切換檢視／地點後重畫；重畫延後到按鈕訊號結束，並把焦點交還給同名按鈕。
static func switch_to(app,place:String,view_mode:String,focus_name:String) -> void:
	if not is_open(app):return
	app.modal.set_meta("history_index_place",place)
	app.modal.set_meta("history_index_view",view_mode)
	build(app)
	var target:=app.modal.find_child(focus_name,true,false) as Control
	if target!=null and target.is_visible_in_tree():target.grab_focus()
	app._layout_preview.call_deferred()

static func build(app) -> void:
	if not is_open(app):return
	var body:VBoxContainer=app.modal.get_meta("history_index_body")
	for child in body.get_children():
		body.remove_child(child)
		child.queue_free()
	body.add_theme_constant_override("separation",8)
	var place:String=app.modal.get_meta("history_index_place","")
	var view_mode:String=app.modal.get_meta("history_index_view",Index.VIEW_YEAR)
	var result:=Index.view(app.session.snapshot,view_mode,place,str(app.session.own_id))
	var back:Callable=app.modal.get_meta("history_index_return",Callable())
	# 檢視：依年代／依地點。
	var views:=HFlowContainer.new()
	views.name="HistoryIndexViews"
	views.add_theme_constant_override("h_separation",8)
	views.add_theme_constant_override("v_separation",6)
	body.add_child(views)
	if back.is_valid():
		var back_button:Button=app.button("返回",back)
		back_button.name="HistoryIndexBack"
		views.add_child(back_button)
	var view_group:=ButtonGroup.new()
	for option:Array in [["HistoryIndexByYear","依年代",Index.VIEW_YEAR],["HistoryIndexByPlace","依地點",Index.VIEW_PLACE]]:
		var pick:Button=app.button(option[1],func():switch_to.call_deferred(app,place,option[2],option[0]))
		pick.name=option[0]
		pick.toggle_mode=true
		pick.button_group=view_group
		pick.set_pressed_no_signal(view_mode==option[2])
		views.add_child(pick)
	# 地點篩選：全部＋固定地點順序。
	var places:=HFlowContainer.new()
	places.name="HistoryIndexPlaces"
	places.add_theme_constant_override("h_separation",8)
	places.add_theme_constant_override("v_separation",6)
	body.add_child(places)
	var place_group:=ButtonGroup.new()
	var choices:Array=[["HistoryIndexPlaceAll","全部地點",""]]
	for pid:String in Index.PLACE_ORDER:
		var chip_label:="海口" if pid=="haikou" else Index.place_name(pid)
		choices.append(["HistoryIndexPlace_"+pid,chip_label,pid])
	for option:Array in choices:
		var pick:Button=app.button(option[1],func():switch_to.call_deferred(app,option[2],view_mode,option[0]))
		pick.name=option[0]
		pick.add_theme_font_size_override("font_size",roundi(14.0*app.font_scale_factor()))
		pick.tooltip_text=Index.place_name(option[2]) if option[2]!="" else str(option[1])
		pick.toggle_mode=true
		pick.button_group=place_group
		pick.set_pressed_no_signal(place==option[2])
		places.add_child(pick)
	var summary:=HBoxContainer.new()
	summary.add_theme_constant_override("separation",16)
	body.add_child(summary)
	var note:=_text(app,summary,"有史料的事件才標年代。",14,MUTED)
	note.name="HistoryIndexNote"
	note.tooltip_text=Index.YEAR_NOTE
	note.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var count:=_text(app,summary,"已收錄 %d／%d 段"%[result.opened,result.total],15)
	count.name="HistoryIndexCount"
	count.autowrap_mode=TextServer.AUTOWRAP_OFF
	for section:Dictionary in result.sections:
		var heading:=_text(app,body,str(section.title),18,DATE_COLOR if section.id=="dated" else Color(0,0,0,0))
		heading.name="HistoryIndexSection_"+str(section.id)
		for row:Dictionary in section.rows:
			if row.locked:add_locked_row(app,body,row)
			else:add_open_row(app,body,row)
		if section.rows.is_empty():_text(app,body,"這裡還沒有收錄的記憶。",15,MUTED)

static func add_locked_row(app,body:VBoxContainer,row:Dictionary) -> void:
	var card:=PanelContainer.new()
	card.add_theme_stylebox_override("panel",Pixel.paper_style())
	card.name="HistoryIndexLocked_%s"%str(row.gate)
	body.add_child(card)
	var lines:=VBoxContainer.new()
	lines.add_theme_constant_override("separation",2)
	card.add_child(lines)
	# 只有地點與找法；沒有事件標題、文字或年代。
	_text(app,lines,"○ %s・還沒收錄"%str(row.place_name),17)
	_text(app,lines,str(row.hint),15,MUTED)

static func add_open_row(app,body:VBoxContainer,row:Dictionary) -> void:
	var card:=PanelContainer.new()
	card.add_theme_stylebox_override("panel",Pixel.paper_style())
	card.name="HistoryIndexRow_%s"%str(row.id)
	body.add_child(card)
	var lines:=VBoxContainer.new()
	lines.add_theme_constant_override("separation",3)
	card.add_child(lines)
	var head:=HBoxContainer.new()
	head.add_theme_constant_override("separation",10)
	lines.add_child(head)
	if not str(row.year_text).is_empty():
		var year:Label=app.label(str(row.year_text),24)
		year.name="HistoryIndexYear_%s"%str(row.id)
		year.custom_minimum_size.x=104
		year.size_flags_horizontal=Control.SIZE_FILL
		year.autowrap_mode=TextServer.AUTOWRAP_OFF
		year.add_theme_color_override("font_color",DATE_COLOR)
		head.add_child(year)
	var caption:=str(row.place_name)
	if not str(row.title).is_empty():caption+="・"+str(row.title)
	_text(app,head,caption,17)
	_text(app,lines,str(row.text),16)
	# 出處／原創標示放在文字正下方，不用顏色單獨表達。
	_text(app,lines,"出處與標示：%s"%str(row.label),14,MUTED).name="HistoryIndexLabel_%s"%str(row.id)
	var actions:=HFlowContainer.new()
	actions.add_theme_constant_override("h_separation",14)
	lines.add_child(actions)
	var open_button:Button=app.button("打開原頁",open_original.bind(app,row))
	open_button.name="HistoryIndexOpen_%s"%str(row.id)
	open_button.size_flags_horizontal=Control.SIZE_SHRINK_BEGIN
	actions.add_child(open_button)
	if not str(row.source_url).is_empty():
		var link:=LinkButton.new()
		link.text=str(row.source_name)
		link.uri=str(row.source_url)
		link.add_theme_color_override("font_color",LINK_COLOR)
		link.name="HistoryIndexSource_%s"%str(row.id)
		actions.add_child(link)

## 開原頁；「回到地方記憶」類按鈕經由 history_ui 的 from_journal 參數回到這個索引（同檢視、同地點）。
## 北門手帳頁的返回按鈕也用同一個回呼。
static func open_original(app,row:Dictionary) -> void:
	if not is_open(app):return
	var place:String=app.modal.get_meta("history_index_place","")
	var view_mode:String=app.modal.get_meta("history_index_view",Index.VIEW_YEAR)
	var return_to:Callable=app.modal.get_meta("history_index_return",Callable())
	var scroll:=app.modal.find_child("ModalScroll",true,false) as ScrollContainer
	var scroll_y:=scroll.scroll_vertical if scroll!=null else 0
	var here:=func():
		open(app,place,view_mode,return_to)
		var reopened:=app.modal.find_child("ModalScroll",true,false) as ScrollContainer
		if reopened!=null:reopened.set_deferred("scroll_vertical",scroll_y)
	if row.via=="tea_memory":
		load(Index.TEA_MEMORY_UI_PATH).open(app,str(row.id),here)
		return
	if row.via=="donggang":
		if not ResourceLoader.exists(Index.DONGGANG_HISTORY_UI_PATH):return
		load(Index.DONGGANG_HISTORY_UI_PATH).open(app,str(row.id),here)
		return
	if row.via=="haikou":
		if not ResourceLoader.exists(Index.HAIKOU_STORY_PATH):return
		load(Index.HAIKOU_STORY_PATH).open(app,here,"返回地方記憶")
		return
	if row.via=="salt":
		if not ResourceLoader.exists(Index.SALT_UI_PATH):return
		load(Index.SALT_UI_PATH).open(app,"journal",Vector2i.ZERO,here)
		return
	if not ResourceLoader.exists(HISTORY_UI_PATH):return
	load(HISTORY_UI_PATH).open(app,str(row.mode),Vector2i(-1,-1),here,true)
