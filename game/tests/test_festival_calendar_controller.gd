extends SceneTree
## T074/T092: controller (D-pad / A / B) flow through the pocket festival calendar.
## Everything is driven by simulated joypad buttons pushed to the root viewport; grab_focus() is never
## used to move between steps. One mouse click and one Esc key prove those inputs are unchanged.
## Fixture: an in-memory World (no save file); settings and the festival-notice file live in TEMP.
## Run: Godot --headless --path game --script res://tests/test_festival_calendar_controller.gd -- --village-art-preview
const World=preload("res://scripts/world.gd")
const Board=preload("res://scripts/life_ui_tasks.gd")
const CalendarUI=preload("res://scripts/festival_calendar_ui.gd")
const Yuanli=World.YUANLI_DAY
const FEEDBACK:="十字鍵選擇 · A 確認 · B 回到島上"
const STRIP_DAYS:=14
const AUTUMN_ROWS:=11

var app
var world:World
var pid:="calendar-qa"
var checks:=0
var failures:=0
var output:=""
var settings:=""
var finished:=false
var tag:=""

func _initialize()->void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--qa-output="):output=arg.trim_prefix("--qa-output=")
	create_timer(100.0).timeout.connect(func():
		print("FESTIVAL_CALENDAR_CONTROLLER watchdog expired at checks=%d failures=%d"%[checks,failures])
		quit(2))
	run.call_deferred()

func run()->void:
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	if not output.is_empty():DirAccess.make_dir_recursive_absolute(output)
	var stamp:="%d"%Time.get_ticks_usec()
	settings=OS.get_environment("TEMP").path_join("festival-calendar-controller-%s.cfg"%stamp)
	app=preload("res://main.tscn").instantiate()
	app.village_art_preview=true
	app.settings_path=settings
	root.add_child(app)
	app.set_process(false)
	app.session.set_physics_process(false)
	world=World.new()
	world.add_player(pid,"試玩島民")
	world.state.board=true
	world.state.picnic=true
	var spot:=Vector2(Board.BOARD_CELL)+Vector2(0.5,1.5)
	world.state.players[pid].x=spot.x
	world.state.players[pid].y=spot.y
	app.session.world=world
	app.session.peers={1:pid}
	app.session._send_snapshot(1)
	app.playing=true
	app.menu.hide()
	app.hud.show()
	app._controller_connection_changed(0,true)
	app.sound.preferred_text_scale=3
	app._apply_font_scale_tree()
	expect(app.font_scale_factor()==1.25,"text scale is 125%")
	var extents:Array[Vector2i]=[Vector2i(1024,640),Vector2i(1280,800)]
	for extent in extents:
		root.size=extent
		tag="%dx%d"%[extent.x,extent.y]
		await settle()
		await home_flows()
	await regional_flows(extents)
	finish()

func home_flows()->void:
	world.state.picnic=true
	set_time(8,630.0)
	await refresh()
	await close_island()
	if not await open_calendar("open"):
		await close_island()
		return
	await shot("calendar")
	await check_strip()
	await check_tabs()
	await check_autumn()
	await check_winter()
	await check_origins()
	await check_description()
	await close_island()
	await check_locked()
	await check_preservation()

# ------------------------------------------------------------------ fixture --

func set_time(day:int,minute:float)->void:
	world.state.time=float(day)*World.WEATHER.DAY_SECONDS+minute

func refresh()->void:
	app.session._send_snapshot(1)
	await settle()

func wealth()->String:
	var person:Dictionary=world.state.players[pid]
	return var_to_str([person.get("coins"),person.get("inventory").duplicate(true),world.player_region(pid)])

func finish()->void:
	if finished:return
	finished=true
	var notices:=""
	if is_instance_valid(app):
		notices=app._festival_notice_path()
		app.session.world=null
		app.queue_free()
	await settle()
	for path:String in [settings,notices,settings.get_basename()+"-avatar.cfg"]:
		if not path.is_empty() and FileAccess.file_exists(path):DirAccess.remove_absolute(path)
	print("FESTIVAL_CALENDAR_CONTROLLER checks=%d failures=%d"%[checks,failures])
	quit(int(failures>0 or checks==0))

# -------------------------------------------------------------------- input --

func tap(button:JoyButton)->void:
	for pressed in [true,false]:
		var event:=InputEventJoypadButton.new()
		event.button_index=button
		event.pressed=pressed
		event.pressure=1.0 if pressed else 0.0
		root.push_input(event)
	await settle()

func key(code:Key)->void:
	for pressed in [true,false]:
		var event:=InputEventKey.new()
		event.keycode=code
		event.physical_keycode=code
		event.pressed=pressed
		root.push_input(event)
	await settle()

func mouse_click(control:Control)->void:
	var at:=control.get_global_rect().get_center()
	var move:=InputEventMouseMotion.new()
	move.position=at
	move.global_position=at
	root.push_input(move)
	for pressed in [true,false]:
		var click:=InputEventMouseButton.new()
		click.button_index=MOUSE_BUTTON_LEFT
		click.pressed=pressed
		click.position=at
		click.global_position=at
		root.push_input(click)
	await settle()

func settle()->void:
	for frame in 3:await process_frame

func expect(condition:bool,message:String)->bool:
	checks+=1
	if not condition:
		failures+=1
		push_error(message+" "+tag)
		print("FAIL "+message+" "+tag)
	return condition

func skip(reason:String)->void:
	print("SKIP: "+reason+" "+tag)
	expect(true,"skipped: "+reason)

func shot(name:String)->void:
	if output.is_empty() or DisplayServer.get_name()=="headless":return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(output.path_join("controller-%s-%s.png"%[tag,name]))

# ------------------------------------------------------------------ helpers --

func ctl(id:String)->Control:
	return app.modal.find_child(id,true,false) as Control if is_instance_valid(app.modal) else null

func focus_name()->String:
	var holder:=root.gui_get_focus_owner()
	return str(holder.name) if holder!=null else ""

func in_modal()->bool:
	var holder:=root.gui_get_focus_owner()
	return holder!=null and is_instance_valid(app.modal) and app.modal.is_ancestor_of(holder)

func named(wanted:String)->Callable:
	return func(value:String)->bool:return value==wanted

func prefixed(start:String)->Callable:
	return func(value:String)->bool:return value.begins_with(start)

func calendar_open()->bool:
	return is_instance_valid(app.modal) and str(app.modal.get_meta("life_modal_layout",""))==CalendarUI.LAYOUT

func meta_tab()->int:
	return int(app.modal.get_meta("fc_tab",-1)) if is_instance_valid(app.modal) else -1

func meta_sel()->String:
	return str(app.modal.get_meta("fc_sel","")) if is_instance_valid(app.modal) else ""

## Press one direction until the focused control's name satisfies pred. Bounded; stops when focus stops changing.
func seek(direction:JoyButton,pred:Callable,limit:int)->bool:
	for step in limit:
		if pred.call(focus_name()):return true
		var before:=root.gui_get_focus_owner()
		await tap(direction)
		if root.gui_get_focus_owner()==before:break
	return pred.call(focus_name())

func close_island()->void:
	for attempt in 5:
		if not is_instance_valid(app.modal):return
		await tap(JOY_BUTTON_B)
	if is_instance_valid(app.modal):
		app._close_modal()
		await settle()

## Island -> A opens the board -> D-pad down to FestivalCalendarLink -> A.
func open_calendar(label:String)->bool:
	await tap(JOY_BUTTON_A)
	var board:Control=app.modal
	if not expect(board!=null and str(board.get_meta("life_modal_layout",""))=="community_board",label+": A opens the board at the island"):
		return false
	await seek(JOY_BUTTON_DPAD_DOWN,named(CalendarUI.LINK),48)
	if not expect(focus_name()==CalendarUI.LINK,label+": D-pad down reaches FestivalCalendarLink"):
		return false
	await tap(JOY_BUTTON_A)
	if not expect(calendar_open(),label+": A on the link opens the calendar"):
		return false
	expect(in_modal(),label+": focus is inside the calendar")
	return true

func select_tab(index:int)->bool:
	if not focus_name().begins_with("CalendarTab"):
		await seek(JOY_BUTTON_DPAD_UP,prefixed("CalendarTab"),30)
	if not focus_name().begins_with("CalendarTab"):return false
	await seek(JOY_BUTTON_DPAD_RIGHT,named("CalendarTab%d"%index),6)
	if focus_name()!="CalendarTab%d"%index:return false
	await tap(JOY_BUTTON_A)
	return meta_tab()==index

func pick_row(id:String)->bool:
	var wanted:="CalendarRow_"+id
	if not focus_name().begins_with("CalendarRow_"):
		await seek(JOY_BUTTON_DPAD_DOWN,prefixed("CalendarRow_"),4)
	if focus_name()!=wanted:await seek(JOY_BUTTON_DPAD_DOWN,named(wanted),20)
	if focus_name()!=wanted:await seek(JOY_BUTTON_DPAD_UP,named(wanted),20)
	if focus_name()!=wanted:return false
	await tap(JOY_BUTTON_A)
	return meta_sel()==id

func row_buttons()->Array[Button]:
	var out:Array[Button]=[]
	var rows:=ctl("CalendarRows")
	if rows==null:return out
	for child in rows.get_children():
		if child.get_child_count()>0 and child.get_child(0) is Button:out.append(child.get_child(0) as Button)
	return out

# ------------------------------------------------------------- 1/2: strip ----

func check_strip()->void:
	var label:="strip "+tag
	expect(app.modal_feedback.text==FEEDBACK,label+": footer teaches the D-pad hints")
	if not expect(await seek(JOY_BUTTON_DPAD_UP,prefixed("CalendarDay"),30),label+": D-pad up from the row reaches the strip"):
		return
	await seek(JOY_BUTTON_DPAD_LEFT,named("CalendarDay1"),STRIP_DAYS+2)
	if not expect(focus_name()=="CalendarDay1",label+": left reaches day 1"):return
	await tap(JOY_BUTTON_DPAD_LEFT)
	expect(focus_name()=="CalendarDay1",label+": left clamps at day 1")
	var modal_rect:Rect2=app.modal.get_global_rect().grow(0.5)
	var card:=ctl("CalendarStripCard")
	var card_rect:Rect2=card.get_global_rect().grow(0.5) if card!=null else modal_rect
	for day in range(1,STRIP_DAYS+1):
		if not expect(focus_name()=="CalendarDay%d"%day,label+": right visits day %d"%day):break
		var holder:=root.gui_get_focus_owner() as Control
		expect(holder.is_visible_in_tree() and modal_rect.encloses(holder.get_global_rect()) and card_rect.encloses(holder.get_global_rect()),
			label+": day %d is visible inside the modal and strip"%day)
		if day<STRIP_DAYS:await tap(JOY_BUTTON_DPAD_RIGHT)
	await tap(JOY_BUTTON_DPAD_RIGHT)
	expect(focus_name()=="CalendarDay%d"%STRIP_DAYS,label+": right clamps at day 14")

# -------------------------------------------------------------- 3: tabs ------

func check_tabs()->void:
	var label:="tabs "+tag
	if not expect(await seek(JOY_BUTTON_DPAD_UP,prefixed("CalendarTab"),6),label+": up from the strip reaches a tab"):return
	await select_tab(0)
	await tap(JOY_BUTTON_DPAD_LEFT)
	expect(focus_name()=="CalendarTab4",label+": left from tab 0 wraps to tab 4")
	await tap(JOY_BUTTON_DPAD_RIGHT)
	expect(focus_name()=="CalendarTab0",label+": right from tab 4 wraps to tab 0")
	for index in 5:
		var switched:=await select_tab(index)
		if not expect(switched,label+": D-pad + A switches to tab %d (fc_tab=%d)"%[index,meta_tab()]):break
		expect(in_modal() and focus_name()=="CalendarTab%d"%index,label+": focus stays on tab %d after the render"%index)
		var strip:=ctl("CalendarStripCard")
		expect(strip!=null and strip.visible==(index!=CalendarUI.LOCAL_TAB),label+": strip is hidden only on the local tab (tab %d)"%index)
		await tap(JOY_BUTTON_DPAD_DOWN)
		if index!=CalendarUI.LOCAL_TAB:
			expect(focus_name().begins_with("CalendarDay"),label+": down from tab %d reaches the strip"%index)
		else:
			expect(focus_name().begins_with("CalendarRow_"),label+": down from the local tab reaches a row (%s)"%focus_name())
		await tap(JOY_BUTTON_DPAD_UP)
		expect(focus_name()=="CalendarTab%d"%index,label+": up returns to the selected tab %d"%index)

# --------------------------------------------------------- 4: autumn rows ----

func check_autumn()->void:
	var label:="autumn "+tag
	if not expect(await select_tab(2),label+": autumn tab selected"):return
	await seek(JOY_BUTTON_DPAD_DOWN,prefixed("CalendarRow_"),4)
	var rows:=row_buttons()
	if not expect(rows.size()==AUTUMN_ROWS,label+": autumn lists %d rows (%d)"%[AUTUMN_ROWS,rows.size()]):return
	var names:Array[String]=[]
	for row in rows:names.append(str(row.name))
	expect(names.has("CalendarRow_yuanli_weaving_day"),label+": the Yuanli row exists")
	expect(names.has("CalendarRow_sanyi_wood_grain_day"),label+": the Sanyi row exists")
	for attempt in rows.size()+2:
		if focus_name()==names[0]:break
		var before:=root.gui_get_focus_owner()
		await tap(JOY_BUTTON_DPAD_UP)
		if root.gui_get_focus_owner()==before or not focus_name().begins_with("CalendarRow_"):break
	if not expect(focus_name()==names[0],label+": D-pad up reaches the first row"):return
	var scroll:=ctl("CalendarListScroll") as ScrollContainer
	for index in names.size():
		if not expect(focus_name()==names[index],label+": D-pad down visits %s in order (got %s)"%[names[index],focus_name()]):break
		var holder:=root.gui_get_focus_owner() as Control
		expect(scroll!=null and scroll.get_global_rect().grow(0.5).encloses(holder.get_global_rect()),
			label+": %s is inside the list scroll (scroll_vertical=%d)"%[names[index],scroll.scroll_vertical if scroll!=null else -1])
		if index<names.size()-1:await tap(JOY_BUTTON_DPAD_DOWN)
	await tap(JOY_BUTTON_DPAD_DOWN)
	expect(focus_name()==names[names.size()-1],label+": down from the last row stays")
	await seek(JOY_BUTTON_DPAD_UP,named("CalendarRow_yuanli_weaving_day"),AUTUMN_ROWS+2)
	expect(focus_name()=="CalendarRow_yuanli_weaving_day",label+": D-pad reaches the Yuanli row")
	await tap(JOY_BUTTON_A)
	expect(meta_sel()=="yuanli_weaving_day",label+": A selects the Yuanli festival (fc_sel=%s)"%meta_sel())
	await shot("autumn")

# --------------------------------------------------------- 5: winter row -----

func check_winter()->void:
	var label:="winter "+tag
	if not expect(await select_tab(3),label+": winter tab selected"):return
	expect(await pick_row("haikou_wind_night"),label+": D-pad + A selects the Haikou wind night (fc_sel=%s)"%meta_sel())

# ------------------------------------------------------ 6: origin return ----

func reach_action(action:String)->bool:
	await seek(JOY_BUTTON_DPAD_RIGHT,named(action),4)
	return focus_name()==action

## Open an action from a selected row, then B must restore the calendar, selection and focused action.
func origin_case(label:String,tab:int,id:String,action:String,opened:Callable,optional:=false)->void:
	if not calendar_open():
		expect(false,label+": the calendar is open before the flow")
		return
	if not await select_tab(tab) or not await pick_row(id):
		expect(false,label+": row %s selectable"%id)
		return
	if not await reach_action(action):
		if optional:skip("%s has no %s in this fixture"%[id,action])
		else:expect(false,label+": D-pad right from the row reaches %s (focus %s)"%[action,focus_name()])
		return
	var before_wealth:=wealth()
	await tap(JOY_BUTTON_A)
	expect(not calendar_open() and bool(opened.call()),label+": A on %s opens its page"%action)
	await tap(JOY_BUTTON_B)
	if not expect(calendar_open(),label+": B returns to the calendar"):
		await close_island()
		return
	expect(meta_tab()==tab and meta_sel()==id,label+": tab/selection restored (tab=%d sel=%s)"%[meta_tab(),meta_sel()])
	expect(in_modal() and focus_name()==action,label+": focus returns to %s (got %s)"%[action,focus_name()])
	expect(wealth()==before_wealth,label+": no fare, region or inventory change")

func check_origins()->void:
	var label:="origin "+tag
	var letter_open:=func()->bool:return ctl("FestivalLetterPaper")!=null
	var map_open:=func()->bool:return is_instance_valid(app.map_view) and is_instance_valid(app.modal) and str(app.modal.get_meta("life_modal_layout",""))=="island_map"
	var guide_open:=func()->bool:return ctl("HuazhaiCalendarDetails")!=null or ctl("FestivalCalendarStatus")!=null
	var ticket_open:=func()->bool:return is_instance_valid(app.modal) and app.modal.has_meta("travel_body") and ctl("TravelDepart")!=null
	await origin_case(label+" letter",0,"huazhai","CalendarLetter",letter_open)
	await origin_case(label+" map route",0,"huazhai","CalendarRoute",map_open)
	await origin_case(label+" guide",0,"huazhai","CalendarGuide",guide_open)
	# Remote route: Lanyang from the island opens the travel ticket; TravelDepart is never pressed.
	await origin_case(label+" ticket",1,"dragon_boat","CalendarRoute",ticket_open,true)

# ----------------------------------------------------- 8: description scroll --

func check_description()->void:
	var label:="description "+tag
	if not calendar_open():
		expect(false,label+": calendar open")
		return
	if not await select_tab(0) or not await pick_row("huazhai"):
		expect(false,label+": Huazhai row selectable")
		return
	var scroll:=ctl("CalendarDescription") as ScrollContainer
	if scroll==null:
		skip("unlocked Huazhai has no CalendarDescription")
		return
	await seek(JOY_BUTTON_DPAD_RIGHT,prefixed("CalendarLetter"),1)
	var guided:=focus_name().begins_with("CalendarLetter") or focus_name()=="CalendarRoute" or focus_name()=="CalendarGuide"
	if not guided:await seek(JOY_BUTTON_DPAD_RIGHT,named("CalendarRoute"),3)
	await tap(JOY_BUTTON_DPAD_DOWN)
	if not expect(focus_name()=="CalendarDescription",label+": down from the action reaches the description (got %s)"%focus_name()):return
	var bar:=scroll.get_v_scroll_bar()
	if bar.max_value-bar.page>1.0:
		var top:=scroll.scroll_vertical
		await tap(JOY_BUTTON_DPAD_DOWN)
		expect(scroll.scroll_vertical>top and focus_name()=="CalendarDescription",label+": D-pad down scrolls the description (%d -> %d)"%[top,scroll.scroll_vertical])
		await tap(JOY_BUTTON_DPAD_UP)
		expect(scroll.scroll_vertical==top and focus_name()=="CalendarDescription",label+": D-pad up scrolls back to the top")
	else:
		skip("Huazhai description has no overflow at this extent, scroll not exercisable")
	await tap(JOY_BUTTON_DPAD_UP)
	expect(focus_name()!="CalendarDescription" and in_modal(),label+": up from the top leaves the description (%s)"%focus_name())
	await tap(JOY_BUTTON_DPAD_DOWN)
	if focus_name()=="CalendarDescription":
		await tap(JOY_BUTTON_DPAD_LEFT)
		expect(focus_name()=="CalendarRow_huazhai",label+": left from the description returns to the row (%s)"%focus_name())
	else:
		expect(false,label+": down returns to the description (%s)"%focus_name())

# ------------------------------------------------------------ 7: locked ------

func check_locked()->void:
	var label:="locked "+tag
	world.state.picnic=false
	set_time(2,600.0)
	await refresh()
	if not await open_calendar(label):
		await close_island()
		world.state.picnic=true
		return
	if not await select_tab(0):
		expect(false,label+": spring tab selectable")
	var locked_id:=""
	for row in row_buttons():
		var chip:Label=null
		if row.get_parent().get_child_count()>1:chip=row.get_parent().get_child(1) as Label
		if chip!=null and chip.text==str(CalendarUI.PHASE_TEXT["locked"]):
			locked_id=str(row.name).trim_prefix("CalendarRow_")
			break
	if locked_id.is_empty():
		skip("no locked row on the spring tab with picnic=false")
	elif expect(await pick_row(locked_id),label+": the locked row is reachable and selectable by D-pad"):
		var status:=ctl("CalendarDetailStatus") as Label
		expect(status!=null and status.text.contains("未解鎖"),label+": the detail says 未解鎖")
		expect(ctl("CalendarRoute")==null and ctl("CalendarGuide")==null and ctl("CalendarLetter")==null,label+": no route, guide or letter button")
		var row:=ctl("CalendarRow_"+locked_id) as Button
		expect(row!=null and row.tooltip_text.begins_with("未解鎖"),label+": the row tooltip explains the lock")
		var description:=ctl("CalendarDescription") as Control
		await tap(JOY_BUTTON_DPAD_RIGHT)
		var right_target:Control=description if is_instance_valid(description) else row
		expect(in_modal() and root.gui_get_focus_owner()==right_target,label+": right reaches the unlock note when present")
		if is_instance_valid(description):
			await tap(JOY_BUTTON_A)
			expect(CalendarUI.is_open(app) and meta_sel()==locked_id,label+": A on the note cannot open locked content")
			await tap(JOY_BUTTON_DPAD_LEFT)
			expect(root.gui_get_focus_owner()==row,label+": left returns from the note to its event")
	await close_island()
	world.state.picnic=true
	set_time(8,630.0)
	await refresh()

# ------------------------------------------------------- 9: preservation -----

func check_preservation()->void:
	var label:="preservation "+tag
	if await open_calendar(label+" mouse"):
		var tab:=ctl("CalendarTab1") as Control
		if expect(tab!=null,label+": tab 1 exists"):
			await mouse_click(tab)
			expect(meta_tab()==1,label+": a mouse click still switches the tab (fc_tab=%d)"%meta_tab())
		await key(KEY_ESCAPE)
		expect(app.modal==null,label+": Esc still closes the calendar")
	await close_island()
	if await open_calendar(label+" back"):
		await tap(JOY_BUTTON_B)
		expect(app.modal==null,label+": B on a calendar without an origin returns to the island")
	await close_island()

# -------------------------------------------------- regional guide (Yuanli) ----

func regional_flows(extents:Array[Vector2i])->void:
	await close_island()
	world.state.picnic=true
	world.state.board=true
	var chapter:Dictionary=world.state.get("chapter_one",{})
	if not chapter.is_empty():
		chapter["shipped"]=true
		chapter["watered"]=true
	var book:Dictionary=world.state.players[pid].get("travel_book",{})
	var visited:Dictionary=book.get("visited",{})
	for stop in ["home","yingge","nanliao",Yuanli.REGION]:visited[stop]=true
	world.state.players[pid].region=Yuanli.REGION
	set_time(Yuanli.OPEN_FIRST,600.0)
	world.switch_region(Yuanli.REGION)
	var site:=Vector2(Yuanli.SITE_CELLS.guide)+Vector2(1.5,0.5)
	world.state.players[pid].x=site.x
	world.state.players[pid].y=site.y
	await refresh()
	for extent in extents:
		root.size=extent
		tag="%dx%d yuanli"%[extent.x,extent.y]
		await settle()
		if str(app.session.snapshot.get("region_id",""))!=Yuanli.REGION or not app._calendar_has_detail("yuanli_weaving_day"):
			skip("Yuanli guide fixture unavailable (region=%s)"%str(app.session.snapshot.get("region_id","")))
			continue
		# Fixture open: the board link only exists on the island; everything after this is D-pad.
		CalendarUI.open(app,"yuanli_weaving_day")
		await settle()
		if not expect(calendar_open() and meta_sel()=="yuanli_weaving_day",tag+": calendar opens on the Yuanli festival"):
			await close_island()
			continue
		var guide_open:=func()->bool:return ctl("YuanliStatus")!=null
		await origin_case("guide "+tag,2,"yuanli_weaving_day","CalendarGuide",guide_open)
		await close_island()
