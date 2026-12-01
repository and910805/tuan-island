extends "res://tests/test_spring_garden_scene.gd"
## Native (non-headless) flow for the pocket festival calendar. Opened with a real E at the
## board and the FestivalCalendarLink button. Dates and the picnic flag are seeded; every
## player movement is World.move_player. No collection claim or balance is touched.
## Settings, the notice file and the save all live in TEMP, never in user://.
const Calendar = preload("res://scripts/festival_calendar.gd")
const CalendarUI = preload("res://scripts/festival_calendar_ui.gd")
const Festival = World.HUAZHAI
const TAB_ROWS := [["xingang_tile_day","lanyang_canal_day","pingxi_wish_night", "huazhai", "wangan_seed_fair", "flower_parade"], ["nanliao_kite_day","magong_fireworks","dragon_boat","lukang_egg_day","wangan_star_night","beimen_tasting","dongshi_oyster_day","wangan_drift_post","wangan_lighthouse", "wangan_repair_day", "fucheng_qixi_day"], ["nanliao_tide_fair","xinshe_flower_market","yuanli_weaving_day","sanyi_wood_grain_day","wangan_harvest_show","donggang_shipwright","moon_supper","xinpu_persimmon_day","wangan_chime_fair","qigu_bird_day","chishang_rice_feast"], ["haikou_wind_night","meinong_radish_day","pinglin_winter_tea","winter_solstice","wangan_late_stalls","dadaocheng_new_year"],
	["salt_mirror", "mine_lantern", "tea_exhibit", "jibei"]]
const SELECTED_INK := Color("fff3cf")
var settings := ""

func set_time(day: int, minute: float) -> void:
	world.state.time = float(day) * World.WEATHER.DAY_SECONDS + minute

func refresh() -> void:
	super.refresh()
	CalendarUI.refresh_open(app)

func ctl(id: String) -> Node:
	return app.modal.find_child(id, true, false) if is_instance_valid(app.modal) else null

func phase_of(id: String) -> String:
	for row: Variant in Calendar.entries(app.session.snapshot, str(app.session.own_id)):
		if row is Dictionary and str((row as Dictionary).get("id", "")) == id:
			return str((row as Dictionary).get("phase", ""))
	return ""

func chip_text(id: String) -> String:
	var chip := ctl("CalendarChip_" + id) as Label
	return chip.text if chip != null else "<missing chip %s>" % id

func phase_text(phase: String) -> String:
	return str(CalendarUI.PHASE_TEXT.get(phase, ""))

func close_all() -> void:
	for attempt in 4:
		if not is_instance_valid(app.modal):
			break
		await key(KEY_ESCAPE)
	if is_instance_valid(app.modal):
		app._close_modal()
		await settle()

func shot(name: String) -> void:
	app.toast.hide()
	await capture(name)

func open_calendar() -> bool:
	await close_all()
	if not await walk_to(Festival.BOARD):
		return false
	await key(KEY_E)
	if not await press("FestivalCalendarLink"):
		return false
	return check(CalendarUI.is_open(app), "The board link opens the pocket calendar")

func fit_calendar(tag: String) -> void:
	if not check(is_instance_valid(app.modal) and CalendarUI.is_open(app), tag + ": calendar is open"):
		return
	check(root.get_visible_rect().encloses(app.modal.get_global_rect()), tag + ": panel fits the window")
	var frame: Rect2 = app.modal.get_global_rect()
	var scroll := app.modal.find_child("ModalScroll", true, false) as Control
	if scroll != null:
		frame = scroll.get_global_rect()
	frame = frame.grow(1.0)
	for id: String in ["CalendarHead", "CalendarNext", "CalendarTabs", "CalendarSplit", "CalendarDetail", "CalendarRoute", "CalendarGuide", "CalendarLetter"]:
		var control := ctl(id) as Control
		if control != null and control.is_visible_in_tree():
			check(frame.encloses(control.get_global_rect()), "%s: %s is fully visible without scrolling" % [tag, id])
	for index in CalendarUI.SEASON_TABS.size():
		var tab := ctl("CalendarTab%d" % index) as Control
		check(tab != null and app.modal.get_global_rect().encloses(tab.get_global_rect()), "%s: tab %d stays inside the panel" % [tag, index])

func check_tab(index: int) -> void:
	if not await press("CalendarTab%d" % index):
		return
	await settle()
	check(int(app.modal.get_meta("fc_tab")) == index, "Tab %d is remembered" % index)
	var wanted: Array = TAB_ROWS[index]
	var rows := ctl("CalendarRows")
	check(rows != null and rows.get_child_count() == wanted.size(), "Tab %d lists %d rows" % [index, wanted.size()])
	for id: String in wanted:
		check(ctl("CalendarRow_" + id) != null, "Tab %d has row %s" % [index, id])
	for other in TAB_ROWS.size():
		if other != index:
			for id: String in TAB_ROWS[other]:
				check(ctl("CalendarRow_" + id) == null, "Tab %d does not show %s" % [index, id])
	var strip := ctl("CalendarStripCard") as Control
	check(strip != null and strip.visible == (index != CalendarUI.LOCAL_TAB), "The day strip is hidden only on the local tab")
	var tab := ctl("CalendarTab%d" % index) as Button
	check(tab != null and tab.button_pressed, "Tab %d shows as selected" % index)
	fit_calendar("tab %d" % index)
	await shot("tab-%d" % index)

func route_cells_ok(target: Vector2i) -> void:
	var cells: Array[Vector2i] = app.map_view.home_route_cells
	if not check(cells.size() > 6, "The route has a real walk (%d cells)" % cells.size()):
		return
	check(cells[0] == Vector2i(point().floor()), "The route starts under the player")
	var last: Vector2i = cells[cells.size() - 1]
	check(absi(last.x - target.x) <= 1 and absi(last.y - target.y) <= 1, "The route ends beside the venue")
	var stepped := true
	for index in range(1, cells.size()):
		var delta: Vector2i = cells[index] - cells[index - 1]
		stepped = stepped and maxi(absi(delta.x), absi(delta.y)) == 1 and world.can_stand(Vector2(cells[index]) + HALF)
	check(stepped, "Every route step is adjacent and standable")

func toast_flow() -> void:
	root.size = Vector2i(1280, 800)
	size_tag = "toast"
	app.sound.preferred_text_scale = 1
	app._apply_font_scale_tree()
	await close_all()
	check(not app._festival_notice_path().begins_with("user://"), "Notices are stored away from the live profile")
	world.state.picnic = true
	set_time(2, 600.0)
	refresh()
	await settle()
	check(Calendar.notice(app.session.snapshot, str(app.session.own_id)).is_empty() and not app.toast.visible,
		"A quiet day raises no festival toast")
	set_time(9, 1100.0)
	refresh()
	await settle()
	var note: Dictionary = Calendar.notice(app.session.snapshot, str(app.session.own_id))
	if not check(not note.is_empty(), "The Huazhai evening has a notice"):
		return
	check(app.toast.visible and app.toast.text == str(note.text), "The real toast shows the festival notice (%s)" % app.toast.text)
	var stored := false
	for section: String in app.festival_notices.get_sections():
		stored = stored or app.festival_notices.has_section_key(section, str(note.key))
	check(stored and FileAccess.file_exists(app._festival_notice_path()), "The shown notice is stored in the notice file")
	app.toast.hide()
	app.toast_time = 0.0
	set_time(9, 1101.0)
	refresh()
	await settle()
	check(app.toast.visible and "雨後換苗市" in app.toast.text, "A different festival may send the next invitation without repeating Huazhai")
	app.toast.hide()
	app.toast_time = 0.0
	set_time(9, 1102.0)
	refresh()
	await settle()
	check(not app.toast.visible, "Neither notice is repeated after both have appeared")
	app.festival_notices.clear()
	app.festival_notices.load(app._festival_notice_path())
	app.toast.hide()
	set_time(9, 1103.0)
	refresh()
	await settle()
	check(not app.toast.visible, "A reloaded notice file still remembers the notice")
	app.toast.hide()

func same_minute_unlock_flow() -> void:
	await close_all()
	var chapter:Dictionary=world.state.chapter_one
	var previous:=chapter.duplicate(true)
	chapter.shipped=true
	chapter.watered=false
	var day:=Calendar.Sanyi.MAIN_DAY
	set_time(day,700.0)
	var paused_time:float=world.state.time
	app.toast.hide()
	app.toast_time=0.0
	refresh()
	await settle()
	check(phase_of(Calendar.Sanyi.KEY)=="locked","Sanyi is locked before chapter completion")
	check(not app.toast.visible or not app.toast.text.contains("三義"),"Locked Sanyi does not announce itself")
	chapter.watered=true
	refresh()
	await settle()
	check(world.state.time==paused_time and phase_of(Calendar.Sanyi.KEY)=="open","A new snapshot unlocks Sanyi in the same minute")
	check(app.toast.visible and app.toast.text.contains("三義") and app.toast.text.contains("開場"),"Sanyi announces immediately on the unlocked snapshot")
	var button:=app.hud.get_node_or_null("FestivalTodayButton") as Button
	check(button!=null and button.visible and button.get_meta("event_id","")==Calendar.Sanyi.KEY,"Today shortcut updates to the unlocked festival")
	check(app.festival_notices.has_section_key(app._festival_scope(),"festival:%s:y1:open"%Calendar.Sanyi.KEY),"The newly shown notice is remembered")
	app.toast.hide()
	app.toast_time=0.0
	refresh()
	await settle()
	check(not app.toast.visible,"The same minute and access do not repeat the notice")
	chapter.assign(previous)

func letter_flow() -> void:
	await close_all()
	world.state.picnic = true
	set_time(8, 630.0)
	refresh()
	await settle()
	var envelope := app.hud.get_node_or_null("FestivalLetterIcon") as Button
	if not check(envelope != null and envelope.is_visible_in_tree(), "The festival eve has a visible envelope"):
		return
	check(root.get_visible_rect().encloses(envelope.get_global_rect()), "Envelope is inside the window")
	await shot("00-envelope")
	for pressed: bool in [true, false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = pressed
		click.position = envelope.get_global_rect().get_center()
		root.push_input(click)
	await settle()
	var paper := ctl("FestivalLetterPaper") as Control
	if not check(paper != null, "Clicking the envelope opens the actual letter"):
		return
	var note := Calendar.letter(app.session.snapshot, "huazhai", str(app.session.own_id))
	check((ctl("FestivalLetterFrom") as Label).text.contains(str(note.host)), "The letter identifies the sender")
	check((ctl("FestivalLetterBody") as Label).text.contains(str(note.recipient)), "The letter greets the current player")
	check((ctl("FestivalLetterTime") as Label).text.contains("18:00"), "The actual event time is readable")
	var route := ctl("FestivalLetterCalendar") as Control
	var scroll := ctl("ModalScroll") as Control
	check(scroll.get_global_rect().grow(1.0).encloses(paper.get_global_rect()), "The full letter is visible without scrolling")
	check(route != null and route.get_parent().name == &"FestivalLetterFooter"
		and app.modal.get_global_rect().encloses(route.get_global_rect()), "The calendar shortcut stays visible in the footer")
	check(app.festival_letter_read(str(note.key)), "Opening marks the invitation as read")
	await shot("00-letter")
	if not await press("FestivalLetterCalendar"):
		return
	check(CalendarUI.is_open(app) and app.modal.get_meta("fc_sel") == "huazhai", "The letter opens its event in the calendar")
	fit_calendar("from invitation")
	await shot("00-calendar-link")
	await close_all()
	app.festival_notices.clear()
	app.festival_notices.load(app._festival_notice_path())
	refresh()
	await settle()
	check(not envelope.is_visible_in_tree(), "Reloading reminders preserves the read state")
	if not await open_calendar() or not await press("CalendarRow_huazhai") or not await press("CalendarLetter"):
		return
	check(ctl("FestivalLetterPaper") != null, "The calendar can reopen a read letter")
	await close_all()

func mouse_click(control: Control) -> void:
	var at := control.get_global_rect().get_center()
	var move := InputEventMouseMotion.new()
	move.position = at
	move.global_position = at
	root.push_input(move)
	for pressed: bool in [true, false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = pressed
		click.position = at
		click.global_position = at
		root.push_input(click)
	await settle()

func selected_id() -> String:
	return str(app.modal.get_meta("fc_sel", ""))

func next_festival_flow() -> void:
	await close_all()
	world.state.picnic = true
	set_time(55, 640.0)
	refresh()
	if not await open_calendar():
		return
	var next := ctl("CalendarNext") as Button
	if not check(next != null and next.visible and next.text.contains("第 2 年"), "Late winter previews next year's spring festival"):
		return
	fit_calendar("upcoming festival")
	await shot("festival-next-winter")
	var forecast := Calendar.next_festival(app.session.snapshot)
	await mouse_click(next)
	check(int(app.modal.get_meta("fc_tab")) == 0 and selected_id() == forecast.id,
		"The preview opens the selected event in the spring tab")
	var detail := ctl("CalendarDetailStatus") as Label
	check(detail != null and detail.text.begins_with("第 2 年預告") and ctl("CalendarLetter") == null,
		"Next year's event shows a forecast instead of this year's closed status or invitation")
	check(ctl("CalendarRoute") != null, "The upcoming event has a route action")
	await shot("festival-next-spring")
	await close_all()

func coastal_programme_flow() -> void:
	var people: Dictionary = world.state.salt_pan.players
	var previous: Dictionary = people.get(player_id, {})
	var record: Dictionary = World.SALT_PAN.own_record(world.state, player_id)
	record.letter = true
	people[player_id] = record
	for id: String in [World.BEIMEN_TASTING.KEY, World.DONGSHI_OYSTER.KEY]:
		var day: int = World.BEIMEN_TASTING.OPEN_FIRST if id == World.BEIMEN_TASTING.KEY else World.DONGSHI_OYSTER.OPEN_FIRST
		set_time(day, 660.0)
		refresh()
		await settle()
		var button := app.hud.get_node_or_null("FestivalTodayButton") as Button
		if check(button != null and button.is_visible_in_tree(), "%s has a visible open-day shortcut" % id):
			await mouse_click(button)
			check(CalendarUI.is_open(app) and selected_id() == id, "%s shortcut opens its own page" % id)
			check(ctl("CalendarProgramme") != null, "%s renders its programme" % id)
			fit_calendar(id)
			await shot("festival-programme-" + id)
		await close_all()
	if previous.is_empty():
		people.erase(player_id)
	else:
		people[player_id] = previous

func seasonal_programme_flow() -> void:
	var chapter: Dictionary = world.state.chapter_one
	var previous_chapter := chapter.duplicate(true)
	var people: Dictionary = world.state.salt_pan.players
	var previous_salt: Dictionary = people.get(player_id, {})
	var salt: Dictionary = World.SALT_PAN.own_record(world.state, player_id)
	var nursery_people: Dictionary = world.state.flower_nursery.players
	var previous_nursery: Dictionary = nursery_people.get(player_id, {})
	var nursery: Dictionary = World.FLOWER_NURSERY.own_record(world.state, player_id)
	var previous_community: Variant = world.state.get("community")
	chapter.shipped = true
	chapter.watered = true
	salt.letter = true
	people[player_id] = salt
	nursery.letter = true
	nursery_people[player_id] = nursery
	world.state.community = {"table": Calendar.Community.cell_key(Calendar.Community.CANDIDATES[0])}
	var events := [
		[World.XINGANG_TILE_DAY.KEY, 0, World.XINGANG_TILE_DAY.OPEN_FIRST, 1100.0, "17:00"],
		[Calendar.Magong.KEY, 1, Calendar.Magong.OPEN_FIRST, Calendar.Magong.SHOW_MINUTE, "19:00–22:00"],
		[Calendar.Lukang.KEY, 1, Calendar.Lukang.MAIN_DAY, Calendar.Lukang.NOON_MINUTE, "12:00"],
		[Calendar.Repair.KEY, 1, int(Calendar.Repair.year_dates(1).open_doy), Calendar.Repair.OPEN_MINUTE, "09:00"],
		[Calendar.Chime.KEY, 2, Calendar.Chime.OPEN_FIRST, 1100.0, "18:00"],
		[World.PINGLIN_WINTER_TEA.KEY, 3, World.PINGLIN_WINTER_TEA.OPEN_DAY, 1100.0, "17:00"],
		["winter_solstice", 3, World.WINTER_SOLSTICE.OPEN_FIRST, 1100.0, "冬 8–10 日"],
		[Calendar.NewYear.KEY, 3, Calendar.NewYear.OPEN_FIRST, 1100.0, "17:00–22:00"],
	]
	for event: Array in events:
		var id: String = event[0]
		set_time(event[2], event[3])
		refresh()
		if not await open_calendar() or not await press("CalendarTab%d" % event[1]) or not await press("CalendarRow_" + id):
			break
		var programme := ctl("CalendarProgramme") as VBoxContainer
		check(phase_of(id) == "open", "%s is unlocked and open" % id)
		if check(programme != null, "%s renders the programme" % id):
			var found_time := false
			for line: Label in programme.get_children():
				found_time = found_time or line.text.begins_with(str(event[4]))
			check(found_time, "%s displays its start or highlight time" % id)
			var scroll := ctl("CalendarDescription") as ScrollContainer
			if check(scroll != null and programme.get_child_count() >= 3, "%s has a scrollable schedule with at least two entries" % id):
				var schedule_rect := scroll.get_global_rect().grow(1.0)
				for index: int in [1, 2]:
					var line := programme.get_child(index) as Label
					check(schedule_rect.encloses(line.get_global_rect()), "%s entry %d fits before scrolling" % [id, index])
			fit_calendar(id)
			await shot("seasonal-programme-" + id)
		await close_all()
	chapter.assign(previous_chapter)
	if previous_community == null:
		world.state.erase("community")
	else:
		world.state.community = previous_community
	if previous_salt.is_empty():
		people.erase(player_id)
	else:
		people[player_id] = previous_salt
	if previous_nursery.is_empty():
		nursery_people.erase(player_id)
	else:
		nursery_people[player_id] = previous_nursery

func annual_preparation_flow() -> void:
	var chapter: Dictionary = world.state.chapter_one
	var shipped: bool = chapter.shipped
	var watered: bool = chapter.watered
	chapter.shipped = true
	chapter.watered = true
	var year := 0 if size_tag == "1280x800" else 1
	var seed_title: String = ["雨停了，花要開了", "留一點甜給鄰居"][year]
	var tide_zone: String = ["棧橋", "海堤"][year]
	for event: Array in [[9, 0, "wangan_seed_fair", seed_title, seed_title], [27, 2, "nanliao_tide_fair", ["漲潮・棧橋", "退潮・海堤"][year], tide_zone]]:
		set_time(year * Calendar.YEAR_DAYS + int(event[0]), 660.0)
		refresh()
		if not await open_calendar():
			break
		if not await press("CalendarTab%d" % event[1]) or not await press("CalendarRow_" + str(event[2])):
			break
		var title := ctl("CalendarAnnualTitle") as Label
		var description := ctl("CalendarDescription") as ScrollContainer
		if check(title != null and title.text == event[3], "%s shows this year's preparation" % event[2]):
			var annual := ctl("CalendarAnnual") as Control
			check(description.get_global_rect().grow(1).encloses(annual.get_global_rect()), "The full preparation fits before scrolling")
			fit_calendar(str(event[2]))
			await shot("annual-" + str(event[2]))
		if await press("CalendarLetter"):
			var letter := ctl("FestivalLetterBody") as Label
			check(letter != null and letter.text.contains(event[4]), "The resident's invitation gives the same annual detail")
			if int(event[1]) == 2:
				await shot("annual-tide-letter")
		await close_all()
	chapter.shipped = shipped
	chapter.watered = watered

func festival_day_flow() -> void:
	await close_all()
	world.state.picnic = false
	set_time(9, 640.0)
	refresh()
	await settle()
	var button := app.hud.get_node_or_null("FestivalTodayButton") as Button
	check(button == null or not button.visible, "A locked festival does not appear on the HUD")
	world.state.picnic = true
	refresh()
	await settle()
	button = app.hud.get_node_or_null("FestivalTodayButton") as Button
	if not check(button != null and button.is_visible_in_tree(), "Festival morning has a visible shortcut"):
		return
	check(button.text == "今日節慶", "Morning shortcut does not say the evening event is open")
	check(root.get_visible_rect().encloses(button.get_global_rect()), "Festival shortcut fits the viewport")
	var envelope := app.hud.get_node_or_null("FestivalLetterIcon") as Button
	check(envelope != null and envelope.visible and not envelope.get_global_rect().intersects(button.get_global_rect()),
		"The festival shortcut and unread letter do not overlap")
	await shot("festival-day-morning")
	await mouse_click(button)
	check(CalendarUI.is_open(app) and selected_id() == "huazhai", "Click goes directly to the festival details")
	check(not button.is_visible_in_tree(), "Festival shortcut is hidden when the calendar covers the HUD")
	await shot("festival-day-details")
	await close_all()
	set_time(9, 1100.0)
	refresh()
	await settle()
	check(button.visible and button.text == "節慶開場", "The shortcut updates when the lantern route opens")
	await shot("festival-day-open")
	set_time(9, 1400.0)
	refresh()
	await settle()
	check(not button.visible, "The shortcut disappears after the event closes")
	set_time(10, 660.0)
	refresh()
	await settle()
	check(button.visible, "The following day advertises the seed fair's main event")
	if button.visible:
		await mouse_click(button)
		check(CalendarUI.is_open(app) and selected_id()==World.WANGAN_SEED_FAIR.KEY,"The next day selects the seed fair instead of the Huazhai replay")
		await close_all()
	set_time(World.WANGAN_HARVEST_SHOW.OPEN_FIRST, 650.0)
	refresh()
	await settle()
	check(button.visible and button.text == "節慶開場", "The shortcut advertises the harvest show in autumn")
	if button.visible:
		await mouse_click(button)
		check(CalendarUI.is_open(app) and selected_id() == World.WANGAN_HARVEST_SHOW.KEY,
			"The shortcut now opens the autumn harvest show")
		await shot("festival-day-harvest")
	await close_all()

func festival_makeup_flow() -> void:
	await close_all()
	world.state.picnic=true
	var id:=World.WANGAN_HARVEST_SHOW.KEY
	set_time(World.WANGAN_HARVEST_SHOW.OPEN_LAST+1,660.0)
	refresh()
	await settle()
	var button:=app.hud.get_node_or_null("FestivalTodayButton") as Button
	if not check(button!=null and button.is_visible_in_tree() and button.text=="節慶補辦","A missed harvest show is clearly labelled as makeup"):return
	check(root.get_visible_rect().encloses(button.get_global_rect()),"The makeup shortcut fits the window")
	await shot("festival-makeup-hud")
	await mouse_click(button)
	check(CalendarUI.is_open(app) and selected_id()==id,"Makeup shortcut selects the matching calendar entry")
	check(chip_text(id)==phase_text("replay"),"Calendar labels the activity as replay")
	check(ctl("CalendarRoute")!=null,"The makeup entry shows directions")
	await shot("festival-makeup-detail")
	await close_all()
	set_time(World.WANGAN_HARVEST_SHOW.OPEN_LAST+2,660.0)
	refresh()
	await settle()
	check(not button.visible or button.get_meta("event_id","")!=id,"Expired harvest makeup leaves the shortcut")

## Exercise the real summer dates through mouse and keyboard. Same-day ordering is tested
## with synthetic rows because this release does not schedule overlapping main events.
func day_strip_flow() -> void:
	var shown: Array = []
	for row: Dictionary in Calendar.entries(app.session.snapshot, str(app.session.own_id)):
		if CalendarUI._tab_of(row) == 1:
			shown.append(row)
	for day in range(1, CalendarUI.STRIP_DAYS + 1):
		var events: Array = CalendarUI._day_events(shown, day)
		var cell := ctl("CalendarDay%d" % day) as Button
		if not check(cell != null and cell.focus_mode == Control.FOCUS_ALL, "Day %d is a focusable button" % day):
			return
		var icon := cell.get_node("Inner/Icon") as TextureRect
		check(icon.visible == not events.is_empty() and (events.is_empty() or icon.texture != null), "Day %d icon follows its events" % day)
		for entry: Dictionary in events:
			check(cell.tooltip_text.contains(str(entry.title)), "Day %d tooltip names %s" % [day, entry.title])
	var before_rows := ctl("CalendarRows").get_child_count()
	var kite := ctl("CalendarDay2") as Button
	await mouse_click(kite)
	check(selected_id() == "nanliao_kite_day", "Mouse selects the kite celebration")
	check(root.gui_get_focus_owner() == kite, "The clicked date keeps focus")
	await mouse_click(ctl("CalendarDay1") as Button)
	check(selected_id() == "nanliao_kite_day", "An empty date leaves the choice alone")
	var dragon := ctl("CalendarDay4") as Button
	dragon.grab_focus()
	await key(KEY_ENTER)
	check(selected_id() == "dragon_boat", "Enter selects the event on the focused date")
	refresh()
	await settle()
	check(selected_id() == "dragon_boat" and int(app.modal.get_meta("fc_tab")) == 1, "Refresh keeps the choice and tab")
	check(ctl("CalendarRows").get_child_count() == before_rows, "The season list stays visible")
	check((ctl("CalendarRow_dragon_boat") as Button).button_pressed, "Selected row follows the date")
	var shared: Array = [
		{"season":1,"first":4,"last":5,"id":"lantern","title":"燈","phase":"locked"},
		{"season":1,"first":4,"last":4,"id":"boat","title":"船","phase":"open"},
		{"season":1,"first":3,"last":4,"id":"tea","title":"茶","phase":"invite"},
	]
	var same_day := CalendarUI._day_events(shared, 4)
	check(same_day.map(func(row: Dictionary): return row.id) == ["boat","tea","lantern"], "Shared date puts open and invited festivals first")
	check(CalendarUI._next_day_event(same_day,"boat")=="tea" and CalendarUI._next_day_event(same_day,"lantern")=="boat", "Shared date cycles and wraps")
	check(CalendarUI._day_tooltip(4,same_day).contains("（未解鎖）"), "Shared date discloses locked status")
	fit_calendar("day strip")
	await shot("08-day-strip")

func exercise_calendar(last: bool) -> void:
	var ferry: Vector2i = World.TRANSIT.points("home")["ferry"].cell
	# ---- Early fixture: a locked event stays readable but offers no action.
	world.state.picnic = false
	set_time(2, 600.0)
	refresh()
	await settle()
	if not await open_calendar():
		return
	fit_calendar("early")
	if not await press("CalendarRow_flower_parade"):
		return
	check(phase_of("flower_parade") == "locked" and chip_text("flower_parade") == phase_text("locked"), "The early flower parade is locked")
	check(ctl("CalendarRoute") == null and ctl("CalendarGuide") == null, "A locked event has no action button")
	check(ctl("CalendarDetailNote") != null, "A locked event explains itself")
	await shot("01-locked")
	# ---- Spring 9 with the picnic done: the evening is announced; time then flips while open.
	world.state.picnic = true
	set_time(8, 600.0)
	refresh()
	await settle()
	if not await press("CalendarRow_huazhai"):
		return
	var early_phase := phase_of("huazhai")
	check(early_phase in ["upcoming", "invite"], "Spring 9 announces Huazhai (%s)" % early_phase)
	check(chip_text("huazhai") == phase_text(early_phase), "The chip follows the phase")
	check(chip_text("flower_parade") == phase_text("locked"), "The parade stays locked until its own condition")
	set_time(9, 1100.0)
	refresh()
	await settle()
	check(phase_of("huazhai") == "open" and chip_text("huazhai") == phase_text("open"), "The phase flips to open while the calendar stays open")
	check(CalendarUI.is_open(app) and int(app.modal.get_meta("fc_tab")) == 0 and str(app.modal.get_meta("fc_sel")) == "huazhai",
		"Tab and choice survive the flip")
	var holder := root.gui_get_focus_owner()
	check(holder != null and str(holder.name) == "CalendarRow_huazhai", "Focus stays on the chosen row")
	var today := ctl("CalendarDay10")
	check(today != null and (today.get_node("Inner/Number") as Label).text == "◆10", "Spring 10 is marked as today on the strip")
	fit_calendar("open")
	var programme := ctl("CalendarProgramme") as VBoxContainer
	var details := ctl("CalendarDescription") as ScrollContainer
	var note := ctl("CalendarDetailNote") as Label
	if check(programme != null and details != null and note != null, "Open festival shows the programme and introduction"):
		check(programme.get_index() < note.get_index(), "The programme is before the introduction")
		check(details.get_global_rect().encloses((programme.get_child(0) as Label).get_global_rect()), "Programme heading is visible without scrolling")
		details.scroll_vertical = int(details.get_v_scroll_bar().max_value)
		await settle()
		check(details.get_global_rect().grow(1.0).encloses(note.get_global_rect()), "The introduction is readable at the bottom of the scroll")
		details.scroll_vertical = 0
		await settle()
	await shot("02-open")
	# ---- Route button -> the existing local map; Back restores the calendar.
	if not await walk_to(ferry):
		return
	if not await press("CalendarRoute"):
		return
	check(is_instance_valid(app.map_view) and str(app.modal.get_meta("life_modal_layout", "")) == "island_map", "The route opens the local map")
	check(app.map_view.home_route == "huazhai:board", "The map selects the Huazhai board route")
	check(app.map_view.festival_pin == Festival.BOARD, "The festival pin is on the board")
	route_cells_ok(Festival.BOARD)
	var hint := ctl("HomeWalkRouteStatus") as Label
	check(hint != null and hint.text.contains("花宅燈路"), "The route hint names the venue")
	var back := ctl("LocalMapTravel") as Button
	check(back != null and back.text == "返回節慶日曆", "The map offers a way back to the calendar")
	await shot("03-map")
	if not await press("LocalMapTravel"):
		return
	if not check(CalendarUI.is_open(app), "Back reopens the calendar"):
		return
	check(int(app.modal.get_meta("fc_tab")) == 0 and str(app.modal.get_meta("fc_sel")) == "huazhai", "Back restores the tab and the chosen event")
	var spring_tab := ctl("CalendarTab0") as Button
	var chosen := ctl("CalendarRow_huazhai") as Button
	check(spring_tab != null and spring_tab.button_pressed and chosen != null and chosen.button_pressed, "The restored page shows the same choice")
	# ---- Detail -> the legacy Huazhai page.
	var guide := ctl("CalendarGuide") as Button
	if check(guide != null and not guide.disabled, "The open Huazhai detail offers CalendarGuide"):
		if not await press("CalendarGuide"):
			return
		check(not CalendarUI.is_open(app) and ctl("FestivalCalendarStatus") != null and ctl("HuazhaiCalendarDetails") != null,
			"The guide opens the legacy Huazhai festival page")
		await shot("04-legacy")
	# ---- Summer / Dragon Boat and every tab.
	set_time(17, 600.0)
	refresh()
	await settle()
	if not await open_calendar():
		return
	check(int(app.modal.get_meta("fc_tab")) == 1, "The calendar opens on the current season")
	var heading := ctl("CalendarToday") as Label
	check(heading != null and heading.text.contains("夏季") and heading.text.contains("4"), "The heading shows summer day 4")
	var summer_tab := ctl("CalendarTab1") as Button
	check(summer_tab != null and summer_tab.text.begins_with("◆"), "The current season tab carries the diamond")
	check(phase_of("dragon_boat") == "open" and chip_text("dragon_boat") == phase_text("open"), "Dragon Boat is open on summer 4")
	for day in [5, 6]:
		var cell := ctl("CalendarDay%d" % day)
		check(cell != null and (cell.get_node("Inner/Number") as Label).get_theme_color("font_color") == SELECTED_INK, "Day %d is inside the festival window" % day)
	var outside := ctl("CalendarDay7")
	check(outside != null and (outside.get_node("Inner/Number") as Label).get_theme_color("font_color") != SELECTED_INK, "Day 7 is outside the festival window")
	for index in CalendarUI.SEASON_TABS.size():
		await check_tab(index)
	if not await press("CalendarTab1") or not await press("CalendarRow_dragon_boat"):
		return
	await day_strip_flow()
	if not await press("CalendarTab1") or not await press("CalendarRow_dragon_boat"):
		return
	# ---- Remote route: the ticket machine opens at the ferry, departing needs proximity.
	if not await press("CalendarRoute"):
		return
	if not check(is_instance_valid(app.modal) and app.modal.has_meta("travel_body"), "A remote route opens the travel ticket"):
		return
	check(str(app.modal.get_meta("travel_station")) == "ferry" and str(app.modal.get_meta("travel_selected")) == "lanyang", "The ticket is set to ferry -> Lanyang")
	var depart := button("TravelDepart")
	var reason := ctl("TravelDepartReason") as Label
	check(depart != null and depart.disabled and reason != null and reason.visible, "Departing is locked while far from the ferry")
	await shot("05-travel-far")
	if not await walk_to(ferry):
		return
	app.TravelUI.refresh(app)
	await settle()
	depart = button("TravelDepart")
	check(depart != null and not depart.disabled, "Departing unlocks beside the ferry")
	await shot("06-travel-near")
	if not last:
		await close_all()
		if not await walk_to(Festival.BOARD):
			return
		return
	if not await press("TravelDepart"):
		return
	refresh()
	await settle()
	check(world.player_region(player_id) == "lanyang" and str(app.session.snapshot.get("region_id", "")) == "lanyang", "The ticket departs to Lanyang")
	check(app.hud.get_node_or_null("TravelArrival") != null, "The travel arrival receipt appears")
	# ---- Same-region map pin at the dock.
	await close_all()
	await key(KEY_J)
	if not await press("FestivalCalendarLink"):return
	if not check(CalendarUI.is_open(app), "The calendar opens in Lanyang"):
		return
	check(str(app.modal.get_meta("fc_sel")) == "dragon_boat", "Dragon Boat is preselected there")
	if not await press("CalendarRoute"):
		return
	check(is_instance_valid(app.map_view) and app.map_view.festival_pin == World.DRAGON_BOAT.DOCK, "The Lanyang map pin points at the dock")
	await shot("07-dock-map")
	if not await press("LocalMapTravel"):
		return
	check(CalendarUI.is_open(app) and str(app.modal.get_meta("fc_sel")) == "dragon_boat", "Back returns to Dragon Boat")
	await close_all()

func run() -> void:
	create_timer(100.0).timeout.connect(func(): check(false, "Festival calendar watchdog"); finish())
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir="):
			output = arg.trim_prefix("--capture-dir=")
	if output.is_empty():
		output = ProjectSettings.globalize_path("res://../outputs/festival-calendar")
	DirAccess.make_dir_recursive_absolute(output)
	if not check(DisplayServer.get_name() != "headless", "Native renderer"):
		finish()
		return
	path = OS.get_environment("TEMP").path_join("festival-calendar-native-%d.json" % OS.get_process_id())
	settings = OS.get_environment("TEMP").path_join("festival-calendar-settings-%d.cfg" % OS.get_process_id())
	app = preload("res://main.tscn").instantiate()
	app.village_art_preview = true
	app.settings_path = settings
	root.add_child(app)
	app.set_process(false)
	app.session.set_physics_process(false)
	if not check(app.session.host(0, "節慶曆旅人", path) == OK, "Start isolated native save"):
		finish()
		return
	world = app.session.world
	player_id = app.session.profile.token
	world.state.picnic = true
	world.state.board = true
	set_time(0, 350.0)
	var safe: Vector2 = world.safe_arrival(Vector2(Festival.BOARD) + Vector2(0.5, 1.5), player_id)
	world.state.players[player_id].x = safe.x
	world.state.players[player_id].y = safe.y
	app.playing = true
	refresh()
	await settle()
	if app.WanganUI.card_open(app):
		await key(KEY_E)
	await toast_flow()
	await same_minute_unlock_flow()
	var sizes: Array[Vector2i] = [Vector2i(1024, 640), Vector2i(1280, 800)]
	for index in sizes.size():
		root.size = sizes[index]
		size_tag = "%dx%d" % [sizes[index].x, sizes[index].y]
		app.sound.preferred_text_scale = 3 if index == 0 else 1
		app._apply_font_scale_tree()
		await settle()
		app.festival_notices.clear()
		await festival_day_flow()
		await festival_makeup_flow()
		await next_festival_flow()
		await coastal_programme_flow()
		await seasonal_programme_flow()
		await annual_preparation_flow()
		app.festival_notices.clear()
		await letter_flow()
		await exercise_calendar(index == sizes.size() - 1)
	finish()

func finish() -> void:
	if finished:
		return
	finished = true
	var notices := ""
	if is_instance_valid(app):
		notices = app._festival_notice_path()
		app.session.shutdown()
	for suffix: String in ["", ".bak", ".writer-lock"]:
		if not path.is_empty() and FileAccess.file_exists(path + suffix):
			DirAccess.remove_absolute(path + suffix)
	for extra: String in [settings, notices]:
		if not extra.is_empty() and FileAccess.file_exists(extra):
			DirAccess.remove_absolute(extra)
	print("FESTIVAL_CALENDAR_SCENE checks=%d failures=%d" % [checks, failures])
	quit(int(failures > 0 or checks == 0))
