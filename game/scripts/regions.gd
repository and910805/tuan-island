extends RefCounted
const Transit=preload("res://scripts/transit.gd")
const HOME := "home"
const LANYANG := "lanyang"
const JINGUASHI := "jinguashi"
const TIANWEI := "tianwei"
const BEIMEN := "beimen"
const FlowerNursery = preload("res://scripts/flower_nursery.gd")
const SaltPan = preload("res://scripts/salt_pan.gd")
const Springs = preload("res://scripts/warm_springs.gd")
const Bamboo = preload("res://scripts/bamboo_grove.gd")
const StarGarden = preload("res://scripts/star_garden.gd")
const Mines = preload("res://scripts/mine_depths.gd")
const Cart = preload("res://scripts/party_cart.gd")
const TeaHouse = preload("res://scripts/tea_house_interior.gd")
const Pottery = preload("res://scripts/pottery_workshop_interior.gd")
const MineLayout = preload("res://scripts/mine_layout.gd")
const Jibei = preload("res://scripts/jibei_shore.gd")
const Dadaocheng = preload("res://scripts/dadaocheng_street.gd")
const Dongshi = preload("res://scripts/dongshi_harbor.gd")
const Madou = preload("res://scripts/madou_orchard.gd")
const Qigu = preload("res://scripts/qigu_wetland.gd")
const Meinong = preload("res://scripts/meinong_farm.gd")
const Nanliao = preload("res://scripts/nanliao_harbor.gd")
const Pingxi = preload("res://scripts/pingxi_street.gd")
const Xinshe = preload("res://scripts/xinshe_market.gd")
const Xingang = preload("res://scripts/xingang_pottery.gd")
const Pinglin = preload("res://scripts/pinglin_tea_street.gd")
const Chishang = preload("res://scripts/chishang_valley.gd")
const Sanyi = preload("res://scripts/sanyi_workshop.gd")
const Fucheng = preload("res://scripts/fucheng_blessing_street.gd")
const JIBEI := Jibei.REGION
const ALL := [HOME,LANYANG,JINGUASHI,"toucheng","ruifang","jiufen","mine_1","mine_2","mine_3","mine_4","mine_5","maokong","yingge",TIANWEI,BEIMEN,Springs.REGION,Bamboo.REGION,StarGarden.REGION,"mine_6","mine_7","mine_8","mine_9","mine_10","mine_11","mine_12","mine_13","mine_14","mine_15",Cart.REGION,JIBEI,Dadaocheng.REGION,Dongshi.REGION,Xinshe.REGION,Pingxi.REGION,Nanliao.REGION,Transit.XINPU_REGION,Transit.YUANLI_REGION,Meinong.REGION,Madou.REGION,Qigu.REGION,Xingang.REGION,Pinglin.REGION,Transit.DONGGANG_REGION,Transit.HAIKOU_REGION,Transit.MAGONG_REGION,Transit.LUKANG_REGION,Transit.CHISHANG_REGION,Transit.SANYI_REGION,Transit.FUCHENG_REGION]
## T067 deep floors carry no pre-existing tile edits; older saves load empty layers.
const DEEP_MINES := ["mine_6","mine_7","mine_8","mine_9","mine_10","mine_11","mine_12","mine_13","mine_14","mine_15"]
const ANGLING_RESERVES := [Springs.REGION,Bamboo.REGION,StarGarden.REGION]
const SIZE := Vector2i(80,60)
const RICE_BANKS := [Rect2i(32,24,1,4),Rect2i(35,24,1,4)]

static func rice_paddy(p:Vector2i,region:String)->bool:
	return region==LANYANG and (RICE_BANKS[0].has_point(p) or RICE_BANKS[1].has_point(p))
const LAYERS := ["crops","objects","ground","roofs","edges","forest","removed","damage","next_network_check","next_logistics_check"]

static func fresh() -> Dictionary:
	var result := {}
	for field in LAYERS:
		result[field] = 0.0 if field.begins_with("next_") else {}
	return result

static func exit_cell(region: String) -> Vector2i:
	if region==Cart.REGION:return Cart.EXIT
	if Transit.STATIONS.has(region):return Transit.STATIONS[region].cell
	return Vector2i(11,20) if region != HOME else Vector2i(47,30)

static func spawn(region: String) -> Vector2:
	if region==Cart.REGION:return Cart.SPAWN
	if Transit.STATIONS.has(region):return Transit.STATIONS[region].arrival
	return Vector2(12.5,20.5) if region != HOME else Vector2(46.5,30.5)

static func label(region: String) -> String:
	if region==Cart.REGION:return "金瓜石・礦車搬運坑道"
	if Transit.STATIONS.has(region):return Transit.STATIONS[region].name
	if region in Mines.IDS:return "合作礦場第 %d 層" % (Mines.IDS.find(region)+1)
	match region:
		LANYANG:return "蘭陽試作田"
		JINGUASHI:return "金瓜石山城"
	return "風鈴渡口"

static func arrival_notice(region:String)->String:
	return "已抵達%s。"%label(region)

static func land(p: Vector2i, region: String = LANYANG) -> bool:
	if region==Cart.REGION:return Cart.BOUNDS.has_point(p)
	if region==JIBEI:return Jibei.land(p)
	if region==Dadaocheng.REGION:return Dadaocheng.land(p)
	if region==Dongshi.REGION:return Dongshi.land(p)
	if region==Xinshe.REGION:return Xinshe.land(p)
	if region==Pingxi.REGION:return Pingxi.land(p)
	if region==Nanliao.REGION:return Nanliao.land(p)
	if region==Transit.XINPU_REGION:return Transit.XINPU_BOUNDS.has_point(p)
	if region==Transit.YUANLI_REGION:return yuanli_land(p)
	if region==Transit.DONGGANG_REGION:return Transit.DONGGANG_BOUNDS.has_point(p)
	if region==Transit.HAIKOU_REGION:return haikou_land(p)
	if region==Transit.MAGONG_REGION:return magong_land(p)
	if region==Transit.LUKANG_REGION:return lukang_land(p)
	if region==Transit.CHISHANG_REGION:return Chishang.land(p)
	if region==Transit.SANYI_REGION:return Sanyi.land(p)
	if region==Transit.FUCHENG_REGION:return Fucheng.land(p)
	if region==Meinong.REGION:return Meinong.land(p)
	if region==Madou.REGION:return Madou.land(p)
	if region==Qigu.REGION:return Qigu.land(p)
	if region==Xingang.REGION:return Xingang.land(p)
	if region==Pinglin.REGION:return Pinglin.land(p)
	if region==StarGarden.REGION:return StarGarden.LAND.has_point(p) and not StarGarden.POOL.has_point(p)
	if region==Bamboo.REGION:return Bamboo.LAND.has_point(p) and not Bamboo.water(p)
	if region==Springs.REGION:return Springs.INN_ROOM.has_point(p) or (Springs.LAND.has_point(p) and Springs.spot(p).is_empty())
	if region == TIANWEI:return FlowerNursery.land(p)
	if region == BEIMEN:return SaltPan.land(p)
	if region==TeaHouse.REGION and TeaHouse.ROOM.has_point(p):return true
	if region==Pottery.REGION and Pottery.ROOM.has_point(p):return true
	if region in Transit.TEA_STOPS:
		return Rect2i(8,12,30,19).has_point(p) and not (p.x>33 and p.y<16) and not (p.x<11 and p.y>27)
	if region in Transit.LOCAL:return Transit.PLAZA.has_point(p)
	var depth:=Mines.IDS.find(region)+1
	if depth>0:return MineLayout.land(p,depth)
	if region == JINGUASHI:
		if preload("res://scripts/bobo_workshop.gd").ANNEX.has_point(p):return true
		return p.x >= 6 and p.x <= 53 and p.y >= 9 + int(maxi(p.x-34,0)/3.0) and p.y <= 43 - int(maxi(p.x-30,0)/4.0)
	return p.x >= 5 and p.x <= 72 and p.y >= 6 and p.y <= 52

# 苑裡：工寮（WORKSHOP）北、東、南三面是實牆，只有西側整排開口可進出；織架格與周邊都在牆內可站。
static func yuanli_wall(p:Vector2i)->bool:
	var shop:Rect2i=preload("res://scripts/yuanli_weaving_day.gd").WORKSHOP
	if not shop.has_point(p):return false
	return p.y==shop.position.y or p.y==shop.end.y-1 or p.x==shop.end.x-1

static func yuanli_land(p:Vector2i)->bool:
	return Transit.YUANLI_BOUNDS.has_point(p) and not yuanli_wall(p)

# 海口：西側海面（SEA）不可走，海堤可走；工坊棚北、東、南三面是實牆，西側整排開口可進出。
static func haikou_wall(p:Vector2i)->bool:
	var shop:Rect2i=Transit.Haikou.WORKSHOP
	if not shop.has_point(p):return false
	return p.y==shop.position.y or p.y==shop.end.y-1 or p.x==shop.end.x-1

# 馬公港邊：南側港灣不可走，只有交通船碼頭與觀景突堤例外；北側街屋是實心；回程船（BOAT）只畫不可走。
static func magong_land(p:Vector2i)->bool:
	var rules=Transit.Magong
	if not rules.BOUNDS.has_point(p) or rules.BOAT.has_point(p):return false
	for building:Rect2i in rules.BUILDINGS:
		if building.has_point(p):return false
	if rules.BAY.has_point(p):
		for pier:Rect2i in rules.PIERS:
			if pier.has_point(p):return true
		return false
	return true

# 鹿港老街：範圍內扣掉街屋與實心擺設（桌、攤、鑼、看板）才可走；接駁站牌格可走。整個區域受保護。
static func lukang_land(p:Vector2i)->bool:
	var rules=Transit.Lukang
	if not rules.BOUNDS.has_point(p):return false
	for building:Rect2i in rules.BUILDINGS:
		if building.has_point(p):return false
	return p not in rules.PROPS

static func haikou_land(p:Vector2i)->bool:
	return Transit.HAIKOU_BOUNDS.has_point(p) and not Transit.Haikou.SEA.has_point(p) and not haikou_wall(p)

# 東港：美術圖南緣（y>33）是港水，不能走；第 28 列步道與各站點中心都在 y<=33，永遠可站。
static func donggang_water(p:Vector2i)->bool:
	return Transit.DONGGANG_BOUNDS.has_point(p) and p.y>33

static func water(p: Vector2i, region: String = LANYANG) -> bool:
	if region==Cart.REGION:return not land(p,region)
	if region==JIBEI:return Jibei.water(p)
	if region==Dadaocheng.REGION:return Dadaocheng.water(p)
	if region==Dongshi.REGION:return Dongshi.water(p)
	if region==Xinshe.REGION:return false
	if region==Pingxi.REGION:return Pingxi.water(p)
	if region==Nanliao.REGION:return Nanliao.water(p)
	if region==Transit.XINPU_REGION:return false
	if region==Transit.YUANLI_REGION:return false
	if region==Transit.DONGGANG_REGION:return donggang_water(p)
	if region==Transit.HAIKOU_REGION:return false
	if region==Transit.MAGONG_REGION:return false
	if region==Transit.LUKANG_REGION:return false
	if region==Transit.CHISHANG_REGION:return Chishang.tile(p)=="water"
	if region==Transit.SANYI_REGION:return false
	# 五條港的舊港道只畫不釣：不算水域（不可走由 Fucheng.land 擋住）。
	if region==Transit.FUCHENG_REGION:return false
	if region==Meinong.REGION:return Meinong.water(p)
	if region==Madou.REGION:return Madou.water(p)
	if region==Qigu.REGION:return Qigu.water(p)
	if region==Xingang.REGION:return Xingang.water(p)
	if region==Pinglin.REGION:return Pinglin.water(p)
	if region in ANGLING_RESERVES:return not land(p,region)
	if region == TIANWEI:return false
	if region == BEIMEN:return SaltPan.water(p)
	if region in Transit.TEA_STOPS:return false
	if region in Transit.LOCAL:return false
	if region in Mines.IDS:return not land(p,region) or (region == "mine_3" and Mines.POOL.has_point(p))
	if region == JINGUASHI:return not land(p,region)
	return not land(p,region) or (p.x in [33,34] and p.y not in [28,29,30])

const TRANSIT_WALKWAYS := {
	# Leave the west-bank rice plots and the irrigation/forestry work sites free.
	LANYANG:{
		"strips":[Rect2i(12,20,11,1),Rect2i(22,21,1,8),Rect2i(23,28,10,1),Rect2i(32,29,1,1)],
		"destination":Vector2i(32,29),
	},
	JINGUASHI:{"strips":[Rect2i(12,20,11,1),Rect2i(22,21,6,1),Rect2i(27,20,1,1)],"destination":Vector2i(27,20)},
}

static func transit_walkway(p:Vector2i,region:String)->bool:
	if not TRANSIT_WALKWAYS.has(region):return false
	for strip:Rect2i in TRANSIT_WALKWAYS[region].strips:
		if strip.has_point(p):return true
	return false

static func protected(p: Vector2i, region: String = LANYANG) -> bool:
	if region==Cart.REGION:return true
	if region==JIBEI:return Jibei.protected(p)
	if region==Dadaocheng.REGION:return Dadaocheng.protected(p)
	if region==Dongshi.REGION:return Dongshi.protected(p)
	if region==Xinshe.REGION:return true
	if region==Pingxi.REGION:return Pingxi.protected(p)
	if region==Nanliao.REGION:return Nanliao.protected(p)
	if region==Transit.XINPU_REGION:return true
	if region==Transit.YUANLI_REGION:return true
	if region==Transit.DONGGANG_REGION:return true
	if region==Transit.HAIKOU_REGION:return true
	if region==Transit.MAGONG_REGION:return true
	if region==Transit.LUKANG_REGION:return true
	if region==Transit.CHISHANG_REGION:return true
	if region==Transit.SANYI_REGION:return true
	if region==Transit.FUCHENG_REGION:return true
	if region==Meinong.REGION:return Meinong.protected(p)
	if region==Madou.REGION:return Madou.protected(p)
	if region==Qigu.REGION:return Qigu.protected(p)
	if region==Xingang.REGION:return Xingang.protected(p)
	if region==Pinglin.REGION:return Pinglin.protected(p)
	if region==Springs.REGION:return not Springs.BENCH_CLEARING.has_point(p)
	if region==Bamboo.REGION:return not Bamboo.TEA_BEDS.has_point(p)
	if region in ANGLING_RESERVES:return true
	if region == TIANWEI:return FlowerNursery.protected(p)
	if region == BEIMEN:return SaltPan.protected(p)
	if region in Transit.TEA_STOPS:return true
	if region in Transit.LOCAL:return true
	if region in Mines.IDS:return p in [Mines.UP,Mines.DOWN,Mines.REST,Mines.SERVICE,Vector2i(12,20)] or p in Mines.NODES or (p==Mines.LIFT and Mines.depth_of(region)>Mines.SHALLOW_DEPTH)
	if region == JINGUASHI:
		const Mine = preload("res://scripts/jinguashi.gd")
		if preload("res://scripts/bobo_workshop.gd").ANNEX.has_point(p):return true
		return (p.y == 20 and p.x in [11,12]) or p in Mine.NODES or Mine.ENTRANCE_FOOTPRINT.has_point(p) or p == Mines.ENTRY
	return p.x in [33,34] or (p.y == 20 and p.x in [11,12])

static func resource(p: Vector2i, region: String = LANYANG) -> String:
	if region in [Cart.REGION,JIBEI,Dadaocheng.REGION,Dongshi.REGION,Xinshe.REGION,Pingxi.REGION,Nanliao.REGION,Transit.XINPU_REGION,Transit.YUANLI_REGION,Transit.DONGGANG_REGION,Transit.HAIKOU_REGION,Transit.MAGONG_REGION,Transit.LUKANG_REGION,Transit.CHISHANG_REGION,Transit.SANYI_REGION,Transit.FUCHENG_REGION,Meinong.REGION,Madou.REGION,Qigu.REGION,Xingang.REGION,Pinglin.REGION]:return ""
	if rice_paddy(p,region):return ""
	if region in ANGLING_RESERVES:return ""
	if region == TIANWEI or region == BEIMEN:return ""
	if region in Transit.TEA_STOPS:return ""
	if region in Mines.IDS:return ""
	if region == JINGUASHI and p.x <= 36 and p.y >= 17 and p.y <= 25:
		return ""
	if water(p,region) or protected(p,region) or (p.x < 27 and p.y >= 14 and p.y <= 33):
		return ""
	var pattern := absi(p.x * 7127 + p.y * 19391 + p.x * p.y * 193)
	if pattern % 17 == 0:return "tree"
	if pattern % 23 == 0:return "rock"
	if pattern % 31 == 0:return "grass"
	return ""

static func tea_blocked(p:Vector2i,region:String)->bool:
	if region not in Transit.TEA_STOPS:return false
	# The workshop door is always an open walkable tile (never a station, rect obstacle or water).
	if region==Pottery.REGION and p==Pottery.DOOR:return false
	if not land(p,region):return true
	if Rect2i(18,17,4,1).has_point(p):return true
	if region=="yingge" and Rect2i(23,17,4,1).has_point(p):return true
	return p==Vector2i(23,20) or (region=="maokong" and p==Vector2i(26,20))

# 田尾花圃的碰撞：花圃範圍外、棚屋、站點與公共花園都不能走入；其他區域一律 false。
static func flower_blocked(p:Vector2i,region:String)->bool:
	if region != TIANWEI:return false
	return not land(p,region) or FlowerNursery.blocked(p)

# 北門鹽田的碰撞：海、閘門水道、鹽田、站牌與道具都不能走入；其他區域一律 false。
static func salt_blocked(p:Vector2i,region:String)->bool:
	if region != BEIMEN:return false
	return not land(p,region) or SaltPan.blocked(p)

# 吉貝退潮海岸的碰撞：海面、港口站牌、公告板與模型台不能走入；其他區域一律 false。
static func jibei_blocked(p:Vector2i,region:String)->bool:
	if region != JIBEI:return false
	return Jibei.blocked(p)

# 臺東・池上縱谷的碰撞：範圍外與 Chishang.blocked 的實心格不能走入；其他區域一律 false。
# World.blocked 需另外呼叫（regions.gd 不在 World 的碰撞鏈上）。
static func chishang_blocked(p:Vector2i,region:String)->bool:
	if region != Transit.CHISHANG_REGION:return false
	return not Chishang.land(p) or Chishang.blocked(p)

# 苗栗・三義木雕街的碰撞：範圍外、店屋（含木紋工坊）、三個地標與草地上的擺設都不能走入；其他區域一律 false。
static func sanyi_blocked(p:Vector2i,region:String)->bool:
	if region != Transit.SANYI_REGION:return false
	return Sanyi.blocked(p)

# 臺南・五條港小街的碰撞：範圍外、紅磚店屋、舊港道、四個地標與草地上的擺設都不能走入；其他區域一律 false。
static func fucheng_blocked(p:Vector2i,region:String)->bool:
	if region != Transit.FUCHENG_REGION:return false
	return Fucheng.blocked(p)
