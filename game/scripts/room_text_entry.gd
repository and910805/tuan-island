extends RefCounted

const LAYOUT := "room_text_entry"
const LETTERS := "1234567890qwertyuiopasdfghjklzxcvbnm.,- "
const SYMBOLS := "!\"#$%&'()*+,-./:;<=>?@[\\]^_`{|}~ "
const DIRECTIONS := {JOY_BUTTON_DPAD_LEFT:SIDE_LEFT,JOY_BUTTON_DPAD_RIGHT:SIDE_RIGHT,
	JOY_BUTTON_DPAD_UP:SIDE_TOP,JOY_BUTTON_DPAD_DOWN:SIDE_BOTTOM}

static func handle(app,event:InputEvent) -> bool:
	if is_instance_valid(app.modal) and app.modal.get_meta("life_modal_layout","")==LAYOUT:
		if event is InputEventKey and event.pressed and not event.echo:
			if event.keycode==KEY_ESCAPE or event.physical_keycode==KEY_ESCAPE:
				app._close_modal()
				return true
			if event.keycode==KEY_TAB:
				var fields:Array=app.modal.find_children("*","Control",true,false).filter(func(control:Control)->bool:
					return control.is_visible_in_tree() and (control is LineEdit or control is Button and not control.disabled))
				if not fields.is_empty():
					var current:=fields.find(app.get_viewport().gui_get_focus_owner())
					fields[posmod(current+(-1 if event.shift_pressed else 1),fields.size())].grab_focus()
				return true
		if event is InputEventJoypadMotion:return true
		if not event is InputEventJoypadButton:return false
		if not event.pressed:return true
		var focus:Control=app.get_viewport().gui_get_focus_owner()
		var draft:LineEdit=app.modal.find_child("RoomTextDraft",true,false)
		if event.button_index==JOY_BUTTON_B:app._close_modal()
		elif event.button_index==JOY_BUTTON_X:_erase(draft)
		elif event.button_index==JOY_BUTTON_A and focus is Button and app.modal.is_ancestor_of(focus) and not focus.disabled:
			if focus.toggle_mode:focus.button_pressed=not focus.button_pressed
			focus.pressed.emit()
		elif DIRECTIONS.has(event.button_index):
			var next:Control=focus.find_valid_focus_neighbor(DIRECTIONS[event.button_index]) if is_instance_valid(focus) else null
			if is_instance_valid(next) and app.modal.is_ancestor_of(next):
				next.grab_focus()
				var scroll:ScrollContainer=app.modal.find_child("ModalScroll",true,false)
				if scroll!=null and scroll.is_ancestor_of(next):scroll.ensure_control_visible(next)
		return true
	if is_instance_valid(app.modal) or not event is InputEventJoypadButton or not event.pressed or event.button_index!=JOY_BUTTON_A:
		return false
	var field:LineEdit=app.get_viewport().gui_get_focus_owner() as LineEdit
	if field==null or field not in [app.address_input,app.port_input,app.key_input]:return false
	_open(app,field)
	return true

static func _open(app,field:LineEdit) -> void:
	var numeric:bool=field==app.port_input
	var title:="房間密碼" if field.secret else ("區網連接埠" if numeric else "伺服器位址")
	var body:VBoxContainer=app._open_modal(title,false,false,true)
	app.modal.set_meta("life_modal_layout",LAYOUT)
	app.modal.set_meta("room_text_return",field)
	app.modal.set_meta("room_text_numeric",numeric)
	if is_instance_valid(app.modal_feedback):app.modal_feedback.text="方向鍵選字・A 輸入・X 刪字・B 取消"
	var draft:=LineEdit.new()
	draft.name="RoomTextDraft"
	draft.secret=field.secret
	draft.context_menu_enabled=not field.secret
	draft.max_length=field.max_length
	draft.text=field.text
	draft.placeholder_text=field.placeholder_text
	draft.custom_minimum_size.y=44
	body.add_child(draft)
	var grid:=GridContainer.new()
	grid.columns=5 if numeric else 10
	grid.add_theme_constant_override("h_separation",4)
	grid.add_theme_constant_override("v_separation",5)
	body.add_child(grid)
	var keys:Array[Button]=[]
	var characters:="1234567890" if numeric else LETTERS
	for index:int in characters.length():
		var key:=Button.new()
		key.name="RoomTextKey%d"%index
		key.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		key.custom_minimum_size.y=36
		grid.add_child(key)
		keys.append(key)
		key.pressed.connect(func():
			draft.caret_column=draft.text.length()
			draft.insert_text_at_caret(str(key.get_meta("character")))
		)
	_set_keys(keys,characters)
	var actions:=HFlowContainer.new()
	body.add_child(actions)
	if not numeric:
		var case_key:=Button.new()
		case_key.text="大寫"
		case_key.name="RoomTextCase"
		case_key.toggle_mode=true
		actions.add_child(case_key)
		var symbols:=Button.new()
		symbols.text="符號"
		symbols.name="RoomTextSymbols"
		symbols.toggle_mode=true
		actions.add_child(symbols)
		var update_page:=func(_pressed:bool):
			case_key.disabled=symbols.button_pressed
			_set_keys(keys,SYMBOLS if symbols.button_pressed else (LETTERS.to_upper() if case_key.button_pressed else LETTERS))
		case_key.toggled.connect(update_page)
		symbols.toggled.connect(update_page)
	var erase:Button=app.button("刪字",_erase.bind(draft))
	erase.name="RoomTextErase"
	actions.add_child(erase)
	var clear:Button=app.button("清空",draft.clear)
	clear.name="RoomTextClear"
	actions.add_child(clear)
	var commit:=func():
		field.text=draft.text
		field.text_changed.emit(field.text)
		app._close_modal()
	var done:Button=app.button("完成",commit)
	done.name="RoomTextDone"
	actions.add_child(done)
	draft.text_submitted.connect(func(_text:String):commit.call())
	app._layout_preview.call_deferred()
	keys[0].grab_focus()

static func _set_keys(keys:Array[Button],characters:String) -> void:
	for index:int in keys.size():
		var value:=characters.substr(index,1)
		var key:=keys[index]
		key.set_meta("character",value)
		key.text="空格" if value==" " else value
		key.disabled=value.is_empty()

static func _erase(draft:LineEdit) -> void:
	if not draft.text.is_empty():draft.delete_text(draft.text.length()-1,draft.text.length())
