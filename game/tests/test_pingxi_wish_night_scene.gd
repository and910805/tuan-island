extends "res://tests/test_pingxi_street_scene.gd"

const Wish := World.PINGXI_WISH
const Calendar := preload("res://scripts/festival_calendar.gd")

func wish_view() -> Dictionary:
	return app.session.snapshot[Wish.VIEW_KEY]

func set_wish_time(year: int, day: int, minute: float) -> void:
	world.state.time = float((year-1) * World.WEATHER.DAYS_PER_SEASON * 4 + day) * World.WEATHER.DAY_SECONDS + minute
	refresh()
	await settle()

func visit_sites() -> bool:
	var year := 1 if size_tag == "1024x640" else 2
	var pattern := "plum" if year == 1 else "star"
	await set_wish_time(year,Wish.INVITE_DAY,600.0)
	var letter := Calendar.letter(app.session.snapshot,Wish.KEY,app.session.own_id)
	if not dd_ok(not letter.is_empty() and letter.host==Wish.host_of(year),"Invitation names the current host"):return false
	await set_wish_time(year,Wish.OPEN_FIRST,1000.0)
	if not dd_ok(wish_view().phase=="open" and wish_view().pattern.is_empty(),"Each new year starts with a blank lantern"):return false
	var own: Dictionary = world.state.players[player_id]
	if not dd_ok(Music.local_track(app.session.snapshot,Pingxi.REGION,own)==Wish.KEY and ResourceLoader.exists("res://assets/music/%s.ogg" % Wish.KEY),"The night uses its own score"):return false
	if not await walk_to(Pingxi.SITES.paper):return false
	await key(KEY_E)
	await dd_page_fit("paper lanterns")
	await capture("02-patterns")
	if not await dd_tap("PingxiPaint_river"):return false
	if not await dd_tap("PingxiPaint_" + pattern):return false
	if not dd_ok(wish_view().pattern == pattern, "Choosing a new motif changes the current lantern"):return false
	await dd_close()
	if not await walk_to(Pingxi.SITES.square):return false
	await key(KEY_E)
	if not dd_ok(button("PingxiRelease")==null and not wish_view().can_release,"Before the show a finished design waits for 19:00"):return false
	await dd_close()
	await set_wish_time(year,Wish.OPEN_FIRST,Wish.SHOW_MINUTE + 3.0)
	await capture("03-show-start")
	await set_wish_time(year,Wish.OPEN_FIRST,Wish.SHOW_MINUTE + 7.0)
	await capture("04-show-flight")
	if year == 2:
		await set_wish_time(year,Wish.REPLAY_FIRST,720.0)
		if not dd_ok(wish_view().phase=="replay" and wish_view().pattern==pattern,"The painted lantern carries to the makeup day"):return false
	await key(KEY_E)
	if not await dd_tap("PingxiRelease"):return false
	if not dd_ok(wish_view().finished and wish_view().history.size()==year and int(world.state.players[player_id].inventory.get(Wish.LAMP,0))==1,"The annual card is recorded and the lifetime lamp stays at one"):return false
	await dd_page_fit("release card")
	await capture("05-release")
	if not await dd_tap("PingxiWishAlbum"):return false
	if not dd_ok(app.modal.find_child("PingxiWishCard_%d" % (year-1),true,false)!=null,"The personal album has the annual card"):return false
	await capture("06-album")
	await dd_close()
	return true

func finish() -> void:
	if not finished:print("PINGXI_WISH_SCENE checks=%d failures=%d" % [checks,failures])
	super.finish()
