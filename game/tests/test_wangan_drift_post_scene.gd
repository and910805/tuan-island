extends "res://tests/test_xinpu_persimmon_day_scene.gd"
## Native Windows acceptance flow for 望安・風鈴漂流郵局 (region "home", Wangan harbor desk, summer 12).
## Run (normal window, no --headless):
##   Godot.exe --path game --script res://tests/test_wangan_drift_post_scene.gd -- [--capture-dir=<dir>]
## Screenshots default to work/verification-current/wangan-drift-post/gallery (prefixed 1024x640_ / 1280x800_).
## Helpers come from the Xinpu / Dongshi / Dadaocheng / spring-garden scene chain (walk_to, key, capture, settle,
## dd_tap, dd_close, dd_clear_ribbon, dd_prompt_drawn, dd_center_on, refresh, route_to ...). Own helpers start with dp_.
##
## Matrix (two native windows, one in-game year each):
##   1024x640 @ text scale 3 + reduced motion, year 1 (dry day  -> open-air desk, static "departed" boat)
##   1280x800 @ text scale 1 + full motion,    year 2 (even-year harbor shower -> shelter desk, ~6 s boat animation)
## Per window: invitation day (letter + calendar route) -> summer 12 10:00 arrive at the desk (art capture) -> choose a
##   preset phrase, a stamp and the on-duty resident, send -> 18:00 back at the desk: optional boat (replay button, skip)
##   -> summer 13 07:50 (nothing yet) and 08:00 visit the kiosk: read the reply, claim the harbor stamp (year 1)
##   -> save + reload. Year 2 also: stamp is lifetime-unique, home wooden mailbox (optional, see ASSUMPTIONS).
##
## PRESET (disclosed, written into state, not played): isolated host save in %TEMP% (+ settings cfg + notice cfg in
##   %TEMP%); picnic/board/chapter-one flags; the actor on the home ferry landing; world time written directly
##   AFTER hosting (hosting reloads the save). The test never touches user:// or the player's profile.
## REALLY EXERCISED (UI): J journal -> FestivalCalendarLink -> CalendarRow -> CalendarRoute (map), World.move_player
##   BFS walking to the desk, real E key on the focused desk, DriftPostPhrase_*/Stamp_*/Target_*/Send buttons,
##   DriftPostBoatReplay/BoatSkip, DriftPostMail_*/Claim, world.save() + a fresh World.load_world().
## Wrong actions (a second letter, a second stamp) go through world.act (the real server rule); the UI hides them.
##
## ASSUMPTIONS (the module and UI were read, not run, when this was written):
##   * Solo play: the only recipient button is DriftPostTarget_0 = the on-duty resident ("resident"); friends are not tested.
##   * Weather: year 1 summer 12 has a dry minute in 10:15-17:30 (Venue.covered false); year 2 summer 12 is a harbor
##     shower all day (Venue.covered: even year on OPEN_FIRST) so the desk moves to Venue.SHELTER.
##   * The desk cell is recomputed from the snapshot at every visit (weather can move it between morning and evening).
##   * DriftPostBoatReplay may carry any caption (e.g. renamed once played); only the node name is relied on.
##     With reduced motion nothing ever plays, so DriftPostBoatSkip exists but stays hidden.
##   * The page sends the claim at the snapshot desk cell; the stamp is lifetime-unique (year 1 claims, year 2 refused).
##   * Home wooden mailbox: the test places an owned "wood_mailbox" object (seeded, normally unlocked by Luoluo's goal),
##     E opens the address letter, which offers DriftPostHomeMailbox. That button calls DriftPostUI.open with a third
##     argument; when the UI's open() still takes only (app, site) the test records a NOTE and skips the press instead
##     of calling it, so a wiring gap there does not abort the run.
##   * app.sound.cue_kind holds the last cue (shell_chime after sending, reward after claiming), as in the star-night test.

const Drift := World.WANGAN_DRIFT_POST
const Venue := World.WANGAN_DRIFT_VENUE
const DriftUI := preload("res://scripts/wangan_drift_post_ui.gd")
const DriftArt := preload("res://scripts/wangan_drift_post_art.gd")
const CalendarUI := preload("res://scripts/festival_calendar_ui.gd")
const MAILBOX_KIND := "wood_mailbox"
var dp_seq := 0
var dp_sent := {}

# ------------------------------------------------------------------ small helpers

func dp_time(year: int, day: int, minute: float) -> float:
	return float((year - 1) * Drift.YEAR_DAYS + day) * World.WEATHER.DAY_SECONDS + minute

func dp_clock(year: int, day: int, minute: float) -> void:
	world.state.time = dp_time(year, day, minute)
	refresh()
	await settle()

func dp_page() -> Dictionary:
	return app.session.snapshot.get(Drift.VIEW_KEY, {})

func dp_phase() -> String:
	for row: Variant in Calendar.entries(app.session.snapshot, str(app.session.own_id)):
		if row is Dictionary and str((row as Dictionary).get("id", "")) == Drift.KEY:
			return str((row as Dictionary).get("phase", ""))
	return ""

func dp_node(id: String) -> Node:
	return app.modal.find_child(id, true, false) if is_instance_valid(app.modal) else null

func dp_text(id: String) -> String:
	var label := dp_node(id) as Label
	return label.text if label != null else ""

func dp_visible(id: String) -> bool:
	var control := dp_node(id) as Control
	return control != null and control.is_visible_in_tree()

func dp_scene() -> Control:
	return dp_node(DriftUI.SCENE) as Control

func dp_playing() -> bool:
	var scene := dp_scene()
	return scene != null and bool(scene.get("playing"))

func dp_departed() -> bool:
	var scene := dp_scene()
	return scene != null and bool(scene.get("departed"))

func dp_feedback() -> String:
	return str(app.modal_feedback.text) if is_instance_valid(app.modal_feedback) else ""

func dp_stock() -> int:
	return int(world.state.players[player_id].inventory.get(Drift.REWARD, 0))

func dp_until(condition: Callable) -> bool:
	for attempt in 60:
		if condition.call():
			return true
		refresh()
		await process_frame
	return condition.call()

## First minute (15 min steps) of summer 12 inside the send window where the harbor is dry; -1 when there is none.
func dp_sunny_minute(year: int) -> float:
	var minute := float(Drift.OPEN_MINUTE) + 75.0
	while minute < float(Drift.DEPART_MINUTE) - 30.0:
		if not Venue.covered(dp_time(year, Drift.OPEN_FIRST, minute)):
			return minute
		minute += 15.0
	return -1.0

## Like dd_tap, but first scrolls the control into the page's scroll area and proves it is reachable there.
func dp_tap(id: String) -> bool:
	var control := button(id)
	if control != null and control.is_visible_in_tree():
		var scroll := app.modal.find_child("ModalScroll", true, false) as ScrollContainer
		if scroll != null:
			scroll.ensure_control_visible(control)
			await settle()
			dd_ok(scroll.get_global_rect().grow(1.0).encloses(control.get_global_rect()), "%s can be scrolled fully into view" % id)
	await create_timer(0.14).timeout
	return await dd_tap(id)

func dp_fit(label: String) -> void:
	if not dd_ok(is_instance_valid(app.modal) and DriftUI.is_open(app), "The drift post page is open (%s)" % label):
		return
	app._layout_preview()
	await settle()
	dd_ok(root.get_visible_rect().encloses(app.modal.get_global_rect()), "The page fits the window (%s)" % label)
	for node: Node in app.modal.find_children("*", "Label", true, false):
		var text := node as Label
		if text.is_visible_in_tree() and not text.text.is_empty():
			dd_ok(text.get_visible_line_count() >= text.get_line_count(), "Label is not clipped: %s (%s)" % [text.text.left(20), label])
	dd_ok(app.modal.find_children("*", "LineEdit", true, false).is_empty() and app.modal.find_children("*", "TextEdit", true, false).is_empty(), "The page has no free-text input (%s)" % label)

## Walk to the snapshot desk cell, press E, and expect the page for `site` ("desk" or "mailbox").
func dp_visit(shot_name: String, site: String) -> bool:
	var cell: Vector2i = Venue.cell_for(app.session.snapshot)
	dd_ok(Venue.decode(dp_page().get("desk")) == cell, "The snapshot desk %s is the venue cell" % str(cell))
	if not await walk_to(cell):
		return false
	dd_center_on(cell)
	if not dd_ok(app.view.interaction_focus() == Venue.POINT, "The desk is the focused interaction at %s (got '%s')" % [str(cell), app.view.interaction_focus()]):
		return false
	await dd_prompt_drawn(Venue.POINT)
	if not shot_name.is_empty():
		await capture(shot_name)
	await key(KEY_E)
	if not dd_ok(DriftUI.is_open(app), "E opens the drift post page"):
		return false
	dd_ok(str(app.modal.get_meta(DriftUI.SITE_META, "")) == site, "The page is the %s site" % site)
	var desk_title:="棚下寄信桌" if dp_page().get("covered",false) else "寄信桌"
	dd_ok(dp_text("DriftPostTitle") == (desk_title if site == "desk" else "漂流信箱"), "The heading names the %s" % site)
	refresh()
	await settle()
	return true

# ------------------------------------------------------------------ static art contract

func dp_art_contract() -> void:
	dd_mode = "art"
	var textures := {"harbor": DriftArt.harbor(), "boat": DriftArt.boat(), "kiosk": DriftArt.kiosk(), "stamp shell": DriftArt.stamp("shell"), "stamp wave": DriftArt.stamp("wave")}
	for name: String in textures:
		var texture := textures[name] as Texture2D
		dd_ok(texture != null and texture.get_width() > 0 and texture.get_height() > 0, "Drift post art loads: " + name)
	dd_ok(Drift.PHRASES.size() >= 3 and Drift.STAMPS.size() >= 2, "Preset phrases and stamps exist")

# ------------------------------------------------------------------ 1. invitation, calendar, route

func dp_calendar_route() -> bool:
	await dd_close()
	await key(KEY_J)
	if not await dd_tap("FestivalCalendarLink"):
		return false
	if not dd_ok(CalendarUI.is_open(app), "The journal link opens the festival calendar"):
		return false
	var tab := -1
	for row: Variant in Calendar.entries(app.session.snapshot, str(app.session.own_id)):
		if row is Dictionary and str((row as Dictionary).get("id", "")) == Drift.KEY:
			tab = CalendarUI._tab_of(row)
	if not dd_ok(tab >= 0, "The calendar lists the drift post"):
		return false
	if not await dd_tap("CalendarTab%d" % tab) or not await dd_tap("CalendarRow_" + Drift.KEY):
		return false
	dd_ok(str(app.modal.get_meta("fc_sel", "")) == Drift.KEY, "The drift post row is selected")
	if not await dd_tap("CalendarRoute"):
		return false
	if not dd_ok(is_instance_valid(app.map_view) and app.map_view.is_visible_in_tree(), "The route opens the local map"):
		return false
	dd_ok(app.map_view.home_route == Drift.KEY, "The map selects the drift post route (%s)" % str(app.map_view.home_route))
	dd_ok(app.map_view.festival_pin == Venue.cell_for(app.session.snapshot), "The map pin is on the desk")
	await capture("00-route-map")
	await dd_close()
	return true

func dp_invite(year: int) -> bool:
	await dd_close()
	await dp_clock(year, Drift.INVITE_DAY, 630.0)
	var letter: Dictionary = Calendar.letter(app.session.snapshot, Drift.KEY, str(app.session.own_id))
	if not dd_ok(not letter.is_empty(), "The festival calendar delivers the invitation"):
		return false
	dd_ok(str(letter.get("time", "")).contains("09:00"), "The letter states the opening time (%s)" % str(letter.get("time", "")))
	dd_ok(dp_phase() == "invite", "Summer 11 is the invitation phase (%s)" % dp_phase())
	return await dp_calendar_route()

# ------------------------------------------------------------------ 2. arrive, compose, send

func dp_compose(year: int, phrase: String, stamp: String) -> bool:
	var send := button("DriftPostSend")
	dd_ok(send != null and send.is_visible_in_tree() and send.disabled, "Send waits for a complete draft")
	var empty := {"phrase": "", "stamp": "", "target": ""}
	dd_ok(dp_text("DriftPostStatus") == DriftUI.status_text(app.session.snapshot, "desk", empty, false), "The status asks for phrase, stamp and recipient")
	dd_ok(dp_node("DriftPostPhrases").get_child_count() == Drift.PHRASES.size() and dp_node("DriftPostStamps").get_child_count() == Drift.STAMPS.size(), "Every preset phrase and stamp is offered")
	var targets := dp_node("DriftPostTargets")
	dd_ok(targets.get_child_count() == 1 and (button("DriftPostTarget_0").text.contains(Drift.host_of(year))), "Solo play offers only the on-duty resident (%s)" % Drift.host_of(year))
	if not await dp_tap("DriftPostPhrase_" + phrase):
		return false
	var phrase_button := button("DriftPostPhrase_" + phrase)
	dd_ok(phrase_button.text.begins_with("✓ ") and phrase_button.tooltip_text==Drift.PHRASES[phrase], "The chosen phrase is marked and its text can be previewed")
	if not await dp_tap("DriftPostStamp_" + stamp):
		return false
	dd_ok(button("DriftPostStamp_" + stamp).text.begins_with("✓ "), "The chosen stamp is marked")
	dd_ok(button("DriftPostSend").disabled, "Send is still locked without a recipient")
	if not await dp_tap("DriftPostTarget_0"):
		return false
	dd_ok(button("DriftPostTarget_0").text.begins_with("✓ "), "The resident is marked as recipient")
	var draft := {"phrase": phrase, "stamp": stamp, "target": Drift.RESIDENT}
	dd_ok(dp_text("DriftPostStatus") == DriftUI.status_text(app.session.snapshot, "desk", draft, false), "The status summarizes the draft")
	dd_ok(dp_text("DriftPostMessage").contains(str(Drift.PHRASES[phrase])), "The letter paper shows the phrase")
	dd_ok(dp_node("DriftPostPaper").get("stamp_texture") != null, "The paper carries the chosen stamp")
	await dp_fit("composed")
	await capture("02-compose")
	if not dd_ok(not button("DriftPostSend").disabled, "A complete draft unlocks Send"):
		return false
	return true

func dp_send_day(year: int) -> bool:
	var minute := 600.0
	if year == 1:
		minute = dp_sunny_minute(year)
		if not dd_ok(minute >= 0.0, "Year 1 has a dry minute in the send window"):
			return false
	await dp_clock(year, Drift.OPEN_FIRST, minute)
	var now := float(world.state.time)
	var page := dp_page()
	dd_ok(world.player_region(player_id) == Regions.HOME, "The actor is on the home island")
	dd_ok(str(page.get("phase", "")) == "open" and int(page.get("year", 0)) == year, "Summer 12 is open in year %d" % year)
	dd_ok(bool(page.get("can_send", false)) and not bool(page.get("sent", true)) and not bool(page.get("watching", true)), "The player may send but has not yet")
	dd_ok(str(page.get("host", "")) == Drift.host_of(year), "The year's resident is %s" % Drift.host_of(year))
	var covered := Venue.covered(now)
	dd_ok(covered == (year == 2) and bool(page.get("covered", false)) == covered, "Year %d harbor weather: covered=%s" % [year, str(covered)])
	var desk: Vector2i = Venue.cell_for(app.session.snapshot)
	var cells: Array = Venue.SHELTER if covered else Venue.OPEN_AIR
	dd_ok(desk in cells, "The desk %s stands in the %s arrangement" % [str(desk), "shelter" if covered else "open-air"])
	if not await dp_visit("01-desk-shelter" if covered else "01-desk-sunny", "desk"):
		return false
	await dp_fit("desk")
	var choice: Dictionary = {"phrase": "bell", "stamp": "wave"} if year == 1 else {"phrase": "tide", "stamp": "shell"}
	dp_sent[year] = choice
	if not await dp_compose(year, str(choice.phrase), str(choice.stamp)):
		return false
	var stock := dp_stock()
	if not await dp_tap("DriftPostSend"):
		return false
	if not dd_ok(await dp_until(func(): return bool(dp_page().get("sent", false))), "The server accepted the letter"):
		return false
	var record: Dictionary = world.state.get(Drift.KEY, {})
	var posts: Array = record.get("posts", [])
	var mine: Dictionary = posts[posts.size() - 1] if not posts.is_empty() else {}
	dd_ok(posts.size() == year and int(mine.get("year", 0)) == year and str(mine.get("sender", "")) == player_id and str(mine.get("target", "")) == Drift.RESIDENT and str(mine.get("phrase", "")) == choice.phrase and str(mine.get("stamp", "")) == choice.stamp, "The record keeps one preset letter for year %d (%s)" % [year, JSON.stringify(mine)])
	dd_ok(dp_feedback().contains(Drift.host_of(year)), "Feedback names the resident: " + dp_feedback())
	dd_ok(str(app.sound.cue_kind) == "shell_chime", "Sending plays the shell chime (%s)" % str(app.sound.cue_kind))
	dd_ok(bool(dp_page().get("pending", false)) and not bool(dp_page().get("can_send", true)) and dp_stock() == stock, "The reply is pending and nothing was paid or granted")
	dd_ok(not dp_visible("DriftPostSend") and not dp_visible("DriftPostPhrases"), "The composing controls fold away")
	dd_ok(not dp_departed() and not dp_playing() and not dp_visible("DriftPostBoatReplay"),"Sending during the day keeps the boat moored until 18:00")
	# A second letter in the same year is refused by the real rule and changes nothing.
	var before := JSON.stringify(world.state.get(Drift.KEY, {}))
	dp_seq += 1
	var again := world.act(player_id, "dp-again-%d" % dp_seq, Drift.ACTION, desk, "send:calm:shell:resident")
	dd_ok(not bool(again.get("ok", true)) and str(again.get("message", "")).contains("今年已經寄過"), "A second letter this year is refused (%s)" % str(again.get("message", "")))
	dd_ok(JSON.stringify(world.state.get(Drift.KEY, {})) == before, "The refused letter leaves the record untouched")
	await dd_close()
	return true

# ------------------------------------------------------------------ 3. 18:00 optional boat

func dp_departure(year: int, reduced: bool) -> bool:
	await dp_clock(year, Drift.OPEN_FIRST, float(Drift.DEPART_MINUTE) + 5.0)
	var page := dp_page()
	dd_ok(bool(page.get("watching", false)) and bool(page.get("sent", false)) and not bool(page.get("can_send", true)), "From 18:00 the window is closed and the lanterns are on")
	if not await dp_visit("04-desk-evening", "desk"):
		return false
	await dp_fit("evening desk")
	var empty := {"phrase": "", "stamp": "", "target": ""}
	dd_ok(dp_text("DriftPostStatus") == DriftUI.status_text(app.session.snapshot, "desk", empty, false), "The evening status says the letter is on the boat")
	dd_ok(not dp_visible("DriftPostPhrases") and not dp_visible("DriftPostSend"), "No composing controls after 18:00")
	var replay := button("DriftPostBoatReplay")
	var skip := button("DriftPostBoatSkip")
	if not dd_ok(replay != null and skip != null, "The replay and skip buttons exist"):
		return false
	dd_note("Replay button caption: '%s'" % replay.text)
	if not dd_ok(dp_visible("DriftPostBoatReplay") and not dp_departed() and not dp_playing(), "The boat is offered as an optional evening show"):
		return false
	if not await dp_tap("DriftPostBoatReplay"):
		return false
	if reduced:
		dd_ok(not dp_playing() and dp_departed() and not dp_visible("DriftPostBoatSkip"), "Reduced motion replay stays on the static departed boat")
		await capture("05-boat-replay-static")
	else:
		dd_ok(dp_playing() and dp_visible("DriftPostBoatSkip") and not dp_visible("DriftPostBoatReplay"), "Replay starts the animation and offers skip")
		await create_timer(1.5).timeout
		await capture("05-boat-replay")
		if not await dp_tap("DriftPostBoatSkip"):
			return false
		dd_ok(not dp_playing() and dp_visible("DriftPostBoatReplay"), "Skip returns to the departed boat")
	await dd_close()
	return true

# ------------------------------------------------------------------ 4. next morning at the kiosk

func dp_mail_day(year: int) -> bool:
	var phrase := str(dp_sent[year].phrase)
	var stamp := str(dp_sent[year].stamp)
	# 07:50: the boat has not arrived yet.
	await dp_clock(year, Drift.MAIL_DAY, float(Drift.MAIL_MINUTE) - 10.0)
	var page := dp_page()
	var mails: Array = page.get("mail", [])
	dd_ok(dp_phase() == "closed" and bool(page.get("pending", false)) and mails.size() == year - 1, "At 07:50 this year's reply is still pending (%d older letters)" % (year - 1))
	if not await dp_visit("", "mailbox"):
		return false
	var draft := {"phrase": "", "stamp": "", "target": ""}
	dd_ok(dp_text("DriftPostStatus") == DriftUI.status_text(app.session.snapshot, "mailbox", draft, false), "The kiosk status matches the snapshot")
	if year == 1:
		dd_ok(dp_text("DriftPostStatus").contains("八點") and not dp_visible("DriftPostClaim") and not dp_visible("DriftPostMailRows"), "The kiosk says to come back at eight and offers no stamp yet")
	await dd_close()
	# 08:00: the reply is in the box.
	await dp_clock(year, Drift.MAIL_DAY, float(Drift.MAIL_MINUTE))
	page = dp_page()
	mails = page.get("mail", [])
	if not dd_ok(mails.size() == year and not bool(page.get("pending", true)), "At 08:00 the reply has arrived (%d letters)" % mails.size()):
		return false
	var newest: Dictionary = mails[0]
	dd_ok(int(newest.get("year", 0)) == year and str(newest.get("label", "")) == Drift.host_of(year) + Drift.LABEL_RETURN and str(newest.get("message", "")) == str(Drift.REPLIES[phrase])+"\n"+Drift.story_of(year) and str(newest.get("stamp", "")) == stamp, "The newest letter is %s's reply and story" % Drift.host_of(year))
	if not await dp_visit("", "mailbox"):
		return false
	await dp_fit("kiosk")
	dd_ok(dp_node("DriftPostMailRows").get_child_count() == year, "One reading button per letter")
	dd_ok(dp_text("DriftPostMessage").contains("第 %d 年" % year) and dp_text("DriftPostMessage").contains(str(Drift.REPLIES[phrase])), "The newest reply is open on the paper")
	dd_ok(dp_node("DriftPostPaper").get("stamp_texture") != null, "The reply paper carries its stamp")
	await capture("06-kiosk-reply")
	if year == 2:
		if not await dp_tap("DriftPostMail_1"):
			return false
		var older := str(dp_sent[1].phrase)
		dd_ok(dp_text("DriftPostMessage").contains("第 1 年") and dp_text("DriftPostMessage").contains(str(Drift.REPLIES[older])), "Year 1's reply can still be read")
		if not await dp_tap("DriftPostMail_0"):
			return false
	var claim := button("DriftPostClaim")
	if not dd_ok(claim != null and claim.is_visible_in_tree(), "The stamp control is shown at the kiosk"):
		return false
	var stock := dp_stock()
	if year == 1:
		dd_ok(not claim.disabled and claim.text == "領取" + Drift.REWARD_NAME and bool(dp_page().get("can_claim", false)), "The stamp can be claimed")
		if not await dp_tap("DriftPostClaim"):
			return false
		if not dd_ok(await dp_until(func(): return bool(dp_page().get("claimed", false))), "The server granted the stamp"):
			return false
		var person: Dictionary = world.state.players[player_id]
		dd_ok(dp_stock() == stock + 1 and dp_stock() == 1, "Exactly one harbor stamp is in the backpack")
		dd_ok(Collect.kept_story_item(Drift.REWARD, person), "The collection records the stamp as acquired")
		var claims: Dictionary = world.state.get(Drift.KEY, {}).get("claims", {})
		dd_ok(claims.has(player_id) and int(claims[player_id]) == year, "The record keeps the claim year")
		dd_ok(str(app.sound.cue_kind) == "reward", "Claiming plays the reward cue (%s)" % str(app.sound.cue_kind))
		dd_ok(dp_text("DriftPostStatus") == DriftUI.status_text(app.session.snapshot, "mailbox", draft, false) and button("DriftPostClaim").disabled and button("DriftPostClaim").text == "郵票已領取", "The kiosk shows the stamp is kept")
		await capture("07-stamp-claimed")
	else:
		dd_ok(claim.disabled and claim.text == "郵票已領取" and not bool(dp_page().get("can_claim", true)), "The lifetime stamp is already kept")
		await capture("07-kiosk-year-two")
		dp_seq += 1
		var desk: Vector2i = Venue.cell_for(app.session.snapshot)
		var refused := world.act(player_id, "dp-stamp-again-%d" % dp_seq, Drift.ACTION, desk, "claim")
		dd_ok(not bool(refused.get("ok", true)) and str(refused.get("message", "")).contains("已經領過"), "A second stamp is refused (%s)" % str(refused.get("message", "")))
		dd_ok(dp_stock() == stock, "The refused claim leaves the backpack alone")
	await dd_close()
	return true

# ------------------------------------------------------------------ 5. save

func dp_persist(year: int) -> void:
	world.switch_region(Regions.HOME)
	if not dd_ok(world.save(), "The mailbox record saves to the isolated file"):
		return
	var saved := World.new()
	if not dd_ok(saved.load_world(path), "The save reloads (%s)" % str(saved.save_error)):
		return
	var raw: Variant = saved.state.get(Drift.KEY, {})
	dd_ok(Drift.valid(raw, float(saved.state.time)), "The reloaded record is valid")
	if not (raw is Dictionary) or (raw as Dictionary).is_empty():
		dd_ok(false, "The reloaded save keeps the drift post record")
		return
	var posts: Array = (raw as Dictionary).get("posts", [])
	var last: Dictionary = posts[posts.size() - 1] if not posts.is_empty() else {}
	dd_ok(posts.size() == year and str(last.get("phrase", "")) == str(dp_sent[year].phrase) and str(last.get("stamp", "")) == str(dp_sent[year].stamp) and int(last.get("year", 0)) == year, "Reload keeps %d letter(s), newest year %d" % [year, year])
	var claims: Dictionary = (raw as Dictionary).get("claims", {})
	dd_ok(claims.has(player_id) and int(claims[player_id]) == 1, "Reload keeps the year-1 stamp claim")
	var kept: Dictionary = saved.state.players[player_id]
	dd_ok(int(kept.inventory.get(Drift.REWARD, 0)) == 1 and Collect.kept_story_item(Drift.REWARD, kept), "Reload keeps the stamp and its collection acquisition")
	var view := Drift.view(raw, player_id, float(saved.state.time))
	dd_ok(bool(view.get("claimed", false)) and not bool(view.get("can_claim", true)) and (view.get("mail", []) as Array).size() == year, "The reloaded view lists %d letter(s) and a kept stamp" % year)

# ------------------------------------------------------------------ 6. optional: own wooden mailbox at home

func dp_mailbox_spot() -> Vector2i:
	var desk: Vector2i = Venue.cell_for(app.session.snapshot)
	for radius in range(6, 14):
		for dy in range(-radius, radius + 1):
			for dx in range(-radius, radius + 1):
				if maxi(absi(dx), absi(dy)) != radius:
					continue
				var cell := desk + Vector2i(dx, dy)
				if not Regions.land(cell, Drift.REGION) or not Regions.resource(cell, Drift.REGION).is_empty():
					continue
				var tile := World.key(cell)
				var taken := false
				for layer: String in ["objects", "crops", "forest", "roofs"]:
					if world.state.get(layer, {}).has(tile):
						taken = true
				if taken or not world.can_stand(dd_cell(cell)) or route_to(cell).is_empty():
					continue
				return cell
	return Vector2i(-1, -1)

func dp_home_mailbox(year: int) -> void:
	dd_mode = "%s home mailbox" % size_tag
	var spot := dp_mailbox_spot()
	if spot.x < 0:
		dd_note("No free home cell for a wooden mailbox; optional mailbox check skipped")
		return
	var tile := World.key(spot)
	world.state.objects[tile] = {"type": MAILBOX_KIND, "owner": player_id, "items": {}}
	refresh()
	await settle()
	if await walk_to(spot):
		dd_center_on(spot)
		if dd_ok(app.view.interaction_focus() == tile, "The own wooden mailbox is the focused object (got '%s')" % app.view.interaction_focus()):
			await capture("08-home-mailbox")
			await key(KEY_E)
			var link := button("DriftPostHomeMailbox")
			if dd_ok(link != null and link.is_visible_in_tree(), "The mailbox offers the drift post letters"):
				if await dd_tap("DriftPostHomeMailbox"):
					dd_ok(DriftUI.is_open(app) and str(app.modal.get_meta(DriftUI.SITE_META, "")) == "mailbox", "The link opens the festival inbox")
					dd_ok(dp_node("DriftPostMailRows").get_child_count() == year, "The home mailbox lists all %d letters" % year)
					await capture("09-home-mailbox-letters")
			await dd_close()
	world.state.objects.erase(tile)
	refresh()
	await settle()

# ------------------------------------------------------------------ flow

func dp_flow(year: int, reduced: bool) -> bool:
	dd_mode = "%s %s y%d" % [size_tag, "reduced" if reduced else "regular", year]
	if not await dp_invite(year):
		return false
	if not await dp_send_day(year):
		return false
	if not await dp_departure(year, reduced):
		return false
	if not await dp_mail_day(year):
		return false
	dp_persist(year)
	if year == 2:
		await dp_home_mailbox(year)
	return true

func run() -> void:
	create_timer(260.0).timeout.connect(func(): check(false, "Wangan drift post native watchdog"); finish())
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir="):
			output = arg.trim_prefix("--capture-dir=")
	if output.is_empty():
		output = ProjectSettings.globalize_path("res://../work/verification-current/wangan-drift-post/gallery")
	DirAccess.make_dir_recursive_absolute(output)
	if not check(DisplayServer.get_name() != "headless", "Native Windows renderer"):
		finish()
		return
	dp_art_contract()
	path = OS.get_environment("TEMP").path_join("wangan-drift-post-native-%d.json" % OS.get_process_id())
	settings_file = path.get_basename() + ".cfg"
	app = preload("res://main.tscn").instantiate()
	app.village_art_preview = true
	app.settings_path = settings_file
	root.add_child(app)
	app.set_process(false)
	app.session.set_physics_process(false)
	if not check(app.session.host(0, "漂流郵局旅人", path) == OK, "Start isolated island"):
		finish()
		return
	world = app.session.world
	player_id = app.session.profile.token
	world.state.picnic = true
	world.state.board = true
	world.state.chapter_one.shipped = true
	world.state.chapter_one.watered = true
	var person: Dictionary = world.state.players[player_id]
	person.region = Regions.HOME
	var landing: Vector2 = Transit.STATIONS.home.arrival
	person.x = landing.x
	person.y = landing.y
	world.switch_region(Regions.HOME)
	world.state.time = dp_time(1, Drift.INVITE_DAY, 630.0)
	app.playing = true
	app.menu.hide()
	app.hud.show()
	preload("res://scripts/wangan_opening_ui.gd").dismiss(app)
	refresh()
	await settle()
	await dd_clear_ribbon()
	var year := 0
	for extent: Vector2i in [Vector2i(1024, 640), Vector2i(1280, 800)]:
		year += 1
		root.size = extent
		size_tag = "%dx%d" % [extent.x, extent.y]
		app.sound.preferred_text_scale = 3 if extent.x == 1024 else 1
		app._apply_font_scale_tree()
		app.view.reduced_motion = extent.x == 1024
		app.sound.set("reduced_motion", extent.x == 1024)
		await settle()
		if not await dp_flow(year, extent.x == 1024):
			finish()
			return
		if is_instance_valid(app.modal):
			await key(KEY_ESCAPE)
	finish()

func finish() -> void:
	if finished:
		return
	finished = true
	if world != null:
		world.switch_region(Regions.HOME)
	if is_instance_valid(app):
		app.session.shutdown()
	for suffix: String in ["", ".bak", ".bak.staged", ".writer-lock"]:
		if not path.is_empty() and FileAccess.file_exists(path + suffix):
			DirAccess.remove_absolute(path + suffix)
	for file: String in [settings_file, settings_file.get_basename() + "-festival-notices.cfg"]:
		if not settings_file.is_empty() and FileAccess.file_exists(file):
			DirAccess.remove_absolute(file)
	dd_clean_temp()
	print("WANGAN_DRIFT_POST_SCENE checks=%d failures=%d" % [checks, failures])
	quit(int(failures > 0 or checks == 0))
