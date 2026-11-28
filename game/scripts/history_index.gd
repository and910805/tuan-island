extends RefCounted
## 島民手冊「地方記憶」索引（規劃書第 40 章）：把既有的地方記憶頁依「年代」或「地點」列出。
##
## 純資料、無 IO、無寫入：只讀快照裡原頁本來就在用的欄位（history_memory.own_memory、
## history_memory.mine_fieldwork、lanyang_life.repaired、salt_pan.own.record、own_wangan_*）。
## 不改存檔結構、不碰伺服器。
##
## 誠實規則：
## - 年代欄位只填在「程式裡已有史料出處」的事件（金瓜石 MINE_BEATS、宜蘭 1813 BEATS[0]、
##   北門 1818 FACTS[0]）；年代與文字都取自原檔常數，不在這裡重寫。
## - 沒有年代的有出處頁（望安花宅、石滬）放「有資料來源・未標年代」，沿用原頁連結名稱。
## - 居民口述、原創情節與遊戲化任務放「原創／口述」，沿用原頁既有的標示字句，不標年代。
## - 未收錄的條目只給「地點＋怎麼找」的提示，不含事件文字、標題或年代（見 locked_row）。
## - 貓空／鶯歌的原創故事沿用茶陶合作的個人交貨與回收紀錄。
##
## 與 history_ui.gd 不互相 preload（history_ui 要掛索引按鈕）：需要它的常數時用執行期 load。

const Story=preload("res://scripts/history_story.gd")
const Wangan=preload("res://scripts/wangan_memory.gd")
const TeaMemory=preload("res://scripts/taiwan_memory_route_catalog.gd")
const TeaHistory=preload("res://scripts/tea_place_history.gd")

const HISTORY_UI_PATH:="res://scripts/history_ui.gd"
const SALT_UI_PATH:="res://scripts/salt_pan_ui.gd"

const VIEW_YEAR:="year"
const VIEW_PLACE:="place"

const GROUP_DATED:="dated"
const GROUP_NOYEAR:="noyear"
const GROUP_ORIGINAL:="original"
const GROUPS:=[GROUP_DATED,GROUP_NOYEAR,GROUP_ORIGINAL]
const GROUP_TITLES:={
	"dated":"有史料來源的年代",
	"noyear":"有資料來源・未標年代",
	"original":"原創／口述・遊戲化任務（不標年代）",
	"locked":"還沒收錄"
}
const YEAR_NOTE:="年代只標在有史料來源的事件；居民口述、原創情節與遊戲化的任務另行標示，不寫年代。"

## 固定地點順序沿用規劃書第 40 章。
const PLACE_ORDER:=["yilan","jinguashi","maokong","yingge","beimen","wangan","donggang","haikou"]
const PLACES:={
	"yilan":{"name":"宜蘭水圳","region":"lanyang"},
	"jinguashi":{"name":"金瓜石","region":"jinguashi"},
	"maokong":{"name":"貓空","region":"maokong"},
	"yingge":{"name":"鶯歌","region":"yingge"},
	"beimen":{"name":"臺南北門","region":"beimen"},
	"wangan":{"name":"望安","region":"home"},
	"donggang":{"name":"屏東東港","region":"donggang"},
	"haikou":{"name":"屏東車城海口港","region":"haikou"}
}

## 東港的現場導覽與手冊共用同一份回憶文字和史料連結。
## 兩段都以「本人曾造訪東港」（players[actor].travel_book.visited.donggang）解鎖，與目前所在地圖、慶典年份無關。
const DonggangMemory=preload("res://scripts/donggang_memory.gd")
const DONGGANG_HISTORY_UI_PATH:="res://scripts/donggang_history_ui.gd"
const DONGGANG_FACT_ID:="donggang_1973"
const DONGGANG_STORY_ID:="donggang_ahai"
const DONGGANG_IDS:=[DONGGANG_FACT_ID,DONGGANG_STORY_ID]
const HINT_DONGGANG:="到屏東東港的港邊走一趟，就能收錄這段記憶。"
const HAIKOU_STORY_PATH:="res://scripts/haikou_wind_story.gd"
const HAIKOU_STORY_ID:="haikou_wind_workshop"
const HAIKOU_GATE:="haikou_visited"
const HINT_HAIKOU:="從東港搭沿海公車到車城海口港，收錄港邊的故事。"
const LABEL_ORIGINAL_STORY:="原創虛構故事"
const TEA_MEMORY_UI_PATH:="res://scripts/tea_memory_ui.gd"
const TEA_HISTORY_GATE_PREFIX:="tea_visit_"
const TEA_MEMORY_IDS:={"maokong":"maokong_roast_wait","yingge":"yingge_first_mend"}
const TEA_MEMORY_HINTS:={
	"maokong":"和茶茶談包裝，再把至少一批烘焙茶寄到渡口，向小栗結清。",
	"yingge":"先聽陶師的修罐便箋，再安排空陶罐回程並在貓空領回。",
}

## 解鎖提示（沿用原頁已有的句子；不含事件文字或年代）。history_ui.gd／salt_pan_ui.gd 內可找到原句。
const HINT_PANNED:="到西岸淘砂處，親手完成一盤淘洗，就能收錄這段歷史。"
const HINT_HAULED:="從坑口裝上一車礦，沿軌道推到接駁站並卸下，就能收錄這段歷史。"
const HINT_CANAL:="先完成水圳修復，再和星禾一起整理這段地方記憶。"
const HINT_CANAL_PLAY:="沿水路記下三處觀察，再和星禾走進往日分水。"
const HINT_SALT:="先在保留手作池親手收過一次鹽。"
const HINT_WANGAN_HOUSE:="到風鈴渡口的碼頭旁，可以查看花宅觀察牌並收錄這一頁。"
const HINT_WANGAN_WEIR:="到風鈴渡口的石滬觀察牌或南岸觀潮點，就能開始記錄。"
const HINT_WANGAN_LOG:="修好風鈴渡口的碼頭後，就能在碼頭旁找到阿潮。"
## 原頁（history_ui.gd）既有的標示字句。
const LABEL_WANGAN_LOG:="阿潮與航記為遊戲原創"
const LABEL_WEIR:="遊戲示意圖"
const LABEL_NARRATOR:="星禾・遊戲旁白（原創角色）"
const NOTE_RULES:="三輪配水數字是遊戲規則，不是歷史配水紀錄。"

# ------------------------------------------------------------ catalog

static func _constants(path:String) -> Dictionary:
	if not ResourceLoader.exists(path):return {}
	var script:Variant=load(path)
	return script.get_script_constant_map() if script is Script else {}

## 固定順序的條目目錄。每次呼叫都回傳新資料（呼叫端改動不影響下次）。
static func entries() -> Array:
	var list:Array=[]
	var ui:=_constants(HISTORY_UI_PATH)
	var timeline:=str(ui.get("MINE_TIMELINE_URL",""))
	var beats:Dictionary=ui.get("MINE_BEATS",{}) if ui.get("MINE_BEATS") is Dictionary else {}
	# 宜蘭水圳：BEATS 定義在 history_ui.gd（L486），不在 history_story.gd。年份只在原檔第一段
	# 標題確實以 1813 開頭時才標（Opus 審查修正：原候選誤寫 Story.BEATS，會造成整檔無法載入）。
	var canal_beats:Variant=ui.get("BEATS",[])
	if canal_beats is Array and not canal_beats.is_empty() and canal_beats[0] is Array and canal_beats[0].size()>=2 \
			and str(canal_beats[0][0]).begins_with("1813") and Story.PERIOD.contains("1813"):
		list.append(_entry("yilan_1813","yilan",GROUP_DATED,1813,"",str(canal_beats[0][1]),Story.PERIOD,
			Story.SOURCE_NAME,Story.SOURCE_URL,"yilan_repaired",HINT_CANAL,"history","sources"))
	list.append(_entry("yilan_clues","yilan",GROUP_ORIGINAL,0,Story.TITLE+"・水路觀察",
		"星禾帶你沿著圳頭、岔口、田尾三處水路看一看。",LABEL_NARRATOR+"｜"+Story.DISCLAIMER,"","",
		"yilan_clue",HINT_CANAL,"history","journal"))
	list.append(_entry("yilan_replay","yilan",GROUP_ORIGINAL,0,Story.TITLE+"・再看分水場景",
		"自由重看三輪分水的場景。",Story.DISCLAIMER+" "+NOTE_RULES,"","",
		"yilan_done",HINT_CANAL_PLAY,"history","replay"))
	# 金瓜石：年代與文字原樣取自 history_ui.MINE_BEATS。
	var mine_gate:={"MineHistoryPanning":["mine_panned",HINT_PANNED],"MineHistoryHauling":["mine_hauled",HINT_HAULED]}
	for key:String in mine_gate:
		var chapter:Variant=beats.get(key,[])
		if not chapter is Array:continue
		for beat:Variant in chapter:
			if not beat is Array or beat.size()<2:continue
			list.append(_entry("mine_%s"%beat[0],"jinguashi",GROUP_DATED,int(str(beat[0])),"",str(beat[1]),
				"年表出處・黃金博物館","年表出處・黃金博物館",timeline,mine_gate[key][0],mine_gate[key][1],"history","jinguashi"))
	# 臺南北門：1818 取自 salt_pan_ui.FACTS[0] 與 SOURCES[0]。
	var salt:=_constants(SALT_UI_PATH)
	var facts:Variant=salt.get("FACTS",[])
	var salt_sources:Variant=salt.get("SOURCES",[])
	if facts is Array and not facts.is_empty() and salt_sources is Array and not salt_sources.is_empty():
		list.append(_entry("salt_1818","beimen",GROUP_DATED,1818,"",str(facts[0]),
			str(salt.get("ORIGINAL_NOTE","")),str(salt_sources[0][0]),str(salt_sources[0][1]),
			"salt_raked",HINT_SALT,"salt","journal"))
	# 望安：維持原頁現有標示，不新增年代或說法。
	list.append(_entry("wangan_house","wangan",GROUP_NOYEAR,0,"花宅的兩種石頭",
		"望安中社村舊稱花宅，老屋會使用珊瑚礁岩和玄武岩。","資料連結：文化部・望安花宅聚落（本頁未標年代）",
		"文化部・望安花宅聚落",Wangan.SOURCE_BOOK,"wangan_house",HINT_WANGAN_HOUSE,"history","wangan"))
	list.append(_entry("wangan_weir","wangan",GROUP_NOYEAR,0,"水淹與水渴",
		"用漲潮與退潮兩個水位，看石滬如何留住魚群。",LABEL_WEIR+"｜資料連結：萬興滬資料、水垵石滬漁業、文化部・澎湖石滬（本頁未標年代）",
		"萬興滬資料",Wangan.WEIR_SOURCE,"wangan_weir",HINT_WANGAN_WEIR,"history","wangan_weir"))
	list.append(_entry("wangan_log","wangan",GROUP_ORIGINAL,0,"潮水回來以前",
		"和阿潮把花宅與石滬的觀察寫成航記。",LABEL_WANGAN_LOG,"","",
		"wangan_log",HINT_WANGAN_LOG,"history","wangan_log"))
	# 東港：1973 年有出處的紀錄，與原創虛構的阿海回憶分開成兩條。
	list.append(_entry(DONGGANG_FACT_ID,"donggang",GROUP_DATED,DonggangMemory.YEAR,"",DonggangMemory.FACT,"文化部地方史料",
		DonggangMemory.SOURCES[0][0],DonggangMemory.SOURCES[0][1],"donggang_visited",HINT_DONGGANG,"donggang","fact"))
	list.append(_entry(DONGGANG_STORY_ID,"donggang",GROUP_ORIGINAL,0,DonggangMemory.TITLE,DonggangMemory.NARRATION,LABEL_ORIGINAL_STORY,
		"","","donggang_visited",HINT_DONGGANG,"donggang","story"))
	list.append(_entry(HAIKOU_STORY_ID,"haikou",GROUP_ORIGINAL,0,"海口工坊的準備日",
		"跟著阿岸試風、綁鈴，再一起到海堤坐一會。",LABEL_ORIGINAL_STORY,
		"","",HAIKOU_GATE,HINT_HAIKOU,"haikou","story"))
	for place:String in TEA_MEMORY_IDS:
		var id:String=TEA_MEMORY_IDS[place]
		var story:=TeaMemory.visit(id)
		list.append(_entry(id,place,GROUP_ORIGINAL,0,str(story.title).get_slice("・",1),str(story.steps[0].text),LABEL_ORIGINAL_STORY,
			"","",id,TEA_MEMORY_HINTS[place],"tea_memory",id))
	for id:String in TeaHistory.CARDS:
		var card:Dictionary=TeaHistory.CARDS[id]
		list.append(_entry(id,card.place,GROUP_DATED,card.year,card.title,card.text,"地方史料",
			card.sources[0][0],card.sources[0][1],TEA_HISTORY_GATE_PREFIX+str(card.place),"先搭車到%s走一趟。"%place_name(card.place),"tea_memory",id))
	for i in list.size():list[i]["order"]=i
	return list

static func entry_by_id(id:String) -> Dictionary:
	for entry:Dictionary in entries():
		if entry.id==id:return entry
	return {}

static func _entry(id:String,place:String,group:String,year:int,title:String,text:String,label:String,
		source_name:String,source_url:String,gate:String,hint:String,via:String,mode:String) -> Dictionary:
	# 有史料來源才可能有年代：沒有年代的群組一律 0。
	var dated:=group==GROUP_DATED and year>0
	return {"id":id,"place":place,"group":group,"year":year if dated else 0,"title":title,"text":text,"label":label,
		"source_name":source_name,"source_url":source_url,"gate":gate,"hint":hint,"via":via,"mode":mode,"order":0}

static func place_name(place:String) -> String:
	return str(PLACES.get(place,{}).get("name",""))

## 地圖所在區域對應的地點；沒有對應回 ""（索引不篩選）。
static func place_for_region(region:String) -> String:
	for place:String in PLACE_ORDER:
		if str(PLACES[place].region)==region:return place
	return ""

## 原頁開啟方式用到的 history_ui 模式名稱（測試拿來對照 history_ui.gd 實際支援的模式）。
static func history_modes() -> Array:
	var modes:Array=[]
	for entry:Dictionary in entries():
		if entry.via=="history" and entry.mode not in modes:modes.append(entry.mode)
	return modes

# ------------------------------------------------------------ unlock

static func _dict(value:Variant) -> Dictionary:
	return value if value is Dictionary else {}

static func _flag(value:Variant) -> bool:
	return value is bool and value

static func _count(value:Variant) -> float:
	if not (value is int or value is float):
		return 0.0
	var count:=float(value)
	return count if is_finite(count) and count>=0.0 and count==floorf(count) else 0.0

## 只讀快照原頁本來就在用的欄位；快照缺漏、型別不對一律視為未解鎖。
## actor：本機玩家 id（session.own_id）；只有「個人造訪」類的 gate 會用到，空字串＝未知＝不開。
static func gate_open(snapshot:Variant,gate:String,actor:String="") -> bool:
	var s:=_dict(snapshot)
	if gate in ["donggang_visited",HAIKOU_GATE] or gate.begins_with(TEA_HISTORY_GATE_PREFIX) or gate in TEA_MEMORY_IDS.values():
		if actor.is_empty():return false
		var book:=_dict(_dict(_dict(s.get("players")).get(actor)).get("travel_book"))
		var visited:=_dict(book.get("visited"))
		if gate=="donggang_visited":return _flag(visited.get("donggang"))
		if gate==HAIKOU_GATE:return _flag(visited.get("haikou"))
		if gate.begins_with(TEA_HISTORY_GATE_PREFIX):
			var place:=gate.trim_prefix(TEA_HISTORY_GATE_PREFIX)
			return TeaHistory.IDS.has(place) and _flag(visited.get(place))
		var record:=_dict(_dict(s.get("tea_ceramics")).get("own_record"))
		var region:String=TEA_MEMORY_IDS.find_key(gate)
		if not _flag(visited.get(region)):return false
		if region=="yingge":return _flag(record.get("potter_story")) and _flag(record.get("reused"))
		var trials:=_dict(record.get("trials"))
		return _flag(record.get("tea_discussed")) and (_flag(trials.get("jar")) or _flag(trials.get("fiber")))
	var memory:=_dict(s.get("history_memory"))
	var own:=_dict(memory.get("own_memory"))
	var fieldwork:=_dict(memory.get("mine_fieldwork"))
	match gate:
		"mine_panned":return _flag(fieldwork.get("panned"))
		"mine_hauled":return _flag(fieldwork.get("delivered"))
		"yilan_repaired":return _flag(_dict(s.get("lanyang_life")).get("repaired"))
		"yilan_clue":
			var seen:Variant=own.get("seen",[])
			return seen is Array and not seen.is_empty()
		"yilan_done":return _flag(own.get("completed"))
		"salt_raked":
			var record:=_dict(_dict(_dict(s.get("salt_pan")).get("own")).get("record"))
			return _count(record.get("raked"))>=1.0 or _flag(record.get("complete"))
		"wangan_house":return _flag(s.get("own_wangan_house"))
		"wangan_weir":return _count(s.get("own_wangan_weir"))==2.0
		"wangan_log":return _flag(s.get("own_wangan_log"))
	return false

static func unlocked(snapshot:Variant,entry:Dictionary,actor:String="") -> bool:
	return gate_open(snapshot,str(entry.get("gate","")),actor)

# ------------------------------------------------------------ views

## 未收錄的列：只有地點與找法，刻意沒有 title／text／year／label／source 欄位。
static func locked_row(entry:Dictionary) -> Dictionary:
	return {"locked":true,"place":entry.place,"place_name":place_name(str(entry.place)),"hint":entry.hint,"gate":entry.gate}

static func open_row(entry:Dictionary) -> Dictionary:
	var row:=entry.duplicate(true)
	row["locked"]=false
	row["place_name"]=place_name(str(entry.place))
	row["year_text"]="%d 年"%int(entry.year) if int(entry.year)>0 else ""
	row.erase("hint")
	return row

static func _by_year(a:Dictionary,b:Dictionary) -> bool:
	if a.year!=b.year:return a.year<b.year
	return a.order<b.order # sort_custom 不保證穩定，同年以目錄順序決勝。

static func _by_order(a:Dictionary,b:Dictionary) -> bool:
	return a.order<b.order

## 同地點、同提示只列一行（例如金瓜石五段年表共用兩種找法），不洩漏有幾筆。
static func _locked_rows(locked:Array) -> Array:
	var rows:Array=[]
	var seen:={}
	for entry:Dictionary in locked:
		var key="%s|%s"%[entry.place,entry.hint]
		if seen.has(key):continue
		seen[key]=true
		rows.append(locked_row(entry))
	return rows

## view_mode：VIEW_YEAR 依年代、VIEW_PLACE 依地點。place：只看某地點（""＝全部）。
## 回傳 {mode, place, sections:[{id,title,rows}], opened, total}。
## actor：本機玩家 id；省略時個人造訪類條目（東港）一律未收錄。
static func view(snapshot:Variant,view_mode:String=VIEW_YEAR,place:String="",actor:String="") -> Dictionary:
	var open_entries:Array=[]
	var locked_entries:Array=[]
	var total:=0
	for entry:Dictionary in entries():
		if place!="" and entry.place!=place:continue
		total+=1
		if unlocked(snapshot,entry,actor):open_entries.append(entry)
		else:locked_entries.append(entry)
	var sections:Array=[]
	if view_mode==VIEW_PLACE:
		for pid:String in PLACE_ORDER:
			if place!="" and pid!=place:continue
			var mine:Array=open_entries.filter(func(e):return e.place==pid)
			mine.sort_custom(func(a,b):
				var ga:int=GROUPS.find(a.group)
				var gb:int=GROUPS.find(b.group)
				if ga!=gb:return ga<gb
				return _by_year(a,b))
			var rows:Array=mine.map(open_row)
			rows.append_array(_locked_rows(locked_entries.filter(func(e):return e.place==pid)))
			sections.append({"id":pid,"title":place_name(pid),"rows":rows})
	else:
		for group:String in GROUPS:
			var members:Array=open_entries.filter(func(e):return e.group==group)
			if group==GROUP_DATED:members.sort_custom(_by_year)
			else:members.sort_custom(_by_order)
			if not members.is_empty():sections.append({"id":group,"title":GROUP_TITLES[group],"rows":members.map(open_row)})
		var pending:=_locked_rows(locked_entries)
		if not pending.is_empty():sections.append({"id":"locked","title":GROUP_TITLES.locked,"rows":pending})
	return {"mode":view_mode,"place":place,"sections":sections,"opened":open_entries.size(),"total":total}
