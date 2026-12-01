extends SceneTree
## Uses a private island and simulated pad events. Starting position and the
## starting harvest and empty-wallet scenario are fixtures. Both transactions
## run through the live Session.

const World=preload("res://scripts/world.gd")
const STALL:=Vector2i(43,29)
var checks:=0
var failures:=0
var app

func _initialize()->void:
	create_timer(55.0).timeout.connect(func():quit(2))
	run.call_deferred()

func expect(condition:bool,description:String)->bool:
	checks+=1
	if not condition:
		failures+=1
		push_error(description)
	return condition

func settle(frames:=3)->void:
	for i in frames:await process_frame

func tap(index:JoyButton)->void:
	for pressed in [true,false]:
		var event:=InputEventJoypadButton.new()
		event.button_index=index
		event.pressed=pressed
		event.pressure=1.0 if pressed else 0.0
		root.push_input(event)
	await settle()
	var focus:=root.gui_get_focus_owner()
	print("STALL_PAD %s focus=%s"%[index,focus.name if focus else "none"])

func run()->void:
	app=load("res://main.tscn").instantiate()
	root.add_child(app)
	await settle()
	if not expect(app.session.host(0,"種子攤測試","user://stall-controller-%d.json"%OS.get_process_id())==OK,"Private world opens"):
		finish()
		return
	app.session.set_physics_process(false)
	app.WanganUI.dismiss(app)
	if is_instance_valid(app.modal):app._close_modal()
	app.sound.preferred_text_scale=3
	app._apply_font_scale_tree()
	var world:World=app.session.world
	var token:String=app.session.profile.token
	var person:Dictionary=world.state.players[token]
	# Fixture: put the new resident next to the shop. Purchases use real inputs.
	person.x=float(STALL.x)+0.5
	person.y=float(STALL.y)+1.5
	app.session._send_snapshot(1)
	await settle(8)
	await tap(JOY_BUTTON_A)
	if not expect(is_instance_valid(app.modal) and app.modal.has_meta("shop_catalog"),"A beside the counter opens the shop"):
		finish()
		return
	var offer:=app.modal.find_child("StallOffer",true,false) as Button
	if not expect(offer!=null and not offer.disabled,"The initial radish offer can be bought"):
		finish()
		return
	var hint:=app.modal.find_child("StallPadHint",true,false) as Label
	expect(hint!=null and hint.is_visible_in_tree(),"The shortcut is explained when opened with a pad")
	app._refresh_hud()
	expect(app.view.hide_interaction_prompt,"The open shop suppresses the world interaction key prompt")
	var before:Dictionary=person.inventory.duplicate(true)
	var coins:=int(person.coins)
	await tap(JOY_BUTTON_X)
	if expect(root.gui_get_focus_owner()==offer,"X takes focus directly to the current offer"):
		expect(coins==int(person.coins) and before==person.inventory,"Focus shortcut spends nothing")
		var outer:=app.modal.find_child("ModalScroll",true,false) as ScrollContainer
		expect(outer!=null and outer.get_global_rect().grow(1).encloses(offer.get_global_rect()),"Current offer is fully visible without scrolling")
		for arg:String in OS.get_cmdline_user_args():
			if not arg.begins_with("--stall-preview="):continue
			await RenderingServer.frame_post_draw
			expect(root.get_texture().get_image().save_png(arg.trim_prefix("--stall-preview="))==OK,"Capture the active purchase button")
		await tap(JOY_BUTTON_A)
		var expected:=before.duplicate(true)
		expected.radish_seed=int(expected.get("radish_seed",0))+1
		expect(person.inventory==expected and int(person.coins)==coins-int(World.CROPS.radish.seed_price),"A buys exactly one selected seed for its published cost")
		person.inventory.radish_seed=World.ITEM_CATALOG.saved_count_limit("radish_seed")
		app.session._send_snapshot(1)
		app.life_panels.refresh(app)
		expect(offer.disabled and offer.text=="背包已達上限","A full bag disables the sale and explains the limit")
		person.inventory.radish_seed=expected.radish_seed
		app.session._send_snapshot(1)
	await tap(JOY_BUTTON_B)
	expect(not is_instance_valid(app.modal),"B leaves the shop")
	app._refresh_hud()
	expect(not app.view.hide_interaction_prompt,"Closing the shop restores the world interaction prompt")
	await verify_sell(person)
	person.coins=0
	app.session._send_snapshot(1)
	await settle()
	await tap(JOY_BUTTON_A)
	if expect(is_instance_valid(app.modal) and app.modal.has_meta("shop_catalog"),"A reopens the shop"):
		offer=app.modal.find_child("StallOffer",true,false) as Button
		expect(offer!=null and offer.disabled,"The offer is disabled with an empty wallet")
		before=person.inventory.duplicate(true)
		var focus:=root.gui_get_focus_owner()
		await tap(JOY_BUTTON_X)
		expect(root.gui_get_focus_owner()==focus and person.inventory==before and int(person.coins)==0,"X leaves focus and stock alone when the purchase is unavailable")
		await tap(JOY_BUTTON_B)
	person.coins=100
	person.inventory.lettuce_seed=0
	app.session._send_snapshot(1)
	app.crop="lettuce"
	app._select_tool("seed")
	await tap(JOY_BUTTON_A)
	if is_instance_valid(app.modal):
		var lettuce:=app.modal.find_child("StallBuy_lettuce",true,false) as Button
		expect(lettuce!=null and lettuce.button_pressed,"The stand opens on the equipped crop when restocking")
		await tap(JOY_BUTTON_B)
	else:expect(false,"The seed stand opens from the equipped planting tool")
	finish()

func verify_sell(person:Dictionary)->void:
	person.inventory.radish=2
	person.inventory.wheat=3
	app.session._send_snapshot(1)
	await settle()
	await tap(JOY_BUTTON_A)
	if not expect(is_instance_valid(app.modal) and app.modal.has_meta("shop_catalog"),"A opens the counter for selling"):return
	var sell:=app.modal.find_child("StallSellTab",true,false) as Button
	await tap(JOY_BUTTON_DPAD_DOWN)
	await tap(JOY_BUTTON_DPAD_RIGHT)
	if not expect(sell!=null and root.gui_get_focus_owner()==sell,"The D-pad reaches the sell tab"):
		await tap(JOY_BUTTON_B)
		return
	var before:Dictionary=person.inventory.duplicate(true)
	var coins:=int(person.coins)
	await tap(JOY_BUTTON_A)
	var offer:=app.modal.find_child("StallOffer",true,false) as Button
	var price:=int(World.CROPS.radish.price)*int(before.radish)
	expect(sell.button_pressed and offer!=null and not offer.disabled and offer.text.contains("出售全部 2 件") and offer.text.contains("%d 鈴幣"%price),"The selection shows the exact radish quantity and total")
	await tap(JOY_BUTTON_X)
	if expect(offer!=null and root.gui_get_focus_owner()==offer,"X focuses the selected sale"):
		expect(person.inventory==before and int(person.coins)==coins,"X only moves focus before a sale")
		for arg:String in OS.get_cmdline_user_args():
			if not arg.begins_with("--stall-sell-preview="):continue
			await RenderingServer.frame_post_draw
			expect(root.get_texture().get_image().save_png(arg.trim_prefix("--stall-sell-preview="))==OK,"Capture the selected sale")
		await tap(JOY_BUTTON_A)
		var expected:=before.duplicate(true)
		expected.radish=0
		expect(person.inventory==expected and int(person.coins)==coins+price,"A sells the chosen radishes once and preserves every other item")
		await create_timer(0.25).timeout
		expect(offer.disabled,"Sold-out selection disables the offer")
		var previous_focus:=root.gui_get_focus_owner()
		expect(previous_focus!=null and previous_focus.name=="StallSell_radish","After selling the pad focus returns to the sold item")
		await tap(JOY_BUTTON_X)
		expect(root.gui_get_focus_owner()==previous_focus and person.inventory==expected and int(person.coins)==coins+price,"X leaves a sold-out offering disabled without affecting the bag")
		await tap(JOY_BUTTON_DPAD_RIGHT)
		await tap(JOY_BUTTON_DPAD_RIGHT)
		var next_item:=root.gui_get_focus_owner()
		if expect(next_item!=null and next_item.name=="StallSell_wheat","The D-pad reaches wheat from the sold item"):
			await tap(JOY_BUTTON_A)
			await tap(JOY_BUTTON_X)
			expect(root.gui_get_focus_owner()==offer and offer.text.contains("出售全部 3 件"),"A selects wheat and X focuses the wheat offer")
			expect(person.inventory==expected and int(person.coins)==coins+price,"Selecting the next offer keeps the wheat until confirmation")
	await tap(JOY_BUTTON_B)
	expect(not is_instance_valid(app.modal),"B leaves the sell page")
	expect(int(person.inventory.wheat)==3,"Closing the next offer preserves the wheat")

func finish()->void:
	app.session.shutdown()
	app.queue_free()
	await settle(2)
	print("STALL_CONTROLLER_TESTS checks=%d failures=%d"%[checks,failures])
	quit(int(failures>0))
