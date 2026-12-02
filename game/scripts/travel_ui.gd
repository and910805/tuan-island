extends RefCounted
const World=preload("res://scripts/world.gd")
const Transit=preload("res://scripts/transit.gd")
const Map=preload("res://scripts/taiwan_map.gd")
const Art=preload("res://scripts/transit_art.gd")
const Shell=preload("res://scripts/life_ui_shell.gd")
const Pixel=preload("res://scripts/inventory_pixel_theme.gd")
const FlowerNursery=preload("res://scripts/flower_nursery.gd")
const SaltPan=preload("res://scripts/salt_pan.gd")
const HistoryIndex=preload("res://scripts/history_index.gd")
const HistoryMap=preload("res://scripts/taiwan_memory_map_ui.gd")
const LanyangUI=preload("res://scripts/lanyang_ui.gd")
const MEMORY_TRIP:=&"travel_memory_destination"
const FISH_TRIP:=&"travel_fish_destination"
const NOTES:={
	"dadaocheng":"從瑞芳鐵路門到臺北轉乘，抵達大稻埕。下車往東走是迪化街，往西走到河岸。這段車程以遊戲縮時呈現。",
	"jibei":"從望安渡口轉乘到吉貝。上岸先找阿滬看潮位，再決定走岸邊觀察點或操作模型。",
	"home":"搭交通船渡海，回到澎湖・望安的風鈴渡口。海上航程與陸上轉乘由遊戲合併、縮短成一段；收成與礦料都在背包裡，回程免費。",
	"lanyang":"從風鈴渡口搭交通船渡海到宜蘭，再轉往蘭陽試作田的水圳找星禾。這是遊戲合併、縮短後的航程與轉乘；田區與家裡共用背包，各區設備持續運作。",
	"toucheng":"從車站街口走到北側月台，可前往瑞芳或轉乘礁溪。",
	"jiaoxi":"從頭城搭車到礁溪，再轉地方接駁到暖泉高地。暖泉溪適合白天垂釣，高地冷泉可在冬季尋找雪點鱒魚。",
	"bamboo_grove":"從貓空合作茶園沿遊戲中的山間步道進入霧竹溪谷。竹澗晨間起微風，適合尋找竹影香魚。",
	"star_garden":"沿田尾合作花圃的步道走到映星池，入夜後可尋找星斑魚。",
	"ruifang":"出鐵路門後，穿過廣場到東南側公車站，再上山去九份。",
	"jiufen":"在公車站下車，沿石階老街前往東側的金瓜石接駁站。",
	"jinguashi":"到合作礦場拜訪波波。採礦請帶強化石鎬，大宗礦料可另外寄運。",
	"maokong":"經臺北轉乘到文山貓空。茶茶的合作茶園有採茶、烘焙與寄運工作角；交通以遊戲合併轉乘呈現。",
	"yingge":"經臺北轉乘到新北鶯歌。到合作陶坊製作能反覆回收的茶罐；陶土由工坊供應，不在街道或古蹟採挖。",
	"tianwei":"經縱貫線鐵路南下彰化，再轉地方接駁到虛構的田尾合作花圃。田尾以花卉苗木聞名；這裡的花農與花圃都是原創，交通以遊戲合併轉乘呈現。",
	"beimen":"從田尾的花圃接駁點出發，經縱貫線鐵路南下，再轉沿海公車到臺南北門的虛構鹽風合作鹽田。北門沿海以曬鹽歷史聞名；這裡的鹽田與阿曬都是原創。這是遊戲合併、縮短後的旅程，沿途轉乘不一一列出。",
	"dongshi":"從北門鹽田搭沿海公車。到了東石，可沿棧橋看船，再往東走到蚵架和工作棚。",
	"xingang":"從東石漁港站牌搭平原公車，沿巷子到拼陶桌和陶窯。公共院落可逛、可做陶片。",
	"madou":"從北門鹽田站牌轉乘，到了麻豆柚園沿小徑走，會先遇到柚農。",
	"fucheng":"從麻豆柚園站牌搭府城公車到臺南・五條港小街。這是原創縮編的紅磚小街：石板巷貫穿東西，兩側是紅磚騎樓前庭，沿街有導覽牌、紙藝攤、街角茶攤和巷口小舞台；整條小街受保護，不能耕種或建造。",
	"qigu":"從北門鹽田站牌搭沿海公車。到了七股，沿棧道看潟湖和泥灘。",
	"pinglin":"從貓空轉乘站搭山路公車到坪林茶街。沿主街走到老茶行的石板院，再到溪邊的河岸茶席。公共茶街可逛、不可施工。",
	"meinong":"北門鹽田站牌可轉乘美濃庄口。沿灌溉水圳走，就會碰到蘿蔔田。",
	"nanliao":"從鶯歌工坊街口搭車，經新竹站轉港區接駁，到南寮漁港。",
	"yuanli":"從南寮漁港站牌搭海線公車南下到苑裡。站牌往東是曬草場和備料架，再走進西側敞開的編席工坊，巷口有掛席架；整座編席庄都能自由走動。",
	"sanyi":"從南寮漁港站牌搭山線公車南下到苗栗三義。這是原創縮編的水美木雕街：主街與騎樓前庭都鋪了石板，沿街有木雕街導覽牌、木紋工坊和窗牌展示架；整條街受保護，不能耕種或建造。",
	"xinpu":"從南寮漁港站牌搭客庄地方公車到新埔。沿曬場小徑走，會經過削皮準備台、曬柿架、避雨棚和分享桌；整座曬場都能自由走動。",
	"donggang":"從美濃庄口站牌搭屏東平原接駁到東港造船碼頭。沿碼頭小徑走，會經過造船導覽牌、上漆工作台、旗幟架和試航碼頭；整座碼頭都能自由走動。",
	"haikou":"從東港造船碼頭站牌搭海線公車南下到車城海口。海堤可以走，西邊是海；工坊的回收料桌在內陸，三座風旗站沿堤分布，堤上有觀景座。整個海口都能自由走動。",
	"magong":"從望安渡口搭交通船北上到馬公港邊，遊戲裡的航程已縮短。北側街屋、南側港灣、乾碼頭與海堤步道都能走。海堤上有三串燈架和岸邊觀景處。",
	"pingxi":"從瑞芳鐵路門轉搭平溪支線，到十分走紙燈舖、河岸廣場與觀景臺。",
	"xinshe":"從田尾花圃接駁點上車。到新社後沿坡地小路走訪香菇棚、果物攤和花市。",
	"chishang":"從頭城北側月台搭縱谷接駁到臺東・池上。這是遊戲合併、縮短的虛構路線，沿途不一一列出；稻田、小橋與倉庫都是遊戲縮編的地景。",
	"lukang":"從田尾花圃接駁點搭花鄉接駁西行到彰化・鹿港老街。這是原創縮編的紅磚老街：主街、曲巷與合院廣場都能走，街上的桌與攤只在民俗日擺出；整條老街受保護，不能耕種或建造。",
}
# 依出發地改寫的說明：從田尾回鶯歌是北上，不經臺北。
const ROUTE_NOTES:={
	"dadaocheng>ruifang":"從大稻埕河岸的轉乘牌搭車回瑞芳鐵路門。",
	"home>magong":"在望安渡口搭交通船北上到馬公港邊。航程在遊戲裡縮短，航線及時間皆為遊戲設定。",
	"magong>home":"從馬公港邊渡船站搭交通船南下回澎湖・望安。遊戲裡的航程已縮短，回程免費，背包隨行。",
	"jibei>home":"從吉貝港口搭島間轉乘，回到澎湖・望安的風鈴渡口。",
	"bamboo_grove>maokong":"從溪谷步道口沿茶園步道走回貓空合作茶園。到貓空轉乘站可再前往鶯歌或瑞芳。",
	"star_garden>tianwei":"從庭園步道口走回田尾合作花圃。到花圃接駁點可再轉乘鶯歌或北門。",
	"jiaoxi>toucheng":"從暖泉高地的回程站牌搭地方接駁，再轉回頭城北側月台。",
	"tianwei>yingge":"從虛構的花圃接駁點轉地方接駁，再經縱貫線鐵路北上回到新北鶯歌；交通以遊戲合併轉乘呈現，不是直接相鄰。",
	"beimen>tianwei":"從鹽田站牌搭沿海公車，經縱貫線鐵路北上，再轉花圃接駁回到田尾；這是遊戲合併、縮短後的旅程，沿途轉乘不一一列出。",
	"beimen>home":"沿旅圖上的轉乘路線北上，再搭交通船渡海回到澎湖・望安的風鈴渡口。這是遊戲合併、縮短後的旅程，沿途轉乘不一一列出；回程免費，背包隨行。",
	"dongshi>beimen":"在漁港站牌搭沿海公車回鹽田。回程免費，背包隨行。",
	"dongshi>xingang":"在漁港站牌搭嘉義平原公車到新港陶坊。",
	"xingang>dongshi":"從陶坊站牌搭接駁回東石漁港。回程免費，背包隨行。",
	"dongshi>home":"由東石經北門轉乘，最後搭船回澎湖・望安的風鈴渡口。背包隨行。",
	"tianwei>xinshe":"從田尾前往臺中山城的遊戲內合併接駁。背包隨行。",
	"ruifang>pingxi":"在瑞芳鐵路門轉搭平溪支線。遊戲車程已縮短。",
	"beimen>madou":"遊戲將北門到麻豆果園的轉乘合併為一段。",
	"madou>beimen":"到柚園站牌搭車，回北門鹽田。",
	"madou>fucheng":"在麻豆柚園站牌搭府城公車南下到臺南・五條港小街。實際要往南進城，遊戲把車程縮短了。",
	"fucheng>madou":"從小街西端的五條港站牌搭府城公車北上回麻豆柚園。回程免費，背包隨行。",
	"maokong>pinglin":"在貓空轉乘站搭山路公車到坪林茶街。這段山路在遊戲中縮短了。",
	"pinglin>maokong":"從茶街站牌搭山路公車回貓空合作茶園。回程免費，背包隨行。",
	"beimen>qigu":"從北門鹽田轉乘沿海公車到七股濕地。",
	"qigu>beimen":"從濕地站牌搭車回北門鹽田。",
	"beimen>meinong":"遊戲將北門南下高雄，再往旗美農庄的車程合併為一段。",
	"meinong>donggang":"在美濃庄口站牌搭屏東平原接駁到東港造船碼頭。這段車程在遊戲中縮短了。",
	"donggang>meinong":"從造船碼頭站牌搭屏東平原接駁回美濃庄口。回程免費，背包隨行。",
	"donggang>haikou":"在東港造船碼頭站牌搭海線公車南下到車城海口。海線南下，路程縮短。",
	"haikou>donggang":"從海口漁港站牌搭海線公車北上回東港造船碼頭。回程免費，背包隨行。",
	"meinong>beimen":"從庄口站牌搭車，經高雄回到北門鹽田。",
	"yingge>nanliao":"遊戲將鶯歌到新竹的鐵路和港區接駁合併成一段車程。",
	"nanliao>yingge":"走到南寮漁港站牌，經新竹市區轉乘回鶯歌。",
	"nanliao>xinpu":"在南寮漁港站牌搭客庄地方公車到新埔柿餅曬場。這段車程在遊戲中縮短了。",
	"xinpu>nanliao":"從曬場站牌搭地方公車回南寮漁港。回程免費，背包隨行。",
	"nanliao>yuanli":"在南寮漁港站牌搭海線公車南下到苗栗苑裡編席庄。實際沿海線往南，遊戲把車程縮短了。",
	"yuanli>nanliao":"從苑裡編席庄站牌搭海線公車北上回南寮漁港。回程免費，背包隨行。",
	"nanliao>sanyi":"在南寮漁港站牌搭山線公車南下到三義・水美木雕街。實際沿山線往南，遊戲把車程縮短了。",
	"sanyi>nanliao":"從木雕街西端的站牌搭山線公車北上回南寮漁港。回程免費，背包隨行。",
	"pingxi>ruifang":"從十分站搭支線回瑞芳鐵路門。",
	"xinshe>tianwei":"在山城公車站牌搭車回田尾花圃。背包隨行。",
	"tianwei>lukang":"田尾花圃西行到鹿港老街，車程縮短（虛構接駁）。背包隨行。",
	"lukang>tianwei":"在老街主街西端的花鄉接駁站牌搭車回田尾花圃。回程免費，背包隨行。",
	"toucheng>chishang":"在頭城北側月台搭縱谷接駁到臺東・池上。實際路程遠得多，遊戲把車程壓縮成一段，沿途不一一列出。",
	"chishang>toucheng":"從池上車站月台搭縱谷接駁回頭城北側月台。回程免費，背包隨行。",
	"home>toucheng":"從風鈴渡口搭交通船渡海，再轉乘到頭城車站街口。這是遊戲合併、縮短後的航程與轉乘，沿途不一一列出。",
	"lanyang>home":"從蘭陽試作田轉乘到海邊，再搭交通船渡海回到澎湖・望安的風鈴渡口。這是遊戲合併、縮短後的航程與轉乘；回程免費，背包隨行。"
}
# 出生島（澎湖・望安）與宜蘭之間的旅程一律是交通船加陸上轉乘的合併旅程，不是步行。
const HOME_LANYANG_MODE:="交通船"
# 碼頭修好後的合作小船（Transit.options 的 mode「合作小船」）：渡海加轉乘的合併航程，不寫航線、時刻或業者。
const BOAT_MODE:="合作小船"
const BOAT_NOTES:={
	"home>jiaoxi":"從風鈴渡口搭合作小船渡海，再轉乘到礁溪・暖泉高地。這是遊戲合併、縮短後的航程與轉乘，沿途不一一列出。暖泉溪適合白天垂釣，高地冷泉可在冬季尋找雪點鱒魚。",
	"home>bamboo_grove":"從風鈴渡口搭合作小船渡海，再轉乘到貓空・霧竹溪谷。這是遊戲合併、縮短後的航程與轉乘，沿途不一一列出。竹澗晨間起微風，適合尋找竹影香魚。",
	"jiaoxi>home":"從暖泉高地轉乘到海邊，再搭合作小船渡海回到澎湖・望安的風鈴渡口。這是遊戲合併、縮短後的航程與轉乘；回程免費，背包隨行。",
	"bamboo_grove>home":"從霧竹溪谷轉乘到海邊，再搭合作小船渡海回到澎湖・望安的風鈴渡口。這是遊戲合併、縮短後的航程與轉乘；回程免費，背包隨行。"
}

## 車票說明：合作小船依航程改寫，其餘依出發地或目的地。
static func note(origin:String,destination:String,mode:String="")->String:
	if mode==BOAT_MODE and BOAT_NOTES.has(origin+">"+destination):return str(BOAT_NOTES[origin+">"+destination])
	return str(ROUTE_NOTES.get(origin+">"+destination,NOTES.get(destination,"")))

# 用戶端快照只帶自己的花圃紀錄（flower_nursery.own.own_record）；伺服器端完整狀態則交給 FlowerNursery。
static func flower_open(s:Dictionary,token:String)->bool:
	var nursery=s.get("flower_nursery",{})
	if nursery is Dictionary and nursery.get("own") is Dictionary and nursery.own.get("own_record") is Dictionary:
		return nursery.own.own_record.get("letter",false)==true
	return FlowerNursery.route_open(s,token)

# 鹽田來信：用戶端快照只帶自己的鹽田紀錄（salt_pan.own.record）；伺服器端完整狀態交給 SaltPan。
static func salt_open(s:Dictionary,token:String)->bool:
	var salt=s.get("salt_pan",{})
	if salt is Dictionary and salt.get("own") is Dictionary:
		for key in ["record","own_record"]:
			if salt.own.get(key) is Dictionary:return salt.own[key].get("letter",false)==true
	return SaltPan.route_open(s,token)


static func nearest(region:String,pos:Vector2)->String:
	var id:=""
	var distance:=INF
	for key in Transit.points(region):
		var point:Vector2=Vector2(Transit.points(region)[key].cell)+Vector2(0.5,0.5)
		if pos.distance_to(point)<distance:id=key;distance=pos.distance_to(point)
	return id

static func open(app,station_id:String="",selected:String="")->void:
	var s:Dictionary=app.session.snapshot
	var person:Dictionary=s.get("players",{}).get(app.session.own_id,{})
	if person.is_empty():return
	var region:=str(s.get("region_id","home"))
	var planned:=_tracked_leg(app)
	if selected.is_empty() and not planned.is_empty() and (station_id.is_empty() or station_id==planned.station):
		station_id=planned.station
		selected=planned.selection
	if station_id.is_empty():station_id=nearest(region,Vector2(person.x,person.y))
	var content:VBoxContainer=app._open_modal("旅途車票 · 選一站出發")
	app.modal.set_meta("life_modal_layout","travel_map")
	app.modal.set_meta("travel_body",content)
	app.modal.set_meta("travel_station",station_id)
	app.modal.set_meta("travel_selected",selected)
	app.modal.theme=Pixel.make(app.hud.theme)
	var heading:=app.modal.get_child(0).get_child(0) as HBoxContainer
	var memories:Button=app.button("地方記憶地圖",_open_history_map.bind(app))
	memories.name="TravelMemoryMap"
	memories.icon=Shell.icon("journal")
	memories.add_theme_constant_override("icon_max_width",22)
	heading.add_child(memories)
	heading.move_child(memories,1)
	refresh(app)

static func _open_history_map(app) -> void:
	var station:=str(app.modal.get_meta("travel_station",""))
	var selected:=str(app.modal.get_meta("travel_selected",""))
	var current_region:=str(app.session.snapshot.get("region_id",""))
	var place:=str(app.get_meta(MEMORY_TRIP,""))
	if place.is_empty():place=HistoryIndex.place_for_region(selected)
	if place.is_empty():place=HistoryIndex.place_for_region(current_region)
	var scroll:=app.modal.find_child("ModalScroll",true,false) as ScrollContainer
	var scroll_y:=scroll.scroll_vertical if scroll!=null else 0
	HistoryMap.open(app,_return_from_history_map.bind(app,station,selected,scroll_y),place,_memory_trip.bind(app))

static func _memory_trip(destination:String,app) -> Dictionary:
	return route_to_region(app,destination)

static func route_to_region(app,destination:String) -> Dictionary:
	var snapshot:Dictionary=app.session.snapshot
	var region:=str(snapshot.get("region_id","home"))
	if destination==region or not snapshot.get("players",{}).has(app.session.own_id):return {}
	# 蘭陽試作田走既有接駁，沒有一般鐵路站點。
	if snapshot.get("picnic",false):
		if region=="lanyang":return {"station":"","selection":"home"}
		if region=="home" and destination=="lanyang":return {"station":"ferry","selection":"lanyang"}
	var target:="home" if destination=="lanyang" else destination
	return route_toward(snapshot,app.session.own_id,target)

static func _tracked_memory_leg(app) -> Dictionary:
	var place:=str(app.get_meta(MEMORY_TRIP,""))
	if place.is_empty():return {}
	return _memory_trip(HistoryIndex.PLACES[place].region,app)

static func start_fish_trip(app,id:String,destination:Array,ticket:Dictionary) -> void:
	if app.has_meta(MEMORY_TRIP):app.remove_meta(MEMORY_TRIP)
	app.set_meta(FISH_TRIP,{"id":id,"region":destination[0],"cell":destination[1],"label":destination[2]})
	app._travel_menu(ticket.station,ticket.selection)

static func _tracked_leg(app) -> Dictionary:
	var fish:Dictionary=app.get_meta(FISH_TRIP,{})
	return _tracked_memory_leg(app) if fish.is_empty() else route_to_region(app,fish.region)

static func fishing_site(destination:Dictionary) -> Dictionary:
	return {"region":destination.region,"cell":destination.cell,"label":destination.label,"reach":3.0,
		"fish":destination.id,"hide_onboarding":true}

static func tracked_fishing_site(app) -> Dictionary:
	var fish:Dictionary=app.get_meta(FISH_TRIP,{})
	if fish.is_empty() or app.session.snapshot.get("region_id","home")!=fish.region:return {}
	if fish.region=="jiaoxi" and World.WARM_SPRINGS.in_inn(app.session.snapshot.get("players",{}).get(app.session.own_id,{})):return {}
	return fishing_site(fish)

static func finish_fish_trip(app,fish:String) -> void:
	var trip:Dictionary=app.get_meta(FISH_TRIP,{})
	if trip.is_empty() or trip.id!=fish:return
	app.remove_meta(FISH_TRIP)
	if not is_instance_valid(app.map_view) or not is_instance_valid(app.modal):return
	var stop:=app.modal.find_child("StopFishTrip",true,false) as Button
	if stop!=null:
		stop.hide()
		app.map_view.set_walking_site({})
		app._layout_preview.call_deferred()

static func boarding_site(region:String,station:String) -> Dictionary:
	var point:Dictionary=Transit.points(region).get(station,{})
	return {"region":region,"cell":point.get("cell",World.REGIONS.exit_cell(region)),"label":point.get("label","田區路口")}

static func tracked_boarding_site(app) -> Dictionary:
	var leg:=_tracked_leg(app)
	if leg.is_empty():return {}
	return boarding_site(str(app.session.snapshot.get("region_id","home")),leg.station)

static func _return_from_history_map(app,station:String,selected:String,scroll_y:int) -> void:
	app._travel_menu(station,selected)
	if not is_instance_valid(app.modal) or not app.modal.has_meta("travel_body"):return
	var scroll:=app.modal.find_child("ModalScroll",true,false) as ScrollContainer
	if scroll!=null:scroll.set_deferred("scroll_vertical",scroll_y)
	var memories:=app.modal.find_child("TravelMemoryMap",true,false) as Button
	if is_instance_valid(memories) and app.controller_navigation:memories.grab_focus.call_deferred()

static func open_toward(app,destination:String) -> void:
	var route:=route_toward(app.session.snapshot,app.session.own_id,destination)
	app._travel_menu(str(route.get("station","")),str(route.get("selection","")))

static func route_toward(snapshot:Dictionary,owner:String,destination:String) -> Dictionary:
	var person:Dictionary=snapshot.get("players",{}).get(owner,{})
	if person.is_empty():return {}
	var region:=str(snapshot.get("region_id","home"))
	var position:=Vector2(person.x,person.y)
	var book:Dictionary=person.get("travel_book",Transit.fresh())
	var path:=Transit.intermediate(region,destination)
	var next_stop:=str(path[0]) if not path.is_empty() else destination
	var station:=""
	var selection:=""
	var distance:=INF
	# Prefer an available through ticket. Otherwise choose the next actual leg.
	for target in [destination,next_stop]:
		for id in Transit.points(region):
			var choices:=Transit.options(region,book,snapshot.get("picnic",false),id,
				Transit.tea_unlocked(snapshot),flower_open(snapshot,owner),
				salt_open(snapshot,owner),Transit.star_garden_open(snapshot),Transit.boat_open(snapshot))
			if not choices.any(func(option):return option.region==target):continue
			var stop:Vector2=Vector2(Transit.points(region)[id].cell)+Vector2(0.5,0.5)
			if position.distance_squared_to(stop)<distance:
				station=id
				selection=target
				distance=position.distance_squared_to(stop)
		if not station.is_empty():break
	return {} if station.is_empty() else {"station":station,"selection":selection}

static func words(app,parent:Node,text:String,size:int=15)->Label:
	var label:Label=app.label(text,size)
	label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(label)
	return label

static func focus_departure(app)->bool:
	if not is_instance_valid(app.modal) or not app.modal.has_meta("travel_body"):return false
	var depart:=app.modal.find_child("TravelDepart",true,false) as Button
	if is_instance_valid(depart) and depart.is_visible_in_tree() and not depart.disabled:
		depart.grab_focus()
	return true

## 出發列固定在視窗底部（可捲區之外）：路線與說明捲動時，主要動作仍看得到、點得到。
static func ensure_footer(app,content:VBoxContainer)->HBoxContainer:
	if app.modal.has_meta("travel_footer"):
		var existing=app.modal.get_meta("travel_footer")
		if is_instance_valid(existing) and existing.is_inside_tree():return existing
	var footer:=HBoxContainer.new()
	footer.name="TravelFooter"
	footer.add_theme_constant_override("separation",12)
	var depart:Button=app.button("搭乘出發  →",func():depart_now(app))
	depart.name="TravelDepart"
	depart.custom_minimum_size=Vector2(190,46)
	depart.add_theme_stylebox_override("disabled",disabled_style())
	depart.add_theme_color_override("font_disabled_color",Color("7a7664"))
	footer.add_child(depart)
	var local_map:Button=app.button("攤開地方路線圖",func():
		var station:=str(app.modal.get_meta("travel_station",""))
		var selected:=str(app.modal.get_meta("travel_selected",""))
		var site:Dictionary={}
		if not selected.is_empty():site=boarding_site(str(app.session.snapshot.get("region_id","home")),station)
		app._map_menu(app._travel_menu.bind(station,selected),"返回旅途車票",World.OAR_SIGN.NO_CELL,site))
	local_map.name="TravelLocalMap"
	local_map.flat=true
	local_map.add_theme_font_size_override("font_size",14)
	footer.add_child(local_map)
	var reason:=Label.new()
	reason.name="TravelDepartReason"
	reason.add_theme_font_size_override("font_size",14)
	reason.add_theme_color_override("font_color",Color("8a4a3a"))
	reason.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	reason.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	reason.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	footer.add_child(reason)
	var scroll:=content.get_parent() as ScrollContainer
	var shell:=scroll.get_parent() if scroll!=null else null
	if shell!=null:
		# 出發列佔掉一列高度：收緊外框間距，讓旅圖（含「目前／前往」圖例）在 1024×640 特大字仍完整可見。
		shell.add_theme_constant_override("separation",6)
		shell.add_child(footer)
		var divider:=shell.get_node_or_null("ModalFooterDivider")
		shell.move_child(footer,divider.get_index() if divider!=null else scroll.get_index()+1)
	else:content.add_child(footer)
	app.modal.set_meta("travel_footer",footer)
	return footer

## 鎖定時的出發鍵：灰化＋灰字（主題的 disabled 樣式原本與 normal 相同，看不出鎖住）。
static func disabled_style()->StyleBoxTexture:
	var style:=Pixel.texture_style("button_normal",3,0)
	for side in [SIDE_LEFT,SIDE_RIGHT]:style.set_content_margin(side,12)
	for side in [SIDE_TOP,SIDE_BOTTOM]:style.set_content_margin(side,8)
	style.modulate_color=Color(0.58,0.58,0.55,0.8)
	return style

static func depart_now(app)->void:
	if not is_instance_valid(app.modal) or not app.modal.has_meta("travel_chosen"):return
	var chosen:Dictionary=app.modal.get_meta("travel_chosen")
	if chosen.is_empty():return
	app.set_meta("travel_mode",str(chosen.mode))
	app.session.perform(str(chosen.get("action","transit")),app.modal.get_meta("travel_cell"),str(chosen.region))

static func refresh(app)->void:
	if not is_instance_valid(app.modal) or not app.modal.has_meta("travel_body"):return
	var s:Dictionary=app.session.snapshot
	var p:Dictionary=s.get("players",{}).get(app.session.own_id,{})
	if p.is_empty():return
	var region:=str(s.get("region_id","home"))
	var station_id:=str(app.modal.get_meta("travel_station",""))
	var point:Dictionary=Transit.points(region).get(station_id,{})
	var cell:Vector2i=point.get("cell",World.REGIONS.exit_cell(region))
	var near:=Vector2(p.x,p.y).distance_to(Vector2(cell)+Vector2(0.5,0.5))<=3.2
	var unlocked:bool=s.get("picnic",false)
	var book:Dictionary=p.get("travel_book",Transit.fresh())
	var flowers:=flower_open(s,str(app.session.own_id))
	var salts:=salt_open(s,str(app.session.own_id))
	var stars:=Transit.star_garden_open(s)
	var boat:=Transit.boat_open(s)
	var dock_stage:=int(s.get("dock_stage",0))
	var options:Array[Dictionary]=Transit.options(region,book,true,station_id,Transit.tea_unlocked(s),flowers,salts,stars,boat)
	if region in ["home","lanyang"]:
		options.push_front({"region":"lanyang" if region=="home" else "home","label":"蘭陽試作田" if region=="home" else "風鈴渡口","mode":HOME_LANYANG_MODE,"direct":true,"via":[],"action":"travel"})
	var selected:=str(app.modal.get_meta("travel_selected",""))
	if not options.any(func(option):return option.region==selected):
		selected=str(options[0].region) if not options.is_empty() else ""
		for option in options:
			if option.region in point.get("links",[]) and option.region!="home":selected=option.region;break
		if region=="home":selected="lanyang"
		app.modal.set_meta("travel_selected",selected)
	var commissions:Dictionary=s.get("own_outlying_commissions",{})
	var mining_pick:=World.active_mining_pick(p.inventory)
	var tracked_place:=str(app.get_meta(MEMORY_TRIP,""))
	var fish_trip:Dictionary=app.get_meta(FISH_TRIP,{})
	var fingerprint:=JSON.stringify([region,station_id,selected,near,unlocked,flowers,salts,stars,Transit.tea_unlocked(s),dock_stage,book,mining_pick,commissions,tracked_place,fish_trip,World.JINGUASHI_REVISIT.unlocked(s) if region=="jinguashi" else false,World.SALT_REVISIT.unlocked(s) if region==SaltPan.REGION else false])
	if app.modal.get_meta("travel_fingerprint","")==fingerprint:return
	app.modal.set_meta("travel_fingerprint",fingerprint)
	var content:VBoxContainer=app.modal.get_meta("travel_body")
	var focused:=content.get_viewport().gui_get_focus_owner()
	var focus_name:String=focused.name if is_instance_valid(focused) and content.is_ancestor_of(focused) else ""
	for child in content.get_children():content.remove_child(child);child.queue_free()
	var row:=HBoxContainer.new();row.add_theme_constant_override("separation",20);content.add_child(row)
	var map:=Map.new();map.set_meta("current_region",region);map.set_meta("travel_book",book);map.set_meta("flower_open",flowers);map.set_meta("salt_open",salts);map.set_meta("jibei_open",boat);row.add_child(map)
	add_map_marks(map,region,selected,known_reserves(region,book,Transit.tea_unlocked(s),flowers,stars))
	var right:=VBoxContainer.new();right.size_flags_horizontal=Control.SIZE_EXPAND_FILL;right.add_theme_constant_override("separation",10);row.add_child(right)
	words(app,right,str(point.get("label","田區路口"))+" · 往返免費",20)
	if region=="home" and station_id=="ferry":
		var dock_copy:=["碼頭待修 · 到公告板查看工程","碼頭已修好 · 等待小船完工","小船已就緒 · 可航往霧竹與暖泉"]
		var status:=Label.new()
		status.name="DockTravelStatus"
		status.text=dock_copy[clampi(dock_stage,0,2)]
		status.add_theme_font_size_override("font_size",14)
		right.add_child(status)
	var destinations:=HFlowContainer.new();destinations.name="TravelDestinations";destinations.add_theme_constant_override("h_separation",8);destinations.add_theme_constant_override("v_separation",6);right.add_child(destinations)
	var chosen:Dictionary={}
	for option in options:
		var target:=str(option.region)
		if target==selected:chosen=option
		var button:Button=app.button(str(option.label),func():
			if target!=selected:
				if app.has_meta(MEMORY_TRIP):app.remove_meta(MEMORY_TRIP)
				if app.has_meta(FISH_TRIP):app.remove_meta(FISH_TRIP)
			app.modal.set_meta("travel_selected",target)
			refresh(app))
		button.name="SelectRoute_"+target;button.toggle_mode=true;button.button_pressed=target==selected
		button.custom_minimum_size=Vector2(150,40);button.add_theme_font_size_override("font_size",14)
		button.icon=Art.icon("station") if target in Transit.LOCAL else Shell.icon("home" if target=="home" else ("pick" if target=="jinguashi" else "seed"))
		button.expand_icon=true;button.add_theme_constant_override("icon_max_width",28)
		destinations.add_child(button)
	var card:=PanelContainer.new();card.name="TravelTicket";card.add_theme_stylebox_override("panel",Pixel.paper_style());right.add_child(card)
	var ticket:=VBoxContainer.new();ticket.add_theme_constant_override("separation",8);card.add_child(ticket)
	if not chosen.is_empty():
		var title:=HBoxContainer.new();ticket.add_child(title)
		var mode:=str(chosen.mode)
		var artwork:Texture2D=Art.icon(selected) if selected in Transit.LOCAL else (Shell.icon("home") if selected=="home" else Shell.icon("pick" if selected=="jinguashi" else "seed"))
		if mode==Transit.JIBEI_MODE or mode==Transit.MAGONG_MODE or mode.contains("船") or mode=="火車" or mode.contains("公車"):
			artwork=arrival_art(mode)
		var illustration:=Shell.picture(artwork,72)
		illustration.name="TravelTicketArt"
		title.add_child(illustration)
		var heading:=VBoxContainer.new();heading.size_flags_horizontal=Control.SIZE_EXPAND_FILL;title.add_child(heading)
		words(app,heading,str(chosen.label),21)
		var known:bool=book.get("visited",{}).has(selected)
		words(app,heading,mode+" · "+("已走訪" if known else ("保留原通行" if mode=="既有通行" else "這一站的新風景")),14)
		var itinerary:=PackedStringArray([World.REGIONS.label(region)])
		for via in chosen.get("via",[]):itinerary.append(World.REGIONS.label(via))
		itinerary.append(str(chosen.label))
		words(app,ticket," → ".join(itinerary),14)
		var planned:=_tracked_memory_leg(app)
		if not planned.is_empty() and planned.station==station_id and planned.selection==selected and HistoryIndex.PLACES[tracked_place].region!=selected:
			var connection:=words(app,ticket,"前往%s・這一段先到%s"%[HistoryIndex.place_name(tracked_place),str(chosen.label)],15)
			connection.name="TravelMemoryConnection"
		if not fish_trip.is_empty():
			var fish_label:=words(app,ticket,"找%s・目的地 %s"%[World.FISH[fish_trip.id].name,fish_trip.label],15)
			fish_label.name="TravelFishConnection"
		words(app,ticket,note(region,selected,mode),15)
		if selected=="jinguashi" and mining_pick.is_empty():
			words(app,ticket,"可在下坑路牌借公用鎬採 B1–B5，也可在西側水邊淘砂金或到坑口推礦車。",13)
	else:words(app,ticket,"請到車站或接駁站查看下一段旅程。",16)
	var on_foot:bool=chosen.get("mode","") in ["步行","茶園步道","庭園步道"]
	var footer:=ensure_footer(app,content)
	app.modal.set_meta("travel_chosen",chosen.duplicate())
	app.modal.set_meta("travel_cell",cell)
	var depart:Button=footer.get_node("TravelDepart")
	depart.text=app.binding_text("沿路出發  →" if on_foot else "搭乘出發  →")
	depart.disabled=not (near and unlocked and not chosen.is_empty())
	var reason:=""
	if not unlocked:reason="尚未開放：先完成渡口共餐"
	elif chosen.is_empty():reason="尚未開放：沒有可搭的路線"
	elif not near:reason="請先走到「%s」"%str(point.get("label","乘車點"))
	var reason_label:Label=footer.get_node("TravelDepartReason")
	reason_label.text=reason
	# 可出發時不留空白欄；鎖定時才顯示原因。
	reason_label.visible=not reason.is_empty()
	depart.tooltip_text=reason if depart.disabled else "X 選取出發 · A 確認"
	for commission_id:String in commissions:
		var commission:Dictionary=World.OUTLYING_COMMISSIONS.DEFS.get(commission_id,{})
		if commission.get("region","")!=region or cell!=Transit.STATIONS[region].cell:continue
		var record:Dictionary=commissions[commission_id]
		words(app,right,str(commission.title),17)
		words(app,right,str(record.text),14)
		if not record.get("done",false):
			var deliver:Button=app.button("交付地方委託",func():app.session.perform("outlying_deliver",cell,commission_id))
			deliver.disabled=not near or not record.get("can_complete",false)
			right.add_child(deliver)
	# 第 40 章金瓜石回訪：渡口家園工坊這一箱在山城接駁站寄運（升降台修好前按鈕寫明鎖定）。
	if region=="jinguashi" and station_id=="shuttle":right.add_child(preload("res://scripts/jinguashi_revisit_ui.gd").entry_button(app,"ferry"))
	# 第 40 章臺南北門回訪：鹽籃在海邊公車站（鹽田站牌）送出（三道閘門修好前寫明鎖定）。
	if region==SaltPan.REGION and station_id=="bus" and salts:right.add_child(preload("res://scripts/salt_revisit_ui.gd").entry_button(app,"stop"))
	if is_instance_valid(app.modal_feedback):
		app.modal_feedback.text="先完成渡口共餐，居民就會介紹這條路。" if not unlocked else ("已到乘車點；背包隨行，旅行不會跳過其他島民的時間。" if near else "請走到「%s」再出發；可先查看地方路線圖。"%str(point.get("label","田區路口")))
	if not focus_name.is_empty():
		var next=content.find_child(focus_name,true,false)
		if next is BaseButton and not next.disabled:next.grab_focus.call_deferred()
	app._layout_preview.call_deferred()

# ---- 旅圖標記層：疊在 taiwan_map.gd 上的小圖層，不接收點擊，也不改地圖本身的標籤 ----
# 兩處步道保護區都是遊戲原創，沒有實際座標：只畫成掛在既有站點（Transit.CONNECTIONS）下的示意支線，不落在臺灣輪廓上。
const RESERVES:=["bamboo_grove","star_garden"]
const RESERVE_STOP_NAMES:={"maokong":"貓空","tianwei":"田尾"}
const RESERVE_PANEL_AT:=Vector2(176,286)
const RESERVE_PANEL_WIDTH:=136.0
# 與 taiwan_map.gd draw_northern_route 的站序、站距相同（該面板的站點位置沒有對外函式）。
const NORTH_STOPS:=[["toucheng","頭城"],["ruifang","瑞芳"],["jiufen","九份"],["jinguashi","金瓜石"],["maokong","貓空"],["yingge","鶯歌"],["tianwei","田尾"]]
const MARK_CURRENT:=Color("ad644b")
const MARK_SELECTED:=Color("2e5f6b")

## 已知的保護區：正在那裡、走訪過，或車票已經能選（與 Transit.options 相同的開放條件）；其餘不畫，避免提前暴露。
static func known_reserves(region:String,book:Dictionary,tea_open:bool,flower_route:bool,star_open:bool)->Array:
	var result:=[]
	var visited:Dictionary=book.get("visited",{})
	for id:String in RESERVES:
		var open:bool=tea_open if id=="bamboo_grove" else (star_open and flower_route)
		if region==id or visited.get(id,false)==true or open:result.append(id)
	return result

## 標記資料（繪製與排版檢查共用）：anchors 是各地區的圖上錨點，labels 是本層自己畫的文字。
## 目前位置＝雙圈＋「目前」；選取的目的地＝箭頭＋「前往」，形狀與文字都不同，不只靠顏色。
static func map_marks(map:Control,region:String,selected:String,reserves:Array)->Dictionary:
	map.ensure_font()
	var font:Font=map.font
	var ends:={}
	for label:Dictionary in map.labels():
		ends[str(label.id)]=Vector2(label.at.x+font.get_string_size(str(label.text),HORIZONTAL_ALIGNMENT_LEFT,-1,int(label.size)).x+3,label.at.y)
	var anchors:={
		"home":{"at":map.home_marker().position,"dot":8.0,"from":Vector2.DOWN,"tag":ends.get("home",Vector2.ZERO)},
		"lanyang":{"at":Map.project(Map.LANYANG_LONLAT),"dot":3.5,"from":Vector2.RIGHT,"tag":ends.get("lanyang",Vector2.ZERO)},
		"jiaoxi":{"at":Map.project(Map.JIAOXI_LONLAT),"dot":4.0,"from":Vector2.RIGHT,"tag":ends.get("jiaoxi",Vector2.ZERO)},
		"beimen":{"at":map.salt_marker().position,"dot":3.5,"from":Vector2.DOWN,"tag":ends.get("beimen",Vector2.ZERO)},
	}
	if map.show_dadaocheng():
		anchors["dadaocheng"]={"at":Map.dadaocheng_dot(),"dot":4.0,"from":Vector2.DOWN,"tag":Vector2(155,53)}
	# 東石：箭頭從上方指向點（點下方是望安標籤）；標籤在引線右端，與北門標籤分開。
	var dongshi:Dictionary=map.dongshi_marker()
	if not dongshi.is_empty():
		anchors["dongshi"]={"at":dongshi.position,"dot":3.0,"from":Vector2.UP,"tag":ends.get("dongshi",Vector2.ZERO)}
	# 新港：箭頭從左側（臺灣內陸以外的空白處）指向點；標籤在引線右端。
	var pottery:Dictionary=map.xingang_marker()
	if not pottery.is_empty():
		anchors["xingang"]={"at":pottery.position,"dot":3.0,"from":Vector2.LEFT,"tag":ends.get("xingang",Vector2.ZERO)}
	# 坪林：箭頭從右側指向點；標籤在東側海面空白處。
	var tea_street:Dictionary=map.pinglin_marker()
	if not tea_street.is_empty():
		anchors["pinglin"]={"at":tea_street.position,"dot":3.0,"from":Vector2.RIGHT,"tag":ends.get("pinglin",Vector2.ZERO)}
	var orchard:Dictionary=map.madou_marker()
	if not orchard.is_empty():
		anchors["madou"]={"at":orchard.position,"dot":3.0,"from":Vector2.RIGHT,"tag":ends.get("madou",Vector2.ZERO)}
	# 府城：引線先往下再往右；箭頭從右側指向點，「前往」接在標籤後。
	var alley:Dictionary=map.fucheng_marker()
	if not alley.is_empty():
		anchors["fucheng"]={"at":alley.position,"dot":3.0,"from":Vector2.RIGHT,"tag":ends.get("fucheng",Vector2.ZERO)}
	var wetland:Dictionary=map.qigu_marker()
	if not wetland.is_empty():
		anchors["qigu"]={"at":wetland.position,"dot":3.0,"from":Vector2.LEFT,"tag":ends.get("qigu",Vector2.ZERO)}
	var farm:Dictionary=map.meinong_marker()
	if not farm.is_empty():
		anchors["meinong"]={"at":farm.position,"dot":3.0,"from":Vector2.RIGHT,"tag":ends.get("meinong",Vector2.ZERO)}
	var dock:Dictionary=map.donggang_marker()
	if not dock.is_empty():
		anchors["donggang"]={"at":dock.position,"dot":3.0,"from":Vector2.RIGHT,"tag":ends.get("donggang",Vector2.ZERO)}
	var valley:Dictionary=map.chishang_marker()
	if not valley.is_empty():
		anchors["chishang"]={"at":valley.position,"dot":3.0,"from":Vector2.RIGHT,"tag":ends.get("chishang",Vector2.ZERO)}
	var harbor:Dictionary=map.nanliao_marker()
	if not harbor.is_empty():
		anchors["nanliao"]={"at":harbor.position,"dot":3.0,"from":Vector2.RIGHT,"tag":ends.get("nanliao",Vector2.ZERO)}
	var yard:Dictionary=map.xinpu_marker()
	if not yard.is_empty():
		anchors["xinpu"]={"at":yard.position,"dot":3.0,"from":Vector2.RIGHT,"tag":ends.get("xinpu",Vector2.ZERO)}
	var coast:Dictionary=map.haikou_marker()
	if not coast.is_empty():
		anchors["haikou"]={"at":coast.position,"dot":3.0,"from":Vector2.RIGHT,"tag":ends.get("haikou",Vector2.ZERO)}
	var strait:Dictionary=map.magong_marker()
	if not strait.is_empty():
		anchors["magong"]={"at":strait.position,"dot":3.0,"from":Vector2.RIGHT,"tag":ends.get("magong",Vector2.ZERO)}
	var old_street:Dictionary=map.lukang_marker()
	if not old_street.is_empty():
		anchors["lukang"]={"at":old_street.position,"dot":3.0,"from":Vector2.RIGHT,"tag":ends.get("lukang",Vector2.ZERO)}
	var rush:Dictionary=map.yuanli_marker()
	if not rush.is_empty():
		anchors["yuanli"]={"at":rush.position,"dot":3.0,"from":Vector2.RIGHT,"tag":ends.get("yuanli",Vector2.ZERO)}
	# 三義：箭頭沿引線從右側指向點（上方是苑裡標籤、下方是南寮標籤）；「前往」接在引線上端的標籤後。
	var carving:Dictionary=map.sanyi_marker()
	if not carving.is_empty():
		anchors["sanyi"]={"at":carving.position,"dot":3.0,"from":Vector2.RIGHT,"tag":ends.get("sanyi",Vector2.ZERO)}
	var pingxi:Dictionary=map.pingxi_marker()
	if not pingxi.is_empty():
		anchors["pingxi"]={"at":pingxi.position,"dot":3.0,"from":Vector2.DOWN,"tag":ends.get("pingxi",Vector2.ZERO)}
	var xinshe:Dictionary=map.xinshe_marker()
	if not xinshe.is_empty():
		anchors["xinshe"]={"at":xinshe.position,"dot":3.0,"from":Vector2.RIGHT,"tag":ends.get("xinshe",Vector2.ZERO)}
	var flowers:bool=map.show_flowers()
	var step:=16.0 if flowers else 18.0
	for index in NORTH_STOPS.size():
		var id:String=NORTH_STOPS[index][0]
		if id=="tianwei" and not flowers:continue
		var y:float=65.0+index*step
		var text:String=str(NORTH_STOPS[index][1])+("・目前" if id==region else "")
		anchors[id]={"at":Vector2(21,y),"dot":4.0,"from":Vector2.LEFT,"tag":Vector2(34+font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,13).x,y+4)}
	var labels:=[]
	var rows:=[]
	var panel:=Rect2()
	if not reserves.is_empty():
		var origin:=RESERVE_PANEL_AT
		panel=Rect2(origin,Vector2(RESERVE_PANEL_WIDTH,38+16*reserves.size()))
		labels.append({"id":"reserve_title","text":"步道支線","at":origin+Vector2(5,15),"size":12,"color":Color("3c573e")})
		labels.append({"id":"reserve_caption","text":"原創保護區・示意位置","at":origin+Vector2(5,30),"size":10,"color":Color("686f58")})
		for index in reserves.size():
			var id:String=reserves[index]
			var parent:String=str(Transit.CONNECTIONS[id][0])
			var y:float=origin.y+47+index*16
			var here:bool=id==region
			var title:String=str(Transit.STATIONS[id].name)
			title=title.get_slice("・",title.get_slice_count("・")-1)+("・目前" if here else "")
			var color:=MARK_CURRENT if here else Color("3c573e")
			var at:=Vector2(origin.x+45,y-4)
			labels.append({"id":id+"_stop","text":str(RESERVE_STOP_NAMES.get(parent,World.REGIONS.label(parent))),"at":Vector2(origin.x+5,y),"size":11,"color":Color("54774d")})
			labels.append({"id":id,"text":title,"at":Vector2(origin.x+55,y),"size":11,"color":color})
			rows.append({"id":id,"parent":parent,"at":at,"line":Vector2(origin.x+29,y-4),"current":here})
			anchors[id]={"at":at,"dot":4.0,"from":Vector2.LEFT,"tag":Vector2(origin.x+58+font.get_string_size(title,HORIZONTAL_ALIGNMENT_LEFT,-1,11).x,y)}
	var going:Dictionary=anchors.get(selected,{}) if selected!=region else {}
	if not going.is_empty():labels.append({"id":"selected_tag","text":"前往","at":going.tag,"size":11,"color":MARK_SELECTED})
	labels.append({"id":"key_current","text":"目前","at":Vector2(182,373),"size":11,"color":MARK_CURRENT})
	labels.append({"id":"key_selected","text":"前往","at":Vector2(224,373),"size":11,"color":MARK_SELECTED})
	return {"current_region":region,"selected_region":selected if not going.is_empty() else "","reserves":reserves.duplicate(),"current":anchors.get(region,{}),"selected":going,"panel":panel,"rows":rows,"labels":labels}

static func add_map_marks(map:Control,region:String,selected:String,reserves:Array)->Control:
	var layer:=Control.new()
	layer.name="TravelMapMarks"
	layer.mouse_filter=Control.MOUSE_FILTER_IGNORE
	layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	var marks:=map_marks(map,region,selected,reserves)
	layer.set_meta("travel_marks",marks)
	layer.draw.connect(func():draw_map_marks(layer,map.font,marks))
	map.add_child(layer)
	return layer

static func draw_mark_arrow(layer:Control,at:Vector2,from:Vector2,gap:float)->void:
	var tip:=at+from*gap
	var base:=tip+from*7.0
	var side:=Vector2(-from.y,from.x)*4.0
	layer.draw_colored_polygon(PackedVector2Array([tip,base+side,base-side]),MARK_SELECTED)

static func draw_map_marks(layer:Control,font:Font,marks:Dictionary)->void:
	if font==null:return
	var panel:Rect2=marks.panel
	if panel.size.y>0:layer.draw_style_box(Pixel.paper_style(),panel)
	for row:Dictionary in marks.rows:
		var at:Vector2=row.at
		var color:=MARK_CURRENT if row.current else Color("54774d")
		layer.draw_dashed_line(row.line,at-Vector2(5,0),Color("a78764"),1.0,3.0)
		var diamond:=PackedVector2Array([at+Vector2(0,-4),at+Vector2(4,0),at+Vector2(0,4),at+Vector2(-4,0)])
		if row.current:layer.draw_colored_polygon(diamond,color)
		diamond.append(diamond[0])
		layer.draw_polyline(diamond,color,1.5)
	for label:Dictionary in marks.labels:
		layer.draw_string(font,label.at,str(label.text),HORIZONTAL_ALIGNMENT_LEFT,-1,int(label.size),label.color)
	var current:Dictionary=marks.current
	if not current.is_empty():layer.draw_arc(current.at,float(current.dot)+3.0,0.0,TAU,24,MARK_CURRENT,1.5)
	var selected:Dictionary=marks.selected
	if not selected.is_empty():draw_mark_arrow(layer,selected.at,selected.from,float(selected.dot)+2.0)
	# 圖例：圈＝目前位置，箭頭＝選取的目的地。
	layer.draw_arc(Vector2(174,369),4.0,0.0,TAU,16,MARK_CURRENT,1.5)
	layer.draw_circle(Vector2(174,369),1.5,MARK_CURRENT)
	draw_mark_arrow(layer,Vector2(221,369),Vector2.LEFT,0.0)

static func arrival_art(mode:String)->Texture2D:
	if mode==Transit.MAGONG_MODE:return preload("res://assets/life-art/magong-ferry.png")
	if mode in [BOAT_MODE,Transit.JIBEI_MODE]:return Art.icon("cooperative_boat")
	if mode.contains("船"):return Art.icon("ferry")
	if mode.contains("步"):return Shell.icon("map")
	return Art.icon("train" if mode=="火車" else "bus")

static func dismiss_arrival(app)->bool:
	if not is_instance_valid(app.hud):return false
	var ribbon:=app.hud.get_node_or_null("TravelArrival") as Control
	if not is_instance_valid(ribbon) or not ribbon.is_visible_in_tree() or ribbon.is_queued_for_deletion():return false
	ribbon.hide()
	ribbon.queue_free()
	return true

static func covers_arrival_notice(app,message:String)->bool:
	if not app.village_art_preview or not is_instance_valid(app.hud):return false
	var ribbon:=app.hud.get_node_or_null("TravelArrival") as Control
	return is_instance_valid(ribbon) and ribbon.is_visible_in_tree() and not ribbon.is_queued_for_deletion() and ribbon.get_meta("arrival_notice","")==message

static func layout_arrival(app,bounds:Vector2)->void:
	var ribbon:=app.hud.get_node_or_null("TravelArrival") as Control
	if ribbon==null or ribbon.is_queued_for_deletion():return
	var left:=24.0
	var right:=bounds.x-24.0
	var top:=140.0
	if app.village_art_preview:
		var location:=app.hud.get_node_or_null("LocationBadge") as Control
		var calendar:=app.preview_top as Control
		var left_edge:=location.get_rect().end.x+12.0 if location and location.visible else left
		var right_edge:=calendar.position.x-12.0 if calendar and calendar.visible else right
		top=18.0
		if right_edge-left_edge>=300.0:
			left=left_edge
			right=right_edge
		else:
			if location and location.visible:top=maxf(top,location.get_rect().end.y+10.0)
			if calendar and calendar.visible:top=maxf(top,calendar.get_rect().end.y+10.0)
	ribbon.size=Vector2(minf(480.0,right-left),80.0)
	ribbon.position=Vector2(floorf((left+right-ribbon.size.x)*0.5),top)

static func arrived(app,origin:String,destination:String)->void:
	if (origin not in Transit.ROUTE and origin!="lanyang") or (destination not in Transit.ROUTE and destination!="lanyang"):return
	var place:=str(app.get_meta(MEMORY_TRIP,""))
	if not place.is_empty() and HistoryIndex.PLACES[place].region==destination:app.remove_meta(MEMORY_TRIP)
	var previous=app.hud.get_node_or_null("TravelArrival")
	if previous:app.hud.remove_child(previous);previous.queue_free()
	var ribbon:=PanelContainer.new();ribbon.name="TravelArrival";ribbon.add_theme_stylebox_override("panel",Pixel.paper_style())
	ribbon.set_meta("arrival_notice",World.REGIONS.arrival_notice(destination))
	ribbon.mouse_filter=Control.MOUSE_FILTER_PASS;ribbon.z_index=8
	var row:=HBoxContainer.new();row.add_theme_constant_override("separation",10);ribbon.add_child(row)
	var art_space:=Control.new();art_space.custom_minimum_size=Vector2(112,64);row.add_child(art_space)
	art_space.clip_contents=true
	var mode:=str(app.get_meta("travel_mode","接駁"))
	var sprite:=Shell.picture(arrival_art(mode),80);sprite.custom_minimum_size=Vector2.ZERO;sprite.size=Vector2(80,60);sprite.position=Vector2(16,0);art_space.add_child(sprite)
	sprite.name="ArrivalArt"
	var title:Label=app.label("%s → %s"%[Shell.region_display_name(origin),Shell.region_display_name(destination)],16)
	if not tracked_fishing_site(app).is_empty():
		title.text+="\n開啟周邊地圖找釣點" if app.controller_navigation else app.binding_text("\n{map} 開地圖找釣點")
	elif not _tracked_leg(app).is_empty():
		title.text+="\n開啟周邊地圖看乘車點" if app.controller_navigation else app.binding_text("\n{map} 開地圖看乘車點")
	elif destination==World.GOLD_PANNING.REGION and not app.session.snapshot.get("history_memory",{}).get("mine_fieldwork",{}).get("panned",false):
		title.text+="\n開啟周邊地圖找淘砂處" if app.controller_navigation else app.binding_text("\n{map} 開地圖找淘砂處")
	elif destination==World.REGIONS.LANYANG and not LanyangUI.walking_site(app.session.snapshot).is_empty():
		title.text+="\n開啟周邊地圖找水圳" if app.controller_navigation else app.binding_text("\n{map} 開地圖找水圳")
	elif destination==World.SALT_PAN.REGION and app.session.snapshot.get("salt_pan",{}).get("own",{}).get("phase","")=="intro":
		title.text+="\n開啟周邊地圖找阿曬" if app.controller_navigation else app.binding_text("\n{map} 開地圖找阿曬")
	title.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	title.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	title.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	row.add_child(title)
	var skip:Button=app.button("略過",func():ribbon.queue_free());skip.custom_minimum_size=Vector2(48,32);skip.size_flags_vertical=Control.SIZE_SHRINK_CENTER;skip.add_theme_font_size_override("font_size",13);row.add_child(skip)
	skip.tooltip_text="Esc／手把 B"
	app.hud.add_child(ribbon)
	# The success notice and region snapshot can arrive in either order.
	if is_instance_valid(app.toast) and app.toast_success and covers_arrival_notice(app,app.toast.text):
		app.toast_time=0.0
		app.toast.hide()
	var bounds:Vector2=app.get_viewport().get_visible_rect().size
	layout_arrival(app,bounds)
	var lifetime:=ribbon.create_tween()
	if app.sound and not app.sound.reduced_motion:
		sprite.position.x=-20
		ribbon.modulate.a=0.4
		var entrance:=ribbon.create_tween().set_parallel()
		entrance.tween_property(ribbon,"modulate:a",1.0,0.18)
		entrance.tween_property(sprite,"position:x",16.0,0.52).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		lifetime.tween_interval(1.6)
		lifetime.tween_property(ribbon,"modulate:a",0.0,0.2)
	else:
		lifetime.tween_interval(1.8)
	lifetime.tween_callback(ribbon.queue_free)
