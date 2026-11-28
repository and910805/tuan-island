extends SceneTree
## Pure rule tests for res://scripts/beimen_tasting.gd (suite marker BEIMEN_TASTING).
const T = preload("res://scripts/beimen_tasting.gd")
const DAY := 1440.0
const YEAR := 56.0 * 1440.0
var checks := 0
var failures := 0

func ok(cond: bool, label: String) -> void:
	checks += 1
	if not cond:
		failures += 1
		push_error("FAIL " + label)

func at(day: int, minute: float, year: int = 1) -> float:
	return float(year - 1) * YEAR + float(day) * DAY + minute

func run_flow(raw: Dictionary, actor: String, t: float, arg: String, salt: int) -> Dictionary:
	## Returns the final apply result; fails the check if any step is refused.
	var state := raw
	var last := {}
	var uses := 0
	var rewards := 0
	for step in [["choose", arg], ["shape", ""], ["wrap", ""], ["exchange", ""]]:
		last = T.apply(state, actor, step[0], t, step[1], salt)
		ok(last.ok, "flow %s %s" % [actor, step[0]])
		if not last.ok:
			return last
		state = last.state
		uses += int(last.use_salt)
		rewards += 1 if last.reward else 0
	last["total_use"] = uses
	last["total_rewards"] = rewards
	return last

func _init() -> void:
	section_constants()
	section_calendar()
	section_guards()
	section_flow()
	section_salt()
	section_privacy()
	section_replay_and_years()
	section_purity()
	print("BEIMEN_TASTING checks=%d failures=%d" % [checks, failures])
	quit(1 if failures > 0 else 0)

func section_constants() -> void:
	ok(T.KEY == "beimen_tasting" and T.ACTION == "beimen_tasting", "key/action")
	ok(T.VIEW_KEY == "beimen_tasting_view" and T.REGION == "beimen", "view key/region")
	ok(T.INVITE_DAY == 20 and T.OPEN_FIRST == 21 and T.OPEN_LAST == 21, "invite/open days")
	ok(T.REPLAY_FIRST == 22 and T.REPLAY_LAST == 27, "replay days")
	ok(T.OPEN_MINUTE == 600 and T.CLOSE_MINUTE == 1140, "open minutes")

func section_calendar() -> void:
	ok(T.calendar(at(19, 700)).phase == "upcoming", "day 19 upcoming")
	ok(T.calendar(at(20, 0)).phase == "invite" and T.calendar(at(20, 1439)).phase == "invite", "invite whole day")
	ok(T.calendar(at(21, 599)).phase == "upcoming", "before opening")
	ok(T.calendar(at(21, 600)).phase == "open", "opens 10:00")
	ok(T.calendar(at(21, 1139)).phase == "open", "last open minute")
	ok(T.calendar(at(21, 1140)).phase == "closed", "closes 19:00")
	ok(T.calendar(at(22, 0)).phase == "replay" and T.calendar(at(27, 1439)).phase == "replay", "replay window")
	ok(T.calendar(at(28, 700)).phase == "closed", "after replay closed")
	ok(T.calendar(at(21, 700)).year == 1 and T.calendar(at(21, 700, 2)).year == 2, "one-based year")
	ok(T.calendar(-5.0).year == 1 and T.calendar(NAN).phase == "upcoming", "bad time safe")

func section_guards() -> void:
	for t in [at(19, 700), at(20, 700), at(21, 500), at(21, 1200), at(28, 700)]:
		var r := T.apply({}, "a", "choose", t, "cracker:stall", 3)
		ok(not r.ok and r.use_salt == 0 and not r.reward, "phase guard %s" % t)
	var open := at(21, 700)
	ok(not T.apply({}, "a", "bogus", open, "", 0).ok, "bad verb")
	ok(not T.apply({}, "", "choose", open, "cracker:stall", 0).ok, "empty actor")
	ok(not T.apply({"actors": 5}, "a", "choose", open, "cracker:stall", 0).ok, "bad record")
	for bad in ["", "cracker", "cracker:x", "soup:own", "cracker:own:1"]:
		ok(not T.apply({}, "a", "choose", open, bad, 3).ok, "bad choose arg '%s'" % bad)
	ok(not T.apply({}, "a", "shape", open, "", 0).ok, "shape before choose")
	ok(not T.apply({}, "a", "exchange", open, "", 0).ok, "exchange before choose")
	var s1 := T.apply({}, "a", "choose", open, "cracker:stall", 0)
	ok(not T.apply(s1.state, "a", "wrap", open, "", 0).ok, "wrap before shape")
	ok(not T.apply(s1.state, "a", "choose", open, "cracker:stall", 0).ok, "no rechoose")
	ok(not T.apply(s1.state, "a", "shape", open, "x", 0).ok, "shape rejects arg")
	# closing mid-flow stops progress
	ok(not T.apply(s1.state, "a", "shape", at(21, 1200), "", 0).ok, "closed mid-flow")

func section_flow() -> void:
	var open := at(21, 700)
	var res := run_flow({}, "a", open, "rice_ball:stall", 0)
	ok(res.ok and res.get("total_rewards", 0) == 1 and res.get("total_use", -1) == 0, "stall flow rewards once, no salt")
	var v := T.view(res.state, "a", open, 0)
	ok(v.step == "done" and v.flavor == "rice_ball" and v.salt_source == "stall" and v.rewarded, "view done")
	ok(v.phase == "open" and v.year == 1 and not v.can_act, "view phase/year")
	ok(not T.apply(res.state, "a", "choose", open, "cracker:stall", 0).ok, "no second run same year")
	var h := T.history(res.state, "a")
	ok(h.size() == 1 and h[0].year == 1 and h[0].flavor == "rice_ball" and h[0].replay == false, "history entry")
	var fresh := T.view({}, "a", open, 2)
	ok(fresh.step == "choose" and fresh.own_salt == 2 and fresh.can_act and fresh.flavors.size() == 2, "fresh view")
	var inv := T.view({}, "a", at(20, 100), 0)
	ok(inv.phase == "invite" and not inv.can_act, "invite view not actionable")

func section_salt() -> void:
	var open := at(21, 700)
	ok(not T.apply({}, "a", "choose", open, "cracker:own", 0).ok, "own needs salt")
	var c := T.apply({}, "a", "choose", open, "cracker:own", 1)
	ok(c.ok and c.use_salt == 1 and not c.reward, "own choose debits one")
	var total := 1
	var state: Dictionary = c.state
	for verb in ["shape", "wrap", "exchange"]:
		var r := T.apply(state, "a", verb, open, "", 5)
		ok(r.ok and r.use_salt == 0, "no further debit at %s" % verb)
		state = r.state
		total += int(r.use_salt)
	ok(total == 1, "single debit overall")
	var failed := T.apply({}, "a", "choose", open, "cracker:own", 0)
	ok(failed.use_salt == 0 and not failed.reward and failed.state.is_empty(), "failure leaves state untouched")

func section_privacy() -> void:
	var open := at(21, 700)
	var a := run_flow({}, "alice", open, "cracker:own", 1)
	var both := run_flow(a.state, "bob", open, "rice_ball:stall", 0)
	ok(both.ok and both.total_rewards == 1, "second actor independent reward")
	var va := T.view(both.state, "alice", open, 0)
	var vb := T.view(both.state, "bob", open, 0)
	ok(va.flavor == "cracker" and vb.flavor == "rice_ball", "own flavors")
	ok(va.salt_source == "own" and vb.salt_source == "stall", "own sources")
	ok(va == T.view(a.state, "alice", open, 0) and not va.has("actors"), "another actor cannot change Alice's private view")
	ok(T.history(both.state, "alice").size() == 1 and T.history(both.state, "carol").is_empty(), "history isolated")
	var vc := T.view(both.state, "carol", open, 0)
	ok(vc.step == "choose" and vc.history.is_empty() and not vc.rewarded, "stranger sees nothing")

func section_replay_and_years() -> void:
	var replay := at(24, 100)
	var r := run_flow({}, "a", replay, "cracker:stall", 0)
	ok(r.ok and r.total_rewards == 1, "replay works and rewards")
	ok(T.history(r.state, "a")[0].replay == true, "history marks replay")
	# next year: fresh season, new reward, history grows
	var y2 := at(21, 700, 2)
	var v2 := T.view(r.state, "a", y2, 0)
	ok(v2.step == "choose" and v2.year == 2 and not v2.rewarded, "season resets next year")
	ok(v2.history.size() == 1, "history persists across years")
	var n := run_flow(r.state, "a", y2, "rice_ball:own", 1)
	ok(n.ok and n.total_rewards == 1 and n.total_use == 1, "year 2 reward and salt")
	ok(T.history(n.state, "a").size() == 2, "history two years")
	ok(T.story(1).host != T.story(2).host, "story rotates by year")
	# missed year-1 open day cannot be double-rewarded via replay after done
	var done_open := run_flow({}, "b", at(21, 700), "cracker:stall", 0)
	ok(not T.apply(done_open.state, "b", "choose", at(23, 0), "cracker:stall", 0).ok, "replay after done refused")

func section_purity() -> void:
	var raw := {}
	var before := JSON.stringify(raw)
	var r := T.apply(raw, "a", "choose", at(21, 700), "cracker:stall", 0)
	ok(JSON.stringify(raw) == before and r.ok and not r.state.is_empty(), "input not mutated")
	var snap := JSON.stringify(r.state)
	var vw := T.view(r.state, "a", at(21, 700), 0)
	vw.history.append({"x": 1})
	T.history(r.state, "a").append({"x": 1})
	ok(JSON.stringify(r.state) == snap, "view/history copies are detached")
	ok(T.valid(r.state) and T.valid({}) and not T.valid([]), "valid shapes")
	var json_back = JSON.parse_string(JSON.stringify(r.state))
	ok(T.valid(json_back), "valid after JSON round-trip")
	var cont := T.apply(json_back, "a", "shape", at(21, 700), "", 0)
	ok(cont.ok, "continues after JSON round-trip")
