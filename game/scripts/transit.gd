extends RefCounted
const FlowerNursery=preload("res://scripts/flower_nursery.gd")
const SaltPan=preload("res://scripts/salt_pan.gd")
const Springs=preload("res://scripts/warm_springs.gd")
const Bamboo=preload("res://scripts/bamboo_grove.gd")
const StarGarden=preload("res://scripts/star_garden.gd")
const Jibei=preload("res://scripts/jibei_shore.gd")
const Dadaocheng=preload("res://scripts/dadaocheng_street.gd")
const Dongshi=preload("res://scripts/dongshi_harbor.gd")
const Madou=preload("res://scripts/madou_orchard.gd")
const Qigu=preload("res://scripts/qigu_wetland.gd")
const Meinong=preload("res://scripts/meinong_farm.gd")
const Nanliao=preload("res://scripts/nanliao_harbor.gd")
const Pingxi=preload("res://scripts/pingxi_street.gd")
const Xinshe=preload("res://scripts/xinshe_market.gd")
const Xingang=preload("res://scripts/xingang_pottery.gd")
const Pinglin=preload("res://scripts/pinglin_tea_street.gd")

# 新埔柿餅曬場（客庄）：只和南寮漁港以地方公車互通，雙向。
const Xinpu=preload("res://scripts/xinpu_persimmon_day.gd")
const XINPU_REGION := Xinpu.REGION
const XINPU_NAME := "新竹・新埔柿餅曬場"
const XINPU_SIZE := Xinpu.GRID_SIZE
const XINPU_BOUNDS := Xinpu.BOUNDS
const XINPU_STATION := Xinpu.STATION
const XINPU_ARRIVAL := Xinpu.ARRIVAL
const XINPU_LONLAT := Vector2(121.07,24.83)
const XINPU_MODE := "客庄地方公車"
const XINPU_SITES := Xinpu.SITE_CELLS
const XINPU_ORDER := ["guide","prep","racks","shelter","table"]
const XINPU_LABELS := {"guide":"客庄導覽牌","prep":"削皮準備台","racks":"曬柿架","shelter":"避雨棚","table":"分享桌"}
# 苗栗苑裡編席庄：只和南寮漁港以「海線公車」互通，雙向。海線南下的路程在遊戲裡縮短（縮時），不代表真實班次。
const Yuanli=preload("res://scripts/yuanli_weaving_day.gd")
const YUANLI_REGION := Yuanli.REGION
const YUANLI_NAME := "苗栗・苑裡編席庄"
const YUANLI_SIZE := Yuanli.GRID_SIZE
const YUANLI_BOUNDS := Yuanli.BOUNDS
const YUANLI_STATION := Yuanli.STATION
const YUANLI_ARRIVAL := Yuanli.ARRIVAL
const YUANLI_LONLAT := Vector2(120.65,24.44)
const YUANLI_MODE := "海線公車"
const YUANLI_ROUTE_NOTE := "海線南下，路程縮短"
const YUANLI_SITES := Yuanli.SITE_CELLS
const YUANLI_ORDER := Yuanli.SITE_ORDER
const YUANLI_LABELS := Yuanli.SITE_LABELS
# 苗栗三義木雕街：只和南寮漁港以「山線公車」互通，雙向。去程沿用苑裡外出的同一個開放條件（南寮＋tea_open），
# 不看三義木紋工坊日是否進行中；回程一律只回南寮。山線南下的路程在遊戲裡縮短（縮時），不代表真實班次。
const Sanyi=preload("res://scripts/sanyi_workshop.gd")
const SANYI_REGION := Sanyi.REGION
const SANYI_NAME := Sanyi.REGION_NAME
const SANYI_SIZE := Sanyi.GRID_SIZE
const SANYI_BOUNDS := Sanyi.BOUNDS
const SANYI_STATION := Sanyi.STATION
const SANYI_ARRIVAL := Sanyi.ARRIVAL
const SANYI_LONLAT := Sanyi.LONLAT
const SANYI_MODE := "山線公車"
const SANYI_ROUTE_NOTE := "山線南下，路程縮短"
const SANYI_STATION_ID := Sanyi.STATION_ID
const SANYI_SITES := Sanyi.SITES
const SANYI_ORDER := Sanyi.SITE_ORDER
const SANYI_LABELS := Sanyi.SITE_LABELS
# 臺南五條港小街：只和麻豆柚園以「府城公車」互通，雙向。去程沿用麻豆本身的外出條件（鹽田來信 salt_open，逐人），
# 不看府城七夕祝福小街是否進行中；回程一律只回麻豆。南下府城的路程在遊戲裡縮短（縮時），不代表真實班次。
const Fucheng=preload("res://scripts/fucheng_blessing_street.gd")
const FUCHENG_REGION := Fucheng.REGION
const FUCHENG_NAME := Fucheng.REGION_NAME
const FUCHENG_SIZE := Fucheng.GRID_SIZE
const FUCHENG_BOUNDS := Fucheng.BOUNDS
const FUCHENG_STATION := Fucheng.STATION
const FUCHENG_ARRIVAL := Fucheng.ARRIVAL
const FUCHENG_LONLAT := Fucheng.LONLAT
const FUCHENG_MODE := "府城公車"
const FUCHENG_STATION_ID := Fucheng.STATION_ID
const FUCHENG_SITES := Fucheng.SITES
const FUCHENG_ORDER := Fucheng.SITE_ORDER
const FUCHENG_LABELS := Fucheng.SITE_LABELS
# 東港造船碼頭：只和美濃農庄以「屏東平原接駁」互通，雙向。美濃出發需鹽田來信（salt_open）；回程一律可走。
const Donggang=preload("res://scripts/donggang_shipwright.gd")
const DONGGANG_REGION := Donggang.REGION
const DONGGANG_NAME := "屏東・東港造船碼頭"
const DONGGANG_SIZE := Donggang.GRID_SIZE
const DONGGANG_BOUNDS := Donggang.BOUNDS
const DONGGANG_STATION := Donggang.STATION
const DONGGANG_ARRIVAL := Donggang.ARRIVAL
const DONGGANG_LONLAT := Vector2(120.45,22.47)
const DONGGANG_MODE := "屏東平原接駁"
const DONGGANG_SITES := Donggang.SITE_CELLS
const DONGGANG_ORDER := ["guide","paint","flags","pier"]
const DONGGANG_LABELS := {"guide":"造船導覽牌","paint":"上漆工作台","flags":"旗幟架","pier":"試航碼頭"}
# 屏東車城海口：只和東港造船碼頭以「海線公車」互通，雙向。東港出發需鹽田來信（salt_open，同美濃→東港）；回程一律可走。與東港節慶年無關。
const Haikou=preload("res://scripts/haikou_wind_night.gd")
const HAIKOU_REGION := Haikou.REGION
const HAIKOU_NAME := "屏東・車城海口"
const HAIKOU_SIZE := Haikou.GRID_SIZE
const HAIKOU_BOUNDS := Haikou.BOUNDS
const HAIKOU_STATION := Haikou.STATION
const HAIKOU_ARRIVAL := Haikou.ARRIVAL
const HAIKOU_LONLAT := Vector2(120.70,22.07)
const HAIKOU_MODE := "海線公車"
const HAIKOU_ROUTE_NOTE := "海線南下，路程縮短"
const HAIKOU_SITES := Haikou.SITE_CELLS
const HAIKOU_ORDER := ["guide","north","mid","south"]
const HAIKOU_LABELS := Haikou.SITE_LABELS
# 澎湖・馬公港邊：只和望安渡口以「澎湖島間交通船」互通（縮時、虛構，不提供航線、班次或業者）。去程只受野餐後（unlocked）限制，不看 boat_ready／日曆／時間；回程一律可走。
const Magong=preload("res://scripts/magong_fireworks.gd")
const MAGONG_REGION := Magong.REGION
const MAGONG_NAME := Magong.REGION_NAME
const MAGONG_SIZE := Magong.GRID_SIZE
const MAGONG_BOUNDS := Magong.BOUNDS
const MAGONG_STATION := Magong.STATION
const MAGONG_ARRIVAL := Magong.ARRIVAL
const MAGONG_LONLAT := Vector2(119.57,23.57)
const MAGONG_MODE := "澎湖島間交通船"
const MAGONG_ROUTE_NOTE := "望安北上馬公，航程縮短"
# 彰化・鹿港老街：只和田尾花圃以「花鄉接駁」互通（去程受 flower_open 限制，不看日曆／時間；回程一律可走）。虛構縮編，不提供班次。
const Lukang=preload("res://scripts/lukang_egg_day.gd")
const LUKANG_REGION := Lukang.REGION
const LUKANG_NAME := Lukang.REGION_NAME
const LUKANG_SIZE := Lukang.GRID_SIZE
const LUKANG_BOUNDS := Lukang.BOUNDS
const LUKANG_STATION := Lukang.STATION
const LUKANG_ARRIVAL := Lukang.ARRIVAL
const LUKANG_LONLAT := Vector2(120.43,24.06)
const LUKANG_MODE := "花鄉接駁"
const LUKANG_ROUTE_NOTE := "田尾花圃西行到鹿港老街，車程縮短（虛構接駁）"
const Chishang=preload("res://scripts/chishang_valley.gd")
const CHISHANG_REGION := Chishang.REGION
const CHISHANG_NAME := Chishang.REGION_NAME
const CHISHANG_SIZE := Chishang.GRID_SIZE
const CHISHANG_BOUNDS := Chishang.BOUNDS
const CHISHANG_STATION := Chishang.STATION
const CHISHANG_ARRIVAL := Chishang.ARRIVAL
const CHISHANG_LONLAT := Vector2(121.22,23.12)
const CHISHANG_MODE := "縱谷接駁"
# 只從頭城既有的鐵路月台（POINTS.toucheng.rail）出發；沿東部鐵路南下，不經臺北。
const CHISHANG_ORIGIN := "toucheng"
const CHISHANG_ORIGIN_POINT := "rail"
const CHISHANG_STATION_ID := "shuttle"
const CHISHANG_STATION_LABEL := "縱谷接駁站牌"
const ROUTE := ["home", "toucheng", "ruifang", "jiufen", "jinguashi", "maokong", "yingge", "tianwei", "beimen", Springs.REGION,Bamboo.REGION,StarGarden.REGION,Jibei.REGION,Dadaocheng.REGION,Dongshi.REGION,Xinshe.REGION,Pingxi.REGION,Nanliao.REGION,XINPU_REGION,YUANLI_REGION,Meinong.REGION,Madou.REGION,Qigu.REGION,Xingang.REGION,Pinglin.REGION,DONGGANG_REGION,HAIKOU_REGION,MAGONG_REGION,LUKANG_REGION,CHISHANG_REGION,SANYI_REGION,FUCHENG_REGION]
# 坪林茶街只和貓空互通（貓空出發需 tea_open；回程一律可走）。
const PINGLIN_MODE := "山城公車"
# 新港陶坊只和東石漁港互通（東石出發需已有鹽田來信；回程一律可走）。
const XINGANG_MODE := "嘉義平原公車"
# 吉貝只和風鈴渡口互通：望安↔吉貝是澎湖島間的虛構縮時轉乘，不提供航線、班次、業者或真實碼頭名。
# 不屬於合作小船（boat_ready 只當開放條件），也不經頭城等其他站。
const JIBEI_STOP := Jibei.REGION
const JIBEI_MODE := "澎湖島間轉乘"
const TEA_STOPS := ["maokong", "yingge"]
const CONNECTIONS := {
	"home":["toucheng",Jibei.REGION,MAGONG_REGION], Jibei.REGION:["home"], MAGONG_REGION:["home"], "toucheng":["home","ruifang",Springs.REGION,CHISHANG_REGION], CHISHANG_REGION:["toucheng"],
	Springs.REGION:["toucheng"],
	"ruifang":["toucheng","jiufen","maokong",Dadaocheng.REGION,Pingxi.REGION], "jiufen":["ruifang","jinguashi"],
	Dadaocheng.REGION:["ruifang"],
	"jinguashi":["jiufen"], "maokong":["ruifang","yingge",Bamboo.REGION,Pinglin.REGION],
		Pinglin.REGION:["maokong"], "yingge":["maokong","tianwei",Nanliao.REGION],
	Bamboo.REGION:["maokong"],
	"tianwei":["yingge","beimen",StarGarden.REGION,Xinshe.REGION,LUKANG_REGION], LUKANG_REGION:["tianwei"], "beimen":["tianwei",Dongshi.REGION,Meinong.REGION,Madou.REGION,Qigu.REGION],
	Xinshe.REGION:["tianwei"],
	Pingxi.REGION:["ruifang"],
	Nanliao.REGION:["yingge",XINPU_REGION,YUANLI_REGION,SANYI_REGION],
	XINPU_REGION:[Nanliao.REGION],
	YUANLI_REGION:[Nanliao.REGION],
	SANYI_REGION:[Nanliao.REGION],
	Meinong.REGION:["beimen",DONGGANG_REGION],
	DONGGANG_REGION:[Meinong.REGION,HAIKOU_REGION],
		HAIKOU_REGION:[DONGGANG_REGION],
	Madou.REGION:["beimen",FUCHENG_REGION],
	FUCHENG_REGION:[Madou.REGION],
	Qigu.REGION:["beimen"],
	StarGarden.REGION:["tianwei"],
	# 東石漁港只接北門的沿海公車：到得了漁港，必定已經在北門（北門本身要先收鹽田來信）。
	Dongshi.REGION:["beimen",Xingang.REGION],
	Xingang.REGION:[Dongshi.REGION],
}
# tianwei 不是茶陶站也不是 LOCAL 廣場；地形與碰撞由 FlowerNursery 決定。
const FLOWER_STOP := "tianwei"
# 鶯歌↔田尾是縱貫線鐵路走廊加地方接駁的合併旅程；田尾沒有火車站，也不是直達。
const FLOWER_MODE := "經縱貫線鐵路南下・轉地方接駁（合併轉乘）"
# beimen 是虛構的鹽風合作鹽田；地形與碰撞由 SaltPan 決定。
const SALT_STOP := "beimen"
# 田尾↔北門是花圃接駁、縱貫線鐵路南下、再轉沿海公車的合併旅程；不提供班次、票價或真實站名。
const SALT_MODE := "花圃接駁・縱貫線鐵路南下・轉沿海公車（合併轉乘）"
const LOCAL := ["toucheng", "ruifang", "jiufen"]
const HOME_FERRY_MODE := "交通船・轉乘"
const PLAZA := Rect2i(9,12,31,18)
# arrival 一律落在站牌（POINTS 的 cell）旁邊一格，不與站牌同格；距離 1 格，仍在 3.2 的搭車互動範圍內。
const STATIONS := {
	"home":{"name":"風鈴渡口","cell":Vector2i(47,30),"arrival":Vector2(46.5,30.5),"size":Vector2i(80,60)},
	"toucheng":{"name":"頭城車站","cell":Vector2i(25,19),"arrival":Vector2(13.5,25.5),"size":Vector2i(80,60)},
	"ruifang":{"name":"瑞芳轉乘廣場","cell":Vector2i(31,25),"arrival":Vector2(15.5,19.5),"size":Vector2i(80,60)},
	"jiufen":{"name":"九份山城","cell":Vector2i(29,20),"arrival":Vector2(13.5,25.5),"size":Vector2i(80,60)},
	"jinguashi":{"name":"金瓜石山城","cell":Vector2i(11,20),"arrival":Vector2(12.5,20.5),"size":Vector2i(80,60)},
	"maokong":{"name":"貓空合作茶園","cell":Vector2i(12,25),"arrival":Vector2(13.5,25.5),"size":Vector2i(80,60)},
	"yingge":{"name":"鶯歌合作陶坊","cell":Vector2i(12,25),"arrival":Vector2(13.5,25.5),"size":Vector2i(80,60)},
	"tianwei":{"name":"田尾合作花圃","cell":Vector2i(12,25),"arrival":Vector2(13.5,25.5),"size":Vector2i(80,60)},
	"beimen":{"name":"北門・鹽風合作鹽田","cell":Vector2i(48,25),"arrival":Vector2(47.5,25.5),"size":Vector2i(80,60)},
	Springs.REGION:{"name":"礁溪・暖泉高地","cell":Vector2i(13,25),"arrival":Vector2(14.5,25.5),"size":Vector2i(80,60)},
	Bamboo.REGION:{"name":"貓空・霧竹溪谷","cell":Vector2i(13,25),"arrival":Vector2(14.5,25.5),"size":Vector2i(80,60)},
	StarGarden.REGION:{"name":"星芽庭園","cell":Vector2i(13,25),"arrival":Vector2(14.5,25.5),"size":Vector2i(80,60)},
	Jibei.REGION:{"name":Jibei.NAME,"cell":Jibei.HARBOR,"arrival":Jibei.ARRIVAL,"size":Vector2i(80,60)},
	Dadaocheng.REGION:{"name":Dadaocheng.NAME,"cell":Dadaocheng.STATION,"arrival":Dadaocheng.ARRIVAL,"size":Vector2i(80,60)},
	Dongshi.REGION:{"name":Dongshi.NAME,"cell":Dongshi.STATION,"arrival":Dongshi.ARRIVAL,"size":Vector2i(80,60)},
	Xinshe.REGION:{"name":Xinshe.NAME,"cell":Xinshe.STATION,"arrival":Xinshe.ARRIVAL,"size":Vector2i(80,60)},
	Pingxi.REGION:{"name":Pingxi.NAME,"cell":Pingxi.STATION,"arrival":Pingxi.ARRIVAL,"size":Pingxi.SIZE},
	Madou.REGION:{"name":Madou.NAME,"cell":Madou.STATION,"arrival":Madou.ARRIVAL,"size":Madou.SIZE},
	Qigu.REGION:{"name":Qigu.NAME,"cell":Qigu.STATION,"arrival":Qigu.ARRIVAL,"size":Qigu.SIZE},
	Xingang.REGION:{"name":Xingang.NAME,"cell":Xingang.STATION,"arrival":Xingang.ARRIVAL,"size":Xingang.SIZE},
	Pinglin.REGION:{"name":Pinglin.NAME,"cell":Pinglin.STATION,"arrival":Pinglin.ARRIVAL,"size":Pinglin.SIZE},
	Meinong.REGION:{"name":Meinong.NAME,"cell":Meinong.STATION,"arrival":Meinong.ARRIVAL,"size":Meinong.SIZE},
	Nanliao.REGION:{"name":Nanliao.NAME,"cell":Nanliao.STATION,"arrival":Nanliao.ARRIVAL,"size":Nanliao.SIZE},
	XINPU_REGION:{"name":XINPU_NAME,"cell":XINPU_STATION,"arrival":XINPU_ARRIVAL,"size":XINPU_SIZE},
	YUANLI_REGION:{"name":YUANLI_NAME,"cell":YUANLI_STATION,"arrival":YUANLI_ARRIVAL,"size":YUANLI_SIZE},
	DONGGANG_REGION:{"name":DONGGANG_NAME,"cell":DONGGANG_STATION,"arrival":DONGGANG_ARRIVAL,"size":DONGGANG_SIZE},
	HAIKOU_REGION:{"name":HAIKOU_NAME,"cell":HAIKOU_STATION,"arrival":HAIKOU_ARRIVAL,"size":HAIKOU_SIZE},
	MAGONG_REGION:{"name":MAGONG_NAME,"cell":MAGONG_STATION,"arrival":MAGONG_ARRIVAL,"size":MAGONG_SIZE},
	LUKANG_REGION:{"name":LUKANG_NAME,"cell":LUKANG_STATION,"arrival":LUKANG_ARRIVAL,"size":LUKANG_SIZE},
	CHISHANG_REGION:{"name":CHISHANG_NAME,"cell":CHISHANG_STATION,"arrival":CHISHANG_ARRIVAL,"size":CHISHANG_SIZE},
	SANYI_REGION:{"name":SANYI_NAME,"cell":SANYI_STATION,"arrival":SANYI_ARRIVAL,"size":SANYI_SIZE},
	FUCHENG_REGION:{"name":FUCHENG_NAME,"cell":FUCHENG_STATION,"arrival":FUCHENG_ARRIVAL,"size":FUCHENG_SIZE},
}
const BUILDINGS := {
	"toucheng":[Rect2i(20,15,10,3)],
	"ruifang":[Rect2i(10,15,9,3),Rect2i(27,15,10,3)],
	"jiufen":[Rect2i(12,14,9,4),Rect2i(27,14,10,4)],
}

const VEHICLES := {
	"toucheng":Rect2i(15,17,4,2),
	"ruifang":Rect2i(29,22,5,2),
}

static func blocked(p:Vector2i,region:String)->bool:
	if VEHICLES.has(region) and VEHICLES[region].has_point(p):return true
	for footprint in BUILDINGS.get(region,[]):
		if footprint.has_point(p):return true
	return false

static func fresh()->Dictionary:
	return {"visited":{"home":true},"legacy_pass":false}

static func valid(book:Variant)->bool:
	if not book is Dictionary or book.size()!=2 or not book.get("legacy_pass") is bool or not book.get("visited") is Dictionary:return false
	if book.visited.get("home") != true:return false
	for station in book.visited:
		if station not in ROUTE or book.visited[station] != true:return false
	return true

const POINTS := {
	# 出生島在澎湖・望安：渡口與頭城之間是交通船加陸上轉乘的合併旅程（不提供航線、班次或業者）。
	"home":{"ferry":{"cell":Vector2i(47,30),"label":"渡口轉乘","mode":HOME_FERRY_MODE,"links":["toucheng"]}},
	"toucheng":{"street":{"cell":Vector2i(12,25),"label":"車站街口","mode":HOME_FERRY_MODE,"links":["home"]},"rail":{"cell":Vector2i(25,19),"label":"頭城月台","mode":"火車","links":["ruifang",Springs.REGION,CHISHANG_REGION]}},
	Springs.REGION:{"rail":{"cell":Vector2i(13,25),"label":"暖泉轉乘點","mode":"地方接駁","links":["toucheng"]}},
	"ruifang":{"rail":{"cell":Vector2i(14,19),"label":"瑞芳鐵路門","mode":"火車","links":["toucheng","maokong",Dadaocheng.REGION,Pingxi.REGION]},"bus":{"cell":Vector2i(31,25),"label":"瑞芳公車站","mode":"公車","links":["jiufen"]}},
	"jiufen":{"bus":{"cell":Vector2i(12,25),"label":"九份公車站","mode":"公車","links":["ruifang"]},"shuttle":{"cell":Vector2i(29,20),"label":"金瓜石接駁站","mode":"接駁","links":["jinguashi"]}},
	"jinguashi":{"shuttle":{"cell":Vector2i(11,20),"label":"山城接駁站","mode":"接駁","links":["jiufen"]}},
	"maokong":{"transfer":{"cell":Vector2i(12,25),"label":"貓空轉乘站","mode":"市區轉乘","links":["ruifang","yingge",Bamboo.REGION]}},
	Bamboo.REGION:{"trail":{"cell":Vector2i(13,25),"label":"溪谷步道口","mode":"步行","links":["maokong"]}},
	"yingge":{"transfer":{"cell":Vector2i(12,25),"label":"鶯歌工坊街口","mode":"鐵路與市區轉乘","links":["maokong","tianwei",Nanliao.REGION]}},
	# 花圃接駁點屬於虛構的合作花圃，不是真實站名。
	"tianwei":{"transfer":{"cell":Vector2i(12,25),"label":"花圃接駁點","mode":"地方接駁","links":["yingge","beimen",StarGarden.REGION,Xinshe.REGION,LUKANG_REGION]}},
	Nanliao.REGION:{"bus":{"cell":Nanliao.STATION,"label":"南寮漁港站牌","mode":"新竹市區接駁","links":["yingge",XINPU_REGION,YUANLI_REGION,SANYI_REGION]}},
	# 新埔站牌是遊戲內的虛構轉乘點，不是真實站名或班次；只回南寮。
	XINPU_REGION:{"bus":{"cell":XINPU_STATION,"label":"新埔曬場站牌","mode":XINPU_MODE,"links":[Nanliao.REGION]}},
	# 苑裡站牌是遊戲內的虛構轉乘點，不是真實站名或班次；只回南寮。
	YUANLI_REGION:{"bus":{"cell":YUANLI_STATION,"label":"苑裡編席庄站牌","mode":YUANLI_MODE,"links":[Nanliao.REGION]}},
	# 三義木雕街站牌是遊戲內的虛構轉乘點，不是真實站名或班次；只回南寮。
	SANYI_REGION:{SANYI_STATION_ID:{"cell":SANYI_STATION,"label":Sanyi.STATION_NAME,"mode":SANYI_MODE,"links":[Nanliao.REGION]}},
	Pingxi.REGION:{"rail":{"cell":Pingxi.STATION,"label":"十分站・平溪支線","mode":"平溪支線","links":["ruifang"]}},
	Xinshe.REGION:{"bus":{"cell":Xinshe.STATION,"label":"山城公車站牌","mode":"山城接駁","links":["tianwei"]}},
	StarGarden.REGION:{"trail":{"cell":Vector2i(13,25),"label":"庭園步道口","mode":"步行","links":["tianwei"]}},
	# 鹽田站牌屬於虛構的合作鹽田，不是真實公車站名或路線。
	"beimen":{"bus":{"cell":Vector2i(48,25),"label":"鹽田站牌","mode":"沿海公車","links":["tianwei",Dongshi.REGION,Meinong.REGION,Madou.REGION,Qigu.REGION]}},
	Madou.REGION:{"bus":{"cell":Madou.STATION,"label":"麻豆柚園站牌","mode":"文旦產地接駁","links":["beimen",FUCHENG_REGION]}},
	# 五條港站牌是遊戲內的虛構轉乘點，不是真實站名或班次；只回麻豆。
	FUCHENG_REGION:{FUCHENG_STATION_ID:{"cell":FUCHENG_STATION,"label":Fucheng.STATION_NAME,"mode":FUCHENG_MODE,"links":[Madou.REGION]}},
	Qigu.REGION:{"bus":{"cell":Qigu.STATION,"label":"七股濕地站牌","mode":"沿海公車","links":["beimen"]}},
	Meinong.REGION:{"bus":{"cell":Meinong.STATION,"label":"美濃庄口站牌","mode":"旗美農庄接駁","links":["beimen",DONGGANG_REGION]}},
	# 東港站牌是遊戲內的虛構轉乘點，不是真實站名或班次；只回美濃。
	DONGGANG_REGION:{"bus":{"cell":DONGGANG_STATION,"label":"造船碼頭站牌","mode":DONGGANG_MODE,"links":[Meinong.REGION,HAIKOU_REGION]}},
	# 海口站牌是遊戲內的虛構轉乘點，不是真實站名或班次；只回東港。
	HAIKOU_REGION:{"bus":{"cell":HAIKOU_STATION,"label":"海口漁港站牌","mode":HAIKOU_MODE,"links":[DONGGANG_REGION]}},
	# 馬公渡船站是遊戲內的虛構轉乘點，不是真實碼頭或航線名；只回望安渡口。
	MAGONG_REGION:{"ferry":{"cell":MAGONG_STATION,"label":"馬公港邊渡船站","mode":MAGONG_MODE,"links":["home"]}},
	# 鹿港接駁站牌是遊戲內的虛構轉乘點，不是真實站名或班次；只回田尾花圃。
	LUKANG_REGION:{"shuttle":{"cell":LUKANG_STATION,"label":"花鄉接駁站牌","mode":LUKANG_MODE,"links":["tianwei"]}},
	# 池上縱谷接駁站牌是遊戲內的虛構轉乘點，不是真實站名或班次；只回頭城月台。
	CHISHANG_REGION:{CHISHANG_STATION_ID:{"cell":CHISHANG_STATION,"label":CHISHANG_STATION_LABEL,"mode":CHISHANG_MODE,"links":[CHISHANG_ORIGIN]}},
	# 吉貝港口站牌是遊戲內的虛構轉乘點，不是真實碼頭或航線名。
	Jibei.REGION:{"harbor":{"cell":Jibei.HARBOR,"label":"吉貝港口","mode":JIBEI_MODE,"links":["home"]}},
	Dadaocheng.REGION:{"transfer":{"cell":Dadaocheng.STATION,"label":"大稻埕轉乘","mode":"鐵路與市區轉乘","links":["ruifang"]}},
	# 漁港站牌是遊戲內的虛構轉乘點，不是真實站名或路線；只回北門。
	Dongshi.REGION:{"bus":{"cell":Dongshi.STATION,"label":"漁港站牌","mode":"沿海公車","links":["beimen",Xingang.REGION]}},
	Xingang.REGION:{"bus":{"cell":Xingang.STATION,"label":"陶坊站牌","mode":XINGANG_MODE,"links":[Dongshi.REGION]}},
	# 茶街站牌是遊戲內的虛構轉乘點，不是真實站名或路線；只回貓空。
	Pinglin.REGION:{"bus":{"cell":Pinglin.STATION,"label":"茶街站牌","mode":PINGLIN_MODE,"links":["maokong"]}},
}

static func points(region:String)->Dictionary:
	return POINTS.get(region,{})

static func point_at(region:String,cell:Vector2i)->String:
	for id in points(region):
		if points(region)[id].cell==cell:return id
	return ""

static func route_options(state:Dictionary,token:String,station_id:String)->Array[Dictionary]:
	var person:Dictionary=state.get("players",{}).get(token,{})
	return options(str(person.get("region","home")),person.get("travel_book",{}),state.get("picnic",false),station_id,tea_unlocked(state),FlowerNursery.route_open(state,token),SaltPan.route_open(state,token),star_garden_open(state),boat_open(state))

static func boat_open(state:Dictionary)->bool:
	return int(state.get("dock_stage",0))>=2

static func star_garden_open(state:Dictionary)->bool:
	return state.get("flower_nursery",{}).get("garden",{}).get("complete",false)==true

static func tea_unlocked(state:Dictionary)->bool:
	return preload("res://scripts/chapter_one.gd").phase(state)=="complete"

static func options(region:String,book:Dictionary,unlocked:bool,station_id:String,tea_open:bool=false,flower_open:bool=false,salt_open:bool=false,star_open:bool=false,boat_ready:bool=false)->Array[Dictionary]:
	var result:Array[Dictionary]=[]
	if not points(region).has(station_id):return result
	# 池上回程：在池上只回頭城月台，免費、不看野餐或任何進度鎖。
	if region==CHISHANG_REGION:
		result.append(chishang_option(CHISHANG_ORIGIN,region))
		return result
	if not unlocked:return result
	var point:Dictionary=points(region)[station_id]
	var known:Dictionary=book.get("visited",{})
	for station in ROUTE:
		if station==region:continue
		# 池上：只在頭城既有鐵路月台（與頭城一般鐵路行程同樣只需野餐）往池上。其他站與其他站點一律不列。
		if station==CHISHANG_REGION:
			if region==CHISHANG_ORIGIN and station_id==CHISHANG_ORIGIN_POINT:result.append(chishang_option(station,region))
			continue
		# 馬公：只在望安渡口（野餐後）往馬公，不看 boat_ready／日曆／時間；在馬公只回渡口。其他站一律不列也不被列。
		if station==MAGONG_REGION or region==MAGONG_REGION:
			var to_harbor_m:bool=station==MAGONG_REGION and region=="home"
			var back_home_m:bool=region==MAGONG_REGION and station=="home"
			if to_harbor_m or back_home_m:
				result.append({"region":station,"label":STATIONS[station].name,"direct":true,"mode":MAGONG_MODE,"arrival":STATIONS[station].arrival,"via":[]})
			continue
		# 鹿港：只在田尾花圃（flower_open）往鹿港；在鹿港只回田尾（一律可走，與日曆無關）。其他站一律不列也不被列。
		if station==LUKANG_REGION or region==LUKANG_REGION:
			var to_old_street:bool=station==LUKANG_REGION and region==FLOWER_STOP and flower_open
			var back_to_flowers:bool=region==LUKANG_REGION and station==FLOWER_STOP
			if to_old_street or back_to_flowers:
				result.append({"region":station,"label":STATIONS[station].name,"direct":true,"mode":LUKANG_MODE,"arrival":STATIONS[station].arrival,"via":[]})
			continue
		# 吉貝：只在渡口（野餐後、碼頭／小船階段 >=2）往吉貝；在吉貝只回渡口。其他站一律不列也不被列。
		if station==JIBEI_STOP or region==JIBEI_STOP:
			var outbound:bool=station==JIBEI_STOP and region=="home" and boat_ready
			var inbound:bool=region==JIBEI_STOP and station=="home"
			if outbound or inbound:
				result.append({"region":station,"label":STATIONS[station].name,"direct":true,"mode":JIBEI_MODE,"arrival":STATIONS[station].arrival,"via":[]})
			continue
		# 新港陶坊：只在東石漁港（已有鹽田來信）往新港；在新港只回東石。其他站一律不列也不被列。
		if station==Xingang.REGION or region==Xingang.REGION:
			var to_pottery:bool=station==Xingang.REGION and region==Dongshi.REGION and salt_open
			var back_to_harbor:bool=region==Xingang.REGION and station==Dongshi.REGION
			if to_pottery or back_to_harbor:
				result.append({"region":station,"label":STATIONS[station].name,"direct":true,"mode":XINGANG_MODE,"arrival":STATIONS[station].arrival,"via":[]})
			continue
		# 海口：只在東港（salt_open）往海口；在海口只回東港。其他站一律不列也不被列。
		if station==HAIKOU_REGION or region==HAIKOU_REGION:
			var to_coast:bool=station==HAIKOU_REGION and region==DONGGANG_REGION and salt_open
			var back_to_dock:bool=region==HAIKOU_REGION and station==DONGGANG_REGION
			if to_coast or back_to_dock:
				result.append({"region":station,"label":STATIONS[station].name,"direct":true,"mode":HAIKOU_MODE,"arrival":STATIONS[station].arrival,"via":[]})
			continue
		# 新埔曬場：只在南寮漁港往新埔；在新埔只回南寮（南寮本身需 tea_open，故往程同樣受限）。其他站一律不列也不被列。
		if station==DONGGANG_REGION or region==DONGGANG_REGION:
			var to_dock:bool=station==DONGGANG_REGION and region==Meinong.REGION and salt_open
			var back_to_farm:bool=region==DONGGANG_REGION and station==Meinong.REGION
			if to_dock or back_to_farm:
				result.append({"region":station,"label":STATIONS[station].name,"direct":true,"mode":DONGGANG_MODE,"arrival":STATIONS[station].arrival,"via":[]})
			continue
		# 三義木雕街：只在南寮漁港（tea_open，與苑裡同一開放條件，不看節慶）往三義；在三義只回南寮。其他站一律不列也不被列。
		if station==SANYI_REGION or region==SANYI_REGION:
			var to_carving:bool=station==SANYI_REGION and region==Nanliao.REGION and tea_open
			var back_to_harbor_s:bool=region==SANYI_REGION and station==Nanliao.REGION
			if to_carving or back_to_harbor_s:
				result.append({"region":station,"label":STATIONS[station].name,"direct":true,"mode":SANYI_MODE,"arrival":STATIONS[station].arrival,"via":[]})
			continue
		# 五條港小街：只在麻豆柚園（salt_open，與麻豆本身同一開放條件，不看節慶）往府城；在府城只回麻豆。其他站一律不列也不被列。
		if station==FUCHENG_REGION or region==FUCHENG_REGION:
			var to_alley:bool=station==FUCHENG_REGION and region==Madou.REGION and salt_open
			var back_to_orchard:bool=region==FUCHENG_REGION and station==Madou.REGION
			if to_alley or back_to_orchard:
				result.append({"region":station,"label":STATIONS[station].name,"direct":true,"mode":FUCHENG_MODE,"arrival":STATIONS[station].arrival,"via":[]})
			continue
		# 苑裡編席庄：只在南寮漁港（tea_open）往苑裡；在苑裡只回南寮。其他站一律不列也不被列。
		if station==YUANLI_REGION or region==YUANLI_REGION:
			var to_weaving:bool=station==YUANLI_REGION and region==Nanliao.REGION and tea_open
			var back_to_harbor_y:bool=region==YUANLI_REGION and station==Nanliao.REGION
			if to_weaving or back_to_harbor_y:
				result.append({"region":station,"label":STATIONS[station].name,"direct":true,"mode":YUANLI_MODE,"arrival":STATIONS[station].arrival,"via":[]})
			continue
		if station==XINPU_REGION or region==XINPU_REGION:
			var to_yard:bool=station==XINPU_REGION and region==Nanliao.REGION and tea_open
			var back_to_harbor:bool=region==XINPU_REGION and station==Nanliao.REGION
			if to_yard or back_to_harbor:
				result.append({"region":station,"label":STATIONS[station].name,"direct":true,"mode":XINPU_MODE,"arrival":STATIONS[station].arrival,"via":[]})
			continue
		# 坪林茶街：只在貓空（tea_open）往坪林；在坪林只回貓空。其他站一律不列也不被列。
		if station==Pinglin.REGION or region==Pinglin.REGION:
			var to_street:bool=station==Pinglin.REGION and region=="maokong" and tea_open
			var back_to_tea:bool=region==Pinglin.REGION and station=="maokong"
			if to_street or back_to_tea:
				result.append({"region":station,"label":STATIONS[station].name,"direct":true,"mode":PINGLIN_MODE,"arrival":STATIONS[station].arrival,"via":[]})
			continue
		if station==Bamboo.REGION and not tea_open:continue
		if station==StarGarden.REGION and (not star_open or not flower_open):continue
		if (station in TEA_STOPS or station==Nanliao.REGION) and not tea_open:continue
		if station==FLOWER_STOP and not flower_open:continue
		if station==Xinshe.REGION and not flower_open:continue
		if station in [SALT_STOP,Dongshi.REGION,Meinong.REGION,Madou.REGION,Qigu.REGION] and not salt_open:continue
		var boat:bool=boat_ready and ((region=="home" and station in [Bamboo.REGION,Springs.REGION]) or (station=="home" and region in [Bamboo.REGION,Springs.REGION]))
		if boat:
			result.append({"region":station,"label":STATIONS[station].name,"direct":true,"mode":"合作小船","arrival":STATIONS[station].arrival,"via":[]})
			continue
		var direct:bool=station in point.links
		var legacy:bool=book.get("legacy_pass",false) and station=="jinguashi"
		if direct or station=="home" or known.has(station) or legacy:
			var mode:String=point.mode if direct else ("既有通行" if legacy and not known.has(station) else "合併轉乘")
			# 田尾覆寫必須排在「經臺北」之前：往南的路線不經臺北。
			# 北門覆寫排在田尾與「經臺北」之前：田尾往北門一路南下。
			if direct and [region,station].has(SALT_STOP) and [region,station].has(FLOWER_STOP):mode=SALT_MODE
			elif direct and [region,station].has(FLOWER_STOP) and [region,station].has("yingge"):mode=FLOWER_MODE
			elif direct and Bamboo.REGION in [region,station]:mode="茶園步道"
			elif direct and StarGarden.REGION in [region,station]:mode="庭園步道"
			elif direct and Xinshe.REGION in [region,station]:mode="山城接駁"
			elif direct and Pingxi.REGION in [region,station]:mode="平溪支線"
			elif direct and Madou.REGION in [region,station]:mode="臺南・文旦產地接駁"
			elif direct and Meinong.REGION in [region,station]:mode="經高雄・旗美農庄接駁"
			elif direct and Nanliao.REGION in [region,station]:mode="經新竹・鐵路與港區接駁"
			elif direct and Dadaocheng.REGION in [region,station]:mode="鐵路與市區轉乘"
			elif direct and (station in TEA_STOPS or region in TEA_STOPS):mode="經臺北・鐵路與市區轉乘"
			result.append({"region":station,"label":STATIONS[station].name,"direct":direct,"mode":mode,"arrival":arrival(region,station),"via":intermediate(region,station)})
	return result

static func chishang_option(station:String,origin:String)->Dictionary:
	return {"region":station,"label":STATIONS[station].name,"direct":true,"mode":CHISHANG_MODE,"arrival":arrival(origin,station),"via":[]}

static func intermediate(origin:String,destination:String)->Array:
	if not CONNECTIONS.has(origin) or not CONNECTIONS.has(destination) or origin==destination:return []
	var queue:Array=[[origin]]
	var seen:Dictionary={origin:true}
	while not queue.is_empty():
		var path:Array=queue.pop_front()
		for next in CONNECTIONS[path.back()]:
			if seen.has(next):continue
			var extended:Array=path.duplicate()
			extended.append(next)
			if next==destination:return extended.slice(1,extended.size()-1)
			seen[next]=true
			queue.append(extended)
	return []

static func arrival(origin:String,destination:String)->Vector2:
	if origin in ["ruifang",Springs.REGION,CHISHANG_REGION] and destination=="toucheng":return Vector2(24.5,19.5)
	if origin=="jiufen" and destination=="ruifang":return Vector2(30.5,25.5)
	if origin=="jinguashi" and destination=="jiufen":return Vector2(28.5,20.5)
	if origin=="pingxi" and destination=="ruifang":return Vector2(15.5,19.5)
	if origin=="maokong" and destination=="ruifang":return Vector2(15.5,19.5)
	return STATIONS[destination].arrival
