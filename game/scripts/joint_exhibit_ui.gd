extends RefCounted

const Model=preload("res://scripts/joint_exhibit.gd")
const Items=preload("res://scripts/inventory_item_art.gd")
const Pixel=preload("res://scripts/inventory_pixel_theme.gd")
const META:="joint_exhibit_panel"
const INK:=Color("3e6247")

static func is_open(app)->bool:
	return is_instance_valid(app.modal) and app.modal.has_meta(META)

static func open(app,back:Callable)->void:
	var body:VBoxContainer=app._open_modal(Model.TITLE,false,true)
	app.modal.set_meta(META,Model.ITEMS[0])
	app.modal.set_meta("life_modal_layout","memory_exhibit")
	app.modal.theme=Pixel.make(app.hud.theme)
	app.modal.add_theme_stylebox_override("panel",Pixel.frame_style())
	app.modal.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
	body.add_theme_constant_override("separation",10)
	_line(app,body,"JointStatus",17)
	var grid:=GridContainer.new()
	grid.columns=2
	grid.add_theme_constant_override("h_separation",8)
	grid.add_theme_constant_override("v_separation",8)
	body.add_child(grid)
	var group:=ButtonGroup.new()
	for item:String in Model.ITEMS:
		var card:Button=_button(app,grid,"JointCard_"+item,"",_select.bind(app,item))
		card.icon=Items.icon(item)
		card.icon_alignment=HORIZONTAL_ALIGNMENT_LEFT
		card.add_theme_constant_override("h_separation",9)
		card.custom_minimum_size.y=52
		card.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		card.alignment=HORIZONTAL_ALIGNMENT_LEFT
		card.toggle_mode=true
		card.button_group=group
	var paper:=PanelContainer.new()
	paper.add_theme_stylebox_override("panel",Pixel.paper_style())
	body.add_child(paper)
	var detail:=VBoxContainer.new()
	detail.add_theme_constant_override("separation",6)
	paper.add_child(detail)
	var preview:=HBoxContainer.new()
	preview.add_theme_constant_override("separation",14)
	detail.add_child(preview)
	var picture:=TextureRect.new()
	picture.name="JointPicture"
	picture.custom_minimum_size=Vector2(76,76)
	picture.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	preview.add_child(picture)
	var caption:=VBoxContainer.new()
	caption.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	preview.add_child(caption)
	_line(app,caption,"JointSource",17)
	_line(app,caption,"JointStory",15)
	_line(app,caption,"JointHint",14)
	var actions:=HFlowContainer.new()
	actions.add_theme_constant_override("h_separation",8)
	detail.add_child(actions)
	_button(app,actions,"JointStart","開始籌備",_send.bind(app,Model.START))
	_button(app,actions,"JointRegister","登錄這件展品",_register.bind(app))
	_button(app,actions,"JointOpen","宣布開幕",_send.bind(app,Model.OPEN))
	_button(app,actions,"JointEvent","查看地方活動",_event.bind(app))
	_button(app,actions,"JointBack","返回地方記憶展",back)
	refresh(app)
	if is_instance_valid(app.modal_feedback):app.modal_feedback.text="原件會留在背包或家園"
	app._layout_preview.call_deferred()
	_control(app,"JointCard_"+Model.ITEMS[0]).grab_focus.call_deferred()

static func _line(app,parent:Node,id:String,size:int)->Label:
	var label:Label=app.label("",size)
	label.name=id
	label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(label)
	return label

static func _button(app,parent:Node,id:String,title:String,fire:Callable)->Button:
	var button:Button=app.button(title,fire)
	button.name=id
	button.custom_minimum_size.y=40
	parent.add_child(button)
	return button

static func _control(app,id:String)->Control:
	return app.modal.find_child(id,true,false) as Control

static func _select(app,item:String)->void:
	if not is_open(app):return
	app.modal.set_meta(META,item)
	refresh(app)

static func _event(app)->void:
	app._festival_calendar_open(Model.EVENTS[str(app.modal.get_meta(META))])

static func _register(app)->void:
	_send(app,Model.REGISTER,str(app.modal.get_meta(META)))

static func _send(app,action:String,item:="")->void:
	app.session.perform(action,Model.Memory.stand_cell(app.session.snapshot),item)

static func refresh(app)->void:
	if not is_open(app):return
	var snapshot:Dictionary=app.session.snapshot
	var state:Dictionary=snapshot.get(Model.KEY,{})
	var focused:Control=app.get_viewport().gui_get_focus_owner()
	var item:=str(app.modal.get_meta(META))
	var registered:Array=state.get("registered",[])
	var mine:Array=state.get("mine",[])
	var eligible:Array=state.get("eligible",[])
	var opened:=int(state.get("opened_day",0))
	var started:=bool(state.get("started",false))
	var person:Dictionary=snapshot.get("players",{}).get(app.session.own_id,{})
	var near:=Model.nearby(snapshot,person,str(snapshot.get("region_id","home")))
	var stamp:=[state,item,near]
	if app.modal.get_meta("joint_stamp",[])==stamp:return
	app.modal.set_meta("joint_stamp",stamp)
	var status:="已登錄 %d／%d 地・湊齊三地就能開幕。"%[registered.size(),Model.ITEMS.size()]
	if opened>0:status="第 %d 日開幕・展出 %d 地"%[opened,registered.size()]
	var header:=_control(app,"JointStatus") as Label
	header.text=status
	if opened>0:header.add_theme_color_override("font_color",INK)
	for id:String in Model.ITEMS:
		var card:=_control(app,"JointCard_"+id) as Button
		var data:Dictionary=Model.Collections.FESTIVAL_STORIES[id]
		var prefix:="✓ " if id in registered else ""
		card.text=prefix+str(data.name)
		card.tooltip_text=str(data.place)
		card.set_pressed_no_signal(id==item)
	var source:Dictionary=Model.Collections.FESTIVAL_STORIES[item]
	(_control(app,"JointPicture") as TextureRect).texture=Items.icon(item)
	(_control(app,"JointSource") as Label).text=str(source.place)
	(_control(app,"JointStory") as Label).text=Model.NOTES[item]
	var hint:="親自取得紀念品，再回展台登錄。"
	if item in mine:hint="這件是你登錄的，原件仍由你保留。"
	elif item in registered:hint="其他島民已登錄這件展品。"
	elif item in eligible:hint="手帳已有這件紀念品，可以登錄。"
	if not near:hint+=" 想籌備或登錄，請走到望安廣場展台。"
	(_control(app,"JointHint") as Label).text=hint
	_set_action(app,"JointStart",not started,near)
	_set_action(app,"JointRegister",started and item in eligible,near)
	_set_action(app,"JointOpen",started and opened==0 and registered.size()>=Model.REQUIRED,near)
	if is_instance_valid(focused) and app.modal.is_ancestor_of(focused) and (not focused.is_visible_in_tree() or (focused is Button and focused.disabled)):
		_control(app,"JointCard_"+item).grab_focus.call_deferred()
	app._layout_preview.call_deferred()

static func _set_action(app,id:String,show:bool,enabled:bool)->void:
	var button:=_control(app,id) as Button
	button.visible=show
	button.disabled=not enabled
