extends RefCounted
## Chapter 23 avatar appearance picker (pre-entry draft and wardrobe).
##
## Display + intent only. Looks are {skin,hair,shirt,pants} -> int index into
## Avatar.OPTIONS[key] (see avatar_appearance.gd). Pre-entry (cell == (-1,-1))
## edits app.avatar_draft() and saves the name and look in the local draft; the modal
## stays open if that save fails. Wardrobe (a real cell) starts from the own
## person's snapshot "appearance" and sends
## session.perform("avatar_wardrobe", cell, Avatar.encode(look)). Esc / close is
## owned by main.gd.

const Avatar=preload("res://scripts/avatar_appearance.gd")
const Art=preload("res://scripts/character_sprite_art.gd")
const LAYOUT:="avatar_appearance"
const META:="avatar_appearance"
const NO_CELL:=Vector2i(-1,-1)
const KEYS:=Avatar.KEYS
const ROW_TITLES:={"skin":"膚色","hair":"髮型","shirt":"上衣","pants":"褲子"}
const WINDOW:=Vector2(696,512)
const MARGIN:=32.0
const INK:=Color("3d422d")
const MUTED:=Color("76694c")
const WARN:=Color("9c4b32")
const GOOD:=Color("3e664b")
const PAPER:=Color("f4e8c4")
const EDGE:=Color("bfa47a")
const PENDING:=Color("f1b64f")

static func open(app,cell:Vector2i=NO_CELL)->void:
	var start:=cell==NO_CELL
	var saved:Dictionary=_saved_look(app,start)
	var body:VBoxContainer=app._open_modal("外觀設定" if start else "衣櫃",false,true,start)
	var modal:Control=app.modal
	modal.name="AvatarAppearanceUI"
	modal.set_meta("life_modal_layout",LAYOUT)
	modal.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
	body.size_flags_vertical=Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation",8)
	if is_instance_valid(app.modal_feedback):app.modal_feedback.hide()
	var footer_rule:=modal.find_child("ModalFooterDivider",true,false) as Control
	if footer_rule:footer_rule.hide()
	var controller:=Controller.new()
	controller.name="AvatarAppearanceController"
	controller.app=app
	controller.start=start
	controller.cell=cell
	controller.saved=saved
	controller.pending=saved.duplicate()
	modal.set_meta(META,controller)
	modal.add_child(controller)
	controller.build(body)
	controller.refresh()
	controller.fit(modal.get_viewport().get_visible_rect().size)
	controller.focus_first.call_deferred()

static func layout(app,bounds:Vector2)->void:
	if not is_instance_valid(app.modal) or str(app.modal.get_meta("life_modal_layout",""))!=LAYOUT:return
	var found=app.modal.get_meta(META,null)
	if is_instance_valid(found) and found is Controller:found.fit(bounds)

static func _saved_look(app,start:bool)->Dictionary:
	if start:return Avatar.normalized(app.avatar_draft())
	var person=app.session.snapshot.get("players",{})
	var mine:Variant=person.get(app.session.own_id,{}) if person is Dictionary else {}
	return Avatar.normalized(mine.get("appearance",{}) if mine is Dictionary else {})

## Fallback figure used only when no character art atlas can be loaded.
class Figure extends Control:
	var look:Dictionary={}
	const SKIN:=[Color("e0b27c"),Color("b97f4c"),Color("6e4528")]
	const SHIRT:=[Color("d8c59a"),Color("6e9a5a"),Color("e07a5f")]
	const PANTS:=[Color("8a7a5a"),Color("6b4a32"),Color("4a4d52")]
	func _ready()->void:
		texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
		mouse_filter=Control.MOUSE_FILTER_IGNORE
	func _idx(key:String)->int:
		var options:Array=Avatar.OPTIONS[key]
		return clampi(int(look.get(key,0)),0,options.size()-1)
	func _draw()->void:
		var u:=floorf(minf(size.x/16.0,size.y/24.0))
		if u<1.0:return
		var o:=((size-Vector2(16,24)*u)/2.0).floor()
		var r:=func(x:int,y:int,w:int,h:int,c:Color):draw_rect(Rect2(o+Vector2(x,y)*u,Vector2(w,h)*u),c)
		var skin:Color=SKIN[_idx("skin")]
		var hair:=_idx("hair")
		var dark:=Color("4a3322")
		r.call(4,4,8,7,skin)
		r.call(5,7,1,1,INK)
		r.call(10,7,1,1,INK)
		if hair==0:
			r.call(1,3,14,2,Color("e3c36a"))
			r.call(4,1,8,2,Color("e3c36a"))
		elif hair==1:
			r.call(4,2,8,3,dark)
		else:
			r.call(4,2,8,3,dark)
			r.call(6,0,4,2,dark)
		r.call(4,11,8,6,SHIRT[_idx("shirt")])
		r.call(2,11,2,5,SHIRT[_idx("shirt")])
		r.call(12,11,2,5,SHIRT[_idx("shirt")])
		r.call(2,16,2,1,skin)
		r.call(12,16,2,1,skin)
		r.call(4,17,8,4,PANTS[_idx("pants")])
		r.call(4,21,3,2,dark)
		r.call(9,21,3,2,dark)

class Controller extends Node:
	var app
	var start:=true
	var cell:=Vector2i(-1,-1)
	var saved:Dictionary={}
	var pending:Dictionary={}
	var buttons:Dictionary={}
	var preview_box:Control
	var state_label:Label
	var save_button:Button
	var preview_node:Node
	var own_art:RefCounted
	var own_art_tried:=false
	var wardrobe_request:=0
	var name_field:LineEdit

	func fit(bounds:Vector2)->void:
		var modal:=get_parent() as Control
		if modal==null:return
		var extent:=Vector2(minf(WINDOW.x,bounds.x-MARGIN),minf(WINDOW.y,bounds.y-MARGIN)).floor()
		modal.size=extent
		modal.position=((bounds-extent)/2.0).floor()

	func focus_first()->void:
		var row:Array=buttons.get("skin",[])
		for b in row:
			if is_instance_valid(b) and b.button_pressed:
				b.grab_focus()
				return

	func build(body:VBoxContainer)->void:
		var who:=_player_name()
		if start:
			var name_row:=HBoxContainer.new()
			name_row.add_theme_constant_override("separation",12)
			body.add_child(name_row)
			var name_label:=_label(name_row,"AvatarNameLabel","島民名字",16,INK)
			name_label.autowrap_mode=TextServer.AUTOWRAP_OFF
			name_label.size_flags_horizontal=Control.SIZE_SHRINK_BEGIN
			name_label.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
			name_field=LineEdit.new()
			name_field.name="AvatarName"
			name_field.text=who
			name_field.max_length=12
			name_field.custom_minimum_size=Vector2(192,40)
			name_row.add_child(name_field)
		else:
			_label(body,"AvatarName","目前角色・%s"%who,16,INK)
		var middle:=HBoxContainer.new()
		middle.add_theme_constant_override("separation",16)
		middle.size_flags_vertical=Control.SIZE_EXPAND_FILL
		body.add_child(middle)
		var frame:=PanelContainer.new()
		frame.name="AvatarPreviewFrame"
		frame.custom_minimum_size=Vector2(180,0)
		var style:=StyleBoxFlat.new()
		style.bg_color=PAPER
		style.border_color=EDGE
		style.set_border_width_all(3)
		style.anti_aliasing=false
		frame.add_theme_stylebox_override("panel",style)
		middle.add_child(frame)
		preview_box=Control.new()
		preview_box.name="AvatarPreview"
		preview_box.custom_minimum_size=Vector2(160,200)
		preview_box.clip_contents=true
		frame.add_child(preview_box)
		var rows:=VBoxContainer.new()
		rows.name="AvatarOptions"
		rows.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		rows.add_theme_constant_override("separation",8)
		middle.add_child(rows)
		for key in KEYS:
			var line:=HBoxContainer.new()
			line.add_theme_constant_override("separation",6)
			rows.add_child(line)
			var title:=_label(line,"AvatarTitle_"+key,ROW_TITLES[key],16,MUTED)
			title.size_flags_horizontal=Control.SIZE_SHRINK_BEGIN
			title.custom_minimum_size.x=52
			var group:=ButtonGroup.new()
			var list:Array=[]
			var names:Array=Avatar.OPTIONS[key]
			for index in names.size():
				var b:=Button.new()
				b.name="Avatar_%s_%d"%[key,index]
				b.toggle_mode=true
				b.button_group=group
				b.focus_mode=Control.FOCUS_ALL
				b.custom_minimum_size=Vector2(0,40)
				b.size_flags_horizontal=Control.SIZE_EXPAND_FILL
				b.add_theme_font_size_override("font_size",15)
				b.set_meta("option",index)
				b.pressed.connect(_pick.bind(key,index))
				line.add_child(b)
				list.append(b)
			buttons[key]=list
		state_label=_label(body,"AvatarState","",14,MUTED)
		var foot:=HBoxContainer.new()
		foot.add_theme_constant_override("separation",8)
		body.add_child(foot)
		var gap:=Control.new()
		gap.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		foot.add_child(gap)
		save_button=Button.new()
		save_button.name="AvatarSave"
		save_button.text="儲存外觀" if start else "儲存並換裝"
		save_button.custom_minimum_size=Vector2(160,40)
		save_button.pressed.connect(_save)
		foot.add_child(save_button)

	func _label(parent:Node,id:String,text:String,size:int,color:Color)->Label:
		var l:Label=app.label(text,size)
		l.name=id
		l.add_theme_color_override("font_color",color)
		l.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		l.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		parent.add_child(l)
		return l

	func _player_name()->String:
		if start:
			var input=app.get("name_input")
			return str(input.text).strip_edges() if is_instance_valid(input) else ""
		var players=app.session.snapshot.get("players",{})
		var mine=players.get(app.session.own_id,{}) if players is Dictionary else {}
		return str(mine.get("name","")).strip_edges() if mine is Dictionary else ""

	func _pick(key:String,index:int)->void:
		pending[key]=index
		refresh()

	func _marker(key:String,index:int)->String:
		var label:String=str(Avatar.OPTIONS[key][index])
		var is_pending:bool=int(pending.get(key,0))==index
		if is_pending:return "✓ "+label
		return label

	func refresh()->void:
		var changed:=0
		for key in KEYS:
			if int(pending.get(key,0))!=int(saved.get(key,0)):changed+=1
			for b in buttons[key]:
				var index:int=b.get_meta("option")
				var is_pending:bool=int(pending.get(key,0))==index
				var is_saved:bool=int(saved.get(key,0))==index
				b.set_pressed_no_signal(is_pending)
				b.text=_marker(key,index)
				var s:=StyleBoxFlat.new()
				s.anti_aliasing=false
				s.set_border_width_all(3 if (is_pending or is_saved) else 1)
				s.bg_color=PENDING if is_pending and not is_saved else (Color("cfe3b4") if is_pending else PAPER)
				s.border_color=WARN if (is_pending and not is_saved) else (GOOD if is_saved else EDGE)
				for state in ["normal","pressed","hover","focus"]:
					b.add_theme_stylebox_override(state,s)
				b.add_theme_color_override("font_color",INK)
				b.add_theme_color_override("font_pressed_color",INK)
				b.add_theme_color_override("font_hover_color",INK)
				b.add_theme_color_override("font_focus_color",INK)
		if changed>0:
			state_label.text="有 %d 項變更尚未儲存"%changed
			state_label.add_theme_color_override("font_color",WARN)
		else:
			state_label.text="" if start else "目前穿著的外觀"
			state_label.add_theme_color_override("font_color",GOOD)
		save_button.disabled=(not start) and (changed==0 or wardrobe_request!=0)
		_update_preview()

	## World renderer art if loaded, else one private instance for this modal.
	func _art()->Variant:
		var view=app.get("view")
		var shared=view.get("character_art") if view!=null else null
		if shared!=null and shared.has_method("appearance_preview"):return shared
		if not own_art_tried:
			own_art_tried=true
			var made:=Art.new()
			if made.setup():own_art=made
		return own_art

	func _update_preview()->void:
		if is_instance_valid(preview_node):
			preview_box.remove_child(preview_node)
			preview_node.queue_free()
		preview_node=null
		var made:Variant=null
		var art=_art()
		if art!=null:made=art.appearance_preview(Avatar.normalized(pending))
		if made is Texture2D:
			var t:=TextureRect.new()
			t.texture=made
			t.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
			t.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			t.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
			t.mouse_filter=Control.MOUSE_FILTER_IGNORE
			preview_node=t
		else:
			var f:=Figure.new()
			f.look=Avatar.normalized(pending)
			preview_node=f
		if preview_node is Control:
			preview_node.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			preview_node.name="AvatarPreviewArt"
		preview_box.add_child(preview_node)

	func _save()->void:
		var look:Dictionary=Avatar.normalized(pending)
		if start:
			var nickname:=Avatar.clean_name(name_field.text)
			if not app.set_avatar_draft(look,nickname):
				# main.gd already raised a notice; keep the modal open for retry.
				state_label.text="無法保存外觀，請再試一次。"
				state_label.add_theme_color_override("font_color",WARN)
				return
			app.name_input.text=nickname
			app._close_modal()
			return
		if wardrobe_request!=0:return
		if not app.session.action_completed.is_connected(_wardrobe_done):
			app.session.action_completed.connect(_wardrobe_done)
		wardrobe_request=app.session.counter+1
		save_button.disabled=true
		state_label.text="正在換裝…"
		var sequence:=wardrobe_request
		app.session.perform(Avatar.WARDROBE,cell,Avatar.encode(look))
		if wardrobe_request==sequence:
			get_tree().create_timer(5.0).timeout.connect(_wardrobe_done.bind(sequence,Avatar.WARDROBE,{}))

	func _wardrobe_done(sequence:int,action:String,result:Dictionary)->void:
		if action!=Avatar.WARDROBE or sequence!=wardrobe_request or app.modal!=get_parent():return
		wardrobe_request=0
		if result.get("ok",false):
			app._close_modal()
			return
		refresh()
		state_label.text=str(result.get("message","外觀尚未確認，請再試一次。"))
		state_label.add_theme_color_override("font_color",WARN)
