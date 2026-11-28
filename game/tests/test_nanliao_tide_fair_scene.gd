extends "res://tests/test_nanliao_kite_day_scene.gd"

const Tide := World.NANLIAO_TIDE
const SEAT_FIELD := World.RESIDENT_GOALS.MASTER_BENCH_SEAT

func board() -> bool:
	if not await walk_to(Tide.BOARD+Vector2i.UP):return false
	await key(KEY_E)
	return check(is_instance_valid(app.modal) and button("TideRoute")!=null,"E opens the borrow table")

func click_water(cell:Vector2i) -> void:
	app.action_clock=0
	app.session.rates[1].clear()
	var position:Vector2=app.view.screen(Vector2(cell)+HALF)*app.view.view_zoom()
	for pressed:bool in [true,false]:
		var event:=InputEventMouseButton.new()
		event.button_index=MOUSE_BUTTON_LEFT
		event.position=position
		event.global_position=position
		event.pressed=pressed
		root.push_input(event,true)
	await settle()
	refresh()
	await settle()

func play_day() -> bool:
	var year:=1 if size_tag=="1024x640" else 2
	var annual:=Tide.target(year)
	await kite_time(year,Tide.INVITE_DAY,720.0)
	check(Calendar.letter(app.session.snapshot,Tide.KEY,app.session.own_id).get("host")=="阿潮","The day before the fair brings a letter from 阿潮")
	await kite_time(year,Tide.OPEN_DAY,Tide.OPEN_MINUTE)
	var person:Dictionary=world.state.players[player_id]
	check(Music.local_track(app.session.snapshot,Harbor.REGION,person)==Tide.KEY and ResourceLoader.exists("res://assets/music/%s.ogg"%Tide.KEY),"The festival selects its original BGM")
	if not await board():return false
	await dd_page_fit("tide fair borrow table")
	await capture("tide-borrow")
	if not await dd_tap("TideWatch"):return false
	check(app.map_view.festival_pin==Tide.WATCH,"Spectators can mark the lights before borrowing a rod")
	await capture("tide-watch-map")
	await dd_close()
	if not await walk_to(Tide.WATCH):return false
	await key(KEY_E)
	if not check(person.get(SEAT_FIELD,{}).get("cell")==World.key(Tide.WATCH) and not app.session.snapshot[Tide.VIEW_KEY].joined,"A spectator can sit without borrowing a rod"):return false
	await key(KEY_E)
	check(not person.has(SEAT_FIELD),"Pressing E again stands up")
	if not await board():return false
	if not await dd_tap("TideJoin"):return false
	check(app.session.snapshot[Tide.VIEW_KEY].joined and not app.session.snapshot[Tide.VIEW_KEY].casting,"Borrowing a rod opens the afternoon plan")
	if not await dd_tap("TideRoute"):return false
	check(is_instance_valid(app.map_view) and app.map_view.visible and app.map_view.festival_pin==annual.pin,"The desk marks the year's actual fishing spot")
	await capture("tide-pin")
	await dd_close()
	await kite_time(year,Tide.OPEN_DAY,Tide.CAST_MINUTE+5.0)
	var pin:Vector2i=annual.pin
	if not await walk_to(pin):return false
	dd_center_on(pin)
	await settle()
	app.sound.standard_fishing=false
	app._select_tool("fish")
	var water:=Vector2i(18,pin.y)
	await click_water(water)
	if not check(person.has("fishing"),"Regular mouse input casts into the correct water"):return false
	check(not person.fishing.has("rod"),"The event uses the borrowed rod")
	await capture("tide-cast")
	world.state.time=person.fishing.ready
	refresh()
	await settle()
	await click_water(water)
	check(app.session.snapshot[Tide.VIEW_KEY].score==1 and int(person.inventory.get(annual.fish,0))==0,"Catch records one print and releases the target fish")
	if not await walk_to(Tide.WATCH):return false
	await key(KEY_E)
	check(person.get(SEAT_FIELD,{}).get("cell")==World.key(Tide.WATCH),"Sit by the water before the lights")
	await kite_time(year,Tide.OPEN_DAY,Tide.LIGHT_MINUTE+5.0)
	dd_center_on(Vector2i(21,31))
	await settle()
	check(app.session.snapshot[Tide.VIEW_KEY].lights,"Fish lanterns light up at dusk")
	await capture("tide-seated-lanterns")
	await kite_time(year,Tide.OPEN_DAY,1195.0)
	dd_center_on(Vector2i(21,31))
	await settle()
	await capture("tide-watch-at-night")
	if not await walk_to(Tide.WATCH+Vector2i.RIGHT):return false
	check(not person.has(SEAT_FIELD),"Moving away releases the seat")
	if not await board():return false
	check(app.modal.find_child("TidePrint%d"%year,true,false)!=null,"The annual fish print appears with the year's fish")
	if year==1:
		if not await dd_tap("TideClaim"):return false
	else:
		check(not button("TideClaim").visible,"Second-year catch cannot award another lamp")
	check(int(person.inventory.get(Tide.REWARD,0))==1,"The fish lantern is granted once per character")
	check(Tide.valid(person.get(Tide.KEY,{}),float(world.state.time)),"The real fishing record passes the save rule")
	check(app.modal.find_child("TideStandings",true,false).visible,"The harbor score is visible next to the private prints")
	await dd_page_fit("annual fish print")
	await capture("tide-print")
	await dd_close()
	return true

func finish() -> void:
	if not finished:print("NANLIAO_TIDE_FAIR_SCENE checks=%d failures=%d"%[checks,failures])
	super.finish()
