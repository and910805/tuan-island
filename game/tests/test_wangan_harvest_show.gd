extends SceneTree
## 回歸測試：res://scripts/wangan_harvest_show.gd（望安秋收展）。
## 涵蓋：純規則（時序、物品驗證、多樣性評分、跨年、JSON 重載）＋世界端整合（所有權核對、存檔）。
const Show := preload("res://scripts/wangan_harvest_show.gd")
const Weather := preload("res://scripts/weather.gd")
const World := preload("res://scripts/world.gd")
const Schema := preload("res://scripts/save_schema.gd")
const Calendar := preload("res://scripts/festival_calendar.gd")

const DAY := 1440.0
const YEAR := 56.0 * DAY
## doy 32 = 秋 5 日（OPEN_FIRST）；開放時段 08:00–20:00
const INVITE_T := 31.0 * DAY          # doy 31 秋 4 日（全天邀請）
const OPEN_T := 32.0 * DAY + 480.0   # 秋 5 日 08:00
const MID_T := 32.0 * DAY + 900.0    # 秋 5 日 15:00
const CLOSE_T := 32.0 * DAY + 1200.0 # 秋 5 日 20:00（已關閉）
const REPLAY_T := 33.0 * DAY + 60.0  # 秋 6 日（補展）
const AFTER_T := 34.0 * DAY + 60.0   # 秋 7 日起（已關閉，月宴邀請日）
const NEXT_Y := YEAR + OPEN_T        # 第二年開放

const A := "actor-alpha-h8w3"
const B := "actor-beta-k2n7"
const C := "actor-gamma-p5q1"

var checks := 0
var failures := 0

func expect(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error("FAIL " + message)

func ok_result(r: Dictionary) -> bool:
	return typeof(r.get("ok", null)) == TYPE_BOOL and bool(r["ok"])

func arrange(rec: Dictionary, id: String, t: float, items: String) -> Dictionary:
	var r: Variant = Show.apply(rec, id, "arrange", t, items)
	expect(typeof(r) == TYPE_DICTIONARY, "apply returns Dictionary for arrange")
	var out: Dictionary = r if typeof(r) == TYPE_DICTIONARY else {}
	expect(typeof(out.get("ok", null)) == TYPE_BOOL, "apply has bool ok")
	expect(typeof(out.get("message", null)) == TYPE_STRING and String(out.get("message", "")) != "", "apply has message")
	return out

func passes(rec: Dictionary, id: String, t: float, items: String, msg: String) -> Dictionary:
	var r := arrange(rec, id, t, items)
	expect(ok_result(r), msg + " ok")
	expect(bool(Show.valid(rec)), msg + " keeps record valid")
	return r

func fails(rec: Dictionary, id: String, t: float, items: String, msg: String) -> Dictionary:
	var before: PackedByteArray = var_to_bytes(rec)
	var r := arrange(rec, id, t, items)
	expect(not ok_result(r), msg + " fails")
	expect(var_to_bytes(rec) == before, msg + " leaves record unchanged")
	return r

func vw(rec: Dictionary, id: String, t: float) -> Dictionary:
	var v: Variant = Show.view(rec, id, t)
	expect(typeof(v) == TYPE_DICTIONARY, "view returns Dictionary")
	return v if typeof(v) == TYPE_DICTIONARY else {}

func reload(rec: Dictionary) -> Dictionary:
	var p: Variant = JSON.parse_string(JSON.stringify(rec))
	expect(typeof(p) == TYPE_DICTIONARY, "JSON round trip parses")
	return p if typeof(p) == TYPE_DICTIONARY else {}

func _initialize() -> void:
	section_constants()
	section_calendar()
	section_ceremony_program()
	section_arrange_validation()
	section_timing()
	section_diversity()
	section_quality_items()
	section_once_per_year()
	section_replay()
	section_rollover()
	section_album_legacy()
	section_json_reload()
	section_malformed()
	section_identity()
	section_world_integration()
	section_occupied_venue()
	section_host_patrol()
	section_resident_exhibits()
	section_resident_guest_arrivals()
	print("WANGAN_HARVEST_SHOW_TESTS checks=%d failures=%d" % [checks, failures])
	quit(0 if failures == 0 else 1)

## ─── 常數與基本結構 ───

func section_constants() -> void:
	var cm: Dictionary = (Show as Script).get_script_constant_map()
	expect(String(cm.get("KEY", "")) == "wangan_harvest_show", "KEY")
	expect(String(cm.get("ACTION", "")) == "wangan_harvest_show", "ACTION")
	expect(String(cm.get("VIEW_KEY", "")) == "wangan_harvest_show_view", "VIEW_KEY")
	expect(int(cm.get("OPEN_FIRST", 0)) == 32 and int(cm.get("OPEN_LAST", 0)) == 32, "event is doy 32")
	expect(int(cm.get("INVITE_DAY", 0)) == 31, "invite is doy 31")
	expect(int(cm.get("REPLAY_DAYS", 0)) == 1, "one replay day")
	expect(int(cm.get("YEAR_DAYS", 0)) == Weather.DAYS_PER_SEASON * 4, "YEAR_DAYS matches Weather")
	expect(Weather.season_on_day(32.0) == "autumn", "doy 32 is autumn")
	expect(32 == Weather.DAYS_PER_SEASON * 2 + 4, "doy 32 is 5th day of autumn (1-indexed)")
	expect(int(cm.get("MIN_ITEMS", 0)) == 2 and int(cm.get("MAX_ITEMS", 0)) == 6, "2-6 items")
	var cats: Dictionary = cm.get("CATEGORIES", {})
	expect(cats.size() == 6, "six categories")
	expect(Show.fresh().is_empty() and bool(Show.valid(Show.fresh())), "fresh is empty and valid")
	var v_keys: Array = Show.VIEW_KEYS.duplicate()
	v_keys.sort()
	expect(v_keys == ["arranged", "best", "can_arrange", "items", "log", "phase", "score", "year"], "VIEW_KEYS exact")

## ─── 曆法階段 ───

func section_resident_exhibits() -> void:
	var world := World.new()
	world.state.time = OPEN_T
	expect(world.wangan_harvest_resident_exhibits().is_empty(), "The picnic still unlocks resident exhibition tables")
	world.state.picnic = true
	var first := world.wangan_harvest_resident_exhibits()
	expect(first.size() == 2 and first.all(func(row): return row.has("x") and row.has("y")), "A new world has two resident exhibits even with no player submissions")
	var points := World.wangan_harvest_resident_points({World.WANGAN_HARVEST_RESIDENTS_KEY:first})
	expect(points.size() == 2 and points.values()[0] != points.values()[1], "The exhibits have separate interaction sites")
	world.state.time = NEXT_Y
	var second := world.wangan_harvest_resident_exhibits()
	expect(first.size() == 2 and second.size() == 2 and first[0].name != second[0].name and first[0].items != second[0].items, "Residents and objects rotate through two years")
	for row: Dictionary in first + second:
		expect(row.items.size() >= 2 and row.items.size() <= 3 and row.items.all(func(item): return World.NAMES.has(item)), "Every exhibit uses existing named game items")
	for site: Vector2i in World.WANGAN_HARVEST_RESIDENT_SITES[0]:
		world.state.objects[World.key(site)] = {"type":"chest"}
	var before: Dictionary = world.state.objects.duplicate(true)
	var blocked := world.wangan_harvest_resident_exhibits()
	expect(blocked.size() == 2 and not blocked[0].has("x") and blocked[1].has("x"), "An obstructed table keeps its exhibit available without adding a map point")
	expect(world.state.objects == before, "Player structures remain untouched")
	for moment: float in [INVITE_T, CLOSE_T, REPLAY_T]:
		world.state.time = moment
		expect(world.wangan_harvest_resident_exhibits().is_empty(), "Resident exhibits are exclusive to the official hours")

## ─── 第二年常設展訪客（guest 欄位） ───

func section_resident_guest_arrivals() -> void:
	var world := World.new()
	world.state.picnic = true

	# 第一年開放期：每一列都不含 guest 欄位
	world.state.time = OPEN_T
	var yr1 := world.wangan_harvest_resident_exhibits()
	for row: Dictionary in yr1:
		expect(not row.has("guest"), "Year-1 resident row carries no guest key")

	# 第二年的關鍵時間點
	var arrive1 := YEAR + 32.0 * DAY + 510.0  # 08:30
	var arrive2 := YEAR + 32.0 * DAY + 525.0  # 08:45
	var table_t := YEAR + 32.0 * DAY + 600.0  # 10:00
	var close2  := YEAR + CLOSE_T             # 年二關閉

	# 08:30 前：仍無訪客
	world.state.time = arrive1 - 1.0
	for row: Dictionary in world.wangan_harvest_resident_exhibits():
		expect(not row.has("guest"), "No guest before first staggered arrival")

	# 08:30：恰好一位訪客出現
	world.state.time = arrive1
	var rows_a1 := world.wangan_harvest_resident_exhibits()
	var cnt1 := 0
	for row: Dictionary in rows_a1:
		if row.has("guest"): cnt1 += 1
	expect(cnt1 == 1, "Exactly one second-year guest appears at 08:30")

	# 08:45：第二位訪客出現
	world.state.time = arrive2
	var rows_a2 := world.wangan_harvest_resident_exhibits()
	var cnt2 := 0
	for row: Dictionary in rows_a2:
		if row.has("guest"): cnt2 += 1
	expect(cnt2 == 2, "Second guest joins at 08:45 staggered arrival")

	# 確定性：同一時刻兩次呼叫回傳相同位置
	world.state.time = arrive1 + 7.0
	var snap_a := world.wangan_harvest_resident_exhibits()
	var snap_b := world.wangan_harvest_resident_exhibits()
	for i: int in range(snap_a.size()):
		if not (snap_a[i] as Dictionary).has("guest"): continue
		var ga: Dictionary = snap_a[i]["guest"]
		var gb: Dictionary = snap_b[i]["guest"]
		expect(ga["x"] == gb["x"] and ga["y"] == gb["y"], "Guest position is deterministic at same time (row %d)" % i)

	# 前 25 分鐘每分鐘取樣：格式、可站立性、世界物件不變
	var obj_snap: Dictionary = world.state.objects.duplicate(true)
	for step: int in range(25):
		world.state.time = arrive1 + float(step)
		var rows := world.wangan_harvest_resident_exhibits()
		for row: Dictionary in rows:
			if not row.has("guest"): continue
			var g: Dictionary = row["guest"]
			expect(typeof(g.get("x")) == TYPE_FLOAT,     "guest.x is float  t+%d" % step)
			expect(typeof(g.get("y")) == TYPE_FLOAT,     "guest.y is float  t+%d" % step)
			expect(typeof(g.get("walking")) == TYPE_BOOL,"guest.walking is bool t+%d" % step)
			expect(typeof(g.get("face_left")) == TYPE_BOOL, "guest.face_left is bool t+%d" % step)
			expect(world.can_stand(Vector2(float(g["x"]), float(g["y"]))),
				"Guest stands on walkable terrain at t+%d" % step)
		expect(world.state.objects == obj_snap,
			"World objects unchanged after sampling guests at t+%d" % step)

	# 10:00：兩位訪客都在各自展台旁（距離 ≤ 3 格）
	world.state.time = table_t
	var rows_near := world.wangan_harvest_resident_exhibits()
	var near := 0
	for row: Dictionary in rows_near:
		if not row.has("guest") or not row.has("x"): continue
		var gpos := Vector2(float((row["guest"] as Dictionary)["x"]), float((row["guest"] as Dictionary)["y"]))
		var tpos := Vector2(float(row["x"]), float(row["y"]))
		if gpos.distance_to(tpos) <= 3.0: near += 1
	expect(near == 2, "Both guests are near their exhibitor tables by 10:00")

	# 未放置列（展台被阻擋）：該列無 guest
	for site: Vector2i in World.WANGAN_HARVEST_RESIDENT_SITES[0]:
		world.state.objects[World.key(site)] = {"type":"chest"}
	world.state.time = arrive2
	var blocked := world.wangan_harvest_resident_exhibits()
	if blocked.size() >= 1:
		expect(not (blocked[0] as Dictionary).has("guest"),
			"Guest absent from unplaced (obstructed) resident row")

	# 年二關閉後：整個方法回傳空陣列，無任何 guest
	world.state.time = close2
	var closed := world.wangan_harvest_resident_exhibits()
	expect(closed.is_empty(), "No guest rows returned after year-2 closing")

func section_host_patrol() -> void:
	var world := World.new()
	var day := float(Show.OPEN_FIRST) * DAY
	var dusk := day + Show.CEREMONY_MINUTE
	world.state.time = dusk
	expect(world.wangan_harvest_host().is_empty(), "Host does not appear before the picnic unlock")
	world.state.picnic = true
	world.state.time = dusk - 0.01
	expect(world.wangan_harvest_host().is_empty(), "Host appears only in the evening")
	var walked := false
	var locations := {}
	for offset in range(30):
		world.state.time = dusk + float(offset)
		var row := world.wangan_harvest_host()
		if row.is_empty(): continue
		var position := Vector2(row.x, row.y)
		walked = walked or row.walking
		locations[position] = true
		expect(world.can_stand(position), "Every sampled patrol pose stays on walkable land")
		expect(Vector2i(position.floor()) != Show.CELL, "Host stays off the exhibit furniture")
	expect(walked and locations.size() > 1, "Host actually walks a public route")
	world.state.edges["47,29,W"] = {"type":"edge_wall","owner":"fixture"}
	for step in range(60):
		world.state.time = dusk + float(step) * 0.25
		var row := world.wangan_harvest_host()
		if not row.is_empty():
			expect(world.can_stand(Vector2(row.x, row.y)), "Patrol reroutes around a legacy wall instead of crossing its edge")
	world.state.time = CLOSE_T - 1.0
	var last := world.wangan_harvest_host()
	expect(not last.is_empty() and not last.get("walking", true), "Host stays to view the exhibits before closing")
	world.state.objects[World.key(Show.CELL)] = {"type":"chest"}
	var board := Vector2(World.HUAZHAI.BOARD) + Vector2(0.5, 0.5)
	var moved := world.wangan_harvest_host()
	expect(not moved.is_empty() and Vector2(moved.get("x",INF),moved.get("y",INF)).distance_to(board) < 3.0, "Old-save exhibition keeps a host near the bulletin board")
	world.state.time = CLOSE_T
	expect(world.wangan_harvest_host().is_empty(), "The host leaves when the event closes")
	world.state.time = REPLAY_T + Show.CEREMONY_MINUTE
	expect(world.wangan_harvest_host().is_empty(), "Catch-up day does not bring back the official host")

func section_album_legacy() -> void:
	var rec := Show.fresh()
	passes(rec, A, OPEN_T, "radish,wheat", "first annual card")
	passes(rec, A, YEAR + REPLAY_T, "strawberry_jam,pumpkin,carrot", "catch-up card")
	var court := vw(rec, A, YEAR + REPLAY_T).log as Array
	expect(court[0] == {"year":1,"score":2,"items":["radish","wheat"],"official":true}, "Archived card retains selected crop order")
	expect(court[1] == {"year":2,"score":3,"items":["strawberry_jam","pumpkin","carrot"],"official":false}, "Replay card retains its edition and crops")
	(court[0].items as Array).clear()
	expect(not rec.memories[A].log[0].items.is_empty(), "Album cards do not alias persistent data")
	var legacy := reload(rec)
	legacy.memories[A].log = [{"year":1,"score":2},{"year":2,"score":3}]
	expect(Show.valid(legacy), "Legacy score-only rows remain valid")
	var later := 2 * YEAR + OPEN_T
	var old_cards := vw(legacy, A, later).log as Array
	expect(not old_cards[0].has("items") and old_cards[1].items == ["strawberry_jam","pumpkin","carrot"], "Legacy card shows goods only when the original saved exhibit is recoverable")
	passes(legacy, B, later, "radish,wheat", "someone else opens the third-year exhibition")
	expect(vw(legacy, A, later).log == old_cards, "Latest legacy goods survive rollover by another actor")
	expect((vw(legacy, B, later).log as Array).size() == 1, "Other actors cannot read the first actor's cards")
	var corrupt := legacy.duplicate(true)
	corrupt.memories[A].log[1].items = ["pumpkin", "pumpkin"]
	expect(not Show.valid(corrupt), "Duplicate items cannot be loaded as a card")

func section_ceremony_program() -> void:
	var dusk := Show.OPEN_FIRST * DAY + Show.CEREMONY_MINUTE
	expect(not Show.ceremony_open(dusk - 0.01), "Ceremony unavailable before 18:00")
	expect(Show.ceremony_open(dusk) and Show.ceremony_open(CLOSE_T - 0.01), "Ceremony opens at 18:00 and stays open until closing")
	expect(not Show.ceremony_open(CLOSE_T) and not Show.ceremony_open(dusk + DAY), "Closing and replay never open the ceremony")
	var first := Show.program(1)
	var second := Show.program(2)
	expect(first.title != second.title and first.dialogue != second.dialogue and first.icon != second.icon, "Both annual programs have distinct title, dialogue and icon")
	expect(Show.program(3) == first, "Program rotation repeats predictably")
	var first_mail := Calendar.letter({"time": INVITE_T, "picnic": true}, Show.KEY)
	var second_mail := Calendar.letter({"time": INVITE_T + YEAR, "picnic": true}, Show.KEY)
	expect(str(first_mail.get("body", "")).contains(first.title) and str(first_mail.get("body", "")).contains("18:00"), "Invitation names the first-year theme and ceremony time")
	expect(str(second_mail.get("body", "")).contains(second.title) and first_mail.get("key") != second_mail.get("key"), "Second-year invitation uses the second theme and its own key")
	first.title = "changed"
	expect(Show.program(1).title != first.title, "Caller changes cannot alter the annual program")

func section_calendar() -> void:
	var cases: Array = [
		[0.0, "upcoming", 1],
		[30.0 * DAY + 1439.0, "upcoming", 1],
		[INVITE_T, "invite", 1],
		[INVITE_T + 1439.0, "invite", 1],
		[32.0 * DAY, "invite", 1],               # 秋 5 日 00:00 仍為邀請
		[OPEN_T - 0.001, "invite", 1],
		[OPEN_T, "open", 1],
		[MID_T, "open", 1],
		[CLOSE_T - 0.001, "open", 1],
		[CLOSE_T, "closed", 1],
		[33.0 * DAY - 0.001, "closed", 1],
		[REPLAY_T, "replay", 1],
		[34.0 * DAY - 0.001, "replay", 1],
		[AFTER_T, "closed", 1],
		[YEAR - 0.001, "closed", 1],
		[YEAR, "upcoming", 2],
		[NEXT_Y, "open", 2],
		[-50.0, "upcoming", 1],
		[NAN, "upcoming", 1],
	]
	for cs: Variant in cases:
		var c: Dictionary = Show.calendar((cs as Array)[0])
		var t_val: float = (cs as Array)[0]
		expect(str(c.get("phase", "")) == str((cs as Array)[1]), "phase at t=%s is %s" % [str(t_val), str((cs as Array)[1])])
		expect(int(c.get("year", -1)) == int((cs as Array)[2]), "year at t=%s" % str(t_val))
	expect(Show.calendar(OPEN_T).size() == 2, "calendar has exactly phase and year")
	# 秋 5 日之前不能展示
	var rec := Show.fresh()
	fails(rec, A, INVITE_T, "radish,wheat", "before open cannot arrange")
	expect(rec.is_empty(), "nothing written before open")
	var v := vw(rec, A, OPEN_T - 1.0)
	expect(not bool(v.get("can_arrange", true)), "view locked before open")

## ─── 物品驗證 ───

func section_arrange_validation() -> void:
	var rec := Show.fresh()
	fails(rec, A, OPEN_T, "", "empty arg")
	fails(rec, A, OPEN_T, "radish", "only one item")
	fails(rec, A, OPEN_T, "radish,radish", "duplicate item")
	fails(rec, A, OPEN_T, "ufo_plant,radish", "ineligible item")
	fails(rec, A, OPEN_T, "radish, ,wheat", "blank item in list")
	fails(rec, A, OPEN_T, "radish,wheat,carrot,tomato,pumpkin,lettuce,cabbage", "too many items (7)")
	var long_id := "x".repeat(200)
	fails(rec, A, OPEN_T, "radish," + long_id, "overlong item id")
	expect(rec.is_empty(), "failed arrangements write nothing")
	# 兩件合格就能成功
	var r := passes(rec, A, OPEN_T, "radish,wheat", "two eligible items pass")
	expect(r.has("score") and typeof(r["score"]) == TYPE_INT, "result has int score")
	expect(r.has("items") and (r["items"] as Array).size() == 2, "result echoes item list")

## ─── 時序守門 ───

func section_timing() -> void:
	var rec := Show.fresh()
	for bad_t: float in [0.0, INVITE_T, OPEN_T - 1.0, CLOSE_T, AFTER_T, YEAR - DAY]:
		fails(rec, A, bad_t, "radish,wheat", "arrange blocked at t=%s" % str(bad_t))
	expect(rec.is_empty(), "timing blocks write nothing")
	passes(rec, A, OPEN_T, "radish,wheat", "open time allows arrange")
	var rec2 := Show.fresh()
	passes(rec2, B, REPLAY_T, "tomato,bread", "replay time allows arrange")

## ─── 多樣性評分 ───

func section_diversity() -> void:
	# 單一類別 → 1 分
	var rec := Show.fresh()
	var r := passes(rec, A, OPEN_T, "radish,carrot", "two root crops")
	expect(int(r.get("score", -1)) == 1, "two root crops score 1")
	# 六類齊 → 6 分
	var rec2 := Show.fresh()
	var r2 := passes(rec2, A, OPEN_T, "radish,lettuce,wheat,tomato,bread,ginger", "one from each category")
	expect(int(r2.get("score", -1)) == 6, "one per category scores 6")
	var msg: String = str(r2.get("message", ""))
	expect(msg.find("茂叔") != -1, "message contains resident name")
	# 烹飪品 cooked
	var rec3 := Show.fresh()
	var r3 := passes(rec3, A, OPEN_T, "bread,strawberry_jam", "two cooked items")
	expect(int(r3.get("score", -1)) == 1, "two cooked items score 1")
	# category_of helpers
	expect(Show.category_of("radish") == "roots", "radish is roots")
	expect(Show.category_of("lettuce") == "greens", "lettuce is greens")
	expect(Show.category_of("wheat") == "grains", "wheat is grains")
	expect(Show.category_of("tomato") == "fruits", "tomato is fruits")
	expect(Show.category_of("bread") == "cooked", "bread is cooked")
	expect(Show.category_of("ginger") == "special", "ginger is special")
	expect(Show.category_of("unknown_item") == "", "unknown item has no category")

## ─── quality_ 前綴對應 ───

func section_quality_items() -> void:
	expect(Show.category_of("quality_radish") == "roots", "quality_radish maps to roots")
	expect(Show.category_of("quality_wheat") == "grains", "quality_wheat maps to grains")
	expect(Show.category_of("quality_star_mushroom") == "special", "quality_star_mushroom maps to special")
	expect(Show.category_of("quality_mist_tea") == "special", "quality_mist_tea maps to special")
	# 兩件不同品質的相同基礎 → 只算一個類別
	var rec := Show.fresh()
	var r := passes(rec, A, OPEN_T, "quality_radish,carrot", "quality and base of same category")
	expect(int(r.get("score", -1)) == 1, "quality + base same category = 1 point")
	# 兩種品質可各展示一件，但同一個類別只算一次。
	var rec2 := Show.fresh()
	var r2 := passes(rec2, A, OPEN_T, "radish,quality_radish", "radish and quality_radish are distinct ids")
	expect(int(r2.get("score", -1)) == 1, "same category items score 1")

## ─── 每年一次 ───

func section_once_per_year() -> void:
	var rec := Show.fresh()
	passes(rec, A, OPEN_T, "radish,wheat", "first arrange ok")
	fails(rec, A, MID_T, "tomato,ginger", "second arrange same year blocked")
	# B 可以各自展示
	passes(rec, B, MID_T, "tomato,bread", "B arrange ok")
	expect(not vw(rec, A, OPEN_T).get("can_arrange", true), "A cannot arrange again after submitting")
	expect(vw(rec, C, OPEN_T).get("can_arrange", false), "C has not arranged yet, can arrange")

## ─── 補展期 ───

func section_replay() -> void:
	var rec := Show.fresh()
	fails(rec, A, CLOSE_T, "radish,wheat", "closed after main day")
	passes(rec, A, REPLAY_T, "radish,wheat", "replay arrange ok")
	var r := vw(rec, A, REPLAY_T)
	expect(bool(r.get("arranged", false)), "arranged flag set")
	# 補展後也不能再展示
	fails(rec, A, REPLAY_T + 10.0, "tomato,ginger", "no second arrange in replay")
	# 補展結束後無法再展示
	fails(rec, B, AFTER_T, "radish,wheat", "after replay ended cannot arrange")

## ─── 跨年 ───

func section_rollover() -> void:
	var rec := Show.fresh()
	passes(rec, A, OPEN_T, "radish,wheat,tomato,bread", "year 1 arrange 4 items")
	var v1 := vw(rec, A, OPEN_T)
	expect(int(v1.get("score", -1)) == 4, "year 1 covers roots, grains, fruits and cooking")
	expect(int(v1.get("best", 0)) == 4, "best = 4 after year 1")
	# 下一年：本年進度清空，memories 保留
	var v2 := vw(rec, A, NEXT_Y - 10.0 * DAY)
	expect(int(v2.get("year", -1)) == 2, "view is in year 2")
	expect(not bool(v2.get("arranged", true)), "year 2 arranged is false")
	expect(int(v2.get("best", -1)) == 4, "best score persists across years")
	expect((v2.get("log", []) as Array).size() == 1, "log has year 1 entry")
	# 第二年可再展示
	passes(rec, A, NEXT_Y, "radish,lettuce,wheat,tomato,bread,ginger", "year 2 arrange 6 items")
	var v3 := vw(rec, A, NEXT_Y)
	expect(int(v3.get("score", -1)) == 6, "year 2 score 6")
	expect(int(v3.get("best", -1)) == 6, "best updated to 6")
	expect((v3.get("log", []) as Array).size() == 2, "log has two entries")
	# 舊時間不能改寫新年紀錄
	fails(rec, A, OPEN_T, "carrot,tomato", "stale clock rejected on newer record")

## ─── JSON 重載 ───

func section_json_reload() -> void:
	var rec := Show.fresh()
	passes(rec, A, OPEN_T, "radish,wheat,tomato", "arrange before reload")
	passes(rec, B, MID_T, "bread,ginger", "B arrange before reload")
	var rl := reload(rec)
	expect(bool(Show.valid(rl)), "reloaded valid")
	expect(typeof(rl.get("year")) == TYPE_FLOAT, "reload turns year to float")
	var vA_orig := vw(rec, A, OPEN_T)
	var vA_rl := vw(rl, A, OPEN_T)
	expect(JSON.stringify(vA_orig) == JSON.stringify(vA_rl), "view equal after reload")
	expect(typeof(vA_rl.get("year")) == TYPE_INT, "view year is int after reload")
	expect(typeof(vA_rl.get("score")) == TYPE_INT, "view score is int after reload")
	# 重載後不能再展示
	fails(rl, A, MID_T, "carrot,lettuce", "no duplicate arrange after reload")
	# 未展示的 C 在重載後仍可展示
	passes(rl, C, MID_T, "bread,mist_tea", "C can arrange after reload")
	# 空存檔也有效
	expect(bool(Show.valid({})), "empty record valid")
	var ve := vw({}, A, OPEN_T)
	expect(not bool(ve.get("arranged", true)) and ve.get("log", ["x"]) is Array and (ve.get("log", ["x"]) as Array).is_empty(), "empty record view defaults")

## ─── 格式錯誤存檔 ───

func section_malformed() -> void:
	for raw: Variant in [null, [], "x", 5, 1.5]:
		expect(not bool(Show.valid(raw)), "non-dict %s invalid" % str(raw))
	var base := Show.fresh()
	passes(base, A, OPEN_T, "radish,wheat", "base arrange")
	var keys: Array = base.keys()
	keys.sort()
	expect(keys == ["memories", "players", "year"], "record keys exact")
	var r: Dictionary
	r = base.duplicate(true); r["extra"] = 1
	expect(not bool(Show.valid(r)), "extra key invalid")
	r = base.duplicate(true); r.erase("memories")
	expect(not bool(Show.valid(r)), "missing memories invalid")
	r = base.duplicate(true); r["year"] = 0
	expect(not bool(Show.valid(r)), "year 0 invalid")
	r = base.duplicate(true); r["year"] = 1.5
	expect(not bool(Show.valid(r)), "fractional year invalid")
	r = base.duplicate(true); r["players"] = []
	expect(not bool(Show.valid(r)), "players array invalid")
	var st: Dictionary = (base["players"] as Dictionary)[A].duplicate(true)
	r = base.duplicate(true); (r["players"][A] as Dictionary).erase("score")
	expect(not bool(Show.valid(r)), "missing score key invalid")
	r = base.duplicate(true); (r["players"][A] as Dictionary)["score"] = 7
	expect(not bool(Show.valid(r)), "score > 6 invalid")
	r = base.duplicate(true); (r["players"][A] as Dictionary)["items"] = []
	expect(not bool(Show.valid(r)), "empty items invalid")
	r = base.duplicate(true); (r["players"][A] as Dictionary)["items"] = ["radish"]
	expect(not bool(Show.valid(r)), "single item invalid")
	r = base.duplicate(true); (r["players"][A] as Dictionary)["items"] = ["radish","radish"]
	expect(not bool(Show.valid(r)), "duplicate items invalid")
	r = base.duplicate(true); (r["players"][A] as Dictionary)["items"] = ["radish","ufo"]
	expect(not bool(Show.valid(r)), "ineligible item invalid")
	r = base.duplicate(true); (r["players"][A] as Dictionary)["official"] = 1
	expect(not bool(Show.valid(r)), "int official flag invalid")
	r = base.duplicate(true); (r["players"][A] as Dictionary)["year"] = 2
	expect(not bool(Show.valid(r)), "mismatched year in state invalid")
	r = base.duplicate(true); (r["memories"][A] as Dictionary).erase("best")
	expect(not bool(Show.valid(r)), "missing best in memory invalid")
	r = base.duplicate(true); (r["memories"][A] as Dictionary)["best"] = 7
	expect(not bool(Show.valid(r)), "best > 6 invalid")
	r = base.duplicate(true); r["players"][" " + B] = st
	expect(not bool(Show.valid(r)), "padded actor key invalid")

## ─── 身分與隱私 ───

func section_identity() -> void:
	var rec := Show.fresh()
	passes(rec, A, OPEN_T, "radish,wheat", "A arranges")
	for bad: String in ["", " " + B, B + " ", "a\nb", "x\u0001", B.repeat(20)]:
		var before: PackedByteArray = var_to_bytes(rec)
		var r: Variant = Show.apply(rec, bad, "arrange", OPEN_T, "tomato,bread")
		expect(typeof(r) == TYPE_DICTIONARY and not bool((r as Dictionary).get("ok", true)), "bad actor rejected: '%s'" % bad)
		expect(var_to_bytes(rec) == before, "bad actor leaves record unchanged")
	# view 不洩漏其他玩家身分
	passes(rec, B, MID_T, "bread,ginger", "B arranges")
	for t: float in [OPEN_T, MID_T, AFTER_T, NEXT_Y]:
		for id: String in [A, B, C]:
			var v := vw(rec, id, t)
			var v_keys: Array = v.keys(); v_keys.sort()
			var want_keys: Array = Show.VIEW_KEYS.duplicate(); want_keys.sort()
			expect(v_keys == want_keys, "view has exactly VIEW_KEYS at t=%s for %s" % [str(t), id])
			var js := JSON.stringify(v)
			for other: String in [A, B, C]:
				expect(js.find(other) == -1, "view hides identity of " + other)
	# 純模組原始碼不含敏感詞
	var src: String = FileAccess.get_file_as_string("res://scripts/wangan_harvest_show.gd")
	expect(src != "", "source readable")
	for bad: String in ["http", "Users", "password", "secret", ".tw", "OS.", "Time.", "randi", "randf", "FileAccess"]:
		expect(src.find(bad) == -1, "source has no '%s'" % bad)

## ─── 世界端整合（所有權核對、存檔原子性） ───

func place_actor(world: World, who: String, cell: Vector2i) -> void:
	world.state.players[who].x = cell.x + 0.5
	world.state.players[who].y = cell.y + 0.5

func show_action(world: World, who: String, cell: Vector2i, input: String) -> Dictionary:
	return world.act(who, "harvest-show-%d" % checks, Show.ACTION, cell, input)

func section_world_integration() -> void:
	var w := World.new()
	w.add_player("alice", "米")
	w.add_player("bob", "豆")
	# 設定野餐完成與世界時間（開放時段）
	w.state.picnic = true
	w.state.time = MID_T
	var board := Show.CELL
	place_actor(w, "alice", board)
	# 距離太遠拒絕
	w.state.players["alice"].x = board.x + 10.0
	var far_r := show_action(w, "alice", board, "arrange:radish,wheat")
	expect(not far_r.ok, "too far rejected")
	place_actor(w, "alice", board)
	# 野餐未完成拒絕
	w.state.picnic = false
	var no_picnic := show_action(w, "alice", board, "arrange:radish,wheat")
	expect(not no_picnic.ok, "no picnic rejected")
	w.state.picnic = true
	# 物品不在背包 → 拒絕，狀態不變
	var inv: Dictionary = w.state.players["alice"].inventory
	inv.erase("radish"); inv.erase("wheat")
	var no_stock := show_action(w, "alice", board, "arrange:radish,wheat")
	expect(not no_stock.ok, "no stock in bag rejected")
	expect(not w.state.has(Show.KEY), "no harvest show record written on failure")
	# 物品在背包 → 成功，物品未消耗
	inv["radish"] = 2; inv["wheat"] = 1; inv["tomato"] = 1
	var ok_r := show_action(w, "alice", board, "arrange:radish,wheat,tomato")
	expect(ok_r.ok, "valid arrange with stock ok")
	expect(w.state.has(Show.KEY), "harvest show record written on success")
	expect(int(inv.get("radish", 0)) == 2 and int(inv.get("wheat", 0)) == 1 and int(inv.get("tomato", 0)) == 1,
		"items NOT consumed after display")
	var schema_valid := Schema.validate(w.state.duplicate(true), World.CROPS, World.BUILD, World.RECIPES, World.SIZE, World.TREE_TIME)
	expect(schema_valid, "world state valid after harvest show arrange")
	# 重複展示拒絕
	var dupe := show_action(w, "alice", board, "arrange:radish,wheat,tomato")
	expect(not dupe.ok, "duplicate arrange rejected")
	# 存檔與重載（測試路徑隔離）
	var path := "user://harvest-show-test-%d.json" % Time.get_ticks_usec()
	w.save_path = path
	expect(w.save(), "world saves after harvest show")
	var w2 := World.new()
	expect(w2.load_world(path), "world reloads after harvest show")
	w2.add_player("alice", "米"); w2.add_player("bob", "豆")
	var loaded_rec: Variant = w2.state.get(Show.KEY)
	expect(loaded_rec is Dictionary and Show.valid(loaded_rec), "reloaded harvest show record valid")
	# bob 在重載後仍可展示
	place_actor(w2, "bob", board)
	w2.state.players["bob"].inventory["carrot"] = 1
	w2.state.players["bob"].inventory["bread"] = 1
	var bob_r := w2.act("bob", "harvest-show-b1", Show.ACTION, board, "arrange:carrot,bread")
	expect(bob_r.ok, "bob can arrange after reload")
	# 清除測試存檔
	for suffix: String in ["", ".bak", ".tmp"]:
		if FileAccess.file_exists(path + suffix):
			DirAccess.remove_absolute(path + suffix)
	# 存檔格式：格式錯誤時 schema 拒絕
	var bad_state := w.state.duplicate(true)
	bad_state[Show.KEY] = {"year": 1, "players": {}, "memories": {}, "extra": "corrupt"}
	expect(not Schema.validate(bad_state, World.CROPS, World.BUILD, World.RECIPES, World.SIZE, World.TREE_TIME),
		"corrupt harvest show record rejected by schema")

func section_occupied_venue() -> void:
	var world := World.new()
	world.state.picnic = true
	world.state.time = OPEN_T
	world.add_player("farmer", "島民")
	var tile := World.key(Show.CELL)
	world.state.ground[tile] = {"type": "stone_path"}
	var alternate := World.harvest_show_cell(world.state)
	expect(alternate == World.HUAZHAI.BOARD, "Existing floor moves the exhibit to the board")
	place_actor(world, "farmer", alternate)
	world.state.players.farmer.inventory.radish = 1
	world.state.players.farmer.inventory.wheat = 1
	var outcome := show_action(world, "farmer", alternate, "arrange:radish,wheat")
	expect(outcome.ok and world.state.ground.has(tile), "Alternate venue accepts entries while preserving the farm")
