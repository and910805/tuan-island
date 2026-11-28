extends RefCounted
## 第十九章「茶旅展」的權威規則模組（原創內容）。
## 純函式：不做 IO、不用隨機、不讀系統時鐘；now 為遊戲分鐘（1 天 = 1440）。
## 不直接動背包：fire / tea 成功時回傳 consume（{"clay":1} / {"tea_light":1} / {"tea_deep":1}），
##   由 World 在同一筆交易中先確認背包足量、再扣除，扣不到就整筆不寫入。
## 解鎖、站位與章節進度由 World 負責。唯一獎勵是 claim 成功時回傳 reward=true 與 keepsake。
##
## 玩法（所有加入者共用同一個展場；每個人有自己的兩格窯位與私人旅行茶箱）：
##   join                       ：加入茶旅展（斷線重連後原本的窯位與茶箱都還在）。
##   fire  jade|amber           ：在自己的青瓷／琥珀窯位燒一只杯（消耗一份陶土），兩色可同時燒。
##                                 燒 FIRE_MINUTES（5）個完整遊戲分鐘（開窯取 ceil，經過取 floor）。
##   pack  jade|amber           ：燒好後把杯裝進自己的私人旅行茶箱。
##   deliver                    ：把自己茶箱裡所有杯子卸到展場共用杯架。
##   tea   light|deep           ：從背包拿一份真正烘好的茶放到展場共用茶罐。
##   serve guest:tea:cup        ：奉茶。正確搭配為 chacha:light:jade、xinghe:deep:amber。
##                                 搭配不對只給溫和提示（ok=false、hint=true），不消耗任何東西。
##                                 成功時扣一份共用茶與一只共用杯，記下來客與展覽手記。
##   claim                      ：兩位來客都奉過茶後，本批次貢獻者（deliver / tea / serve）
##                                 每個身分一生可領一次「雙色茶杯」。
##   restart                    ：兩位來客都奉過茶後由任何加入者重開下一場；
##                                 私人茶箱、未完成的窯、剩餘杯與茶、手記、未領的獎勵都保留。
## 只燒杯卻沒有送貨的人不會卡住流程：奉茶只看共用杯架與茶罐。
##
## 紀錄（由世界儲存，含身分，只在伺服器）：fresh() 為空字典；非空時恰有 RECORD_KEYS 八鍵：
##   crews {身分: {firing:{jade,amber}（開窯分鐘或 -1）, cargo:{jade,amber}}}、
##   cups {jade,amber}、tea {light,deep}、served [來客]、notes [來客]、
##   batch [本批貢獻者]、earned [身分]、claimed [身分]。
##   JSON 重載會把整數變浮點，讀取一律以整數值判斷。
## 失敗時紀錄原封不動；apply 結果與 view 不含任何玩家身分字串（來客 ID 為固定劇情角色）。

const KEY := "tea_travel_exhibit"
const ACTION := "tea_travel_exhibit"
const VIEW_KEY := "own_tea_travel_exhibit"
const KEEPSAKE := "two_tone_tea_cup"
const KEEPSAKE_NAME := "雙色茶杯"
const ACTIONS := ["join", "fire", "pack", "deliver", "tea", "serve", "claim", "restart"]

const COLORS := ["jade", "amber"]
const TEAS := ["light", "deep"]
const GUESTS := {"chacha": {"tea": "light", "cup": "jade"}, "xinghe": {"tea": "deep", "cup": "amber"}}
const GUEST_ORDER := ["chacha", "xinghe"]
const COLOR_NAMES := {"jade": "青瓷杯", "amber": "琥珀杯"}
const TEA_NAMES := {"light": "清香烘茶", "deep": "熟香烘茶"}
const GUEST_NAMES := {"chacha": "茶茶", "xinghe": "星禾"}
const GUEST_HINTS := {
	"chacha": "茶茶捧著杯子笑了笑：「我喜歡淡一點的香氣，配上像山嵐一樣的顏色。」",
	"xinghe": "星禾想了想：「旅途的茶要濃一些，杯子最好像夕陽。」",
}
const FIRE_MINUTES := 5

const MAX_WHOLE := 1.0e12
const MAX_STOCK := 99
const MAX_ACTOR_LEN := 128
const MAX_PLAYERS := 4096
const MAX_LIFETIME := 65536
const RECORD_KEYS := ["crews", "cups", "tea", "served", "notes", "batch", "earned", "claimed"]
const CREW_KEYS := ["firing", "cargo"]
const VIEW_KEYS := ["joined", "firing", "delivered", "cargo", "tea", "served", "notes", "earned", "claimed"]

static func fresh() -> Dictionary:
	return {}

# ---------- 驗證 ----------

static func _whole(v: Variant) -> bool:
	if v is int:
		return absf(float(v)) <= MAX_WHOLE
	if v is float:
		var f: float = v
		return is_finite(f) and f == floorf(f) and absf(f) <= MAX_WHOLE
	return false

static func _actor_ok(v: Variant) -> bool:
	if not (v is String):
		return false
	var s: String = v
	if s == "" or s.length() > MAX_ACTOR_LEN or s != s.strip_edges():
		return false
	for i in s.length():
		var c: int = s.unicode_at(i)
		if c < 32 or c == 127:
			return false
	return true

## 回傳 {身分: true}；格式不對回傳 null。
static func _id_set(v: Variant, cap: int) -> Variant:
	if not (v is Array):
		return null
	var arr: Array = v
	if arr.size() > cap:
		return null
	var seen: Dictionary = {}
	for e in arr:
		if not _actor_ok(e) or seen.has(e):
			return null
		seen[e] = true
	return seen

static func _guest_list_ok(v: Variant) -> bool:
	if not (v is Array):
		return false
	var seen: Dictionary = {}
	for e in v:
		if not (e is String) or not GUESTS.has(e) or seen.has(e):
			return false
		seen[e] = true
	return true

## 恰好含 keys 的整數計數字典，每格在 lo..hi。
static func _counts_ok(v: Variant, keys: Array, lo: float, hi: float) -> bool:
	if not (v is Dictionary):
		return false
	var d: Dictionary = v
	if d.size() != keys.size():
		return false
	for k in keys:
		if not d.has(k) or not _whole(d[k]):
			return false
		var n: float = float(d[k])
		if n < lo or n > hi:
			return false
	return true

static func _crew_ok(v: Variant) -> bool:
	if not (v is Dictionary):
		return false
	var c: Dictionary = v
	if c.size() != CREW_KEYS.size():
		return false
	for k in CREW_KEYS:
		if not c.has(k):
			return false
	return _counts_ok(c["firing"], COLORS, -1.0, MAX_WHOLE - float(FIRE_MINUTES)) \
		and _counts_ok(c["cargo"], COLORS, 0.0, float(MAX_STOCK))

static func valid(raw: Variant) -> bool:
	if not (raw is Dictionary):
		return false
	var d: Dictionary = raw
	if d.is_empty():
		return true
	if d.size() != RECORD_KEYS.size():
		return false
	for k in RECORD_KEYS:
		if not d.has(k):
			return false
	if not (d["crews"] is Dictionary):
		return false
	var crews: Dictionary = d["crews"]
	if crews.size() > MAX_PLAYERS:
		return false
	for id in crews:
		if not _actor_ok(id) or not _crew_ok(crews[id]):
			return false
	if not _counts_ok(d["cups"], COLORS, 0.0, float(MAX_STOCK)):
		return false
	if not _counts_ok(d["tea"], TEAS, 0.0, float(MAX_STOCK)):
		return false
	if not _guest_list_ok(d["served"]) or not _guest_list_ok(d["notes"]):
		return false
	for g in d["served"]:
		if not (d["notes"] as Array).has(g):
			return false
	var batch: Variant = _id_set(d["batch"], MAX_PLAYERS)
	var earned: Variant = _id_set(d["earned"], MAX_LIFETIME)
	var claimed: Variant = _id_set(d["claimed"], MAX_LIFETIME)
	if typeof(batch) != TYPE_DICTIONARY or typeof(earned) != TYPE_DICTIONARY or typeof(claimed) != TYPE_DICTIONARY:
		return false
	for id in batch:
		if not crews.has(id):
			return false
	for id in earned:
		if (claimed as Dictionary).has(id):
			return false
	return true

# ---------- 內部 ----------

static func _fail(msg: String, extra: Dictionary = {}) -> Dictionary:
	var out: Dictionary = {"ok": false, "message": msg, "reward": false}
	out.merge(extra, true)
	return out

static func _ok(msg: String, extra: Dictionary = {}) -> Dictionary:
	var out: Dictionary = {"ok": true, "message": msg, "reward": false}
	out.merge(extra, true)
	return out

static func _commit(record: Dictionary, work: Dictionary) -> void:
	record.clear()
	record.merge(work, true)

static func _blank_record() -> Dictionary:
	return {"crews": {}, "cups": {"jade": 0, "amber": 0}, "tea": {"light": 0, "deep": 0},
		"served": [], "notes": [], "batch": [], "earned": [], "claimed": []}

static func _blank_crew() -> Dictionary:
	return {"firing": {"jade": -1, "amber": -1}, "cargo": {"jade": 0, "amber": 0}}

static func _safe_now(now: float) -> float:
	if not is_finite(now) or now < 0.0:
		return 0.0
	return minf(now, MAX_WHOLE - float(FIRE_MINUTES))

## 窯位剩餘分鐘：-1 閒置、0 可裝箱、>0 還在燒。
static func _left(start: Variant, now: float) -> int:
	var s: float = float(start)
	if s < 0.0:
		return -1
	return int(maxf(0.0, s + float(FIRE_MINUTES) - floorf(_safe_now(now))))

static func _both_served(work: Dictionary) -> bool:
	return (work["served"] as Array).size() == GUESTS.size()

static func _contribute(work: Dictionary, actor: String) -> void:
	if not (work["batch"] as Array).has(actor):
		(work["batch"] as Array).append(actor)

static func _bump(counts: Dictionary, key: String, by: int) -> bool:
	var n: int = int(counts[key]) + by
	if n < 0 or n > MAX_STOCK:
		return false
	counts[key] = n
	return true

static func _claim(record: Dictionary, actor: String, arg: String) -> Dictionary:
	if arg != "":
		return _fail("領取不需要參數。")
	if record.is_empty():
		return _fail("還沒有可領的%s。" % KEEPSAKE_NAME)
	if (record["claimed"] as Array).has(actor):
		return _fail("%s已經領過了。" % KEEPSAKE_NAME)
	if not (record["earned"] as Array).has(actor):
		return _fail("一起為兩位來客奉過茶後，參與者才能領%s。" % KEEPSAKE_NAME)
	var work: Dictionary = record.duplicate(true)
	(work["earned"] as Array).erase(actor)
	(work["claimed"] as Array).append(actor)
	if not valid(work):
		return _fail("茶旅展紀錄已滿，暫時無法領取。")
	_commit(record, work)
	return {"ok": true, "message": "領到%s！一半青瓷、一半琥珀，可以擺進家裡。" % KEEPSAKE_NAME, "reward": true, "keepsake": KEEPSAKE}

static func apply(record: Dictionary, actor: String, kind: String, now: float, arg: String = "") -> Dictionary:
	if not valid(record):
		return _fail("茶旅展紀錄損壞，暫時無法使用。")
	if not _actor_ok(actor):
		return _fail("身分不正確。")
	if not (kind in ACTIONS):
		return _fail("沒有這個動作。")
	if kind == "claim":
		return _claim(record, actor, arg)
	var work: Dictionary = _blank_record() if record.is_empty() else record.duplicate(true)
	var crews: Dictionary = work["crews"]
	var joined: bool = crews.has(actor)
	if kind != "join" and not joined:
		return _fail("先加入茶旅展。")
	var crew: Dictionary = crews.get(actor, {})
	var res: Dictionary = {}
	match kind:
		"join":
			if arg != "":
				return _fail("加入不需要參數。")
			if joined:
				return _ok("你回到茶旅展，窯位和旅行茶箱都還在。", {"rejoined": true})
			crews[actor] = _blank_crew()
			res = _ok("加入茶旅展。燒杯、裝箱、送到展場，再為兩位來客奉茶。", {"rejoined": false})
		"fire":
			if not (arg in COLORS):
				return _fail("請選擇要燒的杯色（jade 或 amber）。")
			var left: int = _left(crew["firing"][arg], now)
			if left > 0:
				return _fail("%s還在窯裡，再等 %d 分鐘。" % [COLOR_NAMES[arg], left])
			if left == 0:
				return _fail("%s已經燒好了，先裝進旅行茶箱。" % COLOR_NAMES[arg])
			crew["firing"][arg] = int(ceilf(_safe_now(now)))
			res = _ok("%s入窯，約 %d 分鐘後可以裝箱。" % [COLOR_NAMES[arg], FIRE_MINUTES], {"consume": {"clay": 1}})
		"pack":
			if not (arg in COLORS):
				return _fail("請選擇要裝箱的杯色（jade 或 amber）。")
			var left: int = _left(crew["firing"][arg], now)
			if left < 0:
				return _fail("%s窯位是空的。" % COLOR_NAMES[arg])
			if left > 0:
				return _fail("%s還在窯裡，再等 %d 分鐘。" % [COLOR_NAMES[arg], left])
			if not _bump(crew["cargo"], arg, 1):
				return _fail("旅行茶箱裡的%s已經裝滿了，先送去展場。" % COLOR_NAMES[arg])
			crew["firing"][arg] = -1
			res = _ok("把%s包好放進你的旅行茶箱。" % COLOR_NAMES[arg])
		"deliver":
			if arg != "":
				return _fail("送貨不需要參數。")
			var cargo: Dictionary = crew["cargo"]
			var total: int = 0
			for c in COLORS:
				total += int(cargo[c])
			if total <= 0:
				return _fail("你的旅行茶箱是空的。")
			for c in COLORS:
				if not _bump(work["cups"], c, int(cargo[c])):
					return _fail("展場杯架放不下了，先奉茶用掉一些。")
			for c in COLORS:
				cargo[c] = 0
			_contribute(work, actor)
			res = _ok("把 %d 只杯子擺上展場杯架。" % total, {"delivered": total})
		"tea":
			if not (arg in TEAS):
				return _fail("請選擇要放的茶（light 或 deep）。")
			if not _bump(work["tea"], arg, 1):
				return _fail("展場的%s已經放滿了。" % TEA_NAMES[arg])
			_contribute(work, actor)
			res = _ok("把一份%s放進展場茶罐。" % TEA_NAMES[arg], {"consume": {"tea_" + arg: 1}})
		"serve":
			var parts: PackedStringArray = arg.split(":")
			if parts.size() != 3 or not GUESTS.has(parts[0]) or not (parts[1] in TEAS) or not (parts[2] in COLORS):
				return _fail("請選擇來客、茶與杯（例如 chacha:light:jade）。")
			var guest: String = parts[0]
			var tea: String = parts[1]
			var cup: String = parts[2]
			if (work["served"] as Array).has(guest):
				return _fail("%s已經喝過茶了。" % GUEST_NAMES[guest])
			if int(work["tea"][tea]) <= 0:
				return _fail("展場茶罐裡沒有%s。" % TEA_NAMES[tea])
			if int(work["cups"][cup]) <= 0:
				return _fail("展場杯架上沒有%s。" % COLOR_NAMES[cup])
			if GUESTS[guest]["tea"] != tea or GUESTS[guest]["cup"] != cup:
				return _fail(GUEST_HINTS[guest], {"hint": true})
			_bump(work["tea"], tea, -1)
			_bump(work["cups"], cup, -1)
			(work["served"] as Array).append(guest)
			if not (work["notes"] as Array).has(guest):
				(work["notes"] as Array).append(guest)
			_contribute(work, actor)
			var msg: String = "%s用%s喝了%s，在展覽手記上留下一句話。" % [GUEST_NAMES[guest], COLOR_NAMES[cup], TEA_NAMES[tea]]
			var credited: int = 0
			var earned_now: bool = false
			if _both_served(work):
				var earned: Array = work["earned"]
				var claimed: Array = work["claimed"]
				for id in work["batch"]:
					if not earned.has(id) and not claimed.has(id):
						earned.append(id)
						credited += 1
						if id == actor:
							earned_now = true
				work["batch"] = []
				msg += " 兩位來客都喝到合適的茶了！"
				if earned_now:
					msg += " 可以領%s了。" % KEEPSAKE_NAME
			res = _ok(msg, {"credited": credited, "earned_now": earned_now})
		_:
			if arg != "":
				return _fail("重新開展不需要參數。")
			if not _both_served(work):
				return _fail("兩位來客都奉過茶後才能重新開展。")
			work["served"] = []
			res = _ok("收拾茶席，準備迎接下一場茶旅展。")
	if joined:
		crews[actor] = crew
	if not valid(work):
		return _fail("茶旅展已經擠滿了，請稍後再來。")
	_commit(record, work)
	return res

# ---------- 檢視（不含任何玩家身分字串） ----------

static func view(record: Dictionary, actor: String, now: float) -> Dictionary:
	var out: Dictionary = {"joined": false, "firing": {"jade": -1, "amber": -1}, "delivered": {"jade": 0, "amber": 0},
		"cargo": {"jade": 0, "amber": 0}, "tea": {"light": 0, "deep": 0}, "served": [], "notes": [],
		"earned": false, "claimed": false}
	if not valid(record) or record.is_empty():
		return out
	for c in COLORS:
		out["delivered"][c] = int(record["cups"][c])
	for t in TEAS:
		out["tea"][t] = int(record["tea"][t])
	for g in GUEST_ORDER:
		if (record["served"] as Array).has(g):
			(out["served"] as Array).append(g)
		if (record["notes"] as Array).has(g):
			(out["notes"] as Array).append(g)
	if not _actor_ok(actor):
		return out
	var claimed: bool = (record["claimed"] as Array).has(actor)
	out["claimed"] = claimed
	out["earned"] = claimed or (record["earned"] as Array).has(actor)
	var crews: Dictionary = record["crews"]
	if crews.has(actor):
		var crew: Dictionary = crews[actor]
		out["joined"] = true
		for c in COLORS:
			out["firing"][c] = _left(crew["firing"][c], now)
			out["cargo"][c] = int(crew["cargo"][c])
	return out
