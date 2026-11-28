extends RefCounted

const DragonBankArt=preload("res://scripts/dragon_boat_riverbank_art.gd")

# Display-only atlas mapping. World.NAMES and stored inventory IDs are unchanged.
const IDS:=["wood","stone","fiber","radish","lettuce","wheat",
	"radish_seed","lettuce_seed","wheat_seed","carp","minnow","redfish",
	"loach","egg","feed","soup","bread","sapling",
	"carrot","potato","tomato","carrot_seed","potato_seed","tomato_seed",
	"salad","baked_potato","grilled_fish","carrot_soup","backpack","coins"]
const PATH:="res://assets/ui-inventory/items.png"
const FIELD_CROP_ATLAS="res://assets/ui-inventory/field-crops.png"
const FIELD_CROP_IDS:=["cotton","sweet_corn","strawberry","star_mushroom",
	"cotton_seed","sweet_corn_seed","strawberry_seed","star_mushroom_seed",
	"cabbage","cauliflower","sugar_beet","ginger",
	"cabbage_seed","cauliflower_seed","sugar_beet_seed","ginger_seed",
	"cucumber","rice","sweet_potato","eggplant",
	"cucumber_seed","rice_seed","sweet_potato_seed","eggplant_seed",
	"watermelon","mist_tea","watermelon_seed","mist_tea_seed",
	"cucumber_salad","eggplant_rice","roasted_sweet_potato","mist_tea_brew"]
const Squirrel=preload("res://scripts/woodland_squirrel.gd")
const Duck=preload("res://scripts/river_duck.gd")
static var cache:Dictionary={}

static func icon(id:String) -> Texture2D:
	if id in DragonBankArt.ITEM_IDS:return DragonBankArt.icon(id)
	if id in [Squirrel.ACORN,Squirrel.KIT]:return Squirrel.texture(id)
	if id.begins_with("quality_"):return icon(id.trim_prefix("quality_"))
	if id==Duck.EGG:return Duck.texture(true)
	var crop_index:=FIELD_CROP_IDS.find(id)
	if crop_index>=0:return atlas_icon(id,FIELD_CROP_ATLAS,crop_index,4)
	match id:
		"xiaoli_memorial_scale":return preload("res://scripts/xiaoli_shop_art.gd").scale_texture()
		"festival_memorial_bell":return preload("res://assets/ui-inventory/memorial-bell-copper.png")
		"iron_ore":return preload("res://assets/ui-inventory/iron-ore.png")
		"large_sprinkler":return preload("res://assets/automation/large-sprinkler-icon.png")
		"animal_collector_kit":return preload("res://assets/automation/animal-collector-kit.png")
		"field_sprinkler_kit":return preload("res://assets/automation/field-sprinkler-kit.png")
		"medium_sprinkler_kit":return preload("res://assets/automation/medium-sprinkler-kit.png")
		"large_sprinkler_kit":return preload("res://assets/automation/large-sprinkler-kit.png")
		"orange_dye":return preload("res://assets/bakery/orange-dye.png")
		"fired_brick":return preload("res://assets/bakery/fired-brick.png")
		"roof_tile":return preload("res://scripts/terracotta_roof_art.gd").tile_icon()
		"woodwork_parts":return preload("res://assets/automation/woodwork-parts.png")
		"iron_ingot":return preload("res://assets/ui-inventory/iron-ingot.png")
		"copper_ingot":return preload("res://assets/ui-inventory/copper-ingot.png")
		"copper_pick":return preload("res://assets/ui-inventory/copper-pick.png")
		"iron_pick":return preload("res://assets/ui-inventory/iron-pick.png")
		"precision_pick":return preload("res://assets/ui-inventory/precision-pick.png")
		"copper_axe":return preload("res://assets/ui-inventory/copper-axe.png")
		"iron_axe":return preload("res://assets/ui-inventory/iron-axe.png")
		"precision_axe":return preload("res://assets/ui-inventory/precision-axe.png")
		"copper_hoe":return preload("res://assets/ui-inventory/copper-hoe.png")
		"iron_hoe":return preload("res://assets/ui-inventory/iron-hoe.png")
		"precision_hoe":return preload("res://assets/ui-inventory/precision-hoe.png")
		"copper_can":return preload("res://assets/ui-inventory/copper-can.png")
		"iron_can":return preload("res://assets/ui-inventory/iron-can.png")
		"precision_can":return preload("res://assets/ui-inventory/precision-can.png")
		"copper_rod":return preload("res://assets/ui-inventory/copper-rod.png")
		"iron_rod":return preload("res://assets/ui-inventory/iron-rod.png")
		"precision_rod":return preload("res://assets/ui-inventory/precision-rod.png")
		"copper_seed_pouch":return preload("res://assets/ui-inventory/copper-seed-pouch.png")
		"iron_seed_pouch":return preload("res://assets/ui-inventory/iron-seed-pouch.png")
		"precision_seed_pouch":return preload("res://assets/ui-inventory/precision-seed-pouch.png")
		"copper_sickle":return preload("res://assets/ui-inventory/copper-sickle.png")
		"iron_sickle":return preload("res://assets/ui-inventory/iron-sickle.png")
		"precision_sickle":return preload("res://assets/ui-inventory/precision-sickle.png")
		"hardwood":return preload("res://assets/ui-inventory/hardwood.png")
		"bamboo":return preload("res://assets/ui-inventory/bamboo-bundle.png")
		"egg_basket":return preload("res://scripts/salt_revisit_art.gd").empty_basket_texture()
		"rope":return preload("res://assets/ui-inventory/rope.png")
		"flower_pot":return preload("res://assets/ui-inventory/flower-pot.png")
		"paper_tea_lamp":return preload("res://assets/ui-life/paper-tea-lamp.png")
		"cotton_cloth":return preload("res://assets/ui-inventory/cotton-cloth.png")
		"wool_cloth":return preload("res://assets/ui-inventory/wool-cloth.png")
		"milk":return preload("res://assets/ui-inventory/fresh-milk.png")
		"wool":return preload("res://assets/ui-inventory/sheep-wool.png")
		"watermelon_platter":return preload("res://assets/ui-inventory/summer-watermelon-platter.png")
		"corn_chowder":return chowder_icon()
		"tea_pudding":return preload("res://assets/ui-inventory/tea-pudding.png")
		"seaweed":return preload("res://assets/ui-inventory/shore-seaweed.png")
		"shell_bottle_scallop":return preload("res://assets/ui-inventory/shell-bottle-scallop.png")
		"shell_bottle_conch":return preload("res://assets/ui-inventory/shell-bottle-conch.png")
		"shell_bottle_tide":return preload("res://assets/ui-inventory/shell-bottle-tide.png")
		"small_ceramic_tea_set":return preload("res://assets/ui-inventory/small-ceramic-tea-set.png")
		"table_vase_herb":return preload("res://assets/ui-inventory/table-vase-herb.png")
		"table_vase_bluebell":return preload("res://assets/ui-inventory/table-vase-bluebell.png")
		"table_vase_orange":return preload("res://assets/ui-inventory/table-vase-orange.png")
		"market_bouquet":return preload("res://assets/life-art/market/market_bouquet.png")
		"market_flower_box":return preload("res://assets/life-art/market/market_flower_box.png")
		"market_woven_mat":return preload("res://assets/life-art/market/market_woven_mat.png")
		"seashell":return preload("res://assets/ui-inventory/wangan-shell.png")
		"star_rice_ball":return preload("res://assets/ui-inventory/star-rice-ball.png")
		"strawberry_toast":return preload("res://assets/ui-inventory/strawberry-toast.png")
		"ginger_tea":return preload("res://assets/ui-inventory/ginger-tea.png")
		"seafood_rice":return preload("res://assets/ui-inventory/seafood-rice.png")
		# C12 D05 / D14: themed fallbacks until dedicated art exists (a soup bowl, a vegetable plate).
		"xinshe_fresh_shiitake","xinshe_dried_shiitake","xinshe_braised_shiitake":return preload("res://scripts/xinshe_workshop_art.gd").icon(id)
		"forest_mushroom_soup":return preload("res://assets/ui-life/forest-mushroom-soup.png")
		"rainbow_skewer":return preload("res://assets/ui-life/rainbow-skewer.png")
		"trout_hotpot":return preload("res://assets/ui-inventory/snow-trout-hotpot.png")
		"warm_stone":return warm_stone_icon()
		# 第 40 章：程式繪製的 32px 圖示（lanyang_revisit_art.gd；分水木牌與世界圖同一張，
		# 分流閘是餘水模式的閘框加兩端銅管接頭）。
		"water_share_plaque_kit","diversion_gate_kit":return preload("res://scripts/lanyang_revisit_art.gd").icon(id)
		# 第 40 章水塔：程式繪製的 32px 縮小水塔＋銅管接頭（water_tower_art.gd）。
		"water_tower_kit":return preload("res://scripts/water_tower_art.gd").icon(id)
		# 第 40 章礦燈（金瓜石回訪）：程式繪製的 32px 礦燈圖（jinguashi_revisit_art.gd；與世界圖同一張）。
		"mine_lantern_kit":return preload("res://scripts/jinguashi_revisit_art.gd").icon(id)
		# 第 40 章茶陶組（貓空與鶯歌回訪）：程式繪製的 32px 茶壺茶杯木托盤圖（tea_revisit_art.gd；與世界圖同一張）。
		"tea_ware_kit":return preload("res://scripts/tea_revisit_art.gd").icon(id)
		# 第 40 章鹽籃（臺南北門回訪）：程式繪製的 32px 竹編鹽籃圖（salt_revisit_art.gd；與世界圖同一張）。
		"beimen_tasting_pack":return preload("res://assets/life-art/festival-scenes/moon-supper-cakes.png")
		"salt_basket_kit":return preload("res://scripts/salt_revisit_art.gd").icon(id)
		# 第 19 章花宅小燈（元宵・花宅燈路首次終曲紀念）：沿用紙燈籠柱的琥珀色燈籠圖（souvenir_art.gd；與世界圖同一張）。
		"huazhai_keepsake_lantern":return preload("res://scripts/souvenir_art.gd").piece("lantern_post")
		"huazhai_plum_lantern", "huazhai_wave_lantern":return preload("res://scripts/furniture_sprite_art.gd").HUAZHAI_LANTERNS[id]
		# 第 19 章端午木船模型（宜蘭端午首次領取紀念）：沿用河道龍舟的既有 PNG（與水道美術同一張）。
		"dragon_boat_model":return preload("res://assets/life-art/festival-scenes/yilan-dragon-boat.png")
		"pomelo_platter":return preload("res://assets/life-art/festival-scenes/pomelo-platter.png")
		"salt_mirror_tray":return preload("res://assets/life-art/festival-scenes/salt-mirror-tray.png")
		"weir_scene_tray":return preload("res://assets/life-art/festival-scenes/jibei-weir-scene-tray.png")
		"meinong_dried_radish":return preload("res://scripts/meinong_farm_art.gd").icon("meinong_dried_radish")
		"nanliao_kite_charm":return preload("res://scripts/nanliao_kite_art.gd").icon("nanliao_kite_charm")
		"nanliao_fish_lantern":return preload("res://assets/life-art/festival-scenes/nanliao-fish-lantern.png")
		"pingxi_wish_lamp":return preload("res://scripts/pingxi_wish_art.gd").icon("lamp")
		"wangan_star_chart":return preload("res://scripts/wangan_star_night_venue.gd").chart_texture()
		"lanyang_sluice_model":return preload("res://scripts/lanyang_canal_day_venue.gd").model_icon()
		"pinglin_tea_mat":return preload("res://scripts/pinglin_tea_street_art.gd").icon()
		"xinpu_persimmon_basket":return preload("res://scripts/xinpu_yard_art.gd").basket_icon()
		"chishang_rice_basket":return chishang_rice_basket_icon()
		"sanyi_window_plaque":return preload("res://assets/sanyi/window-plaque.png")
		"fucheng_qixi_blessing":return preload("res://assets/fucheng/blessing.png")
		"yuanli_rush_coaster":return preload("res://scripts/yuanli_weaving_art.gd").coaster_icon()
		"magong_harbor_lamp":return preload("res://scripts/magong_fireworks_art.gd").lamp_icon()
		"wangan_harbor_stamp":return preload("res://scripts/wangan_drift_post_art.gd").stamp()
		"donggang_model_boat":return preload("res://scripts/donggang_harbor_art.gd").icon()
		"xingang_ceramic_plaque":return preload("res://scripts/xingang_plaque_art.gd").icon()
		"qigu_bird_plaque":return preload("res://scripts/qigu_wetland_art.gd").plaque()
		"dongshi_shell_pendant":return preload("res://scripts/dongshi_harbor_art.gd").pendant_icon()
		"flower_cart_mini":return preload("res://assets/life-art/festival-scenes/tianwei-flower-mini.png")
		"two_tone_tea_cup":return preload("res://assets/life-art/festival-scenes/tea-travel-cup.png")
		"rail_desk_lamp":return preload("res://assets/life-art/festival-scenes/rail-desk-lamp.png")
		"solstice_pattern_bowl":return preload("res://assets/life-art/festival-scenes/solstice-bowl.png")
		"strawberry_jam":return preload("res://assets/ui-inventory/strawberry-jam.png")
	if id=="star_spot":return preload("res://assets/ui-inventory/star-spot.png")
	if id=="bamboo_ayu":return preload("res://assets/ui-inventory/bamboo-ayu.png")
	if id=="glass_shrimp":return preload("res://assets/ui-inventory/glass-shrimp.png")
	if id=="snow_trout":return preload("res://assets/ui-inventory/snow-trout.png")
	if id=="supply_box_kit":return preload("res://assets/bakery/supply-box.png")
	if id=="moon_squid":return preload("res://assets/bakery/moon-squid.png")
	if id=="gold_shrimp":return preload("res://assets/bakery/gold-shrimp.png")
	if id=="sardine":return preload("res://assets/bakery/sardine.png")
	if id=="flounder":return preload("res://assets/bakery/flounder.png")
	if id=="glass":return preload("res://assets/bakery/glass.png")
	if id=="crystal_sand":return preload("res://assets/bakery/crystal-sand.png")
	if id=="ochre_earth":return preload("res://assets/ui-inventory/ochre-earth.png")
	if id=="vein_quartz":return preload("res://assets/ui-inventory/vein-quartz.png")
	if id in ["tea_worn_jar","tea_spent_jar"]:
		if cache.has(id):return cache[id]
		var wear:=AtlasTexture.new()
		wear.atlas=load("res://assets/tea-ceramics/wear.png")
		wear.region=Rect2(0 if id=="tea_worn_jar" else 32,0,32,32)
		wear.filter_clip=true
		cache[id]=wear
		return wear
	var tea_ids:={"tea_leaf":0,"clay":1,"tea_jar":2,"tea_returned_jar":2,"tea_light":3,"tea_deep":4}
	if tea_ids.has(id):
		if cache.has(id):return cache[id]
		var tea:=AtlasTexture.new()
		tea.atlas=load("res://assets/tea-ceramics/items.png")
		tea.region=Rect2(int(tea_ids[id])*32,0,32,32)
		tea.filter_clip=true
		cache[id]=tea
		return tea
	if id in ["pumpkin","pumpkin_seed","flour","pumpkin_pie","mill_kit","mill"]:
		return preload("res://scripts/bakery_art.gd").icon(id)
	# Tianwei flower nursery items (9 IDs). Missing art returns null, no substitute.
	if preload("res://scripts/flower_art.gd").has_item(id):
		return preload("res://scripts/flower_art.gd").item_texture(id)
	# Beimen salt items (4 IDs). Missing art returns null, no substitute.
	if preload("res://scripts/salt_art.gd").has_item(id):
		return preload("res://scripts/salt_art.gd").item_texture(id)
	# T071 紀念票兌換品（七個 *_kit）：程式繪製的 32px 圖示（與世界圖同一張）。
	if preload("res://scripts/souvenir_art.gd").has_item(id):return preload("res://scripts/souvenir_art.gd").icon(id)
	# T066 居民紀念小物（十二個 keepsake_*_kit）：程式繪製的 32px 圖示（與世界圖同一張）。
	if preload("res://scripts/resident_keepsake_art.gd").has_item(id):return preload("res://scripts/resident_keepsake_art.gd").icon(id)
	if id=="mine_drill_kit":return preload("res://scripts/mine_drill_art.gd").icon(id)
	if id=="waterworks_kit":return preload("res://scripts/waterworks_art.gd").icon(id)
	if id=="gold_ore":return preload("res://scripts/mine_art.gd").ore_icon()
	if id=="gold_sample":return preload("res://scripts/mine_art.gd").refined_sample_icon()
	if id=="harvester":
		var path:="res://scripts/harvester_art.gd"
		if ResourceLoader.exists(path):return load(path).icon(id)
	if id=="seeder":
		var path:="res://scripts/seeder_art.gd"
		if ResourceLoader.exists(path):return load(path).icon(id)
	if id=="tiller":
		var path:="res://scripts/tiller_art.gd"
		if ResourceLoader.exists(path):return load(path).icon(id)
	if id=="conveyor_kit":
		var path:="res://scripts/logistics_art.gd"
		if ResourceLoader.exists(path):return load(path).icon(id)
	if id=="forester_kit":
		var path:="res://scripts/forestry_art.gd"
		if ResourceLoader.exists(path):return load(path).icon(id)
	if id in ["plank","resin","charcoal","pipe_kit","tank_kit","pump_kit","sawmill_kit","kiln_kit"]:
		var path:="res://scripts/industry_art.gd"
		if ResourceLoader.exists(path):return load(path).icon(id)
	if id in ["reinforced_pick","copper_ore","copper_joint","sprinkler_kit"]:
		var path:="res://scripts/automation_art.gd"
		if ResourceLoader.exists(path):return load(path).icon(id)
	if cache.has(id):return cache[id]
	var index:=IDS.find(id)
	if index<0 or not ResourceLoader.exists(PATH):return null
	return atlas_icon(id,PATH,index,6)

static func atlas_icon(id:String,path:String,index:int,columns:int)->Texture2D:
	if cache.has(id):return cache[id]
	var result:=AtlasTexture.new()
	result.atlas=load(path) as Texture2D
	result.region=Rect2((index%columns)*32,floori(float(index)/columns)*32,32,32)
	result.filter_clip=true
	cache[id]=result
	return result

static func chowder_icon() -> Texture2D:
	return preload("res://assets/ui-inventory/corn-chowder.png")

## 池上稻米籃 chishang_rice_basket (also the placed sprite): the existing Xinpu woven tray
## (xinpu_yard_art.gd basket_icon) with its shadow and front rim kept, the persimmon heap cleared,
## and a heap of golden rice grain with three green-gold rice sprigs drawn in. 32x32, same style.
static func chishang_rice_basket_icon() -> Texture2D:
	if cache.has("chishang_rice_basket"):return cache["chishang_rice_basket"]
	var img:Image=preload("res://scripts/xinpu_yard_art.gd").basket_icon().get_image()
	img.convert(Image.FORMAT_RGBA8)
	for y in range(0,23):
		for x in range(32):
			img.set_pixel(x,y,Color(0,0,0,0))
	var out:=Color("3a2417")
	var bamboo_dk:=Color("a88a3e")
	var bamboo:=Color("d8bd6c")
	var grain:=Color("e6c34a")
	var grain_lt:=Color("f6e08a")
	var grain_dk:=Color("b8902e")
	var stalk:=Color("8c9a34")
	var stalk_dk:=Color("5f7a2e")
	for e:Array in [[14,8,out],[13,7,bamboo_dk],[12,6,bamboo]]:
		var ry:int=e[1]
		var rx:int=e[0]
		var cy:int=20 if e[2]==out else (19 if e[2]==bamboo_dk else 18)
		for y in range(-ry,ry+1):
			for x in range(-rx,rx+1):
				if cy+y<23 and float(x*x)/float(rx*rx)+float(y*y)/float(ry*ry)<=1.0:img.set_pixel(16+x,cy+y,e[2])
	# Heap of rice grain filling the tray.
	for y in range(-4,5):
		for x in range(-10,11):
			if float(x*x)/100.0+float(y*y)/16.0<=1.0:
				var c:=grain
				if y<-1:c=grain_lt
				elif y>2:c=grain_dk
				if posmod(x*3+y*5,7)==0:c=grain_dk if y<=1 else grain_lt
				img.set_pixel(16+x,17+y,c)
	# Three rice sprigs: curved stalk with drooping grain heads.
	for s:Array in [[10,15,-1],[16,13,0],[22,15,1]]:
		var sx:int=s[0]
		var top:int=s[1]-9
		var lean:int=s[2]
		for i in range(0,10):
			var px:=sx+int(lean*i/4.0)
			img.set_pixel(px,s[1]-i,stalk_dk if i%3==0 else stalk)
		var hx:int=sx+int(lean*9/4.0)
		for k in range(0,5):
			img.set_pixel(hx+(1 if k>1 else 0)+(lean if k>2 else 0),top+k,grain_lt if k%2==0 else grain)
			img.set_pixel(hx-1+(lean if k>2 else 0),top+1+k,grain)
		img.set_pixel(hx+1,top-1,grain_dk)
	cache["chishang_rice_basket"]=ImageTexture.create_from_image(img)
	return cache["chishang_rice_basket"]

## T067 暖岩片 warm_stone: program-drawn 32px slab (warm amber top face, burnt-orange
## front edge, dark-brown outline, pale-gold glowing specks and two heat wisps above).
## Hue ~30°, clearly brighter / more orange than stone (grey), ochre_earth (rust red),
## clay (brown) and charcoal (black).
static func warm_stone_icon() -> Texture2D:
	if cache.has("warm_stone"):return cache["warm_stone"]
	var image:=Image.create(32,32,false,Image.FORMAT_RGBA8)
	image.fill(Color(0,0,0,0))
	var top:=Color("eea045")
	var light:=Color("ffc766")
	var front:=Color("a84c22")
	var dark:=Color("6e3014")
	var edge:=Color("4a220e")
	var glow:=Color("fff0a8")
	var seam:=Color("ffb63f")
	var grain:=Color("c27a30")
	var wisp:=Color("ffb84d")
	wisp.a=0.9
	# A chipped rock slab: uneven top edge, top face to row 20, front face rows 21–25.
	var tops:=[3,2,1,1,0,0,0,1,1,0,0,0,0,0,1,0,0,0,1,1,0,1,2,3]
	for i in tops.size():
		var x:=4+i
		var first:=13+int(tops[i])
		var last:=25-(2 if i in [0,23] else (1 if i in [1,22] else 0))
		for y in range(first,last+1):
			var c:=top
			if y==first:c=light
			elif y>=21:c=dark if y==last else front
			image.set_pixel(x,y,c)
	# Glowing cracks across the front face; grain and two bright specks on top.
	for p:Vector2i in [Vector2i(9,21),Vector2i(10,22),Vector2i(10,23),Vector2i(11,24),Vector2i(19,21),Vector2i(18,22),Vector2i(19,23),Vector2i(20,24)]:
		image.set_pixel(p.x,p.y,seam)
	image.set_pixel(10,22,glow)
	image.set_pixel(19,23,glow)
	for p:Vector2i in [Vector2i(8,17),Vector2i(14,18),Vector2i(21,16),Vector2i(24,19),Vector2i(12,20),Vector2i(17,16)]:
		image.set_pixel(p.x,p.y,grain)
	# Outline: every transparent pixel touching the slab becomes edge.
	var body:=image.duplicate() as Image
	for y in range(11,28):
		for x in range(2,30):
			if body.get_pixel(x,y).a>0.0:continue
			for d:Vector2i in [Vector2i(1,0),Vector2i(-1,0),Vector2i(0,1),Vector2i(0,-1)]:
				var q:=Vector2i(x,y)+d
				if body.get_pixel(q.x,q.y).a>0.0:
					image.set_pixel(x,y,edge)
					break
	for p:Vector2i in [Vector2i(11,17),Vector2i(22,18)]:image.set_pixel(p.x,p.y,glow)
	# Two short heat wisps rising from the slab.
	for p:Vector2i in [Vector2i(11,10),Vector2i(12,9),Vector2i(12,8),Vector2i(11,7),Vector2i(11,6),Vector2i(12,5),
			Vector2i(19,10),Vector2i(20,9),Vector2i(20,8),Vector2i(19,7),Vector2i(19,6),Vector2i(20,5),Vector2i(20,4)]:
		image.set_pixel(p.x,p.y,wisp)
	cache["warm_stone"]=ImageTexture.create_from_image(image)
	return cache["warm_stone"]
