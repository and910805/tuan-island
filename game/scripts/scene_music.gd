extends Node

const Market=preload("res://scripts/market_stall.gd")
const Transit=preload("res://scripts/transit.gd")
const Stone=preload("res://scripts/stone_workshop.gd")
const COURTYARD_TRACK:="home_courtyard"
const SOUTH_SHORE_TRACK:="home_south_shore"
const STAR_SHORE_TRACK:="home_star_shore"
const TEA_HOUSE_TRACK:="maokong_tea_house"
const SALT_PAN_TRACK:="beimen_salt_pans"
const QIGU_DUSK_TRACK:="qigu_bird_day"
const XINGANG_KILN_TRACK:="xingang_tile_day"
const PINGLIN_TEA_TRACK:="pinglin_winter_tea"
const XinpuDay=preload("res://scripts/xinpu_persimmon_day.gd")
const YuanliDay=preload("res://scripts/yuanli_weaving_day.gd")
const HaikouWind=preload("res://scripts/haikou_wind_night.gd")
const MagongFireworks=preload("res://scripts/magong_fireworks.gd")
const LukangEggDay=preload("res://scripts/lukang_egg_day.gd")
const DriftPost=preload("res://scripts/wangan_drift_post.gd")
const DriftVenue=preload("res://scripts/wangan_drift_post_venue.gd")
const RepairDay=preload("res://scripts/wangan_repair_day.gd")
const LateStalls=preload("res://scripts/wangan_late_stalls.gd")
const ChishangFeast=preload("res://scripts/chishang_rice_feast.gd")
const SanyiDay=preload("res://scripts/sanyi_wood_grain_day.gd")
const FuchengQixi=preload("res://scripts/fucheng_qixi_day.gd")
const Donggang=preload("res://scripts/donggang_shipwright.gd")
const HUAZHAI_TRACK:="home_huazhai"
const DRAGON_BOAT_TRACK:="lanyang_dragon_boat"
const MOON_SUPPER_TRACK:="home_moon_supper"
const WINTER_SOLSTICE_TRACK:="home_winter_solstice"
const ChimeFair=preload("res://scripts/wangan_chime_fair.gd")
const CHIME_FAIR_TRACK:="home_wangan_chime_fair"
const HarvestShow=preload("res://scripts/wangan_harvest_show.gd")
const SeedFair=preload("res://scripts/wangan_seed_fair.gd")
const HARVEST_SHOW_TRACK:="home_wangan_harvest_show"
const HARVEST_SHOW_RADIUS:=5.0
const NewYear=preload("res://scripts/dadaocheng_new_year.gd")
const DongshiOyster=preload("res://scripts/dongshi_oyster_day.gd")
const BeimenTasting=preload("res://scripts/beimen_tasting.gd")
const BeimenTastingVenue=preload("res://scripts/beimen_tasting_venue.gd")
const MeinongDay=preload("res://scripts/meinong_radish_day.gd")
const NanliaoKite=preload("res://scripts/nanliao_kite_day.gd")
const NanliaoTide=preload("res://scripts/nanliao_tide_fair.gd")
const PingxiWish=preload("res://scripts/pingxi_wish_night.gd")
const XinsheFair=preload("res://scripts/xinshe_flower_market.gd")
const Lighthouse=preload("res://scripts/wangan_lighthouse.gd")
const MINE_LANTERN_TRACK:="jinguashi_mine_lantern_night"
const TEA_EXHIBIT_TRACK:="maokong_tea_travel_exhibit"
const FLOWER_PARADE_TRACK:="tianwei_flower_parade"
const FLOWER_PARADE_AREA:=Rect2(15,20,27,9)
const TEA_EXHIBIT_AREA:=Rect2(16,21,12,7)
const MINE_LANTERN_RAIL_AREA:=Rect2(12,18,24,9)
const ZONE_TRACKS:=["home_forest","home_river","home_coast","home_market",COURTYARD_TRACK,SOUTH_SHORE_TRACK,STAR_SHORE_TRACK,TEA_HOUSE_TRACK,SALT_PAN_TRACK,HUAZHAI_TRACK,DRAGON_BOAT_TRACK,MOON_SUPPER_TRACK,WINTER_SOLSTICE_TRACK,MINE_LANTERN_TRACK,TEA_EXHIBIT_TRACK,FLOWER_PARADE_TRACK,CHIME_FAIR_TRACK,HARVEST_SHOW_TRACK,NewYear.KEY,DongshiOyster.KEY,BeimenTasting.KEY,Lighthouse.KEY,XinsheFair.KEY,PingxiWish.KEY,NanliaoKite.KEY,MeinongDay.KEY,QIGU_DUSK_TRACK,XINGANG_KILN_TRACK,PINGLIN_TEA_TRACK,XinpuDay.KEY,DriftPost.KEY,Donggang.KEY,YuanliDay.KEY,HaikouWind.TRACK_FESTIVAL,MagongFireworks.TRACK_FESTIVAL,LukangEggDay.TRACK_FESTIVAL,RepairDay.TRACK,LateStalls.KEY,ChishangFeast.KEY]
const Community=preload("res://scripts/community.gd")
# Hearing range around the community table on the Mid-Autumn pomelo supper days (chapter 19).
const MOON_SUPPER_RADIUS:=5.0
# Snapshot key of moon_supper.gd VIEW_KEY; a literal so this script needs no other chapter script.
const MOON_SUPPER_VIEW:="own_moon_supper"
# Hearing range around the community table for the winter-solstice tangyuan kitchen (chapter 19).
const WINTER_SOLSTICE_RADIUS:=5.0
# Literal snapshot key of the winter-solstice summary, so no other chapter script is preloaded here.
const WINTER_SOLSTICE_VIEW:="own_winter_solstice"
const DragonBoat=preload("res://scripts/dragon_boat_festival.gd")
# Hearing range around the Yilan riverside notice board (the race and tours are run from it).
const DRAGON_BOAT_RADIUS:=6.0
const Huazhai=preload("res://scripts/huazhai_lantern_festival.gd")
# Public festival venue (望安花宅 lantern lane); the track is heard only inside it.
const HUAZHAI_VENUE:=Rect2(32.0,25.0,20.0,13.0)
const SaltPan=preload("res://scripts/salt_pan.gd")
# Keep the connecting paths in the same music zone as the working pools.
const SALT_WORK_AREA:=Rect2(11.0,12.0,30.0,21.0)
const SALT_APPRENTICE_AREA:=Rect2(41.0,19.0,7.0,5.0)
const TeaHouse=preload("res://scripts/tea_revisit.gd")
const TEA_HOUSE_MUSIC_RADIUS:=2.5
const TeaInterior=preload("res://scripts/tea_house_interior.gd")
const Springs=preload("res://scripts/warm_springs.gd")
const PotteryWorkshop=preload("res://scripts/pottery_workshop_interior.gd")
const WanganCoast=preload("res://scripts/wangan_coast.gd")
const WanganMemory=preload("res://scripts/wangan_memory.gd")
const INN_TRACK:="warm_springs_interior"
const POTTERY_WORKSHOP_TRACK:="yingge_pottery_workshop"
const SETTING_TRACKS:=["house_interior","greenhouse_interior","island_voyage",INN_TRACK,POTTERY_WORKSHOP_TRACK]
const PUBLIC_INTERIOR_TRACKS:=[INN_TRACK,POTTERY_WORKSHOP_TRACK]
const MILESTONE_TRACKS:=["story_bridge","story_picnic","story_kitchen","story_hoist","story_boat"]
const ZONE_DWELL_SECONDS:=2.8
const FADE_SECONDS:=1.1
const BRIDGE_AND_RIVER:=Rect2(51.0,25.0,10.0,22.0)
const WEST_WOODS:=Rect2(15.0,15.0,15.0,30.0)
const SILENT_DB:=-80.0

var scene_id:=""
var volume:=0.35
var current:AudioStreamPlayer
var outgoing:AudioStreamPlayer
var fade:Tween
var blend:=1.0
var outgoing_gain:=0.0
var world_region:=""
var pending_track:=""
var pending_seconds:=0.0
var story_return_track:=""
var milestone_return_track:=""
var in_tea_house:=false

static func track_for(region:String,world_time:float) -> String:
	if region=="home":
		var hour:=fposmod(world_time,1440.0)/60.0
		if hour<6.0 or hour>=19.0:return "home_night"
	return region

func _ready() -> void:
	current=make_player()
	outgoing=make_player()
	set_process(false)

func make_player() -> AudioStreamPlayer:
	var voice:=AudioStreamPlayer.new()
	add_child(voice)
	voice.volume_db=SILENT_DB
	voice.finished.connect(_finish_milestone.bind(voice))
	return voice

static func home_zone(snapshot:Dictionary,position:Vector2) -> String:
	var market:=Market.active_cell(snapshot)
	if market!=Market.NO_CELL and position.distance_squared_to(Vector2(market)+Vector2(0.5,0.5))<=9.0:
		return "home_market"
	if Rect2(WanganMemory.COURT).has_point(position) and WanganMemory.courtyard_available(snapshot):return COURTYARD_TRACK
	if WanganCoast.VISITOR_AREA.has_point(position):return SOUTH_SHORE_TRACK
	if snapshot.get("wangan_star_walk",false) and WanganCoast.star_shore(Vector2i(position.floor())):return STAR_SHORE_TRACK
	var pier:=Vector2(Transit.STATIONS.home.cell)+Vector2(0.5,0.5)
	if position.distance_squared_to(pier)<=7.5 or WanganCoast.ferry_walk(Vector2i(position.floor())):return "home_coast"
	if BRIDGE_AND_RIVER.has_point(position):return "home_river"
	if WEST_WOODS.has_point(position):return "home_forest"
	return ""

static func indoor_track(snapshot:Dictionary,region:String,person:Dictionary) -> String:
	if person.is_empty() or person.get("at_sea",false):return ""
	if region==Springs.REGION and Springs.in_inn(person):return INN_TRACK
	if region==PotteryWorkshop.REGION and PotteryWorkshop.inside(person):return POTTERY_WORKSHOP_TRACK
	if region==TeaInterior.REGION and TeaInterior.inside(person):return TEA_HOUSE_TRACK
	var tile:="%d,%d"%[floori(float(person.x)),floori(float(person.y))]
	var roof:Dictionary=snapshot.get("roofs",{}).get(tile,{})
	match roof.get("type",""):
		"roof",preload("res://scripts/terracotta_roof.gd").KIND:return "house_interior"
		"greenhouse_roof":return "greenhouse_interior"
		preload("res://scripts/greenhouse_glass.gd").XINGHE_ROOF:
			if preload("res://scripts/greenhouse_glass.gd").covered(snapshot,tile):return "greenhouse_interior"
	return ""

# True while this player's venue is open: the public festival night, or this player's own joined and
# not-yet-finished edition afterwards. Same rule as the venue art and the World stall (Huazhai.venue_phase);
# "finished" is this year's finale, never the lifetime keepsake claim. Preparation stays silent.
static func huazhai_live(snapshot:Dictionary) -> bool:
	return Huazhai.venue_phase(snapshot)=="open"

static func huazhai_track(snapshot:Dictionary,region:String,position:Vector2) -> String:
	if region!="home" or not snapshot.get("picnic",false) or not HUAZHAI_VENUE.has_point(position):return ""
	return HUAZHAI_TRACK if huazhai_live(snapshot) else ""

# True while this player's dragon-boat day is on: the public days (calendar phase "open"), or a replay day
# on which this player is in a live race or on a tour. Pure rules from the client summary
# (time + own_dragon_boat_festival); no identity strings are read.
static func dragon_boat_live(snapshot:Dictionary) -> bool:
	var raw_own:Variant=snapshot.get(DragonBoat.VIEW_KEY,{})
	var own:Dictionary=raw_own if raw_own is Dictionary else {}
	var cal:Dictionary={}
	var t:Variant=snapshot.get("time",null)
	if t is int or t is float:cal=DragonBoat.calendar(float(t))
	elif own.get("calendar",null) is Dictionary:cal=own.calendar
	var phase:=str(cal.get("phase",""))
	if phase=="open":return true
	if phase!="replay":return false
	var raw_me:Variant=own.get("me",{})
	var me:Dictionary=raw_me if raw_me is Dictionary else {}
	var in_race:Variant=me.get("in_race",false)
	var touring:Variant=me.get("touring",false)
	return (in_race is bool and in_race) or (touring is bool and touring)

static func dragon_boat_track(snapshot:Dictionary,region:String,position:Vector2) -> String:
	var picnic:Variant=snapshot.get("picnic",false)
	if region!=DragonBoat.REGION or not picnic is bool or not picnic:return ""
	if not is_finite(position.x) or not is_finite(position.y):return ""
	if position.distance_to(Vector2(DragonBoat.DOCK)+Vector2(0.5,0.5))>DRAGON_BOAT_RADIUS:return ""
	return DRAGON_BOAT_TRACK if dragon_boat_live(snapshot) else ""

# Pure rule from the listener's own summary: public days (phase "open"), or a replay day while this
# player is viewing the moonrise. Only real booleans count; malformed summaries are silent.
static func moon_supper_live(snapshot:Dictionary) -> bool:
	var raw_own:Variant=snapshot.get(MOON_SUPPER_VIEW,{})
	if not raw_own is Dictionary:return false
	var own:Dictionary=raw_own
	var raw_cal:Variant=own.get("calendar",{})
	if not raw_cal is Dictionary:return false
	var phase:=str(raw_cal.get("phase",""))
	if phase=="open":return true
	var viewing:Variant=own.get("viewing",false)
	return phase=="replay" and viewing is bool and viewing

static func moon_supper_track(snapshot:Dictionary,region:String,position:Vector2) -> String:
	var picnic:Variant=snapshot.get("picnic",false)
	if region!="home" or not picnic is bool or not picnic:return ""
	if not is_finite(position.x) or not is_finite(position.y):return ""
	var table:=Community.table_cell(snapshot)
	if table==Community.NO_CELL:return ""
	if position.distance_to(Vector2(table)+Vector2(0.5,0.5))>MOON_SUPPER_RADIUS:return ""
	return MOON_SUPPER_TRACK if moon_supper_live(snapshot) else ""

# Public days (phase "open"), or a replay day for a player whose own summary says joined is true.
# Only real booleans and dictionaries count; malformed summaries are silent.
static func winter_solstice_live(snapshot:Dictionary) -> bool:
	var raw_own:Variant=snapshot.get(WINTER_SOLSTICE_VIEW,{})
	if not raw_own is Dictionary:return false
	var own:Dictionary=raw_own
	var raw_cal:Variant=own.get("calendar",{})
	if not raw_cal is Dictionary:return false
	var phase:=str(raw_cal.get("phase",""))
	if phase=="open":return true
	var joined:Variant=own.get("joined",false)
	return phase=="replay" and joined is bool and joined

static func winter_solstice_track(snapshot:Dictionary,region:String,position:Vector2) -> String:
	var picnic:Variant=snapshot.get("picnic",false)
	if region!="home" or not picnic is bool or not picnic:return ""
	if not is_finite(position.x) or not is_finite(position.y):return ""
	var table:=Community.table_cell(snapshot)
	if table==Community.NO_CELL:return ""
	if position.distance_to(Vector2(table)+Vector2(0.5,0.5))>WINTER_SOLSTICE_RADIUS:return ""
	return WINTER_SOLSTICE_TRACK if winter_solstice_live(snapshot) else ""

static func mine_lantern_track(snapshot:Dictionary,region:String,position:Vector2)->String:
	if region!="jinguashi" or not MINE_LANTERN_RAIL_AREA.has_point(position):return ""
	var activity:Dictionary=snapshot.get("own_mine_lantern_night",{})
	if not activity.get("joined",false):return ""
	match activity.get("stage",""):
		"preparing","ready","rolling","arrived":return MINE_LANTERN_TRACK
		"unloaded":
			if activity.get("earned",false) and not activity.get("claimed",false):return MINE_LANTERN_TRACK
	return ""

static func tea_exhibit_track(snapshot:Dictionary,region:String,position:Vector2)->String:
	if region!="maokong" or not TEA_EXHIBIT_AREA.has_point(position):return ""
	var exhibit:Dictionary=snapshot.get("own_tea_travel_exhibit",{})
	if not exhibit.get("joined",false):return ""
	if exhibit.get("claimed",false) and exhibit.get("served",[]).size()==2:return ""
	return TEA_EXHIBIT_TRACK

static func flower_parade_track(snapshot:Dictionary,region:String,position:Vector2)->String:
	if region!="tianwei" or not FLOWER_PARADE_AREA.has_point(position):return ""
	var parade:Dictionary=snapshot.get("own_flower_parade",{})
	if parade.get("stage","idle") in ["rolling","arrived"]:return FLOWER_PARADE_TRACK
	if parade.get("joined",false) and parade.get("stage","") in ["decorating","ready"]:return FLOWER_PARADE_TRACK
	return ""

static func harvest_show_track(snapshot:Dictionary,region:String,position:Vector2)->String:
	var picnic:Variant=snapshot.get("picnic",false)
	if region!="home" or not picnic is bool or not picnic or not position.is_finite():return ""
	var time:Variant=snapshot.get("time",null)
	if not (time is float or time is int) or HarvestShow.calendar(float(time)).phase!="open":return ""
	var center:=Vector2(HarvestShow.venue_cell(snapshot))+Vector2(0.5,0.5)
	return HARVEST_SHOW_TRACK if position.distance_to(center)<=HARVEST_SHOW_RADIUS else ""

static func local_track(snapshot:Dictionary,region:String,person:Dictionary) -> String:
	if region=="home":
		var venue:Dictionary=snapshot.get(SeedFair.VIEW_KEY,{}).get("sites",{})
		var feet:=Vector2(float(person.get("x",INF)),float(person.get("y",INF)))
		for cell:Vector2i in venue.values():
			if feet.distance_squared_to(Vector2(cell)+Vector2(0.5,0.5))<=8.0*8.0:return SeedFair.KEY
	if person.is_empty():return ""
	if person.get("at_sea",false):return "island_voyage"
	if region=="qigu" and snapshot.get("qigu_bird_day_public",{}).get("watching",false):
		return QIGU_DUSK_TRACK
	if region=="xingang" and snapshot.get("xingang_tile_day_public",{}).get("watching",false):
		return XINGANG_KILN_TRACK
	if region=="pinglin" and snapshot.get("pinglin_winter_tea_public",{}).get("watching",false):
		return PINGLIN_TEA_TRACK
	if region==XinpuDay.REGION and snapshot.get(XinpuDay.VIEW_KEY,{}).get("phase","")=="open":
		return XinpuDay.KEY
	if region==YuanliDay.REGION and snapshot.get(YuanliDay.VIEW_KEY,{}).get("phase","")=="open":
		return YuanliDay.KEY
	if region==SanyiDay.REGION and snapshot.get(SanyiDay.VIEW_KEY,{}).get("phase","")=="open":
		return SanyiDay.KEY
	if region==FuchengQixi.REGION and snapshot.get(FuchengQixi.VIEW_KEY,{}).get("phase","")=="open":
		return FuchengQixi.KEY
	if region==HaikouWind.REGION:
		return HaikouWind.TRACK_FESTIVAL if snapshot.get(HaikouWind.VIEW_KEY,{}).get("phase","") in ["open","replay"] else HaikouWind.TRACK_DAILY
	if region==MagongFireworks.REGION:
		var magong_phase:String=str(snapshot.get(MagongFireworks.VIEW_KEY,{}).get("phase",snapshot.get(MagongFireworks.PUBLIC_KEY,{}).get("phase","")))
		return MagongFireworks.TRACK_FESTIVAL if magong_phase in ["prep","show"] else MagongFireworks.TRACK_DAILY
	if region==LukangEggDay.REGION:
		var lukang_phase:String=str(snapshot.get(LukangEggDay.VIEW_KEY,{}).get("phase",snapshot.get(LukangEggDay.PUBLIC_KEY,{}).get("phase","")))
		return LukangEggDay.TRACK_FESTIVAL if lukang_phase in ["open","makeup"] else LukangEggDay.TRACK_DAILY
	if region==Donggang.REGION and snapshot.get(Donggang.PUBLIC_KEY,{}).get("watching",false):
		return Donggang.KEY
	if region=="meinong" and snapshot.get(MeinongDay.VIEW_KEY,{}).get("phase","") in ["open","replay"]:
		return MeinongDay.KEY
	if region=="nanliao" and snapshot.get(NanliaoKite.VIEW_KEY,{}).get("phase","")=="open":
		return NanliaoKite.KEY
	if region==NanliaoTide.REGION and snapshot.get(NanliaoTide.VIEW_KEY,{}).get("phase","")=="open":
		return NanliaoTide.KEY
	if region=="pingxi" and snapshot.get(PingxiWish.VIEW_KEY,{}).get("phase","")=="open":
		return PingxiWish.KEY
	if region=="xinshe" and snapshot.get(XinsheFair.VIEW_KEY,{}).get("phase","")=="open":
		return XinsheFair.KEY
	if region=="dongshi" and snapshot.get(DongshiOyster.VIEW_KEY,{}).get("phase","")=="open":
		return DongshiOyster.KEY
	if region=="dadaocheng" and snapshot.get("picnic",false) and NewYear.calendar(float(snapshot.get("time",0.0))).phase=="open":
		return NewYear.KEY
	var indoor:=indoor_track(snapshot,region,person)
	if not indoor.is_empty():return indoor
	var position:=Vector2(float(person.x),float(person.y))
	if region==ChishangFeast.REGION and ChishangFeast.calendar(snapshot.get("time",0.0)).phase in ["open","makeup"]:
		return ChishangFeast.KEY
	if region=="home":
		for cell: Vector2i in snapshot.get("wangan_late_stalls_sites",{}).values():
			if position.distance_squared_to(Vector2(cell)+Vector2(0.5,0.5))<=36.0:return LateStalls.KEY
	if region==RepairDay.REGION and snapshot.get("picnic",false):
		var repair:Dictionary=snapshot.get(RepairDay.PUBLIC_KEY,{})
		var shed:Variant=repair.get("sites",{}).get("shed") if repair.get("sites") is Dictionary else null
		if str(repair.get("phase","")) in ["open","closing"] and shed is Array and shed.size()>=2:
			if position.distance_to(Vector2(float(shed[0]),float(shed[1]))+Vector2(0.5,0.5))<=8.0:
				return RepairDay.TRACK
	if region==DriftPost.REGION:
		var desk:Dictionary=snapshot.get(DriftPost.VIEW_KEY,{})
		var cell:=DriftVenue.decode(desk.get("desk"))
		if cell.x>=0 and desk.get("watching",false) and position.distance_to(Vector2(cell)+Vector2(0.5,0.5))<=7.0:
			return DriftPost.KEY
	if region == "home" and WanganCoast.VISITOR_AREA.grow(1.0).has_point(position):
		if snapshot.get("wangan_star_night_public", {}).get("watching", false):return STAR_SHORE_TRACK
		var timing: Dictionary = snapshot.get(Lighthouse.VIEW_KEY, {})
		if timing.get("phase") == "open":return Lighthouse.KEY
	var harvest:=harvest_show_track(snapshot,region,position)
	if not harvest.is_empty():return harvest
	if region=="home" and snapshot.get("picnic",false) and position.distance_squared_to(Vector2(ChimeFair.CELL)+Vector2(0.5,0.5))<=25.0:
		if ChimeFair.calendar(float(snapshot.get("time",0.0))).phase=="open":return CHIME_FAIR_TRACK
	var festival:=huazhai_track(snapshot,region,position)
	if not festival.is_empty():return festival
	var supper:=moon_supper_track(snapshot,region,position)
	if not supper.is_empty():return supper
	var solstice:=winter_solstice_track(snapshot,region,position)
	if not solstice.is_empty():return solstice
	var boat_day:=dragon_boat_track(snapshot,region,position)
	if not boat_day.is_empty():return boat_day
	var rail_night:=mine_lantern_track(snapshot,region,position)
	if not rail_night.is_empty():return rail_night
	var tea_evening:=tea_exhibit_track(snapshot,region,position)
	if not tea_evening.is_empty():return tea_evening
	var parade:=flower_parade_track(snapshot,region,position)
	if not parade.is_empty():return parade
	if region==TeaHouse.FILL_REGION and TeaHouse.house_open(snapshot):
		var table:=Vector2(TeaHouse.HOUSE_SITE)+Vector2(0.5,0.5)
		if position.distance_squared_to(table)<=TEA_HOUSE_MUSIC_RADIUS*TEA_HOUSE_MUSIC_RADIUS:return TEA_HOUSE_TRACK
	if region==SaltPan.REGION:
		var tasting: Dictionary = snapshot.get(BeimenTasting.VIEW_KEY, {})
		if tasting.get("phase") == "open":
			for point: Vector2 in BeimenTastingVenue.points(snapshot).values():
				if position.distance_squared_to(point) <= 25.0:
					return BeimenTasting.KEY
		if SALT_WORK_AREA.has_point(position) or SALT_APPRENTICE_AREA.has_point(position) or Rect2(SaltPan.HERITAGE_VIEW).has_point(position):
			return SALT_PAN_TRACK
	return home_zone(snapshot,position) if region=="home" else ""

func set_world(snapshot:Dictionary,own_id:String) -> void:
	if DisplayServer.get_name()=="headless":return
	var region:=str(snapshot.get("region_id","home"))
	var base_track:=track_for(region,float(snapshot.get("time",0.0)))
	var person:Dictionary=snapshot.get("players",{}).get(own_id,{})
	var zone:=local_track(snapshot,region,person)
	var target:=base_track if zone.is_empty() else zone
	if not story_return_track.is_empty():
		# Keep the story playing, but remember where its reader actually is now.
		# Time, roofs and server-directed travel can change behind the story UI.
		if not person.is_empty():
			story_return_track=target
			world_region=region
		cancel_pending()
		return
	if region!=world_region:
		milestone_return_track=""
		world_region=region
		in_tea_house=not person.is_empty() and region==TeaInterior.REGION and TeaInterior.inside(person)
		cancel_pending()
		set_scene(target)
		return
	if person.is_empty():return
	# Crossing the tea-house door switches music at once instead of waiting out the zone dwell.
	var tea_inside:=region==TeaInterior.REGION and TeaInterior.inside(person)
	if tea_inside!=in_tea_house:
		in_tea_house=tea_inside
		milestone_return_track=""
		cancel_pending()
		set_scene(target)
		return
	if target in PUBLIC_INTERIOR_TRACKS or scene_id in PUBLIC_INTERIOR_TRACKS:
		milestone_return_track=""
		cancel_pending()
		set_scene(target)
		return
	if not milestone_return_track.is_empty():
		if target!="island_voyage":
			milestone_return_track=target
			return
		milestone_return_track=""
	if (zone.is_empty() and scene_id not in ZONE_TRACKS and scene_id not in SETTING_TRACKS) or target=="island_voyage" or scene_id=="island_voyage":
		cancel_pending()
		set_scene(target)
		return
	if target==scene_id:
		cancel_pending()
	elif target!=pending_track:
		pending_track=target
		pending_seconds=ZONE_DWELL_SECONDS
		set_process(true)

func _process(delta:float) -> void:
	pending_seconds-=delta
	if pending_seconds>0.0:return
	var target:=pending_track
	cancel_pending()
	set_scene(target)

func cancel_pending() -> void:
	pending_track=""
	pending_seconds=0.0
	set_process(false)

func set_title() -> void:
	story_return_track=""
	milestone_return_track=""
	world_region=""
	cancel_pending()
	set_scene("title")

func set_epilogue(active:bool) -> void:
	if active:
		if scene_id.is_empty() or not story_return_track.is_empty():return
		story_return_track=scene_id if milestone_return_track.is_empty() else milestone_return_track
		milestone_return_track=""
		cancel_pending()
		set_scene("festival_epilogue")
	elif not story_return_track.is_empty():
		var previous:=story_return_track
		story_return_track=""
		set_scene(previous)

static func milestone_for(previous:Dictionary,snapshot:Dictionary) -> String:
	if previous.is_empty() or previous.get("region_id")!=snapshot.get("region_id"):return ""
	if int(previous.get("dock_stage",0))<2 and int(snapshot.get("dock_stage",0))>=2:return "story_boat"
	if not previous.get("mine_depths",{}).get("hoist",false) and snapshot.get("mine_depths",{}).get("hoist",false):return "story_hoist"
	if not previous.get("public_kitchen",{}).get("opened",false) and snapshot.get("public_kitchen",{}).get("opened",false):return "story_kitchen"
	if not previous.get("picnic",false) and snapshot.get("picnic",false):return "story_picnic"
	if not Stone.bridge_open(previous) and Stone.bridge_open(snapshot):return "story_bridge"
	return ""

func play_milestone(track:String) -> void:
	if scene_id.is_empty() or scene_id=="island_voyage" or not story_return_track.is_empty() or track not in MILESTONE_TRACKS:return
	if milestone_return_track.is_empty():milestone_return_track=scene_id
	cancel_pending()
	set_scene(track)

func _finish_milestone(voice:AudioStreamPlayer) -> void:
	if voice!=current or milestone_return_track.is_empty():return
	var target:=milestone_return_track
	milestone_return_track=""
	set_scene(target)

func set_scene(id:String) -> void:
	if scene_id==id or DisplayServer.get_name()=="headless":return
	var path:="res://assets/music/%s.ogg"%id
	if not ResourceLoader.exists(path):return
	var track:=load(path) as AudioStreamOggVorbis
	if track==null:return
	track.loop=id not in MILESTONE_TRACKS
	if fade!=null:fade.kill()
	var incoming_gain:=0.0
	var old_gain:=outgoing_gain
	var resume_outgoing:=outgoing.playing and outgoing.stream==track
	if resume_outgoing:
		incoming_gain=outgoing_gain
	# Reuse a returning track in place. Otherwise keep the louder recording.
	if resume_outgoing or not outgoing.playing or blend>=outgoing_gain:
		var old:=current
		old_gain=blend if current.playing else 0.0
		current=outgoing
		outgoing=old
	if not resume_outgoing:
		current.stop()
		current.stream=track
		current.volume_db=SILENT_DB
		current.play()
	scene_id=id
	blend=incoming_gain
	fade=create_tween()
	fade.tween_method(func(weight:float):
		blend=lerpf(incoming_gain,1.0,weight)
		apply_gain(old_gain*(1.0-weight)),0.0,1.0,FADE_SECONDS)
	fade.tween_callback(func():
		outgoing.stop()
		outgoing.stream=null)
	apply_gain(old_gain)

func set_volume(amount:float) -> void:
	volume=amount
	if current!=null:apply_gain(outgoing_gain)

func apply_gain(prior:float) -> void:
	outgoing_gain=prior
	current.volume_db=to_db(volume*sqrt(blend))
	outgoing.volume_db=to_db(volume*sqrt(prior))

static func to_db(gain:float) -> float:
	return SILENT_DB if gain<=0.0001 else linear_to_db(gain)

func stop() -> void:
	story_return_track=""
	milestone_return_track=""
	world_region=""
	cancel_pending()
	if fade!=null:fade.kill()
	if current!=null:
		for voice:AudioStreamPlayer in [current,outgoing]:
			voice.stop()
			voice.stream=null
			voice.volume_db=SILENT_DB
	scene_id=""
	blend=1.0
	outgoing_gain=0.0
