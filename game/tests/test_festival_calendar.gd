extends SceneTree
## Rule tests for res://scripts/festival_calendar.gd (read-only festival calendar model).
## Public calendar, notice and invitation APIs only.
##
## Dates come from the existing rule authorities (zero-based year day "doy", 56-day year,
## 14 days per season, 1440 minutes per day):
##   huazhai       spring 10 (doy 9), 18:00 (incl.) - 23:00 (excl.); replay from spring 11
##   flower_parade OPEN_FIRST 11..13 (spring 12-14), replay from doy 14
##   dragon_boat   OPEN_FIRST 17..19 (summer 4-6), replay from doy 20
##   moon_supper   invite doy 34, open 35..37 (autumn 8-10), replay from doy 38
##   winter_solst. invite doy 48, open 49..51 (winter 8-10), replay 52..55
## Local rows (salt_mirror, mine_lantern, tea_exhibit, jibei) have no calendar date.
##
## Contract assumptions that the model may contradict (see the report that accompanies this file):
##   * `first`/`last` are accepted as either the season day or the one-based year day.
##   * Local availability reads the existing own_* view keys: own_salt_mirror_night,
##     own_mine_lantern_night, own_tea_travel_exhibit, own_jibei_weir_day, each {"available": bool}.
##   * flower_parade availability reads own_flower_parade.available.
const Model = preload("res://scripts/festival_calendar.gd")
const Lukang = Model.Lukang
const Repair = Model.Repair
const LateStalls = Model.LateStalls
const Chishang = Model.Chishang
const Sanyi = Model.Sanyi
const Day = Model.Day
const Magong = preload("res://scripts/magong_fireworks.gd")
const DAY := 1440.0
const YEAR := 56.0 * 1440.0
const IDS := ["huazhai", "dragon_boat", "moon_supper", "winter_solstice", "flower_parade", "salt_mirror", "mine_lantern", "tea_exhibit", "jibei", "wangan_chime_fair","wangan_harvest_show","dadaocheng_new_year","dongshi_oyster_day","beimen_tasting","wangan_lighthouse","xinshe_flower_market","pingxi_wish_night","nanliao_kite_day","meinong_radish_day","wangan_star_night","lanyang_canal_day","qigu_bird_day","xingang_tile_day","pinglin_winter_tea","xinpu_persimmon_day","wangan_drift_post","donggang_shipwright","nanliao_tide_fair","wangan_seed_fair","yuanli_weaving_day","haikou_wind_night",Magong.KEY,Lukang.KEY,Repair.KEY,LateStalls.KEY,Chishang.KEY,Sanyi.KEY,Day.KEY]
const LOCALS := ["salt_mirror", "mine_lantern", "tea_exhibit", "jibei"]
const PHASES := ["upcoming", "invite", "open", "closed", "replay", "available", "locked"]
const ROW_KEYS := ["id", "title", "place", "region", "season", "first", "last", "window", "phase", "note"]
## id -> [season, season-day first, season-day last, year-day first, year-day last]
const DATED := {
	Chishang.KEY: [2, 13, 13, 41, 41],
	Sanyi.KEY: [2, 4, 4, 32, 32],
	Day.KEY: [1, 14, 14, Day.MAIN_DAY + 1, Day.MAIN_DAY + 1],
	LateStalls.KEY: [3, 9, 10, 51, 52],
	Lukang.KEY: [1, 5, 5, Lukang.MAIN_DAY + 1, Lukang.MAIN_DAY + 1],
	Magong.KEY: [1, Magong.OPEN_FIRST - 13, Magong.OPEN_LAST - 13, Magong.OPEN_FIRST + 1, Magong.OPEN_LAST + 1],
	"wangan_seed_fair": [0, 11, 11, 11, 11],
	"nanliao_tide_fair": [2, 1, 1, 29, 29],
	"pinglin_winter_tea": [3, 7, 7, 49, 49],
	"xingang_tile_day": [0, 3, 3, 3, 3],
	"qigu_bird_day": [2, 13, 14, 41, 42],
	"xinpu_persimmon_day": [2, 11, 11, 39, 39],
	"yuanli_weaving_day": [2, 2, 2, 30, 30],
	"haikou_wind_night": [3, 2, 2, 44, 44],
	"wangan_drift_post": [1, 12, 12, 26, 26],
	"donggang_shipwright": [2, 7, 7, 35, 35],
	"lanyang_canal_day": [0, 6, 6, 6, 6],
	"meinong_radish_day": [3, 4, 4, 46, 46],
	"nanliao_kite_day": [1, 2, 2, 16, 16],
	"wangan_star_night": [1, 7, 7, 21, 21],
	"pingxi_wish_night": [0, 7, 7, 7, 7],
	"huazhai": [0, 10, 10, 10, 10],
	"flower_parade": [0, 12, 14, 12, 14],
	"dragon_boat": [1, 4, 6, 18, 20],
	"moon_supper": [2, 8, 10, 36, 38],
	"winter_solstice": [3, 8, 10, 50, 52],
	"wangan_chime_fair": [2, 12, 12, 40, 40],
	"wangan_harvest_show": [2, 5, 5, 33, 33],
	"xinshe_flower_market": [2, 2, 3, 30, 31],
	"dadaocheng_new_year": [3, 11, 13, 53, 55],
	"dongshi_oyster_day": [1, 10, 11, 24, 25],
}
var checks := 0
var failures := 0

func expect(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error("FAIL " + message)

func t(doy: int, minute: float = 600.0, year: int = 0) -> float:
	return float(year) * YEAR + float(doy) * DAY + minute

func snap(time: float, extra: Dictionary = {}) -> Dictionary:
	var s := {"time": time, "region_id": "home", "picnic": true, "community": {"table": "39,30"}}
	s.merge(extra, true)
	return s

func row(rows: Array, id: String) -> Dictionary:
	for r: Variant in rows:
		if r is Dictionary and str((r as Dictionary).get("id", "")) == id:
			return r
	return {}

func phase_of(time: float, id: String, extra: Dictionary = {}) -> String:
	return str(row(Model.entries(snap(time, extra), "actor-a"), id).get("phase", "<missing>"))

func _init() -> void:
	if not ResourceLoader.exists("res://scripts/festival_calendar.gd"):
		push_error("FAIL festival_calendar.gd is missing")
		quit(1)
		return
	section_shape()
	section_dates()
	section_huazhai_hours()
	section_phases()
	section_locals()
	section_notice()
	section_notice_access()
	section_letters()
	section_programme()
	section_magong()
	section_lukang()
	section_repair_day()
	section_late_stalls()
	section_chishang()
	section_sanyi()
	section_fucheng()
	section_today()
	section_makeup_shortcut()
	section_next_festival()
	section_annual()
	section_no_mutation()
	print("FESTIVAL_CALENDAR checks=%d failures=%d" % [checks, failures])
	quit(1 if failures > 0 else 0)

func section_late_stalls() -> void:
	var id: String = LateStalls.KEY
	expect(phase_of(t(48), id) == "upcoming" and phase_of(t(49), id) == "invite", "Late stalls invite on winter 8")
	expect(phase_of(t(50, 989.0), id) == "invite" and phase_of(t(50, 990.0), id) == "open", "Late stalls open at 16:30 on winter 9")
	expect(phase_of(t(50, 1260.0), id) == "upcoming" and phase_of(t(51, 600.0), id) == "upcoming", "The gap between the two nights is not shown as closed")
	expect(phase_of(t(51, 1259.0), id) == "open" and phase_of(t(51, 1260.0), id) == "closed" and phase_of(t(52), id) == "closed", "Late stalls close at 21:00 on winter 10")
	expect(phase_of(t(50, 1000.0), id, {"picnic": false}) == "locked", "Late stalls stay locked before the picnic")
	var r := row(Model.entries(snap(t(50, 1000.0))), id)
	expect(r.region == "home" and r.title == LateStalls.TITLE and str(r.window).contains("16:30–21:00"), "Late stalls route home with real hours")
	var flat := PackedStringArray()
	for seg: Dictionary in Model.programme(id):
		flat.append("%s %s" % [seg.when, seg.what])
	var text := "
".join(flat)
	expect(Model.programme(id).size() == 3 and text.begins_with("16:30") and text.contains("21:00") and text.contains("印章") and text.contains("舊物"), "Late stalls programme covers snack, wares, repair and stamp")
	# Existing winter events keep their priority while the stalls share the home island.
	expect(Model.today(snap(t(50, 1000.0))).get("id") == "winter_solstice", "The solstice keeps the home shortcut on a shared evening")
	expect(str(Model.notice(snap(t(49)), "a").get("key", "")).begins_with("festival:winter_solstice:"), "The solstice opening outranks the stalls invitation")
	var first := Model.notice(snap(t(50, 1000.0)), "a")
	var second := Model.notice(snap(t(50, 1000.0)), "a", PackedStringArray([first.get("key", "")]))
	expect(str(second.get("key", "")) == "festival:%s:y1:open" % id, "The stalls notice follows once the solstice notice is seen")
	expect(Model.letter(snap(t(51, 1260.0)), id).is_empty() and not Model.letter(snap(t(51, 1259.0)), id).is_empty(), "The stalls letter expires at the final close")
	expect(Model.letter(snap(t(49), {"picnic": false}), id).is_empty(), "No stalls letter before the picnic")

func section_repair_day() -> void:
	for year in [1, 2]:
		var dates := Repair.year_dates(year)
		var wind := int(dates.wind_doy)
		var opening := int(dates.open_doy)
		var early := snap(t(wind - 1, 720.0, year - 1))
		var windy := snap(t(wind, 720.0, year - 1))
		var prior := row(Model.entries(early), Repair.KEY)
		var announced := row(Model.entries(windy), Repair.KEY)
		expect(prior.season == 1 and prior.first == 0 and prior.last == 0 and str(prior.window).contains("第一個晴天"),
			"Repair day remains undated before the wind in year %d" % year)
		expect(Model.letter(early, Repair.KEY).is_empty(), "An invitation isn't sent before the gust")
		expect(announced.first == opening - 13 and announced.last == announced.first and announced.phase == "invite",
			"The gust announces the first safe day")
		expect(Model.letter(windy, Repair.KEY).date == Repair.calendar(windy.time).open_label,
			"Invitation matches the authoritative safe date")
		expect(phase_of(t(opening, Repair.OPEN_MINUTE - 1, year - 1), Repair.KEY) == "invite",
			"Before opening, the row gives the invitation")
		expect(phase_of(t(opening, Repair.OPEN_MINUTE, year - 1), Repair.KEY) == "open",
			"The row switches to open at 09:00")
		expect(phase_of(t(opening, Repair.CLOSE_MINUTE, year - 1), Repair.KEY) == "open",
			"The shelter stays available in the late snack period")
		var closed := snap(t(opening, Repair.SNACK_CLOSE_MINUTE, year - 1))
		expect(phase_of(closed.time, Repair.KEY) == "closed" and Model.letter(closed, Repair.KEY).is_empty(),
			"The row closes after the shelter closes")
		expect(phase_of(t(opening, 720.0, year - 1), Repair.KEY, {"picnic": false}) == "locked",
			"The opening still requires the game's original picnic")
	var programme := Model.programme(Repair.KEY)
	expect(programme.size() == 3 and programme[0].when == "09:00" and programme[1].when == "14:00" and programme[2].when == "18:30",
		"The repair programme gives start, snacks, and closing")

func section_letters() -> void:
	var access := {"own_festival_access": {"flower_parade": true, "dongshi_oyster_day": true, "xinshe_flower_market": true, "nanliao_kite_day": true, "meinong_radish_day": true, "lanyang_canal_day": true, "qigu_bird_day": true, "xingang_tile_day": true, "pinglin_winter_tea": true, "xinpu_persimmon_day": true, "donggang_shipwright": true, "nanliao_tide_fair": true, "yuanli_weaving_day": true, "haikou_wind_night": true},
		"players": {"actor-a": {"name": "小島旅人"}, "actor-b": {"name": "另一位旅人"}}}
	access.own_festival_access[Lukang.KEY] = true
	access.own_festival_access[Model.Day.KEY] = true
	for id: String in DATED:
		var dates: Array = DATED[id]
		var invite := int(dates[3]) - 2
		var last := int(dates[4]) - 1
		var before := Model.letter(snap(t(invite - 1), access), id, "actor-a")
		expect(before.is_empty(), "%s avoids displaying an early invitation" % id)
		var day := snap(t(invite), access)
		var invitation := Model.letter(day, id, "actor-a")
		var row_data := row(Model.entries(day, "actor-a"), id)
		expect(not invitation.is_empty() and invitation.get("title") == row_data.title, "%s has a matching invitation" % id)
		expect(invitation.get("place") == row_data.place, "%s invitation matches the actual venue" % id)
		for field: String in ["host", "date", "time", "body"]:
			expect(not str(invitation.get(field, "")).strip_edges().is_empty(), "%s includes %s" % [id, field])
		expect(invitation.get("recipient") == "小島旅人", "%s greets the current player" % id)
		expect(Model.letter(day, id, "actor-b").get("recipient") == "另一位旅人", "%s uses the requested player" % id)
		expect(Model.letter(snap(t(last), access), id).get("key") == invitation.get("key"), "%s stays readable during the event" % id)
		expect(Model.letter(snap(t(last + 1), access), id).is_empty(), "%s is removed after the final day" % id)
		if id=="donggang_shipwright":
			expect(Model.letter(snap(t(invite,600.0,1),access),id).is_empty(),"Donggang skips the second year")
			expect(Model.letter(snap(t(invite,600.0,2),access),id).is_empty(),"Donggang skips the third year")
			expect(not Model.letter(snap(t(invite,600.0,3),access),id).is_empty(),"Donggang sends again in year four")
		else:
			expect(Model.letter(snap(t(invite, 600.0, 1), access), id).get("key") != invitation.get("key"), "%s sends a new invitation next year" % id)
	expect(Model.letter(snap(t(8), {"picnic": false}), "huazhai").is_empty(), "Locked festivals do not send a letter")
	expect(Model.letter(snap(t(4)), "lanyang_canal_day").is_empty(), "Spring canal invitations require the history plaque")
	expect(Model.letter(snap(t(8), access), "salt_mirror").is_empty(), "An undated event does not send an annual letter")
	var overlap := Model.letters(snap(t(51), access), "actor-a")
	expect(overlap.size() == 3, "Winter Solstice, the late stalls and the New Year Market may all be readable")
	for closing: Array in [["huazhai", 9, 1380.0], ["wangan_chime_fair", 39, 1320.0], ["dadaocheng_new_year", 54, 1320.0]]:
		var id: String = closing[0]
		var day: int = closing[1]
		var minute: float = closing[2]
		expect(not Model.letter(snap(t(day, minute - 1.0), access), id).is_empty(), "%s letter is readable just before closing" % id)
		expect(Model.letter(snap(t(day, minute), access), id).is_empty(), "%s unread letter expires at final closing" % id)
	expect(not Model.letter(snap(t(52, 1400.0), access), "dadaocheng_new_year").is_empty(), "The market invitation stays readable between nights")

func section_programme() -> void:
	var flagship := ["huazhai", "dragon_boat", "moon_supper", "pingxi_wish_night", "wangan_star_night", "wangan_harvest_show"]
	for id: String in flagship:
		var segments: Array = Model.programme(id)
		expect(segments.size() >= 2 and segments.size() <= 3, "%s programme is compact" % id)
		for seg: Variant in segments:
			expect(seg is Dictionary and str(seg.get("when", "")) != "" and str(seg.get("what", "")) != "", "%s segment has when and what" % id)
	var flat := func(id: String) -> String:
		var parts := PackedStringArray()
		for seg: Dictionary in Model.programme(id):
			parts.append("%s %s" % [seg.when, seg.what])
		return "\n".join(parts)
	expect(flat.call("huazhai").contains("18:00 沿路猜燈謎"), "huazhai start time comes from the rule constant")
	expect(flat.call("pingxi_wish_night").contains("16:00 到紙燈舖") and flat.call("pingxi_wish_night").contains("19:00 河岸廣場"), "pingxi painting and releasing have distinct start times")
	expect(flat.call("wangan_star_night").contains("18:00 先到南岸看星圖") and flat.call("wangan_star_night").contains("08:00–20:00"), "star night arrival and replay hours")
	expect(flat.call("wangan_star_night").contains("19:00 賞星或找三個星位") and flat.call("wangan_star_night").contains("觀星棚"), "star night keeps the contest start and rain fallback")
	expect(flat.call("wangan_harvest_show").contains("08:00 帶 2–6 件") and flat.call("wangan_harvest_show").contains("18:00 茂叔"), "harvest show marks the booth opening and ceremony separately")
	var harvest := row(Model.entries(snap(t(32))), "wangan_harvest_show")
	expect(str(harvest.window).contains("08:00–20:00") and not str(harvest.window).contains("全天"), "Harvest exhibition labels the actual limited hours")
	expect(not flat.call("dragon_boat").contains(":") and flat.call("moon_supper").contains("18:00 起 長桌賞月"), "dragon boat has no hours while moon supper marks the evening venue")
	expect(flat.call("beimen_tasting").contains("10:00 到工寮") and flat.call("beimen_tasting").contains("17:30 長桌點燈") and flat.call("beimen_tasting").contains("夏 9–14 日"), "Beimen lists market start, lamp show, and replay dates")
	expect(flat.call("dongshi_oyster_day").contains("09:00–17:00") and flat.call("dongshi_oyster_day").contains("晴天 到棧橋"), "Dongshi distinguishes the workshop hours from fair-weather boat viewing")
	expect(flat.call("wangan_seed_fair").contains("17:30–18:00 到換苗棚看交換桌收市"), "Seed fair advertises the optional finale in its real viewing window")
	var solstice: Array = Model.programme("winter_solstice")
	expect(solstice.size() == 3 and str(solstice[0].when) == "冬 8–10 日 全天" and str(solstice[0].what).contains("搓紅白湯圓各 2 顆") and str(solstice[1].when) == "煮 6 分鐘" and str(solstice[1].what).contains("撈起 3 碗"), "winter solstice programme lists the cooking steps with rule constants")
	expect(solstice.size() == 3 and str(solstice[2].when) == "冬 11 日起" and str(solstice[2].what).contains("補煮"), "winter solstice programme lists the replay start day")
	var chime: Array = Model.programme("wangan_chime_fair")
	expect(chime.size() == 3 and str(chime[0].when) == "09:00" and str(chime[0].what).contains("交換") and str(chime[1].when) == "18:00" and str(chime[1].what).contains("空手也能看") and str(chime[2].when) == "秋 13–14 日" and str(chime[2].what).contains("補玩"), "wind chime fair programme: exchange, evening show, replay days")
	var new_year: Array = Model.programme("dadaocheng_new_year")
	expect(new_year.size() == 2 and str(new_year[0].when) == "17:00–22:00" and str(new_year[0].what).contains("免費試吃") and str(new_year[1].when) == "冬 14 日 全天" and str(new_year[1].what).contains("補辦"), "Dadaocheng new year programme: evening hours, tasting, and replay day")
	var tiles: Array = Model.programme("xingang_tile_day")
	expect(tiles.size() == 3 and str(tiles[0].when) == "09:00–17:00" and str(tiles[0].what).contains("彩磚") and str(tiles[1].when) == "17:00" and str(tiles[1].what).contains("開窯") and str(tiles[2].when) == "春 4 日 09:00–20:00" and str(tiles[2].what).contains("補做"), "Xingang programme: tile submission deadline, kiln reveal, replay hours")
	var winter_tea: Array = Model.programme("pinglin_winter_tea")
	expect(winter_tea.size() == 3 and str(winter_tea[0].when) == "09:00" and str(winter_tea[0].what).contains("泡一壺茶") and str(winter_tea[1].when) == "17:00" and str(winter_tea[1].what).contains("分茶") and str(winter_tea[2].when) == "冬 8 日 09:00–20:00" and str(winter_tea[2].what).contains("補泡"), "Pinglin programme: brewing, evening show, replay hours")
	for id: String in ["", "unknown_event", "salt_mirror"]:
		expect(Model.programme(id).is_empty(), "'%s' has no programme" % id)
	var rows: Array = Model.entries(snap(t(2)), "actor-a")
	expect(rows.size() == IDS.size() and row(rows, "huazhai").keys().size() == ROW_KEYS.size(), "programme leaves row count and keys unchanged")

func section_magong() -> void:
	var first_letter := Model.letter(snap(t(Magong.INVITE_DAY)), Magong.KEY)
	var next_letter := Model.letter(snap(t(Magong.INVITE_DAY) + YEAR), Magong.KEY)
	expect(first_letter.get("host") == "老船長" and next_letter.get("host") == "小栗", "The harbor invitation changes hosts next year")
	expect(str(first_letter.get("body", "")).contains("19:00") and first_letter.get("time") == "16:00–22:00", "The harbor invitation distinguishes arrival from the first show")
	expect(Model.letter(snap(t(Magong.INVITE_DAY), {"picnic": false}), Magong.KEY).is_empty(), "The harbor invitation waits until the picnic")
	for day: int in [Magong.OPEN_FIRST, Magong.OPEN_LAST]:
		var evening := snap(t(day, Magong.SHOW_MINUTE), {"region_id": Magong.REGION})
		expect(phase_of(t(day, Magong.OPEN_MINUTE), Magong.KEY) == "open", "The lantern stalls open at 16:00 on both days")
		expect(Model.today(evening).get("id") == Magong.KEY, "The open-day shortcut prioritizes Magong while visiting the harbor")
		expect(phase_of(t(day, Magong.CLOSE_MINUTE), Magong.KEY) == "closed", "The harbor closes on each evening at 22:00")
	expect(phase_of(t(Magong.OPEN_LAST, 1.0), Magong.KEY) == "upcoming", "Second night appears as upcoming between the shows")
	expect(Model.letter(snap(t(Magong.OPEN_LAST, Magong.CLOSE_MINUTE)), Magong.KEY).is_empty(), "Invitation clears when the final night ends")
	var programme := Model.programme(Magong.KEY)
	expect(programme.size() == 4 and programme[0].when == "16:00–19:00" and programme[1].when == "19:00–22:00" and programme[2].when == "16:00–22:00", "The calendar separates hanging lanterns, watching fireworks, shopping and return passage")

func section_lukang() -> void:
	var eligible := {"own_festival_access": {Lukang.KEY: true}}
	var invited := Model.letter(snap(t(Lukang.INVITE_DAY), eligible), Lukang.KEY)
	var later_invite := Model.letter(snap(t(Lukang.INVITE_DAY) + YEAR, eligible), Lukang.KEY)
	expect(invited.get("host") == "秀枝姨" and later_invite.get("host") == "阿哲", "Lukang invitations rotate between the two hosts")
	expect(str(invited.get("body", "")).contains("田尾") and str(invited.get("body", "")).contains("麵茶") and invited.get("time") == "10:00–16:00", "Lukang invitation gives transit, tasting, and open hours")
	expect(Model.letter(snap(t(Lukang.INVITE_DAY)), Lukang.KEY).is_empty(), "The invitation waits for the Tianwei route unlock")
	expect(phase_of(t(Lukang.MAIN_DAY, Lukang.OPEN_MINUTE - 1), Lukang.KEY, eligible) == "invite", "Lukang's main opening boundary matches the activity")
	expect(phase_of(t(Lukang.MAIN_DAY, Lukang.OPEN_MINUTE), Lukang.KEY, eligible) == "open", "Lukang opens at 10:00")
	expect(phase_of(t(Lukang.MAIN_DAY, Lukang.CLOSE_MINUTE), Lukang.KEY, eligible) == "closed", "The first day closes at 16:00")
	expect(phase_of(t(Lukang.MAKEUP_DAY, Lukang.OPEN_MINUTE), Lukang.KEY, eligible) == "replay", "Makeup day is replay in the pocket calendar")
	var visit := snap(t(Lukang.MAIN_DAY, Lukang.NOON_MINUTE), {"region_id": Lukang.REGION, "own_festival_access": eligible.own_festival_access})
	expect(Model.today(visit).get("id") == Lukang.KEY, "Lukang HUD prioritizes the local activity during the Lanyang overlap")
	expect(phase_of(t(Lukang.MAIN_DAY, Lukang.NOON_MINUTE), "dragon_boat") == "open", "Lanyang dragon boat stays open too")
	var programme := Model.programme(Lukang.KEY)
	expect(programme.size() == 3 and programme[0].when == "10:00" and programme[1].when == "12:00" and programme[2].when == "夏 6 日 10:00–16:00", "Programme covers opening, noon gong, and makeup")

func section_annual() -> void:
	var seed_id := "wangan_seed_fair"
	var tide_id := "nanliao_tide_fair"
	var access := {"own_festival_access": {tide_id: true}}
	var first := row(Model.entries(snap(t(9))), seed_id)
	var second := row(Model.entries(snap(t(9, 600.0, 1))), seed_id)
	expect(first.annual.bring == ["radish", "lettuce", "wheat"] and first.annual.reward == "bluebell_seed" and first.annual.quantity == 3, "First seed fair gives the right packing list")
	expect(second.annual.bring == ["radish", "wheat", "carrot"] and second.annual.reward == "strawberry_seed", "Second seed fair has different stock")
	expect(str(Model.letter(snap(t(9, 600.0, 1)), seed_id).body).contains(second.annual.title), "Seed fair invitation matches this year's market")
	first.annual.bring.clear()
	expect(row(Model.entries(snap(t(9))), seed_id).annual.bring.size() == 3, "Preparation data cannot modify the event rules")
	for index in range(2):
		var snapshot := snap(t(27, 600.0, index), access)
		var forecast := Model.next_festival(snapshot)
		var zone := "棧橋" if index == 0 else "海堤"
		expect(forecast.id == tide_id and str(forecast.annual.title).contains(zone) and forecast.annual.fish == ["sardine", "flounder"][index], "Next festival shows the correct tide and fish for year %d" % (index + 1))
		expect(str(Model.letter(snapshot, tide_id).body).contains(zone), "Tide invitation gives the same location")
	expect(not row(Model.entries(snap(t(27))), tide_id).has("annual"), "Locked event doesn't tease inaccessible preparation")
	var yuanli_id := "yuanli_weaving_day"
	var yuanli_access := {"own_festival_access": {yuanli_id: true}}
	expect(phase_of(t(29, 600.0), yuanli_id) == "locked", "Yuanli is locked until its bus connection is available")
	expect(phase_of(t(29, 540.0), yuanli_id, yuanli_access) == "open", "Yuanli opens at 09:00")
	expect(phase_of(t(30, 1019.0), yuanli_id, yuanli_access) == "replay", "Yuanli stays open for weaving until 17:00 the next day")
	expect(phase_of(t(30, 1020.0), yuanli_id, yuanli_access) == "closed", "Yuanli closes replay at 17:00")
	var first_loom := Model.letter(snap(t(28), yuanli_access), yuanli_id)
	var next_loom := Model.letter(snap(t(28, 600.0, 1), yuanli_access), yuanli_id)
	expect(first_loom.get("host") != next_loom.get("host"), "Yuanli's letter names the current year's weaving masters")
	var haikou_id := "haikou_wind_night"
	var haikou_access := {"own_festival_access": {haikou_id: true}}
	var first_wind := Model.letter(snap(t(42), haikou_access), haikou_id)
	var next_wind := Model.letter(snap(t(42, 600.0, 1), haikou_access), haikou_id)
	expect(str(first_wind.body).contains("海口晚潮") and str(next_wind.body).contains("落山風謠"), "Haikou announces the year's concert regardless of the Donggang festival cycle")
	expect(phase_of(t(43, 540.0), haikou_id, haikou_access) == "open", "Haikou opens at 09:00")
	expect(phase_of(t(44, 1019.0), haikou_id, haikou_access) == "replay", "Haikou offers next-day practice")
	expect(phase_of(t(43, 600.0), haikou_id) == "locked", "The concert is hidden until the coastal route is unlocked")

func section_chishang() -> void:
	var id: String = Chishang.KEY
	# Dates and hours come from chishang_rice_feast.gd: autumn 12 invite, 13 09:00–21:00, 14 makeup 09:00–18:00.
	expect(phase_of(t(38), id) == "upcoming", "Chishang is upcoming before autumn 12")
	expect(phase_of(t(39), id) == "invite", "Chishang invites on autumn 12")
	expect(phase_of(t(40, 539.0), id) == "invite", "Chishang is still an invitation before 09:00 on autumn 13")
	expect(phase_of(t(40, 540.0), id) == "open", "Chishang opens at 09:00 on autumn 13")
	expect(phase_of(t(40, 1259.0), id) == "open", "Chishang stays open until 21:00")
	expect(phase_of(t(40, 1260.0), id) == "closed", "Chishang closes at 21:00")
	expect(phase_of(t(41, 540.0), id) == "replay", "Chishang makeup opens at 09:00 on autumn 14")
	expect(phase_of(t(41, 1080.0), id) == "closed", "Chishang makeup ends at 18:00")
	expect(phase_of(t(55), id) == "closed", "Chishang stays closed to the year end")
	expect(phase_of(t(39, 600.0, 1), id) == "invite", "Chishang invites again the next year")
	# Gate: picnic fallback, own_festival_access wins when present.
	expect(phase_of(t(39), id, {"picnic": false}) == "locked", "Chishang waits for the picnic")
	expect(phase_of(t(39), id, {"own_festival_access": {id: false}}) == "locked", "Server access can keep Chishang closed")
	expect(phase_of(t(39), id, {"picnic": false, "own_festival_access": {id: true}}) == "invite", "Server access is preferred over the picnic fallback")
	expect(phase_of(t(39), id, {"picnic": false, "own_festival_access": {"other": true}}) == "locked", "Missing access key falls back to the picnic")
	var r := row(Model.entries(snap(t(40)), "a"), id)
	expect(str(r.get("region", "")) == Model.Transit.CHISHANG_REGION, "Chishang routes to the transit region")
	expect(str(r.get("window", "")).contains("09:00–21:00") and str(r.window).contains("17:30") and str(r.window).contains("09:00–18:00") and str(r.window).contains("秋 12 日"), "Window lists invite, hours, show and makeup")
	expect(str(r.get("note", "")).contains(Model.Transit.CHISHANG_MODE) and str(r.note).contains("空手"), "Note explains the shuttle and that watching is free")
	# Day itinerary: opening at the threshing shed, 14:00 host at the field stove, 17:30 reveal, next-day makeup.
	expect(Chishang.KITCHEN_ARRIVAL == 840 and Chishang.SHOW_MINUTE == 1050, "Itinerary times come from the host walk constants")
	for year: int in [0, 1]:
		var host_name: String = Chishang.host_for_year(int(Chishang.calendar(t(40, 600.0, year)).year)).name
		var other_name: String = Chishang.HOSTS[(year + 1) % 2].name
		for at: float in [t(39, 600.0, year), t(40, 900.0, year), t(41, 600.0, year)]:
			var programme: Array = Model.programme(id, snap(at))
			var label := "year %d day %d" % [year + 1, int(at / DAY) % 56]
			expect(programme.size() == 4, "Chishang itinerary has four stops (%s)" % label)
			if programme.size() != 4:
				continue
			expect(programme[0].when == "09:00–21:00" and str(programme[0].what).begins_with("開場") and str(programme[0].what).contains("打穀棚"),
				"Chishang opens at the threshing shed (%s)" % label)
			expect(programme[1].when == "14:00" and str(programme[1].what).contains("田邊灶") and str(programme[1].what).contains(host_name)
				and not str(programme[1].what).contains(other_name), "14:00 meets this year's farmer %s at the field stove (%s)" % [host_name, label])
			expect(programme[2].when == "17:30" and str(programme[2].what).contains("揭鍋") and str(programme[2].what).contains("空手"),
				"17:30 reveal needs no materials (%s)" % label)
			expect(programme[3].when == "秋 14 日 09:00–18:00" and str(programme[3].what).contains("補辦") and str(programme[3].what).contains("17:30")
				and str(programme[3].what).contains("揭鍋"), "Next-day makeup keeps the reveal (%s)" % label)
		var letter_host := str(Model.letter(snap(t(39, 600.0, year)), id, "").get("host", ""))
		expect(letter_host == host_name and str(row(Model.entries(snap(t(40, 600.0, year))), id).note).contains(host_name),
			"Itinerary, letter and note agree on the year %d farmer" % (year + 1))
	expect(Chishang.host_for_year(0).name != Chishang.host_for_year(1).name, "First and second years have different farmers")
	var generic: Array = Model.programme(id)
	expect(generic.size() == 4 and str(generic[1].what).contains("輪值農友") and str(generic[1].what).contains("田邊灶"),
		"Without a snapshot the itinerary does not guess a farmer")
	var preview := Model.programme(id, snap(t(55)), 2)
	expect(preview.size() == 4 and str(preview[1].what).contains(Chishang.HOSTS[1].name), "A next-year preview names the next-year farmer")
	# Two local hosts alternate by the feast's own year.
	var letter0 := Model.letter(snap(t(39)), id, "")
	var letter1 := Model.letter(snap(t(39, 600.0, 1)), id, "")
	var letter2 := Model.letter(snap(t(39, 600.0, 2)), id, "")
	expect(letter0.get("host") == Chishang.HOSTS[0].name and letter1.get("host") == Chishang.HOSTS[1].name and letter2.get("host") == letter0.get("host"), "Chishang hosts alternate every year")
	expect(str(letter0.get("time", "")) == "09:00–21:00" and str(letter0.get("date", "")) == "秋 13 日" and str(letter0.get("body", "")).contains("17:30"), "Chishang letter gives date, hours and show")
	expect(str(letter1.get("body", "")).contains(Chishang.APPROACHES[Chishang.HOSTS[1].approach]), "The letter names this year's approach")
	expect(not Model.letter(snap(t(40, 480.0)), id, "").is_empty(), "The letter is readable on the morning of the feast")
	expect(Model.letter(snap(t(40, 1260.0)), id, "").is_empty(), "The letter expires at 21:00")
	# Overlaps keep existing priority: Qigu (same days) and the chime fair (autumn 12) win ties.
	var birds := {"own_festival_access": {"qigu_bird_day": true}}
	expect(Model.today(snap(t(40), birds)).get("id") == "qigu_bird_day", "Qigu keeps the today shortcut on a tie at home")
	expect(Model.today(snap(t(40), birds.merged({"region_id": "chishang"}))).get("id") == id, "In Chishang the local feast is shown first")
	expect(Model.today(snap(t(40))).get("id") == id, "Chishang fills the shortcut when nothing else is open")
	expect(Model.today(snap(t(41, 600.0))).get("id", "") != id, "Makeup is not advertised as the main event")
	expect(str(Model.notice(snap(t(39)), "a").get("key", "")).begins_with("festival:wangan_chime_fair:"), "The open chime fair outranks the Chishang invitation")
	expect(Model.next_festival(snap(t(39), birds)).get("id") == "qigu_bird_day", "Next-festival ties keep the earlier event")
	expect(Model.next_festival(snap(t(39), birds.merged({"region_id": "chishang"}))).get("id") == id, "Next-festival tie prefers the current region")

func section_sanyi() -> void:
	# Dates and hours come from sanyi_wood_grain_day.gd: autumn 3 invite, autumn 4 10:00–20:00 (17:00 gallery), autumn 6 10:00–17:00 catch-up.
	var id: String = Sanyi.KEY
	var access := {"own_festival_access": {id: true}}
	expect(phase_of(t(29), id, access) == "upcoming" and phase_of(t(30), id, access) == "invite", "Sanyi invites on autumn 3")
	expect(phase_of(t(31, 599.0), id, access) == "invite" and phase_of(t(31, 600.0), id, access) == "open", "Sanyi opens at 10:00 on autumn 4")
	expect(phase_of(t(31, 1199.0), id, access) == "open" and phase_of(t(31, 1200.0), id, access) == "closed", "Sanyi closes at 20:00")
	expect(phase_of(t(32, 700.0), id, access) == "closed" and phase_of(t(33, 599.0), id, access) == "closed", "Sanyi rests on autumn 5")
	expect(phase_of(t(33, 600.0), id, access) == "replay" and phase_of(t(33, 1019.0), id, access) == "replay" and phase_of(t(33, 1020.0), id, access) == "closed", "Sanyi catch-up is 10:00–17:00 on autumn 6")
	# Unlock: server flag, the Yuanli flag (same gate), or a full-state snapshot; never from picnic alone.
	expect(phase_of(t(31, 700.0), id) == "locked", "Sanyi is locked without the tea-route unlock")
	expect(phase_of(t(31, 700.0), id, {"own_festival_access": {Model.Yuanli.KEY: true}}) == "open", "Sanyi follows the Yuanli gate away from Sanyi")
	expect(phase_of(t(31, 700.0), id, {"own_festival_access": {id: false, Model.Yuanli.KEY: true}}) == "locked", "An explicit Sanyi flag wins")
	var done := {"board": true, "chapter_one": {"shipped": true, "watered": true, "harvests": {}}}
	expect(phase_of(t(31, 700.0), id, done) == "open", "A full-state snapshot uses Transit.tea_unlocked")
	expect(phase_of(t(31, 700.0), id, {"board": true, "chapter_one": {"shipped": true, "watered": false, "harvests": {}}}) == "locked", "An unfinished chapter stays locked")
	expect(phase_of(t(31, 700.0), id, {"board": true, "chapter_one": {"shipped": true}}) == "locked", "A partial chapter record stays locked")
	# Works from every region; the row routes to Sanyi.
	for region: String in ["home", "beimen", "nanliao", "sanyi"]:
		expect(phase_of(t(31, 700.0), id, access.merged({"region_id": region})) == "open", "Sanyi phase is visible from %s" % region)
	var r := row(Model.entries(snap(t(31, 700.0), access)), id)
	expect(r.region == "sanyi" and r.title == Sanyi.TITLE and r.season == 2 and r.first == 4 and r.last == 4, "Sanyi row has the real region and date")
	expect(str(r.place).contains("三義") and str(r.place).contains("木紋工坊") and str(r.place).contains("窗牌展示架"), "Sanyi row names the workbench and rack")
	for part: String in ["秋 4 日", "10:00–20:00", "秋 3 日收請帖", "17:00", "秋 6 日 10:00–17:00"]:
		expect(str(r.window).contains(part), "Sanyi window includes %s" % part)
	for part: String in ["南寮漁港站牌", "山線公車", "免費原木色", "17:00", "窗牌", "秋 6 日"]:
		expect(str(r.note).contains(part), "Sanyi note includes %s" % part)
	# Annual teacher follows the clock year.
	var year1 := row(Model.entries(snap(t(31, 700.0), access)), id)
	var year2 := row(Model.entries(snap(t(31, 700.0, 1), access)), id)
	expect(year1.annual.teacher == "樟伯" and year1.annual.pattern == "水波紋" and year2.annual.teacher == "桐姨" and year2.annual.pattern == "年輪紋", "Annual teacher alternates by year")
	expect(year1.annual.reward == Sanyi.REWARD and not row(Model.entries(snap(t(31, 700.0))), id).has("annual"), "Annual data waits for the unlock")
	# Letter.
	var first := Model.letter(snap(t(30), access), id, "a")
	var second := Model.letter(snap(t(30, 600.0, 1), access), id, "a")
	expect(first.host == "樟伯" and second.host == "桐姨" and first.key != second.key, "Letter names this year's teacher")
	expect(first.date == "秋 4 日" and first.time == "10:00–20:00" and first.place == r.place, "Letter gives the real date, hours and venue")
	for part: String in ["南寮漁港站牌", "山線公車", "水波紋", "木紋工坊", "工坊蓋章處", "免費原木色", "17:00", "窗牌展示架", "秋 6 日 10:00–17:00"]:
		expect(str(first.body).contains(part), "Sanyi letter includes %s" % part)
	expect(str(second.body).contains("年輪紋") and str(second.body).contains("桐姨"), "Next year's letter changes pattern")
	expect(Model.letter(snap(t(29), access), id).is_empty() and Model.letter(snap(t(30), {}), id).is_empty(), "No early or locked letter")
	expect(not Model.letter(snap(t(31, 1199.0), access), id).is_empty() and Model.letter(snap(t(31, 1200.0), access), id).is_empty(), "The letter expires at 20:00")
	expect(Model.letter(snap(t(32), access), id).is_empty(), "No letter after the main day")
	# Programme, before and after the year turns.
	var plan: Array = Model.programme(id, snap(t(30), access))
	var plan2: Array = Model.programme(id, snap(t(30, 600.0, 1), access))
	expect(plan.size() == 3 and plan[0].when == "10:00" and plan[1].when == "17:00–20:00" and plan[2].when == "秋 6 日 10:00–17:00", "Sanyi programme times come from the rule")
	expect(str(plan[0].what).contains("樟伯") and str(plan[0].what).contains("免費原木色") and str(plan[1].what).contains("展示架") and str(plan2[0].what).contains("桐姨"), "Programme teacher follows the snapshot clock")
	expect(str(Model.programme(id, snap(t(30), access), 2)[0].what).contains("桐姨") and str(Model.programme(id, {}, 3)[0].what).contains("樟伯"), "Preview year overrides the clock")
	expect(str(Model.programme(id)[0].what).contains("今年的師傅"), "Programme without a year stays generic")
	# Shortcuts.
	var morning := Model.today(snap(t(31, 540.0), access))
	expect(morning.get("id") == id and morning.get("phase") == "invite" and morning.get("count") == 1, "Autumn 4 morning advertises the workshop")
	expect(Model.today(snap(t(31, 700.0), access.merged({"region_id": "sanyi"}))).get("phase") == "open", "Today shows the workshop open")
	expect(Model.today(snap(t(33, 700.0), access)).get("id", "") != id, "Catch-up is not advertised as the main day")
	var forecast := Model.next_festival(snap(t(29), access))
	expect(forecast.get("id") == id and forecast.get("days_until") == 2 and forecast.get("date_label") == "秋 4 日" and forecast.annual.teacher == "樟伯", "Next festival points at autumn 4 with the teacher")
	expect(Model.next_festival(snap(t(29, 600.0, 1), access)).annual.teacher == "桐姨", "Next festival uses the next year's teacher")
	expect(Model.next_festival(snap(t(31, 700.0), access)).get("id", "") != id and Model.next_festival(snap(t(29))).get("id", "") != id, "Past or locked workshop is not forecast")
	var invite := Model.notice(snap(t(30, 600.0), access), "a")
	expect(str(invite.get("key", "")) == "festival:%s:y1:invite" % id and str(invite.text).contains("秋 4 日 10:00–20:00"), "Invitation notice gives date and hours")
	expect(str(Model.notice(snap(t(31, 700.0), access.merged({"region_id": "sanyi"})), "a").get("key", "")) == "festival:%s:y1:open" % id, "Opening notice appears in Sanyi")
	expect(Model.notice(snap(t(31, 700.0), access.merged({"region_id": "beimen"})), "a").is_empty(), "No notice in an unrelated region")
	# Neighbouring events keep their own dates and phases.
	var both := access.duplicate(true)
	both.own_festival_access[Chishang.KEY] = true
	both.own_festival_access["yuanli_weaving_day"] = true
	expect(phase_of(t(29, 540.0), "yuanli_weaving_day", both) == "open" and phase_of(t(32, 600.0), "wangan_harvest_show", both) == "open", "Yuanli and the harvest show keep their dates")
	expect(phase_of(t(31, 700.0), "wangan_harvest_show", both) == "invite" and phase_of(t(39, 600.0), "wangan_chime_fair", both) == "open" and phase_of(t(40, 600.0), Chishang.KEY, both) == "open", "Autumn invitations and the chime fair are unchanged")

func section_fucheng() -> void:
	# Dates and hours come from fucheng_qixi_day.gd: summer 13 invite, summer 14 15:00–21:30 (17:30–18:30 show), autumn 1 10:00–17:00 catch-up.
	var id: String = Day.KEY
	var access := {"own_festival_access": {id: true}}
	expect(phase_of(t(25), id, access) == "upcoming" and phase_of(t(26), id, access) == "invite", "Fucheng invites on summer 13")
	expect(phase_of(t(27, 899.0), id, access) == "invite" and phase_of(t(27, 900.0), id, access) == "open", "Fucheng opens at 15:00 on summer 14")
	expect(phase_of(t(27, 1289.0), id, access) == "open" and phase_of(t(27, 1290.0), id, access) == "closed", "Fucheng closes at 21:30")
	# Catch-up crosses into autumn, while the row stays in the summer tab.
	expect(phase_of(t(28, 599.0), id, access) == "closed" and phase_of(t(28, 600.0), id, access) == "replay", "Catch-up opens at 10:00 on autumn 1")
	expect(phase_of(t(28, 1019.0), id, access) == "replay" and phase_of(t(28, 1020.0), id, access) == "closed" and phase_of(t(29, 700.0), id, access) == "closed", "Catch-up ends at 17:00")
	var r := row(Model.entries(snap(t(27, 1000.0), access)), id)
	expect(r.region == "fucheng" and r.title == Day.TITLE and r.season == 1 and r.first == 14 and r.last == 14, "Fucheng row has the real region and date")
	for part: String in ["夏 14 日", "15:00–21:30", "夏 13 日收請帖", "17:30–18:30", "秋 1 日 10:00–17:00"]:
		expect(str(r.window).contains(part), "Fucheng window includes %s" % part)
	for part: String in ["麻豆柚園站牌", "府城公車", "小棠", "擇一", "17:30–18:30", "秋 1 日", "沒有演出"]:
		expect(str(r.note).contains(part), "Fucheng note includes %s" % part)
	# Unlock: server flag first, otherwise picnic plus the Beimen salt summary; never picnic alone.
	expect(phase_of(t(27, 1000.0), id) == "locked", "A fresh snapshot keeps Fucheng locked")
	expect(phase_of(t(27, 1000.0), id, {"picnic": false, "own_festival_access": {id: true}}) == "open", "The server flag decides, even without the local picnic")
	expect(phase_of(t(27, 1000.0), id, {"own_festival_access": {id: false}, Model.Tasting.VIEW_KEY: {"available": true}}) == "locked", "An explicit false flag wins")
	expect(phase_of(t(27, 1000.0), id, {Model.Tasting.VIEW_KEY: {"available": true}}) == "open", "The salt summary is the fallback")
	expect(phase_of(t(27, 1000.0), id, {"picnic": false, Model.Tasting.VIEW_KEY: {"available": true}}) == "locked", "The fallback also needs the picnic")
	expect(phase_of(t(27, 1000.0), id, {Model.Tasting.VIEW_KEY: {"available": false}}) == "locked" and phase_of(t(27, 1000.0), id, {Model.Tasting.VIEW_KEY: 7}) == "locked", "A closed or malformed salt summary stays locked")
	expect(not row(Model.entries(snap(t(27, 1000.0))), id).has("annual") and Model.letter(snap(t(26)), id).is_empty() and Model.programme(id, snap(t(26))).size() >= 3, "Locked rows carry no annual card or letter")
	for region: String in ["home", "beimen", "madou", "fucheng"]:
		expect(phase_of(t(27, 1000.0), id, access.merged({"region_id": region})) == "open", "Fucheng phase is visible from %s" % region)
	# Annual protagonist rotates with the clock year; the reward id is the rule's.
	var year1 := row(Model.entries(snap(t(27, 1000.0), access)), id)
	var year2 := row(Model.entries(snap(t(27, 1000.0, 1), access)), id)
	expect(year1.annual.protagonist == "小棠" and year2.annual.protagonist == "阿澄" and year1.annual.wish != year2.annual.wish, "Annual protagonist alternates by year")
	expect(year1.annual.reward == Day.REWARD and not year1.annual.has("bring") and not year1.annual.has("follow_up"), "Annual card has the reward id and no bring list; year 1 has no follow-up")
	expect(year2.annual.follow_up == Day.follow_up(2).text and str(year2.annual.follow_up).contains("小棠"), "Year 2 recalls the previous protagonist")
	# Letter.
	var first := Model.letter(snap(t(26), access), id, "a")
	var second := Model.letter(snap(t(26, 600.0, 1), access), id, "a")
	expect(first.host == "小棠" and second.host == "阿澄" and first.key != second.key, "Letter names this year's protagonist")
	expect(first.date == "夏 14 日" and first.time == "15:00–21:30" and first.place == r.place, "Letter gives the real date, hours and venue")
	for part: String in ["麻豆柚園站牌", "府城公車", "祝福紙桌", "免費茶席", "擇一", "17:30–18:30", "巷口小舞台", "秋 1 日 10:00–17:00"]:
		expect(str(first.body).contains(part), "Fucheng letter includes %s" % part)
	expect(not str(first.body).contains("小棠把") and str(second.body).contains("小棠把") and str(second.body).contains("阿澄"), "Only later letters include the previous follow-up")
	expect(Model.letter(snap(t(25), access), id).is_empty() and not Model.letter(snap(t(27, 1289.0), access), id).is_empty() and Model.letter(snap(t(27, 1290.0), access), id).is_empty(), "The letter spans invite day to 21:30")
	expect(Model.letter(snap(t(28, 700.0), access), id).is_empty(), "No letter during catch-up")
	# Programme.
	var plan: Array = Model.programme(id, snap(t(26), access))
	expect(plan.size() == 3 and plan[0].when == "15:00" and plan[1].when == "17:30–18:30" and plan[2].when == "秋 1 日 10:00–17:00", "Programme times come from the rule")
	expect(str(plan[0].what).contains("小棠") and str(plan[1].what).contains("空手") and str(plan[2].what).contains("沒有演出"), "Programme names the protagonist, the show and the catch-up")
	var plan2: Array = Model.programme(id, snap(t(26, 600.0, 1), access))
	expect(plan2.size() == 4 and str(plan2[0].what).contains("阿澄") and plan2[3].when == "近況" and str(plan2[3].what).contains("小棠"), "Year 2 programme adds a compact follow-up")
	expect(str(Model.programme(id, {}, 3)[0].what).contains("小棠") and str(Model.programme(id)[0].what).contains("今年的少年"), "Preview year overrides the clock; no year stays generic")
	# Shortcuts and notices.
	# Picnic off so that only the server-flagged street competes for the shortcuts.
	var quiet := {"picnic": false, "own_festival_access": {id: true}}
	var morning := Model.today(snap(t(27, 540.0), quiet))
	expect(morning.get("id") == id and morning.get("phase") == "invite", "Summer 14 morning advertises the street")
	expect(Model.today(snap(t(28, 700.0), quiet)).get("id", "") != id, "Catch-up is not advertised as the main day")
	var forecast := Model.next_festival(snap(t(25), quiet))
	expect(forecast.get("id") == id and forecast.get("days_until") == 2 and forecast.get("date_label") == "夏 14 日" and forecast.annual.protagonist == "小棠", "Next festival points at summer 14 with the protagonist")
	var next_year := Model.next_festival(snap(t(25, 600.0, 1), quiet))
	expect(next_year.get("id") == id and next_year.annual.protagonist == "阿澄", "Next year's forecast rotates")
	expect(Model.next_festival(snap(t(25), {"picnic": false})).get("id", "") != id, "A locked street is not forecast")
	var invite := Model.notice(snap(t(26, 600.0), access.merged({"region_id": "fucheng"})), "a")
	expect(str(invite.get("key", "")) == "festival:%s:y1:invite" % id and str(invite.text).contains("夏 14 日 15:00–21:30"), "Invitation notice gives date and hours")
	expect(Model.notice(snap(t(27, 1000.0), access.merged({"region_id": "beimen"})), "a").is_empty(), "No notice in an unrelated region")
	# The Wangan Qixi star night keeps its own date.
	expect(phase_of(t(20, 1200.0), "wangan_star_night") == "open" and phase_of(t(27, 1000.0), "wangan_star_night") != "open", "Wangan Qixi is unchanged")

func section_today() -> void:
	expect(Model.today(snap(t(8, 640.0))).is_empty(), "Invitation day alone is not festival day")
	var morning := Model.today(snap(t(9, 640.0)))
	expect(morning.get("id") == "huazhai" and morning.get("phase") != "open", "Lantern festival advertises the evening on the morning of the event")
	expect(Model.today(snap(t(9, 1080.0))).get("phase") == "open", "Open status starts at 18:00")
	expect(Model.today(snap(t(9, 1380.0))).is_empty(), "Closing removes the event at 23:00")
	expect(Model.today(snap(t(10, 1100.0))).is_empty(), "Replay does not advertise an open main event")
	var access := {"own_festival_access": {"donggang_shipwright": true}}
	var donggang := Model.today(snap(t(34, 1080.0), access))
	expect(donggang.get("id") == "donggang_shipwright", "Donggang advertises its event in a festival year")
	expect(Model.today(snap(t(34, 1080.0) + YEAR, access)).is_empty(), "Donggang does not advertise in a resting year")

func section_shape() -> void:
	var rows: Array = Model.entries(snap(0.0), "actor-a")
	expect(rows.size() == IDS.size(), "All active festival rows are listed")
	for i in mini(rows.size(), IDS.size()):
		var r: Dictionary = rows[i]
		expect(str(r.get("id", "")) == IDS[i], "row %d id is %s" % [i, IDS[i]])
		for k: String in ROW_KEYS:
			expect(r.has(k), "%s has key %s" % [IDS[i], k])
		for k: String in ["title", "place", "region", "window", "note"]:
			expect(r.get(k, null) is String and str(r.get(k)) != "", "%s %s is non-empty text" % [IDS[i], k])
		expect(str(r.get("phase", "")) in PHASES, "%s phase is in the vocabulary" % IDS[i])
	expect(Model.entries(snap(0.0)).size() == IDS.size(), "actor defaults to empty")
	expect(Model.entries({}, "").size() == IDS.size(), "An empty snapshot still lists every event")

func section_dates() -> void:
	var rows: Array = Model.entries(snap(0.0), "actor-a")
	for id: String in DATED:
		var d: Array = DATED[id]
		var r := row(rows, id)
		expect(int(r.get("season", -9)) == int(d[0]), "%s season" % id)
		var first := int(r.get("first", -9))
		var last := int(r.get("last", -9))
		expect((first == int(d[1]) and last == int(d[2])) or (first == int(d[3]) and last == int(d[4])),
			"%s first/last are the real dates (got %d-%d; want season %d-%d or year %d-%d)" % [id, first, last, d[1], d[2], d[3], d[4]])
		expect(first >= 1 and last >= first, "%s one-based and ordered" % id)
	for id: String in LOCALS:
		var r := row(rows, id)
		expect(int(r.get("season", -9)) == -1, "%s is local (season -1)" % id)
		expect(int(r.get("first", -9)) == 0 and int(r.get("last", -9)) == 0, "%s has no dates" % id)
	expect(str(row(rows, "dragon_boat").get("region", "")) == "lanyang", "dragon boat region")
	expect(str(row(rows, "flower_parade").get("region", "")) == "tianwei", "flower parade region")
	expect(str(row(rows, "jibei").get("region", "")) == "jibei", "jibei region")
	expect(str(row(rows, "salt_mirror").get("region", "")) == "beimen", "salt mirror region")

func section_huazhai_hours() -> void:
	var fest := 9
	expect(phase_of(t(fest, 0.0), "huazhai") != "open", "huazhai closed at midnight")
	expect(phase_of(t(fest, 1079.9), "huazhai") != "open", "huazhai not open one tick before 18:00")
	expect(phase_of(t(fest, 1080.0), "huazhai") == "open", "huazhai opens at 18:00")
	expect(phase_of(t(fest, 1379.9), "huazhai") == "open", "huazhai still open just before 23:00")
	expect(phase_of(t(fest, 1380.0), "huazhai") == "closed", "huazhai ends at 23:00")
	expect(phase_of(t(fest, 1439.0), "huazhai") != "open", "huazhai closed at end of day")
	expect(phase_of(t(8, 1100.0), "huazhai") != "open", "preparation day is not the open evening")
	expect(phase_of(t(10, 1100.0), "huazhai") == "replay", "huazhai replay from spring 11")
	expect(phase_of(t(30, 600.0), "huazhai") == "replay", "huazhai replay later in the year")
	expect(phase_of(t(5, 1100.0), "huazhai") == "upcoming", "huazhai upcoming before the day")
	expect(phase_of(t(fest, 1100.0, 1), "huazhai") == "open", "huazhai opens again next year")

func section_phases() -> void:
	var harbor_access:={"own_festival_access":{"dongshi_oyster_day":true}}
	expect(phase_of(t(22), "dongshi_oyster_day")=="locked","Dongshi requires the local salt letter")
	expect(phase_of(t(22), "dongshi_oyster_day",harbor_access)=="invite","Dongshi sends an invitation on summer 9")
	expect(phase_of(t(23,540.0), "dongshi_oyster_day",harbor_access)=="open","Dongshi opens at 09:00 on summer 10")
	expect(phase_of(t(24,1020.0), "dongshi_oyster_day",harbor_access)=="closed","Dongshi closes at 17:00 on summer 11")
	expect(phase_of(t(27), "dongshi_oyster_day",harbor_access)=="replay","Dongshi stays replayable through summer 14")
	expect(phase_of(t(28), "dongshi_oyster_day",harbor_access)!="replay","Dongshi replay ends with summer")
	expect(phase_of(t(0), "dragon_boat") == "upcoming", "dragon boat upcoming at year start")
	expect(phase_of(t(16, 1439.0), "dragon_boat") == "invite", "dragon boat invitation the day before")
	expect(phase_of(t(17, 0.0), "dragon_boat") == "open", "dragon boat opens summer 4")
	expect(phase_of(t(19, 1439.0), "dragon_boat") == "open", "dragon boat open through summer 6")
	expect(phase_of(t(20, 0.0), "dragon_boat") == "replay", "dragon boat replay summer 7")
	expect(phase_of(t(55), "dragon_boat") == "replay", "dragon boat replay to year end")
	expect(phase_of(t(0, 600.0, 1), "dragon_boat") == "upcoming", "dragon boat resets next year")

	expect(phase_of(t(33), "moon_supper") == "upcoming", "moon supper upcoming before invite")
	expect(phase_of(t(34), "moon_supper") == "invite", "moon supper invitation is autumn 7")
	expect(phase_of(t(35), "moon_supper") == "open", "moon supper opens autumn 8")
	expect(phase_of(t(37, 1439.0), "moon_supper") == "open", "moon supper open through autumn 10")
	expect(phase_of(t(38), "moon_supper") == "replay", "moon supper replay autumn 11")

	expect(phase_of(t(47), "winter_solstice") == "upcoming", "solstice upcoming before invite")
	expect(phase_of(t(48), "winter_solstice") == "invite", "solstice invitation is winter 7")
	expect(phase_of(t(49), "winter_solstice") == "open", "solstice opens winter 8")
	expect(phase_of(t(51, 1439.0), "winter_solstice") == "open", "solstice open through winter 10")
	expect(phase_of(t(52), "winter_solstice") == "replay", "solstice replay winter 11")
	expect(phase_of(t(55, 1439.0), "winter_solstice") == "replay", "solstice replay to winter 14")

	# Flower parade: the calendar window applies only once the player may enter (own view available).
	var ok := {"own_flower_parade": {"available": true}}
	expect(phase_of(t(10), "flower_parade", ok) == "invite", "parade invitation the day before spring 12")
	expect(phase_of(t(11), "flower_parade", ok) == "open", "parade opens spring 12")
	expect(phase_of(t(13, 1439.0), "flower_parade", ok) == "open", "parade open through spring 14")
	expect(phase_of(t(14), "flower_parade", ok) == "replay", "parade replay summer 1")
	expect(phase_of(t(11), "flower_parade") == "locked", "parade locked until the nursery garden is complete")
	expect(phase_of(t(11), "flower_parade", {"own_flower_parade": {"available": false}}) == "locked", "parade locked when own view says unavailable")

	# Actor does not change dated phases of public festivals.
	var a: Array = Model.entries(snap(t(35)), "actor-a")
	var b: Array = Model.entries(snap(t(35)), "actor-b")
	expect(str(row(a, "moon_supper").get("phase")) == str(row(b, "moon_supper").get("phase")), "moon supper phase is actor independent")

func section_locals() -> void:
	var rows: Array = Model.entries(snap(t(2)), "actor-a")
	for id: String in LOCALS:
		expect(str(row(rows, id).get("phase", "")) == "locked", "%s locked without progress" % id)
		expect(str(row(rows, id).get("note", "")) != "", "%s note explains the condition" % id)
	var views := {
		"salt_mirror": "own_salt_mirror_night",
		"mine_lantern": "own_mine_lantern_night",
		"tea_exhibit": "own_tea_travel_exhibit",
		"jibei": "own_jibei_weir_day",
	}
	for id: String in views:
		var extra := {views[id]: {"available": true}}
		var unlocked: Array = Model.entries(snap(t(2), extra), "actor-a")
		expect(str(row(unlocked, id).get("phase", "")) == "available", "%s available when its own view says so" % id)
		for other: String in LOCALS:
			if other != id:
				expect(str(row(unlocked, other).get("phase", "")) == "locked", "%s stays locked when only %s is unlocked" % [other, id])
	# Local rows ignore the calendar entirely.
	var elsewhere := snap(t(4),{"region_id":"yingge","own_festival_access":{"tea_exhibit":true,"mine_lantern":false}})
	var tea := row(Model.entries(elsewhere), "tea_exhibit")
	expect(tea.region=="yingge" and tea.phase=="available","The same exhibit routes to Yingge's kiln from Yingge")
	expect(row(Model.entries(elsewhere), "mine_lantern").phase=="locked","The server summary keeps individual unlock conditions separate")
	var any := {"own_salt_mirror_night": {"available": true}}
	expect(phase_of(t(35), "salt_mirror", any) == "available", "locals ignore the date")
	expect(phase_of(t(0, 0.0, 3), "salt_mirror", any) == "available", "locals ignore the year")

func section_notice() -> void:
	expect(Model.notice(snap(t(2)), "actor-a").is_empty(), "no notice on a quiet day")
	expect(Model.notice({}, "").is_empty(), "no notice for an empty snapshot")
	for id_time: Array in [["moon_supper", t(34)], ["moon_supper", t(36)], ["winter_solstice", t(48)], ["winter_solstice", t(50)], ["dragon_boat", t(18)], ["huazhai", t(9, 1100.0)]]:
		var n: Dictionary = Model.notice(snap(float(id_time[1])), "actor-a")
		expect(not n.is_empty(), "%s notice at %s" % [id_time[0], id_time[1]])
		expect(n.get("key", null) is String and str(n.get("key")) != "", "%s key is text" % id_time[0])
		expect(n.get("text", null) is String and str(n.get("text")) != "", "%s text is text" % id_time[0])
		expect(n.size() == 2, "%s notice has exactly key and text" % id_time[0])
	# Annual keys: stable inside one year, different across years, different per festival.
	var k1 := str(Model.notice(snap(t(35, 600.0, 0)), "a").get("key", ""))
	var k1b := str(Model.notice(snap(t(36, 900.0, 0)), "a").get("key", ""))
	var k2 := str(Model.notice(snap(t(35, 600.0, 1)), "a").get("key", ""))
	expect(k1 != "" and k1 == k1b, "moon supper key is stable within a year")
	expect(k1 != k2, "moon supper key changes each year")
	var kw := str(Model.notice(snap(t(49)), "a").get("key", ""))
	expect(kw != "" and kw != k1, "different festivals use different keys")
	var inv := str(Model.notice(snap(t(34)), "a").get("key", ""))
	expect(inv != "", "invitation has a key")
	var winter_market:=snap(t(51))
	var first:Dictionary=Model.notice(winter_market,"a")
	expect(str(first.get("key","")).begins_with("festival:winter_solstice:"),"The festival already in progress is announced first")
	var next:Dictionary=Model.notice(winter_market,"a",PackedStringArray([first.get("key","")]))
	expect(str(next.get("key","")).begins_with("festival:dadaocheng_new_year:"),"The year-end invitation still shows after the winter solstice notice")
	expect(phase_of(t(52,1019.0),"dadaocheng_new_year")=="upcoming","Before 17:00 the night market is still upcoming")
	expect(phase_of(t(52,1320.0),"dadaocheng_new_year")=="closed","At 22:00 the night market has closed")
	# Huazhai notice only inside the evening window.
	expect(Model.notice(snap(t(9, 1079.0)), "a").is_empty() or str(Model.notice(snap(t(9, 1079.0)), "a").get("key")) != str(Model.notice(snap(t(9, 1100.0)), "a").get("key")), "huazhai notice is not the open notice before 18:00")
	expect(Model.notice(snap(t(9, 1380.0)), "a").get("key")=="festival:wangan_seed_fair:y1:invite", "The next day's seed-fair invitation can surface once Huazhai closes")
	# Eligibility by venue region: dragon boat only at its region or home.
	var far := {"region_id": "jiaoxi"}
	expect(Model.notice(snap(t(18), far), "a").is_empty(), "no dragon boat notice in an unrelated region")
	var lan := {"region_id": "lanyang"}
	expect(not Model.notice(snap(t(18), lan), "a").is_empty(), "dragon boat notice at its own region")
	# Replay is not an announcement; only open or invitation notify.
	expect(Model.notice(snap(t(40), {"own_festival_access": {Chishang.KEY: false}}), "a").is_empty(), "no notice during replay")
	# Local festivals never raise a notice.
	expect(Model.notice(snap(t(2), {"own_salt_mirror_night": {"available": true}}), "a").is_empty(), "locals never notify")
	# Flower parade needs an eligible visitor.
	expect(Model.notice(snap(t(11), {"region_id": "tianwei"}), "a").is_empty(), "no parade notice when locked")
	expect(not Model.notice(snap(t(11), {"region_id": "tianwei", "own_flower_parade": {"available": true}}), "a").is_empty(), "parade notice when eligible in its region")
	# Huazhai needs the picnic lock lifted.
	expect(Model.notice(snap(t(9, 1100.0), {"picnic": false}), "a").is_empty(), "no huazhai notice before the picnic")

func section_makeup_shortcut() -> void:
	var id:=Chishang.KEY
	var access:={"region_id":Chishang.REGION,"own_festival_access":{id:true}}
	var day:=Chishang.MAKEUP_DAY
	var active:=snap(t(day,600.0),access)
	var entry:=Model.today(active,true)
	expect(entry.get("id")==id and entry.get("phase")=="replay","Limited makeup receives a dedicated shortcut")
	expect(Model.today(active).get("id")!=id,"Main-event-only calls still exclude makeup")
	for minute:float in [539.0,1080.0]:
		expect(Model.today(snap(t(day,minute),access),true).get("id")!=id,"Chishang makeup is absent outside 09:00–18:00")
	expect(Model.today(snap(t(day,600.0),{"picnic":false,"own_festival_access":{id:false}}),true).is_empty(),"Locked makeup has no shortcut")
	var lantern_day:=Model.Huazhai.REPLAY_DAY
	var home:=snap(t(lantern_day,660.0))
	expect(Model.today(home,true).get("id")==Model.SeedFair.KEY,"Open main event outranks same-day replay")
	expect(Model.today(snap(t(lantern_day+3)),true).get("id")!="huazhai","Long-running replay does not occupy the HUD every day")
	var before:=active.duplicate(true)
	Model.today(active,true)
	expect(active==before,"Makeup selection does not mutate game state")

func section_notice_access() -> void:
	var id:=Sanyi.KEY
	var snapshot:=snap(t(Sanyi.MAIN_DAY,700.0),{"own_festival_access":{id:false}})
	var locked:=Model.notice_access(snapshot)
	snapshot.own_festival_access[id]=true
	var unlocked:=Model.notice_access(snapshot)
	expect(locked!=unlocked and locked[Model.IDS.find(id)]==0,"A gate change produces an independent notice state")
	expect(Model.notice(snapshot).get("key")=="festival:%s:y1:open"%id,"The newly unlocked festival has a notice during its opening")
	var old_room:=snap(t(5,600.0),{"history_memory":{"plaque":false}})
	var before:=Model.notice_access(old_room)
	old_room.history_memory.plaque=true
	expect(before!=Model.notice_access(old_room),"The old room's waterway plaque fallback changes notice access")
	var record:=old_room.duplicate(true)
	Model.notice_access(old_room)
	expect(record==old_room,"Building notice access does not mutate the snapshot")

func section_next_festival() -> void:
	var locked := snap(t(0), {"picnic": false})
	expect(Model.next_festival(locked).is_empty(), "An island without opened events has no festival preview")
	var evening := Model.next_festival(snap(t(8, 1320.0)))
	expect(evening.get("id") == "huazhai" and evening.get("days_until") == 1, "The upcoming preview points to tomorrow's lantern festival")
	var morning := Model.next_festival(snap(t(9, 480.0)))
	expect(morning.get("id") != "huazhai" and int(morning.get("days_until", 0)) > 0, "Today's main event remains in the today shortcut")
	var next_year := Model.next_festival(snap(t(55)))
	expect(next_year.get("year") == 2 and next_year.get("season") == 0, "Late winter points into the next spring")
	var shipwright := {"picnic": false, "own_festival_access": {"donggang_shipwright": true}}
	var rest := Model.next_festival(snap(t(0, 600.0, 1), shipwright))
	expect(rest.get("id") == "donggang_shipwright" and rest.get("year") == 4, "The shipwright night skips rest years")

func section_no_mutation() -> void:
	var legacy := {"year": 1, "members": ["actor-a"], "lit": [1], "claimed": ["actor-a"]}
	var snapshots := [
		{},
		snap(t(9, 1100.0), {"huazhai_festival": legacy.duplicate(true), "own_huazhai_festival": {"joined": true}}),
		snap(t(35), {"moon_supper": {"year": 1, "players": {}, "table": {}, "earned": {}, "claimed": {}}}),
		snap(t(35), {"moon_supper": "not a dictionary", "own_flower_parade": 7, "own_jibei_weir_day": null}),
		snap(t(11), {"own_flower_parade": {"available": true}, "festival": {"nested": [1, 2, {"x": 3}]}}),
	]
	for s: Dictionary in snapshots:
		var before := s.duplicate(true)
		var rows: Array = Model.entries(s, "actor-a")
		Model.notice(s, "actor-a")
		Model.entries(s, "")
		expect(s == before, "snapshot unchanged: %s" % str(before).left(60))
		expect(rows.size() == IDS.size(), "malformed or legacy snapshot still gives nine rows")
		# Returned rows must not alias the snapshot.
		for r: Dictionary in rows:
			r["phase"] = "tampered"
		expect(s == before, "mutating returned rows does not touch the snapshot")
	# Unseen festival (no records at all) and a legacy four-key Huazhai record agree on the calendar.
	var unseen := phase_of(t(9, 1100.0), "huazhai", {})
	var old := phase_of(t(9, 1100.0), "huazhai", {"huazhai_festival": legacy.duplicate(true)})
	expect(unseen == "open" and old == "open", "unseen and legacy records do not change the public open phase")
	# Repeated calls are pure.
	var s1 := snap(t(36))
	expect(Model.entries(s1, "a") == Model.entries(s1, "a"), "entries are deterministic")
	expect(Model.notice(s1, "a") == Model.notice(s1, "a"), "notice is deterministic")
