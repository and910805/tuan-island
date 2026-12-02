extends Control

const FIRST_REPAIR_ROUTE := "first_repair"
const SHIPPING_ROUTE := "shipping"
const World=preload("res://scripts/world.gd")
const Transit=preload("res://scripts/transit.gd")
const XinpuArt=preload("res://scripts/xinpu_yard_art.gd")
const YuanliArt=preload("res://scripts/yuanli_weaving_art.gd")
const HaikouArt=preload("res://scripts/haikou_wind_art.gd")
const MagongArt=preload("res://scripts/magong_fireworks_art.gd")
const LukangArt=preload("res://scripts/lukang_egg_day_art.gd")
const DonggangArt=preload("res://scripts/donggang_harbor_art.gd")
const DonggangHost=preload("res://scripts/donggang_shipwright_host.gd")
const DonggangUI=preload("res://scripts/donggang_shipwright_ui.gd")
const Xingang=preload("res://scripts/xingang_pottery.gd")
const Pinglin=preload("res://scripts/pinglin_tea_street.gd")
const Chishang=preload("res://scripts/chishang_valley.gd")
const ChishangArt=preload("res://scripts/chishang_valley_art.gd")
const Sanyi=preload("res://scripts/sanyi_workshop.gd")
const SanyiArt=preload("res://scripts/sanyi_workshop_art.gd")
const Fucheng=preload("res://scripts/fucheng_blessing_street.gd")
const FuchengArt=preload("res://scripts/fucheng_blessing_street_art.gd")
const Shell=preload("res://scripts/life_ui_shell.gd")
const Items=preload("res://scripts/inventory_item_art.gd")
const TransitArt=preload("res://scripts/transit_art.gd")
const Opening=preload("res://scripts/wangan_opening.gd")
const CanalArt=preload("res://scripts/lanyang_life_art.gd")
const LanyangUI=preload("res://scripts/lanyang_ui.gd")
const Revisit=World.LANYANG_REVISIT
const OreRoute=World.ORE_ROUTE
const OreRouteUI=preload("res://scripts/ore_route_ui.gd")
const BoboCart=World.BOBO_EMPTY_CART
const CartArt=preload("res://scripts/ore_route_art.gd")
const PanArt=preload("res://scripts/gold_panning_art.gd")
const Salt=World.SALT_PAN
const SaltUI=preload("res://scripts/salt_pan_ui.gd")
const SaltRevisitUI=preload("res://scripts/salt_revisit_ui.gd")
const Tea=World.TEA_CERAMICS
const TeaGuide=preload("res://scripts/tea_guidance.gd")
const Travel=preload("res://scripts/travel_ui.gd")
const TeaArt=preload("res://scripts/tea_ceramics_art.gd")
const TeaRevisitUI=preload("res://scripts/tea_revisit_ui.gd")
const FlowerGuide=preload("res://scripts/flower_nursery_ui.gd")
const Flower=World.FLOWER_NURSERY
const Springs=World.WARM_SPRINGS
const Bamboo=World.REGIONS.Bamboo
const StarGarden=World.REGIONS.StarGarden
const Jibei=World.REGIONS.Jibei
const Memory=World.WANGAN_MEMORY
const Coast=World.WANGAN_COAST
const MineLayout := preload("res://scripts/mine_layout.gd")
const MineSurveyUI := preload("res://scripts/mine_survey_ui.gd")
const SCALE:=7.0
const TRANSIT_WALKWAY_COLOR:=Color("ead29a")
const RETURN_SIGN_LEVEL:=3
const WANGAN_STOPS:=[
	[Vector2i(Coast.FERRY_LANDING),"靠岸碼頭"],
	[Memory.SITE,"花宅觀察牌"],
	[Memory.WEIR_SITE,"石滬觀察牌"],
	[Memory.WEIR_LOOKOUT,"南岸觀潮・海釣"],
	[Coast.SHELL_CELL,"退潮撿貝殼"],
	[World.SEAWEED_CELL,"採集海苔"],
]

static func return_sign(region:String,points:int) -> Dictionary:
	if region==World.REGIONS.HOME or region not in World.REGIONS.ALL or World.exploration_level(points)<RETURN_SIGN_LEVEL:return {}
	if region in World.MINES.IDS:
		return {"cell":World.MINES.UP,"hint":"返家路標 · 先走上階，離開礦場後再轉乘回渡口。"}
	var cell:=World.REGIONS.exit_cell(region)
	if region=="toucheng":cell=World.TRANSIT.POINTS.toucheng.street.cell
	if region=="ruifang":cell=World.TRANSIT.POINTS.ruifang.rail.cell
	if region=="jiufen":cell=World.TRANSIT.POINTS.jiufen.bus.cell
	return {"cell":cell,"hint":"返家路標 · 前往標記處，開啟旅圖並選擇風鈴渡口。"}

static func public_kitchen_marker(snapshot:Dictionary)->Vector2i:
	var kitchen:=World.PUBLIC_KITCHEN
	if kitchen.stage(snapshot)!="open":return kitchen.NO_CELL
	return kitchen.parse_cell(str(snapshot.get("public_kitchen",{}).get("stove","")))

## 家園來信優先指出目前玩家的第一株作物步驟。
static func letter_target(s:Dictionary,owner:String) -> Dictionary:
	var personal:=World.CHAPTER_ONE.first_crop_step(s,owner)
	var cell:Vector2i=personal.get("cell",World.CHAPTER_ONE.NO_PLOT_CELL)
	if cell!=World.CHAPTER_ONE.NO_PLOT_CELL:
		var in_plot:=Opening.plot_rect().has_point(cell)
		var hint:=str(personal.text)
		if personal.get("id") == "fund_seed":hint += " · 渡口出貨箱"
		if in_plot and not hint.contains(Opening.PLOT_TAG):hint+=" · "+Opening.PLOT_TAG
		return {"at":Vector2(cell)+Vector2(0.5,0.5),"text":"第一件事："+hint,"plot":in_plot,"personal":true}
	if personal.get("id") == "fund_seed":
		return {"text": "第一件事：" + str(personal.text), "personal": true}
	var step:Dictionary=World.CHAPTER_ONE.next_step(s)
	if step.id=="complete" and not s.get("festival",{}).get("active",false):
		var record:Dictionary=s.get("tea_ceramics",{}).get("own_record",{})
		if not record.get("intro",false):
			return {"at":Vector2(Tea.RECEIVER)+Vector2(0.5,0.5),"text":"小栗的介紹信 · 種子攤","plot":false,"personal":false,"tea_route":true}
		if not record.get("comparison_complete",false):
			var tea_step:=TeaGuide.next_step(s,owner)
			if not tea_step.is_empty() and tea_step.region!="home":
				var route:=Travel.route_toward(s,owner,str(tea_step.region))
				if not route.is_empty():
					var station:Dictionary=Transit.points("home")[route.station]
					return {"at":Vector2(station.cell)+Vector2(0.5,0.5),"text":"茶陶旅程 · 到%s前往%s"%[station.label,Transit.STATIONS[route.selection].name],"plot":false,"personal":false,"tea_route":true,"icon":"map"}
	var at:=Vector2(step.cell)+Vector2(0.5,0.5)
	if step.id=="ship":
		var shipping:Vector2i=World.SHIPPING.cell_for(s)
		if shipping!=World.SHIPPING.NO_CELL:at=Vector2(shipping)+Vector2(0.5,0.5)
	return {"at":at,"text":"來信標記："+str(step.action),"plot":false,"personal":false}

static func flower_landmarks(snapshot:Dictionary,owner:String) -> Array[Dictionary]:
	var next:=FlowerGuide.next_step(snapshot,owner)
	var destination:String=next.get("site","") if next.get("region","")==Flower.REGION else ""
	var markers:Array[Dictionary]=[]
	for entry in [["travel","接駁站",Flower.TRANSFER],["farmer","花農阿蕾",Flower.FARMER],
		["beds","育苗床",Flower.NURSERY_BEDS.get_center()],["seed","留種台",Flower.SEED_TABLE],
		["dye","染色桌",Flower.DYE_TABLE],["market","合作市集",Flower.MARKET],
		["garden","公共花園",Flower.GARDEN_CELL],["xinghe","花架旁的星禾",Flower.XINGHE]]:
		markers.append({"site":entry[0],"label":entry[1],"cell":entry[2],"active":entry[0]==destination})
	return markers

func draw_flower_landmarks(origin:Vector2) -> void:
	var markers:=flower_landmarks(data,own_id)
	for index in markers.size():
		var marker:Dictionary=markers[index]
		var at:=origin+(Vector2(marker.cell)+Vector2(0.5,0.5))*SCALE
		var number:=str(index+1)
		var tint:=Color("ac522f") if marker.active else Color("375846")
		draw_circle(at,7.0,tint)
		draw_string(font,at+Vector2(-4,4),number,HORIZONTAL_ALIGNMENT_LEFT,-1,12,Color("fff4d7"))
		var row:=origin+Vector2(318,90+index*26)
		draw_string(font,row,"%s  %s%s"%[number,marker.label," · 下一步" if marker.active else ""],
			HORIZONTAL_ALIGNMENT_LEFT,232,15,tint)

static func reserve_landmark(region:String)->Dictionary:
	if region==Bamboo.REGION:
		return {"cell":Bamboo.TEA_BEDS.get_center(),"label":"霧竹茶苗床","item":"mist_tea"}
	if region==StarGarden.REGION:
		return {"cell":World.RESIDENT_BOND.GARDEN_CELL,"label":"點點","item":""}
	return {}

static func canal_revisit(snapshot:Dictionary) -> Dictionary:
	if not Revisit.unlocked(snapshot) or not Revisit.player_ready(snapshot):return {}
	var done:=Revisit.completed(snapshot)
	var revisit_gate:=not Revisit.gates_today(snapshot) or Revisit.shares(snapshot)!=Revisit.demand(snapshot)
	var note:="沿水圳巡看三塊田"
	var active:="gate" if revisit_gate else "fields"
	if done:
		active="" if Revisit.claimed_own(snapshot) else "claim"
		note="分流完成・已領取分水木牌" if active.is_empty() else "分流完成・到木橋找星禾領取分水木牌"
	elif Revisit.waiting_for_return(snapshot):
		active=""
		note="第一次練習已完成・明天起找個沒下雨的日子再來"
	elif Revisit.raining(snapshot):
		active=""
		note="今天有雨・等水圳附近放晴再來"
	elif revisit_gate:
		var demand:=Revisit.demand(snapshot)
		note="到岔口配水・上游 %d／中段 %d／田尾 %d 份"%[demand[0],demand[1],demand[2]]
	else:
		note+="・%d／3"%Revisit.checked_today(snapshot).size()
	var markers:=[{"cell":Revisit.GATE_CELL,"label":"岔口分流閘","state":"next" if active=="gate" else "idle"}]
	for row:Dictionary in Revisit.fields(snapshot):
		var state:="checked" if row.checked else ("next" if active=="fields" else "idle")
		var title:=str(row.name)+("・已巡" if row.checked else "")
		if row.id=="middle" and active=="claim":
			state="next"
			title="木橋・領木牌"
		markers.append({"cell":row.cell,"label":title,"state":state})
	return {"markers":markers,"note":note}

static func mine_route(snapshot:Dictionary) -> Dictionary:
	var stage:=OreRoute.stage(snapshot)
	var delivered:=OreRoute.count_today(snapshot)
	# T066 波波的「最後一趟空車」：只有本人正在推的時候，地圖上的台車才換成劇情空車（不是礦料、不計工資）。
	var story:int=BoboCart.stage(snapshot)
	if BoboCart.active(snapshot):
		return {"cell":BoboCart.cart_cell(snapshot),"loaded":false,"delivered":delivered,"story":true,
			"note":"波波的空車・已推 %d／%d 段"%[story-1,OreRoute.PUSHES],"arrived":false}
	var arrived:=story==OreRoute.LAST
	var note:="先到坑口裝礦"
	if stage==OreRoute.LAST:note="台車已到站，請卸礦"
	elif stage>0:note="沿軌道推車・%d／%d 段"%[stage-1,OreRoute.PUSHES]
	elif delivered>=OreRoute.DAILY:note="今天已送完，明天再來"
	return {"cell":OreRoute.cart_cell(stage),"loaded":stage>0,"delivered":delivered,"note":note,"story":false,"arrived":arrived}

static func salt_landmarks(snapshot:Dictionary,owner:String="") -> Dictionary:
	var own:Dictionary=snapshot.get("salt_pan",{}).get("own",{})
	var guide:Dictionary=own.get("guidance",{})
	var hand_pan:=Salt.pan_rect(Salt.PUBLIC_LOT*2)
	var names:={
		Salt.PUBLIC_SIGN:"保留手作池",
		Salt.HERITAGE_SIGN:"瓦盤鹽田觀景區",
		Salt.SALT_WORKER:"阿曬・合作社",
		Salt.TRANSFER:"海邊公車站"
	}
	if World.SALT_BRINE.unlocked(snapshot):
		names[Salt.BRINE_TANK]="儲滷槽"
		names[Salt.APPRENTICE_CHEST]="合作社收鹽箱"
	var lot:=int(own.get("lot",-1))
	var plot:=Rect2i()
	if lot>=0 and lot<Salt.LOT_COUNT:
		plot=Salt.pan_rect(lot*2).merge(Salt.pan_rect(lot*2+1))
	var target:Vector2i=guide.get("cell",Vector2i(-1,-1)) if guide.get("region")==Salt.REGION else Vector2i(-1,-1)
	var note:=str(guide.get("text",""))
	var order:=SaltRevisitUI.navigation(snapshot,owner)
	if not order.is_empty():
		target=order.cell
		note="鹽籃批次・"+str(order.action)
	return {"names":names,"target":target,"manual":hand_pan.merge(Salt.pan_rect(Salt.PUBLIC_LOT*2+1)),"plot":plot,"note":note}

static func tea_map_guide(snapshot:Dictionary,owner:String) -> Dictionary:
	var region:=str(snapshot.get("region_id",""))
	if region not in World.TRANSIT.TEA_STOPS:return {}
	var order:=TeaRevisitUI.navigation(snapshot,owner)
	if not order.is_empty():
		var destination:String=order.region
		return {"target":order.cell if destination==region else World.TRANSIT.STATIONS[region].cell,
			"title":order.action,"destination":str(TeaGuide.PLACES[destination]),"travelling":destination!=region}
	var step:=TeaGuide.next_step(snapshot,owner)
	if step.is_empty():return {}
	var destination:String=step.region
	return {"target":step.cell if destination==region else World.TRANSIT.STATIONS[region].cell,
		"title":step.title,"destination":str(TeaGuide.PLACES[destination]),"travelling":destination!=region}

static func tea_walking_site(snapshot:Dictionary,owner:String) -> Dictionary:
	var guide:=tea_map_guide(snapshot,owner)
	if guide.is_empty():return {}
	var region:String=snapshot.region_id
	var target:Vector2i=guide.target
	var labels:Dictionary={Tea.TEA_NPC:"茶茶",Tea.ROASTER:"烘焙台",Tea.PACKER:"包裝寄運台"} if region==Tea.MAOKONG else {Tea.POTTER:"陶師的工作桌",Tea.KILN:"製罐窯",Tea.CLAY:"備土台"}
	var title:String=labels.get(target,"採茶區" if target in Tea.TEA_NODES else guide.title)
	var instruction:="收起地圖，與工作點互動"
	if guide.travelling:
		title=World.TRANSIT.points(region).transfer.label
		instruction="收起地圖，和站牌互動前往%s"%guide.destination
	return {"activity":"tea_workshop","region":region,"cell":target,"label":title,
		"reach":2.2,"arrived":"已到%s・%s"%[title,instruction]}

## Local walking guide for the B1–B15 stations. Numbers match draw_mine_map's landmark order.
const MINE_WALK_ACTIVITY:="mine_walk"
const MINE_SITES:=["up","rest","service","down","lift"]
const MINE_SITE_LABELS:={"up":"上階路牌","rest":"休息站","service":"礦務站","down":"下階路牌","lift":"升降台"}
const MINE_REACH:=3.2
## Side-cave survey point: a route target beside the numbered stations (not part of MINE_SITES).
const MINE_SURVEY_SITE:="survey"

static func mine_station_cell(site:String) -> Vector2i:
	return {"up":World.MINES.UP,"rest":World.MINES.REST,"service":World.MINES.SERVICE,"down":World.MINES.DOWN,"lift":World.MINES.LIFT}[site]

## Mirrors the interaction points main.gd offers: no down sign on the last floor, no lift cage on B1–B5.
static func mine_site_available(depth:int,site:String) -> bool:
	if site=="down":return depth<World.MINES.MAX_DEPTH
	if site=="lift":return depth>World.MINES.SHALLOW_DEPTH
	return MINE_SITE_LABELS.has(site)

static func mine_down_locked(snapshot:Dictionary,depth:int) -> bool:
	return depth>=int(snapshot.get("mine_depths",{}).get("unlocked",1))

static func mine_low_energy(snapshot:Dictionary,id:String) -> bool:
	var person:Dictionary=snapshot.get("players",{}).get(id,{})
	return not person.is_empty() and World.MEAL_BUFF.whole_points(person)<=Shell.MINE_ENERGY_WARNING

## What the service desk still needs before the floor below opens (display only).
static func mine_prep_note(snapshot:Dictionary,id:String,depth:int) -> String:
	var progress:Dictionary=snapshot.get("mine_depths",{})
	var head:="B%d 尚未開通"%(depth+1)
	if depth==3:
		var pumped:=int(progress.get("pumped",0))
		if pumped>=24:return head+"・水量已足，到礦務站確認供水工程"
		return head+"・已抽水 %d／24，先接好水泵、水管與水桶"%pumped
	if depth<1 or depth>World.MINES.COSTS.size():return head+"・請到礦務站整備"
	var bag:Dictionary=snapshot.get("players",{}).get(id,{}).get("inventory",{})
	var needs:PackedStringArray=[]
	var ready:=true
	var cost:Dictionary=World.MINES.COSTS[depth-1]
	for item:String in cost:
		var have:=int(bag.get(item,0))
		ready=ready and have>=int(cost[item])
		needs.append("%s %d／%d"%[World.NAMES.get(item,item),have,int(cost[item])])
	if ready:return head+"・材料已備齊，到礦務站交付工程材料"
	return head+"・"+"、".join(needs)

## Walkable approach cells for a mine station. The down sign stays locked until the service desk
## commissions the floor, so a locked descent routes to the service desk and says why.
static func mine_walking_site(snapshot:Dictionary,id:String,site:String) -> Dictionary:
	if site==MINE_SURVEY_SITE:return mine_survey_walking_site(snapshot,id)
	var region:=str(snapshot.get("region_id",""))
	var depth:=World.MINES.depth_of(region)
	if depth<=0 or not mine_site_available(depth,site):return {}
	var routed:=site
	var note:=""
	if site=="down" and mine_down_locked(snapshot,depth):
		routed="service"
		note=mine_prep_note(snapshot,id,depth)
	var target:=mine_station_cell(routed)
	var title:String=MINE_SITE_LABELS[routed]
	var actions:={"up":"和路牌互動，%s"%("返回山城" if depth==1 else "回到上一層"),"rest":"休息喝水恢復體力",
		"service":"查看礦務與工程","down":"和路牌互動，前往下一層","lift":"搭升降台回山城"}
	var local:=World.new()
	local.state=snapshot
	local._region=region
	var bounds:=MineLayout.bounds(depth)
	var center:=Vector2(target)+Vector2(0.5,0.5)
	# Keep one cell of slack: another interaction point must stay clearly farther than the destination.
	var others:Array[Vector2]=[]
	for other:String in MINE_SITES:
		if other!=routed and mine_site_available(depth,other):others.append(Vector2(mine_station_cell(other))+Vector2(0.5,0.5))
	for node:Vector2i in World.MINES.NODES:others.append(Vector2(node)+Vector2(0.5,0.5))
	others.append(Vector2(World.MINE_SURVEY.POINTS[depth])+Vector2(0.5,0.5))
	if region==World.MINES.MUD_REGION:others.append(Vector2(World.MINES.MUD_GATE)+Vector2(0.5,0.5))
	var approaches:Array[Vector2i]=[]
	for y in range(-3,4):
		for x in range(-3,4):
			var cell:=target+Vector2i(x,y)
			var at:=Vector2(cell)+Vector2(0.5,0.5)
			var gap:=at.distance_to(center)
			if not bounds.has_point(cell) or gap>MINE_REACH-0.7072 or not local.can_stand(at):continue
			var clear:=true
			for point:Vector2 in others:
				if at.distance_to(point)-gap<=1.4143:clear=false;break
			if clear:approaches.append(cell)
	var arrived:="已到%s・收起地圖後%s"%[title,actions[routed]]
	if not note.is_empty():arrived="已到%s\n%s"%[title,note]
	return {"activity":MINE_WALK_ACTIVITY,"mine_site":site,"region":region,"cell":target,"label":title,"reach":MINE_REACH,
		"approaches":approaches,"arrived":arrived,"note":note}

## Side-cave survey approach. A cell qualifies only when every corner of it is inside reach (< 3.2, as
## main.gd's closest-point scan) and no other floor interaction point is strictly nearer, so standing
## there really offers the survey. The B1 mud alcove sits 1 cell from the point, which is why this is an
## exact half-plane test instead of the station routes' 1.4-cell slack. The note says whether this
## player has observed the page, or why the point is not offered now; it never promises arrival.
static func mine_survey_walking_site(snapshot:Dictionary,id:String) -> Dictionary:
	var status:=MineSurveyUI.observation_status(snapshot)
	if status.is_empty():return {}
	var region:=str(snapshot.get("region_id",""))
	var target:Vector2i=status.cell
	var center:=Vector2(target)+Vector2(0.5,0.5)
	var person:Dictionary=snapshot.get("players",{}).get(id,{})
	var points:=MineSurveyUI.floor_points(snapshot,person,region)
	points.erase("mine_survey")
	var rivals:=points.values()
	var local:=World.new()
	local.state=snapshot
	local._region=region
	var bounds:=MineLayout.bounds(int(status.depth))
	var approaches:Array[Vector2i]=[]
	for y in range(-3,4):
		for x in range(-3,4):
			var cell:=target+Vector2i(x,y)
			if region==World.MINES.MUD_REGION and cell.y<World.MINES.MUD_ALCOVE_EDGE and int(person.get("mud_alcove",0))<1:continue
			if not bounds.has_point(cell) or not local.can_stand(Vector2(cell)+Vector2(0.5,0.5)):continue
			var clear:=true
			for corner:Vector2i in [Vector2i.ZERO,Vector2i.RIGHT,Vector2i.DOWN,Vector2i.ONE]:
				var at:=Vector2(cell+corner)
				var gap:=at.distance_squared_to(center)
				if gap>=MINE_REACH*MINE_REACH:clear=false;break
				for point:Vector2 in rivals:
					if at.distance_squared_to(point)<gap:clear=false;break
				if not clear:break
			if clear:approaches.append(cell)
	var title:="側洞觀察點"
	var arrived:="已到%s\n%s"%[title,status.text]
	if status.blocker.is_empty() and not status.seen:arrived+="・收起地圖後與觀察點互動"
	return {"activity":MINE_WALK_ACTIVITY,"mine_site":MINE_SURVEY_SITE,"region":region,"cell":target,"label":title,"reach":MINE_REACH,
		"approaches":approaches,"arrived":arrived,"note":status.text,"paused":status.blocker in ["spores","trial"]}

func draw_return_sign(origin:Vector2,at:Vector2,hint:String,hint_y:=67.0) -> void:
	draw_texture_rect(Shell.icon("home"),Rect2(at+Vector2(-11,-34),Vector2(22,22)),false)
	draw_string(font,origin+Vector2(12,hint_y),hint,HORIZONTAL_ALIGNMENT_LEFT,530,14,Color("244847"))
var data:Dictionary={}
const SignalLabels=preload("res://scripts/session.gd").MAP_SIGNALS
const SIGNAL_COLORS:={"wood":Color("895633"),"meet":Color("3d6778"),"build":Color("735078")}
var own_id:=""
var font:FontVariation
signal oar_target_selected(cell:Vector2i)
var oar_focus:=World.OAR_SIGN.NO_CELL
var oar_candidate:=World.OAR_SIGN.NO_CELL
var oar_world:World
var oar_base:=Vector2.ZERO
var oar_scale:=0.0
var oar_cells:=Rect2i()
var reduced_motion:=false
var oar_pin_tween:Tween
var oar_pin_pulse:=0.0
var map_signal_candidate:=Vector2i(-1,-1)
var map_signal_player_center:=Vector2.ZERO
var map_signal_mode:=false
signal map_signal_position(cell:Vector2i)
var home_route:=""
var festival_pin:=Vector2i(-1,-1)
var home_route_cells:Array[Vector2i]=[]
var home_route_stamp:Array=[]
signal home_route_hint(message:String)
signal walking_site_hint(message:String)
var walking_site:Dictionary={}
var walking_site_route_cells:Array[Vector2i]=[]
var walking_site_route_stamp:Array=[]
const QIGU_MAP_HEIGHT:=374.0
const MINE_MAP_HEIGHT:=320.0
func _ready() -> void:
	custom_minimum_size=Vector2(560,420)
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	font=preload("res://scripts/island_type.gd").regular()
func update_world(snapshot:Dictionary,id:String) -> void:
	data=snapshot
	own_id=id
	var region:=str(snapshot.get("region_id","home"))
	var display_height:=420.0
	if region==World.QIGU.REGION:display_height=QIGU_MAP_HEIGHT
	elif World.MINES.depth_of(region)>0:display_height=MINE_MAP_HEIGHT
	if custom_minimum_size.y!=display_height:custom_minimum_size.y=display_height
	if oar_world!=null:
		oar_world.state=snapshot
		oar_world._region=str(snapshot.get("region_id","home"))
	refresh_home_route()
	refresh_qigu_route()
	refresh_walking_site_route()
	queue_redraw()

## 七股候鳥日路線（與一般 highlight_festival 分開）。空字串或未知站點＝清除。
var qigu_route_site:=""
var qigu_route_cells:Array[Vector2i]=[]
var qigu_route_stamp:Array=[]

func select_qigu_route(site:String)->void:
	if not walking_site.is_empty():set_walking_site({})
	qigu_route_site=site if World.QIGU.SITES.has(site) else ""
	qigu_route_stamp.clear()
	refresh_qigu_route()
	queue_redraw()

func refresh_qigu_route()->void:
	if qigu_route_site.is_empty() or data.get("region_id","home")!=World.QIGU.REGION:
		qigu_route_cells.clear()
		qigu_route_stamp.clear()
		return
	var viewer:Dictionary=data.get("players",{}).get(own_id,{})
	if viewer.is_empty():
		qigu_route_cells.clear()
		qigu_route_stamp.clear()
		return
	var start:=Vector2i(Vector2(viewer.x,viewer.y).floor())
	var stamp:=[start,qigu_route_site,own_id]
	if stamp==qigu_route_stamp:return
	qigu_route_stamp=stamp
	qigu_route_cells=World.QIGU.walk_route(start,qigu_route_site)

func draw_qigu_route(base:Vector2,zoom:float)->void:
	if qigu_route_site.is_empty():return
	var goal:Vector2i=World.QIGU.SITES[qigu_route_site]
	var ring:=base+(Vector2(goal)+Vector2(0.5,0.5))*zoom
	draw_arc(ring,12.0,0.0,TAU,24,Color("365352"),3.0,true)
	draw_arc(ring,12.0,0.0,TAU,24,Color("edc85f"),1.5,true)
	if qigu_route_cells.size()>=2:
		var points:=PackedVector2Array()
		for cell:Vector2i in qigu_route_cells:points.append(base+(Vector2(cell)+Vector2(0.5,0.5))*zoom)
		draw_polyline(points,Color("365352"),5.0)
		draw_polyline(points,Color("edc85f"),2.0)
		# 路點：每 6 格一個小方塊，終點加大。
		for i in range(6,points.size()-1,6):
			draw_rect(Rect2(points[i]-Vector2(3,3),Vector2(6,6)),Color("365352"))
		draw_circle(points[-1],5.0,Color("365352"))
		draw_circle(points[-1],3.0,Color("ffe6a2"))

func highlight_festival(cell:Vector2i)->void:
	festival_pin=cell
	queue_redraw()

func select_home_route(destination:String)->void:
	if not walking_site.is_empty():set_walking_site({})
	home_route="" if home_route==destination else destination
	home_route_stamp.clear()
	refresh_home_route()
	queue_redraw()

func _loan_route_cell() -> Vector2i:
	if home_route=="tiller":return World.PUBLIC_TILLER.loan_cell(data)
	if home_route=="practice_ore" and data.get("picnic",false):return World.COPPER_CELL
	return World.PUBLIC_TILLER.NO_SITE

func _festival_destination() -> Dictionary:
	if home_route == FIRST_REPAIR_ROUTE and not data.get("board", false):
		return {"cell": World.CHAPTER_ONE.STEPS.works.cell, "name": "渡口公告板"}
	if home_route==World.YEAR_GREENHOUSE.VIEW_KEY:
		var marker:String=data.get(World.YEAR_GREENHOUSE.VIEW_KEY,{}).get("marker","")
		return {"cell":World.cell(marker),"name":"四季同窗溫室"} if not marker.is_empty() else {}
	if home_route.begins_with(World.ROAD_PROJECT.ROUTE_PREFIX):
		return World.ROAD_PROJECT.STOPS.get(home_route.trim_prefix(World.ROAD_PROJECT.ROUTE_PREFIX),{})
	if home_route==World.SHOP_STREET.VIEW_KEY or home_route.begins_with(World.SHOP_STREET.VIEW_KEY+":"):
		if not data.get(World.SHOP_STREET.VIEW_KEY,{}).get("ready",false):return {}
		var target:=home_route.get_slice(":",1)
		if target=="lane":
			return {"cell":World.SHOP_STREET.PAVING_START+Vector2i(3,0),"name":"商店街步道"}
		var stop:Dictionary=World.SHOP_STREET.STOPS.get(target,{})
		var stall:=World.MARKET.active_cell(data)
		return stop if not stop.is_empty() else ({"cell":stall,"name":"望安市集攤位"} if stall!=World.MARKET.NO_CELL else {})
	if not data.get("picnic", false):return {}
	if home_route==World.WINTER_SOLSTICE.KEY:
		var table:=World.COMMUNITY.table_cell(data)
		return {"cell":table,"name":"紅白圓仔日・渡口共餐桌"} if table!=World.COMMUNITY.NO_CELL else {}
	if home_route.begins_with(World.WINTER_SOLSTICE.KEY+":"):
		var guest:=home_route.trim_prefix(World.WINTER_SOLSTICE.KEY+":")
		if guest.is_empty() or guest!=World.winter_delivery_recipient(data):return {}
		return {"cell":World.Village.resident_cell(data,guest),"name":"送湯圓給"+World.WINTER_SOLSTICE.RESIDENTS[guest]}
	if home_route==World.MOON_SUPPER.KEY:
		var table:=World.COMMUNITY.table_cell(data)
		return {"cell":table,"name":"柚香月宴・渡口長桌"} if table!=World.COMMUNITY.NO_CELL else {}
	if home_route.begins_with(World.MOON_SUPPER_VENUE.PREFIX):
		var station:=home_route.trim_prefix(World.MOON_SUPPER_VENUE.PREFIX)
		if World.MOON_SUPPER_VENUE.site_open(data,station):
			return {"cell":World.MOON_SUPPER_VENUE.SITES[station],"name":World.MOON_SUPPER_VENUE.TITLES[station]}
		return {}
	if home_route==World.WANGAN_CHIME_FAIR.KEY and data.get("picnic",false):
		return {"cell":World.WANGAN_CHIME_CELL,"name":"棧橋風鈴交換桌"}
	if home_route==World.WANGAN_DRIFT_POST.KEY and data.get("picnic",false):
		var page:Dictionary=data.get(World.WANGAN_DRIFT_POST.VIEW_KEY,{})
		var desk:=World.WANGAN_DRIFT_VENUE.decode(page.get("desk"))
		return {"cell":desk if desk.x>=0 else World.WANGAN_DRIFT_VENUE.cell_for(data),"name":"風鈴漂流郵局"}
	if home_route==World.WANGAN_HARVEST_SHOW.KEY:
		return {"cell":World.harvest_show_cell(data),"name":"秋收展桌"}
	if home_route==World.WANGAN_LIGHTHOUSE.KEY:
		return World.WANGAN_LIGHTHOUSE_VENUE.route_target(data)
	if home_route==World.WANGAN_STAR_NIGHT.KEY:
		return World.WANGAN_STAR_NIGHT_VENUE.route_target(data)
	if not home_route.begins_with("huazhai:"):return {}
	var target := home_route.trim_prefix("huazhai:")
	if target == "board":
		return {"cell": World.HUAZHAI.BOARD, "name": "花宅燈路・渡口公告板"}
	if target == "stall":
		return {"cell": World.HUAZHAI.STALL_CELL, "name": "手作燈攤"}
	var stop := int(target) if target.is_valid_int() else 0
	if World.HUAZHAI.STATION_CELLS.has(stop):
		return {"cell": World.HUAZHAI.STATION_CELLS[stop], "name": World.HUAZHAI.STOPS[stop].title}
	return {}

func refresh_home_route()->void:
	if data.get("region_id")==World.DRAGON_BANK.REGION and home_route.begins_with(World.DRAGON_BANK.PREFIX):
		_refresh_dragon_bank_route()
		return
	if home_route.is_empty() or data.get("region_id","home")!="home":
		home_route_cells.clear()
		home_route_hint.emit("選一個地點，看看可以怎麼走。")
		return
	if home_route == FIRST_REPAIR_ROUTE and data.get("board", false):
		home_route_cells.clear()
		home_route_hint.emit("渡口公告板已修好。")
		return
	var viewer:Dictionary=data.get("players",{}).get(own_id,{})
	if viewer.is_empty():return
	var start:=Vector2i(Vector2(viewer.x,viewer.y).floor())
	var bridge:=World.STONE_WORKSHOP.bridge_open(data)
	var mill_visible:bool=data.get(World.MILL_RESTORATION.SITE_VISIBLE,false)
	var loan_cell:=_loan_route_cell()
	var shipping_cell:=World.SHIPPING.cell_for(data) if home_route==SHIPPING_ROUTE else World.SHIPPING.NO_CELL
	var festival := _festival_destination()
	if home_route==World.PORT_ERRAND.ACTION:
		var inspecting:=int(data.get(World.PORT_ERRAND.VIEW_KEY,{}).get("step",0))==1
		festival={"cell":World.PORT_ERRAND.SITE if inspecting else World.PORT_ERRAND.BOARD,"name":"棧橋巡查點" if inspecting else "渡口公告板"}
	var signature:=[start,own_id,bridge,mill_visible,loan_cell,shipping_cell,festival.get("cell"),hash(data.get("objects",{})),hash(data.get("edges",{})),
		hash(data.get("ground",{})),hash(data.get("forest",{})),hash(data.get("removed",{}))]
	if signature==home_route_stamp:return
	home_route_stamp=signature
	var goals:Array[Vector2i]=[]
	var summary:="西北資源林"
	if home_route=="forest":
		var area:=World.WOODLAND.GROVE
		for y in range(area.position.y,area.end.y):goals.append(Vector2i(area.end.x-1,y))
		if area.has_point(start):goals.append(start)
	elif home_route=="mill":
		summary="渡口磨坊" if mill_visible else "公告板・磨坊代辦"
		goals.append(World.MILL_RESTORATION.APPROACH if mill_visible else World.MILL_RESTORATION.BOARD+Vector2i.DOWN)
	elif home_route==SHIPPING_ROUTE:
		if shipping_cell==World.SHIPPING.NO_CELL:
			home_route_cells.clear()
			home_route_hint.emit("出貨箱暫時被擋住了。")
			return
		summary="渡口出貨箱"
		for offset:Vector2i in [Vector2i.DOWN,Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP]:goals.append(shipping_cell+offset)
	elif home_route == FIRST_REPAIR_ROUTE:
		if not festival.is_empty():
			summary = festival.name
			for offset: Vector2i in [Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP]:
				goals.append(festival.cell + offset)
	elif home_route==World.YEAR_GREENHOUSE.VIEW_KEY:
		summary="四季同窗溫室"
		if not festival.is_empty():
			for dy in range(-3,4):
				for dx in range(-3,4):
					if absi(dx)+absi(dy)==3:goals.append(festival.cell+Vector2i(dx,dy))
	elif home_route.begins_with(World.ROAD_PROJECT.ROUTE_PREFIX) or home_route.begins_with(World.SHOP_STREET.VIEW_KEY) or home_route==World.PORT_ERRAND.ACTION or home_route.begins_with("huazhai:") or home_route==World.MOON_SUPPER.KEY or home_route.begins_with(World.MOON_SUPPER_VENUE.PREFIX) or home_route==World.WINTER_SOLSTICE.KEY or home_route.begins_with(World.WINTER_SOLSTICE.KEY+":") or home_route in [World.WANGAN_CHIME_FAIR.KEY,World.WANGAN_DRIFT_POST.KEY,World.WANGAN_HARVEST_SHOW.KEY,World.WANGAN_STAR_NIGHT.KEY]:
		summary = str(festival.get("name", "花宅燈路" if home_route.begins_with("huazhai:") else "柚香月宴"))
		if not festival.is_empty():
			for offset: Vector2i in [Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.ZERO]:
				goals.append(festival.cell + offset)
	elif home_route=="tiller" or home_route=="practice_ore":
		if home_route=="practice_ore":summary="渡口練習礦料點"
		else:summary="公告板借用處" if loan_cell==World.PUBLIC_TILLER.DESK else "渡口農機架"
		if loan_cell!=World.PUBLIC_TILLER.NO_SITE:
			for offset:Vector2i in [Vector2i.UP,Vector2i.DOWN,Vector2i.LEFT,Vector2i.RIGHT]:goals.append(loan_cell+offset)
	else:
		summary="河灣橋・東岸" if bridge else "河灣橋・西岸"
		for y in range(29,32):goals.append(Vector2i(57 if bridge else 54,y))
	var local:=World.new()
	local.state=data
	home_route_cells=local.walk_route(own_id,start,goals,Rect2i(Vector2i.ZERO,World.SIZE))
	if not home_route_cells.is_empty():home_route_cells.push_front(start)
	var guidance:="已到%s"%summary if start in goals else ("%s · 步行 %d 格"%[summary,home_route_cells.size()-1] if not home_route_cells.is_empty() else "目前沒有通往%s的路。"%summary)
	if home_route=="river" and not bridge:guidance+=" · 修好橋後可往東岸"
	home_route_hint.emit(guidance)

func _refresh_dragon_bank_route()->void:
	var sites:=World.DRAGON_BANK.sites(data)
	var site:=home_route.trim_prefix(World.DRAGON_BANK.PREFIX)
	var person:Dictionary=data.get("players",{}).get(own_id,{})
	if person.is_empty() or not data.get("picnic",false) or (site!="board" and not sites.has(site)):
		home_route_cells.clear()
		home_route_stamp.clear()
		home_route_hint.emit("這個攤位目前未開放，可到端午公告牌查看活動。")
		return
	var target:Vector2i=World.DRAGON_BOAT.DOCK if site=="board" else sites[site]
	var start:=Vector2i(Vector2(person.x,person.y).floor())
	var stamp:=[start,own_id,target,sites,hash(data.get("objects",{})),hash(data.get("edges",{})),
		hash(data.get("ground",{})),hash(data.get("forest",{})),hash(data.get("removed",{}))]
	if stamp==home_route_stamp:return
	home_route_stamp=stamp
	var goals:Array[Vector2i]=[]
	for offset:Vector2i in [Vector2i.DOWN,Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP]:
		goals.append(target+offset)
	var local:=World.new()
	local.state=data
	local._region=World.DRAGON_BANK.REGION
	home_route_cells=local.walk_route(own_id,start,goals,Rect2i(Vector2i.ZERO,World.SIZE))
	if not home_route_cells.is_empty():home_route_cells.push_front(start)
	var title:String=World.DRAGON_BANK.TITLES.get(site,"端午公告牌")
	var guidance:="已到%s"%title if start in goals else ("%s · 步行 %d 格"%[title,home_route_cells.size()-1] if not home_route_cells.is_empty() else "目前沒有通往%s的路。"%title)
	home_route_hint.emit(guidance)

func draw_home_route(origin:Vector2)->void:
	if home_route_cells.size()<2:return
	var points:=PackedVector2Array()
	for cell:Vector2i in home_route_cells:points.append(origin+(Vector2(cell)+Vector2(0.5,0.5))*SCALE)
	draw_polyline(points,Color("365352"),5.0)
	draw_polyline(points,Color("edc85f"),2.0)
	draw_circle(points[-1],5.0,Color("365352"))
	draw_circle(points[-1],3.0,Color("ffe6a2"))

func set_walking_site(site:Dictionary) -> void:
	walking_site=site
	walking_site_route_stamp.clear()
	walking_site_route_cells.clear()
	if site.is_empty():walking_site_hint.emit("Esc 回到島上")
	else:refresh_walking_site_route()
	queue_redraw()

func refresh_walking_site_route() -> void:
	if walking_site.is_empty():return
	var region:=str(data.get("region_id","home"))
	if region!=walking_site.region:
		set_walking_site({})
		return
	match walking_site.get("activity",""):
		OreRoute.ACTION:walking_site=OreRouteUI.walking_site(data)
		LanyangUI.WATER_ROUTE:walking_site=LanyangUI.walking_site(data)
		SaltUI.WALK_ROUTE:walking_site=SaltUI.walking_site(data)
		World.DONGGANG_SHIPWRIGHT.ACTION:walking_site=DonggangUI.walking_site(data)
		"tea_workshop":walking_site=tea_walking_site(data,own_id)
		MINE_WALK_ACTIVITY:walking_site=mine_walking_site(data,own_id,str(walking_site.get("mine_site","")))
	if walking_site.is_empty():
		set_walking_site({})
		return
	var person:Dictionary=data.get("players",{}).get(own_id,{})
	if person.is_empty():return
	var pos:=Vector2(person.x,person.y)
	var start:=Vector2i(pos.floor())
	var target:Vector2i=walking_site.cell
	var reach:=float(walking_site.get("reach",3.2))
	var near:=pos.distance_to(Vector2(target)+Vector2(0.5,0.5))<=reach
	var approaches:Array=walking_site.get("approaches",[])
	var has_approaches:=walking_site.has("approaches")
	if has_approaches:near=near and start in approaches
	var fish:=str(walking_site.get("fish",""))
	var available:=near and not fish.is_empty() and World.fishing_available_at(data,region,target,fish)
	var stamp:=[own_id,start,near,walking_site,hash(data.get("objects",{})),hash(data.get("edges",{})),hash(data.get("ground",{})),
		hash(data.get("forest",{})),hash(data.get("removed",{})),World.STONE_WORKSHOP.bridge_open(data),available]
	if stamp==walking_site_route_stamp:return
	walking_site_route_stamp=stamp
	walking_site_route_cells.clear()
	var title:=str(walking_site.label)
	if walking_site.get("paused",false):
		walking_site_hint.emit(str(walking_site.note))
		return
	if near:
		if fish.is_empty():walking_site_hint.emit(str(walking_site.get("arrived","已到%s・可查看車票"%title)))
		else:
			var suffix:="目前可遇到" if available else "目前條件不適合釣"
			walking_site_hint.emit("已到%s・%s%s"%[title,suffix,World.FISH[fish].name])
		return
	# A land approach can serve a destination on water or on an occupied tile.
	var goals:Array[Vector2i]=[]
	var radius:=maxf(0.0,reach-sqrt(0.5))
	var extent:=floori(radius)
	if has_approaches:goals.assign(approaches)
	else:
		for y in range(-extent,extent+1):
			for x in range(-extent,extent+1):
				var offset:=Vector2i(x,y)
				if offset.length_squared()<=radius*radius:goals.append(target+offset)
	var local:=World.new()
	local.state=data
	local._region=region
	var mine_depth:=World.MINES.depth_of(region)
	var bounds:=MineLayout.bounds(mine_depth) if mine_depth>0 else Rect2i(Vector2i.ZERO,World.SIZE)
	walking_site_route_cells=local.walk_route(own_id,start,goals,bounds)
	var note:=str(walking_site.get("note",""))
	var detail:="\n"+note if not note.is_empty() else ""
	if walking_site_route_cells.is_empty():
		walking_site_hint.emit("目前沒有通往%s的路。"%title+detail)
	else:
		walking_site_hint.emit("前往%s・步行 %d 格"%[title,walking_site_route_cells.size()]+detail)
		walking_site_route_cells.push_front(start)

func _draw_walking_site_route(base:Vector2,cell_scale:float,cells:Rect2i) -> void:
	if walking_site.is_empty() or walking_site.get("paused",false) or not cells.has_point(walking_site.cell):return
	var dark:=Color("365352")
	var light:=Color("ffe6a2")
	for i in range(1,walking_site_route_cells.size()):
		var previous:=walking_site_route_cells[i-1]
		var next:=walking_site_route_cells[i]
		if not cells.has_point(previous) or not cells.has_point(next):continue
		var from:=base+(Vector2(previous)+Vector2(0.5,0.5))*cell_scale
		var to:=base+(Vector2(next)+Vector2(0.5,0.5))*cell_scale
		if i==1:from=from.lerp(to,0.5)
		draw_line(from,to,dark,5.0,true)
		draw_line(from,to,light,2.0,true)
	var at:=base+(Vector2(walking_site.cell)+Vector2(0.5,0.5))*cell_scale
	draw_arc(at,9.0,0.0,TAU,24,dark,5.0,true)
	draw_arc(at,9.0,0.0,TAU,24,light,2.0,true)

func configure_oar(site:Vector2i,editable:bool)->void:
	oar_focus=site
	if editable:
		oar_world=World.new()
		update_world(data,own_id)
		mouse_filter=Control.MOUSE_FILTER_STOP
		focus_mode=Control.FOCUS_ALL
	queue_redraw()

func _gui_input(event:InputEvent)->void:
	if oar_scale<=0.0:return
	if map_signal_mode and oar_world==null:
		if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT and event.pressed:
			var cell:=Vector2i(((event.position-oar_base)/oar_scale).floor())
			if try_signal_cell(cell):grab_focus()
			accept_event()
			return
		if not event.is_pressed():return
		var step:=Vector2i.ZERO
		if event.is_action_pressed("ui_left"):step=Vector2i.LEFT
		elif event.is_action_pressed("ui_right"):step=Vector2i.RIGHT
		elif event.is_action_pressed("ui_up"):step=Vector2i.UP
		elif event.is_action_pressed("ui_down"):step=Vector2i.DOWN
		if step==Vector2i.ZERO:return
		var cell:=map_signal_candidate if map_signal_candidate!=Vector2i(-1,-1) else Vector2i(map_signal_player_center.floor())
		if not oar_cells.has_point(cell):cell=Vector2i(map_signal_player_center.floor())
		while true:
			cell+=step
			if not oar_cells.has_point(cell) or try_signal_cell(cell):break
		accept_event()
		return
	if oar_world==null:return
	if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT and event.pressed:
		var cell:=Vector2i(((event.position-oar_base)/oar_scale).floor())
		if try_oar_cell(cell):grab_focus()
		accept_event()
		return
	if not event.is_pressed():return
	var step:=Vector2i.ZERO
	if event.is_action_pressed("ui_left"):step=Vector2i.LEFT
	elif event.is_action_pressed("ui_right"):step=Vector2i.RIGHT
	elif event.is_action_pressed("ui_up"):step=Vector2i.UP
	elif event.is_action_pressed("ui_down"):step=Vector2i.DOWN
	if step==Vector2i.ZERO:return
	var saved:Dictionary=data.get("objects",{}).get(World.key(oar_focus),{})
	var cell:=oar_candidate if oar_candidate!=World.OAR_SIGN.NO_CELL else World.OAR_SIGN.cell(saved.get(World.OAR_SIGN.FIELD))
	if not oar_cells.has_point(cell):cell=oar_focus
	while true:
		cell+=step
		if not oar_cells.has_point(cell) or try_oar_cell(cell):break
	accept_event()

func try_oar_cell(cell:Vector2i)->bool:
	if oar_world==null or not oar_cells.has_point(cell) or not oar_world.is_land(cell) or oar_world.water(cell):return false
	if cell!=oar_candidate and reduced_motion:
		if oar_pin_tween:oar_pin_tween.kill()
		set_oar_pin_pulse(0.0)
	elif cell!=oar_candidate:
		if oar_pin_tween:oar_pin_tween.kill()
		set_oar_pin_pulse(1.0)
		oar_pin_tween=create_tween()
		oar_pin_tween.tween_method(set_oar_pin_pulse,1.0,0.0,0.32)
	oar_candidate=cell
	oar_target_selected.emit(cell)
	queue_redraw()
	return true

func set_oar_pin_pulse(value:float)->void:
	oar_pin_pulse=value
	queue_redraw()

func _signal_cell_valid(cell:Vector2i)->bool:
	if not oar_cells.has_point(cell):return false
	if (Vector2(cell)+Vector2(0.5,0.5)-map_signal_player_center).length()>4.0:return false
	var region:=str(data.get("region_id","home"))
	if not World.land(cell,region):return false
	return not (World.home_water(cell,World.STONE_WORKSHOP.bridge_open(data)) if region==World.REGIONS.HOME else World.REGIONS.water(cell,region))

func try_signal_cell(cell:Vector2i)->bool:
	if not map_signal_mode:return false
	if not _signal_cell_valid(cell):return false
	if cell!=map_signal_candidate and reduced_motion:
		if oar_pin_tween:oar_pin_tween.kill()
		set_oar_pin_pulse(0.0)
	elif cell!=map_signal_candidate:
		if oar_pin_tween:oar_pin_tween.kill()
		set_oar_pin_pulse(1.0)
		oar_pin_tween=create_tween()
		oar_pin_tween.tween_method(set_oar_pin_pulse,1.0,0.0,0.32)
	map_signal_candidate=cell
	map_signal_position.emit(cell)
	queue_redraw()
	return true

func activate_map_signal(player_pos:Vector2)->void:
	map_signal_player_center=player_pos
	map_signal_mode=true
	mouse_filter=Control.MOUSE_FILTER_STOP
	focus_mode=Control.FOCUS_ALL
	var start:=Vector2i(player_pos.floor())
	map_signal_candidate=Vector2i(-1,-1)
	if _signal_cell_valid(start):
		map_signal_candidate=start
		map_signal_position.emit(start)
	else:
		for r in range(1,6):
			var found:=false
			for dy in range(-r,r+1):
				for dx in range(-r,r+1):
					if absi(dx)+absi(dy)==r:
						var c:=start+Vector2i(dx,dy)
						if _signal_cell_valid(c):
							map_signal_candidate=c
							map_signal_position.emit(c)
							found=true
							break
				if found:break
			if found:break
	queue_redraw()

func deactivate_map_signal()->void:
	map_signal_mode=false
	map_signal_candidate=Vector2i(-1,-1)
	if oar_world==null:
		mouse_filter=Control.MOUSE_FILTER_IGNORE
		focus_mode=Control.FOCUS_NONE
	queue_redraw()

func _draw() -> void:
	if data.is_empty() or font==null:return
	var region:=str(data.get("region_id","home"))
	var local_world:=World.new()
	local_world.state=data
	local_world._region=region
	var viewer:Dictionary=data.players.get(own_id,{})
	var show_resources:=World.gathering_level(viewer)>=World.RESOURCE_MAP_LEVEL
	var has_walkway:=World.REGIONS.TRANSIT_WALKWAYS.has(region)
	var origin:=Vector2((size.x-560)/2,0)
	if region.begins_with("mine_"):
		draw_mine_map(origin,region)
		return
	if TransitArt.NAMES.has(region):
		draw_transit_map(origin,region)
		return
	if region in World.TRANSIT.TEA_STOPS:
		draw_tea_map(origin,region)
		return
	if region==Springs.REGION:
		draw_springs_map(origin,viewer)
		return
	if region==Jibei.REGION:
		draw_jibei_map(origin,viewer)
		return
	if region==World.DADAOCHENG_STREET.REGION:
		draw_dadaocheng_map(origin)
		return
	if region==World.DONGSHI_HARBOR.REGION:
		draw_dongshi_map(origin)
		return
	if region==Xingang.REGION:
		draw_xingang_map(origin)
		return
	if region==Pinglin.REGION:
		draw_pinglin_map(origin)
		return
	if region==World.XINSHE_MARKET.REGION:
		draw_xinshe_map(origin)
		return
	if region==World.PINGXI_STREET.REGION:
		draw_pingxi_map(origin)
		return
	if region in [World.MADOU.REGION,World.QIGU.REGION]:
		draw_southern_coast_map(origin,region==World.QIGU.REGION)
		return
	if region==World.MEINONG_FARM.REGION:
		draw_meinong_map(origin)
		return
	if region==World.NANLIAO_HARBOR.REGION:
		draw_nanliao_map(origin)
		return
	if region==Transit.XINPU_REGION:
		draw_xinpu_map(origin)
		return
	if region==Transit.YUANLI_REGION:
		draw_yuanli_map(origin)
		return
	if region==Transit.DONGGANG_REGION:
		draw_donggang_map(origin)
		return
	if region==Transit.HAIKOU_REGION:
		draw_haikou_map(origin)
		return
	if region==Transit.CHISHANG_REGION:
		draw_chishang_map(origin)
		return
	if region==Transit.SANYI_REGION:
		draw_sanyi_map(origin)
		return
	if region==Transit.FUCHENG_REGION:
		draw_fucheng_map(origin)
		return
	if region==Transit.MAGONG_REGION:
		draw_magong_map(origin)
		return
	if region==Transit.LUKANG_REGION:
		draw_lukang_map(origin)
		return
	draw_rect(Rect2(origin,Vector2(560,420)),Color("92c6be"))
	for y in range(World.SIZE.y):
		for x in range(World.SIZE.x):
			var p:=Vector2i(x,y)
			var k:=World.key(p)
			var at:=origin+Vector2(p)*SCALE
			var water:=not Flower.land(p) if region==Flower.REGION else local_world.water(p)
			if water:
				if (region==Bamboo.REGION and Bamboo.water(p)) or (region==StarGarden.REGION and StarGarden.POOL.has_point(p)):
					draw_rect(Rect2(at,Vector2.ONE*SCALE),Color("619d9f") if region==Bamboo.REGION else Color("7d88ad"))
				if region=="home" and Coast.FISHING_WATER.has_point(p):
					draw_rect(Rect2(at,Vector2.ONE*SCALE),Color("619d9f"))
				if region=="home" and Coast.STAR_POOL.has_point(p):
					draw_rect(Rect2(at,Vector2.ONE*SCALE),Color("487e81"))
				continue
			var tint:=Color("b8a596") if region=="jinguashi" else Color("bad298")
			if data.crops.has(k):tint=Color("9e7b55")
			elif data.ground.has(k):tint=Color("d5b27e")
			elif has_walkway and World.REGIONS.transit_walkway(p,region):tint=TRANSIT_WALKWAY_COLOR
			elif region==Flower.REGION:
				if Flower.NURSERY_BEDS.has_point(p):tint=Color("d6ac7b")
				elif Flower.SHED.has_point(p):tint=Color("a48468")
				elif Flower.GARDEN.has_point(p):tint=Color("8eb277")
			elif region==Bamboo.REGION:
				if Bamboo.TEA_BEDS.has_point(p):tint=Color("af8c62")
				elif y in [25,26] and x<23:tint=Color("ded2a2")
			elif region==StarGarden.REGION:
				tint=Color("ded2ba") if y in [25,26] else Color("b9b0c8")
			elif region=="home":
				if Coast.boardwalk(p) or Coast.ferry_walk(p) or (data.get("wangan_star_walk",false) and Coast.star_boardwalk(p)):tint=Color("bc8d60")
				elif Coast.shore_cell(p) or Coast.star_shore(p):tint=Color("e3ca96")
				elif World.VILLAGE_LAYOUT.path_at(Vector2(p)+Vector2(0.5,0.5)):tint=Color("ded2a2")
			draw_rect(Rect2(at,Vector2.ONE*SCALE),tint)
			if data.objects.has(k) or data.get("roofs",{}).has(k):
				draw_rect(Rect2(at+Vector2.ONE,Vector2(5,5)),Color("a76e58"))
				continue
			var resource:=local_world.resource(p)
			if show_resources and not local_world.protected(p):
				match resource:
					"tree": draw_rect(Rect2(at+Vector2.ONE,Vector2(5,5)),Color("287043"))
					"rock": draw_rect(Rect2(at+Vector2.ONE,Vector2(5,5)),Color("53687e"))
					"grass": draw_rect(Rect2(at+Vector2(2,2),Vector2(3,3)),Color("b18639"))
			elif resource in ["tree","sapling"]:
				draw_rect(Rect2(at+Vector2(2,2),Vector2(3,3)),Color("6e9a61"))
			elif resource=="rock":
				draw_rect(Rect2(at+Vector2(2,2),Vector2(3,3)),Color("8e9a8a"))
	var sign_info:=return_sign(region,int(viewer.get("exploration_points",0)))
	if not sign_info.is_empty():
		if region==Salt.REGION:
			draw_string(font,origin+Vector2(12,67),sign_info.hint,HORIZONTAL_ALIGNMENT_LEFT,530,14,Color("244847"))
		else:
			draw_return_sign(origin,origin+(Vector2(sign_info.cell)+Vector2(0.5,0.5))*SCALE,sign_info.hint)
	# Landmarks are separate from player markers so nobody's location is hidden.
	if region==World.DRAGON_BANK.REGION:draw_home_route(origin)
	if region=="home":
		draw_home_route(origin)
		if home_route.begins_with(World.ROAD_PROJECT.ROUTE_PREFIX):
			var plan:Dictionary=data.get(World.ROAD_PROJECT.VIEW_KEY,{})
			for id:String in World.ROAD_PROJECT.STOPS:
				var station:Vector2i=World.ROAD_PROJECT.STOPS[id].cell
				var mark:=origin+(Vector2(station)+Vector2(0.5,0.5))*SCALE
				draw_circle(mark,5,Color("35473e"))
				draw_circle(mark,3,Color("50c4a7") if id in plan.get("connected",[]) else Color("eec889"))
		if home_route.begins_with(World.SHOP_STREET.VIEW_KEY):
			for tile:Vector2i in World.SHOP_STREET.paving_cells():
				draw_rect(Rect2(origin+Vector2(tile)*SCALE,Vector2(SCALE,SCALE)),Color("baa776"))
			for id:String in World.SHOP_STREET.STOPS:
				var tile:Vector2i=World.SHOP_STREET.STOPS[id].cell
				var mark:=origin+(Vector2(tile)+Vector2(0.5,0.5))*SCALE
				draw_circle(mark,4,Color("553a2e"))
				draw_circle(mark,2,Color("ebd298"))
		var festival := _festival_destination()
		if not festival.is_empty():
			var festival_pin := origin + (Vector2(festival.cell) + Vector2(0.5, 0.5)) * SCALE
			draw_circle(festival_pin, 6, Color("65412c"))
			draw_circle(festival_pin, 4, Color("f5c875"))
		var seed_fair:=World.WANGAN_SEED_FAIR
		var fair_stops:Dictionary=data.get(seed_fair.VIEW_KEY,{}).get("sites",{})
		for role:String in seed_fair.ROLES:
			if not fair_stops.has(role):continue
			var tile:Vector2i=fair_stops[role]
			var site:=origin+(Vector2(tile)+Vector2(0.5,0.5))*SCALE
			draw_circle(site,4.0,Color("f4e9cf"))
			draw_circle(site,2.5,Color("446947"))
			if tile==festival_pin and (role=="desk" or tile!=fair_stops.get("desk")):
				draw_arc(site,8.0,0.0,TAU,20,Color("8b482e"),1.8,true)
				draw_string(font,site+Vector2(10,21),str(seed_fair.ROLES_TITLE[role]),HORIZONTAL_ALIGNMENT_LEFT,-1,14,Color("3d5c3f"))
		var loan_cell:=_loan_route_cell()
		if loan_cell!=World.PUBLIC_TILLER.NO_SITE:
			var loan_pin:=origin+(Vector2(loan_cell)+Vector2(0.5,0.5))*SCALE
			draw_circle(loan_pin,6,Color("34554d"))
			draw_circle(loan_pin,4,Color("e9bf60"))
			var loan_item:=World.PUBLIC_TILLER.ITEM if home_route=="tiller" else "reinforced_pick"
			draw_texture_rect(Items.icon(loan_item),Rect2(loan_pin+Vector2(8,0),Vector2(22,22)),false)
		var grove:=World.WOODLAND.GROVE
		var grove_mark:=origin+Vector2(grove.end.x-0.5,grove.get_center().y+0.5)*SCALE
		mark(grove_mark,Color("527e4f"),false)
		draw_string(font,grove_mark+Vector2(9,4),"西北資源林",HORIZONTAL_ALIGNMENT_LEFT,-1,13,Color("35533f"))
		if data.has("can_build_public_plot"):
			var plot:=World.PUBLIC_BUILD_PLOT
			var bounds:=Rect2(origin+Vector2(plot.position)*SCALE,Vector2(plot.size)*SCALE)
			var outline:=Color("35533f") if data.can_build_public_plot else Color("9b5440")
			draw_rect(bounds.grow(1.0),Color("fff3d0"),false,3.0)
			draw_rect(bounds,outline,false,1.5)
			draw_string(font,bounds.position+Vector2(-46,-5),"公共施工地",HORIZONTAL_ALIGNMENT_LEFT,-1,13,outline)
		mark(origin+Vector2(40.5,29.5)*SCALE,Color("e0b558"),false)
		draw_string(font,origin+Vector2(36,27)*SCALE,"聚落／種子攤",HORIZONTAL_ALIGNMENT_LEFT,-1,15,Color("35533f"))
		mark(origin+Vector2(45.5,34.5)*SCALE,Color("fff3d0"),false)
		mark(origin+Vector2(54.5,25.5)*SCALE,Color("8b9386"),false)
		draw_string(font,origin+Vector2(49,22)*SCALE,"採石／運入礦料",HORIZONTAL_ALIGNMENT_LEFT,-1,14,Color("35533f"))
		draw_string(font,origin+Vector2(58,30)*SCALE,"河灣橋",HORIZONTAL_ALIGNMENT_LEFT,-1,15,Color("35533f"))
		if not World.STONE_WORKSHOP.bridge_open(data):draw_string(font,origin+Vector2(58,33)*SCALE,"待修復",HORIZONTAL_ALIGNMENT_LEFT,-1,13,Color("617964"))
		draw_wangan_stops(origin)
		draw_fox_finds(origin,viewer)
		if data.get(World.MILL_RESTORATION.SITE_VISIBLE,false):
			var mill_at:=origin+(Vector2(World.MILL_RESTORATION.DOOR)+Vector2(0.5,0.5))*SCALE
			mark(mill_at,Color("9f664b"),false)
			draw_string(font,mill_at+Vector2(7,-10),"渡口磨坊",HORIZONTAL_ALIGNMENT_LEFT,-1,13,Color("35533f"))
		var kitchen_tile:=public_kitchen_marker(data)
		if kitchen_tile!=World.PUBLIC_KITCHEN.NO_CELL:
			var kitchen_at:=origin+(Vector2(kitchen_tile)+Vector2(0.5,0.5))*SCALE
			mark(kitchen_at,Color("9f664b"),false)
			draw_texture_rect(Items.icon("soup"),Rect2(kitchen_at+Vector2(7,-10),Vector2(20,20)),false)
			draw_string(font,kitchen_at+Vector2(12,22),"公共廚房",HORIZONTAL_ALIGNMENT_LEFT,-1,13,Color("35533f"))
		var star_open:bool=data.get("wangan_star_walk",false)
		var star_cell:=Coast.STAR_SAND if star_open else Coast.STAR_REPAIR
		var star_point:=origin+(Vector2(star_cell)+Vector2(0.5,0.5))*SCALE
		mark(star_point,Color("567c70"),false)
		draw_string(font,star_point+Vector2(-126,-9),"星砂潮池・晶砂" if star_open else "星砂步道待修",HORIZONTAL_ALIGNMENT_LEFT,-1,13,Color("244847"))
		if star_open:
			var parcel_point:=origin+(Vector2(Coast.SALT_PARCEL)+Vector2(0.5,0.5))*SCALE
			mark(parcel_point,Color("8f8a6c"),false)
			draw_string(font,parcel_point+Vector2(-126,-9),"北門海鹽包",HORIZONTAL_ALIGNMENT_LEFT,-1,13,Color("244847"))
	var fishing_sites:Dictionary={World.SALT_PAN.REGION:World.SALT_PAN.FISHING_SPOTS,World.REGIONS.Springs.REGION:World.REGIONS.Springs.POOLS,World.REGIONS.Bamboo.REGION:World.REGIONS.Bamboo.POOLS,World.REGIONS.StarGarden.REGION:World.REGIONS.StarGarden.POOLS}
	if fishing_sites.has(region):
		var spots:Dictionary=fishing_sites[region]
		for spot in spots.values():
			var at:=origin+Vector2(spot.water.get_center())*SCALE+Vector2.ONE*SCALE*0.5
			mark(at,Color("426f78"),false)
			draw_texture_rect(Items.icon(spot.fish),Rect2(at+Vector2(10,-12),Vector2(24,24)),false)
			draw_string(font,at+Vector2(36,5),spot.label,HORIZONTAL_ALIGNMENT_LEFT,125,15,Color("244847"))
	if region=="jinguashi":draw_jinguashi_route(origin)
	if region==Salt.REGION:draw_salt_landmarks(origin)
	if region==Flower.REGION:draw_flower_landmarks(origin)
	var landmark:=reserve_landmark(region)
	if not landmark.is_empty():
		var at:=origin+(Vector2(landmark.cell)+Vector2(0.5,0.5))*SCALE
		mark(at,Color("806049"),false)
		var texture:Texture2D=Items.icon(landmark.item) if not str(landmark.item).is_empty() else Shell.icon("journal")
		draw_texture_rect(texture,Rect2(at-Vector2(10,24),Vector2(20,20)),false)
		draw_string(font,at+Vector2(-18,-29),landmark.label,HORIZONTAL_ALIGNMENT_LEFT,-1,14,Color("35533f"))
	if region==Bamboo.REGION:
		var bamboo_at:=origin+(Vector2(Bamboo.CLUMPS[1])+Vector2(0.5,0.5))*SCALE
		mark(bamboo_at,Color("4f704d"),false)
		draw_texture_rect(Items.icon(Bamboo.ITEM),Rect2(bamboo_at+Vector2(-25,-44),Vector2(22,22)),false)
		draw_string(font,bamboo_at+Vector2(-2,-28),"竹材採集區",HORIZONTAL_ALIGNMENT_LEFT,-1,14,Color("35533f"))
	for id in data.players:
		var person:Dictionary=data.players[id]
		var at:=origin+Vector2(person.x,person.y)*SCALE
		mark(at,Color("c96755") if id==own_id else Color("537ea4"),true)
		if id==own_id and region not in ["home","lanyang",Salt.REGION] and region not in World.REGIONS.ANGLING_RESERVES:
			draw_string(font,at+Vector2(9,17),"你在這裡",HORIZONTAL_ALIGNMENT_LEFT,-1,14,Color("8a463e"))
	if region=="home":
		var letter:=letter_target(data,own_id)
		var tea_route:bool=letter.get("tea_route",false)
		if not walking_site.get("hide_onboarding",false) and (letter.personal or tea_route or not data.get("picnic",false)):
			if letter.has("at"):
				var point:=origin+Vector2(letter.at)*SCALE
				if letter.personal or tea_route:
					draw_circle(point,7.0,Color("986742"),false,2.0)
					draw_circle(point,5.0,Color("fff0ad"),false,2.0)
				draw_texture_rect(Shell.icon(str(letter.get("icon","letter"))),Rect2(point-Vector2(12,38 if letter.plot else 30),Vector2(24,24)),false)
			draw_string(font,origin+Vector2(12,26),str(letter.text),HORIZONTAL_ALIGNMENT_LEFT,530,15,Color("35533f"))
		draw_string(font,origin+Vector2(12,47),"澎湖・望安 · 風鈴渡口",HORIZONTAL_ALIGNMENT_LEFT,270,15,Color("35533f"))
		draw_string(font,origin+Vector2(285,47),"潭門港與網垵口地景縮編",HORIZONTAL_ALIGNMENT_RIGHT,255,14,Color("5d543b"))
	elif region.begins_with("mine_"):
		var depth:=int(region.trim_prefix("mine_"))
		draw_string(font,origin+Vector2(12,26),"金瓜石合作礦場・地下第 %d 層"%depth,HORIZONTAL_ALIGNMENT_LEFT,530,15,Color("35533f"))
		var stations:Dictionary={World.MINES.UP:"上階",World.MINES.REST:"休息",World.MINES.SERVICE:"礦務站"}
		if depth<World.MINES.MAX_DEPTH:stations[World.MINES.DOWN]="下階"
		if depth>World.MINES.SHALLOW_DEPTH:stations[World.MINES.LIFT]="升降台"
		for cell in stations:
			var at:=origin+(Vector2(cell)+Vector2(0.5,0.5))*SCALE
			mark(at,Color("e0b558"),false)
			draw_string(font,at+Vector2(-10,-10),stations[cell],HORIZONTAL_ALIGNMENT_LEFT,-1,12,Color("35533f"))
		for site in World.MINES.NODES:
			var at:=origin+(Vector2(site)+Vector2(0.5,0.5))*SCALE
			draw_texture_rect(Shell.icon("pick"),Rect2(at-Vector2(9,9),Vector2(18,18)),false)
	else:
		var exit:=Vector2(World.REGIONS.exit_cell(region))+Vector2(0.5,0.5)
		var point:=origin+exit*SCALE
		if region not in [Salt.REGION,Flower.REGION]:
			draw_texture_rect(Shell.icon("map"),Rect2(point-Vector2(12,30),Vector2(24,24)),false)
		var gate:=World.TRANSIT.point_at(region,Vector2i(exit))
		var caption:String=World.TRANSIT.points(region)[gate].label if not gate.is_empty() else "回風鈴渡口"
		if region==Bamboo.REGION:caption="往貓空"
		if region==StarGarden.REGION:caption="往田尾"
		var caption_offset:=Vector2(12,-13) if region=="jinguashi" else Vector2(12,4)
		if region not in [Salt.REGION,Flower.REGION]:
			draw_string(font,point+caption_offset,caption,HORIZONTAL_ALIGNMENT_LEFT,-1,15,Color("35533f"))
		draw_string(font,origin+Vector2(12,26),"走到路口，按互動鍵開啟旅圖",HORIZONTAL_ALIGNMENT_LEFT,530,15,Color("35533f"))
		var area_title:String={"home":"澎湖・望安・風鈴渡口","lanyang":"宜蘭・蘭陽試作田／水圳與木橋","jinguashi":"新北・金瓜石山城／坑口與運礦軌道","beimen":"臺南・北門鹽田／東岸釣點","tianwei":"彰化・田尾合作花圃","bamboo_grove":"臺北・貓空霧竹溪谷","star_garden":"彰化・星芽庭園"}.get(region,"")
		draw_string(font,origin+Vector2(12,47),area_title,HORIZONTAL_ALIGNMENT_LEFT,530,13,Color("35533f"))
	if region=="lanyang":
		if data.get("picnic",false):
			var dock_pin:=origin+(Vector2(World.DRAGON_BOAT.DOCK)+Vector2(0.5,0.5))*SCALE
			draw_circle(dock_pin,5.0,Color("b3623d"))
			draw_string(font,dock_pin-Vector2(70,8),"端午河岸",HORIZONTAL_ALIGNMENT_LEFT,-1,14,Color("633f2c"))
		var sites:=World.DRAGON_BANK.sites(data)
		if not sites.is_empty():
			var icons:Dictionary={"snacks":"festival_rice_dumpling","crafts":"river_sachet","host":"dragon_boat_model"}
			var label_names:Array[String]=[]
			for site:String in sites:
				var spot:=origin+(Vector2(sites[site])+Vector2(0.5,0.5))*SCALE
				draw_texture_rect(Items.icon(icons[site]),Rect2(spot-Vector2(8,17),Vector2(16,16)),false)
				label_names.append(World.DRAGON_BANK.TITLES[site])
			draw_string(font,origin+Vector2(12,78),"端午正場　"+"・".join(label_names),HORIZONTAL_ALIGNMENT_LEFT,520,14,Color("633f2c"))
		var water_at:=origin+Vector2(33.5,26.5)*SCALE
		draw_texture_rect(Items.icon("loach"),Rect2(water_at-Vector2(12,12),Vector2(24,24)),false)
		draw_string(font,water_at+Vector2(15,5),"水圳釣點",HORIZONTAL_ALIGNMENT_LEFT,-1,14,Color("244847"))
		var task:Dictionary=World.LANYANG_LIFE.next_step(data)
		var cleared:Dictionary=data.get("lanyang_life",{}).get("cleared",{})
		for index in World.LANYANG_LIFE.BLOCKAGES.size():
			var blockage:Vector2i=World.LANYANG_LIFE.BLOCKAGES[index]
			if cleared.has(World.key(blockage)):continue
			var at:=origin+(Vector2(blockage)+Vector2(0.5,0.5))*SCALE
			draw_texture_rect_region(CanalArt.SOURCE,Rect2(at-Vector2(9,9),Vector2(18,18)),CanalArt.BLOCKAGE)
			draw_circle(at+Vector2(-12,0),7,Color("eedcb4"))
			draw_string(font,at+Vector2(-15,4),str(index+1),HORIZONTAL_ALIGNMENT_LEFT,-1,12,Color("35533f"))
		var service:=origin+(Vector2(World.LANYANG_LIFE.SERVICE)+Vector2(0.5,0.5))*SCALE
		if data.get("lanyang_life",{}).get("repaired",false):
			var seen:Array=data.get("history_memory",{}).get("own_memory",{}).get("seen",[])
			for site in World.HISTORY_MEMORY.OBSERVATIONS:
				if World.key(site) not in seen:
					var at:=origin+(Vector2(site)+Vector2(0.5,0.5))*SCALE
					draw_texture_rect(Shell.icon("journal"),Rect2(at-Vector2(10,10),Vector2(20,20)),false)
		mark(service,Color("e0b558"),false)
		draw_string(font,service+Vector2(12,16),"星禾・育苗",HORIZONTAL_ALIGNMENT_LEFT,-1,13,Color("35533f"))
		var progress_text:="水口 %d／3 · ① 北段　② 中段　③ 南段"%cleared.size() if task.id=="clear" else str(task.action)
		var revisit:=canal_revisit(data)
		if not revisit.is_empty():
			draw_canal_revisit(origin,revisit.markers)
			progress_text=revisit.note
		draw_string(font,origin+Vector2(12,378),progress_text,HORIZONTAL_ALIGNMENT_LEFT,530,14,Color("35533f"))
	var minute:=fposmod(float(data.get("time",0.0)),World.WEATHER.DAY_SECONDS)
	var clue:=World.Collections.fishing_forecast(region,viewer,minute)
	if clue.is_empty():clue=World.Collections.water_clues(region,viewer)
	if not clue.is_empty():
		draw_string(font,origin+Vector2(12,355),clue,HORIZONTAL_ALIGNMENT_LEFT,530,14,Color("244847"))
	if show_resources:
		draw_string(font,origin+Vector2(12,334),"採集標記 · 深綠 林木　藍灰 石材　金棕 纖維",HORIZONTAL_ALIGNMENT_LEFT,530,14,Color("244847"))
	if has_walkway:
		draw_rect(Rect2(origin+Vector2(433,405),Vector2(10,10)),TRANSIT_WALKWAY_COLOR)
		draw_string(font,origin+Vector2(449,415),"公共步道",HORIZONTAL_ALIGNMENT_LEFT,-1,14,Color("35533f"))
	draw_map_signals(origin,origin,SCALE)

func draw_jinguashi_route(origin:Vector2) -> void:
	const INK:=Color("3d443a")
	const RAIL:=Color("704d33")
	var center:=origin+Vector2.ONE*SCALE*0.5
	var route:=mine_route(data)
	var rail:=PackedVector2Array()
	for cell:Vector2i in OreRoute.TRACK:rail.append(center+Vector2(cell)*SCALE)
	draw_polyline(rail,Color("f0d4a4"),5.0)
	draw_polyline(rail,RAIL,2.0)
	for stop:Vector2i in OreRoute.STOPS:
		draw_circle(center+Vector2(stop)*SCALE,2.5,RAIL)
	var load_site:=center+Vector2(OreRoute.STOPS[0])*SCALE
	var unload_site:=center+Vector2(OreRoute.STOPS[-1])*SCALE
	draw_string(font,load_site+Vector2(9,-5),"坑口裝礦台",HORIZONTAL_ALIGNMENT_LEFT,-1,13,INK)
	draw_string(font,unload_site+Vector2(-19,36),"卸礦台",HORIZONTAL_ALIGNMENT_LEFT,-1,13,INK)
	draw_line(unload_site,unload_site+Vector2(0,22),RAIL)
	var cart_at:=center+Vector2(route.cell)*SCALE
	var cart_icon:=CartArt.cart_texture(route.loaded)
	draw_circle(cart_at,6.5,Color("ffe9ad"))
	draw_circle(cart_at,4.5,Color("92512b"),false,2.0)
	draw_texture_rect(cart_icon,Rect2(cart_at+Vector2(-12,-28),Vector2(24,24)),false)
	if route.arrived:
		# 抵達後短暫標在展覽位置，用不同的點和文字，不當成運礦台車。
		var exhibit_at:=center+Vector2(OreRoute.STOPS[-1])*SCALE
		draw_circle(exhibit_at+Vector2(0,10),4.5,Color("c9dfd0"))
		draw_circle(exhibit_at+Vector2(0,10),3.0,Color("55785c"))
		draw_string(font,exhibit_at+Vector2(-40,25),"波波的空車",HORIZONTAL_ALIGNMENT_LEFT,-1,12,INK)
	var pan_at:=center+Vector2(World.GOLD_PANNING.SITE)*SCALE
	draw_texture_rect(PanArt.pan_texture(5),Rect2(pan_at+Vector2(-10,0),Vector2(20,20)),false)
	draw_string(font,pan_at+Vector2(14,14),"淘砂處",HORIZONTAL_ALIGNMENT_LEFT,-1,13,INK)
	var gallery_at:=center+Vector2(World.PARTY_CART.SURFACE_PORTAL)*SCALE
	var gallery_open:bool=data.get("party_cart_unlocked",false)
	mark(gallery_at,Color("55785c") if gallery_open else Color("9a6646"),false)
	draw_string(font,gallery_at+Vector2(11,-4),"礦車搬運活動" if gallery_open else "礦車維修中",
		HORIZONTAL_ALIGNMENT_LEFT,-1,13,INK)
	for site in World.JINGUASHI.NODES:
		var at:=center+Vector2(site)*SCALE
		draw_circle(at,2.5,Color("556c74"))
	var sidebar:=origin+Vector2(399,86)
	draw_style_box(preload("res://scripts/inventory_pixel_theme.gd").paper_style(),Rect2(sidebar,Vector2(151,112)))
	draw_string(font,sidebar+Vector2(10,25),"運礦路線",HORIZONTAL_ALIGNMENT_LEFT,-1,16,INK)
	draw_string(font,sidebar+Vector2(10,52),route.note,HORIZONTAL_ALIGNMENT_LEFT,-1,13,INK)
	draw_string(font,sidebar+Vector2(10,76),"紀念空車・不計運礦工資" if route.story else "今日交運 %d／%d 車"%[route.delivered,OreRoute.DAILY],HORIZONTAL_ALIGNMENT_LEFT,-1,13,INK)
	draw_string(font,sidebar+Vector2(10,99),"金環 空車・藍灰 礦點" if route.story else "金環 台車・藍灰 礦點",HORIZONTAL_ALIGNMENT_LEFT,-1,12,INK)

func draw_canal_revisit(origin:Vector2,markers:Array) -> void:
	for point:Dictionary in markers:
		var at:=origin+(Vector2(point.cell)+Vector2(0.5,0.5))*SCALE
		var pin:=at-Vector2(14,0)
		var color:Color={"next":Color("985529"),"checked":Color("4e7138")}.get(point.state,Color("315851"))
		draw_line(at,pin,color,1.0)
		draw_circle(pin,5.0,Color("fff0cc"))
		draw_circle(pin,3.5,color)
		var width:=ceilf(font.get_string_size(point.label,HORIZONTAL_ALIGNMENT_LEFT,-1,12).x)
		var text_at:=pin-Vector2(width+9,0)
		draw_rect(Rect2(text_at-Vector2(4,8),Vector2(width+8,16)),Color("f3e8c4"))
		draw_string(font,text_at+Vector2(0,4),point.label,HORIZONTAL_ALIGNMENT_LEFT,-1,12,color)

func draw_salt_landmarks(origin:Vector2) -> void:
	var landmarks:=salt_landmarks(data,own_id)
	var ink:=Color("315652")
	var warm:=Color("f4e6bc")
	var personal:=Color("8d5335")
	var manual:Rect2i=landmarks.manual
	draw_rect(Rect2(origin+Vector2(manual.position)*SCALE,Vector2(manual.size)*SCALE),Color("578883"),false,2.0)
	var scenic:=Salt.HERITAGE_VIEW
	draw_rect(Rect2(origin+Vector2(scenic.position)*SCALE,Vector2(scenic.size)*SCALE),Color("b9a080"),false,2.0)
	var plot:Rect2i=landmarks.plot
	if plot.has_area():
		var corner:=origin+Vector2(plot.position)*SCALE
		draw_rect(Rect2(corner,Vector2(plot.size)*SCALE),personal,false,2.0)
		draw_string(font,corner+Vector2(0,-4),"你的鹽田",HORIZONTAL_ALIGNMENT_LEFT,-1,12,personal)
	for cell:Vector2i in landmarks.names:
		var at:=origin+(Vector2(cell)+Vector2(0.5,0.5))*SCALE
		var title:String=landmarks.names[cell]
		var width:=ceilf(font.get_string_size(title,HORIZONTAL_ALIGNMENT_LEFT,-1,12).x)
		var caption_at:=at+Vector2(7,0)
		if cell==Salt.BRINE_TANK or cell==Salt.APPRENTICE_CHEST:caption_at.x=at.x-width-7
		if cell==Salt.TRANSFER:caption_at.y+=14
		draw_circle(at,4.0,warm)
		draw_circle(at,2.5,ink)
		draw_rect(Rect2(caption_at-Vector2(3,8),Vector2(width+6,16)),warm)
		draw_string(font,caption_at+Vector2(0,4),title,HORIZONTAL_ALIGNMENT_LEFT,-1,12,ink)
	var target:Vector2i=landmarks.target
	if target.x>=0 and not walking_site.has("salt_site"):
		var at:=origin+(Vector2(target)+Vector2(0.5,0.5))*SCALE
		draw_circle(at,7.0,warm,false,3.0)
		draw_circle(at,7.0,personal,false,1.0)
	if not landmarks.note.is_empty() and walking_site.get("salt_site","")!="heritage":
		draw_string(font,origin+Vector2(12,381),landmarks.note,HORIZONTAL_ALIGNMENT_LEFT,530,14,ink)

func draw_fox_finds(origin:Vector2,viewer:Dictionary)->void:
	var clues:=World.Fox.visible_clues(World,data,viewer)
	for cell:Vector2i in clues:
		var point:=origin+(Vector2(cell)+Vector2(0.5,0.5))*SCALE
		var item:="seaweed" if cell==World.SEAWEED_CELL else World.WANGAN_COAST.SHELL_ITEM
		var offset:=Vector2(16,-11) if item=="seaweed" else Vector2(-120,-10)
		draw_circle(point,10.0,Color("fff3bc"),false,2.0)
		draw_texture_rect(Items.icon(item),Rect2(point+offset,Vector2(19,19)),false)
		draw_string(font,point+offset+Vector2(22,14),clues[cell],HORIZONTAL_ALIGNMENT_LEFT,-1,14,Color("244847"))

func draw_wangan_stops(origin:Vector2)->void:
	var panel:=Rect2(origin+Vector2(10,55),Vector2(147,213))
	draw_style_box(preload("res://scripts/inventory_pixel_theme.gd").paper_style(),panel)
	for index in WANGAN_STOPS.size():
		var stop:Array=WANGAN_STOPS[index]
		var at:=origin+(Vector2(stop[0])+Vector2(0.5,0.5))*SCALE
		var row:=panel.position+Vector2(15,17+index*22)
		draw_wangan_number(at,index+1)
		draw_wangan_number(row,index+1)
		draw_string(font,row+Vector2(14,5),stop[1],HORIZONTAL_ALIGNMENT_LEFT,-1,13,Color("35533f"))
	draw_string(font,panel.position+Vector2(12,154),"沿淺色小徑下南岸",HORIZONTAL_ALIGNMENT_LEFT,-1,12,Color("5d543b"))
	draw_line(panel.position+Vector2(12,165),panel.position+Vector2(135,165),Color("bcac87"))
	var time:=float(data.get("time",0.0))
	var tide_text:="現在・漲潮" if Coast.high_tide(time) else "現在・退潮"
	draw_string(font,panel.position+Vector2(12,184),tide_text,HORIZONTAL_ALIGNMENT_LEFT,-1,13,Color("355b56"))
	draw_string(font,panel.position+Vector2(12,201),Coast.next_tide_text(time),HORIZONTAL_ALIGNMENT_LEFT,-1,12,Color("5d543b"))
	if data.get("wangan_star_walk",false):
		var dock:=origin+(Vector2(Coast.DOCK_ORDERS)+Vector2(0.5,0.5))*SCALE
		draw_texture_rect(Shell.icon("letter"),Rect2(dock-Vector2(9,9),Vector2(18,18)),false)
		draw_string(font,dock+Vector2(11,27),"碼頭訂單",HORIZONTAL_ALIGNMENT_LEFT,-1,13,Color("244847"))

func draw_wangan_number(at:Vector2,index:int)->void:
	draw_circle(at,8,Color("eedcb4"))
	draw_circle(at,6.5,Color("3b6359"))
	draw_string(font,at+Vector2(-3.5,4),str(index),HORIZONTAL_ALIGNMENT_LEFT,-1,11,Color("fff4d7"))

func draw_tea_map(origin:Vector2,region:String) -> void:
	var growing:=region==Tea.MAOKONG
	var ink:=Color("355342")
	var paper:=Color("f4e5c4")
	var scale_value:=13.0
	var base:=origin+Vector2(76,78)-Vector2(8,12)*scale_value
	var center:=base+Vector2.ONE*scale_value*0.5
	draw_rect(Rect2(origin,Vector2(560,420)),Color("94ada0") if growing else Color("a7a59a"))
	for y in range(12,31):
		for x in range(8,38):
			var cell:=Vector2i(x,y)
			if not World.land(cell,region):continue
			var lane:=y in [19,20,21] or (x in [22,23,24] and y in range(21,27))
			var tint:=Color("c2cca2") if growing else Color("c6b09c")
			if lane:tint=Color("dfc9a3")
			elif growing and y in [23,25,27,29] and x in range(24,34):tint=Color("73935c")
			if y==17 and World.REGIONS.tea_blocked(cell,region):
				tint=Color("8d745b")
			draw_rect(Rect2(base+Vector2(cell)*scale_value,Vector2.ONE*scale_value),tint)
	draw_string(font,origin+Vector2(18,34),"臺北・貓空合作茶園" if growing else "新北・鶯歌合作陶坊",HORIZONTAL_ALIGNMENT_LEFT,-1,19,ink)
	var gates:Dictionary=World.TRANSIT.points(region)
	var stop:Dictionary=gates.transfer
	var sites:Array=[
		[stop.cell,stop.label,TransitArt.icon("station"),Vector2(-22,25)],
		[Tea.TEA_NPC,"茶茶",Shell.icon("journal"),Vector2(-18,-27)],
		[Tea.ROASTER,"烘焙台",TeaArt.icon("tea_light"),Vector2(-19,-27)],
		[Tea.PACKER,"包裝寄運",TeaArt.icon("wrapped_jar"),Vector2(19,-5)]
	] if growing else [
		[stop.cell,stop.label,TransitArt.icon("station"),Vector2(-22,25)],
		[Tea.POTTER,"陶師",Shell.icon("journal"),Vector2(-18,-27)],
		[Tea.KILN,"製罐窯",TeaArt.icon("tea_jar"),Vector2(19,-7)],
		[Tea.CLAY,"備土台",TeaArt.icon("clay"),Vector2(19,6)]
	]
	if growing and World.TEA_REVISIT.house_open(data):
		sites.append([World.TEA_REVISIT.HOUSE_SITE,"茶屋展示桌",Items.icon(World.TEA_REVISIT.TEAWARE_ITEM),Vector2(-76,10)])
	for site:Array in sites:
		var at:=center+Vector2(site[0])*scale_value
		mark(at,Color("806049"),false)
		draw_texture_rect(site[2],Rect2(at-Vector2(9,18),Vector2(18,18)),false)
		draw_string(font,at+site[3],site[1],HORIZONTAL_ALIGNMENT_LEFT,-1,13,ink)
	if growing:
		for cell:Vector2i in Tea.TEA_NODES:
			var at:=center+Vector2(cell)*scale_value
			draw_texture_rect(TeaArt.icon("tea_bush"),Rect2(at-Vector2(9,11),Vector2(18,18)),false)
		draw_string(font,center+Vector2(Tea.TEA_NODES[0])*scale_value+Vector2(-11,28),"採茶區",HORIZONTAL_ALIGNMENT_LEFT,-1,13,ink)
	var guide:=tea_map_guide(data,own_id)
	if not guide.is_empty():
		if walking_site.is_empty():
			var at:=center+Vector2(guide.target)*scale_value
			draw_circle(at,9.0,paper,false,4.0)
			draw_circle(at,9.0,Color("9c5936"),false,1.5)
		var note:="下一步・"+str(guide.title)
		if guide.travelling:note="從轉乘站前往%s・%s"%[guide.destination,guide.title]
		draw_string(font,origin+Vector2(18,373),note,HORIZONTAL_ALIGNMENT_LEFT,524,15,ink)
	var map_cells:=Rect2i(8,12,30,19)
	_draw_walking_site_route(base,scale_value,map_cells)
	for id in data.players:
		var person:Dictionary=data.players[id]
		mark(base+Vector2(person.x,person.y)*scale_value,Color("c96755") if id==own_id else Color("537ea4"),true)
	var legend:="紅點是你 · 藍點是朋友 · 淺色線指向下一站" if not walking_site.is_empty() else "紅點是你 · 藍點是朋友 · 褐色環標出下一站"
	draw_string(font,origin+Vector2(18,403),legend,HORIZONTAL_ALIGNMENT_LEFT,524,14,ink)
	draw_map_signals(origin,base,scale_value,map_cells)

func draw_transit_map(origin:Vector2,region:String)->void:
	var plaza:Rect2i=World.TRANSIT.PLAZA
	var scale_value:=15.0
	var base:=origin+Vector2(47,76)-Vector2(plaza.position)*scale_value
	draw_rect(Rect2(origin,Vector2(560,420)),Color("a5beb6"))
	draw_rect(Rect2(base+Vector2(plaza.position)*scale_value,Vector2(plaza.size)*scale_value),Color("dfc9a0"))
	for footprint:Rect2i in World.TRANSIT.BUILDINGS[region]:
		draw_rect(Rect2(base+Vector2(footprint.position)*scale_value,Vector2(footprint.size)*scale_value),Color("997960"))
	if World.TRANSIT.VEHICLES.has(region):
		var footprint:Rect2i=World.TRANSIT.VEHICLES[region]
		draw_rect(Rect2(base+Vector2(footprint.position)*scale_value,Vector2(footprint.size)*scale_value),Color("64867b"))
	draw_string(font,origin+Vector2(18,29),TransitArt.NAMES[region],HORIZONTAL_ALIGNMENT_LEFT,-1,19,Color("314e40"))
	for gate in World.TRANSIT.points(region):
		var point:Dictionary=World.TRANSIT.points(region)[gate]
		var at:=base+(Vector2(point.cell)+Vector2(0.5,0.5))*scale_value
		# 回渡口的「交通船・轉乘」沒有船隻圖，用中性的站房圖示，不畫成公車。
		var kind:String={"火車":"train","公車":"bus","接駁":"bus"}.get(point.mode,"station")
		var sprite:=TransitArt.icon(kind)
		if sprite:draw_texture_rect(sprite,Rect2(at-Vector2(20,36),Vector2(40,30)),false)
		mark(at,Color("f9de88"),false)
		draw_string(font,at+Vector2(-37,21),point.label,HORIZONTAL_ALIGNMENT_LEFT,-1,14,Color("314e40"))
	for id in data.players:
		var person:Dictionary=data.players[id]
		mark(base+Vector2(person.x,person.y)*scale_value,Color("c96755") if id==own_id else Color("537ea4"),true)
	var sign_info:=return_sign(region,int(data.players.get(own_id,{}).get("exploration_points",0)))
	if not sign_info.is_empty():
		draw_return_sign(origin,base+(Vector2(sign_info.cell)+Vector2(0.5,0.5))*scale_value,sign_info.hint)
	draw_string(font,origin+Vector2(18,381),"依站牌轉乘 · 棕色建物 · 綠色停靠區",HORIZONTAL_ALIGNMENT_LEFT,-1,15,Color("314e40"))
	draw_string(font,origin+Vector2(18,403),"紅點是你 · 藍點是朋友",HORIZONTAL_ALIGNMENT_LEFT,-1,14,Color("314e40"))
	draw_map_signals(origin,base,scale_value,plaza)

static func springs_sites(indoor:bool,bath_ready:bool) -> Array:
	if indoor:
		return [[Springs.INN_EXIT,"旅舍出口"],[Vector2i(61,22),"暖被床"],[Vector2i(66,24),"暖茶桌"],[Vector2i(69,22),"更衣櫃"]]
	return [
		[World.REGIONS.exit_cell(Springs.REGION),"回程站牌"],
		[World.RESIDENT_BOND.SPRING_CELL,"暖暖"],
		[Springs.INN_DOOR,"暖泉旅舍入口"],
		[Springs.BATH_ENTRANCE,"公共泡腳池" if bath_ready else "公共泡腳池・待修"],
		[Springs.POOLS.spring.water.get_center(),Springs.POOLS.spring.label],
		[Springs.POOLS.upland.water.get_center(),Springs.POOLS.upland.label],
	]

func draw_springs_map(origin:Vector2,viewer:Dictionary) -> void:
	var indoor:=Springs.in_inn(viewer)
	var area:Rect2i=Springs.INN_ROOM if indoor else Springs.LAND
	var scale_value:=24.0 if indoor else 9.0
	var base:=origin+Vector2(24,82)-Vector2(area.position)*scale_value
	draw_rect(Rect2(origin,Vector2(560,420)),Color("eee1c3") if indoor else Color("9ab9ac"))
	for y in range(area.position.y,area.end.y):
		for x in range(area.position.x,area.end.x):
			var cell:=Vector2i(x,y)
			var tint:=Color("c7d1a7")
			if indoor:
				tint=Color("8a6a55") if Springs.room_blocked(cell) else Color("d6b380")
				if cell==Springs.INN_EXIT:tint=Color("ece0bb")
			elif not Springs.spot(cell).is_empty():tint=Color("619b9f")
			elif Springs.INN_FOOTPRINT.has_point(cell) or Springs.BATH_FOOTPRINT.has_point(cell):tint=Color("ab856a")
			draw_rect(Rect2(base+Vector2(cell)*scale_value,Vector2.ONE*scale_value),tint)
	var sites:=springs_sites(indoor,bool(data.get(Springs.BATH_KEY,false)))
	for index in sites.size():
		var site:Array=sites[index]
		var at:=base+(Vector2(site[0])+Vector2(0.5,0.5))*scale_value
		draw_circle(at,7.0,Color("43604c"))
		draw_string(font,at+Vector2(-4,4),str(index+1),HORIZONTAL_ALIGNMENT_LEFT,-1,12,Color("fff4d7"))
		var row:=origin+Vector2(326,104+index*28)
		draw_string(font,row,"%d  %s"%[index+1,site[1]],
			HORIZONTAL_ALIGNMENT_LEFT,214,15,Color("324b3e"))
		if not indoor and index>=4:
			var fish:String=Springs.POOLS.spring.fish if index==4 else Springs.POOLS.upland.fish
			draw_texture_rect(Items.icon(fish),Rect2(row+Vector2(172,-18),Vector2(22,22)),false)
	for id in data.players:
		var person:Dictionary=data.players[id]
		if Springs.in_inn(person)!=indoor:continue
		mark(base+Vector2(person.x,person.y)*scale_value,Color("c96755") if id==own_id else Color("537ea4"),true)
	draw_string(font,origin+Vector2(18,35),"暖泉旅舍・室內" if indoor else "宜蘭・礁溪暖泉高地",HORIZONTAL_ALIGNMENT_LEFT,524,19,Color("324b3e"))
	if not indoor:
		var minute:=fposmod(float(data.get("time",0.0)),World.WEATHER.DAY_SECONDS)
		var clue:=World.Collections.fishing_forecast(Springs.REGION,viewer,minute)
		if clue.is_empty():clue=World.Collections.water_clues(Springs.REGION,viewer)
		draw_string(font,origin+Vector2(18,357),clue,HORIZONTAL_ALIGNMENT_LEFT,524,14,Color("324b3e"))
	draw_string(font,origin+Vector2(18,400),"紅點是你 · 藍點是同一區域的朋友",HORIZONTAL_ALIGNMENT_LEFT,524,14,Color("324b3e"))
	draw_map_signals(origin,base,scale_value,area)

## 吉貝退潮海岸（第 19 章退潮祭）：港口、公告板、岸邊模型與三處石滬觀察點。
static func jibei_sites() -> Array:
	var gate:Dictionary=World.TRANSIT.points(Jibei.REGION).get("harbor",{})
	var sites:=[[Jibei.HARBOR,str(gate.get("label","吉貝港口"))+"・回渡口"],[Jibei.BOARD,"退潮祭公告板"],[Jibei.MODEL,"岸邊石滬模型"]]
	for index in Jibei.STOPS.size():sites.append([Jibei.STOPS[index],Jibei.STOP_LABELS[index]])
	return sites

func draw_dadaocheng_map(origin:Vector2)->void:
	var street=World.DADAOCHENG_STREET
	var area:Rect2i=street.BOUNDS
	var scale_value:=12.0
	var base:=origin+Vector2(88,68)-Vector2(area.position)*scale_value
	var ink:=Color("384d49")
	draw_rect(Rect2(origin,Vector2(560,420)),Color("f1e0bc"))
	draw_rect(Rect2(base+Vector2(area.position)*scale_value,Vector2(area.size)*scale_value),Color("d9c69e"))
	for y in range(area.position.y,area.end.y):
		for x in range(area.position.x,area.end.x):
			var cell:=Vector2i(x,y)
			var tint:=Color("c9b593")
			if street.water(cell):tint=Color("72a6a5")
			elif not street.land(cell):continue
			elif street.blocked(cell):tint=Color("9a5145")
			elif street.pier(cell):tint=Color("a67652")
			elif street.LANE.has_point(cell):tint=Color("dfc49d")
			draw_rect(Rect2(base+Vector2(cell)*scale_value,Vector2.ONE*scale_value),tint)
	var markers:Array=[[street.STATION,"轉乘回瑞芳"]]
	for site:String in street.SITES:
		if World.dadaocheng_new_year_live(data) and site in ["goods","cloth"]:continue
		markers.append([street.SITES[site],street.CASE[site].label])
	if World.dadaocheng_new_year_live(data):
		var market=World.DADAOCHENG_NEW_YEAR
		for station:String in market.SITE_CELLS:
			var title:String={"board":"委託攤","stock":"備貨攤","pack":"包籃桌","deliver":"送禮攤"}[station]
			markers.append([market.SITE_CELLS[station],title])
	for index in markers.size():
		var marker:Array=markers[index]
		draw_wangan_number(base+(Vector2(marker[0])+Vector2(0.5,0.5))*scale_value,index+1)
		var at:=origin+Vector2(38+float(index%3)*168,332+floorf(float(index)/3.0)*22)
		draw_string(font,at,"%d  %s"%[index+1,marker[1]],HORIZONTAL_ALIGNMENT_LEFT,159,14,ink)
	for id:String in data.players:
		var person:Dictionary=data.players[id]
		mark(base+Vector2(person.x,person.y)*scale_value,Color("c96755") if id==own_id else Color("537ea4"),true)
	draw_string(font,origin+Vector2(26,36),"大稻埕・迪化街和河岸（地景縮編）",HORIZONTAL_ALIGNMENT_LEFT,508,19,ink)
	draw_string(font,origin+Vector2(26,61),"碼頭在西邊，三間街屋在東側，走近後可聽店家介紹。",HORIZONTAL_ALIGNMENT_LEFT,508,14,ink)
	draw_string(font,origin+Vector2(26,400),"紅點是你，藍點是同區的朋友",HORIZONTAL_ALIGNMENT_LEFT,508,14,ink)
	draw_map_signals(origin,base,scale_value,area)

## 嘉義・東石漁港（第 19 章第一階段）：站牌、觀景船、蚵架、工作棚與市集棚底座。地景縮編，位置為簡化標示。
func draw_southern_coast_map(origin:Vector2,wetlands:bool)->void:
	var destination := World.QIGU if wetlands else World.MADOU
	var area:Rect2i=destination.BOUNDS
	var plot_height:=194.0 if wetlands else 236.0
	var first_legend_y:=283.0 if wetlands else 325.0
	var zoom := minf(486.0/float(area.size.x),plot_height/float(area.size.y))
	var base := origin+Vector2((560.0-area.size.x*zoom)*0.5,66)-Vector2(area.position)*zoom
	var ink := Color("304e3b")
	var palette := {"grass":Color("a9bd86"),"water":Color("7faeb3"),"orchard":Color("77945e"),"path":Color("d2b693"),"yard":Color("d9b38e"),
		"mudflat":Color("a99280"),"reeds":Color("9aa66b"),"deck":Color("bb8a65")}
	draw_rect(Rect2(origin,Vector2(560,QIGU_MAP_HEIGHT if wetlands else 420.0)),Color("f1e0bc"))
	for y in range(area.position.y,area.end.y):
		for x in range(area.position.x,area.end.x):
			var cell:=Vector2i(x,y)
			var color:Color=palette.get(destination.terrain(cell),palette.grass)
			if destination.blocked(cell) and destination.land(cell):color=color.darkened(0.14)
			draw_rect(Rect2(base+Vector2(cell)*zoom,Vector2.ONE*zoom),color)
	var stops := [[destination.STATION,"濕地站牌・回北門" if wetlands else "柚園站牌・回北門／往府城"]]
	for site:String in destination.ORDER:stops.append([destination.SITES[site],destination.LABELS[site]])
	if wetlands:draw_qigu_route(base,zoom)
	for i in stops.size():
		var stop:Array=stops[i]
		draw_wangan_number(base+(Vector2(stop[0])+Vector2(0.5,0.5))*zoom,i+1)
		draw_string(font,origin+Vector2(36+(i%2)*252,first_legend_y+floori(i/2.0)*20),"%d  %s"%[i+1,stop[1]],HORIZONTAL_ALIGNMENT_LEFT,238,14,ink)
	if wetlands:
		if not qigu_route_site.is_empty():
			var route_text:="→ %d %s　"%[destination.ORDER.find(qigu_route_site)+2,destination.LABELS[qigu_route_site]]
			route_text+="步行 %d 格"%(qigu_route_cells.size()-1) if qigu_route_cells.size()>1 else ("已在這裡" if qigu_route_cells.size()==1 else "目前沒有路")
			draw_string(font,origin+Vector2(288,first_legend_y+60),route_text,HORIZONTAL_ALIGNMENT_LEFT,238,14,Color("7a3d2b"))
	for id:String in data.players:
		var person:Dictionary=data.players[id]
		mark(base+Vector2(person.x,person.y)*zoom,Color("c96755") if id==own_id else Color("537ea4"),true)
	if wetlands and area.has_point(festival_pin):
		draw_arc(base+(Vector2(festival_pin)+Vector2(0.5,0.5))*zoom,10.0,0.0,TAU,20,Color("965640"),2.0,true)
	draw_string(font,origin+Vector2(26,35),destination.NAME,HORIZONTAL_ALIGNMENT_LEFT,508,19,ink)
	draw_string(font,origin+Vector2(26,58),"沿步道看鳥，日落前到夕陽木棧。" if wetlands else "先挑三排果，再往東裝箱、送去轉運台。",HORIZONTAL_ALIGNMENT_LEFT,508,14,ink)
	draw_string(font,origin+Vector2(26,first_legend_y+80),"紅點是你　·　藍點是同區的朋友",HORIZONTAL_ALIGNMENT_LEFT,508,14,ink)
	draw_map_signals(origin,base,zoom,area)

func draw_xingang_map(origin:Vector2)->void:
	var area:Rect2i=Xingang.BOUNDS
	var zoom:=minf(486.0/float(area.size.x),236.0/float(area.size.y))
	var base:=origin+Vector2((560.0-area.size.x*zoom)*0.5,66)-Vector2(area.position)*zoom
	var ink:=Color("304e3b")
	var palette:={"grass":Color("a9bd86"),"water":Color("7faeb3"),"path":Color("d2b693"),"yard":Color("d9b38e")}
	draw_rect(Rect2(origin,Vector2(560,420)),Color("f1e0bc"))
	for y in range(area.position.y,area.end.y):
		for x in range(area.position.x,area.end.x):
			var cell:=Vector2i(x,y)
			var color:Color=palette.get(Xingang.terrain(cell),palette.grass)
			if Xingang.blocked(cell) and Xingang.land(cell):color=color.darkened(0.14)
			draw_rect(Rect2(base+Vector2(cell)*zoom,Vector2.ONE*zoom),color)
	var stops:=[[Xingang.STATION,"陶坊站牌・回東石"]]
	for site:String in Xingang.ORDER:stops.append([Xingang.SITES[site],Xingang.LABELS[site]])
	for i in stops.size():
		var stop:Array=stops[i]
		draw_wangan_number(base+(Vector2(stop[0])+Vector2(0.5,0.5))*zoom,i+1)
		draw_string(font,origin+Vector2(36+(i%2)*252,325+floori(i/2.0)*20),"%d  %s"%[i+1,stop[1]],HORIZONTAL_ALIGNMENT_LEFT,238,14,ink)
	for id:String in data.players:
		var person:Dictionary=data.players[id]
		mark(base+Vector2(person.x,person.y)*zoom,Color("c96755") if id==own_id else Color("537ea4"),true)
	draw_string(font,origin+Vector2(26,35),Xingang.NAME,HORIZONTAL_ALIGNMENT_LEFT,508,19,ink)
	draw_string(font,origin+Vector2(26,58),"沿巷子走到窯房，再到老陶坊的記憶牆。",HORIZONTAL_ALIGNMENT_LEFT,508,14,ink)
	draw_string(font,origin+Vector2(26,405),"紅點是你　·　藍點是同區的朋友 · 公共院落不可施工",HORIZONTAL_ALIGNMENT_LEFT,508,14,ink)
	draw_map_signals(origin,base,zoom,area)

func draw_pinglin_map(origin:Vector2)->void:
	var area:Rect2i=Pinglin.BOUNDS
	var zoom:=minf(486.0/float(area.size.x),236.0/float(area.size.y))
	var base:=origin+Vector2((560.0-area.size.x*zoom)*0.5,66)-Vector2(area.position)*zoom
	var ink:=Color("304e3b")
	var palette:={"grass":Color("a9bd86"),"water":Color("7faeb3"),"path":Color("d2b693"),"courtyard":Color("d9cbb4"),"shore":Color("b9b5a8")}
	draw_rect(Rect2(origin,Vector2(560,420)),Color("f1e0bc"))
	for y in range(area.position.y,area.end.y):
		for x in range(area.position.x,area.end.x):
			var cell:=Vector2i(x,y)
			var color:Color=palette.get(Pinglin.terrain(cell),palette.grass)
			if Pinglin.blocked(cell) and Pinglin.land(cell):color=color.darkened(0.14)
			draw_rect(Rect2(base+Vector2(cell)*zoom,Vector2.ONE*zoom),color)
	var stops:=[[Pinglin.STATION,"茶街站牌・回貓空"]]
	for site:String in Pinglin.ORDER:stops.append([Pinglin.SITES[site],Pinglin.LABELS[site]])
	for i in stops.size():
		var stop:Array=stops[i]
		draw_wangan_number(base+(Vector2(stop[0])+Vector2(0.5,0.5))*zoom,i+1)
		draw_string(font,origin+Vector2(36+(i%2)*252,325+floori(i/2.0)*20),"%d  %s"%[i+1,stop[1]],HORIZONTAL_ALIGNMENT_LEFT,238,14,ink)
	for id:String in data.players:
		var person:Dictionary=data.players[id]
		mark(base+Vector2(person.x,person.y)*zoom,Color("c96755") if id==own_id else Color("537ea4"),true)
	draw_string(font,origin+Vector2(26,35),Pinglin.NAME,HORIZONTAL_ALIGNMENT_LEFT,508,19,ink)
	draw_string(font,origin+Vector2(26,58),"沿主街走到老茶行的石板院，再到溪邊的河岸茶席。",HORIZONTAL_ALIGNMENT_LEFT,508,14,ink)
	draw_string(font,origin+Vector2(26,405),"紅點是你　·　藍點是同區的朋友 · 公共茶街不可施工",HORIZONTAL_ALIGNMENT_LEFT,508,14,ink)
	draw_map_signals(origin,base,zoom,area)

func draw_meinong_map(origin:Vector2)->void:
	var farm := World.MEINONG_FARM
	var area:Rect2i = farm.BOUNDS
	var zoom := minf(486.0/float(area.size.x),236.0/float(area.size.y))
	var inset := origin+Vector2((560.0-area.size.x*zoom)*0.5,66.0)
	var base := inset-Vector2(area.position)*zoom
	var ink := Color("304e3b")
	var palette := {"grass":Color("a4b987"),"water":Color("79a8ae"),"field":Color("b98963"),"path":Color("c3a682"),"yard":Color("d7bc91")}
	draw_rect(Rect2(origin,Vector2(560,420)),Color("f1e0bc"))
	for y in range(area.position.y,area.end.y):
		for x in range(area.position.x,area.end.x):
			var cell:=Vector2i(x,y)
			var color:Color=palette.get(farm.terrain(cell),palette.grass)
			if farm.blocked(cell) and farm.land(cell):color=color.darkened(0.20)
			draw_rect(Rect2(base+Vector2(cell)*zoom,Vector2.ONE*zoom),color)
	var stops := [[farm.STATION,"庄口站牌・回北門"]]
	for site:String in farm.ORDER:stops.append([farm.SITES[site],farm.LABELS[site]])
	for i in stops.size():
		var stop:Array=stops[i]
		draw_wangan_number(base+(Vector2(stop[0])+Vector2(0.5,0.5))*zoom,i+1)
		draw_string(font,origin+Vector2(36+(i%2)*252,325+floori(i/2.0)*20),"%d  %s"%[i+1,stop[1]],HORIZONTAL_ALIGNMENT_LEFT,238,14,ink)
	for id:String in data.players:
		var person:Dictionary=data.players[id]
		mark(base+Vector2(person.x,person.y)*zoom,Color("c96755") if id==own_id else Color("537ea4"),true)
	draw_string(font,origin+Vector2(26,35),farm.NAME,HORIZONTAL_ALIGNMENT_LEFT,508,19,ink)
	draw_string(font,origin+Vector2(26,58),"過水圳到兩畦蘿蔔田，往東是分籃桌、湯灶和曬棚。",HORIZONTAL_ALIGNMENT_LEFT,508,14,ink)
	draw_string(font,origin+Vector2(26,405),"紅點是你　·　藍點是同區的朋友",HORIZONTAL_ALIGNMENT_LEFT,508,14,ink)
	draw_map_signals(origin,base,zoom,area)

func draw_nanliao_map(origin: Vector2) -> void:
	var harbor := World.NANLIAO_HARBOR
	var tide := World.NANLIAO_TIDE
	var angling:Dictionary=data.get(tide.VIEW_KEY,{})
	var area: Rect2i = harbor.BOUNDS
	var scale_value := minf(492.0 / float(area.size.x), 255.0 / float(area.size.y))
	var offset := origin + Vector2((560.0 - float(area.size.x) * scale_value) * 0.5, 66)
	var base := offset - Vector2(area.position) * scale_value
	var ink := Color("304e3b")
	var colors := {"water":Color("78afbb"),"sand":Color("c9b993"),"path":Color("cbb08a"),
		"grass":Color("a3b886"),"field":Color("91b182"),"stones":Color("a89b85"),"pier":Color("b0794e"),"outside":Color("a69f83")}
	draw_rect(Rect2(origin,Vector2(560,420)),Color("f1e0bc"))
	for y in range(area.position.y,area.end.y):
		for x in range(area.position.x,area.end.x):
			var cell := Vector2i(x,y)
			var color: Color = colors.get(harbor.terrain(cell), colors.grass)
			if harbor.blocked(cell) and harbor.land(cell):color = color.darkened(0.22)
			draw_rect(Rect2(base + Vector2(cell) * scale_value, Vector2.ONE * scale_value),color)
	var stops := [[harbor.STATION,"港區接駁・回鶯歌"]]
	for site: String in harbor.ORDER:stops.append([harbor.SITES[site],harbor.LABELS[site]])
	stops.append([tide.BOARD,"暮潮借竿桌"])
	var tide_pin:=tide.target(int(angling.get("year",1)))
	if angling.get("phase") in ["invite","open"]:
		stops.append([tide_pin.pin,"%s釣點"%tide_pin.zone])
	for i in stops.size():
		var stop: Array = stops[i]
		draw_wangan_number(base + (Vector2(stop[0]) + Vector2(0.5,0.5)) * scale_value,i + 1)
		var at := origin + Vector2(36 + float(i % 2) * 250,344 + floorf(float(i) * 0.5) * 20)
		draw_string(font,at,"%d  %s" % [i + 1,stop[1]],HORIZONTAL_ALIGNMENT_LEFT,246,14,ink)
	for id: String in data.players:
		var person: Dictionary = data.players[id]
		mark(base + Vector2(person.x,person.y) * scale_value,Color("c96755") if id == own_id else Color("537ea4"),true)
	if area.has_point(festival_pin):
		var marked:=base+(Vector2(festival_pin)+Vector2(0.5,0.5))*scale_value
		draw_arc(marked,9.0,0.0,TAU,20,Color("965640"),2.0,true)
	draw_string(font,origin + Vector2(26,35),harbor.NAME,HORIZONTAL_ALIGNMENT_LEFT,508,19,ink)
	var subtitle:="從站牌往海邊走，經過工坊與草地。"
	if angling.get("phase") in ["invite","open"]:subtitle="暮潮釣會・今年%s，到%s找釣點。"%[tide_pin.tide,tide_pin.zone]
	if festival_pin==tide.WATCH:subtitle="觀燈席在木棧橋旁，18:30 魚燈依序亮起。"
	draw_string(font,origin + Vector2(26,58),subtitle,HORIZONTAL_ALIGNMENT_LEFT,508,14,ink)
	draw_string(font,origin + Vector2(26,407),"紅點是你　·　藍點是同區的朋友",HORIZONTAL_ALIGNMENT_LEFT,508,14,ink)
	draw_map_signals(origin,base,scale_value,area)

func draw_xinpu_map(origin:Vector2)->void:
	var area:Rect2i=Transit.XINPU_BOUNDS
	var zoom:=minf(486.0/float(area.size.x),236.0/float(area.size.y))
	var base:=origin+Vector2((560.0-area.size.x*zoom)*0.5,66)-Vector2(area.position)*zoom
	var ink:=Color("304e3b")
	draw_rect(Rect2(origin,Vector2(560,420)),Color("f1e0bc"))
	# 與場景同一張曬場美術，縮放到 48x32 格的範圍。
	draw_texture_rect(XinpuArt.texture(),Rect2(base+Vector2(area.position)*zoom,Vector2(area.size)*zoom),false)
	var stops:=[[Transit.XINPU_STATION,"曬場站牌・回南寮"]]
	for site:String in Transit.XINPU_ORDER:stops.append([Transit.XINPU_SITES[site],Transit.XINPU_LABELS[site]])
	for i in stops.size():
		var stop:Array=stops[i]
		draw_wangan_number(base+(Vector2(stop[0])+Vector2(0.5,0.5))*zoom,i+1)
		draw_string(font,origin+Vector2(36+(i%2)*252,325+floori(i/2.0)*20),"%d  %s"%[i+1,stop[1]],HORIZONTAL_ALIGNMENT_LEFT,238,14,ink)
	for id:String in data.players:
		var person:Dictionary=data.players[id]
		mark(base+Vector2(person.x,person.y)*zoom,Color("c96755") if id==own_id else Color("537ea4"),true)
	draw_string(font,origin+Vector2(26,35),Transit.XINPU_NAME,HORIZONTAL_ALIGNMENT_LEFT,508,19,ink)
	draw_string(font,origin+Vector2(26,58),"從站牌往東，依序走過削皮台、曬柿架和避雨棚。",HORIZONTAL_ALIGNMENT_LEFT,508,14,ink)
	draw_string(font,origin+Vector2(26,405),"紅點是你　·　藍點是同區的朋友",HORIZONTAL_ALIGNMENT_LEFT,508,14,ink)
	draw_map_signals(origin,base,zoom,area)

func draw_yuanli_map(origin:Vector2)->void:
	var area:Rect2i=Transit.YUANLI_BOUNDS
	var zoom:=minf(486.0/float(area.size.x),236.0/float(area.size.y))
	var base:=origin+Vector2((560.0-area.size.x*zoom)*0.5,66)-Vector2(area.position)*zoom
	var ink:=Color("304e3b")
	draw_rect(Rect2(origin,Vector2(560,420)),Color("f1e0bc"))
	# 與場景同一張編席庄美術，縮放到 48x32 格的範圍。
	draw_texture_rect(YuanliArt.texture(),Rect2(base+Vector2(area.position)*zoom,Vector2(area.size)*zoom),false)
	var stops:=[[Transit.YUANLI_STATION,"編席庄站牌・回南寮"]]
	for site:String in Transit.YUANLI_ORDER:stops.append([Transit.YUANLI_SITES[site],Transit.YUANLI_LABELS[site]])
	for i in stops.size():
		var stop:Array=stops[i]
		draw_wangan_number(base+(Vector2(stop[0])+Vector2(0.5,0.5))*zoom,i+1)
		draw_string(font,origin+Vector2(36+(i%2)*252,325+floori(i/2.0)*20),"%d  %s"%[i+1,stop[1]],HORIZONTAL_ALIGNMENT_LEFT,238,14,ink)
	for id:String in data.players:
		var person:Dictionary=data.players[id]
		mark(base+Vector2(person.x,person.y)*zoom,Color("c96755") if id==own_id else Color("537ea4"),true)
	draw_string(font,origin+Vector2(26,35),Transit.YUANLI_NAME,HORIZONTAL_ALIGNMENT_LEFT,508,19,ink)
	draw_string(font,origin+Vector2(26,58),"海線南下的縮時路線；從站牌往東，經過曬草場、備料架到工寮織架。",HORIZONTAL_ALIGNMENT_LEFT,508,14,ink)
	draw_string(font,origin+Vector2(26,405),"紅點是你　·　藍點是同區的朋友",HORIZONTAL_ALIGNMENT_LEFT,508,14,ink)
	draw_map_signals(origin,base,zoom,area)

func draw_haikou_map(origin:Vector2)->void:
	var area:Rect2i=Transit.HAIKOU_BOUNDS
	var zoom:=minf(486.0/float(area.size.x),236.0/float(area.size.y))
	var base:=origin+Vector2((560.0-area.size.x*zoom)*0.5,66)-Vector2(area.position)*zoom
	var ink:=Color("304e3b")
	draw_rect(Rect2(origin,Vector2(560,420)),Color("f1e0bc"))
	# 與場景同一張海口美術。
	draw_texture_rect_region(HaikouArt.texture(),Rect2(base+Vector2(area.position)*zoom,Vector2(area.size)*zoom),Rect2(0,0,HaikouArt.W,HaikouArt.H))
	var stops:=[[Transit.HAIKOU_STATION,"海口漁港站牌・回東港"]]
	for site:String in Transit.HAIKOU_ORDER:stops.append([Transit.HAIKOU_SITES[site],Transit.HAIKOU_LABELS[site]])
	for i in stops.size():
		var stop:Array=stops[i]
		draw_wangan_number(base+(Vector2(stop[0])+Vector2(0.5,0.5))*zoom,i+1)
		draw_string(font,origin+Vector2(36+(i%2)*252,325+floori(i/2.0)*20),"%d  %s"%[i+1,stop[1]],HORIZONTAL_ALIGNMENT_LEFT,238,14,ink)
	for id:String in data.players:
		var person:Dictionary=data.players[id]
		mark(base+Vector2(person.x,person.y)*zoom,Color("c96755") if id==own_id else Color("537ea4"),true)
	draw_string(font,origin+Vector2(26,35),Transit.HAIKOU_NAME,HORIZONTAL_ALIGNMENT_LEFT,508,19,ink)
	draw_string(font,origin+Vector2(26,58),"海線南下的縮時路線；西邊是海，海堤可走，往東到工坊與站牌。",HORIZONTAL_ALIGNMENT_LEFT,508,14,ink)
	draw_string(font,origin+Vector2(26,405),"紅點是你　·　藍點是同區的朋友",HORIZONTAL_ALIGNMENT_LEFT,508,14,ink)
	draw_map_signals(origin,base,zoom,area)

func draw_magong_map(origin:Vector2)->void:
	var area:Rect2i=Transit.MAGONG_BOUNDS
	var zoom:=minf(486.0/float(area.size.x),236.0/float(area.size.y))
	var base:=origin+Vector2((560.0-area.size.x*zoom)*0.5,66)-Vector2(area.position)*zoom
	var ink:=Color("304e3b")
	draw_rect(Rect2(origin,Vector2(560,420)),Color("f1e0bc"))
	# 與場景同一張港灣美術。
	draw_texture_rect_region(MagongArt.texture(),Rect2(base+Vector2(area.position)*zoom,Vector2(area.size)*zoom),Rect2(0,0,MagongArt.W,MagongArt.H))
	var rules=Transit.Magong
	var stops:=[[Transit.MAGONG_STATION,"馬公港邊渡船站・回望安"],[rules.SITE_CELLS["board"],rules.SITE_LABELS["board"]]]
	for site:String in rules.SITES:stops.append([rules.SITE_CELLS[site],rules.SITE_LABELS[site]])
	for i in stops.size():
		var stop:Array=stops[i]
		draw_wangan_number(base+(Vector2(stop[0])+Vector2(0.5,0.5))*zoom,i+1)
		draw_string(font,origin+Vector2(36+(i%2)*252,325+floori(i/2.0)*20),"%d  %s"%[i+1,stop[1]],HORIZONTAL_ALIGNMENT_LEFT,238,14,ink)
	# 黃昏小攤：方形布棚記號＋「攤」字標示，與編號圓牌（看板、燈架）區隔；只在花火夜營業。
	var awning_colors:=[Color("d9574a"),Color("3f87b8"),Color("e6b043")]
	for k in rules.STALL_IDS.size():
		var stall_id:String=rules.STALL_IDS[k]
		var spot:=base+(Vector2(rules.stall_cell(stall_id))+Vector2(0.5,0.5))*zoom
		draw_rect(Rect2(spot-Vector2(5,4),Vector2(10,8)),Color("3a2a1a"))
		draw_rect(Rect2(spot-Vector2(4,3),Vector2(8,4)),awning_colors[k%awning_colors.size()])
		var row:int=stops.size()+k
		var legend:=origin+Vector2(36+(row%2)*252,325+floori(row/2.0)*20)
		draw_rect(Rect2(legend+Vector2(0,-11),Vector2(12,10)),Color("3a2a1a"))
		draw_rect(Rect2(legend+Vector2(1,-10),Vector2(10,4)),awning_colors[k%awning_colors.size()])
		draw_string(font,legend+Vector2(18,0),"攤  %s"%rules.STALL_OFFERS[stall_id]["name"],HORIZONTAL_ALIGNMENT_LEFT,220,14,ink)
	for id:String in data.players:
		var person:Dictionary=data.players[id]
		mark(base+Vector2(person.x,person.y)*zoom,Color("c96755") if id==own_id else Color("537ea4"),true)
	draw_string(font,origin+Vector2(26,35),Transit.MAGONG_NAME,HORIZONTAL_ALIGNMENT_LEFT,508,19,ink)
	draw_string(font,origin+Vector2(26,58),"望安北上的縮時航程；北邊街屋、南邊港灣，沿海堤步道走到燈架和觀景處。",HORIZONTAL_ALIGNMENT_LEFT,508,14,ink)
	draw_string(font,origin+Vector2(26,405),"紅點是你　·　藍點是同區的朋友",HORIZONTAL_ALIGNMENT_LEFT,508,14,ink)
	draw_map_signals(origin,base,zoom,area)

func draw_lukang_map(origin:Vector2)->void:
	var area:Rect2i=Transit.LUKANG_BOUNDS
	var zoom:=minf(486.0/float(area.size.x),236.0/float(area.size.y))
	var base:=origin+Vector2((560.0-area.size.x*zoom)*0.5,66)-Vector2(area.position)*zoom
	var ink:=Color("304e3b")
	draw_rect(Rect2(origin,Vector2(560,420)),Color("f1e0bc"))
	# 與場景同一張老街美術。
	draw_texture_rect_region(LukangArt.texture(),Rect2(base+Vector2(area.position)*zoom,Vector2(area.size)*zoom),Rect2(0,0,LukangArt.W,LukangArt.H))
	var rules=Transit.Lukang
	var stops:=[[Transit.LUKANG_STATION,"花鄉接駁站牌・回田尾"]]
	for site:String in ["board","west","east","taste","gong"]:stops.append([rules.SITE_CELLS[site],rules.SITE_LABELS[site]])
	for i in stops.size():
		var stop:Array=stops[i]
		draw_wangan_number(base+(Vector2(stop[0])+Vector2(0.5,0.5))*zoom,i+1)
		draw_string(font,origin+Vector2(36+(i%2)*252,325+floori(i/2.0)*20),"%d  %s"%[i+1,stop[1]],HORIZONTAL_ALIGNMENT_LEFT,238,14,ink)
	for id:String in data.players:
		var person:Dictionary=data.players[id]
		mark(base+Vector2(person.x,person.y)*zoom,Color("c96755") if id==own_id else Color("537ea4"),true)
	draw_string(font,origin+Vector2(26,35),Transit.LUKANG_NAME,HORIZONTAL_ALIGNMENT_LEFT,508,19,ink)
	draw_string(font,origin+Vector2(26,58),"紅磚主街、西側曲巷與合院廣場；立蛋桌、試飲攤與銅鑼只在民俗日擺出。",HORIZONTAL_ALIGNMENT_LEFT,508,14,ink)
	draw_string(font,origin+Vector2(26,405),"紅點是你　·　藍點是同區的朋友",HORIZONTAL_ALIGNMENT_LEFT,508,14,ink)
	draw_map_signals(origin,base,zoom,area)

func draw_chishang_map(origin:Vector2)->void:
	var area:Rect2i=Chishang.BOUNDS
	var zoom:=minf(486.0/float(area.size.x),236.0/float(area.size.y))
	var base:=origin+Vector2((560.0-area.size.x*zoom)*0.5,66)-Vector2(area.position)*zoom
	var ink:=Color("304e3b")
	draw_rect(Rect2(origin,Vector2(560,420)),Color("f1e0bc"))
	ChishangArt.draw_map_ground(self,Rect2(base+Vector2(area.position)*zoom,Vector2(area.size)*zoom))
	var stops:=[[Chishang.STATION,Chishang.STATION_NAME]]
	for site:String in ["guide","thresh","kitchen","table"]:stops.append([Chishang.SITES[site],Chishang.SITE_LABELS[site]])
	for i in stops.size():
		var stop:Array=stops[i]
		draw_wangan_number(base+(Vector2(stop[0])+Vector2(0.5,0.5))*zoom,i+1)
		draw_string(font,origin+Vector2(36+(i%2)*252,325+floori(i/2.0)*20),"%d  %s"%[i+1,stop[1]],HORIZONTAL_ALIGNMENT_LEFT,238,14,ink)
	for id:String in data.players:
		var person:Dictionary=data.players[id]
		mark(base+Vector2(person.x,person.y)*zoom,Color("c96755") if id==own_id else Color("537ea4"),true)
	draw_string(font,origin+Vector2(26,35),Chishang.REGION_NAME,HORIZONTAL_ALIGNMENT_LEFT,508,19,ink)
	draw_string(font,origin+Vector2(26,58),"從站牌沿田路走過導覽牌、打穀棚、田邊灶和長桌。",HORIZONTAL_ALIGNMENT_LEFT,508,14,ink)
	draw_string(font,origin+Vector2(26,405),"紅點是你　·　藍點是同區的朋友",HORIZONTAL_ALIGNMENT_LEFT,508,14,ink)
	draw_map_signals(origin,base,zoom,area)

func draw_sanyi_map(origin:Vector2)->void:
	var area:Rect2i=Sanyi.BOUNDS
	var zoom:=minf(486.0/float(area.size.x),236.0/float(area.size.y))
	var base:=origin+Vector2((560.0-area.size.x*zoom)*0.5,66)-Vector2(area.position)*zoom
	var ink:=Color("304e3b")
	draw_rect(Rect2(origin,Vector2(560,420)),Color("f1e0bc"))
	SanyiArt.draw_map_ground(self,Rect2(base+Vector2(area.position)*zoom,Vector2(area.size)*zoom))
	var stops:=[[Sanyi.STATION,Sanyi.STATION_LABEL]]
	for site:String in Sanyi.SITE_ORDER:stops.append([Sanyi.SITES[site],Sanyi.SITE_LABELS[site]])
	for i in stops.size():
		var stop:Array=stops[i]
		draw_wangan_number(base+(Vector2(stop[0])+Vector2(0.5,0.5))*zoom,i+1)
		draw_string(font,origin+Vector2(36+(i%2)*252,325+floori(i/2.0)*20),"%d  %s"%[i+1,stop[1]],HORIZONTAL_ALIGNMENT_LEFT,238,14,ink)
	for id:String in data.players:
		var person:Dictionary=data.players[id]
		mark(base+Vector2(person.x,person.y)*zoom,Color("c96755") if id==own_id else Color("537ea4"),true)
	draw_string(font,origin+Vector2(26,35),Sanyi.REGION_NAME,HORIZONTAL_ALIGNMENT_LEFT,508,19,ink)
	draw_string(font,origin+Vector2(26,58),"山線南下的縮時路線；從站牌沿主街往東，經過導覽牌、木紋工坊到窗牌展示架。",HORIZONTAL_ALIGNMENT_LEFT,508,14,ink)
	draw_string(font,origin+Vector2(26,405),"紅點是你　·　藍點是同區的朋友",HORIZONTAL_ALIGNMENT_LEFT,508,14,ink)
	draw_map_signals(origin,base,zoom,area)

func draw_fucheng_map(origin:Vector2)->void:
	var area:Rect2i=Fucheng.BOUNDS
	var zoom:=minf(486.0/float(area.size.x),236.0/float(area.size.y))
	var base:=origin+Vector2((560.0-area.size.x*zoom)*0.5,66)-Vector2(area.position)*zoom
	var ink:=Color("304e3b")
	draw_rect(Rect2(origin,Vector2(560,420)),Color("f1e0bc"))
	FuchengArt.draw_map_ground(self,Rect2(base+Vector2(area.position)*zoom,Vector2(area.size)*zoom))
	var stops:=[[Fucheng.STATION,Fucheng.STATION_LABEL]]
	for site:String in Fucheng.SITE_ORDER:stops.append([Fucheng.SITES[site],Fucheng.SITE_LABELS[site]])
	for i in stops.size():
		var stop:Array=stops[i]
		draw_wangan_number(base+(Vector2(stop[0])+Vector2(0.5,0.5))*zoom,i+1)
		draw_string(font,origin+Vector2(36+(i%2)*252,325+floori(i/2.0)*20),"%d  %s"%[i+1,stop[1]],HORIZONTAL_ALIGNMENT_LEFT,238,14,ink)
	for id:String in data.players:
		var person:Dictionary=data.players[id]
		mark(base+Vector2(person.x,person.y)*zoom,Color("c96755") if id==own_id else Color("537ea4"),true)
	draw_string(font,origin+Vector2(26,35),Fucheng.REGION_NAME,HORIZONTAL_ALIGNMENT_LEFT,508,19,ink)
	draw_string(font,origin+Vector2(26,58),"從站牌沿石板巷往東：導覽牌、紙藝攤、茶攤，小舞台在東邊南側前庭。",HORIZONTAL_ALIGNMENT_LEFT,508,14,ink)
	draw_string(font,origin+Vector2(26,405),"紅點是你　·　藍點是同區的朋友",HORIZONTAL_ALIGNMENT_LEFT,508,14,ink)
	draw_map_signals(origin,base,zoom,area)

func draw_donggang_map(origin:Vector2)->void:
	var area:Rect2i=Transit.DONGGANG_BOUNDS
	var zoom:=minf(486.0/float(area.size.x),236.0/float(area.size.y))
	var base:=origin+Vector2((560.0-area.size.x*zoom)*0.5,66)-Vector2(area.position)*zoom
	var ink:=Color("304e3b")
	draw_rect(Rect2(origin,Vector2(560,420)),Color("f1e0bc"))
	# 與場景同一張碼頭美術，縮放到 48x32 格的範圍。
	draw_texture_rect(DonggangArt.texture(),Rect2(base+Vector2(area.position)*zoom,Vector2(area.size)*zoom),false)
	_draw_walking_site_route(base,zoom,area)
	var stops:=[[Transit.DONGGANG_STATION,"造船碼頭站牌・回美濃"]]
	for site:String in Transit.DONGGANG_ORDER:stops.append([Transit.DONGGANG_SITES[site],Transit.DONGGANG_LABELS[site]])
	for i in stops.size():
		var stop:Array=stops[i]
		draw_wangan_number(base+(Vector2(stop[0])+Vector2(0.5,0.5))*zoom,i+1)
		draw_string(font,origin+Vector2(36+(i%2)*252,325+floori(i/2.0)*20),"%d  %s"%[i+1,stop[1]],HORIZONTAL_ALIGNMENT_LEFT,238,14,ink)
	var host:=DonggangHost.visit(data)
	if not host.is_empty():
		var spot:=base+DonggangHost.position_of(host)*zoom
		var badge:=spot+Vector2(0,16)
		draw_line(spot,badge,ink,1.0)
		draw_wangan_number(badge,stops.size()+1)
		draw_string(font,origin+Vector2(288,365),"%d  船匠・%s"%[stops.size()+1,host.name],HORIZONTAL_ALIGNMENT_LEFT,238,14,ink)
	for id:String in data.players:
		var person:Dictionary=data.players[id]
		mark(base+Vector2(person.x,person.y)*zoom,Color("c96755") if id==own_id else Color("537ea4"),true)
	draw_string(font,origin+Vector2(26,35),Transit.DONGGANG_NAME,HORIZONTAL_ALIGNMENT_LEFT,508,19,ink)
	var task:=str(walking_site.get("task",""))
	var next_step:="下一步・"+task if not task.is_empty() else "從站牌往東，依序走過導覽牌、上漆台、旗幟架和試航碼頭。"
	draw_string(font,origin+Vector2(26,58),next_step,HORIZONTAL_ALIGNMENT_LEFT,508,14,ink)
	var legend:="紅點是你　·　藍點是朋友　·　淺色線是活動路線" if not walking_site.is_empty() else "紅點是你　·　藍點是同區的朋友"
	draw_string(font,origin+Vector2(26,405),legend,HORIZONTAL_ALIGNMENT_LEFT,508,14,ink)
	draw_map_signals(origin,base,zoom,area)

func draw_pingxi_map(origin: Vector2) -> void:
	var street := World.PINGXI_STREET
	var area: Rect2i = street.BOUNDS
	var scale_value := minf(492.0 / float(area.size.x), 270.0 / float(area.size.y))
	var offset := origin + Vector2((560.0 - float(area.size.x) * scale_value) * 0.5, 66)
	var base := offset - Vector2(area.position) * scale_value
	var ink := Color("304e3b")
	var colors := {"hill":Color("91a981"),"grass":Color("a4b98a"),"path":Color("d7b38c"),
		"plaza":Color("b7ac99"),"rail":Color("7c6b5a"),"river":Color("7bb5c0"),"cliff":Color("787e69")}
	draw_rect(Rect2(origin,Vector2(560,420)),Color("f1e0bc"))
	for y in range(area.position.y,area.end.y):
		for x in range(area.position.x,area.end.x):
			var cell := Vector2i(x,y)
			var color: Color = colors[street.terrain(cell)]
			if street.blocked(cell) and street.land(cell):color = color.darkened(0.21)
			draw_rect(Rect2(base + Vector2(cell) * scale_value,Vector2.ONE * scale_value),color)
	var stops := [[street.STATION,"十分站・回瑞芳"]]
	for site: String in street.ORDER:
		stops.append([street.SITES[site],street.LABELS[site]])
	for i in stops.size():
		var stop: Array = stops[i]
		draw_wangan_number(base + (Vector2(stop[0]) + Vector2(0.5,0.5)) * scale_value,i + 1)
		var at := origin + Vector2(36 + float(i % 2) * 250,350 + floorf(float(i) * 0.5) * 21)
		draw_string(font,at,"%d  %s" % [i + 1,stop[1]],HORIZONTAL_ALIGNMENT_LEFT,246,14,ink)
	for id: String in data.players:
		var person: Dictionary = data.players[id]
		mark(base + Vector2(person.x,person.y) * scale_value,Color("c96755") if id == own_id else Color("537ea4"),true)
	draw_string(font,origin + Vector2(26,35),street.NAME,HORIZONTAL_ALIGNMENT_LEFT,508,19,ink)
	draw_string(font,origin + Vector2(26,58),"沿老街走到紙燈舖與河岸，鐵道在步行區外。",HORIZONTAL_ALIGNMENT_LEFT,508,14,ink)
	draw_string(font,origin + Vector2(26,401),"紅點是你　·　藍點是同區的朋友",HORIZONTAL_ALIGNMENT_LEFT,508,14,ink)
	draw_map_signals(origin,base,scale_value,area)

func draw_xinshe_map(origin: Vector2) -> void:
	var market := World.XINSHE_MARKET
	var area: Rect2i = market.BOUNDS
	var scale_value := minf(480.0 / float(area.size.x), 264.0 / float(area.size.y))
	var map_pos := origin + Vector2((560.0 - float(area.size.x) * scale_value) * 0.5, 70.0)
	var base := map_pos - Vector2(area.position) * scale_value
	var ink := Color("304e3b")
	var tints := {"hill":Color("91aa72"), "grass":Color("a2b67a"), "path":Color("dbc18c"),
		"flowers":Color("c98d9d"), "yard":Color("d5af85"), "cliff":Color("9a7d62")}
	draw_rect(Rect2(origin, Vector2(560, 420)), Color("f1e0bc"))
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			var cell := Vector2i(x, y)
			if not market.land(cell):continue
			var color: Color = tints.get(market.terrain(cell), Color("929f69"))
			if market.blocked(cell):color = color.darkened(0.23)
			draw_rect(Rect2(base + Vector2(cell) * scale_value, Vector2.ONE * scale_value), color)
	var sites := [[market.STATION, "山城公車站牌・回田尾"]]
	for id: String in market.SITES:
		sites.append([market.SITES[id], market.LABELS[id]])
	if World.XINSHE_FAIR_VENUE.active(data):sites.append([World.XINSHE_FAIR_VENUE.BASKET, "風土籃展桌"])
	var workshop:=World.XINSHE_MUSHROOM_WORKSHOP
	if data.get(workshop.VIEW_KEY,{}).get("accepted",false):
		for id: String in ["bed","rack"]:sites.append([workshop.SITES[id],workshop.LABELS[id]])
	for index in sites.size():
		var place: Array = sites[index]
		draw_wangan_number(base + (Vector2(place[0]) + Vector2(0.5, 0.5)) * scale_value, index + 1)
		var line_at := origin + Vector2(36 + float(index % 2) * 250, 344 + floorf(float(index) / 2.0) * 18)
		draw_string(font,line_at,"%d  %s" % [index + 1, place[1]],HORIZONTAL_ALIGNMENT_LEFT,246,14,ink)
	for id: String in data.players:
		var person: Dictionary = data.players[id]
		mark(base + Vector2(person.x, person.y) * scale_value, Color("c96755") if id == own_id else Color("537ea4"), true)
	draw_string(font,origin + Vector2(26,36),market.NAME,HORIZONTAL_ALIGNMENT_LEFT,508,19,ink)
	draw_string(font,origin + Vector2(26,61),"沿坡道逛香菇棚、果物攤和花市。",HORIZONTAL_ALIGNMENT_LEFT,508,14,ink)
	draw_string(font,origin + Vector2(26,410),"紅點是你　·　藍點是同區的朋友",HORIZONTAL_ALIGNMENT_LEFT,508,14,ink)
	draw_map_signals(origin,base,scale_value,area)

static func dongshi_sites() -> Array:
	var harbor=World.DONGSHI_HARBOR
	var gate:Dictionary=World.TRANSIT.points(harbor.REGION).get("bus",{})
	var sites:=[[harbor.STATION,str(gate.get("label","漁港站牌"))+"・回北門"]]
	for site:String in harbor.ORDER:sites.append([harbor.SITES[site],str(harbor.LABELS[site])])
	return sites

func draw_dongshi_map(origin:Vector2)->void:
	var harbor=World.DONGSHI_HARBOR
	var area:Rect2i=harbor.BOUNDS
	var scale_value:=12.0
	var base:=origin+Vector2(82,70)-Vector2(area.position)*scale_value
	var ink:=Color("2f4f4c")
	draw_rect(Rect2(origin,Vector2(560,420)),Color("f1e0bc"))
	draw_rect(Rect2(base+Vector2(area.position)*scale_value,Vector2(area.size)*scale_value),Color("72a6a5"))
	for y in range(area.position.y,area.end.y):
		for x in range(area.position.x,area.end.x):
			var cell:=Vector2i(x,y)
			if not harbor.land(cell):continue
			var tint:=Color("d6c9a3")
			if harbor.SHELTER.has_point(cell) or harbor.HUT.has_point(cell):tint=Color("a4604c")
			elif harbor.pier(cell):tint=Color("a67652")
			elif harbor.LANE.has_point(cell):tint=Color("e6d3a8")
			elif harbor.terrace(cell):tint=Color("dcc596")
			draw_rect(Rect2(base+Vector2(cell)*scale_value,Vector2.ONE*scale_value),tint)
	var sites:=dongshi_sites()
	for index in sites.size():
		var site:Array=sites[index]
		draw_wangan_number(base+(Vector2(site[0])+Vector2(0.5,0.5))*scale_value,index+1)
		var row:=origin+Vector2(38+float(index%2)*250,350+floorf(float(index)/2.0)*22)
		draw_string(font,row,"%d  %s"%[index+1,site[1]],HORIZONTAL_ALIGNMENT_LEFT,240,14,ink)
	var shelter:Rect2i=harbor.SHELTER
	draw_string(font,base+Vector2(shelter.position)*scale_value+Vector2(6,shelter.size.y*scale_value*0.5+5),"工作棚",HORIZONTAL_ALIGNMENT_LEFT,shelter.size.x*scale_value-8,13,Color("fff3d0"))
	for id:String in data.players:
		var person:Dictionary=data.players[id]
		mark(base+Vector2(person.x,person.y)*scale_value,Color("c96755") if id==own_id else Color("537ea4"),true)
	draw_string(font,origin+Vector2(26,36),harbor.NAME,HORIZONTAL_ALIGNMENT_LEFT,508,19,ink)
	draw_string(font,origin+Vector2(26,61),"西側是棧橋，沿著岸走可到蚵架和工作棚。",HORIZONTAL_ALIGNMENT_LEFT,508,14,ink)
	draw_string(font,origin+Vector2(26,400),"紅點是你，藍點是同區的朋友 · 公共保留區不可施工",HORIZONTAL_ALIGNMENT_LEFT,508,14,ink)
	draw_map_signals(origin,base,scale_value,area)

func draw_jibei_map(origin:Vector2,viewer:Dictionary) -> void:
	var ink:=Color("2f4f4c")
	var area:Rect2i=Jibei.BOUNDS.grow(1)
	var scale_value:=12.0
	var base:=origin+Vector2(40,82)-Vector2(area.position)*scale_value
	draw_rect(Rect2(origin,Vector2(560,420)),Color("92c6be"))
	for y in range(area.position.y,area.end.y):
		for x in range(area.position.x,area.end.x):
			var cell:=Vector2i(x,y)
			if not Jibei.land(cell):continue
			var tint:=Color("c6cf9c")
			if Jibei.pier(cell):tint=Color("bc8d60")
			elif Jibei.sand(cell):tint=Color("e3ca96")
			if y==Jibei.FIELD_ROW:tint=tint.darkened(0.06)
			if cell in Jibei.PROPS:tint=Color("9f7458")
			draw_rect(Rect2(base+Vector2(cell)*scale_value,Vector2.ONE*scale_value),tint)
	var sites:=jibei_sites()
	for index in sites.size():
		var site:Array=sites[index]
		var at:=base+(Vector2(site[0])+Vector2(0.5,0.5))*scale_value
		draw_wangan_number(at,index+1)
		var row:=origin+Vector2(24+(index%2)*270,284+(index/2)*24)
		draw_string(font,row,"%d  %s"%[index+1,site[1]],HORIZONTAL_ALIGNMENT_LEFT,250,14,ink)
	var sign_info:=return_sign(Jibei.REGION,int(viewer.get("exploration_points",0)))
	var harbor:=base+(Vector2(Jibei.HARBOR)+Vector2(0.5,0.5))*scale_value
	if sign_info.is_empty():draw_texture_rect(Shell.icon("map"),Rect2(harbor-Vector2(12,34),Vector2(24,24)),false)
	for id in data.players:
		var person:Dictionary=data.players[id]
		mark(base+Vector2(person.x,person.y)*scale_value,Color("c96755") if id==own_id else Color("537ea4"),true)
	draw_string(font,origin+Vector2(18,35),"澎湖・吉貝退潮海岸（地景縮編）",HORIZONTAL_ALIGNMENT_LEFT,524,19,ink)
	if not sign_info.is_empty():
		draw_return_sign(origin,base+(Vector2(sign_info.cell)+Vector2(0.5,0.5))*scale_value,sign_info.hint)
	else:
		draw_string(font,origin+Vector2(18,62),"走到港口站牌，按互動鍵開啟旅圖回風鈴渡口",HORIZONTAL_ALIGNMENT_LEFT,524,14,ink)
	draw_string(font,origin+Vector2(18,381),"綠 乾岸 · 米 退潮沙灘 · 褐 棧橋 · 深一階 觀察步道",HORIZONTAL_ALIGNMENT_LEFT,524,14,ink)
	draw_string(font,origin+Vector2(18,403),"紅點是你 · 藍點是朋友 · 公共保留區不可施工",HORIZONTAL_ALIGNMENT_LEFT,524,14,ink)
	draw_map_signals(origin,base,scale_value,area)

func draw_map_signals(origin:Vector2,base:Vector2,cell_scale:float,cells:=Rect2i(Vector2i.ZERO,World.SIZE),draw_route:=true) -> void:
	if draw_route:_draw_walking_site_route(base,cell_scale,cells)
	if cells.has_point(festival_pin):
		var at:=(base+(Vector2(festival_pin)+Vector2(0.5,0.5))*cell_scale).round()
		var emblem:=Rect2(at-Vector2(12,33),Vector2(24,24))
		draw_texture_rect(Shell.icon("letter"),emblem,false)
		draw_line(at-Vector2(0,8),at,Color("5b3929"),2.0)
	var slots:Dictionary={}
	for entry:Dictionary in data.get("map_signals",[]):
		var kind:String=entry.kind
		if not SignalLabels.has(kind):continue
		var at:=(base+(Vector2(entry.cell)+Vector2(0.5,0.5))*cell_scale).round()
		if not Rect2(origin,Vector2(560,420)).has_point(at):continue
		var index:int=slots.get(entry.cell,0)
		slots[entry.cell]=index+1
		var caption:String=SignalLabels[kind]
		var width:=ceilf(font.get_string_size(caption,HORIZONTAL_ALIGNMENT_LEFT,-1,14).x)+12.0
		var left:=clampf(at.x-width*0.5,origin.x,origin.x+560-width)
		var above:=clampf(at.y-25-index*22,origin.y,origin.y+398)
		var tint:Color=SIGNAL_COLORS[kind]
		var ink:=Color("fff3d1")
		tint.a=clampf(float(entry.remaining)/3000.0,0.0,1.0)
		ink.a=tint.a
		draw_line(at,Vector2(clampf(at.x,left,left+width),above+19),ink,2.0)
		draw_circle(at,3.0,ink)
		draw_rect(Rect2(left,above,width,20),tint)
		draw_rect(Rect2(left,above,width,20),ink,false,1.0)
		draw_string(font,Vector2(left+6,above+15),caption,HORIZONTAL_ALIGNMENT_LEFT,-1,14,ink)
	oar_base=base
	oar_scale=cell_scale
	oar_cells=cells
	if oar_focus!=World.OAR_SIGN.NO_CELL:
		var sign:Dictionary=data.get("objects",{}).get(World.key(oar_focus),{})
		var target:=oar_candidate if oar_candidate!=World.OAR_SIGN.NO_CELL else World.OAR_SIGN.cell(sign.get(World.OAR_SIGN.FIELD))
		var source:=oar_point(oar_focus)
		var source_visible:=cells.has_point(oar_focus)
		if cells.has_point(target):
			var pin:=oar_point(target)
			if source_visible and source!=pin:draw_dashed_line(source,pin,Color("254a49"),2.0,5.0)
			if not reduced_motion and oar_pin_pulse>0.0:
				draw_arc(pin,9.0+roundf(8.0*(1.0-oar_pin_pulse)),0.0,TAU,12,Color(1.0,0.95,0.8,oar_pin_pulse),2.0)
			draw_oar_pin(pin)
		if source_visible:draw_texture_rect(Shell.icon("sign"),Rect2(source-Vector2(8,17),Vector2(16,16)),false)
	else:
		var shown:={}
		for obj:Dictionary in data.get("objects",{}).values():
			if obj.get("type")!=World.OAR_SIGN.KIND or obj.get("owner")!=own_id:continue
			var target:=World.OAR_SIGN.cell(obj.get(World.OAR_SIGN.FIELD))
			if cells.has_point(target) and not shown.has(target):
				shown[target]=true
				draw_oar_pin(oar_point(target))
	if map_signal_mode and map_signal_candidate!=Vector2i(-1,-1) and cells.has_point(map_signal_candidate):
		var pin:=oar_point(map_signal_candidate)
		if not reduced_motion and oar_pin_pulse>0.0:
			draw_arc(pin,9.0+roundf(8.0*(1.0-oar_pin_pulse)),0.0,TAU,12,Color(1.0,0.75,0.5,oar_pin_pulse),2.0)
		draw_signal_cursor(pin)

func draw_signal_cursor(at:Vector2)->void:
	draw_circle(at,8.0,Color("fff1cd"))
	draw_circle(at,5.5,Color("735078"))
	draw_circle(at,2.0,Color("fff1cd"))

func oar_point(cell:Vector2i)->Vector2:
	return (oar_base+(Vector2(cell)+Vector2(0.5,0.5))*oar_scale).round()

func draw_oar_pin(at:Vector2)->void:
	draw_circle(at,8.0,Color("fff1cd"))
	draw_circle(at,5.5,Color("235b62"))
	draw_circle(at,2.0,Color("fff1cd"))

func mark(at:Vector2,color:Color,person:bool) -> void:
	if person:
		draw_circle(at,5,Color("fff7e4"))
		draw_circle(at,3,color)
	else:
		draw_rect(Rect2(at-Vector2(5,5),Vector2(10,10)),Color("fff7e4"))
		draw_rect(Rect2(at-Vector2(3,3),Vector2(6,6)),color)

func draw_mine_map(origin:Vector2,region:String) -> void:
	var depth:=int(region.trim_prefix("mine_"))
	draw_rect(Rect2(origin,Vector2(560,MINE_MAP_HEIGHT)),Color("e8d9b5"))
	draw_string(font,origin+Vector2(24,28),"金瓜石合作礦場・地下第 %d 層礦道圖"%depth,HORIZONTAL_ALIGNMENT_LEFT,510,19,Color("4b4539"))
	draw_string(font,origin+Vector2(24,49),"選擇地點後，沿金色路線走。",HORIZONTAL_ALIGNMENT_LEFT,510,14,Color("635944"))
	var cells := MineLayout.bounds(depth)
	var diagram := Rect2(origin+Vector2(45,62),Vector2(470,148))
	var map_scale := minf(14.0, minf(diagram.size.x/cells.size.x, diagram.size.y/cells.size.y))
	var first := (diagram.get_center()-Vector2(cells.size)*map_scale*0.5).round()
	var base := first-Vector2(cells.position)*map_scale
	var project := func(cell: Vector2) -> Vector2:
		return (base+cell*map_scale).round()
	var terrain := Rect2(first, (Vector2(cells.size)*map_scale).round())
	draw_rect(terrain.grow(5.0),Color("494548"))
	for y in range(cells.position.y,cells.end.y):
		for x in range(cells.position.x,cells.end.x):
			var cell := Vector2i(x,y)
			if not MineLayout.land(cell,depth):
				continue
			var at: Vector2 = project.call(Vector2(cell))
			var corner: Vector2 = project.call(Vector2(cell+Vector2i.ONE))
			var tint := Color("b5a18a") if MineLayout.BASE_RECT.has_point(cell) else Color("baa081")
			if depth==3 and World.MINES.POOL.has_point(cell):
				tint=Color("588e9a")
			draw_rect(Rect2(at,corner-at),tint)
			if data.get("objects",{}).has(World.key(cell)):
				draw_rect(Rect2((at+corner)*0.5-Vector2(3,3),Vector2(6,6)),Color("75543e"))
	_draw_walking_site_route(base,map_scale,cells)
	for node in World.MINES.NODES:
		var at: Vector2 = project.call(Vector2(node)+Vector2(0.5,0.5))
		draw_texture_rect(Shell.icon("pick"),Rect2(at-Vector2(10,10),Vector2(20,20)),false)
	var stations:=[World.MINES.UP,World.MINES.REST,World.MINES.SERVICE]
	var labels:=["返回山城" if depth==1 else "回到第 %d 層"%(depth-1),"休息補水","礦務工程"]
	var down_locked:=mine_down_locked(data,depth)
	if depth<World.MINES.MAX_DEPTH:
		stations.append(World.MINES.DOWN)
		labels.append("第 %d 層尚未開通"%(depth+1) if down_locked else "前往第 %d 層"%(depth+1))
	if depth>World.MINES.SHALLOW_DEPTH:
		stations.append(World.MINES.LIFT)
		labels.append("升降台回山城")
	for index in range(stations.size()):
		var at: Vector2 = project.call(Vector2(stations[index])+Vector2(0.5,0.5))
		draw_circle(at,10,Color("6f685d") if stations[index]==World.MINES.DOWN and down_locked else Color("614c37"))
		draw_string(font,at+Vector2(-4,5),str(index+1),HORIZONTAL_ALIGNMENT_LEFT,20,14,Color("fff0cb"))
		var legend:=origin+Vector2(35+(index%2)*270,233+(index/2)*22)
		draw_string(font,legend,"%d  %s"%[index+1,labels[index]],HORIZONTAL_ALIGNMENT_LEFT,240,15,Color("4b4539"))
	# Side-cave survey point: a diamond (stations are circles) in the next free legend slot.
	var survey:=MineSurveyUI.observation_status(data)
	if not survey.is_empty():
		var diamond_at: Vector2 = project.call(Vector2(survey.cell)+Vector2(0.5,0.5))
		var fill:=Color("8a8f8a") if survey.blocker!="" else (Color("4f7f6a") if survey.seen else Color("2f6f86"))
		var shape:=PackedVector2Array([diamond_at+Vector2(0,-11),diamond_at+Vector2(11,0),diamond_at+Vector2(0,11),diamond_at+Vector2(-11,0)])
		draw_colored_polygon(shape,fill)
		shape.append(shape[0])
		draw_polyline(shape,Color("fff0cb"),1.5,true)
		draw_string(font,diamond_at+Vector2(-7,5),"觀",HORIZONTAL_ALIGNMENT_LEFT,16,14,Color("fff0cb"))
		var slot:=stations.size()
		var state:="已記下" if survey.seen else "尚未觀察"
		if not survey.seen and survey.blocker=="occupied":state="從手帳觀察"
		elif not survey.seen and survey.blocker!="":state="暫緩觀察"
		draw_string(font,origin+Vector2(35+(slot%2)*270,233+(slot/2)*22),"觀  側洞觀察點・%s"%state,HORIZONTAL_ALIGNMENT_LEFT,240,15,Color("4b4539"))
	for id in data.players:
		var person:Dictionary=data.players[id]
		mark(project.call(Vector2(person.x,person.y)),Color("c96755") if id==own_id else Color("537ea4"),true)
	var sign_info:=return_sign(region,int(data.players.get(own_id,{}).get("exploration_points",0)))
	if not sign_info.is_empty():
		draw_return_sign(origin,project.call(Vector2(sign_info.cell)+Vector2(0.5,0.5)),sign_info.hint,312.0)
	draw_string(font,origin+Vector2(24,296),"紅點是你 · 藍點是朋友 · 鎬頭是礦料點",HORIZONTAL_ALIGNMENT_LEFT,510,14,Color("635944"))
	draw_map_signals(origin,base,map_scale,cells,false)
