extends SceneTree
## 地方記憶索引（history_index.gd）邏輯測試：年代只出現在有史料來源的條目、年代排序穩定、
## 未收錄的列不洩漏事件文字或年代、依快照欄位解鎖、地點篩選、缺漏快照安全、不重複，
## 以及每個條目的原頁開啟模式真的存在於 history_ui.gd。
## 純資料，不開視窗、不寫檔。尚未執行（候選）。
const Index=preload("res://scripts/history_index.gd")
const HistoryUI=preload("res://scripts/history_ui.gd")
const DonggangUI=preload("res://scripts/donggang_shipwright_ui.gd")
const TeaHistory=preload("res://scripts/tea_place_history.gd")
const ACTOR:="me"

var checks:=0
var failures:=0

func expect(value:bool,label:String)->void:
	checks+=1
	if not value:
		failures+=1
		push_error(label)

func source_of(path:String)->String:
	return FileAccess.get_file_as_string(path) if FileAccess.file_exists(path) else ""

func ids_of(rows:Array)->Array:
	var out:=[]
	for row:Dictionary in rows:
		if not row.locked:out.append(row.id)
	return out

func open_ids(result:Dictionary)->Array:
	var out:=[]
	for section:Dictionary in result.sections:out.append_array(ids_of(section.rows))
	return out

## 一律以本機玩家 ACTOR 檢視（與 history_index_ui 傳入 session.own_id 相同）。
func viewf(snapshot:Variant,mode:String,place:String="")->Dictionary:
	return Index.view(snapshot,mode,place,ACTOR)

func visited_snapshot(who:String,visited:Variant,extra:={})->Dictionary:
	var snapshot:Dictionary=extra.duplicate(true)
	snapshot["players"]={who:{"travel_book":{"visited":visited}}}
	return snapshot

func gate_snapshot(gate:String)->Dictionary:
	match gate:
		"donggang_visited":return visited_snapshot(ACTOR,{"donggang":true})
		"haikou_visited":return visited_snapshot(ACTOR,{"haikou":true})
		"tea_visit_maokong":return visited_snapshot(ACTOR,{"maokong":true})
		"tea_visit_yingge":return visited_snapshot(ACTOR,{"yingge":true})
		"maokong_roast_wait":return visited_snapshot(ACTOR,{"maokong":true},{"tea_ceramics":{"own_record":{"tea_discussed":true,"trials":{"fiber":true}}}})
		"yingge_first_mend":return visited_snapshot(ACTOR,{"yingge":true},{"tea_ceramics":{"own_record":{"potter_story":true,"reused":true}}})
		"mine_panned":return {"history_memory":{"mine_fieldwork":{"panned":true,"delivered":false}}}
		"mine_hauled":return {"history_memory":{"mine_fieldwork":{"panned":false,"delivered":true}}}
		"yilan_repaired":return {"lanyang_life":{"repaired":true}}
		"yilan_clue":return {"history_memory":{"own_memory":{"seen":["33,22"],"round":0,"gates":[0,0],"completed":false}}}
		"yilan_done":return {"history_memory":{"own_memory":{"seen":[],"round":0,"gates":[0,0],"completed":true}}}
		"salt_raked":return {"salt_pan":{"own":{"record":{"raked":1}}}}
		"wangan_house":return {"own_wangan_house":true}
		"wangan_weir":return {"own_wangan_weir":2}
		"wangan_log":return {"own_wangan_log":true}
	return {}

func all_open_snapshot()->Dictionary:
	var snapshot:={}
	for entry:Dictionary in Index.entries():snapshot.merge(gate_snapshot(entry.gate),false)
	# merge 不遞迴：把會互相覆蓋的巢狀欄位手動合併。
	snapshot["history_memory"]={"mine_fieldwork":{"panned":true,"delivered":true},
		"own_memory":{"seen":["33,22"],"round":0,"gates":[0,0],"completed":true}}
	snapshot["players"]={ACTOR:{"travel_book":{"visited":{"donggang":true,"haikou":true,"maokong":true,"yingge":true}}}}
	snapshot["tea_ceramics"]={"own_record":{"tea_discussed":true,"trials":{"jar":true},"potter_story":true,"reused":true}}
	return snapshot

func _initialize()->void:
	var catalog:=Index.entries()
	expect(catalog.size()>=10,"catalog has the existing records (got %d)"%catalog.size())

	# ---- 沒有重複、欄位齊全、年代只在有史料來源的群組
	var seen_ids:={}
	var year_pattern:=RegEx.create_from_string("[0-9０-９]{3,4}\\s*年")
	for entry:Dictionary in catalog:
		expect(not seen_ids.has(entry.id),"unique id %s"%entry.id)
		seen_ids[entry.id]=true
		expect(entry.group in Index.GROUPS,"%s has a known group"%entry.id)
		expect(Index.PLACES.has(entry.place),"%s has a known place"%entry.id)
		expect(not str(entry.hint).is_empty() and not str(entry.gate).is_empty(),"%s has a gate and a locked hint"%entry.id)
		expect(not str(entry.label).is_empty(),"%s carries a provenance label"%entry.id)
		if entry.group==Index.GROUP_DATED:
			expect(int(entry.year)>0,"%s dated entry has a year"%entry.id)
			expect(str(entry.source_url).begins_with("https://") and not str(entry.source_name).is_empty(),"%s dated entry has a documentary source"%entry.id)
		else:
			expect(int(entry.year)==0,"%s undated group must not carry a year"%entry.id)
			expect(year_pattern.search(str(entry.title)+str(entry.text))==null,"%s undated entry text makes no year claim"%entry.id)
		if entry.group==Index.GROUP_ORIGINAL:
			expect(str(entry.source_url).is_empty(),"%s original entry cites no historical source"%entry.id)
	for place:String in Index.TEA_MEMORY_IDS:
		var entry:=Index.entry_by_id(Index.TEA_MEMORY_IDS[place])
		expect(entry.place==place and entry.group==Index.GROUP_ORIGINAL and entry.year==0,"The tea story is original and searchable")
		var gate_data:=gate_snapshot(entry.gate)
		expect(not Index.gate_open(gate_data,entry.gate,"other"),"The other player's visit does not open this tea story")
		gate_data.tea_ceramics.own_record={}
		expect(not Index.gate_open(gate_data,entry.gate,ACTOR),"Visiting alone does not open the tea story")
		var fact_id:String=TeaHistory.IDS[place]
		var fact:=Index.entry_by_id(fact_id)
		expect(fact.group==Index.GROUP_DATED and fact.year==TeaHistory.CARDS[fact_id].year and fact.source_url.begins_with("https://"),"A dated tea-town card cites its source")
		var first_visit:=viewf(gate_snapshot(fact.gate),Index.VIEW_PLACE,place)
		expect(open_ids(first_visit)==[fact_id],"A first visit opens the dated card and keeps the work story locked")
		expect(not Index.gate_open(gate_snapshot(fact.gate),fact.gate,"other"),"The new dated card uses the individual visit")

	# ---- 年份與文字取自既有史料常數，沒有漏掉或改動
	var dated:={}
	for entry:Dictionary in catalog:
		if entry.group==Index.GROUP_DATED:dated[entry.id]=entry
	for key:String in HistoryUI.MINE_BEATS:
		for beat:Array in HistoryUI.MINE_BEATS[key]:
			var entry:Dictionary=dated.get("mine_%s"%beat[0],{})
			expect(not entry.is_empty(),"mine beat %s is indexed"%beat[0])
			if not entry.is_empty():
				expect(int(entry.year)==int(beat[0]) and entry.text==beat[1],"mine beat %s keeps year and text"%beat[0])
				expect(entry.source_url==HistoryUI.MINE_TIMELINE_URL,"mine beat %s keeps its timeline source"%beat[0])
	expect(dated.has("yilan_1813") and dated.yilan_1813.text.contains("1813年"),"1813 entry text states 1813")
	expect(dated.has("salt_1818") and dated.salt_1818.text.contains("1818年"),"1818 entry text states 1818")
	expect(dated.size()==HistoryUI.MINE_BEATS.values().reduce(func(total,beats):return total+beats.size(),0)+5,"dated set includes the two tea-town records")

	# ---- 年代檢視：全部收錄後依年代排序、同年依目錄順序
	var everything:=all_open_snapshot()
	var by_year:=viewf(everything,Index.VIEW_YEAR)
	expect(by_year.opened==by_year.total and by_year.opened==catalog.size(),"every gate opens with a full snapshot")
	var years:Array=[]
	for row:Dictionary in by_year.sections[0].rows:years.append(int(row.year))
	expect(by_year.sections[0].id==Index.GROUP_DATED,"dated section comes first")
	expect(years==[1813,1818,1890,1894,1897,1901,1904,1933,1973,1980],"chronological order: %s"%str(years))
	var group_order:=[]
	for section:Dictionary in by_year.sections:group_order.append(section.id)
	expect(group_order==["dated","noyear","original"],"undated groups follow, never mixed into dated: %s"%str(group_order))
	# 同年份決勝：多次洗牌後結果一致（sort_custom 本身不保證穩定）。
	var tied:=[{"id":"c","year":1900,"order":2},{"id":"a","year":1900,"order":0},{"id":"b","year":1900,"order":1},{"id":"z","year":1850,"order":9}]
	for turn in 6:
		var shuffled:=tied.duplicate()
		for i in turn:shuffled.push_back(shuffled.pop_front())
		shuffled.sort_custom(func(a,b):return Index._by_year(a,b))
		var order:=[]
		for item:Dictionary in shuffled:order.append(item.id)
		expect(order==["z","a","b","c"],"tie-break is catalog order (turn %d: %s)"%[turn,str(order)])

	# ---- 只收錄一段時：只出現已收錄的年代，其餘不洩漏
	var panned:=viewf(gate_snapshot("mine_panned"),Index.VIEW_YEAR)
	expect(open_ids(panned)==["mine_1890","mine_1894"],"panning opens only its two beats: %s"%str(open_ids(panned)))
	var panned_json:=JSON.stringify(panned)
	for hidden:String in ["mine_1897","mine_1904","mine_1933","yilan_1813","salt_1818"]:
		expect(not panned_json.contains(hidden),"locked %s id not in the view"%hidden)
	for entry:Dictionary in catalog:
		if entry.id in ["mine_1897","mine_1904","mine_1933","yilan_1813","salt_1818","wangan_house"]:
			expect(not panned_json.contains(str(entry.text)),"locked %s text not in the view"%entry.id)
	for year in ["1813","1818","1897","1904","1933"]:expect(not panned_json.contains(year),"locked year %s not revealed"%year)

	# ---- 全部未收錄：只剩提示列
	var invalid_gates:={
		"history_memory":{"own_memory":{"completed":1},"mine_fieldwork":{"panned":"true","delivered":[]}},
		"lanyang_life":{"repaired":"true"},
		"salt_pan":{"own":{"record":{"raked":{},"complete":"true"}}},
		"own_wangan_house":1,
		"own_wangan_weir":2.5,
		"own_wangan_log":"true"
	}
	for empty in [{},null,[],"x",{"history_memory":"x","salt_pan":[],"lanyang_life":null,"own_wangan_weir":1,"own_wangan_log":"yes"},invalid_gates]:
		var none:=viewf(empty,Index.VIEW_YEAR)
		expect(none.opened==0 and none.total==catalog.size(),"malformed snapshot %s opens nothing" % str(empty))
		expect(none.sections.size()==1 and none.sections[0].id=="locked","malformed snapshot shows only the locked section")
		var hint_keys:={}
		for row:Dictionary in none.sections[0].rows:
			expect(row.locked,"locked row flagged")
			for field in ["title","text","year","year_text","label","source_url","source_name","id","mode"]:
				expect(not row.has(field),"locked row has no %s field"%field)
			expect(not str(row.hint).is_empty() and not str(row.place_name).is_empty(),"locked row names the place and how to find it")
			var key="%s|%s"%[row.place,row.hint]
			expect(not hint_keys.has(key),"locked hint listed once")
			hint_keys[key]=true
		expect(not RegEx.create_from_string("[0-9]{4}").search(JSON.stringify(none)),"no year digits anywhere in the empty view")
		expect(viewf(empty,Index.VIEW_PLACE).opened==0,"place view of malformed snapshot is empty and safe")

	# ---- 逐一解鎖：每個 gate 只開自己的條目
	var gates:={}
	for entry:Dictionary in catalog:
		gates[entry.gate]=true
	for gate:String in gates:
		var expected:Array=[]
		for entry:Dictionary in catalog:
			if entry.gate==gate:expected.append(entry.id)
		var tea_place:Variant=Index.TEA_MEMORY_IDS.find_key(gate)
		if tea_place!=null:expected.append(TeaHistory.IDS[tea_place])
		var got:=open_ids(viewf(gate_snapshot(gate),Index.VIEW_PLACE))
		got.sort()
		expected.sort()
		expect(got==expected,"gate %s opens exactly its entries: got %s want %s"%[gate,str(got),str(expected)])
	expect(not Index.gate_open({"own_wangan_weir":1},"wangan_weir"),"weir progress 1 is not recorded yet")
	expect(Index.gate_open({"salt_pan":{"own":{"record":{"raked":0,"complete":true}}}},"salt_raked"),"finished salt story opens the salt page")
	expect(not Index.gate_open({"salt_pan":{"own":{"record":{"raked":0}}}},"salt_raked"),"no salt raked yet stays locked")
	expect(not Index.gate_open({"history_memory":{"own_memory":{"seen":[]}}},"yilan_clue"),"no clue seen stays locked")
	expect(not Index.gate_open(everything,"made_up_gate"),"unknown gate never opens")

	# ---- 地點檢視與篩選
	var by_place:=viewf(everything,Index.VIEW_PLACE)
	var place_ids:=[]
	for section:Dictionary in by_place.sections:place_ids.append(section.id)
	expect(place_ids==Index.PLACE_ORDER,"place view keeps the fixed place order: %s"%str(place_ids))
	var yilan_rows:Array=by_place.sections[0].rows
	expect(ids_of(yilan_rows)==["yilan_1813","yilan_clues","yilan_replay"],"within a place: dated first, then original: %s"%str(ids_of(yilan_rows)))
	for pid:String in Index.PLACE_ORDER:
		var only:=viewf(everything,Index.VIEW_YEAR,pid)
		expect(only.opened>0,"%s has entries"%pid)
		for section:Dictionary in only.sections:
			for row:Dictionary in section.rows:expect(row.place==pid,"year view filtered to %s only shows %s"%[pid,pid])
		var placed:=viewf(everything,Index.VIEW_PLACE,pid)
		expect(placed.sections.size()==1 and placed.sections[0].id==pid,"place view filtered to %s has one section"%pid)
	var missing_place:=viewf(everything,Index.VIEW_YEAR,"nowhere")
	expect(missing_place.total==0 and missing_place.sections.is_empty(),"unknown place filter is empty, not an error")
	expect(Index.place_for_region("lanyang")=="yilan" and Index.place_for_region("jinguashi")=="jinguashi" and Index.place_for_region("beimen")=="beimen" and Index.place_for_region("home")=="wangan","map regions map to places")
	expect(Index.place_for_region("maokong")=="maokong" and Index.place_for_region("yingge")=="yingge" and Index.place_for_region("")=="","tea locations map to their own filters")
	var partial_place:=viewf(gate_snapshot("wangan_house"),Index.VIEW_PLACE,"jinguashi")
	expect(partial_place.opened==0 and partial_place.sections[0].rows.size()==2,"other place's unlocks do not leak; two locked hints for jinguashi")

	# ---- 兩種檢視看到同一批條目、不重複
	for snapshot:Variant in [everything,gate_snapshot("mine_panned"),{}]:
		var a:=open_ids(viewf(snapshot,Index.VIEW_YEAR))
		var b:=open_ids(viewf(snapshot,Index.VIEW_PLACE))
		var sorted_a:=a.duplicate()
		var sorted_b:=b.duplicate()
		sorted_a.sort()
		sorted_b.sort()
		expect(sorted_a==sorted_b,"both views list the same entries")
		var unique:={}
		for id in a:unique[id]=true
		expect(unique.size()==a.size(),"no entry listed twice in a view")

	# ---- 原頁開啟目標真的存在
	var history_source:=source_of("res://scripts/history_ui.gd")
	var salt_source:=source_of("res://scripts/salt_pan_ui.gd")
	expect(not history_source.is_empty() and not salt_source.is_empty(),"original page sources readable")
	var modes:=Index.history_modes()
	expect(modes.size()>=6,"history-ui open targets covered: %s"%str(modes))
	for mode:String in modes:
		var branch:=RegEx.create_from_string("mode\\s*(==|in)[^\\n]*\"%s\""%mode)
		expect(branch.search(history_source)!=null,"history_ui.gd has a page for mode %s"%mode)
	for entry:Dictionary in catalog:
		expect(entry.via in ["history","salt","donggang","haikou","tea_memory"],"%s opens through a known module"%entry.id)
		if entry.via=="salt":
			expect(salt_source.contains("static func open(") and salt_source.contains("\"journal\":"),"salt_pan_ui.gd opens its journal page")
	# 提示與標示句沿用原頁，原頁改字時這裡會提醒同步。
	for line in [Index.HINT_PANNED,Index.HINT_HAULED,Index.HINT_CANAL,Index.HINT_WANGAN_HOUSE,Index.HINT_WANGAN_WEIR,Index.HINT_WANGAN_LOG,Index.LABEL_WANGAN_LOG,Index.LABEL_WEIR,Index.LABEL_NARRATOR,Index.NOTE_RULES]:
		expect(history_source.contains(line),"history_ui.gd still contains the reused line: %s"%line)
	expect(salt_source.contains(Index.HINT_SALT),"salt_pan_ui.gd still contains the reused salt hint")

	# ---- 東港：以本機玩家（actor）的造訪紀錄解鎖，與所在地圖／慶典年份無關
	var dg_ids:=Index.DONGGANG_IDS
	expect(Index.PLACE_ORDER[-2]=="donggang" and Index.place_for_region("donggang")=="donggang","donggang maps from its region in the expected order")
	var haikou_gate:=gate_snapshot(Index.HAIKOU_GATE)
	expect(Index.place_for_region("haikou")=="haikou","Haikou maps to its own history index")
	expect(open_ids(viewf(haikou_gate,Index.VIEW_PLACE,"haikou"))==[Index.HAIKOU_STORY_ID],"A visit makes the seawall story replayable in the journal")
	expect(not Index.gate_open(haikou_gate,Index.HAIKOU_GATE,"other"),"The story unlock belongs to the visitor")
	expect(dg_ids==["donggang_1973","donggang_ahai"] and dg_ids.all(func(id):return not Index.entry_by_id(id).is_empty()),"both donggang entries exist")
	var dg_gate:Dictionary=gate_snapshot("donggang_visited")
	expect(open_ids(viewf(dg_gate,Index.VIEW_PLACE,"donggang"))==dg_ids,"visited donggang opens both pages in order")
	# 不在東港（region_id=home）也開；沒有慶典欄位、沒有年份也開。
	var off_region:=visited_snapshot(ACTOR,{"donggang":true},{"region_id":"home","donggang_shipwright_public":{},"own_donggang_shipwright":{"festival":false,"next_year":4}})
	expect(open_ids(viewf(off_region,Index.VIEW_PLACE,"donggang"))==dg_ids,"visited donggang opens from another region and outside a festival year")
	# 在東港地圖但本人沒造訪紀錄：不開（不從 region_id 推論）。
	expect(open_ids(viewf({"region_id":"donggang","players":{ACTOR:{"travel_book":{"visited":{}}}}},Index.VIEW_PLACE,"donggang")).is_empty(),"standing in donggang without a visited flag stays locked")
	expect(open_ids(viewf({"region_id":"donggang","players":{ACTOR:{}}},Index.VIEW_PLACE,"donggang")).is_empty(),"missing travel_book stays locked")
	# 別人造訪過、本人沒有：不開；本人 id 與別人互換也一樣。
	var others:={"players":{"other":{"travel_book":{"visited":{"donggang":true}}},ACTOR:{"travel_book":{"visited":{"jinguashi":true}}}}}
	expect(open_ids(viewf(others,Index.VIEW_PLACE,"donggang")).is_empty(),"another player's visit does not open it for me")
	expect(open_ids(Index.view(others,Index.VIEW_PLACE,"donggang","other"))==dg_ids,"the same snapshot opens it for the player who visited")
	expect(open_ids(Index.view(dg_gate,Index.VIEW_PLACE,"donggang")).is_empty(),"no actor given: personal gate stays locked")
	expect(open_ids(Index.view(dg_gate,Index.VIEW_PLACE,"donggang","ghost")).is_empty(),"unknown actor stays locked")
	expect(not Index.gate_open(dg_gate,"donggang_visited") and Index.gate_open(dg_gate,"donggang_visited",ACTOR),"gate_open takes the actor as an optional third argument")
	for bad in [1,"true",[],null,{"donggang":"true"},{"donggang":1},{"donggang":false}]:
		expect(not Index.gate_open(visited_snapshot(ACTOR,bad),"donggang_visited",ACTOR),"malformed visited %s stays locked"%str(bad))
	expect(not Index.gate_open({"players":[]},"donggang_visited",ACTOR) and not Index.gate_open({"players":{ACTOR:"x"}},"donggang_visited",ACTOR),"malformed players stay locked")
	# 未收錄：只剩一行提示，不洩漏 1973、阿海或內文。
	var dg_locked:=viewf({},Index.VIEW_PLACE,"donggang")
	var dg_locked_json:=JSON.stringify(dg_locked)
	expect(dg_locked.opened==0 and dg_locked.sections[0].rows.size()==1 and dg_locked.sections[0].rows[0].hint==Index.HINT_DONGGANG,"locked donggang is a single hint row")
	expect(not dg_locked_json.contains("1973") and not dg_locked_json.contains("阿海"),"locked donggang reveals neither year nor story")
	# 年代／地點排序：1973 在年表最後，原創不標年代並在最後一組；地點檢視同地點先史料、再原創。
	var dg_year:=viewf(dg_gate,Index.VIEW_YEAR)
	expect(open_ids(dg_year)==["donggang_1973","donggang_ahai"] and dg_year.sections[0].id==Index.GROUP_DATED and dg_year.sections[1].id==Index.GROUP_ORIGINAL,"year view: 1973 under dated, Ah-Hai under original")
	var fact:=Index.entry_by_id("donggang_1973")
	var story:=Index.entry_by_id("donggang_ahai")
	expect(fact.group==Index.GROUP_DATED and int(fact.year)==1973 and story.group==Index.GROUP_ORIGINAL and int(story.year)==0,"1973 is dated, Ah-Hai fiction carries no year")
	expect(year_pattern.search(str(story.title)+str(story.text)+str(story.label))==null,"Ah-Hai fiction makes no year claim")
	expect(fact.order<story.order and fact.via=="donggang" and story.via=="donggang","1973 comes before Ah-Hai; both open through the donggang page")
	var all_view:=viewf(everything,Index.VIEW_YEAR)
	var years_all:Array=[]
	for row:Dictionary in all_view.sections[0].rows:years_all.append(int(row.year))
	expect(years_all[-1]==1980 and years_all.size()==10 and years_all.find(1901)<years_all.find(1904),"Tea-town records sort among existing years")
	# 文字與連結與造船工坊頁同源，不重寫。
	expect(DonggangUI.NOTE.ends_with(fact.text) and fact.text.begins_with("1973 年"),"1973 text shares the shipwright historical note")
	expect(DonggangUI.STORY==str(story.title)+"\n"+str(story.text),"Ah-Hai text is the shipwright STORY")
	expect(fact.source_url==DonggangUI.SOURCES[0][1] and fact.source_name==DonggangUI.SOURCES[0][0] and fact.source_url.begins_with("https://"),"1973 row links to the existing first source")
	expect(str(fact.label).contains("文化部"),"1973 distinguishes the recorded source")
	expect(story.source_url.is_empty() and story.label==Index.LABEL_ORIGINAL_STORY and str(story.label).contains("虛構"),"Ah-Hai entry cites no source and is labelled fictional")
	expect(not str(fact.text).contains("阿海") and not str(story.text).contains("1973"),"the documented line and the fiction stay separate")
	# 原頁與入口檔案存在。
	var page_source:=source_of(Index.DONGGANG_HISTORY_UI_PATH)
	expect(page_source.contains("static func open(app,id:String,return_to:Callable") and page_source.contains("DonggangHistoryBack"),"donggang page opens with a return callback")
	expect(not page_source.contains("session.perform") and not page_source.contains("history_index_ui"),"donggang page sends no action and does not preload the index UI")
	expect(source_of("res://scripts/history_index_ui.gd").contains("str(app.session.own_id)"),"index UI passes the own player id to the view")

	print("HISTORY_INDEX_TESTS checks=%d failures=%d"%[checks,failures])
	quit(int(failures>0))
