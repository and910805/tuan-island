extends RefCounted
## 口袋節慶曆（第 19 章）：把四季節慶與地方活動收在同一本小曆書裡。
##
## 版面（由上而下）：今天的日期 → 五個分頁（春夏秋冬＋地方活動，當季帶 ◆）→
## 十四格日期條（當季分頁才標今天；所選活動的日期以深色標出）→ 左側活動列、右側一張詳情卡。
## 資料全部來自 festival_calendar.gd 的 entries(snapshot, actor)；本檔只負責畫面。
## 結構只建一次；refresh_open() 只在資料（含日期）真的變了才重畫列表與詳情，
## 分頁與所選活動存在 modal 的 meta，重畫前後不變，焦點也回到同一個按鈕。
## 未解鎖的活動維持可讀（顏色變淡、詳情照常顯示）但沒有任何動作按鈕。
## 兩個動作都交給 app 的回呼：_calendar_open_route(id, region)、_calendar_open_detail(id)。
const Model=preload("res://scripts/festival_calendar.gd")
const Shell=preload("res://scripts/life_ui_shell.gd")
const Items=preload("res://scripts/inventory_item_art.gd")
const Pixel=preload("res://scripts/inventory_pixel_theme.gd")
const Weather=preload("res://scripts/weather.gd")
const World=preload("res://scripts/world.gd")

const LAYOUT:="festival_calendar"
const LINK:="FestivalCalendarLink"
const TITLE:="口袋節慶曆"
const LINK_CAPTION:="節慶曆"
const LOCAL_TAB:=4
const SEASON_TABS:=["春季","夏季","秋季","冬季","地方活動"]
const INK:=Color("3d422d")
const MUTED:=Color("7a6f58")
const WARN:=Color("9c4b32")
const GOOD:=Color("3e664b")
const GO_ROUTE:="去會場"
const GO_DETAIL:="查看玩法"
const GO_LETTER:="讀請帖"
const PROGRAMME_TITLE:="節目表"
const EMPTY_TEXT:="這一頁還沒有記載。"
const LOCAL_HINT:="不跟著季節走的地方活動，照各處的告示為準。"
const STRIP_LEGEND:="◆ 今天　深色為所選活動　圖示可點選"
const PHASE_TEXT:={"upcoming":"將至","invite":"邀請中","open":"進行中","closed":"已散場","replay":"可重溫","available":"可查看","locked":"未解鎖"}
const LIVE_PHASES:=["invite","open"]
const SEASON_ART:=["sapling","watermelon","wheat","soup"]
const EVENT_ART:={
	"huazhai":"huazhai_keepsake_lantern","dragon_boat":"dragon_boat_model","moon_supper":"pomelo_platter",
	"winter_solstice":"solstice_pattern_bowl","flower_parade":"flower_cart_mini","salt_mirror":"salt_mirror_tray",
	"mine_lantern":"rail_desk_lamp","tea_exhibit":"two_tone_tea_cup","jibei":"weir_scene_tray",
	"wangan_chime_fair":"cracked_dock_bell",
	"wangan_harvest_show":"pumpkin",
	"dadaocheng_new_year":"strawberry_jam",
	"dongshi_oyster_day":"dongshi_shell_pendant",
	"beimen_tasting":"beimen_tasting_pack",
	"xinshe_flower_market":"garden_cookie",
	"pingxi_wish_night":"pingxi_wish_lamp",
	"nanliao_kite_day":"nanliao_kite_charm",
	"nanliao_tide_fair":"nanliao_fish_lantern",
	"wangan_seed_fair":"bluebell_seed",
	"meinong_radish_day":"meinong_dried_radish",
	"wangan_lighthouse":"paper_tea_lamp",
	"wangan_star_night":"wangan_star_chart",
	"xinpu_persimmon_day":"xinpu_persimmon_basket",
	"yuanli_weaving_day":"yuanli_rush_coaster",
	"haikou_wind_night":"wangan_shell_chime",
	"magong_fireworks":"magong_harbor_lamp",
	"lukang_egg_day":"egg",
	"wangan_repair_day":"wood",
	"wangan_drift_post":"wangan_harbor_stamp",
	"donggang_shipwright":"donggang_model_boat",
	"lanyang_canal_day":"lanyang_sluice_model",
	"qigu_bird_day":"qigu_bird_plaque",
	"xingang_tile_day":"xingang_ceramic_plaque",
	"pinglin_winter_tea":"pinglin_tea_mat",
	"wangan_late_stalls":"wangan_harbor_stamp",
	"chishang_rice_feast":"chishang_rice_basket",
	"sanyi_wood_grain_day":"sanyi_window_plaque",
	Model.Day.KEY:Model.Day.REWARD,
}
const STRIP_DAYS:=14

static func is_open(app) -> bool:
	return is_instance_valid(app.modal) and app.modal.has_meta("fc_body") and is_instance_valid(app.modal.get_meta("fc_body"))

# ------------------------------------------------------------------- model --

static func _entries(app) -> Array:
	var rows:Variant=Model.entries(app.session.snapshot,str(app.session.own_id))
	return rows if rows is Array else []

static func _today(app) -> Dictionary:
	var day:=Weather.day_index(app.session.snapshot.get("time",0.0))
	var season:=Weather.SEASONS.find(Weather.season_on_day(day))
	return {"season":maxi(season,0),"day":int(fposmod(day,float(Weather.DAYS_PER_SEASON)))+1,"year":floori(day/(Weather.DAYS_PER_SEASON*4.0))+1}

static func _tab_of(entry:Dictionary) -> int:
	var season:=int(entry.get("season",-1))
	return season if season>=0 and season<4 else LOCAL_TAB

static func _has_detail(app,id:String) -> bool:
	return app.has_method("_calendar_has_detail") and bool(app._calendar_has_detail(id))

static func _signature(app,entries:Array) -> int:
	var id:=str(app.modal.get_meta("fc_sel",""))
	return hash([entries,_has_detail(app,id) if not id.is_empty() else false,_today(app),_letter(app,id).get("key","")])

## 所選活動目前可讀的請帖（沒有回 {}）。
static func _letter(app,id:String) -> Dictionary:
	if id.is_empty() or app.session==null:return {}
	return Model.letter(app.session.snapshot,id,str(app.session.own_id))

## First/last as day-of-season (1..14); absolute year days are folded into the season.
static func _range_of(entry:Dictionary) -> Vector2i:
	var season:=int(entry.get("season",-1))
	if season<0 or season>3:return Vector2i.ZERO
	var first:=int(entry.get("first",0))
	var last:=int(entry.get("last",first))
	if last>STRIP_DAYS:
		first-=season*STRIP_DAYS
		last-=season*STRIP_DAYS
	if first<1 or last<first or last>STRIP_DAYS:return Vector2i.ZERO
	return Vector2i(first,last)

static func _window_text(entry:Dictionary) -> String:
	var window:=str(entry.get("window",""))
	if not window.is_empty():return window
	var span:=_range_of(entry)
	if span==Vector2i.ZERO:return ""
	return "第 %d 日"%span.x if span.x==span.y else "第 %d–%d 日"%[span.x,span.y]

static func _art(entry:Dictionary) -> Texture2D:
	var id:=str(entry.get("id",""))
	var item:=str(entry.get("annual",{}).get("reward",EVENT_ART.get(id,"")))
	var art:=Items.icon(item)
	if art!=null:return art
	var tab:=_tab_of(entry)
	if tab==LOCAL_TAB:return Shell.icon("bell")
	return Items.icon(SEASON_ART[tab]) if Items.icon(SEASON_ART[tab])!=null else Shell.icon("calendar")

# ------------------------------------------------------------------ public --

static func open(app,initial_id:String="") -> void:
	var body:VBoxContainer=app._open_modal(TITLE,false,true)
	app.modal.set_meta("life_modal_layout",LAYOUT)
	app.modal.set_meta("fc_body",body)
	body.add_theme_constant_override("separation",6)
	var entries:=_entries(app)
	var tab:int=_today(app).season
	var selected:=""
	if not initial_id.is_empty():
		for entry:Dictionary in entries:
			if str(entry.get("id",""))==initial_id:
				tab=_tab_of(entry)
				selected=initial_id
	app.modal.set_meta("fc_tab",tab)
	app.modal.set_meta("fc_sel",selected)
	var scroll:=app.modal.find_child("ModalScroll",true,false) as ScrollContainer
	if scroll!=null:body.minimum_size_changed.connect(app._layout_preview.call_deferred)
	_build(app,body)
	_render(app,entries)
	if is_instance_valid(app.modal_feedback):
		app.modal_feedback.text="十字鍵選擇 · A 確認 · B 回到島上" if bool(app.get("controller_navigation")) else "Esc 回到島上"
	app._layout_preview.call_deferred()
	_focus_start.call_deferred(app)

## Bottom-of-board entry: one named button, created once and updated in place.
static func add_board_link(app,column:VBoxContainer) -> void:
	if is_instance_valid(app.modal):app.modal.set_meta("fc_link_column",column)
	_update_link(app,column)

static func refresh_open(app) -> void:
	if is_instance_valid(app.modal) and app.modal.has_meta("fc_link_column"):
		var column:Variant=app.modal.get_meta("fc_link_column")
		if is_instance_valid(column):_update_link(app,column)
	if not is_open(app):return
	var entries:=_entries(app)
	var sig:=_signature(app,entries)
	if sig==int(app.modal.get_meta("fc_sig",0)):return
	_render(app,entries)

static func layout(app,bounds:Vector2) -> void:
	var modal:Control=app.modal
	var width:=minf(872,bounds.x-48)
	var height:=minf(608,bounds.y-24)
	modal.size=Vector2(width,height)
	modal.position=Vector2(floorf((bounds.x-width)/2),maxf(6.0,floorf((bounds.y-height)/2)))

# ------------------------------------------------------------------- links --

static func _update_link(app,column:VBoxContainer) -> void:
	var live:=0
	for entry:Dictionary in _entries(app):
		if str(entry.get("phase","")) in LIVE_PHASES:live+=1
	var caption:=LINK_CAPTION+("・有節日消息" if live>0 else "")
	var button:=column.get_node_or_null(LINK) as Button
	if button==null:
		button=app.button(caption,func():open(app))
		button.name=LINK
		button.icon=Shell.icon("calendar")
		button.expand_icon=true
		button.add_theme_constant_override("icon_max_width",24)
		button.focus_mode=Control.FOCUS_ALL
		button.custom_minimum_size.y=34
		button.add_theme_font_size_override("font_size",14)
		button.size_flags_horizontal=Control.SIZE_SHRINK_BEGIN
		column.add_child(button)
	if button.text!=caption:button.text=caption

# ---------------------------------------------------------------- structure --

static func _paper(parent:Node,id:String) -> PanelContainer:
	var card:=PanelContainer.new()
	card.name=id
	var style:=Pixel.paper_style()
	style.set_content_margin(SIDE_TOP,6)
	style.set_content_margin(SIDE_BOTTOM,6)
	card.add_theme_stylebox_override("panel",style)
	card.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	parent.add_child(card)
	return card

static func _text(app,parent:Node,value:String,size:int,color:Color=INK,wrap:=true) -> Label:
	var label:Label=app.label(value,size)
	label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART if wrap else TextServer.AUTOWRAP_OFF
	label.add_theme_color_override("font_color",color)
	parent.add_child(label)
	return label

static func _node(app,id:String) -> Node:
	return (app.modal.get_meta("fc_body") as Node).find_child(id,true,false)

static func _build(app,body:VBoxContainer) -> void:
	var head:=_paper(body,"CalendarHead")
	var head_row:=HBoxContainer.new()
	head_row.add_theme_constant_override("separation",10)
	head.add_child(head_row)
	head_row.add_child(Shell.picture(Shell.icon("calendar"),28))
	var head_text:=VBoxContainer.new()
	head_text.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	head_text.add_theme_constant_override("separation",0)
	head_row.add_child(head_text)
	_text(app,head_text,"",17,INK,false).name="CalendarToday"
	var next:Button=app.button("",_pick_next.bind(app))
	next.name="CalendarNext"
	next.focus_mode=Control.FOCUS_ALL
	next.add_theme_font_size_override("font_size",14)
	next.add_theme_constant_override("icon_max_width",22)
	next.expand_icon=true
	head_row.add_child(next)
	var legend:=_text(app,head_row,STRIP_LEGEND,12,MUTED,false)
	legend.name="CalendarLegend"
	legend.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	# Season tabs.
	var tabs:=HBoxContainer.new()
	tabs.name="CalendarTabs"
	tabs.add_theme_constant_override("separation",4)
	body.add_child(tabs)
	var group:=ButtonGroup.new()
	for index in SEASON_TABS.size():
		var tab:Button=app.button(SEASON_TABS[index],_pick_tab.bind(app,index))
		tab.name="CalendarTab%d"%index
		tab.toggle_mode=true
		tab.button_group=group
		tab.focus_mode=Control.FOCUS_ALL
		tab.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		tab.custom_minimum_size.y=34
		tab.add_theme_font_size_override("font_size",15)
		tabs.add_child(tab)
	# Fourteen-day strip.
	var strip_card:=_paper(body,"CalendarStripCard")
	strip_card.tooltip_text=STRIP_LEGEND
	var strip_box:=VBoxContainer.new()
	strip_box.add_theme_constant_override("separation",2)
	strip_card.add_child(strip_box)
	var strip:=HBoxContainer.new()
	strip.name="CalendarStrip"
	strip.add_theme_constant_override("separation",2)
	strip_box.add_child(strip)
	for day in range(1,STRIP_DAYS+1):
		var cell:Button=app.button("",_pick_day.bind(app,day))
		cell.name="CalendarDay%d"%day
		cell.focus_mode=Control.FOCUS_ALL
		cell.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		cell.custom_minimum_size=Vector2(20,26)
		cell.clip_contents=true
		var inner:=HBoxContainer.new()
		inner.name="Inner"
		inner.set_anchors_preset(Control.PRESET_FULL_RECT)
		inner.alignment=BoxContainer.ALIGNMENT_CENTER
		inner.mouse_filter=Control.MOUSE_FILTER_IGNORE
		inner.add_theme_constant_override("separation",1)
		cell.add_child(inner)
		var number:Label=app.label(str(day),12)
		number.name="Number"
		number.autowrap_mode=TextServer.AUTOWRAP_OFF
		number.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
		number.mouse_filter=Control.MOUSE_FILTER_IGNORE
		number.add_theme_color_override("font_color",INK)
		inner.add_child(number)
		var icon:=TextureRect.new()
		icon.name="Icon"
		icon.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.custom_minimum_size=Vector2(20,20)
		icon.size_flags_vertical=Control.SIZE_SHRINK_CENTER
		icon.mouse_filter=Control.MOUSE_FILTER_IGNORE
		icon.visible=false
		inner.add_child(icon)
		var count:Label=app.label("",10)
		count.name="Count"
		count.autowrap_mode=TextServer.AUTOWRAP_OFF
		count.mouse_filter=Control.MOUSE_FILTER_IGNORE
		count.add_theme_color_override("font_color",WARN)
		count.visible=false
		inner.add_child(count)
		strip.add_child(cell)
	# Rows on the left, one focused detail on the right.
	var split:=HBoxContainer.new()
	split.name="CalendarSplit"
	split.add_theme_constant_override("separation",8)
	body.add_child(split)
	var list_scroll:=ScrollContainer.new()
	list_scroll.name="CalendarListScroll"
	list_scroll.follow_focus=true
	list_scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	list_scroll.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	list_scroll.size_flags_stretch_ratio=0.75
	split.add_child(list_scroll)
	var rows:=VBoxContainer.new()
	rows.name="CalendarRows"
	rows.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	rows.add_theme_constant_override("separation",4)
	list_scroll.add_child(rows)
	var detail:=_paper(split,"CalendarDetail")
	detail.size_flags_stretch_ratio=1.0
	detail.size_flags_vertical=Control.SIZE_SHRINK_BEGIN
	detail.custom_minimum_size.x=250
	var detail_box:=VBoxContainer.new()
	detail_box.name="CalendarDetailBox"
	detail_box.add_theme_constant_override("separation",4)
	detail.add_child(detail_box)

# ------------------------------------------------------------------ render --

static func _clear(parent:Node) -> void:
	for child in parent.get_children():
		parent.remove_child(child)
		child.queue_free()

static func _focus_name(app) -> String:
	var holder:Control=app.get_viewport().gui_get_focus_owner()
	if holder!=null and app.modal.is_ancestor_of(holder):return str(holder.name)
	return ""

static func _pick_tab(app,index:int) -> void:
	if not is_open(app) or int(app.modal.get_meta("fc_tab"))==index:return
	app.modal.remove_meta("fc_next")
	app.modal.set_meta("fc_tab",index)
	_render(app,_entries(app))

static func _pick_row(app,id:String) -> void:
	if not is_open(app):return
	app.modal.remove_meta("fc_next")
	app.modal.set_meta("fc_sel",id)
	_render(app,_entries(app))

static func _pick_next(app) -> void:
	if not is_open(app):return
	var entry:=Model.next_festival(app.session.snapshot)
	if entry.is_empty():return
	app.modal.set_meta("fc_tab",_tab_of(entry))
	app.modal.set_meta("fc_sel",str(entry.id))
	app.modal.set_meta("fc_next",str(entry.id))
	_render(app,_entries(app))
	_focus_start.call_deferred(app)

static func _render(app,entries:Array) -> void:
	var modal:Control=app.modal
	var focus_name:=_focus_name(app)
	var today:=_today(app)
	var tab:=int(modal.get_meta("fc_tab"))
	(_node(app,"CalendarToday") as Label).text="第 %d 年・%s %d 日"%[int(today.year),SEASON_TABS[int(today.season)],int(today.day)]
	var next:=_node(app,"CalendarNext") as Button
	var upcoming:=Model.next_festival(app.session.snapshot)
	next.visible=not upcoming.is_empty()
	if next.visible:
		var date:=str(upcoming.date_label)
		if int(upcoming.year)!=int(today.year):
			date="第 %d 年 %s"%[upcoming.year,date]
		next.text="接著去過節　%s・%s"%[date,upcoming.title]
		next.icon=_art(upcoming)
		next.tooltip_text="%s\n還有 %d 天"%[upcoming.place,upcoming.days_until]
	for index in SEASON_TABS.size():
		var button:=_node(app,"CalendarTab%d"%index) as Button
		var caption:String=("◆ " if index==int(today.season) else "")+SEASON_TABS[index]
		if button.text!=caption:button.text=caption
		button.set_pressed_no_signal(index==tab)
	var shown:Array=[]
	for entry:Dictionary in entries:
		if _tab_of(entry)!=tab:continue
		if not upcoming.is_empty() and int(upcoming.year)>int(today.year) and entry.id==upcoming.id and entry.id==modal.get_meta("fc_next",""):
			var preview:=upcoming.duplicate()
			preview.phase="upcoming"
			shown.append(preview)
		else:
			shown.append(entry)
	if tab!=LOCAL_TAB:
		shown.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			var first_a := int(a.first) if int(a.first) > 0 else 99
			var first_b := int(b.first) if int(b.first) > 0 else 99
			return first_a < first_b)
	var selected:=str(modal.get_meta("fc_sel",""))
	var chosen:Dictionary={}
	for entry:Dictionary in shown:
		if str(entry.get("id",""))==selected:chosen=entry
	if chosen.is_empty() and not shown.is_empty():
		chosen=_default_pick(shown,today,tab)
		modal.set_meta("fc_sel",str(chosen.get("id","")))
	modal.set_meta("fc_sig",_signature(app,entries))
	_render_strip(app,tab,today,chosen,shown)
	_render_rows(app,shown,chosen)
	_render_detail(app,chosen,tab)
	_link_focus(app,tab,today,chosen)
	if not focus_name.is_empty():
		var again:=_node(app,focus_name) as Control
		if again!=null and again.is_visible_in_tree() and not ((again is BaseButton) and (again as BaseButton).disabled):again.grab_focus()

static func _cell_style(kind:String) -> StyleBoxTexture:
	var style:=Pixel.texture_style(kind,3,0)
	for side in [SIDE_LEFT,SIDE_RIGHT]:style.set_content_margin(side,1)
	for side in [SIDE_TOP,SIDE_BOTTOM]:style.set_content_margin(side,2)
	return style

## Lower rank = shown first. Available (open/invite) beats upcoming beats locked.
static func _rank(phase:String) -> int:
	match phase:
		"open":return 0
		"invite":return 1
		"available":return 2
		"replay":return 3
		"upcoming":return 4
		"closed":return 5
	return 6

## Default choice for a tab: open/invite first, else the nearest upcoming one (this season), else the first row.
static func _default_pick(shown:Array,today:Dictionary,tab:int) -> Dictionary:
	var best:Dictionary={}
	var best_key:=Vector2i(999,999)
	for entry:Dictionary in shown:
		var span:=_range_of(entry)
		var gap:=0
		if span!=Vector2i.ZERO:
			gap=span.x-int(today.day) if tab==int(today.season) else span.x
			if tab==int(today.season) and span.y<int(today.day):gap=100+int(today.day)-span.y
		var key:=Vector2i(_rank(str(entry.get("phase","locked"))),gap)
		if best.is_empty() or key.x<best_key.x or (key.x==best_key.x and key.y<best_key.y):
			best=entry
			best_key=key
	return best

## Events on the selected date, with an explicit order for cycling on equal phases.
static func _day_events(shown:Array,day:int) -> Array:
	var found:Array=[]
	for entry:Dictionary in shown:
		var span:=_range_of(entry)
		if span!=Vector2i.ZERO and day>=span.x and day<=span.y:found.append(entry)
	found.sort_custom(func(a:Dictionary,b:Dictionary) -> bool:
		var rank_a:=_rank(str(a.get("phase","locked")))
		var rank_b:=_rank(str(b.get("phase","locked")))
		return String(a.id)<String(b.id) if rank_a==rank_b else rank_a<rank_b)
	return found

static func _day_tooltip(day:int,events:Array) -> String:
	if events.is_empty():return "第 %d 日"%day
	var lines:=PackedStringArray(["第 %d 日"%day])
	for entry:Dictionary in events:
		lines.append("・%s（%s）"%[str(entry.get("title","")),str(PHASE_TEXT.get(str(entry.get("phase","locked")),""))])
	if events.size()>1:lines.append("共 %d 項，再按一次切換下一項"%events.size())
	return "\n".join(lines)

static func _pick_day(app,day:int) -> void:
	if not is_open(app):return
	var tab:=int(app.modal.get_meta("fc_tab"))
	if tab==LOCAL_TAB:return
	var entries:=_entries(app)
	var shown:Array=[]
	for entry:Dictionary in entries:
		if _tab_of(entry)==tab:shown.append(entry)
	var events:=_day_events(shown,day)
	if events.is_empty():return
	var selected:=_next_day_event(events,str(app.modal.get_meta("fc_sel","")))
	app.modal.remove_meta("fc_next")
	app.modal.set_meta("fc_sel",selected)
	_render(app,entries)

static func _next_day_event(events:Array,selected:String) -> String:
	for index in events.size():
		if str(events[index].get("id",""))==selected:
			return str(events[(index+1)%events.size()].get("id",""))
	return str(events[0].get("id",""))

static func _render_strip(app,tab:int,today:Dictionary,chosen:Dictionary,shown:Array) -> void:
	var card:=_node(app,"CalendarStripCard") as Control
	card.visible=tab!=LOCAL_TAB
	(_node(app,"CalendarLegend") as Label).visible=tab!=LOCAL_TAB and not (_node(app,"CalendarNext") as Button).visible
	var span:=Vector2i.ZERO if chosen.is_empty() else _range_of(chosen)
	for day in range(1,STRIP_DAYS+1):
		var cell:=_node(app,"CalendarDay%d"%day) as Button
		var is_today:bool=tab==int(today.season) and day==int(today.day)
		var in_range:bool=span!=Vector2i.ZERO and day>=span.x and day<=span.y
		var kind:="selected" if in_range else ("hover" if is_today else "normal")
		for state in ["normal","pressed","hover_pressed","disabled"]:cell.add_theme_stylebox_override(state,_cell_style(kind))
		cell.add_theme_stylebox_override("hover",_cell_style("hover"))
		cell.add_theme_stylebox_override("focus",_cell_style("focus"))
		var number:=cell.get_node("Inner/Number") as Label
		number.text="◆%d"%day if is_today else str(day)
		number.add_theme_color_override("font_color",Color("fff3cf") if in_range else (GOOD if is_today else INK))
		var events:=_day_events(shown,day) if tab!=LOCAL_TAB else []
		var icon:=cell.get_node("Inner/Icon") as TextureRect
		var count:=cell.get_node("Inner/Count") as Label
		icon.visible=not events.is_empty()
		count.visible=events.size()>1
		count.text="+%d"%(events.size()-1) if events.size()>1 else ""
		if not events.is_empty():
			var top:Dictionary=events[0]
			var phase:=str(top.get("phase","locked"))
			icon.texture=_art(top)
			# Available: full colour. Upcoming: soft warm tint. Locked: grey and faint.
			icon.modulate=Color(0.55,0.55,0.55,0.45) if phase=="locked" else (Color(1,0.93,0.75,0.78) if phase=="upcoming" else Color.WHITE)
		cell.tooltip_text=_day_tooltip(day,events)

static func _render_rows(app,shown:Array,chosen:Dictionary) -> void:
	var rows:=_node(app,"CalendarRows") as VBoxContainer
	var list_scroll:=_node(app,"CalendarListScroll") as ScrollContainer
	_clear(rows)
	var row_height:=40 if int(app.modal.get_meta("fc_tab"))==LOCAL_TAB else (39 if shown.size()>5 else 48)
	list_scroll.custom_minimum_size.y=row_height
	if shown.is_empty():
		_text(app,rows,EMPTY_TEXT if int(app.modal.get_meta("fc_tab"))!=LOCAL_TAB else LOCAL_HINT,15,MUTED).name="CalendarEmpty"
		return
	var group:=ButtonGroup.new()
	for entry:Dictionary in shown:
		var id:=str(entry.get("id",""))
		var phase:=str(entry.get("phase","locked"))
		var row:=HBoxContainer.new()
		row.add_theme_constant_override("separation",6)
		rows.add_child(row)
		var caption:=str(entry.get("title",""))
		var span:=_range_of(entry)
		if span!=Vector2i.ZERO and shown.size()<=3:
			var season:String=SEASON_TABS[_tab_of(entry)].left(1)
			var days:=str(span.x) if span.x==span.y else "%d–%d"%[span.x,span.y]
			caption+="\n%s %s 日"%[season,days]
		var pick:Button=app.button(caption,_pick_row.bind(app,id))
		pick.name="CalendarRow_"+id
		pick.toggle_mode=true
		pick.button_group=group
		pick.set_pressed_no_signal(not chosen.is_empty() and id==str(chosen.get("id","")))
		pick.icon=_art(entry)
		pick.expand_icon=true
		pick.add_theme_constant_override("icon_max_width",32)
		pick.alignment=HORIZONTAL_ALIGNMENT_LEFT
		pick.clip_text=true
		pick.focus_mode=Control.FOCUS_ALL
		pick.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		pick.custom_minimum_size.y=row_height
		pick.add_theme_font_size_override("font_size",15)
		if phase=="locked":
			pick.modulate=Color(1,1,1,0.84)
			var lock_note:=str(entry.get("note",""))
			pick.tooltip_text="未解鎖：%s"%(lock_note if not lock_note.is_empty() else "達成條件後開放")
		row.add_child(pick)
		var chip:=_text(app,row,str(PHASE_TEXT.get(phase,"")),14,_phase_color(phase),false)
		chip.name="CalendarChip_"+id
		chip.size_flags_horizontal=Control.SIZE_SHRINK_END
		chip.custom_minimum_size.x=58
		chip.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
		chip.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	list_scroll.custom_minimum_size.y=minf(rows.get_combined_minimum_size().y,294.0)

static func _phase_color(phase:String) -> Color:
	match phase:
		"invite","open":return GOOD
		"locked":return WARN
	return MUTED

static func _render_detail(app,chosen:Dictionary,tab:int) -> void:
	var box:=_node(app,"CalendarDetailBox") as VBoxContainer
	_clear(box)
	if chosen.is_empty():
		_text(app,box,LOCAL_HINT if tab==LOCAL_TAB else EMPTY_TEXT,15,MUTED)
		return
	var id:=str(chosen.get("id",""))
	var phase:=str(chosen.get("phase","locked"))
	var title_row:=HBoxContainer.new()
	title_row.add_theme_constant_override("separation",8)
	box.add_child(title_row)
	title_row.add_child(Shell.picture(_art(chosen),40))
	var title:=_text(app,title_row,str(chosen.get("title","")),19)
	title.name="CalendarDetailTitle"
	title.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	var window:=_window_text(chosen) if tab!=LOCAL_TAB else ("達成條件後開放" if phase=="locked" else "隨時可參加")
	var phase_text:="第 %d 年預告"%int(chosen.year) if chosen.has("year") else str(PHASE_TEXT.get(phase,""))
	var status:=_text(app,box,"%s　%s"%[phase_text,window],14,_phase_color(phase))
	status.name="CalendarDetailStatus"
	var place:=str(chosen.get("place",""))
	if place.is_empty():place=Shell.region_display_name(str(chosen.get("region","")))
	if not place.is_empty():_text(app,box,place,15,MUTED).name="CalendarDetailPlace"
	var region:=str(chosen.get("region",""))
	var can_route:bool=phase!="locked" and not region.is_empty() and app.has_method("_calendar_open_route")
	var can_guide:bool=phase!="locked" and _has_detail(app,id) and app.has_method("_calendar_open_detail")
	var can_letter:bool=not chosen.has("year") and not _letter(app,id).is_empty() and app.has_method("_festival_letter_open")
	_detail_actions(app,box,id,region,can_route,can_guide,can_letter)
	var annual:Dictionary=chosen.get("annual",{})
	if id==Model.Sanyi.KEY or id==Model.Day.KEY:
		annual={} # The programme already names the teacher/protagonist and this year's pattern/wish.
	var note:=str(chosen.get("note",""))
	var programme:Array[Dictionary]=[]
	if phase!="locked":
		programme=Model.programme(id,app.session.snapshot,int(chosen.get("year",0)))
	if not annual.is_empty() or not note.is_empty() or not programme.is_empty():
		var scroll:=ScrollContainer.new()
		scroll.name="CalendarDescription"
		scroll.custom_minimum_size.y=88
		if not programme.is_empty():
			var viewport_height:float=app.get_viewport_rect().size.y
			scroll.custom_minimum_size.y=120 if viewport_height>=760.0 or not annual.is_empty() else 88
			if viewport_height>=760.0 and not annual.is_empty():
				scroll.custom_minimum_size.y=160
		scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
		scroll.focus_mode=Control.FOCUS_ALL
		scroll.gui_input.connect(_description_input.bind(scroll))
		box.add_child(scroll)
		var inner:=VBoxContainer.new()
		inner.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		inner.add_theme_constant_override("separation",4)
		scroll.add_child(inner)
		if not annual.is_empty():
			_render_annual(app,inner,annual)
		if not programme.is_empty():
			var lines:=VBoxContainer.new()
			lines.name="CalendarProgramme"
			lines.add_theme_constant_override("separation",2)
			inner.add_child(lines)
			_text(app,lines,PROGRAMME_TITLE,14,MUTED,false)
			for segment:Dictionary in programme:
				_text(app,lines,"%s　%s"%[segment["when"],segment["what"]],14)
		if not note.is_empty():
			var description:=_text(app,inner,note,15,INK if phase!="locked" else WARN)
			description.name="CalendarDetailNote"
			description.size_flags_horizontal=Control.SIZE_EXPAND_FILL

static func _render_annual(app,parent:VBoxContainer,annual:Dictionary) -> void:
	var card:=_paper(parent,"CalendarAnnual")
	var stack:=VBoxContainer.new()
	stack.add_theme_constant_override("separation",2)
	card.add_child(stack)
	_text(app,stack,str(annual.title),16,GOOD).name="CalendarAnnualTitle"
	if annual.has("fish"):
		var fish:=str(annual.fish)
		_annual_line(app,stack,[fish],"目標魚　%s"%World.NAMES[fish])
		return
	if not annual.has("bring"):
		# Annual cards without a bring list (e.g. teacher/protagonist cards): title and optional follow-up only.
		if annual.has("follow_up"):_text(app,stack,str(annual.follow_up),14)
		return
	var crops:Array=annual.bring
	var names:=PackedStringArray()
	for id:String in crops:
		names.append(str(World.NAMES[id]))
	_annual_line(app,stack,crops,"帶自己收成的%s任一份"%"、".join(names))
	var reward:=str(annual.reward)
	_annual_line(app,stack,[reward],"可換 %s ×%d"%[World.NAMES[reward],annual.quantity])

static func _annual_line(app,parent:VBoxContainer,items:Array,copy:String) -> void:
	var row:=HBoxContainer.new()
	row.add_theme_constant_override("separation",4)
	parent.add_child(row)
	for id:String in items:
		var art:=Items.icon(id)
		if art!=null:row.add_child(Shell.picture(art,22))
	var label:=_text(app,row,copy,14)
	label.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	label.vertical_alignment=VERTICAL_ALIGNMENT_CENTER

static func _detail_actions(app,box:VBoxContainer,id:String,region:String,can_route:bool,can_guide:bool,can_letter:bool) -> void:
	if not can_route and not can_guide and not can_letter:return
	var actions:=HFlowContainer.new()
	actions.add_theme_constant_override("h_separation",8)
	actions.add_theme_constant_override("v_separation",4)
	box.add_child(actions)
	if can_letter:
		var letter:Button=app.button(GO_LETTER,_read_letter.bind(app,id))
		letter.name="CalendarLetter"
		letter.icon=Shell.icon("letter")
		letter.expand_icon=true
		letter.add_theme_constant_override("icon_max_width",22)
		letter.focus_mode=Control.FOCUS_ALL
		letter.custom_minimum_size.y=36
		actions.add_child(letter)
	if can_route:
		var route:Button=app.button(GO_ROUTE,_go_route.bind(app,id,region))
		route.name="CalendarRoute"
		route.focus_mode=Control.FOCUS_ALL
		route.custom_minimum_size.y=36
		actions.add_child(route)
	if can_guide:
		var guide:Button=app.button(GO_DETAIL,_go_detail.bind(app,id))
		guide.name="CalendarGuide"
		guide.focus_mode=Control.FOCUS_ALL
		guide.custom_minimum_size.y=36
		actions.add_child(guide)

# ----------------------------------------------------------------- actions --

static func _origin(app,id:String,focus:String) -> Dictionary:
	return {"id":id,"tab":int(app.modal.get_meta("fc_tab",0)),"focus":focus,"forecast":str(app.modal.get_meta("fc_next",""))}

## Remember where a page opened from, so the controller's B can come back to the calendar.
static func _tag_origin(app,before:Control,origin:Dictionary) -> void:
	if is_instance_valid(app.modal) and app.modal!=before:app.modal.set_meta("fc_origin",origin)

static func _go_route(app,id:String,region:String) -> void:
	if not is_open(app):return
	var before:Control=app.modal
	var origin:=_origin(app,id,"CalendarRoute")
	app._calendar_open_route(id,region)
	# A route that left the calendar open (no page of its own) should still get out of the way.
	if is_instance_valid(before) and app.modal==before and before.has_meta("fc_body"):app._close_modal()
	else:_tag_origin(app,before,origin)

static func _read_letter(app,id:String) -> void:
	if not is_open(app):return
	var before:Control=app.modal
	var origin:=_origin(app,id,"CalendarLetter")
	app._festival_letter_open(id)
	_tag_origin(app,before,origin)

static func _go_detail(app,id:String) -> void:
	if not is_open(app):return
	var before:Control=app.modal
	var origin:=_origin(app,id,"CalendarGuide")
	app._calendar_open_detail(id)
	_tag_origin(app,before,origin)

## Controller B on a page opened from the calendar: reopen the calendar on the same tab/event/button.
static func controller_back(app) -> bool:
	if not is_instance_valid(app.modal):return false
	var modal:Control=app.modal
	if modal.has_meta("fc_body") or not modal.has_meta("fc_origin"):return false
	var raw:Variant=modal.get_meta("fc_origin")
	if not raw is Dictionary:return false
	var origin:Dictionary=raw
	var undo:Variant=app.get("undo_ui")
	if undo is Object and (undo as Object).has_method("confirming") and bool((undo as Object).call("confirming")):return false
	var id:=str(origin.get("id",""))
	open(app,id)
	if not is_open(app):return true
	var tab:=int(origin.get("tab",app.modal.get_meta("fc_tab")))
	var forecast:=str(origin.get("forecast",""))
	var changed_tab:=tab>=0 and tab<SEASON_TABS.size() and tab!=int(app.modal.get_meta("fc_tab"))
	if changed_tab:app.modal.set_meta("fc_tab",tab)
	if not forecast.is_empty():app.modal.set_meta("fc_next",forecast)
	if changed_tab or not forecast.is_empty():
		_render(app,_entries(app))
	app.modal.set_meta("fc_focus_hint",str(origin.get("focus","")))
	return true

static func _focus_start(app) -> void:
	if not is_open(app):return
	var hint:=str(app.modal.get_meta("fc_focus_hint",""))
	app.modal.remove_meta("fc_focus_hint")
	if not hint.is_empty():
		var wanted:=_node(app,hint) as Control
		if wanted!=null and wanted.is_visible_in_tree() and wanted.focus_mode!=Control.FOCUS_NONE:
			wanted.grab_focus()
			return
	var chosen:=_node(app,"CalendarRow_"+str(app.modal.get_meta("fc_sel",""))) as Control
	if chosen!=null:chosen.grab_focus()

# ------------------------------------------------------------ guided focus --

static func _nb(control:Control,left:Control,right:Control,up:Control,down:Control) -> void:
	control.focus_neighbor_left=control.get_path_to(left if left!=null else control)
	control.focus_neighbor_right=control.get_path_to(right if right!=null else control)
	control.focus_neighbor_top=control.get_path_to(up if up!=null else control)
	control.focus_neighbor_bottom=control.get_path_to(down if down!=null else control)

static func _link_focus(app,tab:int,today:Dictionary,chosen:Dictionary) -> void:
	var next:=_node(app,"CalendarNext") as Button
	var next_target:Control=next if next!=null and next.visible else null
	var tabs:Array[Control]=[]
	for index in SEASON_TABS.size():
		tabs.append(_node(app,"CalendarTab%d"%index) as Control)
	var selected_tab:Control=tabs[clampi(tab,0,tabs.size()-1)]
	var strip_on:bool=(_node(app,"CalendarStripCard") as Control).visible
	var days:Array[Control]=[]
	for day in range(1,STRIP_DAYS+1):
		days.append(_node(app,"CalendarDay%d"%day) as Control)
	var rows:Array[Control]=[]
	var selected_id:=str(chosen.get("id",""))
	var selected_row:Control=null
	for child in (_node(app,"CalendarRows") as Node).get_children():
		if child.get_child_count()==0:continue
		var pick:=child.get_child(0) as Control
		if pick==null or not str(pick.name).begins_with("CalendarRow_"):continue
		rows.append(pick)
		if str(pick.name)=="CalendarRow_"+selected_id:selected_row=pick
	if selected_row==null and not rows.is_empty():selected_row=rows[0]
	# Strip anchor: today on the current season, else the selected event's first day, else day 1.
	var anchor_day:=1
	if tab==int(today.season):
		anchor_day=int(today.day)
	elif not chosen.is_empty() and _range_of(chosen)!=Vector2i.ZERO:
		anchor_day=_range_of(chosen).x
	var anchor:Control=days[clampi(anchor_day,1,STRIP_DAYS)-1] if strip_on else null
	var actions:Array[Control]=[]
	for action_name in ["CalendarLetter","CalendarRoute","CalendarGuide"]:
		var action:=_node(app,action_name) as Control
		if action!=null and action.visible:actions.append(action)
	var description:=_node(app,"CalendarDescription") as Control
	# Next.
	if next!=null:_nb(next,null,null,null,selected_tab)
	# Tabs.
	for index in tabs.size():
		var down:Control=anchor if anchor!=null else selected_row
		_nb(tabs[index],tabs[(index+tabs.size()-1)%tabs.size()],tabs[(index+1)%tabs.size()],next_target,down)
	# Day cells.
	for index in days.size():
		var left:Control=days[maxi(index-1,0)]
		var right:Control=days[mini(index+1,days.size()-1)]
		_nb(days[index],left,right,selected_tab,selected_row)
	# Rows.
	for index in rows.size():
		var up:Control=rows[index-1] if index>0 else (anchor if anchor!=null else selected_tab)
		var down:Control=rows[index+1] if index<rows.size()-1 else null
		var right:Control=actions[0] if not actions.is_empty() else description
		_nb(rows[index],null,right,up,down)
		var row:Control=rows[index]
		var scroll:=_node(app,"CalendarListScroll") as ScrollContainer
		row.focus_entered.connect(func() -> void:
			if is_instance_valid(scroll) and is_instance_valid(row) and scroll.is_ancestor_of(row):scroll.ensure_control_visible(row))
	# Detail actions.
	for index in actions.size():
		var left:Control=actions[index-1] if index>0 else selected_row
		var right:Control=actions[index+1] if index<actions.size()-1 else null
		_nb(actions[index],left,right,selected_tab,description)
	# Description text.
	if description!=null:
		var back:Control=actions[0] if not actions.is_empty() else selected_row
		_nb(description,selected_row,null,back,null)

## A focused description scrolls by pad; at either end the press falls through to neighbour navigation.
static func _description_input(event:InputEvent,scroll:ScrollContainer) -> void:
	if not is_instance_valid(scroll):return
	var step:=0
	if event.is_action_pressed("ui_down"):step=48
	elif event.is_action_pressed("ui_up"):step=-48
	else:return
	var bar:=scroll.get_v_scroll_bar()
	var limit:=maxf(0.0,bar.max_value-bar.page)
	var current:=float(scroll.scroll_vertical)
	if step>0 and current>=limit-0.5:return
	if step<0 and current<=0.5:return
	scroll.scroll_vertical=int(clampf(current+step,0.0,limit))
	scroll.accept_event()
