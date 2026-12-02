extends "res://tests/test_tool_action_session.gd"
## Three loopback WebSocket clients. The returning resident uses the real game scene.
## The fixture leaves one wood to donate and one watered radish to finish growing.

const GameScene=preload("res://main.tscn")
var digest_app
var capture_path:=""

func seed_fixture()->bool:
	folder=OS.get_environment("TEMP").path_join("return-digest-%s"%Crypto.new().generate_random_bytes(8).hex_encode())
	if DirAccess.make_dir_recursive_absolute(folder)!=OK:return false
	save_path=folder.path_join("world.json")
	var world:=World.new()
	world.save_path=save_path
	world.state.board=true
	world.state.chapter_one.shipped=true
	var bridge=World.STONE_WORKSHOP
	world.state[bridge.PROJECT_KEY]={"foundations":bridge.FOUNDATIONS_NEEDED,"wood":bridge.WOOD_NEEDED-1,
		"rope":bridge.ROPE_NEEDED,"done":false}
	for token:String in [ALPHA,BETA,GAMMA]:world.add_player(token,token)
	var board_position:=Vector2(bridge.BOARD_CELL)+Vector2(0.5,1.5)
	world.state.players[BETA].x=board_position.x
	world.state.players[BETA].y=board_position.y
	world.state.crops[World.key(PLOT)]={"owner":ALPHA,"kind":"radish","growth":World.CROPS.radish.time-60.0,"remaining":1,"wet":true}
	world.active_tokens.clear()
	return world.save() and Schema.validate(world.state,World.CROPS,World.BUILD,World.RECIPES,World.SIZE,World.TREE_TIME)

func join_digest(port:int,busy:=false)->Client:
	var c:=Client.new()
	serial+=1
	digest_app=GameScene.instantiate()
	digest_app.name="Digest%d"%serial
	digest_app.village_art_preview=true
	digest_app.settings_path=folder.path_join("digest-settings.cfg")
	set_multiplayer(SceneMultiplayer.new(),NodePath("/root/"+str(digest_app.name)))
	root.add_child(digest_app)
	digest_app.set_process(false)
	digest_app.blueprint_join_scope="join:return-digest-fixture"
	digest_app.sound.preferred_text_scale=3
	digest_app._apply_font_scale_tree()
	root.size=Vector2i(1024,640)
	c.branch=digest_app
	c.session=digest_app.session
	c.token=ALPHA
	c.session.profile.token=ALPHA
	c.session.notice.connect(c.on_notice)
	c.session.changed.connect(c.on_changed)
	clients.append(c)
	if busy:digest_app._open_modal("測試中的畫面")
	if c.session.join("ws://127.0.0.1:%d"%port,port,"回島旅人",KEY)!=OK:return c
	await wait_until(func():return joined(c) and digest_app.playing,8.0)
	return c

func digest_open()->bool:
	return is_instance_valid(digest_app.modal) and digest_app.modal.has_meta("live_return_news")

func button_named(caption:String)->Button:
	if not is_instance_valid(digest_app.modal):return null
	for node:Node in digest_app.modal.find_children("*","Button",true,false):
		if node.text==caption and node.is_visible_in_tree():return node
	return null

func tap(caption:String)->bool:
	var button:=button_named(caption)
	expect(button!=null and not button.disabled,"Can use "+caption)
	if button==null or button.disabled:return false
	button.pressed.emit()
	await process_frame
	return true

func capture_digest(path:String)->void:
	if path.is_empty() or DisplayServer.get_name()=="headless":return
	await pause(0.25)
	await RenderingServer.frame_post_draw
	expect(root.get_texture().get_image().save_png(path)==OK,"Capture the visible returning-player digest")

func scenario()->bool:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture="):capture_path=arg.trim_prefix("--capture=")
	var seeded:=seed_fixture()
	expect(seeded,"Isolated save starts with one unfinished bridge and one growing crop")
	if not seeded:return false
	var port:=start_server()
	expect(port>0,"Loopback WebSocket server starts")
	if port==0:return false
	alpha=await join("before",ALPHA,port)
	beta=await join("builder",BETA,port)
	gamma=await join("friend",GAMMA,port)
	if not (joined(alpha) and joined(beta) and joined(gamma)):return false
	expect(int(alpha.session.snapshot.own_crop_summary.growing)==1,"The resident sees an unready crop before leaving")
	await leave(alpha)
	if not await wait_until(func():return not server.peers.values().has(ALPHA),5.0):return false
	var donation:=await act(beta,World.STONE_WORKSHOP.DONATE_ACTION,World.STONE_WORKSHOP.BOARD_CELL)
	expect(donation.ok and World.STONE_WORKSHOP.bridge_open(server.world.state),"Friend completes the bridge while the resident is offline")
	var note:=await act(beta,"news_note",Vector2i.ZERO,"橋修好了，回來一起去河邊。")
	expect(note.ok,"Friend leaves a note while the resident is offline")
	server.world.step(61.0,true)
	expect(int(server.world.own_crop_summary(ALPHA).ready)==1,"The offline resident's watered crop matures while the room is occupied")

	alpha=await join_digest(port)
	if not await wait_until(digest_open,6.0):return false
	var modal:Control=digest_app.modal
	var rows:Dictionary=modal.get_meta("live_return_news")
	expect(rows.projects.text.contains("河灣橋") and rows.notes.text.contains("1 則未讀") and rows.crops.text.contains("1 格可收成"),
		"Welcome digest opens on real rejoin and shows the offline changes")
	note=await act(gamma,"news_note",Vector2i.ZERO,"也幫你把路標留好了。")
	expect(note.ok and digest_app.modal==modal and rows.notes.text.contains("2 則未讀"),"A live WebSocket note updates the original digest in place")
	await capture_digest(capture_path)
	var full_height:=modal.size.y

	if not await tap("讀留言") or not await tap("將這批留言標為已讀"):return false
	var notes_cleared:=func():return int(alpha.session.snapshot.island_news.notes_unread)==0
	expect(await wait_until(notes_cleared,5.0),"The note acknowledgment arrives from the server")
	expect(int(beta.session.snapshot.island_news.notes_unread)==2,"The other resident's note count is independent")
	if not await tap("返回回島近況") or not await tap("島嶼近況") or not await tap("公共工程標為已讀"):return false
	var bridge_seen:=func():return (int(alpha.session.snapshot.island_news.seen)&1)!=0
	expect(await wait_until(bridge_seen,5.0),"The public-project acknowledgment arrives from the server")
	if not await tap("返回回島近況"):return false
	rows=digest_app.modal.get_meta("live_return_news")
	expect(not rows.projects.visible and not rows.notes.visible and rows.crops.text.contains("1 格可收成"),
		"The digest retains the crop after clearing both notices")

	await teardown()
	port=start_server()
	expect(port>0,"Server restarts with the same save")
	if port==0:return false
	alpha=await join_digest(port,true)
	beta=await join("builder-after",BETA,port)
	expect(digest_app.return_news_pending and not digest_open(),"The automatic summary waits while another page is open")
	digest_app._close_modal()
	if not await wait_until(digest_open,6.0) or not joined(beta):return false
	rows=digest_app.modal.get_meta("live_return_news")
	expect(not rows.projects.visible and not rows.notes.visible and rows.crops.text.contains("1 格可收成"),
		"Fresh client and restarted server retain the crop and the returning reader's acknowledgments")
	expect(int(beta.session.snapshot.island_news.notes_unread)==2 and (int(beta.session.snapshot.island_news.seen)&1)==0,
		"Other resident still has both notes and the newly completed bridge unread after restart")
	digest_app._close_modal()
	digest_app._journal()
	if not await tap("島嶼近況") or not await tap("回島摘要"):return false
	if not digest_open():return false
	rows=digest_app.modal.get_meta("live_return_news")
	expect(rows.crops.text.contains("1 格可收成"),"The journal reopens the summary using the current state")
	expect(await wait_until(func():return digest_app.modal.size.y<full_height,2.0),"The summary fits to the remaining visible rows")
	if not capture_path.is_empty():await capture_digest(capture_path.get_basename()+"-journal.png")
	if not await tap("返回島嶼近況"):return false
	expect(digest_app.modal.has_meta("live_island_news") and not digest_app.return_news_pending,"Manual return restores the news page without requeuing the popup")
	return true
