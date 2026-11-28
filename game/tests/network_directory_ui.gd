extends SceneTree
const Main=preload("res://scripts/main.gd")
var app
var fixture:Dictionary
var capture_mode:=false

func _initialize() -> void:
	run.call_deferred()

func wait_for(predicate:Callable) -> bool:
	for attempt in range(360):
		if predicate.call():return true
		await create_timer(0.08).timeout
	return false

func capture(name:String) -> bool:
	if not capture_mode:return true
	await create_timer(0.3).timeout
	await process_frame
	await RenderingServer.frame_post_draw
	var image:=root.get_texture().get_image()
	return image.save_png(fixture.output.path_join(name+"-"+fixture.size+".png"))==OK

func read_directory_role(entry, role:String) -> bool:
	var data:Dictionary=await entry.request("/v1/worlds",{},entry.token)
	for row:Dictionary in data.get("worlds",[]):
		if row.get("world_id")==fixture.world and row.get("role")==role:return true
	return false

func exercise_visitor(entry) -> bool:
	if app.island_passport.get("role")!="guest" or app.modal.find_child("PassportVisitorNote",true,false)==null:return false
	if not await capture("visitor-passport"):return false
	var character:String=app.session.own_id
	var notices:Array[Dictionary]=[]
	var chats:Array[String]=[]
	app.session.notice.connect(func(message:String,ok:bool):notices.append({"message":message,"ok":ok}))
	app.session.chat_received.connect(func(_region:String,_sender:String,text:String):chats.append(text))
	var person:Dictionary=app.session.snapshot.players[character]
	var tile:=Vector2i(Vector2(person.x,person.y).floor())
	app.session.perform("hoe",tile)
	app.session.perform("build",tile,"floor")
	app.session.perform("withdraw",tile,"wood")
	if not await wait_for(func():return notices.filter(func(reply):return not reply.ok and reply.message.begins_with("訪客可以參觀")).size()==3):return false
	app.session.perform("island_chat",tile,"大家好，我來散步")
	app.session.perform("map_signal",tile,"meet")
	if not await wait_for(func():return chats.has("大家好，我來散步") and app.session.snapshot.get("map_signals",[]).any(func(pin):return pin.kind=="meet")):return false
	FileAccess.open(fixture.member_ready,FileAccess.WRITE).store_string("visitor")
	if not await wait_for(func():return app.island_passport.get("role")=="member"):return false
	if app.session.own_id!=character or app.modal.find_child("PassportVisitorNote",true,false)!=null:return false
	var world:=Main.World.new()
	world.state=app.session.snapshot
	for offset:Vector2i in [Vector2i.DOWN,Vector2i.RIGHT,Vector2i.UP,Vector2i.LEFT]:
		var target:=tile+offset
		var key:=Main.World.key(target)
		if world.protected(target) or world.water(target) or not world.resource(target).is_empty() or world.state.objects.has(key) or world.state.ground.has(key) or world.state.crops.has(key):continue
		app.session.perform("hoe",target)
		if not await wait_for(func():return app.session.snapshot.get("crops",{}).has(key)):return false
		if not await capture("visitor-promoted"):return false
		for attempt in 10:
			if await read_directory_role(entry,"member"):return true
			await create_timer(0.25).timeout
		return false
	return false

func exercise_visitor_host(entry) -> bool:
	var visitor:Variant=null
	for row:Dictionary in app.island_passport.get("members",[]):
		if row.get("role")=="guest":visitor=row
	if visitor==null:return false
	var promote:=app.modal.find_child("PassportPromoteGuest",true,false) as Button
	if promote==null or not await capture("visitor-owner"):return false
	promote.pressed.emit()
	if not await wait_for(func():return app.island_passport.get("members",[]).any(func(row):return row.get("name")==visitor.name and row.get("role")=="member")):
		return false
	return await read_directory_role(entry,"owner")

func exercise_successor(entry) -> bool:
	var character:String=app.session.own_id
	if not await wait_for(func():return app.island_passport.get("can_manage",false)):return false
	if app.session.own_id!=character or not app.island_passport.get("management_history",[]).any(func(event):return event.get("action")=="owner_transfer"):
		return false
	app._passport_menu()
	if not is_instance_valid(app.passport_code) or not await capture("handover-new-owner"):return false
	app.session.request_invite_rotation()
	if not await wait_for(func():return is_instance_valid(app.passport_code) and app.passport_code.text.begins_with("TI1.")):
		return false
	return await read_directory_role(entry,"owner")

func exercise_former_owner(entry) -> bool:
	var character:String=app.session.own_id
	var replies:Array[Dictionary]=[]
	app.session.identity_status.connect(func(info:Dictionary):
		if info.get("operation") in ["owner_transfer","rotate"]:replies.append(info))
	if not await wait_for(func():return app.island_passport.get("members",[]).size()==2):return false
	var original_invite: String=app.passport_code.text if is_instance_valid(app.passport_code) else ""
	if not original_invite.begins_with("TI1."):return false
	var transfer:=app.modal.find_child("PassportTransferOwner",true,false) as Button
	if transfer==null:return false
	transfer.pressed.emit()
	if not await capture("handover-confirm"):return false
	var cancel:=app.modal.find_child("PassportTransferCancel",true,false) as Button
	if cancel==null:return false
	if capture_mode:
		var confirm_rect:=app.modal.find_child("PassportTransferConfirm",true,false) as Control
		var viewport_rect:=app.modal.find_child("ModalScroll",true,false) as Control
		if not viewport_rect.get_global_rect().encloses(cancel.get_global_rect()) or not viewport_rect.get_global_rect().encloses(confirm_rect.get_global_rect()):
			printerr("Transfer confirmation controls require scrolling")
			return false
	cancel.pressed.emit()
	if not app.island_passport.get("can_manage",false) or not replies.is_empty():return false
	if not is_instance_valid(app.passport_code) or app.passport_code.text!=original_invite:return false
	transfer=app.modal.find_child("PassportTransferOwner",true,false) as Button
	if transfer==null:return false
	transfer.pressed.emit()
	var confirm:=app.modal.find_child("PassportTransferConfirm",true,false) as Button
	if confirm==null:return false
	confirm.pressed.emit()
	if not await wait_for(func():return replies.any(func(info):return info.get("operation")=="owner_transfer" and info.get("ok"))):
		return false
	if app.island_passport.get("can_manage",true) or app.session.own_id!=character or is_instance_valid(app.passport_code):return false
	if not await capture("handover-former-owner"):return false
	app.session.request_invite_rotation()
	if not await wait_for(func():return replies.any(func(info):return info.get("operation")=="rotate" and not info.get("ok",true))):
		return false
	for attempt in 10:
		if await read_directory_role(entry,"member"):return true
		await create_timer(0.25).timeout
	return false

func run() -> void:
	fixture=JSON.parse_string(FileAccess.get_file_as_string(OS.get_cmdline_user_args()[0]))
	capture_mode=fixture.has("output")
	if capture_mode:
		var dimensions:String=fixture.size
		var sides:=dimensions.split("x")
		root.size=Vector2i(int(sides[0]),int(sides[1]))
	app=preload("res://main.tscn").instantiate()
	app.village_art_preview=true
	root.add_child(app)
	if (fixture.get("owner_transfer",false) or fixture.get("guest_visit",false)) and fixture.get("size","")=="1024x640":
		app.sound.preferred_text_scale=3
		app._apply_font_scale_tree()
	app._open_identity()
	var entry=app.identity_entry
	var joining_guest:bool=fixture.has("invitation_file")
	if not joining_guest and not await capture("login"):quit(1);return
	entry.api.text=fixture.api
	entry.account.text=fixture.account_id
	entry.credential.text=fixture.credential
	entry.login()
	if not await wait_for(func():return not entry.busy) or not entry.world_page.visible or not entry.credential.text.is_empty():
		printerr("Login control did not complete: ",entry.status.text)
		quit(1)
		return
	if joining_guest:
		entry.show_world_tab(true)
		entry.invitation_input.text=FileAccess.get_file_as_string(fixture.invitation_file)
		entry.resolve_invite()
		if not await wait_for(func():return not entry.busy and entry.chosen_world.get("world_id")==fixture.world):
			printerr("Invitation did not resolve: ",entry.status.text)
			quit(1)
			return
		if fixture.get("guest_visit",false):
			var join_button:=entry.world_detail.find_child("JoinSelectedWorld",true,false) as Button
			if join_button==null or join_button.text!="以訪客身分入島":
				printerr("Visitor invitation did not explain the join role")
				quit(1)
				return
		if not await capture("invite"):quit(1);return
		entry.world_detail.get_child(0).get_child(0).get_child(-1).pressed.emit()
		if not await wait_for(func():return app.playing and not app.island_passport.is_empty()) or app.island_passport.get("can_manage",false):
			printerr("Invited member could not join: ",entry.status.text)
			quit(1)
			return
		app._passport_menu()
		if is_instance_valid(app.passport_code):quit(1);return
		if fixture.get("guest_visit",false):
			if not await exercise_visitor(entry):
				printerr("Visitor permissions, social actions or live promotion failed")
				quit(1)
				return
			print("DIRECTORY_UI_VISITOR_PASS")
		else:
			FileAccess.open(fixture.member_ready,FileAccess.WRITE).store_string("joined")
		if fixture.get("owner_transfer",false):
			if not await exercise_successor(entry):
				printerr("The successor did not receive the island or its directory permissions")
				quit(1)
				return
			print("DIRECTORY_UI_SUCCESSOR_PASS")
		app.session.shutdown()
		app.queue_free()
		await process_frame
		print("DIRECTORY_UI_MEMBER_PASS")
		quit()
		return
	if not await wait_for(func():return not entry.busy and entry.world_cards.get_child_count()>0 and entry.world_cards.get_child(0) is PanelContainer):
		printerr("Published membership world did not appear")
		quit(1)
		return
	entry.world_cards.get_child(0).get_child(0).pressed.emit()
	if entry.chosen_world.get("world_id")!=fixture.world:
		printerr("Postcard did not select the published world")
		quit(1)
		return
	if not await capture("world"):quit(1);return
	entry.world_detail.get_child(0).get_child(0).get_child(-1).pressed.emit()
	if not await wait_for(func():return app.playing and not app.island_passport.is_empty()):
		printerr("Join control did not complete: ",entry.status.text)
		quit(1)
		return
	var previous_expiry:float=entry.expires
	entry.refresh_remaining=0.0
	if not await wait_for(func():return entry.expires>previous_expiry and not entry.busy):
		printerr("Live refresh did not extend the session")
		quit(1)
		return
	app._passport_menu()
	if not is_instance_valid(app.passport_code) or not app.passport_code.secret:
		printerr("Owner invitation control missing")
		quit(1)
		return
	if not await capture("passport"):quit(1);return
	if fixture.get("guest_visit",false):
		var guest_invite:=app.modal.find_child("PassportInviteVisitor",true,false) as Button
		if guest_invite==null:quit(1);return
		guest_invite.pressed.emit()
	else:app.session.request_invite_rotation()
	if not await wait_for(func():return not app.passport_code.text.is_empty()) or not app.passport_code.secret:
		printerr("Owner invitation rotation did not complete")
		quit(1)
		return
	var invitation:String=app.passport_code.text
	if not invitation.begins_with("TI1."):
		printerr("Published invitation did not contain a full address")
		quit(1)
		return
	FileAccess.open(fixture.invitation_output,FileAccess.WRITE).store_string(invitation)
	if not await wait_for(func():return FileAccess.file_exists(fixture.member_ready)):
		printerr("Invited client did not report admission")
		quit(1)
		return
	if fixture.get("guest_visit",false):
		if not await exercise_visitor_host(entry):
			printerr("Owner could not promote the visitor")
			quit(1)
			return
		print("DIRECTORY_UI_VISITOR_HOST_PASS")
	elif fixture.get("owner_transfer",false):
		if not await exercise_former_owner(entry):
			printerr("Owner handover, cancellation or former owner restriction failed")
			quit(1)
			return
		print("DIRECTORY_UI_FORMER_OWNER_PASS")
	else:
		app.session.request_invite_revocation()
		if not await wait_for(func():return app.passport_code.text.is_empty()):
			printerr("Owner invitation revocation did not complete")
			quit(1)
			return
	var revoked_token:String=entry.token
	entry.logout()
	if not await wait_for(func():return not entry.busy) or not entry.token.is_empty():
		printerr("Live logout did not clear the session")
		quit(1)
		return
	var revoked:Dictionary=await entry.request("/v1/refresh",{},revoked_token)
	if not revoked.get("expired",false):
		printerr("Logged-out session could still refresh")
		quit(1)
		return
	app.session.shutdown()
	app.queue_free()
	await process_frame
	print("IDENTITY_UI_NETWORK_PASS")
	quit()
