extends RefCounted

const MianmianToyArt=preload("res://scripts/mianmian_toy_art.gd")
const Tasks = preload("res://scripts/life_ui_tasks.gd")
const World = preload("res://scripts/world.gd")
const Collections = preload("res://scripts/collections.gd")
const Festival = preload("res://scripts/festival.gd")
const Art = preload("res://scripts/inventory_item_art.gd")
const Shell = preload("res://scripts/life_ui_shell.gd")
const LivestockArt=preload("res://scripts/livestock_scene_art.gd")
const Travel=preload("res://scripts/travel_ui.gd")
const BOARD := Vector2i(40, 29)
const FISH_TAB := 2
const FISH_MAP_BACK := "返回魚類圖鑑"
const STORY_TAB := 5
const EXHIBIT_LAYOUT := "collection_exhibit"

static func collection_menu(app,initial_tab:=0,return_to:=Callable(),return_caption:="返回觀察記錄桌",missing_only:=false) -> void:
	var body: VBoxContainer = app._open_modal("小島生活圖鑑  %s"%app.binding_label("collection"))
	app.modal.set_meta("life_modal_layout", "collection_almanac")
	app.modal.set_meta("collection_tab",initial_tab)
	app.modal.set_meta("fish_missing_only",missing_only)
	if return_to.is_valid():Tasks.bookcase_back(app,body,return_caption,return_to)
	var person := Tasks.player(app)
	var collection: Dictionary = person.get("collection", {})
	var tabs := HBoxContainer.new()
	body.add_child(tabs)
	var group := ButtonGroup.new()
	var pages: Array[Control] = []
	var categories := ["里程碑", "菜園", "魚類", "料理", "海岸", "故事", "展示"]
	for index in categories.size():
		var page := VBoxContainer.new()
		page.visible = index == initial_tab
		body.add_child(page)
		pages.append(page)
		var tab: Button = app.button(categories[index], func():
			app.modal.set_meta("collection_tab",index)
			for page_index in pages.size():
				pages[page_index].visible = page_index == index
			app._layout_preview.call_deferred()
		)
		tab.name="CollectionTab%d"%index
		tab.toggle_mode = true
		tab.icon = Art.icon(["coins", "radish", "carp", "soup", World.WANGAN_COAST.SHELL_ITEM, "gold_sample", "gold_sample"][index])
		tab.expand_icon = true
		tab.add_theme_constant_override("icon_max_width", 24)
		tab.button_group = group
		tab.button_pressed = index == initial_tab
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tabs.add_child(tab)
	var stamps := GridContainer.new()
	stamps.columns = 3
	stamps.add_theme_constant_override("h_separation", 12)
	pages[0].add_child(stamps)
	add_gallery(app,pages[6])
	var stamp_index := 0
	for id in Collections.MILESTONES:
		var milestone: Dictionary = Collections.MILESTONES[id]
		var amount := Collections.progress(person, id)
		var target := int(milestone.target)
		var claimed: bool = collection.get("claimed", {}).get(id, false)
		var card := Tasks.card(stamps)
		card.get_parent().size_flags_horizontal = Control.SIZE_EXPAND_FILL
		Tasks.add_icon(card, Art.icon(["radish", "carp", "soup"][stamp_index]), 56)
		stamp_index += 1
		Tasks.line(app, card, milestone.name, 19)
		Tasks.line(app, card, "✓ 已領取" if claimed else "%d／%d" % [amount, target], 15)
		Tasks.line(app, card, milestone.reward_text, 15)
		if not claimed and amount >= target:
			card.add_child(app.button("領取里程碑獎勵",
				func(): app.session.perform("claim_milestone", Vector2i.ZERO, id); app._close_modal()))
	if app.session.snapshot.get("resident_goals",{}).get("diandian",{}).get("1",{}).get("state")=="done":
		var sticker_card:=Tasks.card(pages[1])
		Tasks.line(app,sticker_card,"點點的菜園貼紙",18)
		var observed:Dictionary=app.session.snapshot.get("own_crop_sketches",{})
		add_sketch_stickers(app,sticker_card,observed.keys())
	var keys := ["crops", "fish", "meals", "shore"]
	var catalogs := [World.CROPS, World.FISH, World.RECIPES, Collections.SHORE_FINDS]
	Tasks.line(app,pages[4],"望安南岸・已收錄 %d／%d"%[collection.get("shore",{}).size(),Collections.SHORE_FINDS.size()],16)
	var fish_toolbar := HFlowContainer.new()
	fish_toolbar.add_theme_constant_override("h_separation", 8)
	pages[2].add_child(fish_toolbar)
	var caught_fish:Dictionary=collection.get("fish",{})
	var fish_progress:=Tasks.line(app,fish_toolbar,"已釣到 %d／%d 種"%[caught_fish.size(),World.FISH.size()],17)
	fish_progress.name="FishCollectionProgress"
	fish_progress.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	var fish_filter:=ButtonGroup.new()
	var fish_cards:Dictionary={}
	var fish_tickets:Dictionary={}
	var no_missing:=Tasks.line(app,pages[2],"魚類已全部收錄。",16)
	no_missing.hide()
	for missing:bool in [false,true]:
		var filter_button:Button=app.button("還沒釣到" if missing else "全部魚類",func():
			app.modal.set_meta("fish_missing_only",missing)
			for id:String in fish_cards:
				fish_cards[id].visible=not missing or not caught_fish.has(id)
			no_missing.visible=missing and caught_fish.size()==World.FISH.size())
		filter_button.name="FishFilterMissing" if missing else "FishFilterAll"
		filter_button.toggle_mode=true
		filter_button.button_group=fish_filter
		filter_button.button_pressed=missing==missing_only
		fish_toolbar.add_child(filter_button)
	var observation:=World.Collections.angling_level(person)
	Tasks.line(app,pages[2],"漁獵觀察 %d 級 · 三級可在地圖查看水域線索，六級開放釣點預報。"%observation,14)
	var rare_counters:Dictionary={}
	for water:Dictionary in Collections.RARE_WATERS.values():rare_counters[water.fish]=water.counter
	for index in keys.size():
		var grid := GridContainer.new()
		grid.columns = 2 if keys[index]=="shore" else 3
		if keys[index]=="fish":grid.name="FishCollectionGrid"
		pages[index + 1].add_child(grid)
		for id in catalogs[index]:
			if keys[index]=="meals" and not Collections.is_meal(id):
				continue
			var cell := Tasks.card(grid)
			cell.get_parent().size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var found: bool = collection.get(keys[index], {}).get(id, false)
			var is_fish:bool=keys[index]=="fish"
			var icon := TextureRect.new()
			icon.texture = Art.icon(id)
			icon.custom_minimum_size = Vector2(40, 40)
			icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			icon.modulate.a = 1.0 if found or is_fish else 0.42
			var heading:Container=cell
			if is_fish:
				var fish_heading:=HBoxContainer.new()
				fish_heading.add_theme_constant_override("separation",8)
				cell.add_child(fish_heading)
				heading=fish_heading
			heading.add_child(icon)
			var specimen:=Tasks.line(app, heading, ("✓ " if found else "○ ") + catalogs[index][id].name, 15)
			specimen.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
			if is_fish:
				var fish_card:=cell.get_parent() as PanelContainer
				fish_card.name="FishCard_"+id
				fish_cards[id]=fish_card
				var clue:Array=Collections.FISH_CLUES[id]
				Tasks.line(app,cell,clue[0],15).name="FishPlace"
				Tasks.line(app,cell,clue[1],14).name="FishTiming"
				if rare_counters.has(id):
					Tasks.line(app,cell,"符合條件的保底進度 %d／%d"%[
						int(person.get(rare_counters[id],0)),Collections.RARE_FISH_LIMIT],13).name="FishGuarantee"
				fish_card.visible=not missing_only or not found
				add_fish_directions(app,cell,id,return_to,return_caption,fish_tickets)
			var location:="望安南岸" if keys[index]=="shore" else ""
			if keys[index]=="shore":Tasks.line(app,cell,catalogs[index][id].hint,14)
			var field:String=keys[index]+"_discoveries"
			var first:Dictionary=app.session.snapshot.get("island_"+field,{}).get(id,{})
			if not first.is_empty():
				Tasks.line(app,cell,"全島首位 %s・%s" % [first.name,discovery_location(first,location)],13)
			var discovery:Dictionary=person.get(field,{}).get(id,{})
			if not discovery.is_empty():
				Tasks.line(app,cell,"個人首次 "+discovery_location(discovery,location),13)
			add_collection_status(app,cell,person,id,found,not first.is_empty())
	no_missing.visible=missing_only and caught_fish.size()==World.FISH.size()
	Tasks.line(app,pages[5],"故事物件登錄後仍可保留或擺放。",15)
	Tasks.line(app,pages[5],"節慶與地方紀念",18)
	var festival_grid:=GridContainer.new()
	festival_grid.name="FestivalKeepsakeCollection"
	festival_grid.columns=3
	pages[5].add_child(festival_grid)
	for id: String in Collections.FESTIVAL_STORIES:
		var entry: Dictionary = Collections.FESTIVAL_STORIES[id]
		var souvenir := Tasks.card(festival_grid)
		var souvenir_frame:=souvenir.get_parent() as Control
		souvenir_frame.name="FestivalKeepsake_"+id
		souvenir_frame.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		Tasks.add_icon(souvenir,Art.icon(id),48)
		Tasks.line(app,souvenir,entry.name,17)
		Tasks.line(app,souvenir,entry.place,13)
		add_collection_status(app,souvenir,person,id,Collections.kept_story_item(id,person),false)
	Tasks.line(app,pages[5],"居民與旅途收藏",18)
	var story_grid:=GridContainer.new()
	story_grid.columns=3
	pages[5].add_child(story_grid)
	var stories:=Collections.story_catalog()
	for id:String in stories:
		var story_item:=Tasks.card(story_grid)
		(story_item.get_parent() as Control).size_flags_horizontal=Control.SIZE_EXPAND_FILL
		Tasks.add_icon(story_item,Art.icon(id),48)
		Tasks.line(app,story_item,stories[id],17)
		var keepsake:Dictionary=World.RESIDENT_GOALS.KEEPSAKES.get(id.trim_suffix(World.RESIDENT_GOALS.KIT_SUFFIX),{})
		var received:bool=not keepsake.is_empty() and Tasks.goal_state(app,keepsake.resident,int(keepsake.stage)).get("keepsake",{}).get("claimed",false)
		add_collection_status(app,story_item,person,id,received,false)
	Tasks.line(app, body, "里程碑記錄親手採收、釣魚、料理和海岸採集。出售或使用後仍保留。", 15)

static func fish_destination(id:String,snapshot:Dictionary) -> Array:
	var here:=str(snapshot.get("region_id","home"))
	var bridge:=World.STONE_WORKSHOP.bridge_open(snapshot)
	match id:
		"carp":return ["home",Vector2i(55,34),"一般河段"]
		"minnow":return ["home",Vector2i(55,24),"銀線溪魚淺灘"] if bridge else ["home",Vector2i(55,34),"一般河段"]
		"redfish":return ["home",Vector2i(55,27),"河灣橋釣點"] if bridge else ["home",Vector2i(55,34),"一般河段"]
		"loach":
			if here=="home" and bridge:return ["home",Vector2i(55,27),"河灣橋釣點"]
			return ["lanyang",Vector2i(33,26),"蘭陽水圳"]
		"sardine":
			if here!="beimen":return ["home",World.WANGAN_COAST.FISHING_WATER.position,"望安南岸"]
			return ["beimen",Vector2i(52,25),"北門東岸"]
		"flounder":
			if here=="home":return ["home",World.WANGAN_COAST.FISHING_WATER.position,"望安南岸"]
			return ["beimen",Vector2i(52,25),"北門東岸"]
		"moon_squid":return ["beimen",Vector2i(52,22),"北門碼頭"]
		"gold_shrimp":return ["beimen",Vector2i(52,36),"北門潮池"]
		"glass_shrimp":return ["jiaoxi",Vector2i(20,18),"暖泉溪"]
		"snow_trout":return ["jiaoxi",Vector2i(32,25),"高地冷泉"]
		"bamboo_ayu":return ["bamboo_grove",Vector2i(23,22),"竹澗"]
		"star_spot":return ["star_garden",Vector2i(23,21),"映星池"]
	return []

static func add_fish_directions(app,card:VBoxContainer,id:String,return_to:Callable,return_caption:String,tickets:Dictionary) -> void:
	var snapshot:Dictionary=app.session.snapshot
	var destination:=fish_destination(id,snapshot)
	if destination.is_empty():return
	var here:=str(snapshot.get("region_id","home"))
	var region:String=destination[0]
	if region==here:
		if region=="jiaoxi" and World.WARM_SPRINGS.in_inn(Tasks.player(app)):return
		var map:Button=app.button("查看釣點地圖",open_fish_map.bind(app,id,destination,return_to,return_caption))
		map.name="FishMap_"+id
		card.add_child(map)
		return
	if not tickets.has(region):tickets[region]=Travel.route_to_region(app,region)
	var ticket:Dictionary=tickets[region]
	if ticket.is_empty():return
	var ride:Button=app.button("查看車票",Travel.start_fish_trip.bind(app,id,destination,ticket))
	ride.name="FishTicket_"+id
	card.add_child(ride)

static func open_fish_map(app,id:String,destination:Array,return_to:Callable,return_caption:String) -> void:
	var missing:bool=app.modal.get_meta("fish_missing_only",false)
	var scroll:=app.modal.find_child("ModalScroll",true,false) as ScrollContainer
	var scroll_y:=scroll.scroll_vertical if scroll!=null else 0
	var back:=func():
		collection_menu(app,FISH_TAB,return_to,return_caption,missing)
		var restored:=app.modal.find_child("ModalScroll",true,false) as ScrollContainer
		if restored!=null:restored.set_deferred("scroll_vertical",scroll_y)
	app._map_menu(back,FISH_MAP_BACK,World.OAR_SIGN.NO_CELL,
		Travel.fishing_site({"id":id,"region":destination[0],"cell":destination[1],"label":destination[2]}))

static func add_collection_status(app,card:VBoxContainer,person:Dictionary,id:String,found:bool,seen_on_island:bool) -> void:
	var inventory:Dictionary=person.get("inventory",{})
	var donated:bool=person.get("collection_donations",{}).has(id)
	var displayed:bool=id in person.get("collection_display",[])
	var held:=int(inventory.get(id,0))
	var acquired:bool=found or donated or held>0 or person.get("collection_acquired",{}).has(id)
	var seen: bool = seen_on_island or acquired or person.get(Collections.SEEN_FIELD,{}).has(id)
	Tasks.line(app,card,"%s見過  %s取得\n%s捐贈  %s展示"%[
		"✓" if seen else "○","✓" if acquired else "○","✓" if donated else "○","✓" if displayed else "○"],13)
	var snapshot:Dictionary=app.session.snapshot
	var nearby:bool=snapshot.get("region_id","home")=="home" and Vector2(person.get("x",0),person.get("y",0)).distance_to(Vector2(BOARD)+Vector2(0.5,0.5))<=3.2
	if not nearby:return
	if not donated and (held>0 or (found and Collections.story_item(id))):
		var caption:="登錄故事物件" if Collections.story_item(id) else "捐贈 1 件"
		var register: Button = app.button(caption,func():app.session.perform("collection_donate",BOARD,id);app._close_modal())
		register.name="CollectionRegister_"+id
		card.add_child(register)
	elif donated:
		var display: Button = app.button("撤下展示" if displayed else "放上展示",func():
			app.session.perform("collection_unshow" if displayed else "collection_display",BOARD,id)
			app._close_modal())
		display.name="CollectionDisplay_"+id
		card.add_child(display)

static func add_gallery(app,page:VBoxContainer) -> void:
	var card:=Tasks.card(page)
	Tasks.line(app,card,"渡口收藏展示",18)
	Tasks.line(app,card,"點選展品可以細看，圖鑑會記下你見過的物件。每位居民可展示六件。",14)
	var exhibits:Dictionary=app.session.snapshot.get("collection_exhibits",{})
	if exhibits.is_empty() and not Tasks.player(app).get("collection_display",[]).is_empty():
		var viewer:=Tasks.player(app)
		exhibits={app.session.own_id:{"name":viewer.get("name",""),"items":viewer.collection_display}}
	if exhibits.is_empty():Tasks.line(app,card,"展示架還沒有收藏。",14)
	for exhibit:Dictionary in exhibits.values():
		Tasks.line(app,card,str(exhibit.name),15)
		var items:=HFlowContainer.new()
		items.add_theme_constant_override("separation",12)
		card.add_child(items)
		for item:String in exhibit.items:
			var piece:=Tasks.card(items)
			(piece.get_parent() as Control).custom_minimum_size.x=116
			var title := str(World.NAMES.get(item,item))
			var open: Button = app.button(title, open_exhibit.bind(app,item,str(exhibit.name)))
			open.name = "CollectionExhibit_"+item
			open.icon = Art.icon(item)
			open.expand_icon = true
			open.add_theme_constant_override("icon_max_width",32)
			open.custom_minimum_size.y = 42
			piece.add_child(open)

static func open_exhibit(app,item:String,exhibitor:String) -> void:
	var title := str(World.NAMES.get(item,item))
	var body: VBoxContainer = app._open_modal(title,false,true)
	app.modal.set_meta("life_modal_layout",EXHIBIT_LAYOUT)
	app.modal.set_meta("collection_exhibit_item",item)
	var display := HBoxContainer.new()
	display.add_theme_constant_override("separation",16)
	body.add_child(display)
	display.add_child(Shell.picture(Art.icon(item),80))
	var notes := VBoxContainer.new()
	notes.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	display.add_child(notes)
	Tasks.line(app,notes,"%s 的展示"%exhibitor,17)
	var source: Dictionary = Collections.FESTIVAL_STORIES.get(item,{})
	if not source.is_empty():Tasks.line(app,notes,str(source.place),15)
	Tasks.line(app,notes,"",15).name = "CollectionExhibitSeen"
	var back: Button = app.button("回展示",collection_menu.bind(app,6))
	back.name = "CollectionExhibitBack"
	back.size_flags_horizontal = Control.SIZE_SHRINK_END
	body.add_child(back)
	back.grab_focus.call_deferred()
	refresh_exhibit(app)
	var person := Tasks.player(app)
	if not _has_seen(person,item):
		app.session.perform(Collections.VIEW_ACTION,BOARD,item)

static func _has_seen(person:Dictionary,item:String)->bool:
	return person.get(Collections.SEEN_FIELD,{}).has(item) or person.get("collection_acquired",{}).has(item) \
		or person.get("collection_donations",{}).has(item) or int(person.get("inventory",{}).get(item,0))>0

static func refresh_exhibit(app) -> void:
	if not is_instance_valid(app.modal) or not app.modal.has_meta("collection_exhibit_item"):
		return
	var item := str(app.modal.get_meta("collection_exhibit_item"))
	var detail := app.modal.find_child("CollectionExhibitSeen",true,false) as Label
	if detail != null:
		detail.text = "✓ 圖鑑已記下「見過」" if _has_seen(Tasks.player(app),item) else "○ 圖鑑尚未記錄"

static func sketch_icon(kind:String) -> Texture2D:
	if kind=="duck":return World.LIVESTOCK.Duck.texture()
	if kind=="chicken":
		var icon:=AtlasTexture.new()
		icon.atlas=preload("res://assets/life-art/animals.png")
		icon.region=Rect2(0,0,32,32)
		return icon
	if LivestockArt.has_animal(kind):return LivestockArt.texture(kind,"idle")
	return Art.icon(kind)

static func add_sketch_stickers(app,parent:Container,subjects:Array) -> void:
	var strip:=HFlowContainer.new()
	strip.add_theme_constant_override("h_separation",8)
	strip.add_theme_constant_override("v_separation",8)
	parent.add_child(strip)
	for kind:String in subjects:
		var sticker:=Tasks.card(strip)
		var sticker_panel:=sticker.get_parent() as Control
		sticker_panel.custom_minimum_size.x=116
		Tasks.add_icon(sticker,sketch_icon(kind) if not kind.is_empty() else Shell.icon("journal"),40)
		var caption:String=World.RESIDENT_GOALS.SKETCH_ANIMALS.get(kind,World.CROPS.get(kind,{}).get("name","待觀察"))
		var label:=Tasks.line(app,sticker,caption,14)
		label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER

static func add_animal_sketch(app,parent:Container,id:String,cell:Vector2i) -> void:
	var s:Dictionary=app.session.snapshot
	if int(s.get("resident_bonds",{}).get("diandian",{}).get("stage",0))<1:return
	var sketches:Dictionary=s.get("own_crop_sketches",{})
	if sketches.size()>=World.RESIDENT_GOALS.SKETCH_TARGET or sketches.has(id):return
	var sketch:Button=app.button("畫下%s"%World.RESIDENT_GOALS.SKETCH_ANIMALS[id],func():
		app.session.perform(World.RESIDENT_GOALS.SKETCH_ACTION,cell,id)
		app._close_modal())
	sketch.name="AnimalSketch"
	parent.add_child(sketch)

static func discovery_location(discovery:Dictionary,location:="") -> String:
	if not location.is_empty():return "%s・第 %d 日"%[location,int(discovery.day)]
	var place:String={"home":"風鈴渡口","lanyang":"宜蘭水圳","beimen":"北門海岸","jiaoxi":"礁溪・暖泉高地"}.get(discovery.region,discovery.region)
	return "%s・第 %d 日"%[place,int(discovery.day)]

static func festival_menu(app) -> void:
	var body: VBoxContainer = app._open_modal("渡口派對  ·  風鈴接力")
	app.modal.set_meta("life_modal_layout", "festival_card")
	var snapshot: Dictionary = app.session.snapshot
	var festival: Dictionary = snapshot.festival
	var card := Tasks.card(body)
	Tasks.add_icon(card, Shell.icon("bell"), 56)
	if not snapshot.picnic:
		app.modal.set_meta("life_modal_layout", "festival_locked")
		Tasks.line(app, card, "完成公告板的渡口野餐後，即可開辦派對。", 17)
		# T071 紀念品交換攤 (locked) sits beside the bell icon (the icon row is taller than
		# the button), right above the three locked activity entries: no new page height.
		var bell := card.get_child(0) as Control
		var icon_row := HBoxContainer.new()
		icon_row.name = "FestivalLockedRow"
		icon_row.add_theme_constant_override("separation", 12)
		card.add_child(icon_row)
		card.move_child(icon_row, 0)
		card.remove_child(bell)
		icon_row.add_child(bell)
		var locked := souvenir_entry(app, false)
		locked.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		icon_row.add_child(locked)
		harvest_entry(app, body, false)
		return
	Tasks.line(app, card, "一到四人接力收集十二枚金色風鈴。靠近按 %s，下一枚會在別處出現。"%app.binding_label("interact"), 17)
	var stamps := HBoxContainer.new()
	card.add_child(stamps)
	for index in 12:
		Tasks.line(app, stamps, "◆" if index < int(festival.collected) else "◇", 18)
	if festival.active:
		var target := Festival.target(festival)
		Tasks.line(app, card, "第 %d 場 · %d／12 · 下一枚位於 %d, %d" % [festival.round, festival.collected, target.x, target.y], 18)
	else:
		if int(festival.round) > 0:
			Tasks.line(app, card, "上一場 %d 秒 · 最快 %d 秒 · 獎勵已入帳" %
				[ceili(float(festival.finished)-float(festival.started)), ceili(float(festival.best))], 17)
		var wait := maxi(0, ceili(float(festival.ready)-float(snapshot.time)))
		var round_id := str(int(festival.round))
		var start: Button = app.button("約 %d 秒後可再玩" % wait if wait > 0 else "在公告板旁開始一場接力",
			func(): app.session.perform("festival_start", BOARD, round_id); app._close_modal())
		start.disabled = wait > 0
		card.add_child(start)
	var finished:bool=not festival.active and int(festival.collected)==Festival.GOAL
	if finished:
		add_festival_food(app,body,snapshot)
	var results:=card
	if finished and not festival.contributors.is_empty():
		results=Tasks.card(body)
		Tasks.line(app,results,"這一場的接力夥伴",17)
	for contribution in festival.contributors.values():
		var count := int(contribution.count)
		Tasks.line(app, results, "%s  ·  接住 %d 枚%s" % [contribution.name, count,
			"" if festival.active else "  ·  鈴幣 +%d" % (20 + 2 * count)], 15)
	# T071 紀念品交換攤 entry shares the row of 「給大家的風鈴節」 (no new page height),
	# right above the three activity entries.
	var links := HBoxContainer.new()
	links.name = "FestivalLinks"
	links.add_theme_constant_override("separation", 8)
	body.add_child(links)
	var story: Button = app.button("給大家的風鈴節",festival_story.bind(app))
	story.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	links.add_child(story)
	links.add_child(souvenir_entry(app, true))
	# 第 40 章地方記憶展 shares the same row (no new page height; locked caption before
	# the festival opening).
	links.add_child(preload("res://scripts/memory_exhibit_ui.gd").entry_button(app))
	harvest_entry(app, body, true)
	Tasks.line(app, body, "無失敗倒數、不耗材料，離線會保留進度。每位有收集者可得 20 鈴幣及每枚 2 鈴幣；五分鐘在線世界時間後可再玩。", 15)

## T071 豐收接力 entry: opens its panel from anywhere (start/join there explain that
## you must stand at the sign). Before the picnic the caption states the lock.
static func harvest_entry(app, body: VBoxContainer, unlocked: bool) -> void:
	var entry: Button = app.button("另一個合作活動：豐收接力（廣場西側）" if unlocked else "豐收接力・渡口野餐後開放", app._harvest_menu)
	entry.name = "HarvestRelayEntry"
	# T071 河岸釣魚會 entry shares the row so the page keeps its height (no new scrolling).
	var row := HBoxContainer.new()
	row.name = "ActivityEntries"
	row.add_theme_constant_override("separation", 8)
	body.add_child(row)
	entry.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(entry)
	var fishing: Button = app.button("河岸釣魚會（河灣橋南岸）" if unlocked else "河岸釣魚會・渡口野餐後開放", app._fishmeet_menu)
	fishing.name = "FishingMeetEntry"
	fishing.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(fishing)
	# T071 家園布置題 entry joins the same row (no new page height).
	var showcase: Button = app.button("家園布置題（渡口西南草地）" if unlocked else "家園布置題・渡口野餐後開放", app._showcase_menu)
	showcase.name = "ShowcaseEntry"
	showcase.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(showcase)

## T071 紀念品交換攤 entry button (opens the exchange page from anywhere; redeeming
## there still needs the booth within reach). Before the picnic the caption states the lock.
static func souvenir_entry(app, unlocked: bool) -> Button:
	var entry: Button = app.button(preload("res://scripts/souvenir_exchange_ui.gd").entry_caption(unlocked), app._souvenir_menu)
	entry.name = "SouvenirEntry"
	entry.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return entry

const FESTIVAL_SCENES := [
	["aru","阿榆","你看，風鈴樹開花了。我把燈掛低一點，晚來的人也看得見路。"],
	["milu","米露","茶茶帶了茶，阿蕾帶了花。來，先坐下喝口湯，桌邊還有位置。"],
	["xiaoli","小栗","我把今晚寫進收貨簿了。這一頁只記得大家又回到渡口，下一頁就留給你們。"],
]

const DEER_EPILOGUE_ART:="res://assets/life-art/windbell-deer-epilogue.png"
const DEER_EPILOGUE_HEIGHT:=190
const OpeningArt=preload("res://scripts/festival_opening_art.gd")
const Finale=preload("res://scripts/windbell_finale.gd")
const MemoryExhibitUi=preload("res://scripts/memory_exhibit_ui.gd")
const JointExhibitUi=preload("res://scripts/joint_exhibit_ui.gd")

## Scene 0..2 controls inside the existing `pages` row: 播放開幕 / 暫停⇄繼續, 跳到尾聲, plus a thin FestivalBeat.
## `go.call(scene:int,play:bool)` re-renders festival_story with the same return chain.
static func finale_controls(app,body:VBoxContainer,paper:VBoxContainer,pages:HBoxContainer,scene_index:int,playing:bool,go:Callable) -> void:
	var skip:Button=app.button("跳到尾聲",go.bind(Finale.ENDING,false))
	skip.name="FestivalSkip"
	if not playing:
		var play:Button=app.button("播放開幕",go.bind(scene_index,true))
		play.name="FestivalPlay"
		pages.add_child(play)
		pages.add_child(skip)
		play.grab_focus.call_deferred()
		return
	var player:Node=Finale.attach(body,scene_index,true,app.sound.reduced_motion,func(next:int):go.call(next,next<Finale.ENDING))
	player.bind_app(app)
	var beat:=ProgressBar.new()
	beat.name="FestivalBeat"
	beat.show_percentage=false
	beat.min_value=0.0
	beat.max_value=1.0
	beat.step=0.001
	beat.custom_minimum_size=Vector2(0,6)
	paper.add_child(beat)
	var toggle:Button=app.button("暫停",func():pass)
	toggle.name="FestivalPause"
	toggle.pressed.connect(func():
		if player.paused:player.resume()
		else:player.pause()
		toggle.text="繼續" if player.paused else "暫停"
		toggle.name="FestivalResume" if player.paused else "FestivalPause")
	player.state_changed.connect(func():beat.value=player.progress())
	pages.add_child(toggle)
	pages.add_child(skip)
	toggle.grab_focus.call_deferred()

## Ending card: exits into the already-built exhibits / travel. Hints come from Finale.ending_exits
## (existing rule functions); nothing here changes world state.
static func finale_exits(app,body:Container,snapshot:Dictionary,back:Callable) -> void:
	var card:=Tasks.card(body)
	card.name="FestivalFinaleExits"
	card.custom_minimum_size.x=270
	card.add_theme_constant_override("separation",8)
	Tasks.line(app,card,"接下來可以去",18)
	for exit:Dictionary in Finale.ending_exits(snapshot,str(app.session.own_id)):
		var cell:=VBoxContainer.new()
		cell.add_theme_constant_override("separation",2)
		card.add_child(cell)
		var open:Callable
		match str(exit.id):
			"FinaleMemoryExhibit":open=func():MemoryExhibitUi.open(app)
			"FinaleJointExhibit":open=func():JointExhibitUi.open(app,back)
			_:open=func():app._travel_menu(str(exit.get("station","")))
		var choice:Button=app.button(str(exit.caption),open)
		choice.name=str(exit.id)
		choice.disabled=not bool(exit.enabled)
		cell.add_child(choice)
		var hint:Label=app.label(str(exit.hint),13)
		hint.name=str(exit.id)+"Hint"
		hint.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		cell.add_child(hint)

## Bounded, full-aspect (16:9) epilogue picture in a subtle frame; falls back to the deer icon if missing.
static func epilogue_art(parent:Container) -> void:
	var texture:Texture2D=load(DEER_EPILOGUE_ART) if ResourceLoader.exists(DEER_EPILOGUE_ART) else null
	if texture==null:
		Tasks.add_icon(parent,World.Deer.texture(),80)
		return
	var center:=CenterContainer.new()
	center.name="DeerEpilogueArt"
	parent.add_child(center)
	var frame:=PanelContainer.new()
	frame.add_theme_stylebox_override("panel",Tasks.PixelTheme.frame_style())
	center.add_child(frame)
	var ratio:=AspectRatioContainer.new()
	ratio.ratio=float(texture.get_width())/float(texture.get_height())
	ratio.custom_minimum_size=Vector2(DEER_EPILOGUE_HEIGHT*ratio.ratio,DEER_EPILOGUE_HEIGHT)
	frame.add_child(ratio)
	var picture:=TextureRect.new()
	picture.texture=texture
	picture.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
	ratio.add_child(picture)

static func festival_story(app,from_journal:=false,scene_index:=0,return_to:=Callable(),return_label:="返回島嶼近況",playing:=false) -> void:
	var snapshot:Dictionary=app.session.snapshot
	var story:Dictionary=snapshot.get("festival_story",{})
	# Own click on 在公告板宣布開幕 leaves a timestamp on the modal being replaced; it only turns into autoplay
	# when the opened snapshot arrives inside the window. Remote opens / later entries never carry one.
	var requested:=int(app.modal.get_meta(Finale.REQUEST_META,-1)) if is_instance_valid(app.modal) else -1
	if story.get("opened",false) and playing==false and scene_index==0 and Finale.should_autoplay(requested,Time.get_ticks_msec(),true):playing=true
	var body:VBoxContainer=app._open_modal("給大家的風鈴節",story.get("opened",false))
	app.modal.set_meta("life_modal_layout","community_board")
	if not story.get("opened",false) and requested>=0:app.modal.set_meta(Finale.REQUEST_META,requested)
	var composition:HBoxContainer
	if story.get("opened",false) and scene_index>=Finale.ENDING:
		composition=HBoxContainer.new()
		composition.add_theme_constant_override("separation",12)
		body.add_child(composition)
	var paper:=Tasks.card(composition if composition!=null else body)
	if composition!=null:paper.get_parent().size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var return_row:Container=body
	if story.get("opened",false):
		if scene_index<FESTIVAL_SCENES.size():
			var scene:Array=FESTIVAL_SCENES[scene_index]
			var picture:=AspectRatioContainer.new()
			picture.ratio=OpeningArt.EXTENT.aspect()
			picture.custom_minimum_size.y=202
			paper.add_child(picture)
			var stage:=OpeningArt.new()
			stage.name="FestivalOpeningArt"
			stage.scene_index=scene_index
			stage.reduced_motion=app.sound.reduced_motion
			stage.sound=app.sound
			picture.add_child(stage)
			Tasks.portrait_header(app,paper,scene[0],scene[2],46)
		else:
			epilogue_art(paper)
			Tasks.line(app,paper,"樹下的最後一位訪客",20)
			Tasks.line(app,paper,"花瓣落在風鈴鹿的背上。牠朝還亮著燈的渡口低了低頭，角間的小鈴應了一聲。",16)
		var pages:=HBoxContainer.new()
		body.add_child(pages)
		var go:=func(scene:int,play:bool):festival_story(app,from_journal,scene,return_to,return_label,play)
		if scene_index>0:pages.add_child(app.button("上一幕",go.bind(scene_index-1,false)))
		var page:Label=app.label("%d / %d"%[scene_index+1,FESTIVAL_SCENES.size()+1],16)
		page.name="FestivalScenePage"
		page.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
		page.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		pages.add_child(page)
		if scene_index<FESTIVAL_SCENES.size():
			finale_controls(app,body,paper,pages,scene_index,playing,go)
			pages.add_child(app.button("下一幕",go.bind(scene_index+1,false)))
		else:
			finale_exits(app,composition,snapshot,go.bind(Finale.ENDING,false))
			var again:Button=app.button("從頭播放",go.bind(0,true))
			again.name="FestivalReplay"
			pages.add_child(again)
			return_row=pages
	else:
		var mask:=int(story.get("projects",0))
		var boat_ready:bool=story.get("boat_ready",false)
		Tasks.line(app,paper,"第四章・碼頭與小船 · %s"%("已完成" if boat_ready else "待完成"),15)
		for index in World.ISLAND_NOTES.PROJECTS.size():
			var status:="已完成" if (mask & (1<<index))!=0 else "待完成"
			Tasks.line(app,paper,"%s · %s"%[World.ISLAND_NOTES.PROJECTS[index],status],15)
		Tasks.line(app,paper,"共餐桌上有料理 · %s"%("已備妥" if story.get("meal",false) else "待準備"),15)
		Tasks.line(app,paper,"共餐桌三格內的燈飾 · %d／2"%mini(int(story.get("lights",0)),2),15)
		var start:Button=app.button("在公告板宣布開幕",func():
			if is_instance_valid(app.modal):app.modal.set_meta(Finale.REQUEST_META,Time.get_ticks_msec())
			app.session.perform("festival_story_open",BOARD))
		var can_start:bool=snapshot.get("can_start_large_projects",true)
		app.modal.set_meta("festival_opening",[story.duplicate(true),can_start])
		app.modal.set_meta("festival_from_journal",from_journal)
		start.disabled=not can_start or not boat_ready or mask!=World.ISLAND_NOTES.project_mask() or not story.get("meal",false) or int(story.get("lights",0))<2
		if not can_start:Tasks.line(app,paper,"開幕由島主或管理員宣布，所有島民都可以參與籌備。",15)
		start.name="FestivalOpen"
		body.add_child(start)
	if return_to.is_valid():
		return_row.add_child(app.button(return_label,return_to))
	elif from_journal:
		return_row.add_child(app.button("返回居民回憶",Tasks.resident_memories.bind(app)))
	else:
		return_row.add_child(app.button("返回風鈴接力",festival_menu.bind(app)))

static func add_festival_food(app,body:VBoxContainer,snapshot:Dictionary)->void:
	if snapshot.get("region_id","home")!="home":return
	var table:=World.COMMUNITY.table_cell(snapshot)
	if table==World.COMMUNITY.NO_CELL:return
	var person:=Tasks.player(app)
	var near:=Vector2(person.get("x",0),person.get("y",0)).distance_to(Vector2(table)+Vector2(0.5,0.5))<=3.2
	var table_menu:=Tasks.card(body)
	Tasks.line(app,table_menu,"接力留餐",17)
	add_festival_dish(app,table_menu,snapshot,person,table,near,"watermelon","FestivalWatermelon","領一片")
	add_festival_dish(app,table_menu,snapshot,person,table,near,"hotpot","FestivalHotpot","領一碗")
	add_festival_dish(app,table_menu,snapshot,person,table,near,"chowder","FestivalChowder","領一碗")
	add_hotpot_photo(app,table_menu,snapshot,festival_menu.bind(app))

## D16 optional shared-table photo. The shared table (共餐桌) is where the 糰糰火鍋 round is served; the
## button appears only while a round is on it (or an earlier photo exists). It uses the original photo
## toolkit (Tasks.capture_island_photo: HUD hidden, local PNG under user://), changes no world state and
## sends nothing anywhere. Solo works as is; once the festival is open its visitors stand by the table
## and are simply in frame.
const HOTPOT_PHOTO_TIP:="自願的小紀念：照片只存在這台裝置，不會傳給任何人。"

static func hotpot_photo_path(app) -> String:
	return "user://tuantuan-hotpot-%s.png"%str(app.session.own_id).sha256_text().left(24)

static func hotpot_round_on_table(snapshot:Dictionary) -> bool:
	return int(snapshot.get("community",{}).get("hotpot",{}).get("portions",0))>0

## Co-seated = the existing seat pose (MASTER_BENCH_SEAT: public-kitchen benches, four-seat tables, chairs...)
## of the player AND at least one other player of the same region, each on a real seat object within
## HOTPOT_SEAT_RANGE tiles of the shared table. No seat is added and the table stays a plain, walkable
## prop, so movement, the Q04 kitchen and hotpot serving are untouched. The pose is read-only here.
const HOTPOT_SEAT_RANGE:=6.0
const HOTPOT_NEAR_RANGE:=3.2
## Original solo fallback: before opening night nobody stands at the table, so one resident (米露, the
## public-kitchen cook, existing sprite) takes a place beside it for the picture only.
const HOTPOT_SOLO_GUEST:="milu"
const MODE_NONE:=""
const MODE_TOGETHER:="together"
const MODE_SOLO:="solo"

static func hotpot_seat_near_table(snapshot:Dictionary,person:Dictionary,table:Vector2i) -> bool:
	var seat:Variant=person.get(World.RESIDENT_GOALS.MASTER_BENCH_SEAT,{})
	if not seat is Dictionary:return false
	var seat_key:Variant=(seat as Dictionary).get("cell","")
	if not seat_key is String or not snapshot.get("objects",{}).has(seat_key):return false
	var parts:PackedStringArray=(seat_key as String).split(",")
	if parts.size()!=2 or not parts[0].is_valid_int() or not parts[1].is_valid_int():return false
	return Vector2(int(parts[0]),int(parts[1])).distance_to(Vector2(table))<=HOTPOT_SEAT_RANGE

## Other players seated near the shared table while `own_id` is too; -1 when `own_id` is not seated there.
static func hotpot_tablemates(snapshot:Dictionary,own_id:String) -> int:
	var table:=World.COMMUNITY.table_cell(snapshot)
	var players:Dictionary=snapshot.get("players",{})
	var own:Dictionary=players.get(own_id,{})
	if table==World.COMMUNITY.NO_CELL or own.is_empty() or not hotpot_seat_near_table(snapshot,own,table):return -1
	var others:=0
	for id:String in players:
		var other:Variant=players[id]
		if id==own_id or not other is Dictionary:continue
		if str(other.get("region","home"))!=str(own.get("region","home")):continue
		if hotpot_seat_near_table(snapshot,other,table):others+=1
	return others

## "" (no photo), "together" (seated with others) or "solo" (anywhere else at the table).
static func hotpot_photo_mode(snapshot:Dictionary,own_id:String,person:Dictionary) -> String:
	var table:=World.COMMUNITY.table_cell(snapshot)
	if table==World.COMMUNITY.NO_CELL or not hotpot_round_on_table(snapshot):return MODE_NONE
	var mates:=hotpot_tablemates(snapshot,own_id)
	if mates>0:return MODE_TOGETHER
	if mates==0:return MODE_SOLO
	var at:=Vector2(person.get("x",0),person.get("y",0))
	return MODE_SOLO if at.distance_to(Vector2(table)+Vector2(0.5,0.5))<=HOTPOT_NEAR_RANGE else MODE_NONE

static func hotpot_guest_for(snapshot:Dictionary,mode:String) -> String:
	var opened:Variant=snapshot.get("festival_story_open",false)
	if mode!=MODE_SOLO or (typeof(opened)==TYPE_BOOL and opened):return ""
	return HOTPOT_SOLO_GUEST

static func add_hotpot_photo(app,body:VBoxContainer,snapshot:Dictionary,back:Callable) -> void:
	var path:=hotpot_photo_path(app)
	var saved:=FileAccess.file_exists(path)
	var on_table:=hotpot_round_on_table(snapshot)
	var row:=body.get_node_or_null("FestivalHotpotPhotoRow") as HBoxContainer
	if not on_table and not saved:
		if row != null:row.hide()
		return
	var mode:=hotpot_photo_mode(snapshot,str(app.session.own_id),Tasks.player(app))
	if row == null:
		row=HBoxContainer.new()
		row.name="FestivalHotpotPhotoRow"
		body.add_child(row)
		var capture_button:Button=app.button("拍一張火鍋合照",hotpot_take_photo.bind(app))
		capture_button.name="FestivalHotpotPhoto"
		row.add_child(capture_button)
		var album:Button=app.button("翻看火鍋合照",hotpot_view_photo.bind(app,back))
		album.name="FestivalHotpotAlbum"
		row.add_child(album)
	row.show()
	var take := row.get_node("FestivalHotpotPhoto") as Button
	match mode:
		MODE_TOGETHER:take.tooltip_text="和同桌的人一起入鏡。"+HOTPOT_PHOTO_TIP
		MODE_SOLO:take.tooltip_text="一個人也能拍：桌邊會有居民入鏡。"+HOTPOT_PHOTO_TIP
		_:take.tooltip_text="先走到渡口共餐桌旁，或在附近的座位坐下"
	take.disabled=mode==MODE_NONE
	row.get_node("FestivalHotpotAlbum").visible=saved

static func hotpot_take_photo(app) -> void:
	var snapshot:Dictionary=app.session.snapshot
	var mode:=hotpot_photo_mode(snapshot,str(app.session.own_id),Tasks.player(app))
	if mode==MODE_NONE:return
	app._close_modal()
	var table := World.COMMUNITY.table_cell(snapshot)
	var old_camera: Vector2 = app.view.camera
	var running: bool = app.view.is_processing()
	var view_size: Vector2 = app.get_viewport().get_visible_rect().size
	app.view.set_process(false)
	app.view.camera=(Vector2(table)+Vector2(0.5,0.5))*32.0-view_size/(app.view.view_zoom()*2.0)
	app.view.photo_guest=hotpot_guest_for(snapshot,mode)
	var saved:=await Tasks.capture_island_photo(app,hotpot_photo_path(app),0.72 if mode==MODE_SOLO else 1.0)
	app.view.photo_guest=""
	app.view.camera=old_camera
	app.view.set_process(running)
	app.view.queue_redraw()
	app._notice("火鍋合照已收在這台裝置裡。" if saved else "合照無法儲存，請再試一次。",saved)

static func hotpot_view_photo(app,back:Callable) -> void:
	show_wildlife_photo(app,hotpot_photo_path(app),"火鍋合照",back)

static func add_festival_dish(app,body:VBoxContainer,snapshot:Dictionary,person:Dictionary,table:Vector2i,near:bool,dish:String,node_name:String,claim_text:String)->void:
	var platter:Dictionary=snapshot.community.get(dish,{})
	var portions:=int(platter.get("portions",0))
	var item:String=World.COMMUNITY.DISHES[dish]
	var row:=HBoxContainer.new()
	body.add_child(row)
	row.add_child(Shell.picture(Art.icon(item),32))
	var status:=app.label("%s · 桌上 %d 份"%[World.NAMES[item],portions],15) as Label
	status.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	row.add_child(status)
	var claimed:=bool(platter.get("claimed_own",false))
	var serving:=portions==0
	var action:=("serve_" if serving else "claim_")+dish
	var caption:="上桌四份" if serving else ("已領取" if claimed else claim_text)
	var button:Button=app.button(caption,func():app.session.perform(action,table);app._close_modal())
	button.name=node_name
	button.disabled=not near or (int(person.get("inventory",{}).get(item,0))<World.COMMUNITY.HOTPOT_PORTIONS if serving else claimed)
	if not near:button.tooltip_text="先走到渡口共餐桌旁"
	row.add_child(button)

static func livestock_menu(app,id:String)->void:
	var spec:Dictionary=World.LIVESTOCK.ANIMALS[id]
	var snapshot:Dictionary=app.session.snapshot
	var state:Dictionary=snapshot.get("livestock",{}).get(id,World.LIVESTOCK.fresh())
	var inventory:Dictionary=Tasks.player(app).get("inventory",{})
	var body:VBoxContainer=app._open_modal(spec.name+"的飼料站")
	app.modal.set_meta("life_modal_layout","livestock_card")
	if id=="cow":app.modal.set_meta("cow_care",true)
	var scroll:=app.modal.find_child("ModalScroll",true,false) as ScrollContainer
	if scroll!=null:scroll.follow_focus=true
	if World.LIVESTOCK.adoption_required(id) and not World.LIVESTOCK.adopted(snapshot.get("livestock",{}),id):
		# D07: adoption comes first; no feed, milk or equipment controls until the cow is ours.
		var adopt_card:=Tasks.card(body)
		adopt_card.name="LivestockSummary"
		var adopt_head:=HBoxContainer.new()
		adopt_head.add_theme_constant_override("separation",12)
		adopt_card.add_child(adopt_head)
		var adopt_art:=Shell.picture(LivestockArt.texture(id,LivestockArt.state_for(state)),72)
		adopt_art.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
		adopt_head.add_child(adopt_art)
		var adopt_text:=VBoxContainer.new()
		adopt_text.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		adopt_text.add_theme_constant_override("separation",4)
		adopt_head.add_child(adopt_text)
		Tasks.line(app,adopt_text,"%s還在找一個家。領養後，牠會留在這座飼料站，全島玩家都能照料。"%spec.name,16)
		var fee:int=World.LIVESTOCK.ADOPTION_COST[id]
		var coins:=int(Tasks.player(app).get("coins",0))
		var adopt_hint:=Tasks.line(app,adopt_text,"鈴幣足夠，可以領養%s。"%spec.name if coins>=fee else "還差 %d 鈴幣才能領養，需要 %d 鈴幣。"%[fee-coins,fee],16)
		adopt_hint.name="LivestockHint"
		var adopt_actions:=_livestock_actions(adopt_card)
		var adopt:Button=app.button("領養%s · %d 鈴幣"%[spec.name,fee],func():app.session.perform("livestock_adopt",spec.cell,id);app._close_modal())
		adopt.name="LivestockAdopt"
		adopt.disabled=coins<fee
		if adopt.disabled:adopt.tooltip_text="需要 %d 鈴幣"%fee
		adopt_actions.add_child(adopt)
		adopt_actions.add_child(_livestock_back(app))
		_livestock_focus_later(app,body)
		return
	var card:=Tasks.card(body)
	card.name="LivestockSummary"
	var row:=HBoxContainer.new()
	row.add_theme_constant_override("separation",12)
	card.add_child(row)
	var portrait:=Shell.picture(World.LIVESTOCK.Duck.texture() if id=="duck" else LivestockArt.texture(id,LivestockArt.state_for(state)),72)
	portrait.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
	row.add_child(portrait)
	var summary_text:=VBoxContainer.new()
	summary_text.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	summary_text.add_theme_constant_override("separation",4)
	row.add_child(summary_text)
	var product:String=World.NAMES[spec.item]
	var summary_status:=Tasks.line(app,summary_text,"飼料 %d／%d · 待領%s %d 份"%[state.feed,World.LIVESTOCK.LIMIT,product,state.ready],18)
	summary_status.name="LivestockStatus"
	var summary_hint:=Tasks.line(app,summary_text,"",16)
	summary_hint.name="LivestockHint"
	var actions:=_livestock_actions(card)
	if id=="sheep" and int(Tasks.bond_view(app,"mianmian").get("stage",0))>=2:
		var corner:Button=app.button("雲朵羊的遮雨角落",Tasks.sheep_corner.bind(app))
		corner.name="SheepCorner"
		body.add_child(corner)
	add_animal_sketch(app,body,id,spec.cell)
	var lower:=Tasks.card(body)
	var details:=lower
	var status:="補充飼料後會開始生產。"
	if int(state.ready)>=World.LIVESTOCK.LIMIT:
		status="產物槽已滿，領取後會繼續生產。"
	elif float(state.next)>=0.0:
		var remaining:=maxi(0,ceili(float(state.next)-float(snapshot.get("time",0))))
		status="下次產出約 %d 遊戲小時後。"%ceili(float(remaining)*24.0/World.LIVESTOCK.DAY)
	var enclosed:=World.LIVESTOCK.pen_status(snapshot.get("objects",{}),id)
	var managed:bool=state.get("managed_pen",false)
	if managed and not enclosed:status="圈舍有缺口，已暫停生產。修好後會繼續。"
	Tasks.line(app,details,status,15)
	if id=="duck":Tasks.line(app,details,"花斑鴨會在河畔淺水游泳，鴨蛋在飼料站領取。",15)
	if id=="cow":
		var follow_status:=Tasks.line(app,details,"摸頭後，奶糖牛會在站旁慢慢跟幾步；牛奶仍在原飼料站領取。",15)
		follow_status.name="CowFollowStatus"
	Tasks.line(app,details,"親密度 %d／%d"%[int(state.get("bond",0)),World.LIVESTOCK.BOND_LIMIT],15)
	var personality:Dictionary=World.LIVESTOCK.PERSONALITIES[id]
	Tasks.line(app,details,"%s · %s"%[personality.traits,personality.favorite],15)
	var bonus:=int(state.get("bonus_progress",0))
	if int(state.get("bond",0))>=World.LIVESTOCK.BONUS_BOND:
		Tasks.line(app,details,"優良%s進度 %d／%d"%[product,bonus,World.LIVESTOCK.BONUS_INTERVAL],15)
	else:
		Tasks.line(app,details,"親密度達 %d 後，每 %d 次產出多得一份優良品。"%[World.LIVESTOCK.BONUS_BOND,World.LIVESTOCK.BONUS_INTERVAL],15)
	if int(state.get("ready_quality",0))>0:
		Tasks.line(app,details,"待領產物含優良%s %d 份。"%[product,int(state.ready_quality)],15)
	Tasks.line(app,lower,"圈舍已圍好，可由木門進出。" if enclosed else "在飼料站四周圍上木牆並留木門，可做成圈舍。",15)
	var collector:=World.LIVESTOCK.collector_cell(id)
	var box:Dictionary=snapshot.get("objects",{}).get(World.key(collector),{})
	var collector_unlocked:bool=snapshot.get("flower_nursery",{}).get("garden",{}).get("complete",false)
	if state.has("collector"):
		var equipment_row:=HBoxContainer.new()
		lower.add_child(equipment_row)
		var equipment:=Shell.picture(LivestockArt.collector_texture(int(state.collector),World.LIVESTOCK.COLLECTOR_CAPACITY),28)
		equipment.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
		equipment_row.add_child(equipment)
		Tasks.line(app,equipment_row,"畜牧收集器 · %s %d／%d"%[product,int(state.collector),World.LIVESTOCK.COLLECTOR_CAPACITY],15)
		if int(state.get("collector_quality",0))>0:
			Tasks.line(app,lower,"收集器內含優良品 %d 份。"%int(state.collector_quality),15)
		if int(state.collector)>=World.LIVESTOCK.COLLECTOR_CAPACITY:
			Tasks.line(app,lower,"收集器已滿，新的產物會暫留在飼料站。",15)
	elif box.get("type","")=="chest":
		Tasks.line(app,lower,"自動收集已啟用 · 到%s側共用箱取%s。"%[World.LIVESTOCK.collector_side(id),product],15)
	else:
		Tasks.line(app,lower,"在飼料站正%s方一格放共用箱，就能自動收集。"%World.LIVESTOCK.collector_side(id),15)
	var lower_actions:=HFlowContainer.new()
	lower_actions.add_theme_constant_override("h_separation",10)
	lower_actions.add_theme_constant_override("v_separation",8)
	lower.add_child(lower_actions)
	if id=="sheep":
		lower_actions.add_child(app.button("棉球兔的小窩",func():companion_menu(app)))
	if enclosed and not managed:
		lower_actions.add_child(app.button("登記為生產圈舍",func():app.session.perform("livestock_pen",spec.cell,id);app._close_modal()))
	var pet:Button=app.button("摸摸"+str(spec.name),func():app.session.perform("livestock_pet",spec.cell,id);app._close_modal())
	pet.name="LivestockPet"
	pet.disabled=float(snapshot.get("time",0))-float(state.get("last_pet",-World.LIVESTOCK.PET_INTERVAL))<World.LIVESTOCK.PET_INTERVAL
	var brush:Button=null
	if id=="sheep":
		app.modal.set_meta("sheep_brushing",true)
		brush=app.button("替雲朵羊梳毛",func():app.session.perform("livestock_brush",spec.cell,id);app._close_modal())
		brush.name="SheepBrush"
		brush.icon=preload("res://assets/livestock/grooming-brush.png")
		brush.expand_icon=true
		brush.custom_minimum_size.x=174
		brush.add_theme_constant_override("icon_max_width",32)
		brush.disabled=pet.disabled
		brush.tooltip_text="與摸摸共用照料間隔，增加親密度；不會直接產出羊毛。"
	var feed:Button=app.button("補充一份飼料",func():app.session.perform("livestock_feed",spec.cell,id);app._close_modal())
	feed.name="LivestockFeed"
	feed.icon=Art.icon("feed")
	feed.disabled=int(inventory.get("feed",0))<1 or int(state.feed)>=World.LIVESTOCK.LIMIT
	if feed.disabled:feed.tooltip_text="背包沒有飼料" if int(inventory.get("feed",0))<1 else "飼料槽已滿"
	var collect:Button=app.button("領取一份"+product,func():app.session.perform("livestock_collect",spec.cell,id);app._close_modal())
	collect.name="LivestockCollect"
	collect.icon=Art.icon(spec.item)
	collect.disabled=int(state.ready)<1
	if collect.disabled:collect.tooltip_text="還沒有可領取的%s"%product
	# Summary order: collect, feed, pet, brush (sheep), back.
	actions.add_child(collect)
	actions.add_child(feed)
	actions.add_child(pet)
	if brush!=null:actions.add_child(brush)
	actions.add_child(_livestock_back(app))
	var hint:="補充飼料後會開始生產。"
	var has_feed:=int(inventory.get("feed",0))>=1
	if int(state.ready)>=1:
		hint="%s可以領取了，現在有 %d 份。"%[product,int(state.ready)]
		if int(state.ready)>=World.LIVESTOCK.LIMIT:hint+="產物槽已滿，領取後會繼續生產。"
	elif int(state.feed)==0 and not has_feed:
		hint="沒有飼料。在小石灶用小麥 1、纖維 2 可做四份。"
	elif int(state.feed)==0:
		hint="請補充飼料，%s才會開始生產。"%spec.name
	elif managed and not enclosed:
		hint=status
	elif float(state.next)>=0.0:
		hint=status
		if int(state.feed)<World.LIVESTOCK.LIMIT:hint+="想多備一點可再補充飼料。"
		else:hint+="飼料槽已滿。"
	elif int(state.feed)>=World.LIVESTOCK.LIMIT:
		hint=status+"飼料槽已滿。"
	else:
		hint=status
	summary_hint.text=hint
	if state.has("collector"):
		var empty:Button=app.button("取出收集器產物",func():app.session.perform("livestock_empty",spec.cell,id);app._close_modal())
		empty.disabled=int(state.collector)==0
		lower_actions.add_child(empty)
	elif collector_unlocked:
		var cost_text:=PackedStringArray()
		for item:String in World.LIVESTOCK.COLLECTOR_COST:
			cost_text.append("%s %d"%[World.NAMES[item],World.LIVESTOCK.COLLECTOR_COST[item]])
		var install:Button=app.button("裝設收集器 · "+"、".join(cost_text),func():app.session.perform("livestock_install",spec.cell,id);app._close_modal())
		for item:String in World.LIVESTOCK.COLLECTOR_COST:
			if int(inventory.get(item,0))<int(World.LIVESTOCK.COLLECTOR_COST[item]):install.disabled=true
		lower_actions.add_child(install)
	_livestock_focus_later(app,body)

static func _livestock_actions(card:VBoxContainer) -> HFlowContainer:
	var actions:=HFlowContainer.new()
	actions.name="LivestockActions"
	actions.add_theme_constant_override("h_separation",10)
	actions.add_theme_constant_override("v_separation",8)
	card.add_child(actions)
	return actions

static func _livestock_back(app) -> Button:
	var back:Button=app.button("返回島上",func():app._close_modal())
	back.name="LivestockBack"
	return back

## Queued after main's deferred _focus_controller_menu (which would pick the first enabled button).
static func _livestock_focus_later(app,body:Control) -> void:
	var first:=func():
		if not is_instance_valid(body) or not body.is_inside_tree() or not app.controller_navigation:return
		var modal:Control=app.modal
		if not is_instance_valid(modal):return
		for n in ["LivestockCollect","LivestockFeed","LivestockAdopt","LivestockPet","SheepBrush","LivestockBack"]:
			var b:=modal.find_child(n,true,false) as Button
			if b!=null and b.is_visible_in_tree() and not b.disabled:
				b.grab_focus()
				var scroll:=modal.find_child("ModalScroll",true,false) as ScrollContainer
				if scroll!=null:scroll.ensure_control_visible(b)
				return
	(func():first.call_deferred()).call_deferred()

static func companion_menu(app,kind:="rabbit") -> void:
	var cat:=kind=="cat"
	var dog:=kind=="dog"
	var species=World.Dog if dog else (World.Cat if cat else World.Rabbit)
	var name:String=species.NAME
	var prefix:=kind+"_"
	var body:VBoxContainer=app._open_modal(name+"的小窩")
	var pet:Dictionary=Tasks.player(app).get(species.FIELD,{})
	var card:=Tasks.card(body)
	Tasks.add_icon(card,World.Dog.texture(pet.get("last_play")=="toy") if dog else (World.Cat.texture() if cat else World.Rabbit.texture(0.0,true)),48)
	Tasks.line(app,card,"活潑・忠心 · 喜歡叼著布玩具散步" if dog else ("好奇・慢熟 · 喜歡追毛線球" if cat else "膽小・黏人 · 喜歡輕柔的撫摸"),17)
	var sewn:=MianmianToyArt.choice(app.session.snapshot)
	var site:Vector2i=World.Cat.site(app.session.snapshot) if cat else World.LIVESTOCK.ANIMALS.sheep.cell
	if dog:site=World.Dog.SITE
	if pet.is_empty():
		Tasks.line(app,card,"小柴犬在牧場外等著一起去散步。" if dog else ("圍巾貓喜歡在老屋曬太陽，可以帶牠一起出門。" if cat else "牧場籃子裡有一隻棉球兔，可以帶牠一起出門。"),16)
		card.add_child(app.button("領養"+name,func():app.session.perform(prefix+"adopt",site);app._close_modal()))
		return
	var following:bool=pet.following
	var rest_place:="在牧場休息" if dog else ("在老屋休息" if cat else "在牧場的籃子裡休息")
	Tasks.line(app,card,"親密度 %d／%d · %s"%[int(pet.bond),World.Rabbit.MAX_BOND,"正在同行" if following else rest_place],16)
	card.add_child(app.button("回小窩休息" if following else "叫"+name+"同行",func():
		app.session.perform(prefix+("rest" if following else "follow"),site)
		app._close_modal()))
	card.add_child(app.button("打招呼" if cat else "摸摸"+name,func():app.session.perform(prefix+"pet",site);app._close_modal()))
	if cat:card.add_child(app.button(("拿棉棉縫的%s陪牠玩"%MianmianToyArt.label(sewn)) if not sewn.is_empty() else "一起玩毛線球",func():app.session.perform("cat_yarn",site);app._close_modal()))
	if dog:
		card.add_child(app.button(("拿棉棉縫的%s給小柴犬"%MianmianToyArt.label(sewn)) if not sewn.is_empty() else "給小柴犬布玩具",func():app.session.perform("dog_toy",site);app._close_modal()))
		if following:card.add_child(app.button("和小柴犬合照",dog_take_photo.bind(app)))
		if FileAccess.file_exists(dog_photo_path(app)):card.add_child(app.button("翻看柴犬合照",dog_view_photo.bind(app)))

static func deer_menu(app) -> void:
	var body:VBoxContainer=app._open_modal("風鈴樹下的來客")
	var card:=Tasks.card(body)
	Tasks.add_icon(card,World.Deer.texture(),72)
	Tasks.line(app,card,"安靜・親人 · 喜歡停在開花的風鈴樹旁",17)
	if Tasks.player(app).get("windbell_deer_seen",false):
		Tasks.line(app,card,"樹上小鈴響起時，風鈴鹿也會抬起頭。",16)
	else:
		Tasks.line(app,card,"風鈴鹿沿著燈光走到樹下，低頭嗅了嗅落在地上的花。",16)
		card.add_child(app.button("在樹旁停一會兒",func():
			app.session.perform(World.Deer.ACTION,World.Deer.site(app.session.snapshot))
			app._close_modal()))
	card.add_child(app.button("重看風鈴節尾聲",festival_story.bind(app,false,FESTIVAL_SCENES.size())))

static func seal_photo_path(app) -> String:
	return "user://shore-seal-%s.png"%str(app.session.own_id).sha256_text().left(24)

static func seal_menu(app) -> void:
	var body:VBoxContainer=app._open_modal("南岸的胖海豹")
	var snapshot:Dictionary=app.session.snapshot
	var now:=float(snapshot.time)
	var card:=Tasks.card(body)
	Tasks.add_icon(card,World.Seal.texture(),48)
	Tasks.line(app,card,"悠閒・怕吵 · 喜歡在退潮時曬太陽",17)
	if not World.Seal.present(now):
		Tasks.line(app,card,"漲潮時牠會游回外海。"+World.WANGAN_COAST.next_tide_text(now),16)
	elif not Tasks.player(app).get("seal_seen",false):
		Tasks.line(app,card,"牠趴在沙灘上。靠近岸邊，靜靜看看牠。",16)
		card.add_child(app.button("觀察胖海豹",func():
			app.session.perform(World.Seal.ACTION,World.Seal.SITE)
			app._close_modal()))
	else:
		Tasks.line(app,card,"胖海豹還在曬太陽，可以站在岸邊合照。",16)
		card.add_child(app.button("和胖海豹合照",seal_take_photo.bind(app)))
	if FileAccess.file_exists(seal_photo_path(app)):
		card.add_child(app.button("翻看海豹合照",show_wildlife_photo.bind(app,seal_photo_path(app),"南岸合照",seal_menu.bind(app))))

static func seal_take_photo(app) -> void:
	var snapshot:Dictionary=app.session.snapshot
	var player:=Tasks.player(app)
	var nearby:=Vector2(float(player.get("x",-100)),float(player.get("y",-100))).distance_to(Vector2(World.Seal.SITE)+Vector2(0.5,0.5))<=3.2
	if snapshot.get("region_id","home")!="home" or not nearby or not player.get("seal_seen",false) or not World.Seal.present(float(snapshot.time)):
		app._notice("退潮時到南岸，才能和胖海豹合照。",false)
		return
	app._close_modal()
	var saved:=await Tasks.capture_island_photo(app,seal_photo_path(app))
	app._notice("合照已收進胖海豹的觀察卡。" if saved else "合照無法儲存，請再試一次。",saved)

static func squirrel_menu(app) -> void:
	var body:VBoxContainer=app._open_modal("林邊的橡果松鼠")
	var viewer:=Tasks.player(app)
	var now:=float(app.session.snapshot.time)
	var card:=Tasks.card(body)
	Tasks.add_icon(card,World.Squirrel.texture(),48)
	Tasks.line(app,card,"靈巧・謹慎 · 喜歡收集橡果",17)
	if not World.Squirrel.present(now):
		Tasks.line(app,card,"牠會在 08:00–18:00 到林邊活動。",16)
		return
	var inventory:Dictionary=viewer.get("inventory",{})
	var observed:=World.Squirrel.observed(viewer,now)
	var observe:Button=app.button("今天已撿過橡果" if observed else "觀察松鼠",func():
		app.session.perform("squirrel_observe",World.Squirrel.SITE)
		app._close_modal())
	observe.disabled=observed
	card.add_child(observe)
	var nuts:=int(inventory.get(World.Squirrel.ACORN,0))
	Tasks.material_progress(app,card,World.Squirrel.ACORN,nuts,World.Squirrel.COST)
	var exchange:Button=app.button("換橡果掛飾",func():
		app.session.perform("squirrel_exchange",World.Squirrel.SITE)
		app._close_modal())
	exchange.icon=World.Squirrel.texture(World.Squirrel.KIT)
	exchange.disabled=nuts<World.Squirrel.COST
	card.add_child(exchange)
	Tasks.line(app,card,"在建造選單的家具頁可擺放掛飾。",15)

static func hedgehog_menu(app) -> void:
	var body:VBoxContainer=app._open_modal("庭院的蘑菇刺蝟")
	var snapshot:Dictionary=app.session.snapshot
	var viewer:=Tasks.player(app)
	var status:=World.Hedgehog.phase(viewer,float(snapshot.time))
	var card:=Tasks.card(body)
	Tasks.add_icon(card,World.Hedgehog.texture(false) if status in ["visiting","visited"] else Art.icon("radish"),48)
	Tasks.line(app,card,"膽小・貪吃 · 喜歡安靜地吃蘿蔔",17)
	var site:=World.Hedgehog.site(snapshot)
	match status:
		"empty":
			Tasks.line(app,card,"留一顆普通奶白蘿蔔，隔天 06:00–11:00 可以來觀察。",16)
			var button:Button=app.button("留一顆奶白蘿蔔",func():
				app.session.perform("hedgehog_leave_food",site)
				app._close_modal())
			button.disabled=int(viewer.get("inventory",{}).get("radish",0))<1
			card.add_child(button)
		"waiting":Tasks.line(app,card,"盤裡已有蘿蔔，明早 06:00 後再來看看。" if int(viewer.hedgehog_visit_day)>int(World.WEATHER.day_index(float(snapshot.time))) else "盤裡已有蘿蔔，今天 06:00 後再來看看。",16)
		"visiting":
			Tasks.line(app,card,"牠來了。蹲在旁邊看，牠就會慢慢放鬆。",16)
			card.add_child(app.button("靜靜觀察",func():app.session.perform("hedgehog_observe",site);app._close_modal()))
		"visited":
			var napping:=World.Hedgehog.nap_cell(snapshot,viewer)!=World.Hedgehog.NO_BASKET
			Tasks.line(app,card,"牠在附近的午睡籃打盹，11:00 會回林邊。" if napping else "今天已經觀察過牠。牠會在 11:00 回林邊。",16)
	if viewer.has("hedgehog_observed_day"):
		Tasks.line(app,card,"上次觀察 · 第 %d 日"%[int(viewer.hedgehog_observed_day)+1],15)

static func fox_menu(app) -> void:
	var body:VBoxContainer=app._open_modal("葉耳狐的足印小徑")
	var player:=Tasks.player(app)
	var pet:Dictionary=player.get(World.Fox.FIELD,{})
	var card:=Tasks.card(body)
	Tasks.add_icon(card,World.Fox.texture(),48)
	Tasks.line(app,card,"機警・好奇 · 喜歡找出採集線索",17)
	var choices:Array=[]
	if pet.is_empty():
		var tracks:=int(player.get("fox_tracks",0))
		if tracks==0:
			Tasks.line(app,card,"葉耳狐停在竹澗旁，像是在等你跟上牠。",16)
			choices.append(["沿著足印走","fox_track"])
		elif tracks==7:
			Tasks.line(app,card,"兩處足印都記下了。葉耳狐願意一起出門。",16)
			choices.append(["領養葉耳狐","fox_adopt"])
		else:
			Tasks.line(app,card,"到西北側茶圃旁與東南側溪岸找足印，走近按互動鍵記下。",16)
			Tasks.line(app,card,"已記錄 %d／2 處"%[int((tracks&2)!=0)+int((tracks&4)!=0)],15)
	else:
		var following:bool=pet.following
		Tasks.line(app,card,"親密度 %d／%d · %s"%[int(pet.bond),World.Rabbit.MAX_BOND,
			"正在同行" if following else "在霧竹溪谷休息"],16)
		choices.append(["回溪谷休息" if following else "叫葉耳狐同行","fox_rest" if following else "fox_follow"])
		choices.append(["摸摸葉耳狐","fox_pet"])
		var snapshot:Dictionary=app.session.snapshot
		if following and snapshot.get("region_id","home")=="home":
			choices.append(["尋找採集線索","fox_hint"])
			var clues:=World.Fox.visible_clues(World,snapshot,player)
			if not clues.is_empty():
				if clues.has(World.SEAWEED_CELL):Tasks.line(app,card,"海苔 · 望安南岸，沿河往南走到岸邊。",16)
				if clues.has(World.WANGAN_COAST.SHELL_CELL):Tasks.line(app,card,"潮紋貝殼 · 望安南岸沙灘，退潮時可撿。",16)
				card.add_child(app.button("在島嶼地圖查看",app._map_menu))
	for choice:Array in choices:
		card.add_child(app.button(choice[0],func():app.session.perform(choice[1],World.Fox.SITE);app._close_modal()))

static func dog_photo_path(app) -> String:
	return "user://companion-dog-%s.png"%str(app.session.own_id).sha256_text().left(24)

static func dog_take_photo(app) -> void:
	if not Tasks.player(app).get(World.Dog.FIELD,{}).get("following",false):return
	app._close_modal()
	var saved:=await Tasks.capture_island_photo(app,dog_photo_path(app))
	app._notice("合照已收進小柴犬的小窩。" if saved else "合照無法儲存，請再試一次。",saved)

static func dog_view_photo(app) -> void:
	show_wildlife_photo(app,dog_photo_path(app),"柴犬合照",func():companion_menu(app,"dog"))

static func show_wildlife_photo(app,path:String,title:String,back:Callable) -> void:
	var image:=Image.load_from_file(path)
	if image==null or image.is_empty():
		app._notice("找不到這張合照。",false)
		return
	var body:VBoxContainer=app._open_modal(title)
	var photo:=TextureRect.new()
	photo.texture=ImageTexture.create_from_image(image)
	photo.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	photo.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	photo.custom_minimum_size.y=270
	body.add_child(photo)
	body.add_child(app.button("回上一頁",back))

static func animal_menu(app) -> void:
	var body: VBoxContainer = app._open_modal("糯米雞的小小日常")
	app.modal.set_meta("life_modal_layout", "animal_card")
	var scroll:=app.modal.find_child("ModalScroll",true,false) as ScrollContainer
	if scroll!=null:scroll.follow_focus=true
	if is_instance_valid(app.modal_feedback):app.modal_feedback.text="B／Esc 回到島上"
	var shell:Container=scroll.get_parent() as Container if scroll!=null else body
	var status_card:=Tasks.card(shell)
	if scroll!=null:shell.move_child(status_card.get_parent(),scroll.get_index())
	_build_chicken_status(app,status_card)
	_fill_animal_card(app,body)
	# Queued after main's deferred _focus_controller_menu (which would pick the pet button).
	var first:=func():
		if is_instance_valid(body) and body.is_inside_tree():_chicken_focus(app,"")
	(func():first.call_deferred()).call_deferred()

static func _chicken_view(app) -> Dictionary:
	var s:Dictionary=app.session.snapshot
	var animal:Dictionary=s.get("animal",{})
	var inv:Dictionary=Tasks.player(app).get("inventory",{})
	var now:=float(s.get("time",0.0))
	var due:=float(animal.get("egg_ready",-1))
	var basket:=int(animal.get("basket_eggs",0))
	var holder:=str(World.CHICKEN_CUDDLE.holder(s))
	var feed:=int(inv.get("feed",0))
	var pet_wait:float=float(World.CHICKEN_CUDDLE.COOLDOWN)-(now-float(animal.get("last_pet",-30)))
	return {"animal":animal,"now":now,"due":due,"basket":basket,"holder":holder,"feed":feed,"egg":int(inv.get("egg",0)),
		"has_basket":animal.has("basket_eggs"),"kit":int(inv.get("egg_basket",0)),
		"can_feed":basket<World.EGG_BASKET_CAPACITY and due<0.0 and feed>=1,
		"can_egg":basket>0 or (due>=0.0 and now>=due),"can_pet":pet_wait<=0.0}

static func _chicken_hint(v:Dictionary) -> String:
	if int(v.basket)>=World.EGG_BASKET_CAPACITY:return "收集籃已滿，先收蛋再餵食。"
	if bool(v.can_egg):return "雞蛋準備好了，選「收取雞蛋」即可領回。" if int(v.basket)==0 else "收集籃裡有雞蛋，可以先收蛋。"
	if float(v.due)>=0.0:return "糯米雞吃飽了。可以先去忙，回來再收蛋。"
	if int(v.feed)<1:return "沒有飼料。在小石灶用小麥 1、纖維 2 可做四份。"
	return "餵食後約一分鐘就能收蛋。"

static func _chicken_progress(v:Dictionary) -> float:
	var due:=float(v.due)
	if due<0.0:return 1.0 if int(v.basket)>0 else 0.0
	if float(v.now)>=due:return 1.0
	return clampf((float(v.now)-(due-World.CHICKEN_EGG_SECONDS))/World.CHICKEN_EGG_SECONDS,0.0,1.0)

static func _chicken_locked(app) -> bool:
	return is_instance_valid(app.modal) and int(app.modal.get_meta("chicken_lock_until",0))>Time.get_ticks_msec()

static func _build_chicken_status(app,card:VBoxContainer) -> void:
	var header:=HBoxContainer.new()
	header.add_theme_constant_override("separation",12)
	card.add_child(header)
	Tasks.add_icon(header,sketch_icon("chicken"),64)
	var status_box:=VBoxContainer.new()
	status_box.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	status_box.add_theme_constant_override("separation",4)
	header.add_child(status_box)
	var status:=Tasks.line(app,status_box,"",20)
	status.name="ChickenStatus"
	var bar:=ProgressBar.new()
	bar.name="ChickenReadiness"
	bar.show_percentage=false
	bar.min_value=0.0
	bar.max_value=1.0
	bar.step=0.0
	bar.custom_minimum_size=Vector2(0,22)
	bar.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	status_box.add_child(bar)
	var stock:=Tasks.line(app,status_box,"",18)
	stock.name="ChickenFeedStock"
	var hint:=Tasks.line(app,card,"",17)
	hint.name="ChickenHint"

static func _update_chicken_status(modal:Control,v:Dictionary) -> void:
	(modal.find_child("ChickenStatus",true,false) as Label).text=World.chicken_status(v.animal,float(v.now))
	(modal.find_child("ChickenReadiness",true,false) as ProgressBar).value=_chicken_progress(v)
	(modal.find_child("ChickenFeedStock",true,false) as Label).text="背包飼料 %d 份 · 雞蛋 %d 顆"%[int(v.feed),int(v.egg)]
	(modal.find_child("ChickenHint",true,false) as Label).text=_chicken_hint(v)

static func _fill_animal_card(app,body:VBoxContainer) -> void:
	var v:=_chicken_view(app)
	app.modal.set_meta("chicken_sig",_chicken_signature(v))
	_update_chicken_status(app.modal,v)
	var animal:Dictionary=v.animal
	add_animal_sketch(app,body,"chicken",World.CHICKEN_CELL)
	var card:=Tasks.card(body)
	var actions := HFlowContainer.new()
	actions.add_theme_constant_override("h_separation",10)
	actions.add_theme_constant_override("v_separation",8)
	card.add_child(actions)
	var feed_button:=_chicken_button(app,actions,"ChickenFeed","餵一份飼料","feed",bool(v.can_feed))
	feed_button.icon=Art.icon("feed")
	var egg_button:=_chicken_button(app,actions,"ChickenEgg","從收集籃收蛋" if int(v.basket)>0 else "收取雞蛋","egg",bool(v.can_egg))
	egg_button.icon=Art.icon("egg")
	_chicken_button(app,actions,"ChickenPet","摸摸糯米雞","pet",bool(v.can_pet))
	add_chicken_cuddle(app,actions)
	var back:Button=app.button("回到島上",func():
		if _chicken_locked(app):return
		app._close_modal())
	back.name="ChickenBack"
	actions.add_child(back)
	var personality:Dictionary=World.LIVESTOCK.PERSONALITIES.chicken
	Tasks.line(app,card,"%s · %s"%[personality.traits,personality.favorite],15)
	Tasks.line(app,card,"餵食後，糯米雞會跟著飼料桶走幾步。",15)
	Tasks.line(app,card,"親密度 %d"%int(animal.get("bond",0)),15)
	if int(animal.get("bond",0))>=World.LIVESTOCK.BONUS_BOND:
		Tasks.line(app,card,"優良雞蛋進度 %d／%d"%[int(animal.get("bonus_progress",0)),World.LIVESTOCK.BONUS_INTERVAL],15)
	if bool(v.has_basket):
		Tasks.material_progress(app, card, "egg", int(animal.basket_eggs), World.EGG_BASKET_CAPACITY)
		if int(animal.get("basket_eggs_quality",0))>0:
			Tasks.line(app,card,"收集籃內含優良雞蛋 %d 顆。"%int(animal.basket_eggs_quality),15)
	else:
		var install:Button=app.button("裝設收集籃",func():app.session.perform("install_egg_basket",World.CHICKEN_CELL);app._close_modal())
		install.name="ChickenBasketInstall"
		install.disabled=int(v.kit)<1
		card.add_child(install)
		Tasks.line(app, card, "在工作台用木材 8、纖維 6 製作收集籃。",15)
	Tasks.line(app, body, "沒餵食只會暫停產蛋，糯米雞不會餓死，也不會因離線討厭你。", 15)

static func _chicken_button(app,parent:Container,node_name:String,text:String,action:String,enabled:bool) -> Button:
	var button:Button=app.button(text,func():_chicken_act(app,action,node_name))
	button.name=node_name
	button.disabled=not enabled
	parent.add_child(button)
	return button

static func _chicken_act(app,action:String,node_name:String) -> void:
	var modal:Control=app.modal
	if not is_instance_valid(modal) or _chicken_locked(app):return
	modal.set_meta("chicken_lock_until",Time.get_ticks_msec()+400)
	modal.set_meta("chicken_pending",action)
	modal.set_meta("chicken_after_focus",node_name)
	for n in ["ChickenFeed","ChickenEgg","ChickenPet","ChickenHug","ChickenRelease","ChickenBasketInstall","ChickenBack"]:
		var b:=modal.find_child(n,true,false) as Button
		if b!=null:b.disabled=true
	app.session.perform(action,World.CHICKEN_CELL)
	# A refused action may not change the snapshot; make sure the card re-enables.
	app.get_tree().create_timer(0.45).timeout.connect(func():refresh_animal_card(app,true))

static func _chicken_focus(app,preferred:String) -> void:
	var modal:Control=app.modal
	if not is_instance_valid(modal):return
	var names:Array=[]
	if preferred!="":names.append(preferred)
	else:names.append_array(["ChickenEgg","ChickenFeed"])
	names.append("ChickenBack")
	for n in names:
		var b:=modal.find_child(n,true,false) as Button
		if b!=null and b.is_visible_in_tree() and not b.disabled:
			b.grab_focus()
			var scroll:=modal.find_child("ModalScroll",true,false) as ScrollContainer
			if scroll!=null:scroll.ensure_control_visible(b)
			return

static func _chicken_signature(v:Dictionary) -> Array:
	var animal:Dictionary=v.animal
	return [v.feed,v.egg,v.basket,animal.get("basket_eggs_quality",0),v.due,v.has_basket,v.kit,v.holder,
		v.can_pet,v.can_egg,animal.get("bond",0),animal.get("bonus_progress",0),animal.get("last_pet",-30)]

## Called from main._state_changed. Rebuilds the card only when enablement-relevant state changed.
static func refresh_animal_card(app,force:=false) -> void:
	if not is_instance_valid(app.modal) or str(app.modal.get_meta("life_modal_layout",""))!="animal_card" or not app.village_art_preview:return
	var modal:Control=app.modal
	var content:=modal.find_child("ModalContent",true,false) as VBoxContainer
	if content==null:return
	var v:=_chicken_view(app)
	var pending:=str(modal.get_meta("chicken_pending","")) != ""
	var changed:bool=_chicken_signature(v)!=modal.get_meta("chicken_sig",[])
	if not changed and not (pending and force):
		_update_chicken_status(modal,v)
		return
	if changed and not pending and bool(v.can_egg) and is_instance_valid(app.modal_feedback):
		app.modal_feedback.text="B／Esc 回到島上"
		app.modal_feedback.remove_theme_color_override("font_color")
	var scroll:=modal.find_child("ModalScroll",true,false) as ScrollContainer
	var scroll_y:=scroll.scroll_vertical if scroll!=null else 0
	var preferred:=str(modal.get_meta("chicken_after_focus","")) if pending else ""
	if not pending:
		var held:Control=app.get_viewport().gui_get_focus_owner()
		if is_instance_valid(held) and content.is_ancestor_of(held):preferred=str(held.name)
	for child in content.get_children():
		content.remove_child(child)
		child.queue_free()
	_fill_animal_card(app,content)
	modal.set_meta("chicken_pending","")
	if preferred!="":
		var keep:=content.find_child(preferred,true,false) as Button
		if keep==null or keep.disabled:preferred="ChickenBack"
	if preferred=="":preferred="ChickenBack"
	var restore:=func():
		if not is_instance_valid(modal) or app.modal!=modal:return
		if is_instance_valid(scroll):scroll.scroll_vertical=scroll_y
		_chicken_focus(app,preferred)
	restore.call_deferred()

static func add_chicken_cuddle(app,parent:Container)->void:
	var care:=World.CHICKEN_CUDDLE
	var s:Dictionary=app.session.snapshot
	var actor:=care.holder(s)
	var holding:bool=actor==app.session.own_id
	var button:Button=app.button("讓糯米雞回雞圈" if holding else "輕輕抱抱糯米雞",func():
		app.gather_hold.clear()
		app.session.perform(care.RELEASE if holding else care.ACTION,World.CHICKEN_CELL)
		app._close_modal())
	button.name="ChickenRelease" if holding else "ChickenHug"
	button.icon=sketch_icon("chicken")
	button.expand_icon=true
	button.add_theme_constant_override("icon_max_width",32)
	button.disabled=not holding and (not actor.is_empty() or float(s.get("time",0))-float(s.get("animal",{}).get("last_pet",-30))<care.COOLDOWN)
	button.tooltip_text="抱著散步八秒，或按互動鍵提早送回雞圈；與摸摸共用照料間隔，不占背包、不增加產蛋。"
	parent.add_child(button)

## T055 order board. Reads the self-only `order_board` snapshot built by
## World.order_board (Session never sends other players' books). Falls back to
## a local estimate (no greenhouse/stations) only if a snapshot lacks it.
static func order_board_view(app,channel:="village") -> Dictionary:
	var snapshot: Dictionary = app.session.snapshot
	var view: Variant = snapshot.get("order_board" if channel=="village" else channel+"_order_board")
	if view is Dictionary and (view as Dictionary).get("rows") is Array:return view
	var now := float(snapshot.get("time", 0.0))
	var ctx := World.ORDER_CATALOG.make_context(World.ORDER_CATALOG.day_of(now), snapshot.get("board", false) == true,
		false, [], World.CROP_SEASONS)
	ctx.time=now
	ctx.channel=channel
	ctx.star_shore=snapshot.get("wangan_star_walk",false)
	return World.ORDER_CATALOG.snapshot(Tasks.player(app).get("orders", {}), now, ctx)

static func order_status_text(row: Dictionary) -> String:
	match str(row.get("status", "")):
		"active":
			# One world day is Village.DAY (1440 s) = 24 world hours of 60 s.
			var hours := ceili(float(row.get("remaining", 0.0)) / 60.0)
			return "已接單 · 剩 %d 日 %d 時" % [floori(hours / 24.0), hours % 24]
		"done":return "✓ 今日已完成"
		"open":return "可接單 · %d 個世界日內交貨" % World.ORDER_CATALOG.DEADLINE_DAYS
	var missing: Array = row.get("missing", [])
	if missing.is_empty():return "今日未派發"
	return "期限內難以備齊「%s」" % "、".join(PackedStringArray(missing.map(func(item): return str(World.NAMES.get(item, item)))))

static func orders_menu(app,channel:="village",from_journal:=false) -> void:
	var destination:Dictionary=World.ORDER_BOARDS[channel]
	var body: VBoxContainer = app._open_modal(destination.title)
	app.modal.set_meta("life_modal_layout", "orders_board")
	var view := order_board_view(app,channel)
	var delivery_cell:Vector2i=destination.cell
	var send:=func(action:String,id:String):
		app.session.perform(action,delivery_cell,id)
		if from_journal:app.OrderJournal.open(app)
		else:app._close_modal()
	var inventory: Dictionary = Tasks.player(app).get("inventory", {})
	Tasks.line(app, body, "第 %d 日 · 接單後 %d 個世界日內交貨；過期只會取消，材料留在背包、不扣鈴幣。無人在線時期限暫停。" %
		[int(view.get("day", 0)) + 1, int(view.get("deadline_days", World.ORDER_CATALOG.DEADLINE_DAYS))], 15)
	var expired: Array = view.get("expired", [])
	if not expired.is_empty():
		Tasks.line(app, body, "已過期取消：" + "、".join(PackedStringArray(expired.map(func(id): return str(World.ORDER_CATALOG.find(str(id)).get("name", id))))), 15)
	var board := GridContainer.new()
	board.columns = 1 if channel=="lanyang" else 2
	board.add_theme_constant_override("h_separation", 12)
	body.add_child(board)
	var orders:Array=view.get("rows",[])
	var active_orders:=orders.filter(func(order):return order.get("status")=="active")
	var other_orders:=orders.filter(func(order):return order.get("status")!="active")
	for order: Dictionary in active_orders+other_orders:
		var id: String = str(order.id)
		var status: String = str(order.get("status", "unavailable"))
		var paper := Tasks.card(board)
		paper.add_theme_constant_override("separation",5)
		if channel=="dock":paper.name="DockOrder_"+id
		paper.get_parent().size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var header:=HBoxContainer.new()
		header.add_theme_constant_override("separation",12)
		paper.add_child(header)
		Tasks.add_icon(header,Art.icon(order.items.keys()[0]),40)
		var copy:=VBoxContainer.new()
		copy.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		copy.alignment=BoxContainer.ALIGNMENT_CENTER
		header.add_child(copy)
		Tasks.line(app,copy,order.name,18)
		if channel=="lanyang":
			Tasks.line(app,copy,"星禾想留一袋新米給渡口的廚房。在小栗的種子攤買稻種，夏秋到蘭陽水圳旁的水田種植，收成後交給星禾。",15)
		var enough := true
		for item in order.items:
			var have := int(inventory.get(item, 0))
			var need := int(order.items[item])
			enough = enough and have >= need
			var row := HBoxContainer.new()
			paper.add_child(row)
			Tasks.add_icon(row, Art.icon(item), 22)
			Tasks.line(app, row, "%s %d／%d" % [World.NAMES[item], have, need], 15)
		var availability:="等到適合播種的時節，或備妥兩份稻米後再接單。" if channel=="lanyang" and status=="unavailable" else order_status_text(order)
		Tasks.line(app,paper,availability,14)
		var spacer := Control.new()
		spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
		paper.add_child(spacer)
		var footer := HBoxContainer.new()
		paper.add_child(footer)
		Tasks.line(app, footer, "%d 鈴幣" % order.coins, 15)
		if status in ["open", "active"]:
			var callback:=accept_order.bind(app,channel,id,delivery_cell,from_journal) if status=="open" else send.bind("order_cancel",id)
			var toggle: Button = app.button("接單" if status == "open" else "取消",callback)
			toggle.name = "OrderAccept" if status == "open" else "OrderCancel"
			footer.add_child(toggle)
		if status=="active":
			var submit: Button = app.button("交件" if enough else "材料不足",send.bind("order",id))
			submit.name = "OrderDeliver"
			submit.disabled = not enough
			footer.add_child(submit)
	if from_journal:body.add_child(app.button("返回訂單簿",app.OrderJournal.open.bind(app)))
	elif channel=="lanyang":body.add_child(app.button("返回星禾的水圳手記",app._gardener_menu))

static func accept_order(app,channel:String,id:String,cell:Vector2i,from_journal:bool)->void:
	var panel:Control=app.modal
	if panel.has_meta("accepting_order"):return
	var sequence:int=app.session.counter+1
	panel.set_meta("accepting_order",{"id":id,"channel":channel,"sequence":sequence,"from_journal":from_journal})
	for button:Button in panel.find_children("OrderAccept","Button",true,false):button.disabled=true
	app.session.perform("order_accept",cell,id)
	if not is_instance_valid(panel) or panel!=app.modal or not panel.has_meta("accepting_order"):return
	var timer:=Timer.new()
	timer.one_shot=true
	panel.add_child(timer)
	timer.timeout.connect(func():
		if int(panel.get_meta("accepting_order",{}).get("sequence",0))==sequence:clear_order_accept(panel)
		timer.queue_free())
	timer.start(4.0)

static func refresh_order_accept(app)->void:
	if not is_instance_valid(app.modal):return
	var pending:Dictionary=app.modal.get_meta("accepting_order",{})
	if pending.is_empty():return
	var board:=order_board_view(app,pending.channel)
	for order:Dictionary in board.get("rows",[]):
		if order.id==pending.id and order.get("status")=="active":
			orders_menu(app,pending.channel,pending.from_journal)
			return

static func reject_order_accept(app,sequence:int)->void:
	if not is_instance_valid(app.modal):return
	if int(app.modal.get_meta("accepting_order",{}).get("sequence",0))==sequence:
		clear_order_accept(app.modal)

static func clear_order_accept(panel:Control)->void:
	panel.remove_meta("accepting_order")
	for button:Button in panel.find_children("OrderAccept","Button",true,false):button.disabled=false
