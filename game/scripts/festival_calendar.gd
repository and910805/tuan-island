extends RefCounted
## 第 19 章「統一節慶行事曆」的純呈現資料模型（唯讀）：只讀快照，不寫任何進度、不碰紀錄。
## 日期、時段、解鎖與會場區域全部取自既有規則模組（各活動的 calendar()／常數／venue 的 available），
## 不自己另存一份曆法，也不引用 world.gd。純函式：不做 IO、不用隨機、不讀系統時鐘。
##
## 讀取本人的快照與伺服器提供的 own_festival_access。各活動照原規則執行。
##
## 元宵、端午、月宴、冬至、花車與風鈴交換日有固定曆法。
## 鹽田、礦燈、茶器與巡滬是解鎖後可參與的地方活動。

const Community := preload("res://scripts/community.gd")
const Weather := preload("res://scripts/weather.gd")
const Huazhai := preload("res://scripts/huazhai_lantern_festival.gd")
const Dragon := preload("res://scripts/dragon_boat_festival.gd")
const Moon := preload("res://scripts/moon_supper.gd")
const MoonVenue := preload("res://scripts/moon_supper_venue.gd")
const Winter := preload("res://scripts/winter_solstice.gd")
const Chime := preload("res://scripts/wangan_chime_fair.gd")
const HarvestShow := preload("res://scripts/wangan_harvest_show.gd")
const NewYear := preload("res://scripts/dadaocheng_new_year.gd")
const Dadaocheng := preload("res://scripts/dadaocheng_street.gd")
const Parade := preload("res://scripts/flower_parade.gd")
const Nursery := preload("res://scripts/flower_nursery.gd")
const SaltPan := preload("res://scripts/salt_pan.gd")
const SaltMirror := preload("res://scripts/salt_mirror_night.gd")
const MineLantern := preload("res://scripts/mine_lantern_night.gd")
const Route := preload("res://scripts/ore_route.gd")
const TeaVenue := preload("res://scripts/tea_exhibit_venue.gd")
const TeaExhibit := preload("res://scripts/tea_travel_exhibit.gd")
const Shore := preload("res://scripts/jibei_shore.gd")
const JibeiWeir := preload("res://scripts/jibei_weir_day.gd")
const Transit := preload("res://scripts/transit.gd")
const Oyster := preload("res://scripts/dongshi_oyster_day.gd")
const Tasting := preload("res://scripts/beimen_tasting.gd")
const TastingVenue := preload("res://scripts/beimen_tasting_venue.gd")
const Radish := preload("res://scripts/meinong_radish_day.gd")
const Xinpu := preload("res://scripts/xinpu_persimmon_day.gd")
const Yuanli := preload("res://scripts/yuanli_weaving_day.gd")
const Haikou := preload("res://scripts/haikou_wind_night.gd")
const Magong := preload("res://scripts/magong_fireworks.gd")
const Lukang := preload("res://scripts/lukang_egg_day.gd")
const Repair := preload("res://scripts/wangan_repair_day.gd")
const DriftPost := preload("res://scripts/wangan_drift_post.gd")
const Donggang := preload("res://scripts/donggang_shipwright.gd")
const Kite := preload("res://scripts/nanliao_kite_day.gd")
const Tide := preload("res://scripts/nanliao_tide_fair.gd")
const SeedFair := preload("res://scripts/wangan_seed_fair.gd")
const PingxiWish := preload("res://scripts/pingxi_wish_night.gd")
const Fair := preload("res://scripts/xinshe_flower_market.gd")
const Market := preload("res://scripts/xinshe_market.gd")
const Lighthouse := preload("res://scripts/wangan_lighthouse.gd")
const Stars := preload("res://scripts/wangan_star_night.gd")
const Canal := preload("res://scripts/lanyang_canal_day.gd")
const Birds := preload("res://scripts/qigu_bird_day.gd")
const Wetland := preload("res://scripts/qigu_wetland.gd")
const Tiles := preload("res://scripts/xingang_tile_day.gd")
const Pottery := preload("res://scripts/xingang_pottery.gd")
const WinterTea := preload("res://scripts/pinglin_winter_tea.gd")
const TeaStreet := preload("res://scripts/pinglin_tea_street.gd")
const Harbor := preload("res://scripts/dongshi_harbor.gd")
const LateStalls := preload("res://scripts/wangan_late_stalls.gd")
const Chishang := preload("res://scripts/chishang_rice_feast.gd")
const Sanyi := preload("res://scripts/sanyi_wood_grain_day.gd")
const SANYI_STOP := "南寮漁港站牌"
const Day := preload("res://scripts/fucheng_qixi_day.gd")
const MADOU_STOP := "麻豆柚園站牌"

const IDS := ["huazhai", "dragon_boat", "moon_supper", "winter_solstice", "flower_parade",
	"salt_mirror", "mine_lantern", "tea_exhibit", "jibei", Chime.KEY, HarvestShow.KEY, NewYear.KEY, Oyster.KEY, Tasting.KEY, Lighthouse.KEY, Fair.KEY, PingxiWish.KEY, Kite.KEY, Radish.KEY, Stars.KEY, Canal.KEY, Birds.KEY, Tiles.KEY, WinterTea.KEY, Xinpu.KEY, DriftPost.KEY, Donggang.KEY, Tide.KEY, SeedFair.KEY, Yuanli.KEY, Haikou.KEY, Magong.KEY, Lukang.KEY, Repair.KEY, LateStalls.KEY, Chishang.KEY, Sanyi.KEY, Day.KEY]
const SEASON_NAMES := ["春", "夏", "秋", "冬"]
const HOME := "home"
const YEAR_DAYS := Weather.DAYS_PER_SEASON * 4

static func entries(snapshot: Dictionary, _actor: String = "") -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var t: float = _time(snapshot)
	for id: String in IDS:
		out.append(_entry(id, snapshot, t))
	return out

## 正場開放優先，其次為限期補辦，最後是當天尚未開場的活動。同狀態優先顯示所在地。
static func today(snapshot: Dictionary, include_makeup:=false) -> Dictionary:
	var t := _time(snapshot)
	var day := int(Weather.day_index(t)) % YEAR_DAYS
	var region := str(snapshot.get("region_id", HOME))
	var selected: Dictionary = {}
	var best := -1
	var count := 0
	for id: String in IDS:
		var schedule := _schedule(id, t)
		if schedule.is_empty():continue
		var main_day:=day>=int(schedule.first) and day<=int(schedule.last)
		var replay_start:=int(schedule.get("replay",-1))
		# Year-long replay is only advertised on its first day, not for the rest of the year.
		var makeup_day:=include_makeup and replay_start>=0 and day>=replay_start and day<=int(schedule.get("replay_last",replay_start))
		if not main_day and not makeup_day:continue
		var entry:=_entry(id,snapshot,t)
		var phase:=str(entry.phase)
		if not ((main_day and phase in ["upcoming","invite","open"]) or (makeup_day and phase=="replay")):
			continue
		count+=1
		var rank: int = {"open":4,"replay":2}.get(phase,0) + int(entry.region==region)
		if rank > best:
			best = rank
			selected = entry
	if not selected.is_empty():
		selected["count"] = count
	return selected

## 下一個正場的首日。當天活動由 today() 顯示，補辦與未解鎖場次不列入。
static func next_festival(snapshot: Dictionary) -> Dictionary:
	var now := _time(snapshot)
	var day := int(Weather.day_index(now))
	var year := _year(now)
	var region := str(snapshot.get("region_id", HOME))
	var selected: Dictionary = {}
	var best_day := -1
	for id: String in IDS:
		var schedule := _schedule(id, now)
		if schedule.is_empty() or not _unlocked(id, snapshot):
			continue
		var first := int(schedule.first)
		if id == Repair.KEY and first <= day % YEAR_DAYS:
			continue
		var event_year := year + int(first <= day % YEAR_DAYS)
		if id == Donggang.KEY and not Donggang.is_festival_year(event_year):
			event_year = Donggang.next_festival_year(event_year)
		var event_day := (event_year - 1) * YEAR_DAYS + first
		if best_day >= 0 and event_day > best_day:
			continue
		var entry := _entry(id, snapshot, float(event_day) * Weather.DAY_SECONDS)
		if event_day == best_day and (entry.region != region or selected.region == region):
			continue
		entry["date_label"] = _label(first)
		entry["year"] = event_year
		entry["days_until"] = event_day - day
		selected = entry
		best_day = event_day
	return selected

## Use the same gate as the calendar, including fallbacks for snapshots from older rooms.
## Copy the results so a later snapshot cannot mutate the previous announcement state.
static func notice_access(snapshot:Dictionary) -> PackedByteArray:
	var unlocked:=PackedByteArray()
	unlocked.resize(IDS.size())
	for index in IDS.size():
		unlocked[index]=int(_unlocked(IDS[index],snapshot))
	return unlocked

## 目前玩家所在區域裡、真的開放（open）優先、其次邀請（invite）的季節活動提醒；一次只回一則。
## 回傳 {key, text}；沒有符合的回 {}。key 以「活動／遊戲年／階段」唯一，同一階段內不變。
## 在望安或活動會場所在區域顯示提醒。
static func notice(snapshot: Dictionary, actor: String = "", seen:=PackedStringArray()) -> Dictionary:
	var region: String = str(snapshot.get("region_id", HOME))
	var t: float = _time(snapshot)
	var year: int = _year(t)
	var best: Dictionary = {}
	var best_rank: int = 0
	for e: Dictionary in entries(snapshot, actor):
		if int(e["season"]) < 0 or (region != HOME and str(e["region"]) != region):
			continue
		var phase: String = str(e["phase"])
		var rank: int = 2 if phase == "open" else (1 if phase == "invite" else 0)
		if rank <= best_rank:
			continue
		var key:="festival:%s:y%d:%s" % [e["id"], year, phase]
		if key in seen:continue
		best_rank = rank
		var text: String
		if phase == "open":
			text = "%s開場了。節慶曆可以查會場。" % e["title"]
		else:
			var date := str(e.window) if e.id == Repair.KEY else _span_text(str(e.id))
			text = "收到請帖：%s（%s）。節慶曆可以查會場。" % [e["title"], date]
		best = {"key": key, "text": text}
	return best

## 節慶請帖：居民在活動前一日（邀請日）寫給本人的一封短信，活動期間仍可重讀。
## 只回讀資料：沒有曆法活動、未解鎖、或不在「邀請日～最後一日」之間回 {}。
## 回傳 {id, key, host, title, recipient, date, time, place, body}；key 以「活動／遊戲年」唯一，供本機已讀紀錄使用。
static func letter(snapshot: Dictionary, id: String, actor: String = "") -> Dictionary:
	var t: float = _time(snapshot)
	return _letter_at(snapshot, id, actor, t, int(Weather.day_index(t)) % YEAR_DAYS)

static func _letter_at(snapshot: Dictionary, id: String, actor: String, t: float, doy: int) -> Dictionary:
	var s: Dictionary = _schedule(id, t)
	if s.is_empty() or int(s["invite"]) < 0 or doy < int(s["invite"]) or doy > int(s["last"]):
		return {}
	if not _unlocked(id, snapshot):return {}
	if id==Donggang.KEY and not Donggang.is_festival_year(_year(t)):return {}
	if doy == int(s["last"]) and _calendar_phase(id, t) == "closed":
		return {}
	var host: Dictionary = LETTER_HOSTS[id]
	var recipient: String = "島上的朋友"
	var players: Variant = snapshot.get("players")
	if players is Dictionary and (players as Dictionary).get(actor) is Dictionary:
		var named: String = str(((players as Dictionary)[actor] as Dictionary).get("name", "")).strip_edges()
		if not named.is_empty():
			recipient = named
	var entry: Dictionary = _entry(id, snapshot, t)
	var title: String = str(entry["title"])
	var place: String = str(entry["place"])
	var time_text: String = _letter_time(id)
	var plan: String = str(host["plan"])
	if id == "flower_parade":
		plan = plan % _parade_flowers(snapshot, t)
	elif id == HarvestShow.KEY:
		var program := HarvestShow.program(_year(t))
		plan = plan % [program.title, program.invitation, _hm(HarvestShow.CEREMONY_MINUTE)]
	elif id == Tasting.KEY:
		host = {"name": Tasting.story(_year(t)).host}
	elif id == PingxiWish.KEY:
		host = {"name": PingxiWish.host_of(_year(t))}
	elif id == Xinpu.KEY:
		host = {"name": Xinpu.farmer(_year(t))}
	elif id == Yuanli.KEY:
		host = {"name": "、".join(Yuanli.masters(_year(t)))}
		plan = plan % _hm(Yuanli.SHOW_MINUTE)
	elif id == Haikou.KEY:
		plan = plan % [Haikou.theme_name(_year(t)), _hm(Haikou.SHOW_MINUTE)]
	elif id == Magong.KEY:
		var captain := Magong.host_for(_year(t)) == "captain"
		host = {"name": Magong.HOST_NAMES[Magong.host_for(_year(t))]}
		var greeting := "我帶你認港邊的燈。" if captain else "我會帶著今年的花火明信片等你。"
		plan = plan % [greeting, _hm(Magong.SHOW_MINUTE)]
	elif id == Lukang.KEY:
		host = {"name": Lukang.HOST_NAMES[Lukang.host_for(_year(t))]}
		var greeting := "我在院子裡備了兩張立蛋桌。" if Lukang.host_for(_year(t)) == "xiuzhi" else "我帶了一壺麵茶，在合院等你。"
		plan = plan % [greeting, _hm(Lukang.NOON_MINUTE)]
	elif id == DriftPost.KEY:
		host = {"name": DriftPost.host_of(_year(t))}
	elif id == SeedFair.KEY:
		plan = plan % [SeedFair.program(_year(t)).title, _label(SeedFair.OPEN_DAY)]
	elif id == Tide.KEY:
		var tide := Tide.target(_year(t))
		plan = plan % [tide.tide, _hm(Tide.CAST_MINUTE), tide.zone]
	elif id == Sanyi.KEY:
		var teacher := Sanyi.teacher_for_year(_year(t))
		host = {"name": teacher.name}
		plan = plan % [SANYI_STOP, Transit.SANYI_MODE, teacher.name, Sanyi.PATTERN_NAMES[teacher.pattern],
			Sanyi.SITE_LABELS.bench, Sanyi.SITE_LABELS.stamp_table, _hm(Sanyi.GALLERY_MINUTE), Sanyi.SITE_LABELS.gallery,
			_label(Sanyi.CATCHUP_DAY), _hm(Sanyi.CATCHUP_OPEN), _hm(Sanyi.CATCHUP_CLOSE)]
	elif id == Day.KEY:
		var lead := Day.protagonist_for_year(_year(t))
		host = {"name": lead.name}
		plan = plan % [MADOU_STOP, Transit.FUCHENG_MODE, lead.name, lead.aspiration, Day.SITE_LABELS.paper, Day.SITE_LABELS.tea,
			_hm(Day.SCENE_MINUTE), _hm(Day.SCENE_END), Day.SITE_LABELS.stage, _label(Day.CATCHUP_DAY), _hm(Day.CATCHUP_OPEN), _hm(Day.CATCHUP_CLOSE)]
		var recap := Day.follow_up(_year(t))
		if bool(recap["has"]):
			plan += str(recap["text"])
	elif id == Chishang.KEY:
		var farmer := _chishang_host(t)
		host = {"name": farmer.name}
		plan = plan % [Transit.CHISHANG_MODE, Chishang.APPROACHES[farmer.approach], _hm(Chishang.SHOW_MINUTE), _label(Chishang.MAKEUP_DAY)]
	var body: String = "%s，\n%s" % [recipient, plan]
	return {"id": id, "key": "letter:%s:y%d" % [id, _year(t)], "host": host["name"], "title": title,
		"recipient": recipient, "date": _label(s.first) if id == Repair.KEY else _span_text_days(id), "time": time_text, "place": place, "body": body}

## 精簡節目表：回傳 [{when, what}]。時刻取自活動規則，沒有節目表的 id 回 []。
## 跨年預告用預告年度。一般詳情與請帖使用島上時間。
static func programme(id: String, snapshot: Dictionary = {}, preview_year: int = 0) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	match id:
		Day.KEY:
			var year := preview_year if preview_year > 0 else (_year(_time(snapshot)) if snapshot.has("time") else 0)
			var lead := "今年的少年"
			var wish := "想把今年的祝福送出去"
			if year > 0:
				var person := Day.protagonist_for_year(year)
				lead = str(person.name)
				wish = str(person.aspiration)
			out.append({"when": _hm(Day.OPEN_MINUTE), "what": "%s%s。祝福紙桌或免費茶席擇一，不用自備。" % [lead, wish]})
			out.append({"when": "%s–%s" % [_hm(Day.SCENE_MINUTE), _hm(Day.SCENE_END)], "what": "巷口小演出，空手也能看；開演後不能再選紙或茶。"})
			out.append({"when": "%s %s–%s" % [_label(Day.CATCHUP_DAY), _hm(Day.CATCHUP_OPEN), _hm(Day.CATCHUP_CLOSE)], "what": "補選紙或茶，沒有演出。"})
			if year > 1:
				var recap := Day.follow_up(year)
				out.append({"when": "近況", "what": str(recap["text"])})
		Chishang.KEY:
			var farmer := "輪值農友"
			if preview_year > 0:
				farmer = str(Chishang.host_for_year(preview_year - 1).name)
			elif snapshot.has("time"):
				farmer = str(_chishang_host(_time(snapshot)).name)
			out.append({"when": "%s–%s" % [_hm(Chishang.OPEN_MINUTE), _hm(Chishang.CLOSE_MINUTE)], "what": "開場，到打穀棚打穀領米。"})
			out.append({"when": _hm(Chishang.KITCHEN_ARRIVAL), "what": "到田邊灶找%s，一起煮飯。" % farmer})
			out.append({"when": _hm(Chishang.SHOW_MINUTE), "what": "長桌揭鍋，空手也能看。"})
			out.append({"when": "%s %s–%s" % [_label(Chishang.MAKEUP_DAY), _hm(Chishang.OPEN_MINUTE), _hm(Chishang.MAKEUP_CLOSE_MINUTE)], "what": "補辦，%s 一樣有揭鍋。" % _hm(Chishang.SHOW_MINUTE)})
		Sanyi.KEY:
			var year := preview_year if preview_year > 0 else (_year(_time(snapshot)) if snapshot.has("time") else 0)
			var teacher := "今年的師傅"
			var pattern := "新圖樣"
			if year > 0:
				var master := Sanyi.teacher_for_year(year)
				teacher = str(master.name)
				pattern = str(Sanyi.PATTERN_NAMES[master.pattern])
			out.append({"when": _hm(Sanyi.OPEN_MINUTE), "what": "%s教%s。來工坊刻紋，免費原木色。" % [teacher, pattern]})
			out.append({"when": "%s–%s" % [_hm(Sanyi.GALLERY_MINUTE), _hm(Sanyi.CLOSE_MINUTE)], "what": "掛窗牌，空手也能逛展示架。"})
			out.append({"when": "%s %s–%s" % [_label(Sanyi.CATCHUP_DAY), _hm(Sanyi.CATCHUP_OPEN), _hm(Sanyi.CATCHUP_CLOSE)], "what": "補做，刻、蓋、掛都不計時。"})
		Repair.KEY:
			out.append({"when": _hm(Repair.OPEN_MINUTE), "what": "扶招牌、收繩具、試轉風向標。"})
			out.append({"when": _hm(Repair.SNACK_MINUTE), "what": "修好後到棚下吃點心。"})
			out.append({"when": _hm(Repair.SNACK_CLOSE_MINUTE), "what": "收棚，故事留在手帳。"})
		"huazhai":
			out.append({"when": _label(Huazhai.PREP_DAY), "what": "裝燈罩，幫忙掛燈。"})
			out.append({"when": _hm(Huazhai.OPEN_START), "what": "沿路猜燈謎，到廣場看米龜點燈。"})
			out.append({"when": "%s起" % _label(Huazhai.REPLAY_DAY), "what": "到公告板補辦。"})
		"dragon_boat":
			out.append({"when": "%s 全天" % _span_text_days(id), "what": "逛粽攤、挑香包，也能報名划船。"})
			out.append({"when": "觀景", "what": "搭觀景船慢慢看河。"})
		"moon_supper":
			out.append({"when": "%s 全天" % _span_text_days(id), "what": "挑文旦擺果盤，烤月餅約 %d 遊戲分鐘。" % Moon.BAKE_MINUTES})
			out.append({"when": "%s 起" % _hm(MoonVenue.SUNSET), "what": "長桌賞月，空手來坐也歡迎。"})
		HarvestShow.KEY:
			out.append({"when": _hm(HarvestShow.OPEN_MINUTE), "what": "帶 %d–%d 件收成或加工品布展。" % [HarvestShow.MIN_ITEMS, HarvestShow.MAX_ITEMS]})
			out.append({"when": _hm(HarvestShow.CEREMONY_MINUTE), "what": "茂叔掛展牌，空手也能來逛。"})
			out.append({"when": _label(HarvestShow.OPEN_LAST + HarvestShow.REPLAY_DAYS), "what": "錯過正場可到展示台補展。"})
		PingxiWish.KEY:
			out.append({"when": _hm(PingxiWish.OPEN_MINUTE), "what": "到紙燈舖挑圖樣。"})
			out.append({"when": _hm(PingxiWish.SHOW_MINUTE), "what": "河岸廣場看燈隊，也可親手放燈。"})
			out.append({"when": "%s–%d 日" % [_label(PingxiWish.REPLAY_FIRST), _day_of(PingxiWish.REPLAY_LAST)], "what": "補放。"})
		Stars.KEY:
			out.append({"when": _hm(Stars.OPEN_MINUTE), "what": "先到南岸看星圖。"})
			out.append({"when": _hm(Stars.SHOW_MINUTE), "what": "賞星或找三個星位。下雨移到觀星棚。"})
			out.append({"when": "%s–%d 日 %s–%s" % [_label(Stars.REPLAY_FIRST), _day_of(Stars.REPLAY_LAST), _hm(Stars.REPLAY_OPEN), _hm(Stars.REPLAY_CLOSE)],
				"what": "觀星棚補畫星圖。"})
		Xinpu.KEY:
			out.append({"when": _hm(Xinpu.OPEN_MINUTE), "what": "挑柿削皮、看風曬柿，雨天到收棚。"})
			out.append({"when": _hm(Xinpu.SHOW_MINUTE), "what": "曬場長桌開放試吃，空手來也歡迎。"})
			out.append({"when": "%s %s–%s" % [_label(Xinpu.REPLAY_FIRST),_hm(Xinpu.REPLAY_OPEN),_hm(Xinpu.REPLAY_CLOSE)], "what": "到棚下補做。"})
		Yuanli.KEY:
			out.append({"when": _hm(Yuanli.OPEN_MINUTE), "what": "到曬草場分藺草，再到工坊編杯墊。"})
			out.append({"when": _hm(Yuanli.SHOW_MINUTE), "what": "到巷口看掛席，空手來也歡迎。"})
			out.append({"when": "%s %s–%s" % [_label(Yuanli.REPLAY_FIRST), _hm(Yuanli.REPLAY_OPEN), _hm(Yuanli.REPLAY_CLOSE)], "what": "工坊開放補編。"})
		Haikou.KEY:
			out.append({"when": _hm(Haikou.OPEN_MINUTE), "what": "沿海堤看三面風旗，挑位置和材料，掛出不同音高。"})
			out.append({"when": _hm(Haikou.SHOW_MINUTE), "what": "坐在海堤聽合奏，空手也可以來。"})
			out.append({"when": "%s %s–%s" % [_label(Haikou.REPLAY_FIRST), _hm(Haikou.REPLAY_OPEN), _hm(Haikou.REPLAY_CLOSE)], "what": "回海堤補掛風鈴。"})
		Magong.KEY:
			out.append({"when": "%s–%s" % [_hm(Magong.OPEN_MINUTE), _hm(Magong.SHOW_MINUTE)], "what": "沿海堤一起挑色掛燈。"})
			out.append({"when": "%s–%s" % [_hm(Magong.SHOW_MINUTE), _hm(Magong.CLOSE_MINUTE)], "what": "到海堤看花火，空手也有位置。"})
			out.append({"when": "%s–%s" % [_hm(Magong.OPEN_MINUTE), _hm(Magong.CLOSE_MINUTE)], "what": "逛飯糰、暖薑茶和浮球串飾攤。"})
			out.append({"when": "散場後", "what": "可到碼頭搭回望安的船。"})
		Lukang.KEY:
			out.append({"when": _hm(Lukang.OPEN_MINUTE), "what": "合院免費立蛋，也能去攤上試喝麵茶。"})
			out.append({"when": _hm(Lukang.NOON_MINUTE), "what": "院子響午時鑼，桌上可以慢慢玩。"})
			out.append({"when": "%s %s–%s" % [_label(Lukang.MAKEUP_DAY), _hm(Lukang.OPEN_MINUTE), _hm(Lukang.CLOSE_MINUTE)], "what": "回合院練習，也能補蓋手帳戳。"})
		DriftPost.KEY:
			out.append({"when": _hm(DriftPost.OPEN_MINUTE), "what": "選問候、蓋印章，寄給朋友或居民。"})
			out.append({"when": _hm(DriftPost.DEPART_MINUTE), "what": "停止收件，可到渡口看郵船起航。"})
			out.append({"when": "%s %s" % [_label(DriftPost.MAIL_DAY),_hm(DriftPost.MAIL_MINUTE)],"what":"到郵局或家中信箱收信。"})
		Donggang.KEY:
			out.append({"when":_hm(Donggang.OPEN_MINUTE),"what":"到工坊替木造模型上色、掛旗。"})
			out.append({"when":_hm(Donggang.SHOW_MINUTE),"what":"到碼頭看模型船亮燈，空手來也歡迎。"})
			out.append({"when":"%s %s–%s"%[_label(Donggang.REPLAY_FIRST),_hm(Donggang.REPLAY_OPEN),_hm(Donggang.REPLAY_CLOSE)],"what":"工坊開放補做。"})
		Tasting.KEY:
			out.append({"when": _hm(Tasting.OPEN_MINUTE), "what": "到工寮挑點心，再去交換。"})
			out.append({"when": _hm(TastingVenue.SHOW_MINUTE), "what": "長桌點燈。下雨移到工寮旁。"})
			out.append({"when": "%s %d–%d 日" % [SEASON_NAMES[_season_of(Tasting.REPLAY_FIRST)], _day_of(Tasting.REPLAY_FIRST), _day_of(Tasting.REPLAY_LAST)], "what": "到工寮補做或領試吃包。"})
		Oyster.KEY:
			out.append({"when": "%s–%s" % [_hm(Oyster.OPEN_MINUTE), _hm(Oyster.CLOSE_MINUTE)], "what": "到工作棚串蚵殼，材料由現場提供。"})
			out.append({"when": "晴天", "what": "到棧橋看蚵船返航，約 %d 遊戲分鐘。" % int(Oyster.BOAT_MINUTES)})
			out.append({"when": "%s %d–%d 日" % [SEASON_NAMES[_season_of(Oyster.REPLAY_FIRST)], _day_of(Oyster.REPLAY_FIRST), _day_of(Oyster.REPLAY_LAST)], "what": "回工作棚補做。"})
		Tide.KEY:
			out.append({"when":_hm(Tide.OPEN_MINUTE),"what":"到港邊找阿潮借竿。"})
			out.append({"when":_hm(Tide.CAST_MINUTE),"what":"依潮位看今年的釣點，留下魚拓。"})
			out.append({"when":_hm(Tide.LIGHT_MINUTE),"what":"棧橋點亮魚燈，空手也可以到觀燈席坐坐。"})
		SeedFair.KEY:
			out.append({"when":_hm(SeedFair.OPEN_MINUTE),"what":"雨停後到渡口棚下，拿收成換一包種子。"})
			out.append({"when":"開市期間","what":"幫小栗把苗牌送回三張桌，空手也可以來。"})
			out.append({"when":"%s–%s" % [_hm(SeedFair.FINALE_MINUTE), _hm(SeedFair.CLOSE_MINUTE)],
				"what":"到換苗棚看交換桌收市，空手也能留下來。"})
		"winter_solstice":
			out.append({"when": "%s 全天" % _span_text_days(id), "what": "到暖灶搓紅白湯圓各 %d 顆。" % Winter.PER_COLOR})
			out.append({"when": "煮 %d 分鐘" % Winter.BOIL_MINUTES, "what": "撈起 %d 碗，趁熱送給居民。" % Winter.BOWLS})
			out.append({"when": "%s起" % _label(Winter.OPEN_LAST + 1), "what": "可回暖灶補煮一鍋湯圓。"})
		Chime.KEY:
			out.append({"when": _hm(Chime.OPEN_MINUTE), "what": "到棧橋交換桌，挑一只風鈴與居民交換。"})
			out.append({"when": _hm(Chime.SHOW_MINUTE), "what": "空手也能看風鈴演出，看完可合照。"})
			out.append({"when": "%s %d–%d 日" % [SEASON_NAMES[_season_of(Chime.OPEN_LAST)], _day_of(Chime.OPEN_LAST + 1), _day_of(Chime.OPEN_LAST + Chime.REPLAY_DAYS)], "what": "可補玩交換，也能看演出。"})
		NewYear.KEY:
			out.append({"when": "%s–%s" % [_hm(NewYear.OPEN_MINUTE), _hm(NewYear.CLOSE_MINUTE)], "what": "逛攤免費試吃，或備年貨籃送居民。"})
			out.append({"when": "%s 全天" % _label(NewYear.REPLAY_DAY), "what": "可補辦年貨籃。"})
		Tiles.KEY:
			out.append({"when": "%s–%s" % [_hm(Tiles.OPEN_MINUTE), _hm(Tiles.SHOW_MINUTE)], "what": "選釉、排圖樣，開窯前送出彩磚。"})
			out.append({"when": _hm(Tiles.SHOW_MINUTE), "what": "看開窯揭曉，送過磚的可領紀念牌。"})
			out.append({"when": "%s %s–%s" % [_label(Tiles.REPLAY_FIRST), _hm(Tiles.OPEN_MINUTE), _hm(Tiles.CLOSE_MINUTE)], "what": "補做一塊彩磚，立即可領紀念牌。"})
		LateStalls.KEY:
			out.append({"when": _hm(LateStalls.OPEN_MINUTE), "what": "點心攤請喝一小杯熱薑茶，坐下來和攤主聊聊。"})
			out.append({"when": "開攤期間", "what": "舊物攤翻一翻、聽老東西的來歷，東西不賣；修物攤想幫忙再動手。"})
			out.append({"when": "%s 前" % _hm(LateStalls.CLOSE_MINUTE), "what": "在修物攤修好一件舊物，就能在手帳蓋今年的印章。"})
		WinterTea.KEY:
			out.append({"when": _hm(WinterTea.OPEN_MINUTE), "what": "跟著茶師挑茶、試水溫，泡一壺茶。"})
			out.append({"when": _hm(WinterTea.SHOW_MINUTE), "what": "空手也能看分茶，泡成的可領茶席墊。"})
			out.append({"when": "%s %s–%s" % [_label(WinterTea.REPLAY_DAY), _hm(WinterTea.OPEN_MINUTE), _hm(WinterTea.CLOSE_MINUTE)], "what": "室內補泡，泡好後可領茶席墊。"})
	return out

## 目前可讀的請帖（依 IDS 順序）。
static func letters(snapshot: Dictionary, actor: String = "") -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var t := _time(snapshot)
	var doy := int(Weather.day_index(t)) % YEAR_DAYS
	for id: String in IDS:
		var one: Dictionary = _letter_at(snapshot, id, actor, t, doy)
		if not one.is_empty():
			out.append(one)
	return out

# ---------------------------------------------------------------- 內部 --

const LETTER_HOSTS := {
	Chishang.KEY: {"name": "池上農友", "plan": "明天從頭城月台搭%s來池上吧，我帶你%s。先到打穀棚打穀，再到田邊灶煮一鍋飯，白飯免費。%s 長桌開蓋秀，空手來看也歡迎。錯過了，%s還能補辦。"},
	Day.KEY: {"name": "五條港小街", "plan": "明天從%s搭%s到府城五條港小街吧。%s今年%s。到%s折一份祝福，或到%s替備桌的家人端茶，都免費，擇一就好。%s–%s 在%s有小演出，空手來看也行，開演後就不能再選紙或茶。錯過了，%s %s–%s 可補選，沒有演出。"},
	Sanyi.KEY: {"name": "木紋工坊","plan": "明天從%s搭%s到三義木雕街吧。%s今年教%s。先到%s看紋路選刀路，再到%s蓋章，免費原木色就能完成。%s 起把窗牌掛上%s，傍晚一起看展。錯過了，%s %s–%s 可補做。"},
	LateStalls.KEY: {"name": "渡口晚班的攤主們", "plan": "白天的活收了以後，渡口邊會亮起幾盞小燈。點心攤備了熱薑茶，舊物攤有幾件老東西想說給你聽，修物攤的工具也借你用。不想動手也沒關係，來坐坐、翻一翻就好。"},
	Repair.KEY: {"name": "渡口南巷的店家", "plan": "風停後的第一個晴天，我們會掛藍布旗。棚裡備好繩具，空手來就能幫忙。有空也來坐坐，一起等點心上桌。"},
	Donggang.KEY:{"name":"東港船匠阿榮","plan":"明天從美濃轉搭平原接駁到東港吧。上色和掛旗都能跟朋友分工。傍晚到碼頭，我們會點亮小船。空手來看，也留了位置給你。"},
	DriftPost.KEY:{"name":"風鈴渡口郵局","plan":"明天來渡口寫張短短的信吧。散步的朋友，或是今年在郵局值班的我，都可以收件。傍晚六點郵船起航，隔天早上八點再來開信箱。"},
	Xinpu.KEY:{"name":"新埔曬場","plan":"從南寮漁港搭公車來曬場。挑果和削皮都能在備果桌試試，風起時再搬到架上。下雨就往棚下走。傍晚來長桌吃一口，空手來也歡迎。"},
	Yuanli.KEY:{"name":"苑裡編席庄","plan":"從南寮漁港搭海線公車來苑裡吧。先到曬草場分藺草，再到工坊試編一片杯墊。%s 巷口掛席，空手來也有位置。"},
	Haikou.KEY:{"name":"海口工坊的阿岸","plan":"從東港搭海線公車過來吧。今年要一起編《%s》。工坊備好了木片和貝殼。%s 來海堤坐，聽三處風鈴接成一首曲。"},
	Magong.KEY: {"name": "馬公港邊", "plan": "從望安渡口搭船到馬公吧。%s 傍晚可以逛攤、幫忙掛燈，晚上 %s 到海堤看花火，散場後也有船回家。"},
	Lukang.KEY: {"name": "鹿港合院", "plan": "從田尾搭接駁來鹿港吧。%s %s 會敲午時鑼。空手來也有蛋能玩，也可以只來喝杯麵茶。"},
	WinterTea.KEY: {"name":"坪林茶屋的阿霧","plan":"到貓空搭山城公車來吧。茶屋備了茶樣，可以帶自己的霧竹茶，也可以直接用現場的。阿梅會提早來幫忙擺桌，傍晚五點等你一起喝茶。"},
	Tiles.KEY: {"name":"新港陶坊師傅","plan":"東石站牌有車來新港。來工作桌挑釉、排陶片，下午五點我們一起開窯。來看作品也歡迎，明天還能補做一塊回家。"},
	Birds.KEY: {"name":"七股濕地解說員","plan":"從北門搭沿海公車來吧。解說牌旁備好望遠鏡，沿木棧道分頭看三個水面。傍晚五點可直接來看鳥群，雨天到觀察棚見。"},
	Radish.KEY:{"name":"桂姨","plan":"田裡的白玉蘿蔔熟了。來拔三種大小各一根，送到分籃桌。湯灶和曬棚都收，傍晚六點一起喝湯。"},
	Kite.KEY:{"name":"南寮風箏攤","plan":"到南寮草地看海風吧！先在風箏攤挑圖樣，順風時再放線。遇到下雨，來棚裡彩繪就好。"},
	PingxiWish.KEY:{"name":"十分紙燈舖", "plan":"瑞芳的支線會帶你到十分。明天先來紙燈舖挑喜歡的圖樣，晚上七點到河岸廣場。也歡迎空手來看燈。"},
	Fair.KEY: {"name": "新社花市攤主", "plan": "山坡上的花市要開了！到香菇寮、水果攤和花攤各挑一樣喜歡的樣品，再拿去南巷展桌做成你的風土籃。"},
	Lighthouse.KEY: {"name": "阿潮", "plan": "明晚去南岸等船吧。我把舊燈留給你們巡，三盞都看過了，再到棧橋告訴我。海風吹起來時，港外的船就要回家了。"},
	Stars.KEY: {"name": "星禾", "plan": "傍晚來南岸散步吧。我今年畫了三條找星星的線索，七點後可以試試看。空手來也有星光看。下雨就在觀星棚碰面。"},
	Canal.KEY: {"name":"星禾","plan":"橋邊的紀念牌立好了。阿泉伯想帶大家沿圳開水，先從圳頭往下走，再回橋邊找我們。晚上七點也歡迎來看田裡的燈影。"},
	Tasting.KEY: {"name": "阿曬", "plan": "到北門走走吧。工寮有免費試吃材料，自己曬的鹽也能帶來。傍晚到堤邊，我會把交換桌的燈點起來。"},
	"huazhai": {"name": "米露", "plan": "紙燈罩已經送到燈架旁了。想挑圖樣，可以先來幫忙掛燈。入夜後沿小路猜燈謎，記得回廣場看米龜亮起來。"},
	"dragon_boat": {"name": "小川", "plan": "聽到鼓聲就沿河過來。桂姨包了粽子，阿絮也帶了香包。到公告牌可以報名划船，也可以搭觀景船慢慢看河。"},
	"moon_supper": {"name": "小栗", "plan": "月宴那幾天，渡口一走近就有文旦香。我在共餐桌留了位子。來挑一顆文旦擺果盤，或等月亮升起時過來坐坐。"},
	"winter_solstice": {"name": "米露", "plan": "灶已經暖了。來搓幾顆紅白圓仔吧，等它們浮上來，我們就盛碗熱的送出去。"},
	"flower_parade": {"name": "星禾", "plan": "花車還留了幾個空位。先到告示板領花，用%s各一朵佈置上去。傍晚我們沿著園藝街慢慢走。"},
	"wangan_chime_fair": {"name": "小栗", "plan": "棧橋留了張交換桌，空手來也能從貝殼、海浪和星砂三款風鈴裡挑一只。傍晚六點，等海風吹過去，整排風鈴會一起響。"},
	HarvestShow.KEY: {"name": "茂叔", "plan": "今年的秋收展叫「%s」。%s 我在渡口東側，%s 會掛上今年的牌子，空手來也歡迎。"},
	"dadaocheng_new_year": {"name": "阿榆", "plan": "迪化街的攤子一入夜就熱鬧。先去試吃，再挑一張年貨單，攤上有免費備品。包好一籃，就能請攤主送給望安的朋友。"},
	"dongshi_oyster_day": {"name": "阿珠", "plan": "蚵殼洗好了，來棚下串一段吧。朋友晚點到也能接手。下雨照常開工，晴天還能到棧橋看船返航。"},
	Tide.KEY: {"name":"阿潮","plan":"今年遇上%s，%s 到%s下竿。上午可以先到借竿桌找我，傍晚也歡迎帶朋友來坐著看魚燈。"},
	SeedFair.KEY:{"name":"小栗","plan":"今年的換苗市叫「%s」。%s雨停了，我就把棚打開。想換種子，先看看節慶曆。空手也能送苗牌，傍晚歡迎留下來看收市。"},
}

static func _span_text_days(id: String) -> String:
	var s: Dictionary = _schedule(id)
	var first: int = int(s["first"])
	var last: int = int(s["last"])
	return _label(first) if first == last else "%s %d–%d 日" % [SEASON_NAMES[_season_of(first)], _day_of(first), _day_of(last)]

static func _letter_time(id: String) -> String:
	if id == Chishang.KEY:
		return "%s–%s" % [_hm(Chishang.OPEN_MINUTE), _hm(Chishang.CLOSE_MINUTE)]
	if id == LateStalls.KEY:
		return "%s–%s" % [_hm(LateStalls.OPEN_MINUTE), _hm(LateStalls.CLOSE_MINUTE)]
	if id == Sanyi.KEY:
		return "%s–%s" % [_hm(Sanyi.OPEN_MINUTE), _hm(Sanyi.CLOSE_MINUTE)]
	if id == Day.KEY:
		return "%s–%s" % [_hm(Day.OPEN_MINUTE), _hm(Day.CLOSE_MINUTE)]
	if id == Repair.KEY:
		return "%s–%s" % [_hm(Repair.OPEN_MINUTE), _hm(Repair.SNACK_CLOSE_MINUTE)]
	if id == Lukang.KEY:
		return "%s–%s" % [_hm(Lukang.OPEN_MINUTE), _hm(Lukang.CLOSE_MINUTE)]
	if id == Magong.KEY:
		return "%s–%s" % [_hm(Magong.OPEN_MINUTE), _hm(Magong.CLOSE_MINUTE)]
	if id==Tide.KEY:return "%s–%s"%[_hm(Tide.OPEN_MINUTE),_hm(Tide.CLOSE_MINUTE)]
	if id==SeedFair.KEY:return "%s–%s"%[_hm(SeedFair.OPEN_MINUTE),_hm(SeedFair.CLOSE_MINUTE)]
	if id==Donggang.KEY:return "%s–%s"%[_hm(Donggang.OPEN_MINUTE),_hm(Donggang.CLOSE_MINUTE)]
	if id==DriftPost.KEY:return "%s–%s"%[_hm(DriftPost.OPEN_MINUTE),_hm(DriftPost.CLOSE_MINUTE)]
	if id==Xinpu.KEY:return "%s–%s"%[_hm(Xinpu.OPEN_MINUTE),_hm(Xinpu.CLOSE_MINUTE)]
	if id==Yuanli.KEY:return "%s–%s"%[_hm(Yuanli.OPEN_MINUTE),_hm(Yuanli.CLOSE_MINUTE)]
	if id==Haikou.KEY:return "%s–%s"%[_hm(Haikou.OPEN_MINUTE),_hm(Haikou.CLOSE_MINUTE)]
	if id == WinterTea.KEY:return "%s–%s" % [_hm(WinterTea.OPEN_MINUTE),_hm(WinterTea.CLOSE_MINUTE)]
	if id == Tiles.KEY:return "%s–%s" % [_hm(Tiles.OPEN_MINUTE),_hm(Tiles.CLOSE_MINUTE)]
	if id == Birds.KEY:
		return "%s–%s" % [_hm(Birds.OPEN_MINUTE),_hm(Birds.CLOSE_MINUTE)]
	if id == Radish.KEY:return "%s–%s" % [_hm(Radish.OPEN_MINUTE),_hm(Radish.CLOSE_MINUTE)]
	if id == Kite.KEY:return "%s–%s" % [_hm(Kite.OPEN_MINUTE),_hm(Kite.CLOSE_MINUTE)]
	if id == PingxiWish.KEY:
		return "%s–%s" % [_hm(PingxiWish.OPEN_MINUTE),_hm(PingxiWish.CLOSE_MINUTE)]
	if id == Fair.KEY:
		return "%s–%s" % [_hm(Fair.OPEN_MINUTE), _hm(Fair.CLOSE_MINUTE)]
	if id == Lighthouse.KEY:
		return "%s–%s" % [_hm(Lighthouse.OPEN_MINUTE), _hm(Lighthouse.CLOSE_MINUTE)]
	if id == Stars.KEY:
		return "%s–%s" % [_hm(Stars.OPEN_MINUTE), _hm(Stars.CLOSE_MINUTE)]
	if id == Canal.KEY:
		return "%s–%s" % [_hm(Canal.OPEN_MINUTE), _hm(Canal.CLOSE_MINUTE)]
	match id:
		"huazhai":
			return "%s–%s" % [_hm(Huazhai.OPEN_START), _hm(Huazhai.OPEN_END)]
		HarvestShow.KEY:
			return "%s–%s" % [_hm(HarvestShow.OPEN_MINUTE), _hm(HarvestShow.CLOSE_MINUTE)]
		Chime.KEY:
			return "%s–%s" % [_hm(Chime.OPEN_MINUTE), _hm(Chime.CLOSE_MINUTE)]
		NewYear.KEY:
			return "%s–%s" % [_hm(NewYear.OPEN_MINUTE), _hm(NewYear.CLOSE_MINUTE)]
		Oyster.KEY:
			return "%s–%s" % [_hm(Oyster.OPEN_MINUTE), _hm(Oyster.CLOSE_MINUTE)]
		"flower_parade":
			return "%s 起可發車" % _hm(Parade.START_MINUTE)
	return "全天"

static func _time(snapshot: Dictionary) -> float:
	return Weather.safe_time(snapshot.get("time", 0.0))

static func _year(t: float) -> int:
	return int(floorf(Weather.day_index(t) / float(YEAR_DAYS))) + 1

static func _season_of(doy: int) -> int:
	return floori(float(doy) / float(Weather.DAYS_PER_SEASON))

static func _day_of(doy: int) -> int:
	return doy % Weather.DAYS_PER_SEASON + 1

static func _label(doy: int) -> String:
	return "%s %d 日" % [SEASON_NAMES[_season_of(doy)], _day_of(doy)]

static func _hm(minute: float) -> String:
	var total: int = int(minute)
	return "%02d:%02d" % [floori(float(total) / 60.0), total % 60]

## 有曆法活動的年內日（0 起算）：first/last＝正場（open）首末日；invite＝前一日邀請/備燈（-1 沒有）；
## replay＝補辦起日（持續到年底）。
static func _schedule(id: String, time: float = 0.0) -> Dictionary:
	if id == Repair.KEY:
		var cal := Repair.calendar(time)
		if not bool(cal.announced) or int(cal.open_doy) < 0:
			return {}
		return {"first": cal.open_doy, "last": cal.open_doy, "invite": cal.wind_doy}
	if id == Day.KEY:
		return {"first": Day.MAIN_DAY, "last": Day.MAIN_DAY, "invite": Day.INVITE_DAY,
			"replay": Day.CATCHUP_DAY, "replay_last": Day.CATCHUP_DAY, "invite_name": "收請帖"}
	if id == Sanyi.KEY:
		return {"first": Sanyi.MAIN_DAY, "last": Sanyi.MAIN_DAY, "invite": Sanyi.INVITE_DAY,
			"replay": Sanyi.CATCHUP_DAY, "replay_last": Sanyi.CATCHUP_DAY, "invite_name": "收請帖"}
	if id == Chishang.KEY:
		return {"first": Chishang.EVENT_DAY, "last": Chishang.EVENT_DAY, "invite": Chishang.INVITE_DAY,
			"replay": Chishang.MAKEUP_DAY, "replay_last": Chishang.MAKEUP_DAY, "invite_name": "收請帖"}
	if id == Lukang.KEY:
		return {"first": Lukang.MAIN_DAY, "last": Lukang.MAIN_DAY, "invite": Lukang.INVITE_DAY, "replay": Lukang.MAKEUP_DAY, "replay_last": Lukang.MAKEUP_DAY, "invite_name": "收請帖"}
	if id == LateStalls.KEY:
		return {"first": LateStalls.OPEN_FIRST, "last": LateStalls.OPEN_LAST, "invite": LateStalls.INVITE_DAY, "replay": -1, "invite_name": "收請帖"}
	if id == Magong.KEY:
		return {"first": Magong.OPEN_FIRST, "last": Magong.OPEN_LAST, "invite": Magong.INVITE_DAY, "replay": -1, "invite_name": "收請帖"}
	if id==SeedFair.KEY:
		return {"first":SeedFair.OPEN_DAY,"last":SeedFair.OPEN_DAY,"invite":SeedFair.INVITE_DAY,"replay":-1,"invite_name":"收請帖"}
	if id==Tide.KEY:
		return {"first":Tide.OPEN_DAY,"last":Tide.OPEN_DAY,"invite":Tide.INVITE_DAY,"replay":-1,"invite_name":"收請帖"}
	if id==Donggang.KEY:
		return {"first":Donggang.OPEN_FIRST,"last":Donggang.OPEN_LAST,"invite":Donggang.INVITE_DAY,"replay":Donggang.REPLAY_FIRST,"replay_last":Donggang.REPLAY_LAST,"invite_name":"收請帖"}
	if id==DriftPost.KEY:
		return {"first":DriftPost.OPEN_FIRST,"last":DriftPost.OPEN_LAST,"invite":DriftPost.INVITE_DAY,"replay":-1,"invite_name":"收請帖"}
	if id==Xinpu.KEY:
		return {"first":Xinpu.OPEN_FIRST,"last":Xinpu.OPEN_LAST,"invite":Xinpu.INVITE_DAY,"replay":Xinpu.REPLAY_FIRST,"replay_last":Xinpu.REPLAY_LAST,"invite_name":"收請帖"}
	if id==Yuanli.KEY:
		return {"first":Yuanli.OPEN_FIRST,"last":Yuanli.OPEN_LAST,"invite":Yuanli.INVITE_DAY,"replay":Yuanli.REPLAY_FIRST,"replay_last":Yuanli.REPLAY_LAST,"invite_name":"收請帖"}
	if id==Haikou.KEY:
		return {"first":Haikou.OPEN_FIRST,"last":Haikou.OPEN_LAST,"invite":Haikou.INVITE_DAY,"replay":Haikou.REPLAY_FIRST,"replay_last":Haikou.REPLAY_LAST,"invite_name":"收請帖"}
	if id == WinterTea.KEY:
		return {"first":WinterTea.OPEN_DAY,"last":WinterTea.OPEN_DAY,"invite":WinterTea.INVITE_DAY,
			"replay":WinterTea.REPLAY_DAY,"replay_last":WinterTea.REPLAY_DAY,"invite_name":"收請帖"}
	if id == Tiles.KEY:
		return {"first":Tiles.OPEN_FIRST,"last":Tiles.OPEN_LAST,"invite":Tiles.INVITE_DAY,
			"replay":Tiles.REPLAY_FIRST,"replay_last":Tiles.REPLAY_LAST,"invite_name":"收請帖"}
	if id == Birds.KEY:
		return {"first":Birds.OPEN_FIRST,"last":Birds.OPEN_LAST,"invite":Birds.INVITE_DAY,
			"replay":Birds.REPLAY_FIRST,"replay_last":Birds.REPLAY_LAST,"invite_name":"收請帖"}
	if id == Radish.KEY:
		return {"first":Radish.OPEN_DAY,"last":Radish.OPEN_DAY,"invite":Radish.INVITE_DAY,"replay":Radish.REPLAY_FIRST,"replay_last":Radish.REPLAY_LAST,"invite_name":"收請帖"}
	if id == Kite.KEY:
		return {"first":Kite.OPEN_DAY,"last":Kite.OPEN_DAY,"invite":Kite.INVITE_DAY,"replay":Kite.REPLAY_FIRST,"replay_last":Kite.REPLAY_LAST,"invite_name":"收請帖"}
	if id == PingxiWish.KEY:
		return {"first":PingxiWish.OPEN_FIRST,"last":PingxiWish.OPEN_LAST,"invite":PingxiWish.INVITE_DAY,"replay":PingxiWish.REPLAY_FIRST,"replay_last":PingxiWish.REPLAY_LAST,"invite_name":"收請帖"}
	if id == Fair.KEY:
		return {"first": Fair.OPEN_FIRST, "last": Fair.OPEN_LAST, "invite": Fair.INVITE_DAY, "replay": Fair.REPLAY_FIRST, "replay_last": Fair.REPLAY_LAST, "invite_name": "收請帖"}
	if id == Lighthouse.KEY:
		return {"first": Lighthouse.OPEN_FIRST, "last": Lighthouse.OPEN_LAST, "invite": Lighthouse.INVITE_DAY,
			"replay": Lighthouse.REPLAY_FIRST, "replay_last": Lighthouse.REPLAY_LAST, "invite_name": "收請帖"}
	if id == Stars.KEY:
		return {"first": Stars.OPEN_FIRST, "last": Stars.OPEN_LAST, "invite": Stars.INVITE_DAY,
			"replay": Stars.REPLAY_FIRST, "replay_last": Stars.REPLAY_LAST, "invite_name": "收請帖"}
	if id == Canal.KEY:
		return {"first":Canal.OPEN_FIRST,"last":Canal.OPEN_LAST,"invite":Canal.INVITE_DAY,
			"replay":Canal.REPLAY_FIRST,"replay_last":Canal.REPLAY_LAST,"invite_name":"收請帖"}
	if id == Tasting.KEY:
		return {"first": Tasting.OPEN_FIRST, "last": Tasting.OPEN_LAST, "invite": Tasting.INVITE_DAY,
			"replay": Tasting.REPLAY_FIRST, "replay_last": Tasting.REPLAY_LAST, "invite_name": "收請帖"}
	match id:
		"huazhai":
			return {"first": Huazhai.FEST_DAY, "last": Huazhai.FEST_DAY, "invite": Huazhai.PREP_DAY,
				"replay": Huazhai.REPLAY_DAY, "invite_name": "備燈"}
		"dragon_boat":
			return {"first": Dragon.OPEN_FIRST, "last": Dragon.OPEN_LAST, "invite": Dragon.OPEN_FIRST - 1,
				"replay": Dragon.OPEN_LAST + 1, "invite_name": "收請帖"}
		"moon_supper":
			return {"first": Moon.OPEN_FIRST, "last": Moon.OPEN_LAST, "invite": Moon.INVITE_DAY,
				"replay": Moon.OPEN_LAST + 1, "invite_name": "收請帖"}
		"winter_solstice":
			return {"first": Winter.OPEN_FIRST, "last": Winter.OPEN_LAST, "invite": Winter.INVITE_DAY,
				"replay": Winter.OPEN_LAST + 1, "invite_name": "收邀請"}
		"flower_parade":
			return {"first": Parade.OPEN_FIRST, "last": Parade.OPEN_LAST, "invite": Parade.OPEN_FIRST - 1,
				"replay": Parade.OPEN_LAST + 1, "invite_name": "收請帖"}
		Chime.KEY:
			return {"first": Chime.OPEN_FIRST, "last": Chime.OPEN_LAST, "invite": Chime.INVITE_DAY,
				"replay": Chime.OPEN_LAST + 1, "replay_last": Chime.OPEN_LAST + Chime.REPLAY_DAYS, "invite_name": "收請帖"}
		HarvestShow.KEY:
			return {"first": HarvestShow.OPEN_FIRST, "last": HarvestShow.OPEN_LAST, "invite": HarvestShow.INVITE_DAY,
				"replay": HarvestShow.OPEN_LAST + 1, "replay_last": HarvestShow.OPEN_LAST + HarvestShow.REPLAY_DAYS, "invite_name": "收請帖"}
		NewYear.KEY:
			return {"first": NewYear.OPEN_FIRST, "last": NewYear.OPEN_LAST, "invite": NewYear.INVITE_DAY,
				"replay": NewYear.REPLAY_DAY, "replay_last": NewYear.REPLAY_DAY, "invite_name": "收請帖"}
		Oyster.KEY:
			return {"first": Oyster.OPEN_FIRST, "last": Oyster.OPEN_LAST, "invite": Oyster.INVITE_DAY,
				"replay": Oyster.REPLAY_FIRST, "replay_last": Oyster.REPLAY_LAST, "invite_name": "收請帖"}
	return {}

## 日曆階段：upcoming／invite／open／replay（取自各模組自己的 calendar()）。
static func _calendar_phase(id: String, t: float) -> String:
	if id == Repair.KEY:
		match str(Repair.calendar(t).phase):
			"gust", "waiting": return "invite"
			"open", "closing": return "open"
			"closed": return "closed"
		return "upcoming"
	if id == Chishang.KEY:
		# 正場當天 09:00 前仍算邀請中（請帖可讀）；補辦日 09:00–18:00 為可重溫。
		match str(Chishang.calendar(t).phase):
			"invite", "waiting": return "invite"
			"open": return "open"
			"makeup": return "replay"
			"closed": return "closed"
		return "upcoming"
	if id == Day.KEY:
		var street := str(Day.calendar(t).phase)
		return "replay" if street == "catchup" else street
	if id == Sanyi.KEY:
		var workshop := str(Sanyi.calendar(t).phase)
		return "replay" if workshop == "catchup" else workshop
	if id == Lukang.KEY:
		var phase := str(Lukang.calendar(t).phase)
		match phase:
			"makeup": return "replay"
			"interval": return "closed"
		return phase
	if id == Magong.KEY:
		var stamp := Magong.calendar(t)
		match str(stamp.phase):
			"prep", "show": return "open"
			"interval": return "upcoming" if int(stamp.day) == Magong.OPEN_LAST else "closed"
		return str(stamp.phase)
	if id == LateStalls.KEY:
		var stall := LateStalls.calendar(t)
		var stall_phase := str(stall.phase)
		# 兩晚之間（首晚收攤後到次晚開攤前）仍是活動期間，不算散場。
		if stall_phase == "closed" and int(stall.doy) >= LateStalls.OPEN_FIRST and int(stall.doy) <= LateStalls.OPEN_LAST and not (int(stall.doy) == LateStalls.OPEN_LAST and float(stall.minute) >= LateStalls.CLOSE_MINUTE):
			return "upcoming"
		return stall_phase if stall_phase in ["upcoming", "invite", "open", "closed"] else "upcoming"
	if id==SeedFair.KEY:return str(SeedFair.calendar(t).phase)
	if id==Tide.KEY:return str(Tide.calendar(t).phase)
	if id==Donggang.KEY:return str(Donggang.calendar(t).phase)
	if id==DriftPost.KEY:return str(DriftPost.calendar(t).phase)
	if id==Xinpu.KEY:return str(Xinpu.calendar(t).phase)
	if id==Yuanli.KEY:return str(Yuanli.calendar(t).phase)
	if id==Haikou.KEY:return str(Haikou.calendar(t).phase)
	if id == Radish.KEY:
		var farm_phase := str(Radish.calendar(t).phase)
		return "invite" if farm_phase=="waiting" else farm_phase
	if id == Kite.KEY:return str(Kite.calendar(t).phase)
	if id == PingxiWish.KEY:return str(PingxiWish.calendar(t).phase)
	if id == Fair.KEY:
		return str(Fair.calendar(t).phase)
	if id == Lighthouse.KEY:
		return str(Lighthouse.calendar(t).phase)
	if id == Stars.KEY:
		return str(Stars.calendar(t).phase)
	if id == Canal.KEY:
		return str(Canal.calendar(t).phase)
	if id == Birds.KEY:
		return str(Birds.calendar(t).phase)
	if id == Tiles.KEY:
		return str(Tiles.calendar(t).phase)
	if id == WinterTea.KEY:
		return str(WinterTea.calendar(t).phase)
	if id == Tasting.KEY:
		return str(Tasting.calendar(t).phase)
	var day := int(Weather.day_index(t)) % YEAR_DAYS
	if (id == "dragon_boat" and day == Dragon.OPEN_FIRST - 1) or (id == "flower_parade" and day == Parade.OPEN_FIRST - 1):
		return "invite"
	match id:
		"huazhai":
			var h: Dictionary = Huazhai.calendar(t)
			if bool(h["replay"]):
				return "replay"
			var p: String = str(h["phase"])
			if p == "preparation":
				return "invite"
			if p == "after":return "closed"
			return "open" if p == "open" else "upcoming"
		"dragon_boat":
			return str(Dragon.calendar(t)["phase"])
		"moon_supper":
			return str(Moon.calendar(t)["phase"])
		"winter_solstice":
			return str(Winter.calendar(t)["phase"])
		"flower_parade":
			return str(Parade.calendar(t)["phase"])
		Chime.KEY:
			return str(Chime.calendar(t)["phase"])
		HarvestShow.KEY:
			return str(HarvestShow.calendar(t)["phase"])
		NewYear.KEY:
			var phase:String=NewYear.calendar(t)["phase"]
			if phase=="idle":return "upcoming"
			if phase=="waiting":return "upcoming" if fposmod(t,Weather.DAY_SECONDS)<NewYear.OPEN_MINUTE else "closed"
			return phase
		Oyster.KEY:
			var cal: Dictionary = Oyster.calendar(t)
			var p: String = str(cal.get("phase", "upcoming"))
			if p == "waiting":
				return "upcoming"
			return p if p in ["upcoming", "invite", "open", "closed", "replay"] else "upcoming"
	return "upcoming"

## 正場日期（與時段）的短描述，供提醒文字使用。
static func _span_text(id: String) -> String:
	if id == Chishang.KEY:
		return "%s %s" % [_span_text_days(id), _letter_time(id)]
	if id == LateStalls.KEY:
		return "%s %s" % [_span_text_days(id), _letter_time(id)]
	if id == Lukang.KEY or id == Sanyi.KEY or id == Day.KEY:
		return "%s %s" % [_span_text_days(id), _letter_time(id)]
	if id == Magong.KEY:
		return "%s %s" % [_span_text_days(id), _letter_time(id)]
	if id==SeedFair.KEY:return "%s %s"%[_label(SeedFair.OPEN_DAY),_letter_time(id)]
	if id==Yuanli.KEY:return "%s %s"%[_label(Yuanli.OPEN_FIRST),_letter_time(id)]
	if id==Haikou.KEY:return "%s %s"%[_label(Haikou.OPEN_FIRST),_letter_time(id)]
	if id==Tide.KEY:return "%s %s"%[_label(Tide.OPEN_DAY),_letter_time(id)]
	if id == Lighthouse.KEY:
		return "夏 13 日 %s–%s" % [_hm(Lighthouse.OPEN_MINUTE), _hm(Lighthouse.CLOSE_MINUTE)]
	if id == Stars.KEY:
		return "夏 7 日 %s–%s" % [_hm(Stars.OPEN_MINUTE), _hm(Stars.CLOSE_MINUTE)]
	if id == Canal.KEY:
		return "春 6 日 %s–%s" % [_hm(Canal.OPEN_MINUTE),_hm(Canal.CLOSE_MINUTE)]
	if id == Tasting.KEY:
		return "夏 8 日 %s–%s" % [_hm(Tasting.OPEN_MINUTE), _hm(Tasting.CLOSE_MINUTE)]
	var s: Dictionary = _schedule(id)
	if s.is_empty():
		return ""
	var first: int = int(s["first"])
	var last: int = int(s["last"])
	var days: String = _label(first) if first == last else "%s %d–%d 日" % [SEASON_NAMES[_season_of(first)], _day_of(first), _day_of(last)]
	if id == "huazhai":
		days += " %s–%s" % [_hm(Huazhai.OPEN_START), _hm(Huazhai.OPEN_END)]
	if id == HarvestShow.KEY:
		days += " %s–%s" % [_hm(HarvestShow.OPEN_MINUTE), _hm(HarvestShow.CLOSE_MINUTE)]
	if id == Chime.KEY:
		days += " 09:00–22:00"
	if id == NewYear.KEY:
		days += " 17:00–22:00"
	if id == Oyster.KEY:
		days += " %s–%s" % [_hm(Oyster.OPEN_MINUTE), _hm(Oyster.CLOSE_MINUTE)]
	return days

static func _window(id: String) -> String:
	if id == Chishang.KEY:
		return "%s；%s收請帖；%s 開蓋秀；%s %s–%s 可補辦" % [_span_text(id), _label(Chishang.INVITE_DAY), _hm(Chishang.SHOW_MINUTE),
			_label(Chishang.MAKEUP_DAY), _hm(Chishang.OPEN_MINUTE), _hm(Chishang.MAKEUP_CLOSE_MINUTE)]
	if id == LateStalls.KEY:
		return "%s・%s 收請帖" % [_span_text(id), _label(LateStalls.INVITE_DAY)]
	if id == Day.KEY:
		return "%s；%s收請帖；%s–%s 小演出；%s %s–%s 可補選" % [_span_text(id), _label(Day.INVITE_DAY), _hm(Day.SCENE_MINUTE), _hm(Day.SCENE_END),
			_label(Day.CATCHUP_DAY), _hm(Day.CATCHUP_OPEN), _hm(Day.CATCHUP_CLOSE)]
	if id == Sanyi.KEY:
		return "%s；%s收請帖；%s 起傍晚展示；%s %s–%s 可補做" % [_span_text(id), _label(Sanyi.INVITE_DAY), _hm(Sanyi.GALLERY_MINUTE),
			_label(Sanyi.CATCHUP_DAY), _hm(Sanyi.CATCHUP_OPEN), _hm(Sanyi.CATCHUP_CLOSE)]
	if id == Lukang.KEY:
		return "%s・%s 午時鑼" % [_span_text(id), _hm(Lukang.NOON_MINUTE)]
	if id == Magong.KEY:
		return "%s・%s 起看花火" % [_span_text(id), _hm(Magong.SHOW_MINUTE)]
	if id==SeedFair.KEY:return _span_text(id)+"・前一日收請帖"
	if id==Tide.KEY:
		return "%s %s–%s・%s開釣"%[_label(Tide.OPEN_DAY),_hm(Tide.OPEN_MINUTE),_hm(Tide.CLOSE_MINUTE),_hm(Tide.CAST_MINUTE)]
	if id==Donggang.KEY:return "每三年一次・%s %s"%[_span_text_days(id),_letter_time(id)]
	if id==DriftPost.KEY:return _span_text_days(id)+" "+_letter_time(id)+"；18:00 停止收件"
	if id==Xinpu.KEY:return _span_text_days(id)+" "+_letter_time(id)+"；秋 12 日可到棚下補做"
	if id==Yuanli.KEY:return _span_text_days(id)+" "+_letter_time(id)+"；%s可到工坊補編" % _label(Yuanli.REPLAY_FIRST)
	if id==Haikou.KEY:return _span_text(id)+"；%s起聽合奏" % _hm(Haikou.SHOW_MINUTE)
	if id == WinterTea.KEY:
		return _span_text_days(id)+" "+_letter_time(id)+"；17:00 開茶席；冬 8 日 09:00–20:00 可補泡"
	if id == Tiles.KEY:
		return _span_text_days(id)+" "+_letter_time(id)+"；17:00 開窯；春 4 日 09:00–20:00 可補做"
	if id == Birds.KEY:
		return _span_text_days(id)+" "+_letter_time(id)+"；秋 12 日收請帖；17:00 可賞鳥；冬 1–3 日 08:00–20:00 可補玩"
	if id == Radish.KEY:return _span_text(id) + " " + _letter_time(id) + "　冬 3 日收請帖，冬 5–6 日可補玩"
	if id == Kite.KEY:return _span_text(id) + " " + _letter_time(id) + "；夏 1 日收請帖；夏 3–4 日可補玩"
	if id == PingxiWish.KEY:
		return _span_text(id) + " " + _letter_time(id) + "；春 6 日收請帖；19:00 燈隊升空；春 8–9 日可補放"
	if id == Fair.KEY:
		return _span_text(id) + " " + _letter_time(id) + "；秋 1 日收請帖；秋 4–7 日可補做"
	if id == Lighthouse.KEY:
		return _span_text(id) + "；夏 12 日收請帖；夏 14 日 08:00–17:00 可補巡"
	if id == Stars.KEY:
		return _span_text(id) + "；夏 6 日收請帖；19:00 看星；夏 8–9 日 08:00–20:00 可補畫"
	if id == Canal.KEY:
		return _span_text(id) + "；春 5 日收請帖；19:00 看燈影；春 7–8 日 09:00–19:00 可補走"
	if id == Tasting.KEY:
		return _span_text(id) + "；夏 7 日收請帖；17:30 點燈；夏 9–14 日可在工寮補做"
	var s: Dictionary = _schedule(id)
	if s.is_empty():
		match id:
			"salt_mirror":
				return "不限日期，達成條件後隨時可玩（晴天戶外鏡池、雨天室內模型）"
			"mine_lantern":
				return "不限日期，達成條件後隨時可玩（發車後礦車行駛 %d 分鐘）" % MineLantern.TRAVEL_MINUTES
			"tea_exhibit":
				return "不限日期，達成條件後隨時可玩（每只杯燒 %d 分鐘）" % TeaExhibit.FIRE_MINUTES
			"jibei":
				return "不限日期，達成條件後隨時可玩（退潮晴天現場觀察，高潮或下雨改岸邊模型）"
		return ""
	var text: String = _span_text(id)
	if id == "flower_parade":
		text += "，%s 起可發車" % _hm(Parade.START_MINUTE)
	elif id not in ["huazhai", HarvestShow.KEY, Chime.KEY, NewYear.KEY, Oyster.KEY]:
		text += " 全天"
	if int(s["invite"]) >= 0:
		text += "；%s %s" % [_label(int(s["invite"])), s["invite_name"]]
	if id == Oyster.KEY:
		return text + "；%s–%d 日可補玩（同樣 %s–%s）" % [_label(int(s["replay"])), _day_of(int(s["replay_last"])),
			_hm(Oyster.OPEN_MINUTE), _hm(Oyster.CLOSE_MINUTE)]
	if id == HarvestShow.KEY:
		return text + "；秋 6 日可補展"
	if id == Chime.KEY:
		return text + "；18:00 聽風鈴；秋 13–14 日可補玩"
	text += "；%s起補辦至年底" % _label(int(s["replay"]))
	if id == "flower_parade":
		text += "（補辦發車不限時）"
	return text

static func _unlocked(id: String, snapshot: Dictionary) -> bool:
	if id == Chishang.KEY:
		# 伺服器的 own_festival_access 優先；舊房或一般 fixture 沒有時，野餐後即可搭接駁前往。
		var gate: Variant = snapshot.get("own_festival_access")
		if gate is Dictionary and (gate as Dictionary).get(id) is bool:
			return gate[id]
		return snapshot.get("picnic", false) == true
	if id == Day.KEY:
		return _fucheng_unlocked(snapshot)
	if id == Sanyi.KEY:
		return _sanyi_unlocked(snapshot)
	if id == Repair.KEY:
		return snapshot.get("picnic", false)
	if id == Magong.KEY:
		return snapshot.get("picnic", false)
	if id==SeedFair.KEY:return snapshot.get("picnic",false)
	if id == LateStalls.KEY:return snapshot.get("picnic", false)
	if id==DriftPost.KEY:return snapshot.get("picnic",false)
	match id:
		"huazhai", "dragon_boat", Chime.KEY, HarvestShow.KEY, NewYear.KEY, Lighthouse.KEY, PingxiWish.KEY, Stars.KEY:return snapshot.get("picnic", false)
		"moon_supper", "winter_solstice":
			return snapshot.get("picnic", false) and Community.table_cell(snapshot) != Community.NO_CELL
	var access: Variant = snapshot.get("own_festival_access")
	if access is Dictionary and access.get(id) is bool:return access[id]
	if id == Canal.KEY:return snapshot.get("history_memory",{}).get("plaque",false)
	# A room running an earlier build may lack the small global summary.
	var view_key: String = {
		"flower_parade": Parade.VIEW_KEY, "salt_mirror": SaltMirror.VIEW_KEY,
		"mine_lantern": MineLantern.VIEW_KEY, "tea_exhibit": TeaExhibit.VIEW_KEY,
		"jibei": JibeiWeir.VIEW_KEY, Tasting.KEY: Tasting.VIEW_KEY,
	}.get(id, "")
	var view: Variant = snapshot.get(view_key)
	if view is Dictionary and view.get("available") is bool:return view.available
	return id == "jibei" and snapshot.get("picnic", false) and Transit.boat_open(snapshot)

## 府城七夕：野餐完成加上本人的鹽田來信（與麻豆往府城公車同一條件）。伺服器的 own_festival_access[Day.KEY] 優先；
## 沒有時才沿用北門試吃桌的個人摘要（同樣是鹽田來信），野餐單獨不會解鎖。
static func _fucheng_unlocked(snapshot: Dictionary) -> bool:
	var gate: Variant = snapshot.get("own_festival_access")
	if gate is Dictionary and (gate as Dictionary).get(Day.KEY) is bool:
		return gate[Day.KEY]
	if snapshot.get("picnic", false) != true:
		return false
	var view: Variant = snapshot.get(Tasting.VIEW_KEY)
	return view is Dictionary and (view as Dictionary).get("available") == true

## 三義與苑裡同一條件（Transit.tea_unlocked：第一章完成）。私有後端只在三義送 view，所以在其他區域靠全域摘要判斷：
## 先看自己的 access，其次是苑裡的 access（野餐＋tea_unlocked，條件相同），最後才在快照像完整狀態時直接問 Transit。
static func _sanyi_unlocked(snapshot: Dictionary) -> bool:
	var gate: Variant = snapshot.get("own_festival_access")
	if gate is Dictionary:
		for key: String in [Sanyi.KEY, Yuanli.KEY]:
			if (gate as Dictionary).get(key) is bool:
				return gate[key]
	if not (snapshot.get("board") is bool and snapshot.get("picnic") is bool):
		return false
	var chapter: Variant = snapshot.get("chapter_one", {"shipped": false, "watered": false, "harvests": {}})
	if not (chapter is Dictionary and chapter.has_all(["shipped", "watered", "harvests"])):
		return false
	return Transit.tea_unlocked(snapshot)

## 池上主人依池上模組自己的年度（0 起算）兩年輪替；不用本檔一起算的 _year。
static func _chishang_host(t: float) -> Dictionary:
	return Chishang.host_for_year(int(Chishang.calendar(t).year))

static func _parade_flowers(snapshot: Dictionary, t: float) -> String:
	var cal: Dictionary = Parade.calendar(t)
	var theme: String = str(cal["theme"])
	var view: Variant = snapshot.get(Parade.VIEW_KEY)
	if view is Dictionary and Parade.NEEDS.has(str((view as Dictionary).get("batch_theme", ""))):
		theme = str(view["batch_theme"])
	var names: Array[String] = []
	for flower: String in Parade.NEEDS[theme]:
		names.append(str(Nursery.NAMES.get(flower, flower)))
	return "、".join(names)

static func _note(id: String, snapshot: Dictionary, t: float) -> String:
	if id == Chishang.KEY:
		var farmer := _chishang_host(t)
		return "野餐後從頭城月台搭%s到池上。先打穀、再煮飯，白飯免費，也能加地瓜或蛋。%s 看開蓋秀，空手也歡迎。煮過飯又看完秀，可領一個%s。今年由%s帶路，%s。" % [
			Transit.CHISHANG_MODE, _hm(Chishang.SHOW_MINUTE), Chishang.REWARD_NAME, farmer.name, Chishang.APPROACHES[farmer.approach]]
	if id == Day.KEY:
		var lead := Day.protagonist_for_year(_year(t))
		return "野餐後，在麻豆柚園站牌搭%s到五條港。%s今年%s。祝福紙桌和免費茶席擇一，不用自備。%s–%s 有小演出，空手也能看。%s %s–%s 可補選紙或茶，沒有演出。" % [
			Transit.FUCHENG_MODE, lead.name, lead.aspiration, _hm(Day.SCENE_MINUTE), _hm(Day.SCENE_END), _label(Day.CATCHUP_DAY), _hm(Day.CATCHUP_OPEN), _hm(Day.CATCHUP_CLOSE)]
	if id == Sanyi.KEY:
		var master := Sanyi.teacher_for_year(_year(t))
		return "完成第一章後，從%s搭%s到三義。%s今年教%s：到%s看紋路選刀路，再到%s，免費原木色就能蓋，邊料或木板可換顏色。傍晚 %s 起掛上%s。第一次掛上可領「%s」，%s可補做。" % [
			SANYI_STOP, Transit.SANYI_MODE, master.name, Sanyi.PATTERN_NAMES[master.pattern], Sanyi.SITE_LABELS.bench,
			Sanyi.SITE_LABELS.stamp_table, _hm(Sanyi.GALLERY_MINUTE), Sanyi.SITE_LABELS.gallery, Sanyi.REWARD_NAME, _label(Sanyi.CATCHUP_DAY)]
	if id == LateStalls.KEY:
		return "渡口野餐後，冬天傍晚可以來望安渡口聊天、逛舊物攤。想動手就到修物攤，材料由攤主準備，修好可蓋一枚年度印章。第一晚修到一半，第二晚可以接著做。"
	if id == Lukang.KEY:
		return "從田尾搭接駁到鹿港。現場備蛋，可選不計時慢慢玩，也能只喝杯麵茶。散場後可搭車回田尾。"
	if id == Magong.KEY:
		return "從望安渡口搭船到馬公。三處燈架可用現場材料，晚點到也能直接去海堤看花火。"
	if id==SeedFair.KEY:return "雨停後開市。空手來也能幫小栗送回三張苗牌。"
	if id==Tide.KEY:
		return "釣到目標魚就留下魚拓，首次可領一盞魚燈。空手也能來觀燈。"
	if id==Donggang.KEY:
		var year:=_year(t)
		if not Donggang.is_festival_year(year):return "船匠夜在第 %d 年再開。平日也可從美濃到港邊工坊聽造船故事。"%[year+3-posmod(year-1,3)]
		return "從美濃搭平原接駁到東港。幫模型船上色、掛旗，傍晚到碼頭看亮燈。"
	if id==DriftPost.KEY:return "在望安渡口寄信。遇上陣雨改到棚邊，隔天早上八點可以回來收信。"
	if id==Xinpu.KEY:return "從南寮搭公車到新埔。沿曬場挑果、看風曬柿，傍晚一起試吃。"
	if id==Yuanli.KEY:return "從南寮搭海線公車到苑裡。朋友可分工備料與編織，傍晚一起到巷口看掛席。"
	if id==Haikou.KEY:return "搭東港的海線公車來車城海口。當屆曲調是《%s》，可以分工架設，也能到海堤聽風。" % Haikou.theme_name(_year(t))
	if id == WinterTea.KEY:return "開通貓空後，搭山城公車到坪林。看茶乾、聞香、看茶湯，再試水溫與浸泡時間。17:00 可以直接到茶席坐坐。"
	if id == Tiles.KEY:return "先開通北門，從東石漁港搭嘉義平原公車。選釉色和排列把陶片送進窯，傍晚五點就能一起看成品。"
	if id == Birds.KEY:return "開通北門後，從鹽田站牌轉乘沿海公車。晴天沿棧道找三個觀察臺，雨天去觀察棚。傍晚五點可空手到木棧台看鳥群。"
	if id == Radish.KEY:return "從北門搭車到美濃農庄。拔蘿蔔、分大小，送到湯灶或曬棚。傍晚在庄裡共吃一碗熱湯。"
	if id == Kite.KEY:return "從鶯歌轉乘到南寮漁港。挑魚、鳥或飛船，等風向袋顯示順風再放線。下雨改到棚裡彩繪。晴朗的活動日，傍晚五點有風箏接力。"
	if id == PingxiWish.KEY:
		return "從瑞芳搭支線到十分。到紙燈舖免費挑花、河紋或星光，再到河岸廣場放燈。19:00 可直接看燈隊升空，第一次放燈還能帶十分紙燈回家。"
	if id == Fair.KEY:
		return "到香菇寮、水果攤和花攤各挑一樣免費樣品，再到南巷展桌交籃。每種搭配都有不同的評語，也能留下一張回憶卡。"
	if id == Lighthouse.KEY:
		return "到望安南岸巡三盞舊燈。朋友可分頭巡查，燈齊後回棧橋看漁船返航。也可以直接來看船。"
	if id == Stars.KEY:
		return "去望安南岸看星星，或照線索找出三個星位。晴天可與朋友分頭找，下雨和補辦改到觀星棚畫紙星圖。"
	if id == Canal.KEY:
		return "完成水圳回憶並立起紀念牌後，到蘭陽試作田沿圳依序開三道閘。朋友可分站接力，19:00 到橋邊看稻田燈影。"
	if id == Tasting.KEY:
		return "從北門站牌沿路標到試吃桌，挑米餅或米糰做一份。可帶自己收的鹽，也能免費領材料。包好交給阿曬，帶一包試吃點心回家。"
	match id:
		"huazhai":
			return "野餐後可在春 9 日裝燈罩，正場解燈謎、看米龜點燈，領花宅小燈。"
		"dragon_boat":
			return "渡口野餐後可去宜蘭逛粽攤、挑香包，也能划船或搭觀景船。"
		"moon_supper":
			return "渡口野餐完成、共餐桌就位後，到文旦攤挑果、烤月餅，選一位居民同桌賞月。赴宴可以收藏文旦果盤。烤月餅約 %d 遊戲分鐘。" % Moon.BAKE_MINUTES
		"winter_solstice":
			return "野餐後到共餐桌搓紅白湯圓各 %d 顆，煮 %d 分鐘，再送 %d 碗給居民。第一次送完可收藏花紋湯碗。" % [Winter.PER_COLOR, Winter.BOIL_MINUTES, Winter.BOWLS]
		HarvestShow.KEY:
			return "渡口野餐後，把背包裡的作物和加工品帶到渡口東側的展示台。擺出 2–6 件不重複的物品，涵蓋越多類別，茂叔讚語越豐盛。物品不消耗，僅供展示。秋 5 日當天或秋 6 日補展各有一次機會。"
		Chime.KEY:
			return "渡口野餐後，到棧橋旁跟居民交換風鈴。傍晚六點可以聽風鈴、留下合照。空手也能來逛。"
		NewYear.KEY:
			return "渡口野餐後由瑞芳轉往大稻埕。選委託，找齊年貨再包籃送禮。攤位有免費備品，也能帶自己的收成來。"
		Oyster.KEY:
			return "到東石漁港的工作棚，照圖樣把四種材料串成蚵繩。材料免費，不用同時在線，接著別人串的繼續就行。串好後串過的人可領「%s」，下雨棚裡照常。觀景船可看漁船返航（雨天不出航）。" % Oyster.KEEPSAKE_NAME
		"flower_parade":
			return "完成田尾合作花圃後，可在告示板領基本花材。用%s各一朵布置，傍晚陪花車散步。" % _parade_flowers(snapshot, t)
		"salt_mirror":
			return "跟阿曬親手收過鹽後，可以沿堤調三座鏡池的水位。雨天可改看工寮模型。"
		"mine_lantern":
			return "送完第一車礦料後，到舊軌掛燈、調道岔。礦燈一路亮到月台，最後可以帶一盞回家。"
		"tea_exhibit":
			return "完成陶罐和纖維包裝比較後，在鶯歌燒杯、帶去貓空配茶。聽聽來客喜歡怎樣的茶器搭配。"
		"jibei":
			return "渡口碼頭完成第二階修復後可前往吉貝。退潮晴天到三處石滬現場記錄；高潮或下雨改在岸邊模型，三處記錄完到集合處一起觀看，可領小石滬景盤。"
	return ""

const EVENT_TITLES := {
	Chime.KEY: "望安風鈴交換日",
	HarvestShow.KEY: "望安秋收展",
	NewYear.KEY: "大稻埕年貨夜市",
	"huazhai": "元宵・花宅燈路", "dragon_boat": "宜蘭端午・划槳聽鼓", "moon_supper": "中秋・柚香月宴",
	"winter_solstice": "冬至・紅白圓仔日", "flower_parade": "田尾花車散步日", "salt_mirror": "北門・鹽田鏡夜",
	"mine_lantern": "金瓜石・山城礦燈夜", "tea_exhibit": "茶器旅行展", "jibei": "吉貝退潮巡滬日",
	Oyster.KEY: "東石・蚵棚日",
	Tasting.KEY: "北門鹹甜交換桌",
	Lighthouse.KEY: "望安燈塔守夜",
	Stars.KEY: Stars.TITLE,
	Canal.KEY: Canal.TITLE, Birds.KEY:Birds.TITLE, Tiles.KEY:Tiles.TITLE, WinterTea.KEY:WinterTea.TITLE,
	Fair.KEY: "新社花市・風土籃",
	PingxiWish.KEY:"平溪・山城寄願夜",
	Radish.KEY:"美濃・冬田白玉日",
	Xinpu.KEY:Xinpu.TITLE,
	Yuanli.KEY:Yuanli.TITLE,
	Haikou.KEY:Haikou.TITLE,
	Magong.KEY: Magong.TITLE,
	Lukang.KEY: Lukang.TITLE,
	DriftPost.KEY:DriftPost.TITLE,
	Donggang.KEY:Donggang.TITLE,
	Kite.KEY:"南寮・海風風箏日",
	Tide.KEY:Tide.TITLE,
	SeedFair.KEY:SeedFair.TITLE,
	LateStalls.KEY:LateStalls.TITLE,
	Chishang.KEY:Chishang.TITLE,
	Sanyi.KEY:Sanyi.TITLE,
	Day.KEY:Day.TITLE,
}
const EVENT_PLACES := {
	Chime.KEY: "望安渡口・棧橋交換桌",
	HarvestShow.KEY: "望安渡口東側・秋收展示台",
	NewYear.KEY: "臺北・大稻埕迪化街",
	"huazhai": "望安渡口・家園公告板與花宅燈點", "dragon_boat": "宜蘭河岸端午公告牌",
	"moon_supper": "望安渡口共餐桌・麻豆文旦攤", "winter_solstice": "望安渡口共餐桌暖灶",
	"flower_parade": "田尾・花車散步日公告板", "salt_mirror": "北門鹽田・阿曬工寮與鏡池水閘",
	"mine_lantern": "金瓜石・山城礦燈夜公告板", "tea_exhibit": "貓空茶器展席・鶯歌展杯試窯",
	"jibei": "吉貝・巡滬集合處",
	Oyster.KEY: "嘉義東石漁港・工作棚與觀景船",
	Tasting.KEY: "臺南北門・鹽田站牌與工寮",
	Lighthouse.KEY: "望安・南岸棧橋",
	Stars.KEY: "望安・南岸觀景台與觀星棚",
	Canal.KEY: "宜蘭・蘭陽試作田西岸", Birds.KEY:"臺南・七股濕地木棧道", Tiles.KEY:Pottery.NAME, WinterTea.KEY:TeaStreet.NAME,
	Fair.KEY: "臺中新社・南巷風土籃展桌",
	PingxiWish.KEY:"新北平溪十分・河岸廣場",
	Radish.KEY:"高雄美濃農庄・白玉田",
	Xinpu.KEY:"新竹新埔・客庄曬場",
	Yuanli.KEY:"苗栗苑裡・編席庄",
	Haikou.KEY:"屏東車城海口港・海堤",
	Magong.KEY: Magong.REGION_NAME + "・海堤",
	Lukang.KEY: Lukang.REGION_NAME + "・合院廣場",
	DriftPost.KEY:"望安・風鈴渡口郵局",
	Donggang.KEY:"屏東東港・港邊木船工坊",
	Kite.KEY:"新竹南寮漁港・風箏草地",
	Tide.KEY:"新竹南寮漁港・借竿桌與棧橋",
	SeedFair.KEY:"望安風鈴渡口・換苗棚",
	LateStalls.KEY:"望安渡口・晚班小攤",
	Chishang.KEY:Transit.CHISHANG_NAME + "・田邊共餐長桌",
	Sanyi.KEY:Transit.SANYI_NAME + "・" + Sanyi.SITE_LABELS.bench + "與" + Sanyi.SITE_LABELS.gallery,
	Day.KEY: "臺南府城・五條港" + Day.SITE_LABELS.paper + "與" + Day.SITE_LABELS.stage,
}
const EVENT_REGIONS := {
	Chime.KEY: HOME,
	HarvestShow.KEY: HOME,
	NewYear.KEY: Dadaocheng.REGION,
	"huazhai": HOME, "dragon_boat": Dragon.REGION, "moon_supper": HOME, "winter_solstice": HOME,
	"flower_parade": Nursery.REGION, "salt_mirror": SaltPan.REGION, "mine_lantern": Route.REGION,
	"tea_exhibit": TeaVenue.REGIONS.start,
	"jibei": Shore.REGION,
	Oyster.KEY: Harbor.REGION,
	Tasting.KEY: SaltPan.REGION,
	Lighthouse.KEY: HOME,
	Stars.KEY: HOME,
	Canal.KEY: Dragon.REGION, Birds.KEY:Wetland.REGION, Tiles.KEY:Pottery.REGION, WinterTea.KEY:TeaStreet.REGION,
	Fair.KEY: Market.REGION,
	PingxiWish.KEY:"pingxi",
	Radish.KEY:"meinong",
	Xinpu.KEY:Xinpu.REGION,
	Yuanli.KEY:Yuanli.REGION,
	Haikou.KEY:Haikou.REGION,
	Magong.KEY: Magong.REGION,
	Lukang.KEY: Lukang.REGION,
	DriftPost.KEY:HOME,
	Donggang.KEY:Donggang.REGION,
	Kite.KEY:"nanliao",
	Tide.KEY:Tide.REGION,
	SeedFair.KEY:HOME,
	LateStalls.KEY:HOME,
	Chishang.KEY:Transit.CHISHANG_REGION,
	Sanyi.KEY:Sanyi.REGION,
	Day.KEY:Day.REGION,
}

static func _entry(id: String, snapshot: Dictionary, t: float) -> Dictionary:
	if id == Repair.KEY:
		var cal := Repair.calendar(t)
		var announced := bool(cal.announced) and int(cal.open_doy) >= 0
		var day := _day_of(int(cal.open_doy)) if announced else 0
		var unlocked := _unlocked(id, snapshot)
		var window := "%s %s" % [str(cal.open_label), _letter_time(id)] if announced else "盛夏風停後的第一個晴天"
		var note := "先完成渡口野餐，店家才會寄來通知。" if not unlocked else "看見藍旗就到渡口南巷。現場有備品，可以一起修，也能在棚下歇腳。"
		if unlocked:
			match str(cal.phase):
				"gust": note = "渡口正在吹強風，店家先收攤。等安全的晴天再到南巷。"
				"waiting": note = "開工後南巷會掛出藍旗。空手來就能幫忙。"
				"closing": note = "工具收好了。18:30 前還能到棚下坐坐。"
				"closed": note = "今年已收棚。幫過忙或在棚下坐過，就能從手帳重看居民的故事。"
		return {"id": id, "title": Repair.TITLE, "place": Repair.REGION_NAME, "region": Repair.REGION,
			"season": 1, "first": day, "last": day, "window": window,
			"phase": _calendar_phase(id, t) if unlocked else "locked", "note": note}
	var s: Dictionary = _schedule(id)
	var scheduled: bool = not s.is_empty()
	var unlocked: bool = _unlocked(id, snapshot)
	var phase: String
	if not unlocked:
		phase = "locked"
	elif scheduled:
		phase = _calendar_phase(id, t)
	else:
		phase = "available"
	var entry := {
		"id": id,
		"title": EVENT_TITLES[id],
		"place": EVENT_PLACES[id],
		"region": TeaVenue.REGIONS.kiln if id == "tea_exhibit" and snapshot.get("region_id") == TeaVenue.REGIONS.kiln else EVENT_REGIONS[id],
		"season": _season_of(int(s["first"])) if scheduled else -1,
		"first": _day_of(int(s["first"])) if scheduled else 0,
		"last": _day_of(int(s["last"])) if scheduled else 0,
		"window": _window(id),
		"phase": phase,
		"note": _note(id, snapshot, t),
	}
	if unlocked and id == SeedFair.KEY:
		var program := SeedFair.program(_year(t))
		entry["annual"] = {"title": program.title, "bring": program.wanted.duplicate(),
			"reward": program.seed, "quantity": SeedFair.SEED_COUNT}
	elif unlocked and id == Tide.KEY:
		var tide := Tide.target(_year(t))
		entry["annual"] = {"title": "%s・%s" % [tide.tide, tide.zone], "fish": tide.fish}
	elif unlocked and id == Day.KEY:
		var lead := Day.protagonist_for_year(_year(t))
		entry["annual"] = {"title": "%s・%s" % [lead.name, lead.aspiration], "protagonist": lead.name, "wish": lead.aspiration, "reward": Day.REWARD}
		var recap := Day.follow_up(_year(t))
		if bool(recap["has"]):
			entry["annual"]["follow_up"] = str(recap["text"])
	elif unlocked and id == Sanyi.KEY:
		var master := Sanyi.teacher_for_year(_year(t))
		entry["annual"] = {"title": "%s・%s" % [master.name, Sanyi.PATTERN_NAMES[master.pattern]], "teacher": master.name,
			"pattern": Sanyi.PATTERN_NAMES[master.pattern], "reward": Sanyi.REWARD}
	return entry
