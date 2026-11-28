extends RefCounted
## 望安雨後換苗市。春季雨停後，在渡口交換種子或幫小栗送回苗牌。

const Weather := preload("res://scripts/weather.gd")
const Huazhai := preload("res://scripts/huazhai_lantern_festival.gd")
const KEY := "wangan_seed_fair"
const ACTION := KEY
const VIEW_KEY := "own_wangan_seed_fair"
const POINT := "wangan_seed_fair:"
const TITLE := "望安・雨後換苗市"
const INVITE_DAY := 9
const OPEN_DAY := 10
const OPEN_MINUTE := 540
const CLOSE_MINUTE := 1080
const REACH := 2.6
const FINALE_MINUTE := 1050
const SEED_COUNT := 3
const ALL := 7
const ROLES := ["desk","root","leaf","bloom"]
const SIGNS := {
	"root":{"item":"radish","title":"蘿蔔苗牌"},
	"leaf":{"item":"lettuce","title":"葉菜苗牌"},
	"bloom":{"item":"bluebell","title":"花苗牌"},
}
const ROLES_TITLE := {"desk":"小栗的換苗棚","root":"根菜桌","leaf":"葉菜桌","bloom":"花苗桌"}
const CANDIDATES := {
	"desk":[Vector2i(39,32),Vector2i(40,33),Vector2i(38,32)],
	"root":[Vector2i(36,31),Vector2i(36,29),Vector2i(37,32)],
	"leaf":[Vector2i(44,32),Vector2i(44,30),Vector2i(43,33)],
	"bloom":[Vector2i(46,29),Vector2i(46,32),Vector2i(45,27)],
}
const PROGRAMS := [
	{"title":"雨停了，花要開了","wanted":["radish","lettuce","wheat"],"seed":"bluebell_seed","helper_seed":"carrot_seed",
		"hosts":{"root":"aru","leaf":"milu","bloom":"xinghe"},
		"talk":{"root":"蘿蔔拔起來時，泥土還黏著根。我把大的分給鄰居，小的留著燉湯。","leaf":"種苗先泡夠水，移到土裡時葉子才不會垂頭。","bloom":"雨聲一停，就聽得到風把花苗上的水珠吹下來。"}},
	{"title":"留一點甜給鄰居","wanted":["radish","wheat","carrot"],"seed":"strawberry_seed","helper_seed":"lettuce_seed",
		"hosts":{"root":"mianmian","leaf":"diandian","bloom":"chacha"},
		"talk":{"root":"我在棚邊留了一小籃薄薄的葉子，等糯米雞經過。","leaf":"你看苗牌的葉子畫得有點歪，和下過雨的菜葉一樣。","bloom":"這幾包種子是旅途上交換來的。等果子紅了，留一顆給來找你的人。"}},
]

static func calendar(now:float) -> Dictionary:
	var length:=Weather.DAYS_PER_SEASON*4
	var day:=int(Weather.day_index(now))
	var year:=floori(float(day)/float(length))+1
	var doy:=day%length
	var minute:=fposmod(now,Weather.DAY_SECONDS)
	var phase:="closed"
	if doy<INVITE_DAY:phase="upcoming"
	elif doy==INVITE_DAY or (doy==OPEN_DAY and minute<OPEN_MINUTE):phase="invite"
	elif doy==OPEN_DAY and minute<CLOSE_MINUTE and Weather.rains(day-1) and not Weather.rains(day):
		for past_day in range(day-5,day-1):
			if Weather.rains(past_day):
				phase="open"
				break
	return {"year":year,"phase":phase}

## True during the last half hour (17:30 until the fair closes), only while the fair is open.
static func finale(now:float) -> bool:
	return calendar(now).phase=="open" and fposmod(now,Weather.DAY_SECONDS)>=FINALE_MINUTE

static func program(year:int) -> Dictionary:
	return PROGRAMS[posmod(year-1,PROGRAMS.size())]

static func today_record(person:Dictionary,year:int) -> Dictionary:
	var record:Dictionary=person.get(KEY,{})
	return record if int(record.get("year",0))==year else {"year":year,"taken":false,"returned":0,"exchanged":false}

static func valid(record:Variant,now:float) -> bool:
	if not record is Dictionary or record.size()!=4:return false
	var year:int=calendar(now).year
	var bits:Variant=record.get("returned")
	return _whole(record.get("year"),1,year) and record.get("taken") is bool and record.get("exchanged") is bool and _whole(bits,0,ALL) and (int(bits)==0 or record.taken)

static func _whole(value:Variant,lo:int,hi:int) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and floorf(float(value))==float(value) and float(value)>=lo and float(value)<=hi

static func bit(role:String) -> int:
	return 1 << (ROLES.find(role)-1) if SIGNS.has(role) else 0

static func held_crops(person:Dictionary,year:int) -> Array[String]:
	var found:Array[String]=[]
	var discoveries:Dictionary=person.get("collection",{}).get("crops",{})
	var own:Dictionary=person.get("inventory",{})
	for kind:String in program(year).wanted:
		if discoveries.has(kind) and int(own.get(kind,0))>0:found.append(kind)
	return found

## Keep existing player improvements. If every candidate for a role is occupied, serve it
## from the main canopy and offer the same action in the tabletop directory.
static func sites(snapshot:Dictionary) -> Dictionary:
	var chosen:Dictionary={}
	for role:String in ROLES:
		for cell:Vector2i in CANDIDATES[role]:
			var key:="%d,%d"%[cell.x,cell.y]
			var free:=true
			for layer:String in ["objects","crops","forest","ground"]:
				if snapshot.get(layer,{}).has(key):free=false
			if not free or chosen.values().has(cell):continue
			chosen[role]=cell
			break
		if not chosen.has(role):chosen[role]=chosen.get("desk",Huazhai.BOARD)
	return chosen

static func view(snapshot:Dictionary,person:Dictionary) -> Dictionary:
	var schedule:=calendar(float(snapshot.get("time",0.0)))
	var record:=today_record(person,schedule.year)
	return {"phase":schedule.phase,"year":schedule.year,"record":record.duplicate(),
		"held":held_crops(person,schedule.year),"sites":sites(snapshot) if schedule.phase=="open" else {}}

static func points(snapshot:Dictionary,position:Vector2) -> Dictionary:
	var locations:Dictionary=snapshot.get(VIEW_KEY,{}).get("sites",{})
	var found:Dictionary={}
	for role:String in ROLES:
		if not locations.has(role):continue
		var center:=Vector2(locations[role])+Vector2(0.5,0.5)
		if position.distance_squared_to(center)<=REACH*REACH:found[POINT+role]=center
	return found
