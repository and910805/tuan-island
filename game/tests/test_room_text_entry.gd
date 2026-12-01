extends SceneTree

const Main=preload("res://scripts/main.gd")
const SessionScript=preload("res://scripts/session.gd")
const RoomText=preload("res://scripts/room_text_entry.gd")
const ROOM_KEY := "A#8z"
var game:Main
var checks:=0
var failures:=0

func _initialize() -> void:
	run.call_deferred()

func check(value:bool,note:String) -> void:
	checks+=1
	if not value:
		failures+=1
		push_error(note)

func tap(index:JoyButton) -> void:
	for down:bool in [true,false]:
		var input:=InputEventJoypadButton.new()
		input.button_index=index
		input.pressed=down
		root.push_input(input)
	await process_frame

func click_key(name:String) -> void:
	var button:=game.modal.find_child(name,true,false) as Button
	check(button!=null and button.is_visible_in_tree() and not button.disabled,"Available keyboard action: "+name)
	if button==null:return
	if await focus_by_pad(button):await tap(JOY_BUTTON_A)

func type_letter(character:String) -> void:
	var key:Button
	for candidate:Button in game.modal.find_children("RoomTextKey*","Button",true,false):
		if candidate.get_meta("character")==character and not candidate.disabled:
			key=candidate
			break
	check(key!=null,"Character available on current page")
	if key!=null and await focus_by_pad(key):await tap(JOY_BUTTON_A)

func focus_by_pad(target:Control) -> bool:
	var start:=root.gui_get_focus_owner()
	var pending:Array[Control]=[start]
	var paths:Dictionary={start:[]}
	while not pending.is_empty() and not paths.has(target):
		var current:Control=pending.pop_front()
		for index in RoomText.DIRECTIONS:
			var adjacent:=current.find_valid_focus_neighbor(RoomText.DIRECTIONS[index])
			if adjacent==null or not game.modal.is_ancestor_of(adjacent) or paths.has(adjacent):continue
			paths[adjacent]=paths[current]+[index]
			pending.append(adjacent)
	if paths.has(target):
		for index in paths[target]:await tap(index)
	var reached:=root.gui_get_focus_owner()==target
	check(reached,"D-pad reaches "+target.name)
	return reached

func start_edit(field:LineEdit) -> bool:
	check(root.gui_get_focus_owner()==field,"D-pad selected the intended title field")
	await tap(JOY_BUTTON_A)
	await process_frame
	var opened:bool=is_instance_valid(game.modal) and game.modal.get_meta("life_modal_layout","")==RoomText.LAYOUT
	check(opened,"A opens the focused connection field")
	return opened

func run() -> void:
	var listener:=TCPServer.new()
	if listener.listen(0,"127.0.0.1")!=OK:
		check(false,"Reserve a loopback port")
		finish()
		return
	var port:=listener.get_local_port()
	listener.stop()
	game=load("res://main.tscn").instantiate()
	root.add_child(game)
	root.mode=Window.MODE_WINDOWED
	root.size=Vector2i(1024,640)
	for arg in OS.get_cmdline_user_args():
		if arg=="--room-wide":root.size=Vector2i(1280,800)
	game.sound.preferred_text_scale=3
	game._apply_font_scale_tree()
	game.set_process(false)
	game._controller_connection_changed(0,true)
	await process_frame
	for i in 3:await tap(JOY_BUTTON_DPAD_DOWN)
	check(root.gui_get_focus_owner()!=null and root.gui_get_focus_owner().name=="TitleFriends","D-pad reaches the friends panel")
	await tap(JOY_BUTTON_A)
	await tap(JOY_BUTTON_DPAD_DOWN)
	check(root.gui_get_focus_owner()==game.key_input,"D-pad reaches the room password")
	if not await start_edit(game.key_input):finish();return
	var draft:=game.modal.find_child("RoomTextDraft",true,false) as LineEdit
	check(draft!=null and draft.secret,"Password draft uses masked rendering")
	await tap(JOY_BUTTON_DPAD_RIGHT)
	check(root.gui_get_focus_owner()!=null and root.gui_get_focus_owner().name=="RoomTextKey1","D-pad moves between keys")
	await tap(JOY_BUTTON_A)
	check(draft.text=="2","A inserts the focused character")
	await tap(JOY_BUTTON_X)
	check(draft.text.is_empty(),"X deletes a draft character")
	await click_key("RoomTextCase")
	await type_letter("A")
	await click_key("RoomTextSymbols")
	await type_letter("#")
	await click_key("RoomTextSymbols")
	var case_key:=game.modal.find_child("RoomTextCase",true,false) as Button
	check(case_key.button_pressed,"Returning from symbols preserves uppercase selection")
	await type_letter("8")
	await click_key("RoomTextCase")
	await type_letter("z")
	check(draft.text==ROOM_KEY and game.key_input.text.is_empty(),"Draft stays private until confirmed")
	var bounds:=root.get_visible_rect()
	check(bounds.encloses(game.modal.get_global_rect()),"Keyboard fits the viewport")
	var scroll:=game.modal.find_child("ModalScroll",true,false) as ScrollContainer
	check(scroll!=null and scroll.get_global_rect().encloses(draft.get_global_rect()),"Password draft remains fully visible after using the keypad")
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--qa-output="):
			await create_timer(0.3).timeout
			await RenderingServer.frame_post_draw
			check(root.get_texture().get_image().save_png(arg.trim_prefix("--qa-output="))==OK,"Saved masked keyboard screenshot")
	await click_key("RoomTextDone")
	check(game.key_input.text==ROOM_KEY and root.gui_get_focus_owner()==game.key_input,"Done commits and returns focus")
	if not await start_edit(game.key_input):finish();return
	await click_key("RoomTextClear")
	await tap(JOY_BUTTON_B)
	check(game.key_input.text==ROOM_KEY and root.gui_get_focus_owner()==game.key_input,"B discards edits and returns focus")
	await tap(JOY_BUTTON_DPAD_DOWN)
	if not await start_edit(game.port_input):finish();return
	check(game.modal.find_child("RoomTextSymbols",true,false)==null,"LAN port uses a numeric keypad")
	await click_key("RoomTextClear")
	await type_letter("0")
	await click_key("RoomTextDone")
	check(game.port_input.text=="0","Numeric keypad commits the port draft")
	for i in 4:await tap(JOY_BUTTON_DPAD_DOWN)
	await tap(JOY_BUTTON_A)
	await process_frame
	check(root.gui_get_focus_owner()==game.port_input and game.room_join_status.text.contains("1024"),"An invalid LAN port returns to the port field")
	check(not game.room_join_pending,"Invalid port is rejected before connecting")
	for i in 3:await tap(JOY_BUTTON_DPAD_DOWN)
	if not await start_edit(game.address_input):finish();return
	await click_key("RoomTextClear")
	for ch in "ws":await type_letter(ch)
	await click_key("RoomTextSymbols")
	for ch in "://":await type_letter(ch)
	await click_key("RoomTextSymbols")
	for ch in "127.0.0.1":await type_letter(ch)
	await click_key("RoomTextSymbols")
	await type_letter(":")
	await click_key("RoomTextSymbols")
	for ch in str(port):await type_letter(ch)
	await click_key("RoomTextDone")
	check(game.address_input.text=="ws://127.0.0.1:%d"%port,"Controller entered the complete WebSocket address")
	await tap(JOY_BUTTON_DPAD_DOWN)
	await tap(JOY_BUTTON_A)
	var connection_deadline:=Time.get_ticks_msec()+5000
	while game.room_join_pending and Time.get_ticks_msec()<connection_deadline:await process_frame
	await process_frame
	check(not game.playing and game.room_join_status.text.contains("位址") and root.gui_get_focus_owner()==game.address_input,"An unreachable endpoint returns to the address field")
	var branch:=Node.new()
	branch.name="RoomTextHost"
	root.add_child(branch)
	set_multiplayer(MultiplayerAPI.create_default_interface(),branch.get_path())
	var world_root:=Node2D.new()
	world_root.name=game.name
	branch.add_child(world_root)
	var host:=SessionScript.new()
	world_root.add_child(host)
	var save_path:="user://controller-room-%d.json"%OS.get_process_id()
	if host.host(port,"手把驗收",save_path,ROOM_KEY+"1","127.0.0.1",true,"websocket")==OK:
		await tap(JOY_BUTTON_DPAD_DOWN)
		check(root.gui_get_focus_owner()!=null and root.gui_get_focus_owner().name=="TitleJoinFriend","D-pad reaches Join after address entry")
		await tap(JOY_BUTTON_A)
		var deadline:=Time.get_ticks_msec()+5000
		while game.room_join_pending and Time.get_ticks_msec()<deadline:await process_frame
		await process_frame
		check(not game.playing and host.peers.is_empty(),"Wrong password is rejected by the actual server")
		check(game.room_join_status.visible and game.room_join_status.text==SessionScript.ROOM_PASSWORD_NOTICE,"The form preserves the password error")
		check(root.gui_get_focus_owner()==game.key_input and not is_instance_valid(game.room_update_dialog),"A password failure returns to the password field")
		check(game.session.multiplayer.multiplayer_peer is OfflineMultiplayerPeer,"The rejected connection is closed before retrying")
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--room-error-output="):
				await RenderingServer.frame_post_draw
				check(root.get_texture().get_image().save_png(arg.trim_prefix("--room-error-output="))==OK,"Saved the visible password error")
		var original_address:=game.address_input.text
		if await start_edit(game.key_input):
			await type_letter("1")
			await click_key("RoomTextDone")
		for i in 5:await tap(JOY_BUTTON_DPAD_DOWN)
		check(root.gui_get_focus_owner()!=null and root.gui_get_focus_owner().name=="TitleJoinFriend","D-pad reaches Join again after correcting the password")
		await tap(JOY_BUTTON_A)
		deadline=Time.get_ticks_msec()+5000
		while not game.playing and Time.get_ticks_msec()<deadline:await process_frame
		check(game.playing and host.peers.size()==1 and not game.session.snapshot.is_empty(),"Retried and joined the real room")
		check(game.address_input.text==original_address and not game.room_join_status.visible,"Retry preserves the address and clears the form error on success")
		game._queue_version_update({"current_version":"0.50.37-dev","latest_version":"0.50.38-dev","download_url":"https://github.com/and910805/tuan-island/releases/tag/v0.50-dev-r38","required":false})
		game.set_process(true)
		await process_frame
		await process_frame
		check(game.playing and game.version_update_dialog==null and not game.pending_version_update.is_empty(),"An update discovered in a live room stays pending")
		check(host.shutdown(),"The local server saves before shutting down")
		deadline=Time.get_ticks_msec()+5000
		while not is_instance_valid(game.version_update_dialog) and Time.get_ticks_msec()<deadline:await process_frame
		var update:Control=game.version_update_dialog
		check(not game.playing and game.menu.visible and is_instance_valid(update),"The queued update opens on the title after the live room disconnects")
		if is_instance_valid(update):
			game._focus_title()
			check(update.is_ancestor_of(root.gui_get_focus_owner()),"The title focus callback cannot take focus from the update card")
			var capture_path:=game.arg_value("update-timing-output","")
			if not capture_path.is_empty():
				await create_timer(0.2).timeout
				await RenderingServer.frame_post_draw
				check(root.get_texture().get_image().save_png(capture_path)==OK,"Saved the update card after disconnect")
	else:check(false,"Start an isolated password room")
	game.session.shutdown()
	if host.world!=null:host.shutdown()
	for suffix in ["",".bak",".tmp",".writer-lock"]:
		if FileAccess.file_exists(save_path+suffix):DirAccess.remove_absolute(save_path+suffix)
	finish()

func finish() -> void:
	print("ROOM_TEXT_ENTRY checks=%d failures=%d"%[checks,failures])
	quit(int(failures>0))
