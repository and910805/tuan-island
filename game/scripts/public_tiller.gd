extends RefCounted
## T064 公用耕田機：晚加入的島民在渡口的農機架登記後，取得「可使用手推耕田機」的資格。
## 資格是角色上的布林旗標，不是物品：不進背包，所以不能出貨、交易、放箱或上架。
## 每次整地仍用本人的木炭，冷卻、範圍與農田歸屬完全沿用 tiller.gd 與 world.gd 的既有規則。
## 開放條件與公用鎬相同（渡口野餐後）：耕田機的配方本來就只受材料限制，銅接頭要到
## 野餐開放礦料後才做得出來，所以借用不會早於島上可自製的階段。

const ACTION:="borrow_public_tiller"
const FIELD_ACTION:="borrow_public_machine"
const FIELD:="borrowed_tiller"
const ITEM:="tiller"
const FIELD_MACHINES:=["seeder","harvester"]
const MACHINES:=[ITEM]+FIELD_MACHINES
const FIELDS:={"tiller":FIELD,"seeder":"borrowed_seeder","harvester":"borrowed_harvester"}
const MACHINE_NAMES:={"tiller":"耕田機","seeder":"播種機","harvester":"收割機"}
const POINT:="public_tiller"
const NO_SITE:=Vector2i(-1,-1)
## 廣場東南、往牧場路上的空地；都不在村路、居民站位或其他活動的候選格上。
## 依序取第一格沒有被建物、地板、屋頂、農田或種下的樹占用的格子（舊存檔相容）。
const SITES:Array[Vector2i]=[Vector2i(46,32),Vector2i(47,32),Vector2i(45,32),Vector2i(46,33)]
## 四格都被舊存檔的私人物件占用時，農機架不出現，改在渡口公告板登記。
const DESK:=Vector2i(40,29)
const ART_PATH:="res://assets/life-art/public-tiller-rack.png"
const REACH:=3.2

const OPENED:="已登記公用耕田機。按耕田機鍵拿起來用，每次成功整地消耗自己的 1 份木炭。"
const LOCKED:="渡口野餐後，公用耕田機才開放借用。"
const OWNED:="你已有自己的手推耕田機，把公用的留給其他島民。"
const ALREADY:="你已登記過公用耕田機，直接拿起來用就可以。"
const WRONG_PLACE:="請到渡口廣場東南的農機架登記借用。"
const WRONG_PLACE_DESK:="農機架的位置被占用了，請到渡口公告板登記借用。"
const NEED_MACHINE:="先在工作台製作手推耕田機，或到渡口農機架借用公用耕田機"

static var art:Texture2D
static var art_checked:=false

static func open(snapshot:Dictionary) -> bool:
	return bool(snapshot.get("picnic",false))

## 農機架所在格；未開放或四格都被占用時為 NO_SITE。
static func site(snapshot:Dictionary) -> Vector2i:
	if not open(snapshot):return NO_SITE
	for cell:Vector2i in SITES:
		var key:="%d,%d"%[cell.x,cell.y]
		var occupied:=false
		for field:String in ["objects","ground","roofs","crops","forest"]:
			if snapshot.get(field,{}).has(key):
				occupied=true
				break
		if not occupied:return cell
	return NO_SITE

## 開放後，農機架那一格保留為公共設施並擋路（與出貨箱、市集攤位相同的做法）。
static func reserved(snapshot:Dictionary,cell:Vector2i) -> bool:
	return cell in SITES and cell==site(snapshot)

## 登記借用要對準的格子：農機架；沒有農機架時改用公告板。未開放時為 NO_SITE。
static func loan_cell(snapshot:Dictionary) -> Vector2i:
	if not open(snapshot):return NO_SITE
	var rack:=site(snapshot)
	return rack if rack!=NO_SITE else DESK

static func borrowed(person:Dictionary,machine:=ITEM) -> bool:
	return FIELDS.has(machine) and person.get(FIELDS[machine],false)==true

static func owns(person:Dictionary,machine:=ITEM) -> bool:
	return int(person.get("inventory",{}).get(machine,0))>0

static func can_use(person:Dictionary,machine:String) -> bool:
	return owns(person,machine) or borrowed(person,machine)

## 整地動作的唯一資格判斷：自己做的機器，或公用耕田機的借用資格。
static func can_till(person:Dictionary) -> bool:
	return can_use(person,ITEM)

## 不能借用的原因；可借用時回傳空字串。伺服器規則與介面共用，不改任何狀態。
static func problem(snapshot:Dictionary,person:Dictionary,region:String,cell:Vector2i,machine:=ITEM) -> String:
	if not FIELDS.has(machine):return "農機架沒有這台農機。"
	if not open(snapshot):return LOCKED if machine==ITEM else "渡口野餐後，公用農機才開放借用。"
	var target:=loan_cell(snapshot)
	if region!="home" or cell!=target:return WRONG_PLACE if target!=DESK else WRONG_PLACE_DESK
	if owns(person,machine):return OWNED if machine==ITEM else "你已有自己的手推%s。"%MACHINE_NAMES[machine]
	if borrowed(person,machine):return ALREADY if machine==ITEM else "你已登記過公用%s。"%MACHINE_NAMES[machine]
	return ""

## 伺服器端登記。只寫入本人的旗標，不動背包與世界其他資料。
static func borrow(snapshot:Dictionary,person:Dictionary,region:String,cell:Vector2i,machine:=ITEM) -> Dictionary:
	var reason:=problem(snapshot,person,region,cell,machine)
	if not reason.is_empty():return {"ok":false,"message":reason}
	person[FIELDS[machine]]=true
	return {"ok":true,"message":OPENED if machine==ITEM else "已登記公用%s。可從工具列選用，成功操作一次消耗自己的 1 份木炭。"%MACHINE_NAMES[machine]}

## 存檔檢查：欄位可缺（舊存檔），存在時必須是布林，且不能早於野餐開放。
static func valid(person:Dictionary,snapshot:Dictionary) -> bool:
	for field:String in FIELDS.values():
		if person.has(field) and (not person[field] is bool or (person[field] and not open(snapshot))):
			return false
	return true

## 地圖標籤：讓走近的人直接看懂能做什麼。
static func label(person:Dictionary) -> String:
	for machine:String in MACHINES:
		if not can_use(person,machine):return "渡口農機架・可借用"
	return "渡口農機架"

## 地圖道具圖。圖檔到位並匯入後用圖檔；還沒匯入但檔案已在專案內時直接讀檔；
## 都沒有時回傳 null，由呼叫端畫既有的簡單告示牌，不會中斷畫面。
static func texture() -> Texture2D:
	if art_checked:return art
	art_checked=true
	if ResourceLoader.exists(ART_PATH):art=load(ART_PATH) as Texture2D
	elif FileAccess.file_exists(ART_PATH):
		var image:=Image.load_from_file(ART_PATH)
		if image!=null and not image.is_empty():art=ImageTexture.create_from_image(image)
	return art
